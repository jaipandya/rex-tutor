-- The step state machine. Pure: the caller passes ctx (the lab view, the event, fixtures);
-- the engine never calls Rex.
--
-- Rule (from the prototype's false-tick bug): checks are transitions, not states. A step
-- whose predicate is already true when it is armed must see it go false before it can pass.
local Engine = {}
Engine.__index = Engine

-- Event types in the coach's own session that mean "you did it in the wrong window".
local WRONG_WINDOW = { block_created = true, window_created = true }

function Engine.new(steps, opts)
  return setmetatable({ steps = steps, i = 1, opts = opts or {}, need_false = false }, Engine)
end

function Engine:current() return self.steps[self.i] end
function Engine:index() return self.i end
function Engine:done() return self.i > #self.steps end

function Engine:seek(n)
  self.i = n
  self.need_false = false
end

local function advance(self)
  local step = self.steps[self.i]
  self.i = self.i + 1
  self.need_false = false
  return step
end

-- Arm the current step against the current state.
-- Returns "armed", "retargeted" (the step moved its target so its predicate is false again),
-- or "blocked" (already true; it will pass only after it goes false and then true).
function Engine:arm(ctx)
  local step = self:current()
  self.need_false = false
  if step and step.on_arm then step.on_arm(ctx) end
  if not step or step.self_report or not step.pass then return "armed" end
  if not step.pass(ctx) then return "armed" end
  if step.retarget and step.retarget(ctx) and not step.pass(ctx) then return "retargeted" end
  self.need_false = true
  return "blocked"
end

function Engine:via(ctx, client_id)
  if ctx and ctx.via then return ctx.via end
  local pid = client_id and self.opts.client_pid and self.opts.client_pid(client_id)
  if pid then
    if self.opts.is_app then
      if self.opts.is_app(pid) then return "app" end
    elseif self.opts.app_pids and self.opts.app_pids[pid] then
      return "app"
    end
  end
  return "cli"
end

-- Feed an event. Returns {passed=step, via=...}, {wrong_window=true}, or nil.
function Engine:on_event(ctx, session_id, client_id)
  local step = self:current()
  if not step then return nil end
  local ev_type = ctx and ctx.ev and ctx.ev.type
  if session_id == self.opts.coach_session then
    -- A burst may hold several event types; any structural one means "wrong window".
    local types = (ctx and ctx.types) or { [ev_type or ""] = true }
    for t in pairs(WRONG_WINDOW) do if types[t] then return { wrong_window = true } end end
    return nil
  end
  if session_id ~= self.opts.lab_session then return nil end
  if step.self_report or not step.pass then return nil end
  local ok = step.pass(ctx)
  if self.need_false then
    if not ok then self.need_false = false end
    return nil
  end
  if not ok then return nil end
  local via = self:via(ctx, client_id)
  return { passed = advance(self), via = via }
end

-- The learner pressed ⏎ on a self-report step (an app-only action the server can't see).
function Engine:confirm()
  local step = self:current()
  if not step or not (step.self_report or step.also_confirm or step.read) then return nil end
  return { passed = advance(self), via = "app" }
end

function Engine:hint()
  local step = self:current()
  if not step then return nil, 0 end
  return step.hint
end

function Engine:skip()
  if not self:current() then return nil end
  return advance(self)
end

return Engine
