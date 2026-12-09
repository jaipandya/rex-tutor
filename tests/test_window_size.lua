-- The tutor's floating window is sized as a fraction of the tab. When the window itself changes
-- size (hiding the sidebar makes it wider), the tutor would stretch: instead it resizes itself
-- back to the width the learner had. The same size reports tell the tutor when the sidebar was
-- hidden and shown (only the width changes) or the font made bigger and reset (both change), so
-- those steps tick by themselves.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local layout = require("lib.layout")

local function chapter(steps)
  return { id = "03-test", tier = 1, title = "T", intro = { "Hi" }, fixture = {}, quiz = {},
    steps = steps or { { id = "x", kind = "x", title = "Wait", app = "⌘/", why = "w", xp = 1, hint = "h", self_report = true } } }
end

local function setup(steps)
  local f = fake.new(); local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter(steps) }, save = function() end,
    now = function() return 0 end, viewer = { command = { "sh" } } })
  d:start(); d:key("enter")
  return d, f, s
end
local function layer_of(f, d, s)
  local _, layer = layout.find_block(f.view(d.ids.lab), s.viewer.block)
  return layer
end

t.describe("the tutor's width", function()
  t.it("when the window gets wider (sidebar hidden), the tutor shrinks back to its width", function()
    local d, f, s = setup()
    local l0 = layer_of(f, d, s).bounds
    local b0 = { l0[1], l0[2], l0[3], l0[4] }
    d:viewer_size(48, 30)
    d:viewer_size(60, 30) -- same bounds, more columns: the window got wider
    local b = layer_of(f, d, s).bounds
    t.ok(b[3] < b0[3], "narrower fraction: " .. b[3] .. " < " .. b0[3])
    t.ok(math.abs(b[3] - b0[3] * 48 / 60) < 1e-6, "back to 48 columns")
    t.ok(math.abs((b[1] + b[3]) - (b0[1] + b0[3])) < 1e-6, "right edge stays put")
  end)

  t.it("the tutor's own resize isn't taken for the learner's", function()
    local d, f, s = setup()
    d:viewer_size(48, 30); d:viewer_size(60, 30)
    local n = f.calls.resize_layer
    d:viewer_size(48, 30) -- the report after our resize
    t.eq(f.calls.resize_layer, n, "no fight")
  end)

  t.it("when the learner resizes the tutor, that becomes its width", function()
    local d, f, s = setup()
    d:viewer_size(48, 30)
    local layer = layer_of(f, d, s)
    f.resize_layer(s, d.ids.lab, layer.layer_id, { 0.5, 0.03, 0.48, 0.8 }) -- dragged wider
    d:viewer_size(62, 30)
    local n = f.calls.resize_layer
    d:viewer_size(62, 30)
    t.eq(f.calls.resize_layer, n, "kept")
    t.eq(layer_of(f, d, s).bounds[3], 0.48)
  end)

  t.it("a bigger font (fewer columns and rows) doesn't resize the tutor", function()
    local d, f = setup()
    d:viewer_size(48, 30)
    local n = f.calls.resize_layer or 0
    d:viewer_size(40, 25)
    t.eq(f.calls.resize_layer or 0, n)
  end)
end)

t.describe("noticing app-only changes", function()
  local snap = {}
  local function sidebar() return { id = "sidebar", kind = "sidebar", title = "Hide the sidebar, then show it again", app = "⌘/",
    why = "w", xp = 1, hint = "h", also_confirm = true,
    on_arm = function(ctx) snap.h, snap.s = ctx.signals.wider, ctx.signals.narrower end,
    pass = function(ctx) return ctx.signals.wider > snap.h and ctx.signals.narrower > snap.s end } end
  local function font() return { id = "font", kind = "font", title = "Make the text bigger, then reset it", app = "⌘+ then ⌘0",
    why = "w", xp = 1, hint = "h", also_confirm = true,
    on_arm = function(ctx) snap.b, snap.r = ctx.signals.font_bigger, ctx.signals.font_smaller end,
    pass = function(ctx) return ctx.signals.font_bigger > snap.b and ctx.signals.font_smaller > snap.r end } end

  t.it("hiding then showing the sidebar ticks the step", function()
    local d = setup({ sidebar(), font() })
    d:viewer_size(48, 30)
    d:viewer_size(60, 30); t.eq(d:model().step.id, "sidebar", "hidden is half of it")
    d:viewer_size(48, 30) -- the tutor shrank itself back
    t.eq(d:model().step.id, "sidebar")
    d:viewer_size(39, 30) -- sidebar shown again: the window got narrower
    t.eq(d:model().step.id, "font")
  end)

  t.it("a bigger font then a reset ticks the font step", function()
    local d = setup({ font() })
    d:viewer_size(48, 30)
    d:viewer_size(40, 25)
    d:viewer_size(48, 30)
    t.eq(d:model().mode, "celebrate")
  end)
end)
