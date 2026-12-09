-- Floating panes. The tutor is itself a floating window, so it never counts as one of the
-- learner's, and if ⌥⌘M minimises it by mistake, it puts itself back and says so.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local check = require("lib.check")
local layout = require("lib.layout")

local snap = {}
local function chapter()
  return { id = "06-test", tier = 2, title = "Floating", intro = { "Hi" }, fixture = {}, quiz = {},
    steps = {
      { id = "float", kind = "float", title = "Float a pane", app = "⌥⌘↩", why = "w", xp = 1, hint = "h",
        on_arm = function(ctx) snap.n = check.floating(ctx) end,
        pass = function(ctx) return check.floating(ctx) > snap.n end },
      { id = "minimize", kind = "minimize", title = "Minimize it", app = "⌥⌘M", why = "w", xp = 1, hint = "h",
        on_arm = function(ctx) snap.m = check.floating(ctx, "minimized") end,
        pass = function(ctx) return check.floating(ctx, "minimized") > snap.m end },
    } }
end

local function setup()
  local f = fake.new(); local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end, now = function() return 0 end,
    viewer = { command = { "sh" } } })
  d:start(); d:key("enter")
  return d, f, s
end
local function a_pane(f, d) for _, w in ipairs(f.view(d.ids.lab).windows) do for id in pairs(layout.rects(w)) do return id end end end
local ev = { type = "session_view_changed" }

t.describe("floating panes", function()
  t.it("the tutor's own floating window doesn't count", function()
    local d = setup()
    t.eq(check.floating(d:ctx(nil)), 0)
  end)

  t.it("floating a pane, then minimising it, ticks both steps", function()
    local d, f = setup()
    local p = f.act_split(d.ids.lab, a_pane(f, d), "right", "second")
    d:event(d.ids.lab, "client:app", ev)
    f.act_float(d.ids.lab, p); d:event(d.ids.lab, "client:app", ev)
    t.eq(d:model().step.id, "minimize")
    f.act_layer_state(d.ids.lab, p, "minimized"); d:event(d.ids.lab, "client:app", ev)
    t.eq(d:model().mode, "celebrate")
  end)

  t.it("if the tutor gets minimised, it puts itself back and says so", function()
    local d, f, s = setup()
    f.act_layer_state(d.ids.lab, s.viewer.block, "minimized"); d:event(d.ids.lab, "client:app", ev)
    local _, layer = layout.find_block(f.view(d.ids.lab), s.viewer.block)
    t.eq(layer.state, nil, "back to normal")
    t.ok((d:model().message or ""):find("minimized me", 1, true), tostring(d:model().message))
    t.eq(d:model().step.id, "float", "and it didn't count as the learner's")
  end)
end)
