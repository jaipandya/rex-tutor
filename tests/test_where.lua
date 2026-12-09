-- Steps that happen in a particular pane know whether you're already there. Clicking a pane
-- (in any tab) is reported to the server, so the setup line changes from "click the Name me tab"
-- to "✓ You're in pane N", and stays so while you click the tutor to read it.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local render = require("lib.render")

local function chapter()
  return { id = "01-test", tier = 1, title = "T", intro = { "Hi" },
    fixture = { { name = "N", kind = "window", window_label = "Name me", label = "N" } },
    steps = { { id = "rename", kind = "rename_pane", title = "Rename pane N to mine",
      setup = "I've opened a tab called Name me. Click it: its pane is N.",
      where = { pane = "N", here = "You're in pane N." },
      app = "⇧⌘P, Rename Pane", why = "w", xp = 10, hint = "h",
      pass = function(ctx) return false end } },
    quiz = {} }
end

local function setup()
  local f = fake.new(); local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end,
    now = function() return 0 end, viewer = { command = { "sh" } } })
  d:start(); d:key("enter")
  return d, f, s
end
local function screen(d) return render.strip(render.screen(d:model(), 48, 30)) end
local ev = { type = "session_view_changed" }

t.describe("knowing where you are", function()
  t.it("away from the pane: the setup line says where to go", function()
    local d = setup()
    t.eq(d:model().here, false)
    t.ok(screen(d):find("Click it:", 1, true), screen(d))
  end)

  t.it("once you click pane N, the line says you're there", function()
    local d, f = setup()
    f.act_focus(d.ids.lab, d.fx.N); d:event(d.ids.lab, "client:app", ev)
    t.eq(d:model().here, true)
    local text = screen(d)
    t.ok(text:find("✓ You're in pane N.", 1, true), text)
    t.ok(not text:find("Click it", 1, true), text)
  end)

  t.it("clicking the tutor to read it doesn't change where you are", function()
    local d, f, s = setup()
    f.act_focus(d.ids.lab, d.fx.N); d:event(d.ids.lab, "client:app", ev)
    f.act_click_floating(d.ids.lab, s.viewer.block); d:event(d.ids.lab, "client:app", ev)
    t.eq(d:model().here, true)
  end)

  t.it("the line is the same height either way", function()
    local d, f = setup()
    local _, a = render.screen(d:model(), 48):gsub("\n", "")
    f.act_focus(d.ids.lab, d.fx.N); d:event(d.ids.lab, "client:app", ev)
    local _, b = render.screen(d:model(), 48):gsub("\n", "")
    t.ok(b <= a, "no taller when you're there")
  end)
end)
