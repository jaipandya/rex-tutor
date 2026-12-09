-- The floating coach: a small viewer pane that floats in whichever rex-tutor-lab tab the learner is
-- on, shows the coach's screen and passes keys back. The coach itself keeps running in its own
-- session, so closing a tab (which closes its floating panes) never stops the tutorial.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local layout = require("lib.layout")
local store_mod = require("lib.store")

local function chapter()
  local snap = {}
  return {
    id = "01-test", tier = 1, title = "Test chapter", intro = { "Hello" },
    fixture = { { name = "A", kind = "window", window_label = "Lab", label = "A" } },
    steps = {
      { id = "split", kind = "split_right", title = "Split", app = "⌘D", why = "w", xp = 20, hint = "h",
        on_arm = function(ctx) snap.n = 0; for _, w in ipairs(ctx.view.windows) do for _ in pairs(layout.rects(w)) do snap.n = snap.n + 1 end end end,
        pass = function(ctx) local n = 0; for _, w in ipairs(ctx.view.windows) do for _ in pairs(layout.rects(w)) do n = n + 1 end end; return n > snap.n end },
      { id = "look", kind = "look", title = "Look", app = "⌘/", why = "w", xp = 10, hint = "h", self_report = true },
      { id = "split2", kind = "split_right", title = "Split again", app = "⌘D", why = "w", xp = 20, hint = "h",
        on_arm = function(ctx) snap.n = 0; for _, w in ipairs(ctx.view.windows) do for _ in pairs(layout.rects(w)) do snap.n = snap.n + 1 end end end,
        pass = function(ctx) local n = 0; for _, w in ipairs(ctx.view.windows) do for _ in pairs(layout.rects(w)) do n = n + 1 end end; return n > snap.n end },
    },
    quiz = {},
  }
end

local function setup()
  local f = fake.new(); local s = store_mod.default()
  local clock = 0
  local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end,
    now = function() return clock end, viewer = { command = { "sh", "-c", "viewer" } } })
  d:start()
  return d, f, s, function(n) clock = clock + n end
end

local function lab(d) return d.ids.lab end
local function ev() return { type = "session_view_changed" } end
local function where(f, d, id)
  local view = f.view(lab(d))
  local w, layer = layout.find_block(view, id)
  return w and w.window_id, layer
end
local function viewers(f, d)
  local n = 0
  for _, w in ipairs(f.view(lab(d)).windows) do
    for _, l in ipairs(w.layers) do for _, b in ipairs(l.blocks) do if b.label == "Tutor" then n = n + 1 end end end
  end
  return n
end

