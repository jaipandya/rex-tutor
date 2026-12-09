-- Scripting chapters ship small files (a layout script, a practice config, an event script). The
-- tutor writes them into its own state folder when the chapter starts, and steps show that path.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")

t.describe("chapter files", function()
  t.it("are written when the chapter starts, and steps know where", function()
    local written = {}
    local seen
    local ch = { id = "10-test", tier = 4, title = "T", intro = { "Hi" }, fixture = {}, quiz = {},
      files = { ["layout.lua"] = "-- a layout" },
      steps = { { id = "run", kind = "type", title = "Run it", cli = "rex do layout.lua", why = "w", xp = 1, hint = "h",
        self_report = true, on_arm = function(ctx) seen = ctx.files end } } }
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end,
      write_file = function(name, src) written[name] = src end, files_dir = "~/.local/state/rex-tutor" })
    d:start()
    t.eq(written["layout.lua"], "-- a layout")
    d:key("enter")
    t.eq(seen, "~/.local/state/rex-tutor")
  end)
end)
