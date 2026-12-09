-- Shortcuts are shown as on a US keyboard. On another layout, the chapter's first screen says so,
-- names the layout, and points to ⇧⌘P, which shows each action's shortcut for that keyboard.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local render = require("lib.render")

local function intro_text(layout_id)
  local ch = { id = "express", tier = 0, title = "Introduction", minutes = 10, intro = { "Hi" }, fixture = {}, quiz = {},
    steps = { { id = "a", kind = "a", title = "A", app = "⌘/", why = "w", hint = "h", self_report = true } } }
  local d = driver.new({ io = fake.new(), store = store_mod.default(), chapters = { ch }, save = function() end,
    now = function() return 0 end, keyboard = layout_id })
  d:start()
  return render.strip(render.screen(d:model(), 48, 40))
end

t.describe("keyboard layouts", function()
  t.it("a non-US layout gets a note naming it and pointing to ⇧⌘P", function()
    local text = intro_text("com.apple.keylayout.German")
    t.ok(text:find("German", 1, true) and text:find("⇧⌘P", 1, true), text)
  end)
  t.it("US-style layouts (US, ABC, ABC-India, British) get no note", function()
    for _, id in ipairs({ "com.apple.keylayout.US", "com.apple.keylayout.ABC", "com.apple.keylayout.ABC-India", "com.apple.keylayout.British" }) do
      t.ok(not intro_text(id):find("keyboard", 1, true), id)
    end
  end)
  t.it("no note when the layout is unknown", function()
    t.ok(not intro_text(nil):find("keyboard", 1, true))
  end)
end)
