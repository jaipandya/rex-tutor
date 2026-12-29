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

-- The practice block for the chapter on blocks: declared only while the tutor's marker is there.
t.describe("palette file: the practice block", function()
  local dir = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", ""))
  local function touch(name, text) local f = assert(io.open(dir .. "/" .. name, "wb")); f:write(text or "1"); f:close() end
  local function declared(old_rex)
    local got, pkg = {}, { path = "orig" }
    local env = setmetatable({ package = pkg, rex = { action = function() end,
      plugin = not old_rex and function(p) got[#got + 1] = p end or nil } }, { __index = _G })
    local fn = assert(loadstring(tpl.render({ rex = "/usr/bin/rex", bundle = "/tmp/b.lua", state = dir, extra = {} })))
    setfenv(fn, env); fn()
    return got, pkg.path
  end
  rex.exec({ "mkdir", "-p", dir .. "/blocks" })

  t.it("isn't declared without the marker, and the module path stays as it was", function()
    touch("blocks/rex_tutor_today.lua")
    local got, path = declared()
    t.eq(#got, 0); t.eq(path, "orig")
  end)
  t.it("is declared with it, from the tutor's folder", function()
    touch("blocks-on")
    local got, path = declared()
    t.eq(#got, 1); t.eq(got[1].name, "rex-tutor-today"); t.eq(got[1].module, "rex_tutor_today")
    t.ok(path:find(dir .. "/blocks/?.lua", 1, true))
  end)
  t.it("does nothing on a Rex without plugins", function() t.eq(#declared(true), 0) end)
  t.it("puts the tutor's folder last, so it can't hide the learner's own modules", function()
    local _, path = declared(); t.eq(path:sub(1, 5), "orig;")
  end)
  t.it("a Rex that refuses it still gets the palette entries", function()
    local names = {}
    local env = setmetatable({ package = { path = "orig" }, rex = { action = function(a) names[#names + 1] = a.name end,
      plugin = function() error("refused") end } }, { __index = _G })
    local fn = assert(loadstring(tpl.render({ rex = "/usr/bin/rex", bundle = "/tmp/b.lua", state = dir, extra = {} })))
    setfenv(fn, env); t.ok(pcall(fn)); t.ok(#names > 0)
  end)
  t.it("isn't declared when its file is gone", function()
    os.remove(dir .. "/blocks/rex_tutor_today.lua")
    t.eq(#declared(), 0)
  end)
end)