t.describe("floating coach", function()
  t.it("floats a Coach viewer in the lab's active tab, never switching tabs", function()
    local d, f, s = setup()
    local active = f.view(lab(d)).active_window_id
    local wid, layer = where(f, d, s.viewer.block)
    t.eq(wid, active); t.eq(layer.kind, "floating")
    t.eq(f.view(lab(d)).active_window_id, active)
    t.ok(s.owned.blocks[s.viewer.block], "the coach owns its viewer")
  end)







  t.it("follows the learner to another tab, keeping the size and place they gave it", function()
    local d, f, s = setup()
    d:key("enter") -- builds the Lab tab (in the background)
    local _, layer = where(f, d, s.viewer.block)
    layer.bounds = { 0.1, 0.1, 0.5, 0.5 } -- the learner dragged it
    local old = s.viewer.block
    f.act_focus(lab(d), d.fx.A); d:event(lab(d), "client:app", { type = "active_window_changed" })
    local wid, nl = where(f, d, s.viewer.block)
    t.eq(wid, f.view(lab(d)).active_window_id, "now in the tab they switched to")
    t.eq(nl.bounds, { 0.1, 0.1, 0.5, 0.5 })
    t.ok(not where(f, d, old), "the old viewer is gone")
    t.eq(viewers(f, d), 1)
  end)

  t.it("comes back when the learner closes it (or the tab it was in)", function()
    local d, f, s = setup()
    f.act_close(lab(d), s.viewer.block); d:event(lab(d), "client:app", { type = "block_closed" })
    t.eq(viewers(f, d), 1)
    t.eq((where(f, d, s.viewer.block)), f.view(lab(d)).active_window_id)
  end)

  t.it("stays put when nothing moved (no churn on ordinary events)", function()
    local d, f, s = setup()
    local id = s.viewer.block
    d:event(lab(d), "client:app", ev()); d:event(lab(d), "client:app", ev())
    t.eq(s.viewer.block, id)
  end)

  t.it("never ticks a step by itself appearing, moving or closing", function()
    local d, f, s = setup()
    d:key("enter")
    t.eq(d:model().step.id, "split")
    f.act_focus(lab(d), d.fx.A); d:event(lab(d), "client:app", { type = "active_window_changed" })
    d:event(lab(d), nil, { type = "block_created" })
    f.act_close(lab(d), s.viewer.block); d:event(lab(d), "client:app", { type = "block_closed" })
    d:event(lab(d), nil, { type = "block_created" })
    t.eq(d:model().step.id, "split", "still waiting for a real split")
  end)





  t.it("q asks first; q again closes the tutorial, ⏎ stays", function()
    local d, f, s = setup()
    d:key("q")
    t.ok(not d.quit, "asks first"); t.eq(d:model().kind, "quit")
    d:key("enter"); t.ok(not d.quit); t.eq(d:model().mode, "intro")
    d:key("q"); d:key("q")
    t.ok(d.quit); t.eq(viewers(f, d), 0)
  end)

  t.it("q works during a step too (it asks first)", function()
    local d = setup()
    d:key("enter"); t.eq(d:model().mode, "step")
    d:key("q"); t.eq(d:model().kind, "quit"); d:key("q")
    t.ok(d.quit)
  end)

  t.it("menu → q closes the tutorial straight away", function()
    local d = setup()
    d:key("m"); d:key("q")
    t.ok(d.quit)
  end)

  t.it("tells the learner where it lives if the app isn't showing the lab yet; clears once it is", function()
    local d, f, s, tick = setup()
    tick(4); d:tick()
    t.ok((d:model().banner or ""):find("Tutor", 1, true), tostring(d:model().banner))
    f.act_owner(lab(d), s.viewer.block, "client:app")
    d:tick(); t.eq(d:model().banner, nil)
  end)

  t.it("asks for a second s before skipping (s is easy to type by accident)", function()
    local d = setup()
    d:key("enter"); d:key("s")
    t.eq(d:model().step.id, "split", "not skipped yet")
    t.ok((d:model().message or ""):find("s again", 1, true), tostring(d:model().message))
    d:key("s")
    t.eq(d:model().step.id, "look")
  end)
end)

