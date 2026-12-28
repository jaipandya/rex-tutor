-- One chapter's learning loop: warm-up → intro → steps → quiz → boss → celebrate.
-- Pure: it returns effects for lib/driver.lua to perform and never calls Rex itself.
local Engine = require("lib.engine")
local quiz = require("lib.quiz")
local leitner = require("lib.leitner")
local layout = require("lib.layout")
local keys = require("lib.keys")

local flow = {}

----------------------------------------------------------------------------------------------
-- Quiz runner: answer → feedback, for a list of items. Used by warm-ups, chapter
-- quizzes and review mode.
----------------------------------------------------------------------------------------------
local Runner = {}
Runner.__index = Runner

function flow.runner(items, store, opts)
  return setmetatable({ items = items, i = 1, store = store, opts = opts or {}, phase = "answer",
    typed = "", attempts = 0, correct_count = 0 }, Runner)
end

-- Questions the learner's own keys make unfair (lib/keys.lua: two choices that now read the same,
-- or an answer that's a shortcut they don't have) are passed over, unscored.
function Runner:settle()
  if self.phase ~= "answer" or self.cur then return end
  while self.items[self.i] and not keys.askable(self.items[self.i]) do
    self.i = self.i + 1
    self.typed, self.attempts, self.attempt_msg = "", 0, nil
  end
end

