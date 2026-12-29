-- The live coach. Runs inside the rex-tutor session as:
--   rex do <rex-tutor.lua> mode=coach keys=<keyfile> --all
-- (dev tree: rex do coach.lua keys=<keyfile> --all)
local M = {}

local DEBOUNCE = 0.15
local WIDTH = 48

function M.run(args)
  local store = require("lib.store")
  local rexio = require("lib.rexio")
  local render = require("lib.render")
  local driver = require("lib.driver")
  local input = require("lib.input")
  local events = require("lib.events")
  local context = require("lib.context")
  local chapters = require(args.chapters or "chapters.index").load()

  local path = args.state and (args.state .. "/progress.json") or store.default_path()
  local dir = path:match("^(.*)/[^/]*$")
  local s, notice = store.load(path)
  rexio.files_root = dir

  -- The floating coach (a viewer pane in the lab) shows this screen file and sends keys to the
  -- same key file this pane reads. The coach itself stays here, in its own session, so closing a
  -- lab tab can't stop it.
  local screen_file, seq_file = dir .. "/screen", dir .. "/screen.seq"
  -- While the tutor runs, a marker in its folder tells the palette to offer Close Tutor; reloading
  -- the config makes the palette pick that up (not in tests: they pass reload=false).
  local function set_running(on)
    if on then
      local f = io.open(dir .. "/running", "wb"); if f then f:write("1"); f:close() end
    else
      os.remove(dir .. "/running")
    end
    if args.reload ~= false and args.keys then rexio.reload_later(args.rex_bin) end
  end
  -- A previous run may have left "quit" here; clear it before any viewer starts reading.
  rex.exec({ "mkdir", "-p", dir })
  do local q = io.open(seq_file, "wb"); if q then q:write("0\n"); q:close() end end
  local width, height = WIDTH, nil
  local osc = nil
  -- Status reports (the tab badge) go out from this pane and, with the next screen, from the viewer.
  local cio = setmetatable({
    status = function(state, msg) rexio.status(state, msg); osc = rexio.osc_status(state, msg) end,
  }, { __index = rexio })

  -- Questions for the AI, numbered from 1 each run; last run's answers are cleared.
  local ask_n = 0
  rex.exec({ "rm", "-rf", dir .. "/ask" })
  local d = driver.new({
    io = cio, store = s, chapters = chapters, notice = notice,
    viewer = args.keys and { command = input.viewer_command(args.keys, screen_file, seq_file) } or nil,
    save = function(st) store.save(path, st) end,
    bell = function() io.write("\a") end,
    -- The Mac's keyboard layout, to mention shortcuts that may sit on other keys (read-only).
    keyboard = (function()
      local ok, r = pcall(rex.exec, { "defaults", "read", "com.apple.HIToolbox", "AppleCurrentKeyboardLayoutInputSourceID" })
      return ok and r and r.ok and (r.stdout:gsub("%s+$", "")) or nil
    end)(),
    -- The practice block: a marker the palette file looks for, then a reload so Rex starts or stops it.
    declare_blocks = function(on)
      local marker = dir .. "/blocks-on"
      if on then
        local f = io.open(marker, "wb"); if f then f:write("1"); f:close() end
      elseif not os.remove(marker) then
        return -- it wasn't declared
      end
      if args.reload ~= false and args.keys then rexio.reload_later(args.rex_bin) end
    end,
    write_file = function(name, src, keep)
      local old = keep and io.open(dir .. "/" .. name, "rb")
      if old then old:close(); return end
      local sub = name:match("^(.*)/[^/]*$")
      if sub then rex.exec({ "mkdir", "-p", dir .. "/" .. sub }) end
      local f = io.open(dir .. "/" .. name, "wb")
      if f then f:write(src); f:close() end
    end,
    files_dir = (function()
      local home = os.getenv("HOME") or ""
      if home ~= "" and dir:sub(1, #home) == home then return "~" .. dir:sub(#home + 1) end
      return dir
    end)(),
    log = function(line)
      local f = io.open(dir .. "/tutor.log", "ab")
      if f then f:write(os.date("%H:%M:%S "), line, "\n"); f:close() end
    end,
    now = os.time,
    labels = args.coach_label and { coach = args.coach_label, lab = args.lab_label } or nil,
    coach_block = rex.block_id,
    plugin_path = args.plugin,
    shuffle = true,
    -- AI agents on this Mac, for Ask the AI (looked up once; never in tests).
    agents = args.keys and args.helper ~= false and require("lib.agents").detect() or nil,
    -- One question: write the prompts to ask/<n>/ and run the agent there in the background, in
    -- the learner's login shell (their PATH). The answer appears as ask/<n>/answer (empty if the
    -- agent failed, so the tutor says so at once instead of waiting).
    ask_run = function(agent_id, system, prompt)
      local script = require("lib.ask").script(agent_id)
      if not script then return nil end
      ask_n = ask_n + 1
      local qdir = dir .. "/ask/" .. ask_n
      rex.exec({ "mkdir", "-p", "-m", "700", dir .. "/ask" })
      rex.exec({ "mkdir", "-m", "700", qdir })
      for name, text in pairs({ ["system.txt"] = system, ["prompt.txt"] = prompt }) do
        local f = io.open(qdir .. "/" .. name, "wb"); if f then f:write(text); f:close() end
      end
      rex.exec.start({ os.getenv("SHELL") or "/bin/zsh", "-ilc", 'cd "$0" || exit; ' .. script .. '; mv answer.tmp answer 2>/dev/null || : > answer', qdir },
        { detach = true })
      return ask_n
    end,
    ask_read = function(n)
      local f = io.open(dir .. "/ask/" .. n .. "/answer", "rb")
      if not f then return nil end
      local text = f:read("*a"); f:close()
      return text
    end,
  })

  local seq = 0
  local function publish(text)
    local f = io.open(screen_file .. ".tmp", "wb")
    if not f then return end
    f:write(text); f:close()
    os.rename(screen_file .. ".tmp", screen_file)
    seq = seq + 1
    local q = io.open(seq_file, "wb")
    if q then q:write(tostring(seq), "\n"); q:close() end
  end

  -- context.json, for agents (lib/context.lua): rewritten only when something in it changed.
  local context_file, last_context = dir .. "/context.json", nil
  local function write_context(model, running)
    local ch = chapters[d.idx] or {}
    local c = context.build(model, s, { version = require("lib.version"), running = running, now = os.time(),
      coach_block = rex.block_id, lab_session = s.owned.sessions.lab,
      chapter = { id = ch.id, title = ch.title, part = driver.TIER_NAMES[ch.tier or 0], index = d.idx, total = #chapters } })
    c.updated_at = nil
    local key = rex.json.encode(c)
    if key == last_context then return end
    last_context = key
    c.updated_at = os.time()
    context.write(context_file, c)
  end

  -- Write the screen only when it changed, so background events never make the coach flicker.
  local last
  local function redraw()
    local model = d:model()
    pcall(write_context, model, true)
    pcall(d.track, d, model)
    local screen = render.screen(model, width, height)
    if screen == last and not osc then return end
    last = screen
    io.write(screen)
    io.flush()
    publish((osc or "") .. screen)
    osc = nil
  end

  local function guard(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
      d.overlay = { mode = "notice", kind = "info", title = "Something went wrong",
        text = tostring(err) .. "\nPress ⏎ to carry on. Your progress is saved." }
    end
    redraw()
    if d.quit then
      -- Close the whole tutorial: the viewer, the lab, then the coach's own session (which ends
      -- this process). Progress is already saved; Start rebuilds everything where it left off.
      io.write("\27[H\27[2JBye! Start the tutor again any time to carry on.\n")
      local q = io.open(seq_file, "wb")
      if q then q:write("quit\n"); q:close() end
      -- The tutor runs inside its session, so closing it ends this program too: save first.
      local lab = s.owned.sessions.lab
      s.fx, s.viewer = nil, nil
      store.save(path, s)
      set_running(false)
      last_context = nil
      pcall(write_context, d:model(), false)
      if lab then pcall(rexio.close_owned, s, "session", lab) end
      rex.stop(0)
    end
  end

  -- Start listening for keys before the first screen appears, so a key pressed the moment the
  -- tutor shows up isn't lost (older keys in the file are skipped).
  local reader = args.keys and input.reader(args.keys, { from_end = true })
  set_running(true)
  guard(function() d:start() end)
  if args.open then guard(function() d:command("goto " .. args.open) end) end -- asked for from the palette (rex-tutor.lua)
  store.save(path, s)

  -- Events: dropped early unless they come from the lab or coach session, then collected into one
  -- burst per session (lib/events.lua) and dispatched after a short debounce.
  local handle = events.new(d, rex.after, function(sid, burst)
    guard(function() d:burst(sid, burst) end)
  end, DEBOUNCE, function(name, ev)
    guard(function() d:server_event(name, ev) end)
  end)
  local listened = {}
  for name in pairs(events.PRIORITY) do listened[name] = true end
  for name in pairs(events.SERVER) do listened[name] = true end
  for name in pairs(listened) do
    rex.on(name, function(ctx, ev) handle(name, ctx, ev) end)
  end

  -- Fit the floating coach: draw at its size, with the status bar on its last line.
  rex.on("terminal.size_changed", function(ctx, ev)
    local v = s.viewer
    if not (v and ctx.block_id and ctx.block_id == v.block) then return end
    local p = ev.payload or ev
    local cols, rows = tonumber(p.columns), tonumber(p.rows)
    if cols then
      local w2 = math.max(36, math.min(72, cols))
      local h2 = rows and rows >= 12 and rows or nil
      if w2 ~= width or h2 ~= height then width, height = w2, h2; last = nil; redraw() end
      guard(function() d:viewer_size(cols, tonumber(rows)) end)
    end
  end)

  -- Keys from the reader file, and commands from the palette ("goto <chapter>").
  local command_file = dir .. "/command"
  rex.every(0.1, function()
    if reader then
      for _, k in ipairs(reader:read()) do guard(function() d:key(k) end) end
    end
  end)
  rex.every(0.5, function()
    local ov = d.overlay
    if ov and ov.mode == "ask" and ov.state == "thinking" then guard(function() d:ask_poll() end) end
    local f = io.open(command_file, "rb")
    if not f then return end
    local line = f:read("*a"); f:close()
    os.remove(command_file)
    guard(function() d:command(line) end)
  end)

  -- Keep the boss timer ticking, and watch for a command's output on steps that need it.
  rex.every(1, function()
    guard(function() d:tick() end)
    guard(function() d:poll_keys() end)
    guard(function() d:poll() end)
    guard(function() d:settle() end)
  end)
end

if not REX_TUTOR_LIBRARY then
  local here = debug.getinfo(1, "S").source:gsub("^@", "")
  local root = here:match("^(.*)/[^/]*$") or "."
  package.path = root .. "/?.lua;" .. package.path
  M.run(rex.args)
  return -- script mode: returning the module would make `rex do` try to print it as JSON
end

return M
