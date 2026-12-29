-- Rex Tutor — a hands-on tutorial for the Rex terminal, inside Rex.
--
-- Install:   rex do rex-tutor.lua install=true     (then ⇧⌘P → "Rex Tutor: Start or Resume")
-- Start:     rex do rex-tutor.lua                  (without the palette)
-- Reset:     rex do rex-tutor.lua reset=true
-- Uninstall: rex do rex-tutor.lua uninstall=true
local MIN_API = 31
local HOME = os.getenv("HOME") or ""
local INSTALL_DIR = rex.args.install_dir or (HOME .. "/.local/share/rex-tutor")
local INSTALL_PATH = INSTALL_DIR .. "/rex-tutor.lua"

local args = rex.args

-- The Rex server (which runs palette actions) has a minimal PATH without `rex`, so always use an
-- absolute path: the one the palette plugin passes in, or the one Rex puts in REX_BIN_DIR.
local REX_BIN = args.rex_bin or (os.getenv("REX_BIN_DIR") and (os.getenv("REX_BIN_DIR") .. "/rex")) or "rex"

local function self_path()
  return (debug.getinfo(1, "S").source:gsub("^@", ""))
end

-- Coach mode: this same file, started inside the coach pane.
if args.mode == "coach" then
  REX_TUTOR_LIBRARY = true
  require("coach").run(args)
  return
end

-- Self-test: every module loads from this file alone.
if args.selftest then
  REX_TUTOR_LIBRARY = true
  for _, m in ipairs({ "lib.layout", "lib.engine", "lib.quiz", "lib.leitner", "lib.store", "lib.game",
    "lib.render", "lib.rexio", "lib.input", "lib.flow", "lib.driver", "lib.check", "lib.events",
    "lib.initpatch", "lib.plugin_template", "coach", "chapters.index" }) do
    require(m)
  end
  local n = #require("chapters.index").load()
  print("ok (" .. n .. " chapters)")
  return
end

local store = require("lib.store")
local rexio = require("lib.rexio")

local state_dir = args.state or ((os.getenv("HOME") or "") .. "/.local/state/rex-tutor")
local path = state_dir .. "/progress.json"
local labels = { lab = args.lab_label or rexio.LAB_LABEL }

-- A message with the learner's own shortcuts in it (lib/keys.lua), or as written if that fails.
local function own_keys(text)
  local ok, out = pcall(function()
    local keys = require("lib.keys")
    keys.set(keys.plan(rexio.keymap(next(rexio.app_pids()) ~= nil)))
    return keys.localize(text)
  end)
  return ok and out or text
end

-- Version check.
local min = tonumber(args.min_api) or MIN_API
local v = rex.call("server.version") or {}
local have = tonumber(v.api_revision) or 0
if have < min then
  print(string.format("Tutor needs Rex 1.0.1 or newer (api revision %d). You have revision %d.", min, have))
  rex.stop(1)
end

-- What a tutor leaves in its folder while it's open: the marker that puts Close Tutor in the
-- palette, and the one that declares the practice block. True if either was still there.
local function clear_markers()
  local running, blocks = os.remove(state_dir .. "/running"), os.remove(state_dir .. "/blocks-on")
  return (running or blocks) ~= nil
end

