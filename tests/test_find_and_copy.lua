-- 1.3.0: swapping and resizing panes, the Find and copy chapter, and What's new with a visit to it.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local check = require("lib.check")
local layout = require("lib.layout")
local keys = require("lib.keys")
local news = require("lib.news")
local render = require("lib.render")
local index = require("chapters.index")
local VERSION = require("lib.version")

local ev = { type = "session_view_changed" }
local function setup(s, opts)
  local f = fake.new()
  local o = { io = f, store = s, chapters = index.load(), save = function() end, now = function() return 0 end }
  for k, v in pairs(opts or {}) do o[k] = v end
  local d = driver.new(o)
  d:start()
  return d, f, d.ids.lab
end
local function at(chapter, step, phase)
  local s = store_mod.default(); s.chapter, s.step, s.phase = chapter, step or 1, phase or "intro"
  return s
end
local function title(d) local m = d:model(); return m.step and m.step.title end
local function text(d, w, h) return render.strip(render.screen(d:model(), w or 48, h)) end

t.describe("swapping and resizing panes", function()
  local function world()
    local f = fake.new(); local s = store_mod.default(); local lab = f.ensure_sessions(s).lab
    local _, a = f.act_new_window(lab, "Two", "a")
    local b = f.act_split(lab, a, "right", "b")
    local function ctx() return { view = f.view(lab), lab = {} } end
    return f, lab, a, b, ctx
  end
  t.it("a swap counts; a split, a close, a resize or a zoom doesn't", function()
    local f, lab, a, b, ctx = world()
    local snap = check.arrangement(ctx())
    t.eq(check.rearranged(ctx(), snap), false)
    f.act_resize(lab, a, 0.7); t.eq(check.rearranged(ctx(), snap), false, "resize")
    f.act_zoom(lab, a, true); t.eq(check.rearranged(ctx(), snap), false, "zoom"); f.act_zoom(lab, a, false)
    local c = f.act_split(lab, b, "below", "c"); t.eq(check.rearranged(ctx(), snap), false, "split")
    f.act_close(lab, c); t.eq(check.rearranged(ctx(), snap), false, "close")
    f.act_new_window(lab, "New", "n"); t.eq(check.rearranged(ctx(), snap), false, "a new tab")
    f.act_swap(lab, a, b); t.eq(check.rearranged(ctx(), snap), true, "swap")
  end)
  t.it("a swap in a tab made after the step began counts too", function()
    local f, lab, _, _, ctx = world()
    local snap = check.arrangement(ctx())
    local _, x = f.act_new_window(lab, "Later", "x"); check.rearranged(ctx(), snap)
    local y = f.act_split(lab, x, "right", "y"); t.eq(check.rearranged(ctx(), snap), false)
    f.act_swap(lab, x, y); t.eq(check.rearranged(ctx(), snap), true)
  end)
  t.it("a resize counts; a swap, a split that evens the panes out, or a hair's breadth doesn't", function()
    local f, lab, a, b, ctx = world()
    local snap = check.arrangement(ctx())
    f.act_resize(lab, a, 0.505); t.eq(check.resized(ctx(), snap), false, "a rounding change")
    f.act_resize(lab, a, 0.5)
    f.act_swap(lab, a, b); t.eq(check.resized(ctx(), snap), false, "swap")
    local c = f.act_split(lab, b, "right", "c"); f.act_resize(lab, a, 0.33)
    t.eq(check.resized(ctx(), snap), false, "autobalance after a split")
    f.act_resize(lab, c, 0.8); t.eq(check.resized(ctx(), snap), true, "and then dragging still counts")
  end)
  t.it("the step names M and T when they share a tab, by that tab's name", function()
    local s = at("02-tabs", 6, "steps"); local d, f, lab = setup(s)
    -- Resumed with M and T apart (their tabs were made again): say how to get two panes.
    t.eq(title(d), "Swap two panes")
    t.ok(text(d):find("No such tab?", 1, true), text(d))
    t.eq(d:model().step.where, nil)
    local M, T = d.fx.M, d.fx.T
    d:key("s"); d:key("s"); t.eq(title(d), "Make one pane bigger")
    -- Going back over it with the panes together.
    f.act_move(lab, T, "left", M); d.flow.engine:seek(6); d:run({ { type = "arm" } })
    t.eq(title(d), "Swap panes M and T")
    t.ok(text(d):find("both in the Mover tab", 1, true), text(d))
    f.act_swap(lab, M, T); d:event(lab, "client:app", ev)
    t.eq(title(d), "Make one pane bigger")
  end)
  t.it("resuming on the resize step with every pane alone says to split first, and then it works", function()
    -- Step 7 is also where someone who left 1.2.0 on the Tabs challenge comes back.
    local d, f, lab = setup(at("02-tabs", 7, "steps"))
    t.eq(title(d), "Make one pane bigger")
    t.ok(text(d):find("You need a tab with two panes", 1, true), text(d))
    d:key("h"); t.ok(text(d):find("No line to drag?", 1, true), text(d))
    f.act_split(lab, d.fx.M, "right", "x"); d:event(lab, "client:app", ev)
    t.eq(title(d), "Make one pane bigger", "splitting isn't resizing")
    f.act_resize(lab, d.fx.M, 0.7); d:event(lab, "client:app", ev)
    t.eq(title(d), "Close a tab you don't need")
  end)
  t.it("with two panes together, the resize step doesn't mention splitting", function()
    local d, f, lab = setup(at("02-tabs", 6, "steps"))
    f.act_move(lab, d.fx.M, "right", d.fx.T); d:key("s"); d:key("s")
    t.eq(title(d), "Make one pane bigger"); t.ok(not text(d):find("You need a tab", 1, true), text(d))
  end)
  t.it("closing M during the swap step offers it back, then says how to go on", function()
    local s = at("02-tabs", 5, "steps"); local d, f, lab = setup(s)
    f.act_move(lab, d.fx.M, "right", d.fx.T); d:event(lab, "client:cli", ev)
    t.eq(title(d), "Swap panes M and T")
    f.act_close(lab, d.fx.M); d:event(lab, "client:app", { type = "block_closed" })
    t.eq(d:model().kind, "missing_fixture"); d:key("enter")
    t.eq(title(d), "Swap two panes")
  end)
end)

