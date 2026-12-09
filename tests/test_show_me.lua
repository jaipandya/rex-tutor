-- "Show me" quiz questions: instead of typing a shortcut, the learner presses it (or runs the
-- command) in the lab, and the coach sees the result.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local check = require("lib.check")
local flow = require("lib.flow")
local layout = require("lib.layout")

local ZOOM = { id = "s.zoom", chapter = "s", format = "do", measure = "zoomed", undo = "unzoom",
  prompt = "Show me: zoom a pane in your lab.", answer = "⇧⌘↩",
  choices = { "⌘D", "⇧⌘↩", "⌘T", "⌘K" }, why = "⇧⌘↩ toggles zoom." }
local ZOOM_CLI = { id = "s.zoomcli", chapter = "s", format = "do", measure = "zoomed", via = "cli",
  prompt = "Show me: zoom a pane with a rex command.", answer = "rex zoom --on",
  choices = { "rex zoom --on", "rex focus --zoom", "rex split --zoom", "rex block zoom" }, why = "w" }

local function chapter(items)
  return { id = "s", tier = 1, title = "Show me", intro = { "Hi" }, steps = {},
    fixture = {}, quiz = items }
end

local function setup(items)
  local f = fake.new(); local s = store_mod.default(); s.chapter = "s"
  local d = driver.new({ io = f, store = s, chapters = { chapter(items) }, save = function() end,
    now = function() return 0 end, viewer = { command = { "sh" } } })
  d:start(); d:key("enter")
  return d, f, s
end
local function lab(d) return d.ids.lab end
local function home(f, d) return f.view(lab(d)).windows[1] end

t.describe("show-me questions", function()
  t.it("measures what the learner can change in the lab", function()
    local f = fake.new(); local s = store_mod.default(); local ids = f.ensure_sessions(s)
    local ctx = function() return { view = f.view(ids.lab), lab = {} } end
    t.eq(check.measure(ctx(), "zoomed"), 0); t.eq(check.measure(ctx(), "panes"), 1); t.eq(check.measure(ctx(), "windows"), 1)
    local w = f.view(ids.lab).windows[1]
    local b; for id in pairs(layout.rects(w)) do b = id end
    f.act_split(ids.lab, b, "right", "x")
    t.eq(check.measure(ctx(), "hsplits"), 1); t.eq(check.measure(ctx(), "panes"), 2)
    f.act_zoom(ids.lab, b, true); t.eq(check.measure(ctx(), "zoomed"), 1)
  end)

  t.it("is answered by doing it: zooming a pane in the lab is a right answer", function()
    local d, f, s = setup({ ZOOM })
    t.eq(d:model().mode, "quiz"); t.eq(d:model().item.format, "do")
    local w = home(f, d); local b = w.focused_block_id
    f.act_zoom(lab(d), b, true); d:event(lab(d), "client:app", { type = "session_view_changed" })
    t.eq(d:model().mode, "feedback"); t.eq(d:model().correct, true)
  end)

  t.it("after a zoom question, it leaves the zoom alone and says how to zoom back out", function()
    local d, f = setup({ ZOOM })
    local w = home(f, d)
    local b = w.focused_block_id
    f.act_zoom(lab(d), b, true); d:event(lab(d), "client:app", { type = "session_view_changed" })
    t.eq(d:model().correct, true)
    t.eq(home(f, d).zoomed_block_id, b, "still zoomed: the tutor doesn't undo what you did")
    t.ok((d:model().note or ""):find("zoom back out", 1, true), tostring(d:model().note))
    f.act_zoom(lab(d), b, false); d:event(lab(d), "client:app", { type = "session_view_changed" })
    t.ok((d:model().note or ""):find("Zoomed back out", 1, true), tostring(d:model().note))
    t.eq(d:model().mode, "feedback", "still on the answer until ⏎")
  end)

  t.it("unrelated changes don't answer it", function()
    local d, f = setup({ ZOOM })
    local w = home(f, d)
    f.act_split(lab(d), w.focused_block_id, "right", "x"); d:event(lab(d), "client:app", { type = "session_view_changed" })
    t.eq(d:model().mode, "quiz")
  end)

  t.it("counts from when the question appeared (a pane zoomed before doesn't count)", function()
    local f = fake.new(); local s = store_mod.default(); s.chapter = "s"
    local ids = f.ensure_sessions(s)
    local w = f.view(ids.lab).windows[1]
    f.act_zoom(ids.lab, w.focused_block_id, true)
    local d = driver.new({ io = f, store = s, chapters = { chapter({ ZOOM }) }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter")
    d:event(ids.lab, "client:app", { type = "session_view_changed" })
    t.eq(d:model().mode, "quiz")
  end)

  t.it("a 'with a rex command' question wants the CLI, not the shortcut", function()
    local d, f = setup({ ZOOM_CLI })
    local b = home(f, d).focused_block_id
    f.act_zoom(lab(d), b, true); d:event(lab(d), "client:app", { type = "session_view_changed" })
    t.eq(d:model().mode, "quiz", "the shortcut doesn't count")
    f.act_zoom(lab(d), b, false); d:event(lab(d), "client:cli", { type = "session_view_changed" })
    f.act_zoom(lab(d), b, true); d:event(lab(d), "client:cli", { type = "session_view_changed" })
    t.eq(d:model().mode, "feedback")
  end)

  t.it("⏎ instead shows the choices", function()
    local d = setup({ ZOOM })
    d:key("enter")
    t.eq(d:model().item.format, "choice"); t.eq(#d:model().item.choices, 4)
  end)

  t.it("a wrong choice after ⏎ names the shortcut in the feedback", function()
    local d = setup({ ZOOM })
    d:key("enter")
    local item = d:model().item
    local wrong; for i, c in ipairs(item.choices) do if i ~= item.correct then wrong = i break end end
    d:key(string.char(96 + wrong))
    t.eq(d:model().correct, false); t.ok((d:model().answer or ""):find("⇧⌘↩", 1, true), tostring(d:model().answer))
  end)



end)