-- Reset: remove progress and the sessions the tutor owns (its own, an older version's coach session,
-- and any the learner made at its request). Nothing else.
if args.reset then
  local s = store.load(path)
  if not args.yes then
    io.write("This deletes your tutor progress and its session (" .. labels.lab .. "). Type yes to confirm: ")
    io.flush()
    if (io.read("*l") or "") ~= "yes" then print("Nothing changed."); return end
  end
  -- Every session the tutor owns: its own, and any the learner made at its request (Sessions).
  local ids = {}
  for _, id in pairs(s.owned.sessions or {}) do ids[#ids + 1] = id end
  for _, id in ipairs(ids) do pcall(rexio.close_owned, s, "session", id) end
  os.remove(path)
  if clear_markers() and args.reload ~= false then rexio.reload_later(REX_BIN) end
  print("Reset. Start the tutor again to begin fresh.")
  return
end

-- The chapter list (for the palette's "Reset to…" picker).
if args.list then
  local out = {}
  for i, ch in ipairs(require("chapters.index").load()) do
    out[i] = { id = ch.id, title = ch.title, tier = ch.tier }
  end
  print(rex.json.encode(out))
  return
end

-- close=true (the palette's Close Tutor): ask the running tutor to close, which saves progress
-- and closes its session. Never starts anything.
if args.close then
  local s = store.load(path)
  local id = s.owned.sessions.lab
  local function live()
    local r = rex.call("session.list") or {}
    for _, x in ipairs(r.sessions or {}) do if x.session_id == id then return true end end
    return false
  end
  if not (id and live()) then
    -- A marker left by a tutor that didn't close cleanly: tidy it, so Close leaves the palette.
    if clear_markers() and args.reload ~= false then rexio.reload_later(REX_BIN) end
    print("The tutor isn't running.")
    return
  end
  rex.exec({ "mkdir", "-p", state_dir })
  local f = assert(io.open(state_dir .. "/command", "wb")); f:write("close\n"); f:close()
  for _ = 1, 40 do if not live() then break end; rex.sleep(0.1) end
  if live() then
    -- The tutor program isn't answering (it may have crashed): close its session directly.
    s = store.load(path)
    pcall(rexio.close_owned, s, "session", id)
    s.viewer = nil
    store.save(path, s)
    os.remove(state_dir .. "/command")
    if clear_markers() and args.reload ~= false then rexio.reload_later(REX_BIN) end
  end
  print("Closed the tutor. Your progress is saved.")
  return
end

local function read(p) local f = io.open(p, "rb"); if not f then return nil end; local d = f:read("*a"); f:close(); return d end
local function write(p, d)
  rex.exec({ "mkdir", "-p", (p:match("^(.*)/[^/]*$")) })
  local f = assert(io.open(p, "wb")); f:write(d); f:close()
end
local function config_path()
  return args.config or os.getenv("REX_CONFIG") or ((os.getenv("XDG_CONFIG_HOME") or (HOME .. "/.config")) .. "/rex/init.lua")
end
-- Reload the server's config and report any problems it found (they'd otherwise be silent).
local function reload()
  if args.reload == false then return true end
  local r, err = rex.call("server.config_reload")
  if not r then print("⚠️  Couldn't reload the Rex config: " .. tostring(err)); return false end
  for _, d in ipairs(r.diagnostics or {}) do print("⚠️  " .. (type(d) == "table" and (d.message or rex.json.encode(d)) or tostring(d))) end
  return true
end

-- Install: copy the bundle, write the palette plugin, add the marked block to init.lua.
if args.install == true then
  if not REX_TUTOR_BUNDLED then
    print("Install from the bundle: rex do tools/bundle.lua, then rex do dist/rex-tutor.lua install=true")
    rex.stop(1)
  end
  local initpatch = require("lib.initpatch")
  local tpl = require("lib.plugin_template")
  if self_path() ~= INSTALL_PATH then write(INSTALL_PATH, assert(read(self_path()))) end
  local r = rex.exec({ "sh", "-c", "command -v rex" })
  local rex_bin = (r and r.ok and r.stdout:gsub("%s+$", "") ~= "") and r.stdout:gsub("%s+$", "") or REX_BIN
  local extra = {}
  for _, k in ipairs({ "coach_label", "lab_label", "install_dir", "config" }) do
    if args[k] then extra[#extra + 1] = k .. "=" .. tostring(args[k]) end
  end
  if args.reload == false then extra[#extra + 1] = "reload=false" end -- tests: the tutor they start mustn't reload the real config
  write(INSTALL_DIR .. "/plugin.lua", tpl.render({ rex = rex_bin, bundle = INSTALL_PATH, state = state_dir, extra = extra }))
  local cfg = config_path()
  local old = read(cfg)
  local new, changed = initpatch.ensure(old or "", args.install_dir and (INSTALL_DIR .. "/plugin.lua") or nil)
  if changed then
    if old then write(cfg .. ".bak-rex-tutor-" .. os.time(), old) end
    write(cfg, new)
  end
  -- Before the rename this was rex-quest: bring progress over, and tidy the old files. Only the
  -- default places (or ones a test names); a tutor that's still running keeps its old state folder.
  local legacy_share = args.legacy_share or (not args.install_dir and (HOME .. "/.local/share/rex-quest")) or nil
  local legacy_state = args.legacy_state or (not args.state and (HOME .. "/.local/state/rex-quest")) or nil
  if legacy_state and legacy_state ~= state_dir then
    local old_progress = read(legacy_state .. "/progress.json")
    if old_progress and not read(state_dir .. "/progress.json") then
      rex.exec({ "mkdir", "-p", state_dir })
      write(state_dir .. "/progress.json", old_progress)
      print("Moved your progress from " .. legacy_state .. ".")
    end
    local running = false
    for _, x in ipairs(rexio.list_sessions()) do if x.label == (args.lab_label or rexio.LAB_LABEL) then running = true end end
    if old_progress and not running then rex.exec({ "rm", "-rf", legacy_state }) end
  end
  if legacy_share and legacy_share ~= INSTALL_DIR then
    os.remove(legacy_share .. "/plugin.lua"); os.remove(legacy_share .. "/rex-quest.lua")
    rex.exec({ "rmdir", legacy_share })
  end
  if args.reload ~= false then
    reload()
    local acts = rex.exec({ rex_bin, "actions" })
    if not (acts and acts.ok and acts.stdout:find("rex_tutor_start", 1, true)) then
      print("⚠️  Installed, but Rex didn't load the palette entries. I added them to " .. cfg ..
        "; if Rex reads a different config file, add the block there, then run: rex config reload")
      rex.stop(1)
    end
  end
  print(own_keys("🦖 Installed. Press ⇧⌘P and type Tutor."))
  return
end

-- Uninstall: remove exactly our block and our files. Progress stays.
if args.uninstall then
  local initpatch = require("lib.initpatch")
  local cfg = config_path()
  local old = read(cfg)
  if old then
    local new, changed = initpatch.remove(old)
    if changed then
      write(cfg .. ".bak-rex-tutor-" .. os.time(), old)
      write(cfg, new)
    end
  end
  pcall(function() rexio.close_cards((store.load(path))) end) -- before Rex stops running their block
  clear_markers()
  os.remove(INSTALL_DIR .. "/plugin.lua")
  os.remove(INSTALL_PATH)
  reload()
  print("Uninstalled. Your progress is kept in " .. state_dir .. ".")
  return
end

-- A bundled copy keeps itself at a stable path, so the coach always runs from there.
local entry = self_path()
if REX_TUTOR_BUNDLED and entry ~= INSTALL_PATH then
  local src = assert(io.open(entry, "rb")); local data = src:read("*a"); src:close()
  rex.exec({ "mkdir", "-p", (INSTALL_PATH:match("^(.*)/[^/]*$")) })
  local dst = assert(io.open(INSTALL_PATH, "wb")); dst:write(data); dst:close()
  entry = INSTALL_PATH
end

local s, notice = store.load(path)
-- Older versions ran the coach in a separate "rex-tutor" session beside "rex-tutor-lab". Retire
-- both (they're ours and hold only practice panes, rebuilt on resume): the tutor now runs hidden
-- inside one session called Tutor.
if s.owned.sessions.coach then
  for _, role in ipairs({ "coach", "lab" }) do
    if s.owned.sessions[role] then pcall(rexio.close_owned, s, "session", s.owned.sessions[role]) end
  end
  s.owned.sessions.coach, s.owned.sessions.lab, s.fx, s.viewer = nil, nil, nil, nil
end
local ids = rexio.ensure_sessions(s, labels)
store.save(path, s)
if notice and not args.prepare then print(notice) end

-- Is the tutor program running? (Its detached block exists and its process is alive.)
local function coach_alive()
  for _, b in ipairs(rexio.list_blocks(ids.lab)) do
    if b.label == rexio.ENGINE_LABEL then
      local r = rex.exec({ REX_BIN, "block", "call", "-s", ids.lab, "-b", b.block_id, "process" })
      if r and r.ok and r.stdout:find('"child"', 1, true) then return true end
    end
  end
  return false
end

-- prepare=true (used by the palette's Start action) prints only JSON for the action to read.
local function done(started)
  if args.prepare then
    print(rex.json.encode({ lab = ids.lab, started = started }))
    return true
  end
  return false
end

-- goto=<chapter>: start (or carry on) from that chapter's beginning. XP and stars stay.
local open_first
if args["goto"] then
  local known, needs = false, nil
  for _, c in ipairs(require("chapters.index").load()) do if c.id == args["goto"] then known, needs = true, c.requires end end
  if not known then print("No chapter called " .. tostring(args["goto"]) .. "."); rex.stop(1) end
  if coach_alive() then
    -- The running coach holds the progress in memory: ask it to jump.
    local f = assert(io.open(state_dir .. "/command", "wb")); f:write("goto " .. args["goto"] .. "\n"); f:close()
  elseif needs then
    -- This Rex may not be able to show it: the tutor decides once it's running (coach.lua), so a no
    -- leaves the learner where they were.
    open_first = args["goto"]
  else
    store.go_to(s, args["goto"])
    store.save(path, s)
  end
end

if coach_alive() then
  if done(false) then return end
  print("The tutor is already running in the " .. labels.lab .. " session.")
  return
end

local argv = { REX_BIN, "do", entry, "mode=coach", "keys=" .. state_dir .. "/keys", "state=" .. state_dir,
  "rex_bin=" .. REX_BIN, "plugin=" .. INSTALL_DIR .. "/plugin.lua", "--all" }
if open_first then argv[#argv + 1] = "open=" .. open_first end
if args.chapters then argv[#argv + 1] = "chapters=" .. args.chapters end
if args.lab_label then argv[#argv + 1] = "lab_label=" .. args.lab_label end
if args.reload == false then argv[#argv + 1] = "reload=false" end -- tests: never reload the real config
if args.helper == false then argv[#argv + 1] = "helper=false" end -- tests: no AI helper offer

rex.exec({ "mkdir", "-p", state_dir })
rexio.start_engine(s, ids.lab, argv)
store.save(path, s)
if done(true) then return end

print("🦖 The tutor is ready!\n")
print(own_keys("  Press ⌘K and choose " .. labels.lab .. "."))
print("  The tutor floats in the corner and follows you from tab to tab.")
print("\nHave fun!")