t.describe("Find and copy", function()
  local LINE = "error: build failed, ticket QX7341"
  local function to_line(opts)
    local d, f, lab = setup(at("03b-copy"), opts)
    d:key("enter"); t.eq(title(d), "Find the error in the build log")
    d:key("enter"); t.eq(title(d), "Move around the log with the keyboard")
    d:key("enter"); t.eq(title(d), "Copy the whole error line and paste it")
    d:poll()
    return d, f, lab
  end
  t.it("walks through: find, move, copy a line, copy a word, read, challenge, questions", function()
    local d, f, lab = to_line()
    f.act_print(lab, d.fx.PASTE, "  > " .. LINE .. "\n"); d:poll()
    t.eq(title(d), "Now copy only the ticket number, and paste it"); d:poll()
    f.act_print(lab, d.fx.PASTE, "  > QX7341\n"); d:poll()
    t.eq(title(d), "Mouse or copy mode?"); d:key("enter"); d:poll()
    f.act_print(lab, d.fx.PASTE, "  > release code: MANGO58\n"); d:poll()
    t.eq(d:model().mode, "quiz_intro")
  end)
  t.it("a line wrapped by a narrow pane still counts", function()
    local d, f, lab = to_line()
    f.act_print(lab, d.fx.PASTE, "  > error: build failed, tic\nket QX7341\n"); d:poll()
    t.eq(title(d), "Now copy only the ticket number, and paste it")
  end)
  t.it("the wrong text, or the log itself, doesn't count", function()
    local d, f, lab = to_line()
    f.act_print(lab, d.fx.PASTE, "  > [90/300] linked part 90\n"); d:poll()
    f.act_print(lab, d.fx.LOG, LINE .. "\n"); d:poll()
    t.eq(title(d), "Copy the whole error line and paste it")
  end)
  t.it("pasting the whole line again isn't the word: it says so, and the word still counts after", function()
    local d, f, lab = to_line()
    f.act_print(lab, d.fx.PASTE, "  > " .. LINE .. "\n"); d:poll(); d:poll()
    f.act_print(lab, d.fx.PASTE, "  > " .. LINE .. "\n"); d:poll()
    t.eq(title(d), "Now copy only the ticket number, and paste it")
    t.ok((d:model().message or ""):find("That's the whole line", 1, true), tostring(d:model().message))
    f.act_print(lab, d.fx.PASTE, "  > QX7341\n"); d:poll()
    t.eq(title(d), "Mouse or copy mode?"); t.eq(d:model().message, nil)
  end)
  t.it("pasting the release code early doesn't block the challenge", function()
    local d, f, lab = to_line()
    f.act_print(lab, d.fx.PASTE, "  > release code: MANGO58\n  > " .. LINE .. "\n"); d:poll(); d:poll()
    f.act_print(lab, d.fx.PASTE, "  > release code: MANGO58\n  > QX7341\n"); d:poll()
    d:key("enter"); t.eq(d:model().step.id, "challenge"); t.eq(d:model().message, nil)
    d:poll(); f.act_print(lab, d.fx.PASTE, "  > MANGO58\n"); d:poll()
    t.eq(d:model().mode, "quiz_intro")
  end)
  t.it("closing the web pane is no trouble; closing the log offers it back", function()
    local d, f, lab = to_line()
    f.act_close(lab, d.fx.WEB); d:event(lab, "client:app", { type = "block_closed" })
    t.eq(d:model().mode, "step")
    f.act_close(lab, d.fx.LOG); d:event(lab, "client:app", { type = "block_closed" })
    t.eq(d:model().kind, "missing_fixture"); t.eq(d:model().names, { "LOG" })
  end)
  t.it("steps done in a pane give it the keyboard, though ⏎ confirms them", function()
    local d = setup(at("03b-copy"), { viewer = { command = { "sh" } } })
    d:key("enter")
    t.eq(d:pane_task(), "step:find")
    d:key("focus_in"); t.ok(text(d):find("Click one of your panes first", 1, true), text(d))
    d:key("enter"); t.eq(d:pane_task(), "step:walk")
    local pal = setup(at("03-palette", 1, "steps"))
    t.eq(pal:pane_task(), nil, "an app-only step still keeps it")
  end)
  t.it("single keys are drawn as keycaps, and read plainly by agents", function()
    local shown = render.strip(render.keycaps("then `V`, `/` or `Esc`"))
    t.ok(not shown:find("`", 1, true), shown); t.ok(render.keycaps("`V`"):find(render.cap("V"), 1, true))
    t.eq(render.strip(render.keycaps("a `quoted` word and a lone `")), "a `quoted` word and a lone `")
    t.eq(keys.localize("then `V` or `Esc`"), "then V or Esc"); t.eq(keys.localize(nil), nil)
    for _, ch in ipairs(index.load()) do
      for _, st in ipairs(ch.steps) do t.ok(not render.strip(render.screen({ mode = "step", step = st, hint = st.hint }, 48)):find("`", 1, true), ch.id .. " " .. st.id) end
      for _, q in ipairs(ch.quiz) do t.ok(not render.strip(render.screen({ mode = "quiz", phase = "answer", item = q }, 48)):find("`", 1, true), q.id) end
      t.ok(not render.strip(render.screen({ mode = "celebrate", mastered = ch.reflect and ch.reflect.mastered, practice = ch.practice }, 48)):find("`", 1, true), ch.id)
    end
  end)
  t.it("each word to look for is in the log once", function()
    for _, ch in ipairs(index.load()) do if ch.id == "03b-copy" then
      local log = ch.fixture[1].command[3]
      for _, w in ipairs({ "error", "ticket", "release" }) do t.eq(select(2, log:gsub(w, "")), 1, w) end
    end end
  end)
  t.it("every screen fits at 36, 48 and 72 columns", function()
    for _, w in ipairs({ 36, 48, 72 }) do
      for _, id in ipairs({ "02-tabs", "03b-copy" }) do
        for _, ch in ipairs(index.load()) do if ch.id == id then
          for i, st in ipairs(ch.steps) do
            local m = { mode = "step", step = st, hint = st.hint, chapter_title = ch.title, steps_done = i - 1, steps_total = #ch.steps }
            for l in (render.strip(render.screen(m, w)) .. "\n"):gmatch("(.-)\n") do t.ok(render.width(l) <= w, w .. " " .. st.id .. ": " .. l) end
          end
        end end
      end
    end
  end)
end)

t.describe("the learner's own keys in the new steps", function()
  local function plan(changes)
    local b = {}
    -- The server lists the top of each key's stack first; ⌘W closes the pane before the window.
    for _, x in ipairs(keys.default_layer().bindings) do if x.action ~= "client.close" then b[#b + 1] = { keys = x.keys, action = x.action, args = x.args, source = "default" } end end
    for _, c in ipairs(changes) do table.insert(b, 1, { keys = { c[1] }, action = c[2], source = "init.lua" }) end
    return keys.plan(b)
  end
  t.it("nothing changes with the defaults", function() t.eq(plan({}), {}) end)
  t.it("find and copy mode follow a rebinding", function()
    local p = plan({ { "cmd+f", "pane.zoom" }, { "ctrl+f", "client.find.open" }, { "shift+cmd+c", "pane.zoom" }, { "ctrl+[KeyY]", "pane.copy_mode.enter" } })
    t.eq(p["⌘F"], { text = "⌃F", key = true }); t.eq(p["⇧⌘C"], { text = "⌃Y", key = true })
  end)
  t.it("moving panes with other modifiers is shown, without touching ⌥⌘ for focus", function()
    local ch = {}
    for _, dir in ipairs({ "left", "right", "up", "down" }) do
      ch[#ch + 1] = { "alt+shift+cmd+" .. dir, "pane.zoom" }; ch[#ch + 1] = { "ctrl+shift+" .. dir, "pane.move." .. dir }
    end
    local p = plan(ch)
    t.eq(p["⌥⇧⌘"], { text = "⌃⇧", key = true }); t.eq(p["⌥⌘"], nil)
  end)
end)

t.describe("What's new", function()
  -- News of its own, so a release doesn't change what these check.
  local latest = news.LATEST
  news.LATEST = { version = "1.3.0", title = "New in Rex Tutor", chapter = "03b-copy", lines = { "A new chapter, Find and copy." } }
  local function old(chapter, step, phase, done)
    local s = at(chapter, step, phase); s.seen = store_mod.UNKNOWN_VERSION; s.agent = "none"
    s.done_chapters = done or { "express" }; for _, id in ipairs(s.done_chapters) do s.stars[id] = 1 end
    return s
  end
  t.it("compares versions by number", function()
    t.ok(news.older("1.2.0", "1.3.0")); t.ok(news.older("0", "1.3.0")); t.ok(news.older("1.9.0", "1.10.0"))
    t.eq(news.older("1.3.0", "1.3.0"), false); t.eq(news.older("1.3.1", "1.3.0"), false); t.eq(news.older("2.0", "1.3.0"), false)
    t.ok(news.older(nil, "1.3.0"))
  end)
  t.it("isn't shown to a new learner, or to one who hasn't begun", function()
    local d = setup(store_mod.default()); t.eq(d:model().mode, "intro")
    local s = old("express", 1, "intro", {}); d = setup(s); t.eq(d:model().mode, "intro"); t.eq(s.seen, VERSION)
  end)
  t.it("is shown once, and carries on where they were", function()
    local s = old("05-running", 3, "steps"); local d = setup(s)
    t.eq(d:model().mode, "news"); t.ok(text(d):find("Try it now", 1, true), text(d))
    d:key("x"); t.eq(d:model().mode, "news", "other keys do nothing")
    d:key("enter"); t.eq(d:model().step.id, "send")
    d = setup(s); t.eq(d:model().mode, "step", "not again")
  end)
  t.it("before the new chapter, says it's coming and offers no jump", function()
    local d = setup(old("01-panes", 2, "steps")); t.eq(d:model().mode, "news"); t.eq(d:model().chapter, nil)
    t.ok(text(d):find("coming up in your course", 1, true), text(d))
    d:key("g"); t.eq(d:model().mode, "news"); d:key("enter"); t.eq(d:model().step.id, "split_down")
  end)
  -- Finish the visited chapter by skipping its steps and answering its questions.
  local function finish(d)
    for _ = 1, 80 do
      local m = d:model()
      if m.mode == "celebrate" then return end
      if m.mode == "step" and not m.step.read then d:key("s"); d:key("s")
      elseif m.mode == "quiz" then d:key("a") else d:key("enter") end
    end
    error("never finished: " .. d:model().mode)
  end
  t.it("g opens the chapter; finishing it returns to the same step", function()
    local s = old("05-running", 3, "steps"); local d = setup(s)
    d:key("g"); t.eq(s.chapter, "03b-copy"); t.eq(d:model().chapter_title, "Find and copy")
    finish(d); t.eq(s.chapter, "05-running"); t.eq(s.step, 3); t.eq(s.back, nil); t.eq(s.stars["03b-copy"], 1)
    d:key("enter"); t.eq(d:model().step.id, "send")
  end)
  t.it("the way back survives closing the tutor during the visit, and at its end", function()
    local s = old("10-script", 2, "steps"); local d = setup(s); d:key("g")
    s = rex.json.decode(rex.json.encode(s)); d = setup(s); t.eq(d:model().chapter_title, "Find and copy")
    finish(d)
    s = rex.json.decode(rex.json.encode(s)); d = setup(s)
    t.eq(d:model().step.id, "run"); t.eq(s.chapter, "10-script")
  end)
  t.it("returns to questions at the same one", function()
    local s = old("05-running", 1, "quiz"); s.quiz_i = 3
    local d = setup(s); d:key("g"); finish(d); d:key("enter")
    t.eq(d:model().mode, "quiz"); t.eq(d:model().item.id, "running.key")
  end)
  t.it("someone who finished the course goes back to the end, not into a recap", function()
    local s = old("tier4-boss", 1, "done"); local d = setup(s)
    t.eq(d:model().mode, "news"); d:key("g"); t.eq(d:model().chapter_title, "Find and copy")
    finish(d); d:key("enter"); t.eq(d:model().mode, "finale"); t.eq(s.phase, "done"); t.eq(s.chapter, "tier4-boss")
    d = setup(s); t.eq(d:model().mode, "finale")
    s = old("tier4-boss", 1, "done"); d = setup(s); d:key("enter"); t.eq(d:model().mode, "finale")
  end)
  t.it("choosing another chapter during the visit forgets the way back", function()
    local s = old("05-running", 3, "steps"); local d = setup(s); d:key("g")
    d:go_to("06-floating"); t.eq(s.back, nil); t.eq(s.chapter, "06-floating")
  end)
  t.it("comes before the AI offer, which follows it", function()
    local s = old("05-running", 3, "steps"); s.agent = nil
    local d = setup(s, { agents = { { id = "claude", name = "Claude Code" } } })
    t.eq(d:model().mode, "news"); d:key("enter"); t.eq(d:model().mode, "helper")
  end)
  t.it("fits at 36, 48 and 72 columns", function()
    for _, s in ipairs({ old("05-running", 3, "steps"), old("01-panes", 2, "steps") }) do
      local d = setup(s)
      for _, w in ipairs({ 36, 48, 72 }) do for l in (text(d, w) .. "\n"):gmatch("(.-)\n") do t.ok(render.width(l) <= w, l) end end
    end
  end)
  t.it("a real 1.2.0 progress file is recognised, and keeps everything", function()
    local dir = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", "")); local p = dir .. "/progress.json"
    local f = assert(io.open(p, "w"))
    f:write('{"schema":1,"chapter":"02-tabs","step":6,"phase":"steps","done_chapters":["express","01-panes"],"stars":{"express":1,"01-panes":1},"leitner":{"panes.undo":{"box":2,"seen":1}},"stats":{"hints":1,"skips":0},"owned":{"sessions":{},"windows":{},"blocks":{}},"agent":"none"}'); f:close()
    local s, notice = store_mod.load(p)
    t.eq(notice, nil); t.eq(s.seen, store_mod.UNKNOWN_VERSION); t.eq(s.step, 6); t.eq(s.leitner["panes.undo"].box, 2)
    -- The launcher saves before the tutor starts: the old version must survive that.
    store_mod.save(p, s); s = store_mod.load(p); t.ok(news.due(s))
    local fresh = store_mod.load(dir .. "/none.json"); t.eq(fresh.seen, VERSION)
    rex.exec({ "rm", "-r", dir })
  end)
  news.LATEST = latest
end)
