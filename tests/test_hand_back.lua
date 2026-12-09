-- Handing focus back. Pressing a key in the tutor puts the app's keyboard focus there. When that
-- key brings up something to do in the learner's own pane (a step, a show-me question, the final
-- challenge), the tutor closes its window and reopens it in the same place without focus. Focus
-- falls back to the learner's pane, so their next shortcut lands there and not in the tutor.
-- (The app ignores server-side focus moves, and refuses outside actions unless Remote Control is
-- on; losing its focused pane is something it must follow.)
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")

local layout = require("lib.layout")
local snap = {}
local function panes(ctx) local n = 0; for _, w in ipairs(ctx.view.windows) do for _ in pairs(layout.rects(w)) do n = n + 1 end end; return n end

-- A step the tutor sees (a split), after one it can't (pressing ⏎ when done, like ⌘K away and back).
local function chapter(quiz)
  return {
    id = "01-test", tier = 1, title = "Test chapter", intro = { "Hello" },
    fixture = {},
    steps = {
      { id = "look", kind = "look", title = "Look", app = "⌘K", why = "w", xp = 10, hint = "h", self_report = true },
      { id = "split", kind = "split_right", title = "Split", app = "⌘D", why = "w", xp = 10, hint = "h",
        on_arm = function(ctx) snap.n = panes(ctx) end, pass = function(ctx) return panes(ctx) > snap.n end },
    },
    quiz = quiz or {},
  }
end

local DO = { id = "t.zoom", chapter = "01-test", format = "do", measure = "zoomed", undo = "unzoom",
  prompt = "Show me: zoom a pane.", answer = "⇧⌘↩", choices = { "⌘D", "⇧⌘↩", "⌘T", "⌘K" }, why = "w" }
local PICK = { id = "t.pick", chapter = "01-test", format = "choice", prompt = "Which?", answer = "⌘D",
  choices = { "⌘D", "⇧⌘↩", "⌘T", "⌘K" }, why = "w" }

-- How many times the tutor has handed focus back: each time, its viewer is a new block.
local function backs(f)
  return f._sheds or 0
end
local function watch(d, f)
  local last = d.store.viewer and d.store.viewer.block
  local key = d.key
  d.key = function(self, k)
    -- the learner clicked the tutor to press this key
    local v = self.store.viewer
    if v and v.block then f.act_click_floating(self.ids.lab, v.block) end
    key(self, k)
    local now = self.store.viewer and self.store.viewer.block
    if now ~= last then f._sheds = (f._sheds or 0) + 1; last = now end
  end
  return d
end

local function setup(quiz)
  local f = fake.new(); local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter(quiz) }, save = function() end,
    now = function() return 0 end, viewer = { command = { "sh" } } })
  d:start()
  return watch(d, f), f, s
end

t.describe("handing focus back", function()
  t.it("a step the learner confirms with ⏎ keeps focus in the tutor, so that ⏎ reaches it", function()
    local d, f = setup()
    t.eq(d:model().mode, "intro")
    d:key("enter")
    t.eq(d:model().step.id, "look"); t.eq(backs(f), 0)
  end)

  t.it("when ⏎ brings up a step done in the learner's pane, focus goes back to their pane", function()
    local d, f = setup()
    d:key("enter"); d:key("enter")
    t.eq(d:model().step.id, "split"); t.eq(backs(f), 1)
  end)

  t.it("keys that keep the same task on screen leave focus alone (asking for a hint, the first s)", function()
    local d, f = setup()
    d:key("enter"); d:key("enter"); local n = backs(f)
    d:key("h"); d:key("s")
    t.eq(d:model().step.id, "split"); t.eq(backs(f), n)
  end)

  t.it("the menu stays in the tutor; closing it back to the task hands focus back", function()
    local d, f = setup()
    d:key("enter"); d:key("enter"); local n = backs(f)
    d:key("m"); t.eq(d:model().mode, "menu"); t.eq(backs(f), n)
    d:key("enter"); t.eq(d:model().mode, "step"); t.eq(backs(f), n + 1)
  end)

  t.it("a show-me question hands focus back; a pick-one question keeps it in the tutor", function()
    local d, f = setup({ PICK, DO })
    d:key("enter"); d:key("enter"); d:key("s"); d:key("s")
    t.eq(d:model().mode, "quiz_intro"); t.eq(backs(f), 1, "Quick check keeps keys in the tutor")
    d:key("enter")
    local m = d:model()
    t.eq(m.mode, "quiz")
    local n = backs(f)
    if m.item.format == "choice" then
      d:key("a"); t.eq(backs(f), n, "feedback stays in the tutor")
      d:key("enter")
      t.eq(d:model().item.format, "do"); t.eq(backs(f), n + 1)
    else
      t.ok(n >= 2, "the show-me question handed focus back")
    end
  end)

  t.it("focus ends up in the learner's pane, and the tutor is back where it was, unfocused", function()
    local d, f, s = setup()
    d:key("enter")
    local view = f.view(d.ids.lab)
    local before, layer0 = layout.find_block(view, s.viewer.block)
    local bounds0 = layer0.bounds
    d:key("enter")
    view = f.view(d.ids.lab)
    local w = layout.window(view, view.active_window_id)
    t.ok(w.focused_block_id and w.focused_block_id ~= s.viewer.block, "focus is not in the tutor")
    t.ok(layout.rects(w)[w.focused_block_id], "focus is in a pane of the tab")
    local w2, layer = layout.find_block(view, s.viewer.block)
    t.eq(w2.window_id, before.window_id, "the tutor floats in the same tab")
    t.eq(layer.kind, "floating")
    if bounds0 then t.eq(table.concat(layer.bounds, ","), table.concat(bounds0, ","), "in the same place") end
  end)
end)
