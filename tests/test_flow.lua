local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local layout = require("lib.layout")
local store_mod = require("lib.store")

-- Helpers for the synthetic chapter.
local function lab_win(ctx, name)
  for _, w in ipairs(ctx.view.windows) do
    if layout.rects(w)[ctx.lab[name]] then return w end
  end
end
local function count(w) local n = 0; for _ in pairs(layout.rects(w)) do n = n + 1 end; return n end

local function chapter(id)
  return {
    id = id or "01-test", tier = 1, title = "Test chapter", intro = { "Hello" },
    fixture = { { name = "A", kind = "window", window_label = "Lab", label = "A" } },
    steps = {
      { id = "split", kind = "split_right", title = "Split", app = "⌘D", cli = "rex split", why = "w", xp = 20, hint = "h",
        pass = function(ctx) local w = lab_win(ctx, "A"); return w and count(w) >= 2 end },
      { id = "zoom", kind = "zoom", title = "Zoom", app = "⇧⌘↩", cli = "rex zoom --on", why = "w", xp = 20, hint = "h",
        pass = function(ctx) local w = lab_win(ctx, "A"); return w and w.zoomed_block_id ~= nil end },
      { id = "unzoom", kind = "unzoom", title = "Unzoom", app = "⇧⌘↩", cli = "rex zoom --off", why = "w", xp = 20, hint = "h",
        pass = function(ctx) local w = lab_win(ctx, "A"); return w and w.zoomed_block_id == nil end },
      { id = "sidebar", kind = "sidebar", title = "Toggle the sidebar", app = "⌘/", why = "w", xp = 10, hint = "h", self_report = true },
    },
    quiz = {
      { id = "t.q1", chapter = id or "01-test", format = "recall", prompt = "Zoom key?", answer = "⇧⌘↩",
        choices = { "⌘D", "⇧⌘↩", "⌘T", "⌘K" }, why = "zoom" },
      { id = "t.q2", chapter = id or "01-test", format = "predict", prompt = "What happens?", choices = { "x", "y" }, correct = 1, why = "x" },
    },
    boss = { goal = "Stack two panes", skeleton = "V(x,x)", target_seconds = 60, xp = 100,
 },
    reflect = { mastered = { "split", "zoom" } },
  }
end

local function setup(opts)
  opts = opts or {}
  local f = fake.new()
  local s = store_mod.default()
  if opts.step then s.chapter = "01-test"; s.step = opts.step end
  local clock = 1000
  local d = driver.new({ io = f, store = s, chapters = opts.chapters or { chapter() }, save = function() end,
    now = function() return clock end, path = "/dev/null" })
  d:start()
  return d, f, s, function(n) clock = clock + n end
end

local function lab(d) return d.ids.lab end
local function ev(type_) return { type = type_ or "session_view_changed" } end

-- Drive the synthetic chapter's steps through learner actions on the fake.
local function do_steps(d, f)
  local A = d.fx.A
  local B = f.act_split(lab(d), A, "right", "B"); d:event(lab(d), "client:app", ev())
  f.act_zoom(lab(d), A, true); d:event(lab(d), "client:cli", ev())
  f.act_zoom(lab(d), A, false); d:event(lab(d), "client:cli", ev())
  d:key("enter") -- self-report sidebar
end

