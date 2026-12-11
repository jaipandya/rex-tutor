-- Live: install / palette Start / uninstall, entirely in temp dirs (never the real init.lua,
-- never the real ~/.local/share, never a real config reload).
local t = require("tests.t")
local rexio = require("lib.rexio")
local store = require("lib.store")

local function run(argv) local r = rex.exec(argv); return (r.stdout or "") .. (r.stderr or ""), r.code end
local function read(p) local f = io.open(p, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
local function write(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function tmpdir() return (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", "")) end

local function engine_blocks(sid)
  local n = 0
  for _, b in ipairs(rexio.list_blocks(sid)) do if b.label == rexio.ENGINE_LABEL then n = n + 1 end end
  return n
end

t.describe("install (live, temp dirs)", function()
  local ts = rex.test_run
  local cfgdir, inst, state = tmpdir(), tmpdir(), tmpdir()
  local cfg = cfgdir .. "/init.lua"
  local USER = 'rex.bind("cmd+d", "pane.split", { direction = "right" })'
  -- An install from before the rename: its block in the config, its files, its progress.
  local old_share, old_state = tmpdir(), tmpdir()
  local OLD_BLOCK = "-- >>> rex-quest (added by Tutor; remove this block or run \"Uninstall Tutor\") >>>\n" ..
    "pcall(dofile, \"" .. old_share .. "/plugin.lua\")\n-- <<< rex-quest <<<\n"
  write(cfg, USER .. "\n" .. OLD_BLOCK)
  write(old_share .. "/plugin.lua", "-- old plugin"); write(old_share .. "/rex-quest.lua", "-- old bundle")
  write(old_state .. "/progress.json", '{"schema":1,"chapter":"02-tabs","xp":0,"stars":{},"done_chapters":["express"],"owned":{"sessions":{},"windows":{},"blocks":{}}}')
  local base = { "rex", "do", rex.root .. "/dist/rex-tutor.lua", "config=" .. cfg, "install_dir=" .. inst,
    "state=" .. state, "reload=false", "helper=false", "lab_label=rex-tutor-inst-lab-" .. ts,
    "legacy_share=" .. old_share, "legacy_state=" .. old_state }
  local function with(extra) local a = {}; for _, x in ipairs(base) do a[#a + 1] = x end; a[#a + 1] = extra; return a end

  t.it("installs: copies the bundle, writes the plugin, adds one block, keeps a backup", function()
    run({ "rex", "do", rex.root .. "/tools/bundle.lua" })
    local out, code = run(with("install=true"))
    t.eq(code, 0, out)
    t.ok(out:find("Press ⇧⌘P and type Tutor", 1, true), out)
    t.ok(read(inst .. "/rex-tutor.lua"), "bundle copied")
    t.ok(read(inst .. "/plugin.lua"), "plugin written")
    local text = read(cfg)
    t.eq(select(2, text:gsub("added by Tutor", "")), 1, "one block")
    t.eq(text:sub(1, #USER), USER, "user line kept")
    t.ok(run({ "ls", cfgdir }):find("init.lua.bak-rex-tutor-", 1, true), "backup kept")
  end)

  t.it("moves over from before the rename: old block out, old files gone, progress kept", function()
    local text = read(cfg)
    t.ok(not text:find("rex-quest", 1, true), "old block removed:\n" .. text)
    t.ok(text:find(USER, 1, true), "the user's own line is untouched")
    t.eq(read(old_share .. "/plugin.lua"), nil); t.eq(read(old_share .. "/rex-quest.lua"), nil)
    t.ok((read(state .. "/progress.json") or ""):find('"02-tabs"', 1, true), "progress moved")
    t.eq(read(old_state .. "/progress.json"), nil, "old state folder tidied")
  end)

  t.it("installing twice still leaves one block", function()
    run(with("install=true"))
    t.eq(select(2, read(cfg):gsub("added by Tutor", "")), 1)
  end)

  t.it("the config still loads and offers its palette actions (Close Tutor only while it runs)", function()
    local out, code = run({ "rex", "config", "check", cfg })
    t.eq(code, 0, out)
    t.ok(out:find("actions: 3", 1, true), "three actions while the tutor isn't running:\n" .. out:sub(1, 300))
    -- Only the main entry's title starts with "Tutor", so typing "tutor" in the palette
    -- puts Start first; Reset and Uninstall rank below it.
    local plugin = read(inst .. "/plugin.lua")
    t.ok(plugin:find('title = "Tutor: Start or Resume"', 1, true), "start action")
    t.ok(plugin:find('title = "Reset Tutor Progress"', 1, true), "reset action")
    t.ok(plugin:find('title = "Uninstall Tutor"', 1, true), "uninstall action")
    t.ok(plugin:find('title = "Close Tutor"', 1, true), "close action")
  end)

  t.it("Start (run from the config file) prepares the sessions and one coach, even twice", function()
    local out, code = run({ "rex", "do", cfg, "--action", "rex_tutor_start" })
    t.eq(code, 0, out)
    run({ "rex", "do", cfg, "--action", "rex_tutor_start" })
    local s = store.load(state .. "/progress.json")
    t.ok(s.owned.sessions.lab, "session recorded")
    rex.sleep(1)
    t.eq(engine_blocks(s.owned.sessions.lab), 1)
  end)

  t.it("still loads with the block left behind after the plugin file is deleted", function()
    os.remove(inst .. "/plugin.lua")
    local out, code = run({ "rex", "config", "check", cfg })
    t.eq(code, 0, out)
  end)

  t.it("uninstall gives back the user's own config byte for byte (no tutor block, old or new)", function()
    run(with("install=true"))
    local out, code = run(with("uninstall=true"))
    t.eq(code, 0, out)
    t.eq(read(cfg), USER .. "\n") -- the line the user had before the old block
    t.eq(read(inst .. "/plugin.lua"), nil, "plugin removed")
    t.ok(out:find("Uninstalled", 1, true), out)
  end)

  t.it("cleans up", function()
    run({ "rex", "do", rex.root .. "/dist/rex-tutor.lua", "state=" .. state, "reset=true", "yes=true",
      "lab_label=rex-tutor-inst-lab-" .. ts, "reload=false", "helper=false" })
    t.ok(not run({ "rex", "ls" }):find("rex-tutor-inst-", 1, true), "sessions removed")
  end)
end)

t.describe("palette Start under the server's PATH (live)", function()
  t.it("never starts a second coach, even when 'rex' isn't on PATH", function()
    local ts = rex.test_run .. "p"
    local state = tmpdir()
    local rex_bin = (rex.exec({ "sh", "-c", "command -v rex" }).stdout:gsub("%s+$", ""))
    local argv = { rex_bin, "do", rex.root .. "/dist/rex-tutor.lua", "prepare=true", "state=" .. state, "rex_bin=" .. rex_bin,
      "lab_label=rex-tutor-path-lab-" .. ts }
    local env = { PATH = "/usr/bin:/bin:/usr/sbin:/sbin" }
    local r1 = rex.exec(argv, { env = env }); rex.sleep(1.5)
    local r2 = rex.exec(argv, { env = env }); rex.sleep(1)
    local s = store.load(state .. "/progress.json")
    local n = s.owned.sessions.lab and engine_blocks(s.owned.sessions.lab) or -1
    run({ rex_bin, "do", rex.root .. "/dist/rex-tutor.lua", "state=" .. state, "reset=true", "yes=true", "reload=false", "helper=false" })
    t.ok(r1.ok, (r1.stdout or "") .. (r1.stderr or ""))
    t.ok((r2.stdout or ""):find('"started":false', 1, true), "second Start reports already running: " .. (r2.stdout or "") .. (r2.stderr or ""))
    t.eq(n, 1, "exactly one Coach")
  end)
end)
