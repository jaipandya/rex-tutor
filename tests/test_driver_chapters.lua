-- The real chapters driven through the real driver (not predicates alone), against the fake.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local layout = require("lib.layout")
local index = require("chapters.index")

local function find_chapter(id) for _, ch in ipairs(index.load()) do if ch.id == id then return ch end end end

local function setup(chapter_id, opts)
  opts = opts or {}
  local f = fake.new()
  local s = opts.store or store_mod.default()
  s.chapter = chapter_id
  local saved = {}
  local d = driver.new({ io = f, store = s, chapters = { find_chapter(chapter_id), find_chapter("02-tabs") },
    save = function(st) saved[#saved + 1] = rex.json.encode(st) end, now = function() return 0 end })
  d:start()
  return d, f, s, saved
end
local ev = { type = "session_view_changed" }
local function lab(d) return d.ids.lab end
local function title(d) return d:model().step and d:model().step.title end
local function panes(f, d) for _, w in ipairs(f.view(lab(d)).windows) do if w.label == "Panes" then return w end end end
local function other_than(w, id) for b in pairs(layout.rects(w)) do if b ~= id then return b end end end

-- Walk Chapter 1 to the "Close one pane" step.
local function to_close_step(d, f)
  d:key("enter")
  local A = d.fx.A
  f.act_split(lab(d), A, "right", "shell"); d:event(lab(d), "client:cli", ev)
  f.act_split(lab(d), A, "below", "shell"); d:event(lab(d), "client:cli", ev)
  f.act_focus(lab(d), other_than(panes(f, d), panes(f, d).focused_block_id)); d:event(lab(d), "client:cli", ev)
  f.act_zoom(lab(d), panes(f, d).focused_block_id, true); d:event(lab(d), "client:cli", ev)
  f.act_zoom(lab(d), panes(f, d).focused_block_id, false); d:event(lab(d), "client:cli", ev)
  return A
end

t.describe("driver + real chapters", function()
  t.it("closing pane A on 'Close one pane' passes the step (no missing-pane notice)", function()
    local d, f = setup("01-panes")
    local A = to_close_step(d, f)
    t.eq(title(d), "Close one pane")
    f.act_close(lab(d), A); d:event(lab(d), "client:app", { type = "block_closed" })
    t.eq(d:model().mode, "step", "no notice")
    t.eq(title(d), "Bring the pane back")
  end)

  t.it("rebuilding a missing pane keeps the learner's other panes and doesn't duplicate the tab", function()
    local d, f = setup("01-panes")
    d:key("enter")
    local A = d.fx.A
    local B = f.act_split(lab(d), A, "right", "mine"); d:event(lab(d), "client:cli", ev)
    f.act_close(lab(d), A); d:event(lab(d), "client:app", { type = "block_closed" })
    t.eq(d:model().kind, "missing_fixture")
    d:key("enter")
    local n = 0; for _, w in ipairs(f.view(lab(d)).windows) do if w.label == "Panes" then n = n + 1 end end
    t.eq(n, 1, "one Panes tab")
    local rects = layout.rects(panes(f, d))
    t.ok(rects[B], "the learner's pane survived")
    t.ok(rects[d.fx.A], "A is back, in the Panes tab")
  end)

  t.it("closing the tab that holds pane T on 'close a tab' passes the step", function()
    local d, f = setup("02-tabs")
    d:key("enter")
    f.act_new_window(lab(d), "shell", "shell"); d:event(lab(d), "client:cli", ev)
    f.act_rename_block(lab(d), d.fx.HELLO, "visited"); d:event(lab(d), "client:cli", ev) -- the Hello tab got focus
    t.eq(title(d), "A tab or a session?"); d:key("enter") -- a reading page
    f.act_rename_window(lab(d), f.view(lab(d)).windows[1].window_id, "Notes"); d:event(lab(d), "client:cli", ev)
    t.ok(d.fx.M and d.fx.T, "the Mover and Target tabs appeared for the move step")
    local tw; for _, w in ipairs(f.view(lab(d)).windows) do if w.label == "Target" then tw = w end end
    f.act_move(lab(d), d.fx.M, "right", d.fx.T); d:event(lab(d), "client:cli", ev)
    t.eq(title(d), "Swap panes M and T")
    f.act_swap(lab(d), d.fx.M, d.fx.T); d:event(lab(d), "client:app", ev)
    t.eq(title(d), "Make one pane bigger")
    f.act_resize(lab(d), d.fx.M, 0.7); d:event(lab(d), "client:app", ev)
    t.eq(title(d), "Close a tab you don't need")
    f.act_close_window(lab(d), tw.window_id); d:event(lab(d), "client:app", { type = "window_closed" })
    t.eq(d:model().mode, "step", "no notice")
    t.eq(title(d), "Challenge: a tab named Logs with two panes")
  end)
end)

t.describe("driver + real chapters: Sessions", function()
  local function first_pane(f, d) for _, w in ipairs(f.view(lab(d)).windows) do for id in pairs(layout.rects(w)) do return id end end end

  t.it("walks the whole chapter: rex ls, rex new, visit, read, rex kill", function()
    local d, f, s = setup("04-sessions")
    f.other_sessions = { "practice" } -- the learner already has one called practice
    d:key("enter")
    t.eq(title(d), "List every session")
    d:poll()
    f.act_print(lab(d), first_pane(f, d), "$ rex ls\nLABEL   ID\nTutor  1\n"); d:poll()
    t.eq(title(d), "Make a session called practice-2", "a name nobody uses")
    f.act_new_session("practice-3"); d:server_event("session_created", {})
    t.eq(d:model().step.id, "make", "another name isn't taken")
    local id = f.act_new_session("practice-2"); d:server_event("session_created", {})
    t.eq(s.owned.sessions.practice, id)
    t.eq(title(d), "Visit practice-2, then come back")
    d:key("enter")
    t.eq(title(d), "Sessions keep running"); d:key("enter")
    t.eq(title(d), "Close the practice-2 session")
    f.act_destroy(id); d:server_event("session_destroyed", {})
    t.eq(d:model().mode, "quiz_intro")
  end)

  t.it("after a restart mid-chapter, still knows which session to close", function()
    local d, f, s = setup("04-sessions")
    d:key("enter"); d:poll()
    f.act_print(lab(d), first_pane(f, d), "LABEL ID\n"); d:poll()
    local id = f.act_new_session("practice"); d:server_event("session_created", {})
    d:key("enter"); d:key("enter")
    t.eq(d:model().step.id, "close")
    -- relaunch from what was saved
    local d2 = driver.new({ io = f, store = s, chapters = { find_chapter("04-sessions") }, save = function() end, now = function() return 0 end })
    d2:start()
    t.eq(d2:model().step.id, "close"); t.eq(d2:model().step.title, "Close the practice session")
    f.act_destroy(id); d2:server_event("session_destroyed", {})
    t.eq(d2:model().mode, "quiz_intro")
  end)
end)

t.describe("driver + real chapters: Running things", function()
  t.it("walks it: rex run makes a tab, send / send-key / capture show up in the right panes", function()
    local d, f = setup("05-running")
    d:key("enter")
    t.eq(title(d), "Start a program in a new tab")
    f.act_new_window(lab(d), "ls", "shell"); d:event(lab(d), "client:cli", { type = "window_created" })
    t.eq(title(d), "Steering one pane from another"); d:key("enter")
    t.ok(title(d):find("^Type into notes, without leaving"), title(d)); t.ok(d.fx.NOTES and d.fx.SECRET, "Workbench built")
    d:poll()
    f.act_print(lab(d), d.fx.NOTES, "❯ echo $((6*7))"); d:poll()
    t.ok(title(d):find("^Press ⏎ in notes, still from"), title(d)); d:poll()
    f.act_print(lab(d), d.fx.NOTES, "\n42\n"); d:poll()
    t.ok(title(d):find("^Read the secret pane, still from"), title(d)); d:poll()
    local home
    for _, w in ipairs(f.view(lab(d)).windows) do if w.label == "Home" then for id in pairs(layout.rects(w)) do home = id end end end
    f.act_print(lab(d), home, "  The secret word is: velociraptor\n"); d:poll()
    t.eq(title(d), "Waiting for a program to finish"); d:key("enter")
    t.eq(d:model().mode, "quiz_intro")
  end)
end)

t.describe("driver + real chapters: Floating panes", function()
  t.it("walks it: float, minimise, restore, new, read, close", function()
    local d, f = setup("06-floating")
    d:key("enter")
    t.eq(title(d), "Float a pane"); t.ok(d.fx.L and d.fx.R, "the Float tab is built")
    f.act_float(lab(d), d.fx.R); d:event(lab(d), "client:app", ev)
    t.eq(d.overlay, nil, "a floated practice pane isn't 'missing'")
    t.eq(title(d), "Minimize it")
    f.act_layer_state(lab(d), d.fx.R, "minimized"); d:event(lab(d), "client:app", ev)
    t.eq(title(d), "Bring it back")
    f.act_layer_state(lab(d), d.fx.R, "normal"); d:event(lab(d), "client:app", ev)
    t.eq(title(d), "Open a new floating pane")
    local nb = f.act_new_floating(lab(d)); d:event(lab(d), "client:app", ev)
    t.eq(title(d), "Split or float?"); d:key("enter")
    t.eq(title(d), "Close a floating pane")
    f.act_close(lab(d), nb); d:event(lab(d), "client:app", ev)
    t.eq(d:model().mode, "quiz_intro")
  end)
end)

t.describe("driver + real chapters: Tier 3", function()
  local function home(f, d) for _, w in ipairs(f.view(lab(d)).windows) do if w.label == "Home" then for id in pairs(layout.rects(w)) do return id end end end end

  t.it("The server: read, rex server status, rex client ls, read", function()
    local d, f = setup("07-server")
    d:key("enter"); t.eq(title(d), "Two halves"); d:key("enter")
    t.eq(title(d), "Ask the server about itself"); d:poll()
    f.act_print(lab(d), home(f, d), "❯ rex server status\nversion: 1.0.1\nlistener: unix:///x\n"); d:poll()
    t.eq(title(d), "See who's connected"); d:poll()
    f.act_print(lab(d), home(f, d), "LABEL CLIENT KIND PRINCIPAL AGE ID\n"); d:poll()
    t.eq(title(d), "Why it's built this way"); d:key("enter")
    t.eq(d:model().mode, "quiz_intro")
  end)

  t.it("Agents: the pretend agent's 'All done.' in the Builder tab ticks the watch step", function()
    local d, f = setup("09-agents")
    d:key("enter"); d:poll()
    f.act_print(lab(d), home(f, d), "Claude Code (found)\n"); d:poll()
    t.eq(title(d), "Set up your agents, if you'd like"); d:key("enter")
    t.eq(title(d), "How agents use Rex"); d:key("enter")
    t.eq(title(d), "Watch an agent work"); t.ok(d.fx.BUILDER, "Builder tab built"); d:poll()
    f.act_print(lab(d), home(f, d), "All done.\n"); d:poll()
    t.eq(title(d), "Watch an agent work", "only the Builder pane counts")
    f.act_print(lab(d), d.fx.BUILDER, "\n  All done.\n"); d:poll()
    t.eq(title(d), "When Rex restarts")
  end)
end)

t.describe("driver + real chapters: Tier 4", function()
  local function home(f, d) for _, w in ipairs(f.view(lab(d)).windows) do if w.label == "Home" then for id in pairs(layout.rects(w)) do return id end end end end

  t.it("Your first script: one-liner, layout script, with an argument, the API list", function()
    local d, f = setup("10-script")
    d:key("enter"); d:poll()
    f.act_print(lab(d), home(f, d), "❯ rex do -e 'return 6*7'\n42\n"); d:poll()
    t.eq(title(d), "Run a script that builds a tab")
    t.ok(d:model().step.cli:find("layout.lua", 1, true))
    f.act_new_window(lab(d), "Dev", "editor"); d:event(lab(d), "client:cli", { type = "window_created" })
    t.eq(title(d), "Run it again, naming the tab Work")
    f.act_new_window(lab(d), "Work", "editor"); d:event(lab(d), "client:cli", { type = "window_created" })
    t.eq(title(d), "List everything a script can ask the server"); d:poll()
    f.act_print(lab(d), home(f, d), "session.new_window  Create a window\n"); d:poll()
    t.eq(d:model().mode, "quiz_intro")
  end)

  t.it("Reacting to events: Listening, then a numbered tab", function()
    local d, f = setup("12-events")
    d:key("enter"); d:poll()
    f.act_print(lab(d), home(f, d), "Listening. Press ⌘T to open a tab; Ctrl-C to stop.\n"); d:poll()
    t.eq(title(d), "Open a tab and watch it get a name")
    local wid = f.act_new_window(lab(d), "shell", "shell"); d:event(lab(d), "client:app", { type = "window_created" })
    t.eq(title(d), "Open a tab and watch it get a name", "not until the script names it")
    f.act_rename_window(lab(d), wid, "Tab 1"); d:event(lab(d), "client:cli", ev)
    t.eq(title(d), "Stop the script")
  end)
end)

t.describe("saying exactly where to type", function()
  t.it("Running things names the learner's tab, and stays with it after rex run", function()
    local f = fake.new(); local s = store_mod.default(); s.chapter = "05-running"
    local d = driver.new({ io = f, store = s, chapters = { find_chapter("05-running") }, save = function() end,
      now = function() return 0 end, viewer = { command = { "sh" } } })
    d:start(); d:key("enter")
    f.act_cli_window(lab(d), "ls", "shell"); d:event(lab(d), nil, { type = "window_created" }) -- rex run's tab
    t.eq(title(d), "Steering one pane from another"); d:key("enter")
    t.eq(title(d), "Type into notes, without leaving the Home tab")
    local text = require("lib.render").strip(require("lib.render").screen(d:model(), 48, 40))
    t.ok(text:find("Don't go there", 1, true) and text:find("Home tab, beside me", 1, true), text)
  end)
end)

t.describe("the tutor moving isn't a floating pane", function()
  t.it("clicking into the Float tab (the tutor follows) doesn't tick 'Float a pane'", function()
    local f = fake.new(); local s = store_mod.default(); s.chapter = "06-floating"
    f.snapshot_views = true
    local d = driver.new({ io = f, store = s, chapters = { find_chapter("06-floating") }, save = function() end,
      now = function() return 0 end, viewer = { command = { "sh" } } })
    d:start(); d:key("enter")
    t.eq(title(d), "Float a pane")
    local float_tab
    for _, w in ipairs(f.view(lab(d)).windows) do if w.label == "Float" then float_tab = w.window_id end end
    f.act_focus_window(lab(d), float_tab) -- the learner clicks the Float tab; the app shows it
    d:event(lab(d), "client:app", { type = "active_window_changed" })
    local w = layout.find_block(f.view(lab(d)), s.viewer.block)
    t.eq(w.window_id, float_tab, "the tutor followed")
    t.eq(title(d), "Float a pane", "and that didn't count as floating a pane")
  end)
end)
