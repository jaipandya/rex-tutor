-- Runs the coach: owns the current chapter flow, performs its effects through `io` (lib/rexio or
-- the test fake), and handles overlays (notices, menu, skill map) and review mode.
local flow = require("lib.flow")
local leitner = require("lib.leitner")
local layout = require("lib.layout")
local store_mod = require("lib.store")
local check = require("lib.check")
local agents = require("lib.agents")
local ask = require("lib.ask")
local keys = require("lib.keys")
local news = require("lib.news")

local driver = {}
local D = {}
D.__index = D

-- Chapters grouped by topic on the map.
local TIER_NAMES = { [0] = "Introduction", "Getting around", "Sessions and running things", "Rex everywhere", "Make Rex yours" }
driver.TIER_NAMES = TIER_NAMES -- the part names, for tools/site/export.lua
local REVIEW_MAX = 8

-- Where the floating coach first appears in a tab: [x, y, w, h] as fractions of the window.
driver.VIEWER_BOUNDS = { 0.6, 0.03, 0.38, 0.8 }

-- opts: {io, store, chapters, save = fn(store), now = fn() -> seconds, labels, bell = fn(), notice = string|nil,
--        viewer = {command = argv} (float a coach viewer in the lab's active tab)}
function driver.new(opts)
  local d = setmetatable({ io = opts.io, store = opts.store, chapters = opts.chapters, opts = opts,
    fx = {}, items_by_id = {}, now = opts.now or os.time, last_pane = {},
    signals = { wider = 0, narrower = 0, font_bigger = 0, font_smaller = 0 } }, D)
  for _, ch in ipairs(d.chapters) do
    for _, item in ipairs(ch.quiz or {}) do d.items_by_id[item.id] = item end
  end
  return d
end

function D:add_items(items)
  for _, item in ipairs(items) do self.items_by_id[item.id] = item end
end

function D:chapter_index(id)
  for i, ch in ipairs(self.chapters) do if ch.id == id then return i end end
  return 1
end

function D:start()
  local s = self.store
  self.started_at = self.now()
  self.ids = self.io.ensure_sessions(s, self.opts.labels)
  self.app_pids = self.io.app_pids()
  self:refresh_keys()
  self.idx = self:chapter_index(s.chapter)
  if self.opts.viewer then self:follow(self.io.view(self.ids.lab)) end
  if self.opts.notice then self.overlay = { mode = "notice", kind = "info", title = "Heads up", text = self.opts.notice } end
  self:new_flow()
  if s.phase == "done" then
    self.all_done = true
    self.overlay = self:finale_model()
  end
  self:sync_blocks()
  self:news_start()
  self:waiting_start()
  self:helper_start()
  self:sync_do()
end

-- Some chapters need something only newer Rex servers offer (chapter.requires). The running Rex is
-- asked what it can do; its version never decides. Without it the tutor says so (the gate) instead
-- of opening the chapter. Returns true, or false and why ("version" or "install").
function D:can_show(ch)
  if not (ch and ch.requires) then return true end
  if not self.io.supports then return false, "version" end
  local ok, yes, reason = pcall(self.io.supports, ch.requires, { plugin_path = self.opts.plugin_path })
  if ok and yes then return true end
  return false, ok and reason or "version"
end

-- The practice block is declared only while a chapter that needs it is open. On the way out its
-- panes close first: Rex leaves a pane whose plugin is gone on screen as "unavailable". The first
-- call always reports, so a marker left by a tutor that crashed is cleared.
function D:sync_blocks()
  local ch = self.chapters[self.idx]
  local want = ch ~= nil and ch.requires == "blocks" and not (self.gate and not self.gate.stay)
    and not self.quit and self.store.phase ~= "done"
  if want == self.declared then return end
  self.declared = want
  if not want then pcall(self.io.close_cards, self.store) end
  if self.opts.declare_blocks then self.opts.declare_blocks(want) end
end

-- `stay`: the learner asked for this chapter from somewhere else, so Enter leaves them there.
-- Otherwise the course has arrived at it, and Enter moves on. Either way it's remembered, to offer
-- once this Rex can show it.
function D:show_gate(ch, reason, stay)
  self.gate = { id = ch.id, title = ch.title, reason = reason, stay = stay }
  self.store.waiting = self.store.waiting or {}
  self.store.waiting[ch.id] = true
end

function D:leave_gate()
  local g, s = self.gate, self.store
  self.gate = nil
  if g.stay then
    if self.all_done then self.overlay = self:finale_model() end
  else
    local nxt = self.chapters[self.idx + 1]
    if store_mod.come_back(s, g.id) then -- they were visiting: back to where they were
    elseif nxt then store_mod.go_to(s, nxt.id)
    else s.phase, s.quiz_i, s.fx = "done", nil, nil end
    self.idx = self:chapter_index(s.chapter)
    if s.phase == "done" then
      self.all_done = true
      self.overlay = self:finale_model()
    else
      self:new_flow()
    end
  end
  if self.opts.save then self.opts.save(s) end
end

-- Has the learner gone past chapter number i? During a visit, what counts is where it will take them
-- back to.
function D:is_behind(i)
  if i == self.idx and not self.all_done then return false end
  local b = self.store.back
  while type(b) == "table" and type(b.back) == "table" do b = b.back end
  if type(b) == "table" and type(b.chapter) == "string" then
    return b.phase == "done" or i < self:chapter_index(b.chapter)
  end
  return self.all_done or i < self.idx
end

-- A chapter that was waiting for a newer Rex, and this Rex can show it: offer it once.
function D:waiting_start()
  local s = self.store
  for i, ch in ipairs(self.chapters) do
    if (s.waiting or {})[ch.id] and not (self.overlay and self.overlay.mode ~= "finale") and self:can_show(ch) then
      s.waiting[ch.id] = nil
      if s.stars[ch.id] == nil and self:is_behind(i) then
        self.overlay = { mode = "news", title = "Ready for you now", chapter = ch.id, chapter_name = ch.title,
          lines = { "You can open the chapter " .. ch.title .. " now. It wasn't available when you got to it." } }
        return
      end
    end
  end
end

-- What's new (lib/news.lua): once, for someone with progress from an older version. It comes before
-- anything else on screen, which returns when they move on. If the new chapter is behind them, one
-- key opens it, and finishing it brings them back to where they are now.
function D:news_start()
  local s = self.store
  local n = news.due(s)
  s.seen = require("lib.version")
  if not n or (self.overlay and self.overlay.mode ~= "finale") then return end
  local at
  for i, ch in ipairs(self.chapters) do if ch.id == n.chapter then at = i end end
  local behind = at ~= nil and self:is_behind(at) and s.stars[n.chapter] == nil
  -- A chapter this Rex can't show yet: no button that leads nowhere, and it's offered later instead.
  local can, reason = true, nil
  if at then can, reason = self:can_show(self.chapters[at]) end
  if behind then
    s.waiting = s.waiting or {}
    s.waiting[n.chapter] = (not can) or nil
  end
  self.overlay = { mode = "news", title = n.title, lines = n.lines, chapter = behind and can and n.chapter or nil,
    needs = not can and reason or nil,
    ahead = (at ~= nil and not behind and not self.all_done and at > self.idx and can) or nil,
    chapter_name = at and self.chapters[at].title or nil }
end

function D:news_key(k)
  local ov = self.overlay
  if k == "g" and ov.chapter then
    if self.review then self.review = nil end
    self.overlay = nil
    self:visit(ov.chapter)
  elseif k == "enter" then
    self.overlay = self.all_done and self:finale_model() or nil
    self:helper_start()
    if self.opts.save then self.opts.save(self.store) end
  end
end

-- The learner's own shortcuts (lib/keys.lua): read when the tutor starts, when the config file is
-- reloaded (keymap_changed) and when the app's Settings shortcuts change (D:poll_keys). Returns
-- true if what the tutor shows changed. Without a keymap (tests, an error), the defaults stay.
function D:refresh_keys()
  if not self.io.keymap then return false end
  -- The app's Settings shortcuts apply when the app runs on this machine (it has a pid here).
  local local_app = next(self.app_pids or {}) ~= nil
  local ok, bindings = pcall(self.io.keymap, local_app)
  if not ok then self:log("keys: " .. tostring(bindings)); return false end
  local plan = keys.plan(bindings)
  local sig = keys.signature(plan)
  if sig == self.keys_sig then return false end
  self.keys_sig = sig
  keys.set(plan)
  if sig ~= "" then self:log("keys: showing the learner's own for " .. sig:gsub("\n", ", ")) end
  return true
end

-- Called every second: the Settings shortcuts live in a small file the app writes; reread the
-- keymap only when it changed.
function D:poll_keys()
  if not self.io.shortcuts_stamp then return false end
  local ok, stamp = pcall(self.io.shortcuts_stamp)
  if not ok or stamp == self.shortcuts_stamp then return false end
  local first = self.shortcuts_stamp == nil
  self.shortcuts_stamp = stamp
  if first then return false end
  return self:refresh_keys()
end

-- Ask the AI (lib/agents.lua, lib/ask.lua): offered once when an agent is on this Mac. Then ?
-- opens a question box; one short call answers it in the panel. The agent never does steps; an
-- answer may carry one action (skip, hint, go to a chapter) that runs only when the learner presses g.
function D:helper_agents() return self.opts.agents or {} end

function D:helper_start()
  local list = self:helper_agents()
  if #list == 0 or self.store.agent ~= nil then return end
  if not self.overlay then self.overlay = { mode = "helper", agents = list, first = true } end
end

function D:helper_key(k)
  local list = self:helper_agents()
  local i = tonumber(k)
  if i and list[i] then
    self.store.agent = list[i].id
    self.overlay = { mode = "notice", kind = "info", title = list[i].name .. " is ready",
      text = "Press ? any time to ask it something, like \"why did that happen?\", \"what's the shortcut again?\" or \"skip ahead to sessions\". It answers right here, in a few lines." }
    if self.opts.save then self.opts.save(self.store) end
  elseif k == "n" then
    self.store.agent = "none"
    self.overlay = nil
    if self.opts.save then self.opts.save(self.store) end
  elseif k == "enter" then
    self.overlay = nil
  end
end

local function ask_record(s)
  s.ask = s.ask or {}
  s.ask.journal, s.ask.qa = s.ask.journal or {}, s.ask.qa or {}
  return s.ask
end

local function trim(list, max)
  while #list > max do table.remove(list, 1) end
end

-- Note what's happening, a line per change, for the next question's context.
function D:track(model)
  local a = ask_record(self.store)
  local ch = self.chapters[self.idx] or {}
  local line
  if model.mode == "step" and model.step then line = (ch.title or "?") .. ": on the step '" .. tostring(model.step.title) .. "'"
  elseif model.mode == "intro" then line = "Started the chapter " .. tostring(ch.title)
  elseif model.mode == "boss" then line = (ch.title or "?") .. ": building a layout from memory"
  elseif model.mode == "quiz_intro" then line = (ch.title or "?") .. ": answering its questions"
  elseif model.mode == "celebrate" then line = "Finished the chapter " .. tostring(ch.title) end
  if model.mode == "step" and model.step and model.step ~= self.step_seen then
    self.step_seen, self.step_since = model.step, self.now()
  end
  if line and line ~= a.journal[#a.journal] then
    a.journal[#a.journal + 1] = line
    trim(a.journal, ask.MAX_JOURNAL)
  end
end

function D:ask_open(prefill)
  local id = self.store.agent
  if not (id and id ~= "none" and agents.find(id)) then
    if #self:helper_agents() > 0 then self.overlay = { mode = "helper", agents = self:helper_agents() } end
    return
  end
  self.overlay = { mode = "ask", state = "typing", text = prefill or "", agent = agents.find(id).name }
end

function D:ask_submit()
  local ov, a = self.overlay, ask_record(self.store)
  -- The learner's own shortcuts in what the tutor wrote (where they are, what happened), so the
  -- agent names the keys they press. Their questions and the agent's answers stay as they were.
  local journal = {}
  for i, l in ipairs(a.journal) do journal[i] = keys.localize(l) end
  local system, prompt = ask.prompt({ chapters = self.chapters, journal = journal, qa = a.qa,
    where = keys.localize(ask.where(self:gate_model() or self.flow:model(), self.chapters[self.idx])) .. "\n" .. ask.layout(self.ids and self.io.view(self.ids.lab)),
    question = ov.text })
  if keys.active() then
    prompt = "The shortcuts below are the learner's own; some differ from Rex's defaults.\n\n" .. prompt
  end
  local ok, n = pcall(self.opts.ask_run or function() end, self.store.agent, system, prompt)
  if not (ok and n) then
    ov.state, ov.answer = "answer", "Couldn't start " .. ov.agent .. ". Is it signed in?"
    return
  end
  ov.state, ov.n, ov.since = "thinking", n, self.now()
end

-- Called often: picks up the answer to the question in flight.
function D:ask_poll()
  local ov = self.overlay
  if not (ov and ov.mode == "ask" and ov.state == "thinking") then return end
  local raw = self.opts.ask_read and self.opts.ask_read(ov.n)
  if not raw then
    if self.now() - (ov.since or 0) > 90 then ov.state, ov.answer = "answer", "No answer after 90 seconds. Press ? to try again." end
    return
  end
  local ids = {}
  for _, c in ipairs(self.chapters) do ids[c.id] = c.title end
  local p = ask.parse(raw, ids)
  if p.text == "" then p.text = "No answer came back. Press ? to try again." end
  local act = p.action
  if act then
    act.label = act.kind == "skip" and "Skip this step" or act.kind == "hint" and "Show the hint" or ("Go to " .. tostring(ids[act.id]))
  end
  ov.state, ov.answer, ov.action = "answer", p.text, act
  local a = ask_record(self.store)
  a.qa[#a.qa + 1] = { q = ov.text, a = p.text }
  trim(a.qa, ask.MAX_QA)
  if self.opts.save then self.opts.save(self.store) end
end

function D:ask_key(k)
  local ov = self.overlay
  if ov.state == "typing" then
    if k == "enter" then
      if ov.text:match("%S") then self:ask_submit() else self.overlay = nil end
    elseif k == "backspace" then ov.text = ov.text:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
    elseif k == "space" then ov.text = ov.text .. " "
    elseif k == "esc" then self.overlay = nil
    elseif #k == 1 or k:match("^[\194-\244]") then ov.text = ov.text .. k end
  elseif ov.state == "thinking" then
    if k == "enter" or k == "esc" then self.overlay = nil end
  else
    if k == "g" and ov.action then
      self.overlay = nil
      local act = ov.action
      if act.kind == "goto" then self:go_to(act.id) else self:command(act.kind) end
    elseif k == "?" then self.overlay = { mode = "ask", state = "typing", text = "", agent = ov.agent }
    elseif k == "enter" or k == "esc" then self.overlay = nil end
  end
end

-- The quiz runner on screen right now (chapter quiz, warm-up or review), if any.
function D:active_runner()
  if self.review then return self.review end
  local f = self.flow
  if f and f.runner and ((f.phase == "quiz" and not f.quiz_intro) or f.phase == "warmup") then return f.runner end
  return nil
end

-- The "show me" question on screen (answered by doing it in the lab), if any.
function D:show_me()
  local rn = (not self.overlay) and self:active_runner() or nil
  if rn and not rn:done() and rn.phase == "answer" and rn:item().format == "do" then return rn, rn:item() end
  return nil
end

-- Note where the lab stands when a show-me question appears: only a change from here answers it.
function D:sync_do()
  local rn, item = self:show_me()
  if not rn then return end
  local key = rn:state_key()
  if rn.do_key == key then return end
  rn.do_key = key
  local view = self.io.view(self.ids.lab)
  rn.do_snap = check.measure({ view = view, lab = self.fx }, item.measure)
  rn.do_zoomed = {}
  for _, w in ipairs(view.windows or {}) do if w.zoomed_block_id then rn.do_zoomed[w.window_id] = true end end
end

-- Did the learner just do what the show-me question asked?
function D:check_do(view, client)
  local rn, item = self:show_me()
  if not rn or rn.do_snap == nil then return end
  local now = check.measure({ view = view, lab = self.fx }, item.measure)
  local via = self.flow.engine:via(nil, client)
  if now > rn.do_snap and (not item.via or item.via == via) then
    rn:did(true)
    if item.undo == "unzoom" then
      -- Never undo what the learner did behind their back: say how to zoom back out, and notice.
      rn.unzoom_watch = {}
      for _, w in ipairs(view.windows or {}) do
        if w.zoomed_block_id and not (rn.do_zoomed or {})[w.window_id] then rn.unzoom_watch[w.window_id] = true end
      end
      rn.note = item.via == "cli" and "You're zoomed in. Run rex zoom --off, or press ⇧⌘↩, to zoom back out."
        or "You're zoomed in. Press ⇧⌘↩ again to zoom back out."
    end
    if self.flow.phase == "quiz" and rn == self.flow.runner then self.store.quiz_i = rn.i + 1 end
    if self.opts.save then self.opts.save(self.store) end
  else
    rn.do_snap = math.min(rn.do_snap, now) -- undoing it and doing it again counts
  end
end


-- Is this process the Mac app? Re-read the client list (at most every 2 s) when we meet an unknown
-- pid, so a restarted app is recognised (Review: I5).
function D:is_app(pid)
  if not pid then return false end
  if self.app_pids[pid] then return true end
  local now = os.time()
  if not self.pids_at or now - self.pids_at >= 2 then
    self.pids_at = now
    local fresh = self.io.app_pids()
    for k in pairs(self.app_pids) do self.app_pids[k] = nil end
    for k, v in pairs(fresh) do self.app_pids[k] = v end
  end
  return self.app_pids[pid] == true
end

-- The tab the learner is looking at: where the tutor floats (see D:follow), else the active tab.
function D:app_tab(view)
  local wid = self.app_window
  if wid and layout.window(view, wid) then return wid end
  return view.active_window_id
end

-- Does the app show this tab? The app claims the panes of the tab it shows. A tab a rex command
-- made active (rex run, rex window new) isn't shown, so nothing claims its panes.
function D:shown_by_app(view, window_id)
  local w = window_id and layout.window(view, window_id)
  for _, b in ipairs(w and w.layers and w.layers[1] and w.layers[1].blocks or {}) do
    if b.owner and self:is_app(self.io.client_pid(b.owner)) then return true end
  end
  return false
end

-- Keep the tutor in the tab the learner is looking at: the server's active tab, once the app has
-- claimed a pane in it. If the tutor is gone (closed with its tab, or handed focus back), it floats
-- again in that tab, at the size and place the learner last gave it.
function D:follow(view)
  if not self.opts.viewer or not view then return end
  local s = self.store
  s.viewer = s.viewer or {}
  local v = s.viewer
  local w, layer = layout.find_block(view, v.block)
  if layer and layer.bounds then v.bounds = layer.bounds end
  local active = view.active_window_id
  local home = (w and w.window_id) or (self.app_window and layout.window(view, self.app_window) and self.app_window)
  local target = active
  if home and home ~= active and not self:shown_by_app(view, active) then
    target = home -- the app isn't showing the new tab (a rex command made it active): stay
    if self.logged_stay ~= active then self.logged_stay = active; self:log("follow: staying; no pane claimed by the app in " .. tostring(active)) end
  end
  local aw = target and layout.window(view, target)
  if not aw then return end
  self.app_window = target
  if aw.focused_block_id and layout.rects(aw)[aw.focused_block_id] then self.last_pane[target] = aw.focused_block_id end
  if w and w.window_id == target then return false end
  if w then pcall(self.io.close_owned, s, "block", v.block) end
  local ok, id = pcall(self.io.new_floating, s, self.ids.lab, target, v.bounds or driver.VIEWER_BOUNDS,
    { label = "Tutor", command = self.opts.viewer.command })
  if ok then
    v.block, v.window = id, target
    self.focused = false -- a new window starts without focus
    if self.opts.save then self.opts.save(s) end
  end
  return true -- the tutor moved: views fetched before this are out of date
end

-- (Kept for the coach's timer; following is decided as events arrive.)
function D:settle() end

-- Keys pressed while the tutor has focus land in the tutor's own window. The tutor can't move the
-- app's focus (the app keeps its own), but it can see the result: a split or zoom of its window
-- is undone and done to the pane the learner was last working in, with a note saying so.
function D:redirect(view)
  local v = self.store.viewer
  if not (self.opts.viewer and v and v.block) then return end
  local w, layer = layout.find_block(view, v.block)
  if not w then return end
  local target = self.last_pane[w.window_id]
  if not (target and layout.rects(w)[target]) then target = nil; for id in pairs(layout.rects(w)) do target = id break end end
  local note
  local stray = {}
  for _, b in ipairs(layer.blocks or {}) do if b.block_id ~= v.block then stray[#stray + 1] = b.block_id end end
  if #stray > 0 and layer.kind ~= "tiled" then
    local dir, sp = "right", layer.layout and layer.layout.split
    if sp then
      local viewer_first = sp.before and sp.before.block_id == v.block
      if sp.direction == "vertical" then dir = viewer_first and "below" or "above"
      else dir = viewer_first and "right" or "left" end
    end
    for _, id in ipairs(stray) do
      self.store.owned.blocks[id] = true
      pcall(self.io.close_owned, self.store, "block", id)
    end
    if target then
      pcall(self.io.make_fixture, self.store, self.ids.lab, { { name = "_split", kind = "split", anchor_id = target, dir = dir } })
    end
    note = "That split landed in my window, so I made it in your pane instead. Click one of your panes to type there."
  end
  if w.zoomed_block_id == v.block then
    pcall(self.io.unzoom, self.store, self.ids.lab, w.window_id)
    if target then pcall(self.io.zoom, self.store, self.ids.lab, target, true) end
    note = "That zoom landed on my window, so I zoomed your pane instead. Click one of your panes to type there."
  end
  if note and self.flow then self.flow.message = note end
  return note ~= nil
end

-- ⌥⌘↩ pressed while the tutor has focus could dock it into the layout. Float it again and say so.
function D:refloat(view)
  local v = self.store.viewer
  if not (self.opts.viewer and v and v.block) then return false end
  local w, layer = layout.find_block(view, v.block)
  if not (w and layer and layer.kind ~= "floating") then return false end
  pcall(self.io.close_owned, self.store, "block", v.block)
  local ok, id = pcall(self.io.new_floating, self.store, self.ids.lab, w.window_id, v.bounds or driver.VIEWER_BOUNDS,
    { label = "Tutor", command = self.opts.viewer.command })
  if ok then v.block, v.window = id, w.window_id; if self.opts.save then self.opts.save(self.store) end end
  if self.flow then self.flow.message = "That docked me into the layout, so I've made myself floating again. Click one of your panes first." end
  return true
end

-- ⌥⌘M pressed while the tutor has focus minimises the tutor. Put it back and say so.
function D:unminimize(view)
  local v = self.store.viewer
  if not (self.opts.viewer and v and v.block and self.io.set_layer_state) then return false end
  local _, layer = layout.find_block(view, v.block)
  if not (layer and layer.state == "minimized") then return false end
  pcall(self.io.set_layer_state, self.store, self.ids.lab, layer.layer_id, "normal")
  if self.flow then self.flow.message = "That minimized me, so I've put myself back. Click one of your panes first, then try again." end
  return true
end

function D:new_flow()
  self.gate = nil
  -- A chapter's files (scripts to run, a practice config) go into the tutor's state folder.
  local ch = self.chapters[self.idx]
  if ch and ch.files and self.opts.write_file then
    -- {{files}} in one stands for that folder. A chapter whose files the learner edits (keep_files)
    -- keeps them on a resume; starting it again gives fresh ones.
    local keep = ch.keep_files and self.store.phase ~= "intro" and self.store.phase ~= nil
    for name, src in pairs(ch.files) do
      pcall(self.opts.write_file, name, (src:gsub("{{files}}", function() return self.opts.files_dir or "" end)), keep)
    end
  end
  local io = self.io
  -- Starting the blocks chapter over: cards from the last time would share the new one's label.
  if ch and ch.requires == "blocks" and (self.store.phase or "intro") == "intro" then
    pcall(io.close_cards, self.store)
    self.declared = nil -- its file is fresh again, so Rex has to load it again
  end
  if self.store.phase == "done" then
    -- Everything is finished: keep a harmless flow for the header, but don't restart anything.
    self.flow = flow.new(self.chapters[self.idx], self.store, { lab_session = self.ids.lab, coach_session = self.ids.coach,
      app_pids = self.app_pids, client_pid = function() return nil end, now = self.now, items_by_id = self.items_by_id })
    self.flow.phase = "celebrate"
    return
  end
  self.flow = flow.new(self.chapters[self.idx], self.store, {
    lab_session = self.ids.lab, coach_session = self.ids.coach, app_pids = self.app_pids,
    is_app = function(pid) return self:is_app(pid) end,
    client_pid = function(cid) return io.client_pid(cid) end, now = self.now,
    items_by_id = self.items_by_id, chapter_n = self.idx, shuffle = self.opts.shuffle,
  })
  local ok, reason = self:can_show(ch)
  if not ok then self:show_gate(ch, reason); return end
  self:run(self.flow:start())
end

-- Is the output read so far from the current step?
function D:reading()
  local f = self.flow
  local st = f and f.phase == "steps" and f.engine:current()
  return st ~= nil and st ~= false and self.read_step == st.id
end

function D:ctx(ev, view)
  local io, store = self.io, self.store
  view = view or io.view(self.ids.lab)
  self.last_view = view
  return { view = view, ev = ev, lab = self.fx, signals = self.signals,
    -- What panes printed counts for the step it was printed in, never for the one after.
    output = self:reading() and self.read_out or "", outputs = self:reading() and self.read_by or {},
    viewer = store.viewer and store.viewer.block, files = self.opts.files_dir,
    -- The name of the tab the learner is in (where the tutor floats), to say exactly where to type.
    -- Tabs never named get "Window 1a2b3c4d" labels: those aren't worth showing.
    tab_name = (function()
      local w = layout.window(view, self:app_tab(view))
      local label = w and w.label
      if label and label ~= "" and not label:match("^Window %x+$") then return label end
      return nil
    end)(),
    cards = function()
      if not io.cards then return {} end
      local ok, cards = pcall(io.cards, store)
      return ok and cards or {}
    end,
    other_session = function() return io.other_session and io.other_session(store) or nil end,
    sessions = function() return io.list_sessions and io.list_sessions() or {} end,
    own_session = function(role, id)
      io.own_session(store, role, id)
      if self.opts.save then self.opts.save(store) end
    end,
    owned_session = function(role) return store.owned.sessions[role] end }
end

function D:build(key, spec, add)
  local s, io = self.store, self.io
  if key == "main" and not add then
    -- Tidy up practice tabs from an earlier run of this coach (only ones it owns).
    for wid in pairs(s.owned.windows) do pcall(io.close_owned, s, "window", wid) end
    self.fx = {}
  end
  local ids = io.make_fixture(s, self.ids.lab, spec)
  for k, v in pairs(ids) do self.fx[k] = v end
end

-- Recreate only the named fixture panes. A pane whose tab still exists comes back as a split in
-- that tab, so the learner's own panes and the tab itself are kept.
function D:rebuild(key, names)
  local specs = (key == "boss") and self.flow.ch.boss.fixture or (self.flow.ch.fixture or {})
  local view = self.io.view(self.ids.lab)
  local want = {}
  for _, n in ipairs(names) do want[n] = true end
  local out = {}
  for _, f in ipairs(specs) do
    if want[f.name] then
      local anchor
      if f.kind == "window" then
        for _, w in ipairs(view.windows or {}) do
          if f.window_label and w.label == f.window_label then
            for id in pairs(require("lib.layout").rects(w)) do anchor = id break end
          end
        end
      else
        anchor = self.fx[f.of]
      end
      if anchor then
        out[#out + 1] = { name = f.name, kind = "split", anchor_id = anchor, dir = f.dir or "right",
          ratio = f.ratio, label = f.label, command = f.command, folder = f.folder }
      else
        out[#out + 1] = f
      end
    end
  end
  local ids = self.io.make_fixture(self.store, self.ids.lab, out)
  for k, v in pairs(ids) do self.fx[k] = v end
end

function D:run(effects)
  for _, e in ipairs(effects or {}) do
    if e.type == "fixture" then
      local kept = false
      if e.reuse and self.store.fx then
        local names = {}
        for _, f in ipairs(e.spec) do names[f.name] = self.store.fx[f.name] end
        local ok = true
        for _, f in ipairs(e.spec) do if not names[f.name] then ok = false end end
        if ok and #self.io.missing(self.store, self.io.view(self.ids.lab), names) == 0 then
          for k, v in pairs(names) do self.fx[k] = v end
          kept = true
        end
      end
      if not kept then self:build(e.key, e.spec, e.add) end
      self.store.fx = {}
      for k, v in pairs(self.fx) do self.store.fx[k] = v end
    elseif e.type == "boss_start" then
      self.flow.boss_known = {}
      for _, w in ipairs(self.io.view(self.ids.lab).windows or {}) do self.flow.boss_known[w.window_id] = true end
    elseif e.type == "advance" then
      local nxt = self.chapters[self.idx + 1]
      local s = self.store
      if store_mod.come_back(s, e.from) then -- a visit from What's new: back to where they were
      else
        if nxt then s.chapter, s.step, s.phase = nxt.id, 1, "intro" else s.phase = "done" end
        s.quiz_i, s.fx = nil, nil
      end
    elseif e.type == "arm" then
      self:run(self.flow:arm(self:ctx(nil)))
    elseif e.type == "demo" then
      local ok, err = pcall(e.step.demo, self.io, self.fx, self.ids.lab, self.store)
      if not ok then self.flow.message = "(demo couldn't run: " .. tostring(err) .. ")" end
    elseif e.type == "save" then
      if self.opts.save then self.opts.save(self.store) end
    elseif e.type == "status" then
      self.io.status(e.state, e.msg)
    elseif e.type == "log" then
      self:log(e.line)
    elseif e.type == "bell" then
      if self.opts.bell then self.opts.bell() end
    elseif e.type == "finished" then
      -- "advance" has already saved where to go: the next chapter, or, after a visit, back.
      local to = self.store.phase ~= "done" and self:chapter_index(self.store.chapter) or nil
      if to then
        -- One tutorial, no choices: the next chapter just follows.
        self.idx = to
        self:new_flow()
      else
        self.all_done = true
        self.idx = self:chapter_index(self.store.chapter)
        self.overlay = self:finale_model()
      end
    end
  end
  self:sync_do()
end



local function typing(self)
  local f = self.review or (self.flow and self.flow.runner and (self.flow.phase == "quiz" or self.flow.phase == "warmup") and self.flow.runner)
  return f and f.phase == "answer" and f:item().format == "recall"
end

function D:quit_now()
  local v = self.store.viewer
  if v and v.block then
    pcall(self.io.close_owned, self.store, "block", v.block)
    v.block, v.window = nil, nil
  end
  if self.opts.save then self.opts.save(self.store) end
  self.quit = true
end

-- Jump to the start of a chapter (menu → c, or the palette's "Reset to…"). XP and stars stay.
function D:go_to(id)
  local idx
  for i, ch in ipairs(self.chapters) do if ch.id == id then idx = i end end
  if not idx then return false end
  local ok, reason = self:can_show(self.chapters[idx])
  if not ok then
    if not (self.gate and not self.gate.stay) then self:show_gate(self.chapters[idx], reason, true) end
    self.review, self.overlay = nil, nil
    return true
  end
  store_mod.go_to(self.store, id)
  self.idx, self.all_done, self.review, self.overlay = idx, false, nil, nil
  self:new_flow()
  self:sync_blocks()
  if self.opts.save then self.opts.save(self.store) end
  return true
end

-- Open a chapter and come back here when it's finished.
function D:visit(id)
  local s = self.store
  if self.all_done then s.phase = "done" end
  store_mod.visit(s, id)
  self.idx, self.all_done = self:chapter_index(id), false
  self:new_flow()
  if self.opts.save then self.opts.save(s) end
end

-- A command from outside the coach (the palette writes it to the state dir): "goto <chapter id>"
-- or "close".
function D:command(line)
  local ok = self:command_inner(line)
  self:sync_blocks()
  return ok
end

function D:command_inner(line)
  -- "close": the palette's Close Tutor. Progress is saved; the coach then closes everything.
  if (line or ""):match("^%s*close%s*$") then self:quit_now(); return true end
  -- From the AI helper: the same as pressing h, or s twice, on a step.
  if (line or ""):match("^%s*hint%s*$") then
    if self.gate or self.flow.phase ~= "steps" then return false end
    self:run(self.flow:key("h")); return true
  end
  if (line or ""):match("^%s*skip%s*$") then
    if self.gate or self.flow.phase ~= "steps" then return false end
    self:run(self.flow:skip_step()); return true
  end
  local id = (line or ""):match("^%s*goto%s+(%S+)")
  if not id then return false end
  return self:go_to(id)
end

function D:choose_model()
  local list = {}
  for i, ch in ipairs(self.chapters) do
    list[i] = { key = string.char(96 + i), title = ch.title, tier = ch.tier, stars = self.store.stars[ch.id] or 0,
      done = self.store.stars[ch.id] ~= nil,
      current = (i == self.idx and not self.all_done) }
  end
  return { mode = "choose", chapters = list }
end

-- Questions due for review that can be asked with the learner's keys (lib/keys.lua).
function D:due_count()
  local n = 0
  for _, id in ipairs(leitner.due(self.store, #self.store.done_chapters)) do
    local it = self.items_by_id[id]
    if not it or keys.askable(it) then n = n + 1 end
  end
  return n
end

function D:start_review()
  local due = leitner.due(self.store, #self.store.done_chapters)
  local items = {}
  for _, id in ipairs(due) do
    local it = self.items_by_id[id]
    if it and keys.askable(it) then items[#items + 1] = it end
    if #items >= REVIEW_MAX then break end
  end
  if #items == 0 then
    self.overlay = { mode = "notice", kind = "info", title = "Review", text = "Nothing due — nice!" }
    return
  end
  self.overlay = nil
  self.review = flow.runner(items, self.store, { shuffle = self.opts.shuffle })
end

-- What the learner has to do in their own pane right now, if anything: a step, a show-me question
-- or the final challenge. nil while the tutor itself wants keys (intro, questions, menus).
function D:pane_task()
  if self.overlay or self.gate then return nil end
  local m = self.review and self.review:model() or self.flow:model()
  -- Reading pages, and steps confirmed with ⏎ (⌘K away and back, the font size), want the next
  -- key in the tutor, so they keep focus there.
  local s = m.mode == "step" and m.step
  -- A self-reported step done in a pane (⌘F, copy mode) says so with in_pane.
  if s and not (s.read or s.demo or (s.self_report and not s.in_pane)) then return "step:" .. tostring(s.id) end
  if m.mode == "boss" then return "boss" end
  if m.mode == "quiz" and m.phase == "answer" and m.item and m.item.format == "do" then
    return "do:" .. tostring(m.item.id) .. ":" .. tostring(m.n)
  end
end

-- A key reached the tutor, so the app's keyboard focus is in the tutor. If that key brought up
-- something to do in the learner's pane, give focus back so their next shortcut lands there.
function D:key(k)
  -- Focus reports from the tutor's window: where the learner's keys go now. Not a key press.
  if k == "focus_in" or k == "focus_out" then
    self.focused = (k == "focus_in")
    return
  end
  self.focused = true -- a key reached the tutor, so it has the keyboard (even if a report was missed)
  local before = self:pane_task()
  self:key_inner(k)
  self:sync_blocks()
  self:sync_do()
  local after = self:pane_task()
  if after and after ~= before and not self.quit then self:hand_back() end
end

-- The app keeps its own focus: it ignores server-side focus moves and refuses outside actions
-- unless Remote Control is on. But it must follow when its focused pane goes away. So the tutor
-- closes its window and floats a new one, unfocused, in the same place; focus falls back to the
-- learner's pane in that tab.
function D:hand_back()
  local v = self.store.viewer
  if not (self.opts.viewer and v and v.block) then return end
  local ok_v, view = pcall(self.io.view, self.ids.lab)
  if not ok_v then return end
  -- A key only reaches the tutor when focus is in it, so don't rely on the server seeing that.
  local w = layout.find_block(view, v.block)
  local seen = w and (w.focused_block_id == v.block and "tutor" or tostring(w.focused_block_id)) or "?"
  pcall(self.io.close_owned, self.store, "block", v.block)
  v.block, v.window = nil, nil
  ok_v, view = pcall(self.io.view, self.ids.lab)
  if ok_v then
    self:follow(view)
    local aw = layout.window(view, view.active_window_id)
    self:log("hand_back: focus was " .. seen .. ", now " .. tostring(aw and aw.focused_block_id))
  end
end

function D:log(line)
  if self.opts.log then pcall(self.opts.log, line) end
end

function D:key_inner(k)
  local ov = self.overlay
  if ov then
    if ov.mode == "finale" then
      -- Everything's done: the finale offers what's left to do instead of a Continue to nowhere.
      if k == "r" then self:start_review()
      elseif k == "c" then self.overlay = self:choose_model()
      elseif k == "q" then self.overlay = { mode = "notice", kind = "quit", title = "Close the tutor?",
        text = "Your progress is saved: start again any time from ⇧⌘P, Tutor." } end
      return
    end
    if ov.mode == "news" then
      self:news_key(k)
    elseif ov.mode == "helper" then
      self:helper_key(k)
    elseif ov.mode == "ask" then
      self:ask_key(k)
    elseif ov.mode == "choose" then
      local i = #k == 1 and (k:byte() - 96) or nil
      if i and self.chapters[i] then self:go_to(self.chapters[i].id)
      elseif k == "enter" then self.overlay = nil end
    elseif ov.mode == "menu" then
      if k == "enter" then self.overlay = nil
      elseif k == "c" then self.overlay = self:choose_model()
      elseif k == "r" then self:start_review()
      elseif k == "p" then self.overlay = self:map_model()
      elseif k == "a" and #self:helper_agents() > 0 then self.overlay = { mode = "helper", agents = self:helper_agents() }
      elseif k == "q" then self:quit_now() end
    elseif ov.mode == "notice" and ov.kind == "quit" then
      if k == "q" then self:quit_now() elseif k == "enter" then self.overlay = nil end
    elseif ov.mode == "notice" and ov.kind == "missing_fixture" then
      if k == "enter" then
        self.overlay = nil
        if ov.names then
          self:rebuild(ov.key, ov.names)
        else
          self:build(ov.key, ov.key == "boss" and self.flow.ch.boss.fixture or self.flow.ch.fixture)
        end
        if ov.key == "main" then self:run({ { type = "arm" } }) end
      elseif k == "s" then
        self.overlay = nil
        self:run(self.flow:skip_step())
      end
    elseif k == "enter" then
      self.overlay = nil
    end
    return
  end
  if self.review then
    if self.review:key(k) then
      self.review = nil
      if self.opts.save then self.opts.save(self.store) end
    end
    return
  end
  if k == "?" and not typing(self) then
    -- Not during a quiz: those answers are the learner's.
    if self.flow.phase ~= "quiz" and self.flow.phase ~= "warmup" then
      local m = self:model()
      self:ask_open(m.stuck and "I'm stuck on this step. What's wrong?" or nil)
    end
    return
  end
  if k == "m" and not typing(self) then
    self.overlay = { mode = "menu", due = self:due_count(),
      helper = #self:helper_agents() > 0 }
    return
  end
  if k == "q" and not typing(self) then
    self.overlay = { mode = "notice", kind = "quit", title = "Close the tutor?",
      text = "This closes the Tutor session. Your progress is saved: start again any time from ⇧⌘P, Tutor." }
    return
  end
  if self.gate then
    if k == "enter" then self:leave_gate() end
    return
  end
  self:run(self.flow:key(k))
end

-- One event (tests, simple callers) is a burst of one.
function D:event(session_id, client_id, ev)
  local b = { types = {}, owners = {}, client = client_id, primary = ev or {} }
  if ev and ev.type then b.types[ev.type] = true end
  if ev and ev.type == "block_owner_changed" then
    local p = ev.payload or ev
    b.owners[1] = { block_id = p.block_id, owner = p.owner, reason = p.reason }
  end
  return self:burst(session_id, b)
end

-- Does the current step want this server event? Checked before anything is fetched, so the
-- endless CLI clients joining and leaving on a busy Mac cost nothing.
function D:wants_server(name, ev)
  if name == "keymap_changed" then return true end -- the config file was reloaded: reread the keys
  local f = self.flow
  if not f or f.phase ~= "steps" or self.overlay then return false end
  local st = f.engine:current()
  if not (st and st.server and st.server[name]) then return false end
  if name == "client_joined" then
    local p = ev and (ev.payload or ev) or {}
    local c = p.client or (ev and ev.client) or {}
    return c.info ~= nil and c.info.kind == "app"
  end
  return true
end

function D:server_event(name, ev)
  if name == "keymap_changed" then
    if self.io.keymap then self.app_pids = self.io.app_pids() end
    self:refresh_keys()
    local f = self.flow
    local st = f and f.phase == "steps" and not self.overlay and f.engine:current()
    if not (st and st.server and st.server.keymap_changed) then return end
  end
  if not self:wants_server(name, ev) then return end
  if name == "client_joined" then self.pids_at = nil end -- a new app process: re-read who's the app
  local ctx = self:ctx(nil)
  ctx.server_ev = { type = name, payload = ev and (ev.payload or ev) or {} }
  ctx.via = (name == "client_joined") and "app" or nil
  self:run(self.flow:event(ctx, self.ids.lab, nil))
end

function D:wants(session_id)
  return self.flow ~= nil and self.flow:wants(session_id)
end

function D:burst(session_id, b)
  if not self.flow:wants(session_id) then return end
  local ev = b.primary
  if session_id == self.ids.coach then
    self:run(self.flow:event({ ev = ev, types = b.types }, session_id, b.client))
    return
  end
  if b.types.session_destroyed then
    -- The learner deleted the whole lab session: make a new one and offer to rebuild.
    self.ids = self.io.ensure_sessions(self.store, self.opts.labels)
    self.flow.opts.lab_session = self.ids.lab
    self.flow.engine.opts.lab_session = self.ids.lab
    for wid in pairs(self.store.owned.windows) do self.store.owned.windows[wid] = nil end
    self.store.fx = nil
    self.overlay = { mode = "notice", kind = "missing_fixture", key = self.flow.phase == "boss" and "boss" or "main",
      title = "The Tutor session was deleted", text = "I made a fresh one. Press ⏎ to rebuild the practice panes." }
    if self.opts.save then self.opts.save(self.store) end
    return
  end
  local view = self.io.view(self.ids.lab)
  if self:follow(view) then view = self.io.view(self.ids.lab) end
  if self:refloat(view) then view = self.io.view(self.ids.lab) end
  if self:redirect(view) then view = self.io.view(self.ids.lab) end
  if self:unminimize(view) then view = self.io.view(self.ids.lab) end
  self.last_view = view
  local rn = self:active_runner()
  if rn and rn.unzoom_watch then
    local still = false
    for _, w in ipairs(view.windows or {}) do if rn.unzoom_watch[w.window_id] and w.zoomed_block_id then still = true end end
    if not still then rn.unzoom_watch = nil; if rn.note then rn.note = "Zoomed back out." end end
  end
  if self:show_me() then
    self:check_do(view, b.client)
    self:sync_do()
    return
  end
  local needed = self.flow:needed()
  if #needed == 0 and self.flow.phase ~= "steps" and self.flow.phase ~= "boss" then return end
  local ctx = self:ctx(ev, view)
  ctx.types = b.types
  local owners, app_claim = {}, false
  for _, o in ipairs(b.owners or {}) do
    local app = o.owner ~= nil and self:is_app(self.io.client_pid(o.owner))
    owners[#owners + 1] = { block_id = o.block_id, app = app }
    if app then app_claim = true end
  end
  ctx.owners = owners
  -- Credit the app via an owner claim only when no client acted in this burst (Review: I4).
  if app_claim and not b.client then ctx.via = "app" end
  if #needed > 0 and not self.overlay then
    local subset = {}
    for _, name in ipairs(needed) do if self.fx[name] then subset[name] = self.fx[name] end end
    local miss = self.io.missing(self.store, ctx.view, subset)
    if #miss > 0 then
      local key = (miss[1] == "BOSS") and "boss" or "main"
      self.overlay = { mode = "notice", kind = "missing_fixture", key = key, names = miss, title = "A practice pane was closed",
        text = "Pane " .. table.concat(miss, ", ") .. " was closed. This step needs it." }
      return
    end
  end
  self:run(self.flow:event(ctx, session_id, b.client))
end

-- Called about once a second. If after 3 s no app is showing the coach (neither the floating
-- coach in the lab nor its own session), say where to find it.
function D:tick()
  if not self.ids or self.coach_seen or self.now() - (self.started_at or 0) < 3 then return end
  local function owner_in(sid, bid)
    if not (sid and bid) then return nil end
    local _, _, b = layout.find_block(self.io.view(sid), bid)
    return b and b.owner
  end
  if not self.opts.viewer then return end
  local o = owner_in(self.ids.lab, self.store.viewer and self.store.viewer.block)
  local seen = o ~= nil and self:is_app(self.io.client_pid(o))
  if seen then
    self.coach_seen = true
    self.banner = nil
  else
    -- A banner, not a notice: it must never swallow the learner's keys.
    self.banner = "👋 I'm in the " .. ((self.opts.labels and self.opts.labels.lab) or "Tutor") ..
      " session: press ⌘K and choose it."
  end
end

-- What each part of the course leaves you able to do, for the finale.
local PART_WINS = {
  [1] = "Split, zoom and arrange panes and tabs, find anything with ⇧⌘P, and copy without the mouse",
  [2] = "Run, steer and read programs in any session",
  [3] = "Work on other machines, and alongside AI agents",
  [4] = "Script Rex: layouts, your own actions, events",
}

-- The course is done: a celebration, what the learner can do now, and what's next.
function D:finale_model()
  local minutes, parts, seen, measured, all_timed = 0, {}, {}, 0, true
  -- A chapter that needs a newer Rex counts once it's done: nobody finished it by being turned away.
  local timings, stars, count = self.store.timings or {}, self.store.stars or {}, 0
  for _, c in ipairs(self.chapters) do if not c.requires or stars[c.id] ~= nil then
    count = count + 1
    minutes = minutes + (c.minutes or 0)
    if timings[c.id] then measured = measured + timings[c.id] else all_timed = false end
    local tier = c.tier or 1
    if PART_WINS[tier] and not seen[tier] then seen[tier] = true; parts[#parts + 1] = PART_WINS[tier] end
  end end
  -- Every chapter timed? Then say how long it really took, not the estimate.
  return { mode = "finale", chapters = count, minutes = all_timed and math.floor(measured / 60 + 0.5) or minutes,
    measured = all_timed or nil, wins = parts }
end

function D:map_model()
  local tiers = {}
  for i, ch in ipairs(self.chapters) do
    local tier = ch.tier or 1
    if tier == 0 then tier = 0 end
    tiers[tier] = tiers[tier] or { name = TIER_NAMES[tier] or ("Tier " .. tier), chapters = {} }
    local list = tiers[tier].chapters
    list[#list + 1] = { title = ch.title, stars = self.store.stars[ch.id] or 0, done = self.store.stars[ch.id] ~= nil,
      current = (i == self.idx and not self.all_done), locked = i > self.idx }
  end
  local out = {}
  for i = 0, #TIER_NAMES do
    if tiers[i] then
      out[#out + 1] = tiers[i]
    elseif i > 0 then
      out[#out + 1] = { name = TIER_NAMES[i] .. " (coming soon)", locked = true, chapters = {} }
    end
  end
  return { mode = "map", tiers = out, finished = self.all_done or nil }
end


local function same_bounds(a, b)
  if not (a and b) then return false end
  for i = 1, 4 do if math.abs((a[i] or 0) - (b[i] or 0)) > 1e-4 then return false end end
  return true
end

-- The tutor's window reported its size in columns and rows. Its bounds are fractions of the tab,
-- so if they haven't moved, the window itself changed size:
--   only the width: the sidebar was hidden or shown (or the window resized). The tutor resizes
--     itself back to the learner's width, keeping its right edge where it was.
--   both, the same way: the font got bigger or smaller.
-- If the bounds moved and it wasn't the tutor, the learner resized it: that's its width now.
-- Each change is counted in self.signals, which steps read (ctx.signals) to notice app-only actions.
function D:viewer_size(cols, rows)
  local v = self.store.viewer
  if not (self.opts.viewer and v and v.block and cols and rows) then return end
  local ok, view = pcall(self.io.view, self.ids.lab)
  if not ok then return end
  local w, layer = layout.find_block(view, v.block)
  if not (w and layer and layer.bounds) then return end
  local b, last = layer.bounds, self.size
  self.size = { cols = cols, rows = rows, bounds = { b[1], b[2], b[3], b[4] }, window = w.window_id }
  if not last or last.window ~= w.window_id then self.pref_cols = self.pref_cols or cols; return end
  if not same_bounds(b, last.bounds) then
    if not same_bounds(b, self.our_bounds) then self.pref_cols = cols end
    self.our_bounds = nil
    return
  end
  local sig = self.signals
  if rows == last.rows and cols ~= last.cols then
    if cols > last.cols then sig.wider = sig.wider + 1 else sig.narrower = sig.narrower + 1 end
    if self.pref_cols and cols ~= self.pref_cols and self.io.resize_layer then
      local nw = math.max(0.15, math.min(0.95, b[3] * self.pref_cols / cols))
      local nx = math.max(0, math.min(1 - nw, b[1] + b[3] - nw))
      self.our_bounds = { nx, b[2], nw, b[4] }
      if pcall(self.io.resize_layer, self.store, self.ids.lab, layer.layer_id, self.our_bounds) then
        v.bounds = self.our_bounds
      end
    end
  elseif cols < last.cols and rows < last.rows then
    sig.font_bigger = sig.font_bigger + 1
  elseif cols > last.cols and rows > last.rows then
    sig.font_smaller = sig.font_smaller + 1
  else
    return
  end
  -- An app-only change may finish a step (the sidebar, the font size).
  if self.flow and self.flow.phase == "steps" and not self.overlay then
    self:run(self.flow:event(self:ctx(nil, view), self.ids.lab, nil))
  end
end

-- Steps that watch for a command's output (step.reads): typing makes no server event, but the
-- tiled panes in the Tutor session are the tutor's own, so it reads what they print. Called about
-- once a second. The first poll of a step notes where each pane's output stands; later polls
-- collect only what was printed since, into ctx.output.
function D:poll()
  local f = self.flow
  local cur = f and f.phase == "steps" and not self.overlay and not self.gate and f.engine:current()
  if cur and cur.polls then return self:poll_cards(cur) end
  local st = f and f.phase == "steps" and not self.overlay and f.engine:current()
  if not (st and st.reads and self.io.read_since) then self.read_step, self.read_out, self.read_by = nil, nil, nil; return end
  local ok, view = pcall(self.io.view, self.ids.lab)
  if not ok then return end
  -- The panes in the learner's tab, and the chapter's own named panes wherever they are. Until the
  -- tutor knows which tab the app shows, every pane.
  local panes, seen = {}, {}
  local aw = self.app_window and layout.window(view, self.app_window)
  for _, w in ipairs(aw and { aw } or view.windows or {}) do
    for id in pairs(layout.rects(w)) do panes[#panes + 1] = id; seen[id] = true end
  end
  for _, id in pairs(self.fx or {}) do if not seen[id] then panes[#panes + 1] = id; seen[id] = true end end
  local fresh = self.read_step ~= st.id
  if fresh then self.read_step, self.read_base, self.read_out, self.read_by = st.id, {}, "", {} end
  local new = false
  for _, id in ipairs(panes) do
    local from = (not fresh) and self.read_base[id] or nil
    local okr, text, total = pcall(self.io.read_since, self.store, self.ids.lab, id, from or 0)
    if okr then
      if from and total < from then from = 0 end -- cleared: start over
      if from and text ~= "" then
        self.read_out = (self.read_out .. text):sub(-8192)
        self.read_by[id] = ((self.read_by[id] or "") .. text):sub(-8192)
        new = true
      end
      self.read_base[id] = total
    end
  end
  if not new then return end
  -- A known message in the output (an error, say) gets a plain explanation on the step.
  for _, r in ipairs(st.reacts or {}) do
    if self.read_out:find(r.text, 1, true) then f.message = r.say end
  end
  self:run(f:event(self:ctx(nil, view), self.ids.lab, nil))
end

-- Steps that need a pane of some type open (step.polls, step.needs): what a card shows makes no event
-- the tutor gets, so ask about once a second. With none open, the step says how to open one (step.missing).
function D:poll_cards(st)
  local f = self.flow
  local ok, view = pcall(self.io.view, self.ids.lab)
  if not ok then return end
  local ctx = self:ctx(nil, view)
  if check.flavor_count(ctx, st.needs) == 0 then f.message = st.missing
  elseif f.message == st.missing then f.message = nil end
  self:run(f:event(ctx, self.ids.lab, nil))
end

-- Is the learner in the pane this step happens in? Clicking a pane (in any tab) is reported to
-- the server; clicking the tutor to read it doesn't count as leaving.
function D:here(step)
  local view, id = self.last_view, self.fx and self.fx[step.where.pane]
  if not (view and id) then return false end
  local w = layout.window(view, self:app_tab(view))
  if not w then return false end
  local focused = w.focused_block_id
  local v = self.store.viewer
  if v and focused == v.block then focused = self.last_pane[w.window_id] end
  return focused == id
end

function D:gate_model()
  local g = self.gate
  return g and { mode = "gate", title = g.title, reason = g.reason, stay = g.stay } or nil
end

function D:model()
  local m = self.overlay or (self.review and self.review:model()) or self:gate_model() or self.flow:model()
  local ch = self.chapters[self.idx]
  m.chapter_title, m.chapter_n = ch.title, self.idx - 1
  if m.mode == "finale" then m.chapter_title = "Rex tutorial" end
  m.steps_done, m.steps_total = self.flow:progress()
  m.banner = self.banner
  m.focused = self.focused == true
  m.ask_on = self.store.agent ~= nil and self.store.agent ~= "none"
  if m.ask_on and m.mode == "step" and m.step then
    local a = agents.find(self.store.agent)
    m.agent_name = a and a.name
    -- Stuck: the hint is showing, or two minutes on this step. The step then offers help.
    m.stuck = m.hint ~= nil or (m.step == self.step_seen and self.now() - (self.step_since or self.now()) >= 120)
  end
  if m.mode == "step" and m.step and m.step.where then m.here = self:here(m.step) end
  if m.mode == "intro" then
    m.course = self:course_model(); m.keyboard = driver.keyboard_note(self.opts.keyboard)
    m.own_keys = keys.active() ~= nil
  end
  return m
end

-- Shortcuts are shown as on a US keyboard. For another macOS layout (its input source ID, like
-- com.apple.keylayout.German), the name to mention; nil for US-style layouts or when unknown.
function driver.keyboard_note(id)
  if not id or id == "" then return nil end
  local name = id:match("keylayout%.(.+)$") or id
  for _, us in ipairs({ "^US", "^ABC", "^British", "^Australian", "^Irish", "^Canadian$" }) do
    if name:match(us) then return nil end
  end
  return (name:gsub("%-", " "))
end

-- Where this chapter sits in the course, for its first screen: its part (tier), the part's chapters
-- (done, this one, to come) and how many chapters of the whole course are done.
function D:course_model()
  local ch = self.chapters[self.idx]
  local tier = ch.tier or 1
  local list, done, parts = {}, 0, 0
  for i, c in ipairs(self.chapters) do
    local finished = self.store.stars[c.id] ~= nil
    if finished then done = done + 1 end
    if (c.tier or 1) > parts then parts = c.tier or 1 end
    if (c.tier or 1) == tier then
      list[#list + 1] = { title = c.title, done = finished, current = (i == self.idx), minutes = c.minutes }
    end
  end
  return { name = TIER_NAMES[tier] or ("Part " .. tier), part = tier, parts = parts, chapters = list,
    done = done, total = #self.chapters }
end

return driver
