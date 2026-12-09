-- The palette actions (plugin.lua). Close Tutor is offered only while the tutor runs: the tutor
-- leaves a marker file in its state folder while it's open, and reloads the config on start and stop.
local t = require("tests.t")
local tpl = require("lib.plugin_template")

local function actions_with(state)
  local src = tpl.render({ rex = "/usr/bin/rex", bundle = "/tmp/b.lua", state = state, extra = {} })
  local names = {}
  local env = setmetatable({ rex = { action = function(a) names[#names + 1] = a.name end } }, { __index = _G })
  local fn = assert(loadstring(src))
  setfenv(fn, env)
  fn()
  local set = {}
  for _, n in ipairs(names) do set[n] = true end
  return set
end

t.describe("palette actions", function()
  local dir = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", ""))

  t.it("without the tutor running: Start, Reset and Uninstall, no Close", function()
    os.remove(dir .. "/running")
    local a = actions_with(dir)
    t.ok(a.rex_tutor_start and a.rex_tutor_reset and a.rex_tutor_uninstall)
    t.ok(not a.rex_tutor_close, "no Close Tutor")
  end)

  t.it("while the tutor runs: Close Tutor too", function()
    local f = io.open(dir .. "/running", "wb"); f:write("1"); f:close()
    t.ok(actions_with(dir).rex_tutor_close)
    os.remove(dir .. "/running")
  end)
end)