t.describe("choose a chapter", function()
  local function two()
    local a = chapter(); local b = chapter(); b.id = "02-two"; b.title = "Second"
    return { a, b }
  end
  local function setup2()
    local f = fake.new(); local s = store_mod.default(); s.chapter = "01-test"
    local saved = 0
    local d = driver.new({ io = f, store = s, chapters = two(), save = function() saved = saved + 1 end, now = function() return 0 end })
    d:start()
    return d, f, s
  end

  t.it("store.go_to moves the saved position to a chapter's intro and keeps XP", function()
    local s = store_mod.default(); s.xp = 300; s.chapter = "02-two"; s.step = 4; s.phase = "quiz"; s.quiz_i = 2
    t.ok(store_mod.go_to(s, "01-test"))
    t.eq({ s.chapter, s.step, s.phase, s.quiz_i, s.xp }, { "01-test", 1, "intro", nil, 300 })
  end)

  t.it("menu → c lists the chapters; a letter jumps there", function()
    local d, f, s = setup2()
    d:key("m"); d:key("c")
    local m = d:model()
    t.eq(m.mode, "choose"); t.eq(#m.chapters, 2); t.eq(m.chapters[2].title, "Second")
    d:key("b")
    t.eq(d:model().mode, "intro"); t.eq(d:model().chapter_title, "Second"); t.eq(s.chapter, "02-two")
  end)

  t.it("⏎ on the chapter list changes nothing", function()
    local d, f, s = setup2()
    d:key("m"); d:key("c"); d:key("enter")
    t.eq(d:model().mode, "intro"); t.eq(s.chapter, "01-test")
  end)

  t.it("a goto command (from the palette) jumps, even mid-step", function()
    local d, f, s = setup2()
    d:key("enter"); t.eq(d:model().mode, "step")
    t.ok(d:command("goto 02-two"))
    t.eq(d:model().chapter_title, "Second"); t.eq(d:model().mode, "intro")
    t.eq(d:command("goto nope"), false)
  end)

  t.it("a close command (the palette's Close Tutor) closes the tutor, keeping progress", function()
    local d, f, s = setup2()
    d:key("enter")
    t.ok(d:command("close"))
    t.ok(d.quit, "the tutor closes")
    t.eq(s.viewer and s.viewer.block, nil, "its floating window is gone")
  end)

  t.it("the chapter list fits 48 columns", function()
    local d = setup2()
    d:key("m"); d:key("c")
    local render = require("lib.render")
    for line in (render.strip(render.screen(d:model(), 48)) .. "\n"):gmatch("(.-)\n") do
      t.ok(render.width(line) <= 48, line)
    end
  end)
end)

t.describe("after each step: what you did, on top of the next task", function()
  local function setup_s()
    local f = fake.new(); local s = store_mod.default()
    local ch = chapter(); ch.steps[1].learn = "Splitting gives one tab two terminals."; ch.steps[1].example = "A server left, its logs right."
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter")
    return d, f, s
  end

  t.it("the next task shows what was done, why, and an example; no ⏎ needed", function()
    local d, f = setup_s()
    f.act_split(lab(d), d.fx.A, "right", "x"); d:event(lab(d), "client:app", ev())
    local m = d:model()
    t.eq(m.mode, "step"); t.eq(m.step.id, "look")
    t.eq(m.done, { title = "Split", learn = "Splitting gives one tab two terminals.", example = "A server left, its logs right." })
    local plain = require("lib.render").strip(require("lib.render").screen(m, 48))
    local done_at, task_at = plain:find("✓ Split", 1, true), plain:find("Look", 1, true)
    t.ok(done_at and task_at and done_at < task_at, plain)
  end)
end)

t.describe("keys that land in the tutor's window", function()
  local function setup_r()
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end, now = function() return 0 end,
      viewer = { command = { "sh" } } })
    d:start(); d:key("enter")
    return d, f, s
  end

  t.it("⌘D in the tutor: the stray split goes, the learner's pane is split instead, and the step ticks", function()
    local d, f, s = setup_r()
    local before = 0; for _, w in ipairs(f.view(lab(d)).windows) do for _ in pairs(layout.rects(w)) do before = before + 1 end end
    f.act_split_floating(lab(d), s.viewer.block, "right"); d:event(lab(d), "client:app", ev())
    local _, layer = layout.find_block(f.view(lab(d)), s.viewer.block)
    t.eq(#layer.blocks, 1, "the tutor's window is just the tutor again")
    local after = 0; for _, w in ipairs(f.view(lab(d)).windows) do for _ in pairs(layout.rects(w)) do after = after + 1 end end
    t.eq(after, before + 1, "a real pane was split")
    d:event(lab(d), nil, ev())
    t.eq(d:model().step.id, "look", "and the split step ticked")
  end)

  t.it("a zoom of the tutor's window becomes a zoom of the learner's pane", function()
    local d, f, s = setup_r()
    local w = layout.window(f.view(lab(d)), f.view(lab(d)).active_window_id)
    w.zoomed_block_id = s.viewer.block
    d:event(lab(d), "client:app", ev())
    w = layout.window(f.view(lab(d)), f.view(lab(d)).active_window_id)
    t.ok(w.zoomed_block_id and w.zoomed_block_id ~= s.viewer.block, "a learner pane is zoomed instead")
    t.ok((d.flow.message or ""):find("zoomed your pane", 1, true), tostring(d.flow.message))
  end)
end)