-- The question as shown: with opts.shuffle, its choices in a random order (fixed for as long as
-- it's on screen), so the right answer isn't always in the same place.
function Runner:item()
  self:settle()
  if self.cur then return self.cur end
  local base = self.items[self.i]
  if not (self.opts.shuffle and base and base.choices) then return base end
  self.shown = self.shown or {}
  if not self.shown[self.i] then
    local order = {}
    for i = 1, #base.choices do order[i] = i end
    for i = #order, 2, -1 do local j = math.random(i); order[i], order[j] = order[j], order[i] end
    local item = {}
    for k, v in pairs(base) do item[k] = v end
    item.choices = {}
    for pos, from in ipairs(order) do
      item.choices[pos] = base.choices[from]
      if base.correct == from then item.correct = pos end
    end
    self.shown[self.i] = item
  end
  return self.shown[self.i]
end
-- "This question, in this phase": changes only when the screen does.
function Runner:state_key()
  return table.concat({ tostring(self.i), self.phase, tostring(self.attempts or 0), self.cur and "f" or "" }, ":")
end
function Runner:done() self:settle(); return self.i > #self.items end

-- "Question n of total", counting only the questions that are asked.
function Runner:count()
  local n, total = 0, 0
  for i, it in ipairs(self.items) do
    if keys.askable(it) then
      total = total + 1
      if i <= self.i then n = n + 1 end
    end
  end
  return math.max(1, n), math.max(1, total)
end

local function answer_text(item)
  if item.answer then
    -- The words (shift+cmd+p) spell the learner's key; the symbols are swapped when drawn.
    local k = quiz.normalize_keys(keys.localize(item.answer))
    return item.answer .. ((k and k ~= item.answer) and (" (" .. k .. ")") or "")
  end
  return item.choices[item.correct]
end

function Runner:submit(input)
  local item = self:item()
  -- Checked against the shortcut as the learner has it.
  local shown = item
  if keys.active() and item.format == "recall" then
    shown = {}
    for k, v in pairs(item) do shown[k] = v end
    shown.answer = keys.localize(item.answer)
    if item.accept then
      shown.accept = {}
      for i, a in ipairs(item.accept) do shown.accept[i] = keys.localize(a) end
    end
  end
  local ok = quiz.check(shown, input)
  if not ok and item.format == "recall" then
    self.attempts = self.attempts + 1
    if input == "" or self.attempts >= 2 then
      self.cur = quiz.fallback(item)
      self.attempt_msg = nil
    else
      self.attempt_msg = "Not quite. Try once more, or press ⏎ with nothing typed for choices."
    end
    self.typed = ""
    return
  end
  self:answered(ok)
end

-- Score an answer and show the feedback straight away (no "how sure?" step: one key per answer).
function Runner:answered(ok)
  local base = self.items[self.i]
  self.last_correct = ok
  leitner.record(self.store, base.id, ok, false, #self.store.done_chapters)
  if ok then self.correct_count = self.correct_count + 1 end
  self.phase = "feedback"
end

-- A "show me" question was answered by doing it in the lab.
function Runner:did(ok)
  if self.phase ~= "answer" or self:item().format ~= "do" then return end
  self:answered(ok)
end

-- Returns true when the runner has finished all its items.
function Runner:key(k)
  local item = self:item()
  if self.phase == "answer" then
    if item.format == "do" then
      -- Not sure how? ⏎ turns it into a choice question.
      if k == "enter" then self.cur = quiz.fallback(item) end
    elseif item.format == "recall" then
      if k == "enter" then self:submit(self.typed)
      elseif k == "backspace" then self.typed = self.typed:sub(1, -2)
      elseif k == "space" then self.typed = self.typed .. " "
      elseif #k == 1 then self.typed = self.typed .. k end
    else
      local idx = quiz.choice_index(k)
      if idx and item.choices[idx] then self:submit(idx) end
    end
  elseif self.phase == "feedback" then
    if k == "enter" then
      self.i, self.cur, self.phase, self.typed, self.attempts, self.attempt_msg, self.note = self.i + 1, nil, "answer", "", 0, nil, nil
      return self:done()
    end
  end
  return false
end

function Runner:model()
  local item = self:item()
  if self.phase == "feedback" then
    local base = self.items[self.i]
    return { mode = "feedback", correct = self.last_correct, answer = (not self.last_correct) and answer_text(base) or nil,
      why = base.why, note = self.note }
  end
  local n, total = self:count()
  return { mode = "quiz", phase = self.phase, item = item, n = n, total = total, typed = self.typed,
    attempt_msg = self.attempt_msg, warmup = self.opts.warmup }
end

----------------------------------------------------------------------------------------------
-- Chapter flow
----------------------------------------------------------------------------------------------
local Flow = {}
Flow.__index = Flow

-- opts: {lab_session, coach_session, app_pids, client_pid, now, items_by_id, chapter_n}
function flow.new(chapter, store, opts)
  local self = setmetatable({ ch = chapter, store = store, opts = opts, hints = 0, skips = 0,
    closed = {}, built = {} }, Flow)
  self.engine = Engine.new(chapter.steps, { lab_session = opts.lab_session, coach_session = opts.coach_session,
    app_pids = opts.app_pids, is_app = opts.is_app, client_pid = opts.client_pid })
  return self
end

function Flow:start()
  local s = self.store
  if s.chapter == self.ch.id then
    -- Resume where the learner left off (Review Focus #4).
    if s.phase == "quiz" and self.ch.quiz and #self.ch.quiz > 0 then
      self.phase = "quiz"
      self.runner = flow.runner(self.ch.quiz, s, { shuffle = self.opts.shuffle })
      self.runner.i = math.min(s.quiz_i or 1, #self.ch.quiz)
      return {}
    elseif s.phase == "boss" and self.ch.boss then
      return self:enter_boss(true)
    elseif s.phase == "steps" or ((s.step or 1) > 1 and s.step <= #self.ch.steps) then
      self.engine:seek(math.min(s.step or 1, #self.ch.steps))
      return self:enter_steps(true)
    end
  end
  s.chapter, s.step, s.phase, s.quiz_i = self.ch.id, 1, "intro", nil
  local due = keys.only_askable(leitner.warmup(s, self.opts.items_by_id or {}, self.ch.id, #s.done_chapters, 3))
  if #due > 0 then
    self.phase = "warmup"
    self.runner = flow.runner(due, s, { warmup = true, shuffle = self.opts.shuffle })
    return {}
  end
  self.phase = "intro"
  return {}
end

-- Fixture names the current phase needs to exist.
function Flow:needed()
  if self.phase == "boss" then return {} end
  if self.phase ~= "steps" then return {} end
  -- The current step may close the panes it lists in `closes` (that's the point of the step).
  local closing = {}
  local cur = self.engine:current()
  for _, name in ipairs(cur and cur.closes or {}) do closing[name] = true end
  local out = {}
  for _, f in ipairs(self.ch.fixture or {}) do
    if self.built[f.name] and not self.closed[f.name] and not closing[f.name] then out[#out + 1] = f.name end
  end
  return out
end

function Flow:wants(session_id)
  return session_id == self.opts.lab_session or session_id == self.opts.coach_session
end

-- Practice panes are made when they're needed: a fixture with `at = <step id>` appears when that
-- step starts; one without `at` when the chapter's steps start.
local function step_index(ch, id)
  for i, st in ipairs(ch.steps) do if st.id == id then return i end end
  return math.huge
end

function Flow:enter_steps(resuming)
  if self.engine:done() then return self:enter_quiz() end
  self.phase = "steps"
  self.store.phase = "steps"
  local spec, upto = {}, self.engine:index()
  for _, f in ipairs(self.ch.fixture or {}) do
    if not f.at or step_index(self.ch, f.at) <= upto then spec[#spec + 1] = f; self.built[f.name] = true end
  end
  return { { type = "fixture", key = "main", spec = spec, reuse = resuming }, { type = "arm" } }
end

-- Arm the current step (the driver calls this with a fresh ctx after "arm").
function Flow:arm(ctx)
  local step = self.engine:current()
  if not step then return {} end
  -- This step's practice panes come first, and the step is armed after they exist, so making
  -- them can never tick it.
  local pending = {}
  for _, f in ipairs(self.ch.fixture or {}) do
    if f.at == step.id and not self.built[f.name] then pending[#pending + 1] = f end
  end
  if #pending > 0 then
    for _, f in ipairs(pending) do self.built[f.name] = true end
    return { { type = "fixture", key = "main", spec = pending, add = true }, { type = "save" }, { type = "arm" } }
  end
  if self.engine:arm(ctx) == "blocked" then
    self.message = "That's already true here. Change something, then do it again, or press s to skip."
  end
  if step.demo then return { { type = "demo", step = step } } end
  return {}
end

function Flow:after_step(result)
  local s = self.store
  for _, name in ipairs(result.passed.closes or {}) do self.closed[name] = true end
  self.tick = { title = result.passed.title, via = (result.via == "app") and "app" or "rex" }
  self.tick_seq = (self.tick_seq or 0) + 1
  self.last_step = result.passed
  -- Shown on top of the next task: what was just done, why it matters, an example.
  -- A reading page has nothing to look back on.
  local p = result.passed
  self.done = (not p.read) and { title = p.done_title or p.title, learn = p.learn or p.why, example = p.example,
    habit = p.habit } or nil
  self.message = nil
  self.hint, self.skip_armed = nil, nil
  s.step = self.engine:index()
  local effects = { { type = "save" }, { type = "bell" } }
  if self.engine:done() then
    for _, e in ipairs(self:enter_quiz()) do effects[#effects + 1] = e end
  else
    effects[#effects + 1] = { type = "arm" }
  end
  return effects
end

function Flow:enter_quiz()
  if self.ch.quiz and #keys.only_askable(self.ch.quiz) > 0 then
    self.phase = "quiz"
    self.store.phase, self.store.quiz_i = "quiz", 1
    self.runner = flow.runner(self.ch.quiz, self.store, { shuffle = self.opts.shuffle })
    -- After steps, a moment to land before Question 1: what was just done, and "Quick check".
    self.quiz_intro = #(self.ch.steps or {}) > 0 or nil
    return { { type = "save" } }
  end
  return self:enter_boss()
end

function Flow:enter_boss(resuming)
  if not self.ch.boss then return self:finish() end
  self.phase = "boss"
  self.store.phase = "boss"
  self.boss_start = self.opts.now()
  -- The learner opens a new tab (⌘T) and builds the layout there: the driver notes which tabs
  -- exist now, and only a tab made after this counts.
  return { { type = "boss_start" }, { type = "save" } }
end

function Flow:finish()
  local s = self.store
  -- A finished chapter is marked done (stars[id] is kept as the marker progress files already use).
  s.stars[self.ch.id] = 1
  -- How long it took, when it was done in one sitting (a restart in between isn't timed).
  if self.started_at then
    self.took = self.opts.now() - self.started_at
    s.timings = s.timings or {}
    s.timings[self.ch.id] = self.took
  end
  local seen = false
  for _, id in ipairs(s.done_chapters) do if id == self.ch.id then seen = true end end
  if not seen then s.done_chapters[#s.done_chapters + 1] = self.ch.id end
  s.step = 1
  self.phase = "celebrate"
  -- "advance" moves the saved position to the next chapter before saving, so quitting from the
  -- celebration or the next intro never replays this chapter.
  local effects = { { type = "advance", from = self.ch.id }, { type = "save" }, { type = "status", state = "done", msg = "Chapter complete: " .. self.ch.title }, { type = "bell" } }
  if self.took then
    effects[#effects + 1] = { type = "log", line = "timing: " .. self.ch.id .. " took " .. self.took .. "s (estimate " .. tostring(self.ch.minutes) .. " min)" }
  end
  return effects
end

function Flow:skip_step()
  self.skip_armed = nil
  self.engine:skip()
  self.skips = self.skips + 1
  -- A skipped skill comes back through spaced review: queue this chapter's questions.
  for _, q in ipairs(self.ch.quiz or {}) do
    local e = self.store.leitner[q.id]
    if not e then self.store.leitner[q.id] = { box = 1, seen = -1 } end
  end
  self.store.stats.skips = (self.store.stats.skips or 0) + 1
  self.hint, self.message, self.tick, self.done = nil, nil, nil, nil
  self.store.step = self.engine:index()
  if self.engine:done() then
    local e = self:enter_quiz(); e[#e + 1] = { type = "save" }; return e
  end
  return { { type = "save" }, { type = "arm" } }
end

function Flow:key(k)
  if self.phase == "quiz" and self.quiz_intro then
    if k == "enter" then self.quiz_intro, self.done = nil, nil end
    return {}
  end
  if self.phase == "warmup" or self.phase == "quiz" then
    local was = self.runner.phase
    -- Every question left was passed over (the learner's keys changed mid-quiz): ⏎ moves on.
    local finished
    if self.runner:done() then finished = (k == "enter") else finished = self.runner:key(k) end
    if self.phase == "quiz" and was == "answer" and self.runner.phase == "feedback" then
      self.store.quiz_i = self.runner.i + 1
      return { { type = "save" } }
    end
    if finished then
      if self.phase == "warmup" then
        self.phase = "intro"
        return { { type = "save" } }
      end
      local e = self:enter_boss()
      e[#e + 1] = { type = "save" }
      return e
    end
    return {}
  elseif self.phase == "intro" then
    if k == "enter" then
      self.started_at = self.opts.now() -- timed from Start, in this sitting only
      return self:enter_steps()
    end
  elseif self.phase == "steps" then
    local cur = self.engine:current()
    if cur and cur.read and k ~= "enter" then return {} end -- a reading page: only ⏎ moves on
    if k ~= "s" and self.skip_armed then self.skip_armed = nil; self.message = nil end
    if k == "enter" then
      local r = self.engine:confirm()
      if r then return self:after_step(r) end
    elseif k == "h" then
      local text = self.engine:hint()
      if text and not self.hint then
        self.hint = text
        self.hints = self.hints + 1
        self.store.stats.hints = (self.store.stats.hints or 0) + 1
      end
    elseif k == "s" then
      -- s is easy to hit by accident (the coach sits beside your panes): ask once more.
      if not self.skip_armed then
        self.skip_armed = true
        self.message = "Skip this step? Press s again."
        return {}
      end
      return self:skip_step()
    end
  elseif self.phase == "boss" then
    if k == "s" then return self:finish() end
  elseif self.phase == "celebrate" then
    if k == "enter" then return { { type = "finished" } } end
  end
  return {}
end

function Flow:event(ctx, session_id, client_id)
  if self.phase == "steps" then
    local r = self.engine:on_event(ctx, session_id, client_id)
    if not r then return {} end
    if r.wrong_window then return { { type = "notice", kind = "wrong_window" } } end
    local effects = self:after_step(r)
    -- Arm the next step against this same view (no extra fetch).
    for i, e in ipairs(effects) do
      if e.type == "arm" then
        table.remove(effects, i)
        -- Arm with the view only: the event that passed this step mustn't count for the next one.
        local fresh = {}
        for k, v in pairs(ctx) do fresh[k] = v end
        fresh.ev, fresh.server_ev, fresh.types, fresh.owners, fresh.via, fresh.output, fresh.outputs = nil, nil, nil, nil, nil, "", {}
        for _, x in ipairs(self:arm(fresh)) do effects[#effects + 1] = x end
        break
      end
    end
    return effects
  elseif self.phase == "boss" and session_id == self.opts.lab_session then
    local boss = self.ch.boss
    for _, w in ipairs(ctx.view.windows or {}) do
      local accepted = type(boss.skeleton) == "table" and boss.skeleton or { boss.skeleton }
      local sk, ok = layout.skeleton(w), false
      for _, want in ipairs(accepted) do if sk == want then ok = true end end
      if ok and not (self.boss_known or {})[w.window_id] then
        local secs = self.opts.now() - self.boss_start
        self.boss_seconds = secs
        return self:finish()
      end
    end
  end
  return {}
end

function Flow:model()
  local ph = self.phase
  if ph == "quiz" and self.quiz_intro then
    local doing = false
    for _, q in ipairs(self.ch.quiz) do if q.format == "do" then doing = true end end
    return { mode = "quiz_intro", done = self.done, total = #keys.only_askable(self.ch.quiz), doing = doing }
  end
  if ph == "warmup" or ph == "quiz" then
    if self.runner:done() then
      return { mode = "notice", kind = "info", title = "Quick check", text = "Nothing more to ask here. Press ⏎ to carry on." }
    end
    return self.runner:model()
  end
  if ph == "intro" then
    return { mode = "intro", title = self.ch.title, minutes = self.ch.minutes, lines = self.ch.intro, diagram = self.ch.diagram }
  end
  if ph == "steps" then
    return { mode = "step", step = self.engine:current(), hint = self.hint, message = self.message, tick = self.tick, done = self.done }
  end
  if ph == "boss" then
    return { mode = "boss", goal = self.ch.boss.goal, diagram = self.ch.boss.diagram,
      elapsed = self.opts.now() - (self.boss_start or self.opts.now()), target = self.ch.boss.target_seconds }
  end
  if ph == "celebrate" then
    return { mode = "celebrate", title = "Chapter complete: " .. self.ch.title, took = self.took,
      mastered = self.ch.reflect and self.ch.reflect.mastered or {}, practice = self.ch.practice,
      due = (function()
        local n = 0
        for _, id in ipairs(leitner.due(self.store, #self.store.done_chapters)) do
          local it = (self.opts.items_by_id or {})[id]
          if not it or keys.askable(it) then n = n + 1 end
        end
        return n
      end)() }
  end
  return { mode = "notice", text = "…" }
end

function Flow:progress()
  local total = #self.ch.steps
  local done = (self.phase == "steps") and (self.engine:index() - 1) or ((self.phase == "intro" or self.phase == "warmup") and 0 or total)
  return done, total
end

return flow