t.describe("flow via driver", function()
  t.it("skips the warm-up when nothing is due and starts with the intro", function()
    local d = setup()
    t.eq(d:model().mode, "intro")
  end)

  t.it("builds the chapter's fixture without stealing the active tab", function()
    local d, f = setup()
    d:key("enter")
    local v = f.view(lab(d))
    t.ok(d.fx.A, "fixture A built")
    t.eq(v.active_window_id, v.windows[1].window_id, "Home stays active")
  end)

  t.it("runs a whole chapter: steps, quiz, boss, reflect — saving after every step", function()
    local saves = 0
    local f = fake.new()
    local s = store_mod.default()
    s.chapter = "01-test"
    local clock = 0
    local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() saves = saves + 1 end,
      now = function() return clock end, path = "/dev/null" })
    d:start(); d:key("enter")
    t.eq(d:model().mode, "step")
    do_steps(d, f)
    t.ok(saves >= 4, "saved after each of 4 steps (got " .. saves .. ")")
    t.eq(d:model().mode, "quiz_intro"); d:key("enter") -- "Quick check"
    -- quiz 1: recall, typed answer
    t.eq(d:model().mode, "quiz")
    for ch in ("shift cmd enter"):gmatch(".") do d:key(ch == " " and "space" or ch) end
    d:key("enter")
    t.eq(d:model().mode, "feedback"); t.eq(d:model().correct, true); d:key("enter")
    -- quiz 2: choice
    d:key("a"); t.eq(d:model().correct, true); d:key("enter")
    -- boss
    t.eq(d:model().mode, "boss")
    clock = clock + 30
    local _, nb = f.act_new_window(lab(d), "mine", "x")
    f.act_split(lab(d), nb, "below", "x"); d:event(lab(d), "client:app", ev())
    t.eq(d:model().mode, "celebrate")
    d:key("enter")
    t.eq(s.done_chapters[#s.done_chapters], "01-test")
    t.eq(s.stars["01-test"], 1, "marked done")
    t.ok(s.leitner["t.q1"] and s.leitner["t.q1"].box == 2, "quiz answers recorded in Leitner box 2")
  end)

  t.it("ignores a busy machine: 500 events from other sessions fetch no view and pass nothing", function()
    local d, f = setup()
    d:key("enter")
    local before = f.calls.view
    for i = 1, 500 do d:event("session:other-" .. (i % 10), "client:app", ev("block_created")) end
    t.eq(f.calls.view, before)
    t.eq(d.flow.engine:index(), 1)
  end)



  t.it("notices a deleted fixture, offers a rebuild, and rebuilds on ⏎", function()
    local d, f = setup()
    d:key("enter")
    local old = d.fx.A
    f.act_close(lab(d), old); d:event(lab(d), "client:app", ev("block_closed"))
    t.eq(d:model().mode, "notice"); t.eq(d:model().kind, "missing_fixture")
    d:key("enter")
    t.ok(d.fx.A and d.fx.A ~= old, "rebuilt with a new pane")
    t.eq(d:model().mode, "step")
  end)

  t.it("recreates the lab session if the learner deletes it, then rebuilds on ⏎", function()
    local d, f = setup()
    d:key("enter")
    local old = lab(d)
    f.act_destroy(old)
    d:event(old, nil, ev("session_destroyed"))
    t.eq(d:model().mode, "notice"); t.eq(d:model().kind, "missing_fixture")
    t.ok(lab(d) ~= old, "a new lab session exists")
    d:key("enter")
    t.ok(f.view(lab(d)).windows[2], "fixture tab rebuilt in the new lab")
    t.eq(d:model().mode, "step")
  end)

  t.it("goes straight from the intro to the quiz when a chapter has no steps", function()
    local ch = chapter("09-nosteps"); ch.steps = {}
    local d = setup({ chapters = { ch } })
    d:key("enter")
    t.eq(d:model().mode, "quiz")
  end)

  t.it("accepts any of several boss layouts", function()
    local ch = chapter(); ch.steps = {}; ch.quiz = {}; ch.boss.skeleton = { "H(x,x)", "V(x,x)" }
    local d, f = setup({ chapters = { ch } })
    d:key("enter")
    t.eq(d:model().mode, "boss")
    local _, nb = f.act_new_window(lab(d), "mine", "x")
    f.act_split(lab(d), nb, "right", "x"); d:event(lab(d), "client:app", ev())
    t.eq(d:model().mode, "celebrate")
  end)

  t.it("resumes at the saved step", function()
    local d = setup({ step = 3 })
    t.eq(d:model().mode, "step")
    t.eq(d:model().step.title, "Unzoom")
  end)

  t.it("turns a recall question into choices after two misses", function()
    local d, f = setup()
    d:key("enter"); do_steps(d, f)
    d:key("x"); d:key("enter"); d:key("enter") -- two empty/wrong tries
    t.eq(d:model().item.format, "choice")
  end)

  t.it("serves at most 8 due items in review mode", function()
    local d, f, s = setup()
    local items = {}
    for i = 1, 10 do
      local id = "r" .. i
      items[#items + 1] = { id = id, chapter = "00-x", format = "predict", prompt = "p", choices = { "a", "b" }, correct = 1, why = "w" }
      s.leitner[id] = { box = 1, seen = 0 }
    end
    s.done_chapters = { "00-x" }
    d:add_items(items)
    d:key("m"); d:key("r")
    local served = 0
    while d:model().mode == "quiz" do
      served = served + 1
      d:key("a"); d:key("enter")
    end
    t.eq(served, 8)
  end)

  t.it("says 'Nothing due' when review has nothing to serve", function()
    local d = setup()
    d:key("m"); d:key("r")
    t.eq(d:model().mode, "notice"); t.eq(d:model().text, "Nothing due — nice!")
  end)

  t.it("gives hints for free and records skips", function()
    local d, f, s = setup()
    d:key("enter")
    d:key("h")
    t.eq(d:model().hint, "h"); t.eq(s.stats.hints, 1)
    d:key("s"); d:key("s")
    t.eq(d:model().step.title, "Zoom"); t.eq(s.stats.skips, 1)
  end)
end)

t.describe("resume (Review Focus #4)", function()
  local function clone(s) return rex.json.decode(rex.json.encode(s)) end
  local function relaunch(f, s, chapters)
    local d = driver.new({ io = f, store = s, chapters = chapters, save = function() end, now = function() return 0 end })
    d:start()
    return d
  end

  t.it("restarting mid-quiz resumes at the same question without re-awarding the steps", function()
    local saved
    local f = fake.new(); local s = store_mod.default(); s.chapter = "01-test"
    local chapters = { chapter() }
    local d = driver.new({ io = f, store = s, chapters = chapters, save = function(st) saved = clone(st) end, now = function() return 0 end })
    d:start(); d:key("enter"); do_steps(d, f)
    d:key("enter") -- past "Quick check"
    for ch in ("shift cmd enter"):gmatch(".") do d:key(ch == " " and "space" or ch) end
    d:key("enter"); d:key("enter")
    local d2 = relaunch(f, saved, chapters)
    t.eq(d2:model().mode, "quiz"); t.eq(d2:model().n, 2)
    t.eq(#saved.done_chapters, 0, "the chapter isn't marked done by relaunching")
  end)

  t.it("quitting at the next chapter's intro relaunches there, not in the finished chapter", function()
    local saved
    local f = fake.new(); local s = store_mod.default(); s.chapter = "01-test"
    local ch1, ch2 = chapter("01-test"), chapter("02-next")
    ch1.quiz = {}; ch1.boss = nil
    local d = driver.new({ io = f, store = s, chapters = { ch1, ch2 }, save = function(st) saved = clone(st) end, now = function() return 0 end })
    d:start(); d:key("enter"); do_steps(d, f)
    t.eq(d:model().mode, "celebrate"); d:key("enter")
    t.eq(d:model().mode, "intro"); d:key("q"); d:key("q")
    t.ok(d.quit, "quit")
    local d2 = relaunch(f, saved, { ch1, ch2 })
    t.eq(d2:model().mode, "intro"); t.eq(d2:model().chapter_title, ch2.title)
    t.eq(saved.chapter, "02-next")
  end)

  t.it("restarting mid-steps keeps the existing practice panes instead of rebuilding them", function()
    local saved
    local f = fake.new(); local s = store_mod.default(); s.chapter = "01-test"
    local chapters = { chapter() }
    local d = driver.new({ io = f, store = s, chapters = chapters, save = function(st) saved = clone(st) end, now = function() return 0 end })
    d:start(); d:key("enter")
    local A = d.fx.A
    local B = f.act_split(lab(d), A, "right", "B"); d:event(lab(d), "client:app", ev())
    local d2 = relaunch(f, saved, chapters)
    t.eq(d2.fx.A, A, "same pane A")
    t.eq(d2:model().step.title, "Zoom")
    local n = 0; for _ in pairs(layout.rects(f.view(lab(d2)).windows[2])) do n = n + 1 end
    t.eq(n, 2, "the learner's split is still there")
  end)

  t.it("relaunching after the last chapter shows the skill map instead of replaying it", function()
    local f = fake.new(); local s = store_mod.default()
    s.chapter, s.phase, s.done_chapters = "01-test", "done", { "01-test" }
    local d = relaunch(f, s, { chapter() })
    t.eq(d:model().mode, "finale")
  end)

  t.it("with everything done, a celebration: what you can do now, and what's next", function()
    local f = fake.new(); local s = store_mod.default()
    s.chapter, s.phase, s.done_chapters = "01-test", "done", { "01-test" }
    s.stars["01-test"] = 3
    local d = relaunch(f, s, { chapter() })
    local m = d:model()
    t.eq(m.mode, "finale")
    local render = require("lib.render")
    local text = render.strip(render.screen(m, 48, 60))
    t.ok(text:find("You did it!", 1, true), text)
    t.ok(text:find("You finished the Rex tutorial", 1, true), text)
    t.ok(text:find("You can now", 1, true), text)
    t.ok(not text:find("Continue", 1, true), text)
    t.ok(text:find("review", 1, true) and text:find("close the tutor", 1, true), text)
    for line in (text .. "\n"):gmatch("(.-)\n") do t.ok(render.width(line) <= 48, line) end
    d:key("enter"); t.eq(d:model().mode, "finale", "⏎ has nowhere to go")
    d:key("c"); t.eq(d:model().mode, "choose")
  end)

  t.it("the map from the menu goes back to the tutorial", function()
    local f = fake.new(); local s = store_mod.default(); s.chapter = "01-test"
    local d = relaunch(f, s, { chapter() })
    d:key("m"); d:key("p")
    local render = require("lib.render")
    t.ok(render.strip(render.screen(d:model(), 48, 40)):find("Back to the tutorial", 1, true))
    d:key("enter"); t.ok(d:model().mode ~= "map")
  end)

  t.it("credits the app after it restarts under a new process (I5)", function()
    local f = fake.new(); local s = store_mod.default(); s.chapter = "01-test"
    local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter")
    f.apps = { [300] = true }; f.cids["client:new-app"] = 300
    f.act_split(lab(d), d.fx.A, "right", "B"); d:event(lab(d), "client:new-app", ev())
    t.eq(d:model().tick.via, "app")
  end)

  t.it("tells the learner when a step is already true at the start", function()
    local ch = chapter(); ch.steps[1].pass = function() return true end
    local d = setup({ chapters = { ch } })
    d:key("enter")
    t.ok((d:model().message or ""):find("already", 1, true), tostring(d:model().message))
  end)

  t.it("celebrates with a reflection: what you mastered and what's due for review", function()
    local f = fake.new(); local s = store_mod.default(); s.chapter = "01-test"
    local ch = chapter(); ch.quiz = {}; ch.boss = nil
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter"); do_steps(d, f)
    local m = d:model()
    t.eq(m.mode, "celebrate"); t.eq(m.mastered, { "split", "zoom" }); t.ok(m.due ~= nil, "due count")
    local screen = require("lib.render").strip(require("lib.render").screen(m, 48))
    t.ok(screen:find("You can now", 1, true), screen)
  end)

  t.it("skipping a step sends the chapter's quiz items to review", function()
    local d, f, s = setup()
    d:key("enter"); d:key("s"); d:key("s")
    t.ok(s.leitner["t.q1"] and s.leitner["t.q1"].box == 1, "queued for review")
  end)



  t.it("the introduction flows straight into the next chapter: no map, no choice", function()
    local f = fake.new(); local s = store_mod.default()
    local ex = chapter("express"); ex.tier = 0; ex.title = "Introduction"; ex.quiz = {}; ex.boss = nil
    local nxt = chapter("02-next")
    s.chapter = "express"
    local d = driver.new({ io = f, store = s, chapters = { ex, nxt }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter"); do_steps(d, f)
    t.eq(d:model().mode, "celebrate")
    d:key("enter")
    t.eq(d:model().mode, "intro"); t.eq(d:model().chapter_title, nxt.title)
    d:key("p"); t.eq(d:model().mode, "intro", "no map in the way")
  end)

end)

t.describe("quiz choices", function()
  t.it("are shuffled when asked to, and the right answer still counts as right", function()
    local item = { id = "sh.1", chapter = "x", format = "choice", prompt = "p", choices = { "w", "x", "y", "z" }, correct = 3, why = "w" }
    local positions = {}
    for seed = 1, 40 do
      math.randomseed(seed)
      local rn = require("lib.flow").runner({ item }, store_mod.default(), { shuffle = true })
      local shown = rn:item()
      t.eq(shown.choices[shown.correct], "y")
      t.eq(rn:item(), shown, "same order while it's on screen")
      positions[shown.correct] = true
      rn:key(string.char(96 + shown.correct))
      t.eq(rn.last_correct, true)
    end
    local n = 0; for _ in pairs(positions) do n = n + 1 end
    t.ok(n >= 3, "the right answer moves around (" .. n .. " places)")
  end)

  t.it("one key answers a question: no 'how sure?' step", function()
    local item = { id = "sh.2", chapter = "x", format = "choice", prompt = "p", choices = { "a", "b" }, correct = 1, why = "w" }
    local rn = require("lib.flow").runner({ item }, store_mod.default())
    rn:key("a")
    t.eq(rn.phase, "feedback"); t.eq(rn.last_correct, true)
  end)
end)