t.describe("the app reconnecting", function()
  local function reopen_chapter()
    local check = require("lib.check")
    return { id = "re", tier = 1, title = "Reopen", intro = { "x" }, steps = {
      { id = "reopen", kind = "unkillable", title = "Quit Rex, then open it again", app = "⌘Q", why = "w", xp = 40, hint = "h",
        also_confirm = true, server = { client_joined = true }, pass = check.app_joined },
      { id = "after", kind = "after", title = "After", app = "⌘/", why = "w", xp = 10, hint = "h", self_report = true },
    }, quiz = {} }
  end
  local function setup_r()
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { reopen_chapter() }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter")
    return d, f, s
  end

  t.it("ticks the 'quit and reopen' step when the Rex app connects again", function()
    local d, f = setup_r()
    t.eq(d:wants_server("client_joined", { payload = { client = { client_id = "client:new", info = { kind = "cli" } } } }), false, "a CLI joining isn't the app")
    local ev = { payload = { client = { client_id = "client:new-app", info = { kind = "app" } } } }
    t.ok(d:wants_server("client_joined", ev))
    d:server_event("client_joined", ev)
    t.eq(d:model().step.id, "after"); t.eq(d.flow.tick.via, "app")
  end)

  t.it("the event that passes one step can't pass the next (it arms on the view alone)", function()
    local f = fake.new(); local s = store_mod.default()
    local ch = reopen_chapter(); ch.steps[2] = { id = "again", kind = "again", title = "Again", app = "⌘Q", why = "w", xp = 10,
      hint = "h", server = { client_joined = true }, pass = require("lib.check").app_joined }
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter")
    local ev = { payload = { client = { client_id = "client:a2", info = { kind = "app" } } } }
    d:server_event("client_joined", ev)
    t.eq(d:model().step.id, "again", "first passed, second armed")
    d:server_event("client_joined", ev)
    t.ok(d.flow.engine:done(), "second passes on its own event")
  end)

  t.it("wants no server events when the step doesn't need them", function()
    local d = setup_r()
    d.flow.engine:seek(2)
    t.eq(d:wants_server("client_joined", { payload = { client = { info = { kind = "app" } } } }), false)
  end)
end)

t.describe("never switching tabs for the learner", function()
  local function setup_go(ch)
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end,
      viewer = { command = { "sh" } } })
    d:start()
    return d, f, s
  end

  t.it("the boss waits for a tab the learner opens; an existing tab with the layout doesn't count", function()
    local ch = { id = "b", tier = 1, title = "B", intro = { "x" }, steps = {}, quiz = {},
      boss = { goal = "Stack two", skeleton = "V(x,x)", target_seconds = 30, xp = 10 } }
    local d, f = setup_go(ch)
    local home = f.view(d.ids.lab).windows[1]
    local hb; for id in pairs(layout.rects(home)) do hb = id end
    f.act_split(d.ids.lab, hb, "below", "x") -- Home already stacks two
    d:key("enter")
    t.eq(d:model().mode, "boss")
    t.eq(f.view(d.ids.lab).active_window_id, home.window_id, "still on the learner's tab")
    d:event(d.ids.lab, "client:app", ev())
    t.eq(d:model().mode, "boss", "an old tab doesn't count")
    local _, nb = f.act_new_window(d.ids.lab, "mine", "x")
    f.act_split(d.ids.lab, nb, "below", "x"); d:event(d.ids.lab, "client:app", ev())
    t.eq(d:model().mode, "celebrate")
  end)
end)

t.describe("practice tabs appear when they're needed", function()
  local function lazy_chapter()
    local c = chapter()
    c.fixture = { { name = "A", kind = "window", window_label = "Lab", label = "A", at = "split2" } }
    c.steps[1].pass = function(ctx) return ctx.view.windows[1].zoomed_block_id ~= nil end -- zoom Home's pane
    c.steps[1].on_arm = nil
    c.steps[3].setup = "I've opened a new tab called Lab. Click it, then click pane A."
    return c
  end
  local function tabs(f, d) local n = 0; for _ in ipairs(f.view(d.ids.lab).windows) do n = n + 1 end; return n end

  t.it("starts with one tab; the step that needs a tab gets it, without ticking itself", function()
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { lazy_chapter() }, save = function() end,
      now = function() return 0 end, viewer = { command = { "sh" } } })
    d:start(); d:key("enter")
    t.eq(tabs(f, d), 1, "just Home")
    local home = f.view(d.ids.lab).windows[1]
    f.act_zoom(d.ids.lab, home.focused_block_id, true); d:event(d.ids.lab, "client:app", ev())
    t.eq(d:model().step.id, "look"); t.eq(tabs(f, d), 1, "still just Home")
    d:key("enter") -- confirm 'look'; split2 needs pane A
    t.eq(d:model().step.id, "split2")
    t.eq(tabs(f, d), 2, "the Lab tab appeared")
    local w = layout.window(f.view(d.ids.lab), f.view(d.ids.lab).active_window_id)
    t.eq(w.label, "Home", "the tutor doesn't switch tabs; the step says to click Lab")
    d:event(d.ids.lab, nil, { type = "block_created" })
    t.eq(d:model().step.id, "split2", "making the tab didn't tick the step")
    f.act_split(d.ids.lab, d.fx.A, "right", "x"); d:event(d.ids.lab, "client:app", ev())
    t.ok(d.flow.engine:done(), "a real split does")
  end)
end)

t.describe("following the app, not the command line", function()
  -- rex run and rex window new make their tab the server's active tab, but the app doesn't switch
  -- to it, and their events name no client. The app claims the panes of the tab it shows, so the
  -- tutor moves to a newly active tab only once the app has claimed a pane in it.
  local function setup3()
    local f = fake.new(); local s = store_mod.default()
    local ch = { id = "01-test", tier = 1, title = "T", intro = { "Hi" }, fixture = {}, quiz = {},
      steps = { { id = "x", kind = "x", title = "Wait", app = "⌘/", why = "w", xp = 1, hint = "h", self_report = true } } }
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end,
      viewer = { command = { "sh" } } })
    d:start()
    return d, f, s
  end
  local function tab_of_viewer(f, d, s) local w = layout.find_block(f.view(d.ids.lab), s.viewer.block); return w and w.window_id end

  t.it("a tab made by a rex command doesn't move the tutor at all", function()
    local d, f, s = setup3()
    local home = tab_of_viewer(f, d, s)
    f.act_cli_window(d.ids.lab, "made by rex run", "shell")
    d:event(d.ids.lab, nil, { type = "window_created" })
    t.eq(tab_of_viewer(f, d, s), home)
    d:event(d.ids.lab, nil, { type = "session_view_changed" })
    t.eq(tab_of_viewer(f, d, s), home, "still")
  end)

  t.it("a tab the learner opens in the app (⌘T) takes the tutor with it", function()
    local d, f, s = setup3()
    local wid = f.act_new_window(d.ids.lab, "new", "shell")
    d:event(d.ids.lab, "client:app", { type = "window_created" })
    t.eq(tab_of_viewer(f, d, s), wid)
  end)

  t.it("clicking into a tab the app hadn't shown yet: the tutor follows once the app claims it", function()
    local d, f, s = setup3()
    local home = tab_of_viewer(f, d, s)
    local wid, b = f.act_cli_window(d.ids.lab, "made by rex run", "shell")
    d:event(d.ids.lab, nil, { type = "window_created" })
    t.eq(tab_of_viewer(f, d, s), home)
    f.act_owner(d.ids.lab, b, "client:app") -- the learner clicked it: the app shows it now
    d:event(d.ids.lab, nil, { type = "block_owner_changed", payload = { block_id = b, owner = "client:app" } })
    t.eq(tab_of_viewer(f, d, s), wid)
  end)

  t.it("if ⌥⌘↩ docks the tutor into the layout, it floats itself again and says so", function()
    local d, f, s = setup3()
    local _, layer = layout.find_block(f.view(d.ids.lab), s.viewer.block)
    layer.kind = "tiled" -- as if it had been docked
    d:event(d.ids.lab, "client:app", { type = "session_view_changed" })
    local _, l2 = layout.find_block(f.view(d.ids.lab), s.viewer.block)
    t.eq(l2.kind, "floating")
    t.ok((d.flow.message or ""):find("floating", 1, true), tostring(d.flow.message))
  end)
end)
