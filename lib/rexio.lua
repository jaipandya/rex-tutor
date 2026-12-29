-- The only module that talks to Rex. Everything it creates is recorded in store.owned, and it
-- refuses to close anything that isn't recorded there.
local rexio = {}

local SHELL = "com.superlogical.terminal.shell"
local attached = {}
local pid_cache = {}

local function check(res, err, what)
  if res == nil then error((what or "rex call") .. ": " .. tostring(err), 0) end
  return res
end

-- A script's connection must attach to a session before most calls that act on it.
function rexio.attach(session_id)
  if attached[session_id] then return end
  local _, err = rex.call("session.attach", { session_id = session_id })
  if err then error("attach " .. session_id .. ": " .. tostring(err), 0) end
  attached[session_id] = true
end

local function sessions_by_id()
  local out, by_label = {}, {}
  local r = rex.call("session.list") or {}
  for _, s in ipairs(r.sessions or {}) do
    out[s.session_id] = s
    if s.label and not by_label[s.label] then by_label[s.label] = s.session_id end
  end
  return out, by_label
end

rexio.LAB_LABEL = "Tutor"
rexio.CARD_FLAVOR = "com.rextutor.today.card"
rexio.VIEWER_FLAVOR = "com.superlogical.viewer.file"
rexio.ENGINE_LABEL = "Tutor (background)"

-- Blocks in a session, including detached ones (the engine runs detached).
function rexio.list_blocks(session_id)
  rexio.attach(session_id)
  local r = rex.call("session.list_blocks", { session_id = session_id }) or {}
  return r.blocks or {}
end

-- Is this session one the tutor made? Only if our engine block is in it: "Tutor" is a common
-- name, and a learner's own session called Tutor must never be adopted (or later closed).
local function has_engine(session_id)
  local ok, blocks = pcall(rexio.list_blocks, session_id)
  if not ok then return false end
  for _, b in ipairs(blocks) do if b.label == rexio.ENGINE_LABEL then return true end end
  return false
end

-- Find (by recorded id) or create the tutor's session. Never renames anything.
-- Returns {lab = id}. (Older versions also had a separate coach session; the launcher retires it.)
function rexio.ensure_sessions(store, labels)
  local label = (labels and labels.lab) or rexio.LAB_LABEL
  store.owned.sessions = store.owned.sessions or {}
  local live, by_label = sessions_by_id()
  local id = store.owned.sessions.lab
  if not (id and live[id]) and by_label[label] and has_engine(by_label[label]) then
    -- No record (lost or reset progress), but our own session is still there: use it.
    id = by_label[label]
  end
  if not (id and live[id]) then
    -- It starts with a plain shell tab, so the learner has somewhere to work and fixture tabs
    -- created later (focus=false) never become the active tab.
    local r = check(rex.call("session.create", { label = label,
      initial_windows = { { window_label = "Home", layout = rex.layout.block{ flavor = SHELL, label = "home" } } } }),
      nil, "create session " .. label)
    id = r.session_id
  end
  store.owned.sessions.lab = id
  return { lab = id }
end

-- The name of one of the learner's own sessions (the first in their list that isn't the tutor's),
-- to name in the "switch sessions" step. Only names are read, never anything inside a session.
function rexio.other_session(store)
  local mine = {}
  for _, id in pairs(store.owned.sessions or {}) do mine[id] = true end
  local r = rex.call("session.list") or {}
  for _, s in ipairs(r.sessions or {}) do
    if not mine[s.session_id] and s.label and s.label ~= "" then return s.label end
  end
  return nil
end

-- Reload Rex's config a couple of seconds from now, in a process of its own. The tutor's palette
-- actions (Start, Close, Reset) are often what caused the change, and a reload while an action is
-- still running ends that action with an error; waiting lets it finish first.
function rexio.reload_later(rex_bin)
  local q = function(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
  return pcall(rex.exec.start, { "sh", "-c", "sleep 2; " .. q(rex_bin or "rex") .. " config reload >/dev/null 2>&1" }, { detach = true })
end

-- Can this Rex do what a chapter needs? "blocks": the server makes panes that aren't terminals, and
-- the installed palette file knows how to declare the practice block. Returns true, or false and
-- why: "version" (Rex can't) or "install" (the palette file is missing or from an older tutor).
function rexio.supports(feature, opts)
  if feature ~= "blocks" then return false, "version" end
  local found = false
  for _, c in ipairs((rex.call("block_creator.list") or {}).creators or {}) do
    for _, fl in ipairs(c.flavors or {}) do if fl.flavor == rexio.VIEWER_FLAVOR then found = true end end
  end
  if not found then return false, "version" end
  local f = opts and opts.plugin_path and io.open(opts.plugin_path, "rb")
  local src = f and f:read("*a") or ""
  if f then f:close() end
  if not src:find("rex_tutor_today", 1, true) then return false, "install" end
  return true
end

-- Every session's id and label: names only, never anything inside a session. Lets a step pick a
-- name nobody uses, and find the session the learner made with it.
function rexio.list_sessions()
  local out = {}
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do out[#out + 1] = { id = s.session_id, label = s.label } end
  return out
end

-- Claim a session the learner made at the tutor's request, so the tutor may close it later.
function rexio.own_session(store, role, id)
  if role == "lab" or role == "coach" then error("own_session: reserved role", 0) end
  store.owned.sessions[role] = id
end

-- Start the tutor program in a detached block of the session: it runs, but in no tab, so closing
-- tabs can't stop it. It ends when the session does.
function rexio.start_engine(store, session_id, argv)
  rexio.attach(session_id)
  local r = check(rex.call("session.new_block", { session_id = session_id, flavor = SHELL,
    label = rexio.ENGINE_LABEL, options = { command = argv } }), nil, "start the tutor")
  local id = r.block_id or (r.block_ids and r.block_ids[1])
  store.owned.blocks[id] = true
  return id
end

function rexio.view(session_id)
  rexio.attach(session_id)
  return check(rex.session.view{ session_id = session_id }, nil, "view " .. session_id)
end

local function clients()
  local r = rex.call("client.list") or {}
  return r.clients or {}
end

function rexio.app_pids()
  local out = {}
  for _, c in ipairs(clients()) do
    if c.info and c.info.kind == "app" and c.principal and c.principal.pid then out[c.principal.pid] = true end
  end
  return out
end

function rexio.client_pid(client_id)
  if not client_id then return nil end
  if pid_cache[client_id] == nil then
    for _, c in ipairs(clients()) do
      if c.principal then pid_cache[c.client_id] = c.principal.pid end
    end
  end
  return pid_cache[client_id]
end

-- spec.folder: start the pane in this folder of the tutor's own files (rexio.files_root, set by coach.lua).
local function block_layout(spec)
  local cwd = spec.folder and rexio.files_root and (rexio.files_root .. "/" .. spec.folder) or nil
  local options = (spec.command or cwd) and { command = spec.command, cwd = cwd } or nil
  return rex.layout.block{ flavor = SHELL, label = spec.label, options = options }
end

local DIRS = {
  right = { "horizontal", "after" }, left = { "horizontal", "before" },
  below = { "vertical", "after" }, above = { "vertical", "before" },
}

-- Give up our claim on panes we just made, so the app that shows them owns (and sizes) them.
-- Without this the tutor's own connection keeps them, and the app says "sized by another client".
local function disown(session_id, ids)
  if #ids > 0 then pcall(rex.call, "session.disown_block", { session_id = session_id, block_ids = ids }) end
end
rexio.disown = disown

-- Build fixture panes in the lab session. spec: list of
--   {name, kind="window", window_label=, label=, command=}
--   {name, kind="split", of=<name>, dir="right"|"left"|"below"|"above", ratio=<new pane's share>, label=, command=}
-- Returns {[name] = block_id}. Everything is created with focus=false.
function rexio.make_fixture(store, session_id, spec)
  rexio.attach(session_id)
  local ids = {}
  for _, f in ipairs(spec) do
    if f.kind == "window" then
      local r = check(rex.session.new_window{ session_id = session_id, focus = false,
        window_label = f.window_label, layout = block_layout(f) })
      ids[f.name] = r.block_ids[1]
      if r.window_id then store.owned.windows[r.window_id] = true end
    else
      local d = assert(DIRS[f.dir], "make_fixture: bad dir " .. tostring(f.dir))
      local share = f.ratio or 0.5
      local before_ratio = (d[2] == "before") and share or (1 - share)
      local r = check(rex.session.new_split{ session_id = session_id, anchor_id = assert(f.anchor_id or ids[f.of], "unknown anchor " .. tostring(f.of)),
        direction = d[1], side = d[2], ratio = before_ratio, focus = false, layout = block_layout(f) })
      ids[f.name] = r.block_ids[1]
    end
    store.owned.blocks[ids[f.name]] = true
  end
  local made = {}
  for _, id in pairs(ids) do made[#made + 1] = id end
  disown(session_id, made)
  return ids
end

-- A floating layer with one block in a lab window (the coach's viewer). focus=false: the
-- learner's focus and active tab never change.
function rexio.new_floating(store, session_id, window_id, bounds, spec)
  rexio.attach(session_id)
  local r = check(rex.call("session.new_layer", { session_id = session_id, window_id = window_id, bounds = bounds,
    focus = false, layout = block_layout(spec) }), nil, "float the coach")
  local id = r.block_ids[1]
  store.owned.blocks[id] = true
  disown(session_id, { id })
  return id
end

-- Zoom a pane, or undo it (the tutor redirects a zoom that landed on its own window).
function rexio.zoom(store, session_id, block_id, on)
  if session_id ~= store.owned.sessions.lab then error("zoom: not the tutor's session", 0) end
  rexio.attach(session_id)
  rex.call("session.zoom_block", { session_id = session_id, block_id = block_id, zoom = on })
end

-- What a pane in the tutor's session printed since byte FROM of its output (screen and
-- scrollback). Returns the new text and the output's length now. Asks for one byte first, to learn
-- the length without copying the whole scrollback, then reads only the part after FROM.
function rexio.read_since(store, session_id, block_id, from)
  if session_id ~= store.owned.sessions.lab then error("read_since: not the tutor's session", 0) end
  rexio.attach(session_id)
  local head = rex.call("block.method", { session_id = session_id, block_id = block_id, method = "format",
    args = { trim = true, max_bytes = 1 } }) or {}
  local total = tonumber(head.total) or #(head.content or "")
  if not head.id then
    local all = head.content or ""
    if from > #all then from = 0 end
    return all:sub(from + 1), #all
  end
  if from > total then from = 0 end
  if from == total then return "", total end
  if total - from > 65536 then from = total - 65536 end
  local part = rex.call("block.method", { session_id = session_id, block_id = block_id, method = "blob_read",
    args = { id = head.id, offset = from, max_bytes = 65536 } }) or {}
  return part.data or "", total
end

-- Minimise a floating layer in the lab, or return it to normal (the tutor restores itself).
function rexio.set_layer_state(store, session_id, layer_id, state)
  if session_id ~= store.owned.sessions.lab then error("set_layer_state: not the tutor's session", 0) end
  rexio.attach(session_id)
  rex.call("session.set_layer_state", { session_id = session_id, layer_id = layer_id, state = state })
end

-- Move or resize a floating layer in the lab (the tutor keeps its own width).
function rexio.resize_layer(store, session_id, layer_id, bounds)
  if session_id ~= store.owned.sessions.lab then error("resize_layer: not the tutor's session", 0) end
  rexio.attach(session_id)
  rex.call("session.resize_layer", { session_id = session_id, layer_id = layer_id, bounds = bounds })
end

-- Restore a tab's layout after a zoom (the tutor tidies up after a "show me: zoom" question).
function rexio.unzoom(store, session_id, window_id)
  if session_id ~= store.owned.sessions.lab then error("unzoom: not the tutor's session", 0) end
  rexio.attach(session_id)
  rex.call("session.zoom_block", { session_id = session_id, window_id = window_id, zoom = false })
end

-- Focus a pane in the lab session (used to hand focus back after the learner clicks the coach).
function rexio.focus(store, session_id, block_id)
  if session_id ~= store.owned.sessions.lab then error("focus: not the lab session", 0) end
  rexio.attach(session_id)
  rex.call("session.focus_block", { session_id = session_id, block_id = block_id })
end

-- Names (sorted) of fixture blocks that are no longer anywhere in the view.
function rexio.missing(store, view, fixture)
  local present = {}
  for _, w in ipairs(view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do present[b.block_id] = true end
    end
  end
  local out = {}
  for name, id in pairs(fixture) do if not present[id] then out[#out + 1] = name end end
  table.sort(out)
  return out
end

function rexio.close_owned(store, kind, id)
  if kind == "session" then
    local owned = false
    for _, sid in pairs(store.owned.sessions) do if sid == id then owned = true end end
    if not owned then error("not owned: " .. tostring(id), 0) end
    rexio.attach(id)
    rex.call("session.destroy", { session_id = id })
    attached[id] = nil
    for role, sid in pairs(store.owned.sessions) do if sid == id then store.owned.sessions[role] = nil end end
  elseif kind == "window" then
    if not store.owned.windows[id] then error("not owned: " .. tostring(id), 0) end
    rexio.attach(store.owned.sessions.lab)
    rex.call("session.close_window", { session_id = store.owned.sessions.lab, window_id = id })
    store.owned.windows[id] = nil
  elseif kind == "block" then
    if not store.owned.blocks[id] then error("not owned: " .. tostring(id), 0) end
    rexio.attach(store.owned.sessions.lab)
    rex.call("block.close", { session_id = store.owned.sessions.lab, block_id = id })
    store.owned.blocks[id] = nil
  else
    error("close_owned: unknown kind " .. tostring(kind), 0)
  end
end

-- Close the practice block's cards in the tutor's own session (nothing else, nowhere else).
function rexio.close_cards(store)
  local lab = store.owned.sessions.lab
  if not lab then return end
  for _, b in ipairs(rexio.list_blocks(lab)) do
    if b.flavor == rexio.CARD_FLAVOR then rex.call("block.close", { session_id = lab, block_id = b.block_id }) end
  end
end

-- What each open card shows, asked of the card itself (its `show` method). One that doesn't answer
-- is left out.
function rexio.cards(store)
  local lab, out = store.owned.sessions.lab, {}
  if not lab then return out end
  for _, b in ipairs(rexio.list_blocks(lab)) do
    if b.flavor == rexio.CARD_FLAVOR then
      local r = rex.call("block.method", { session_id = lab, block_id = b.block_id, method = "show", args = {} })
      r = r and (r.result or r)
      if type(r) == "table" and r.title then out[#out + 1] = { title = r.title, items = r.items or {} } end
    end
  end
  return out
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function base64(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local q = { math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64 }
    out[#out + 1] = B64:sub(q[1] + 1, q[1] + 1) .. B64:sub(q[2] + 1, q[2] + 1) ..
      (b and B64:sub(q[3] + 1, q[3] + 1) or "=") .. (c and B64:sub(q[4] + 1, q[4] + 1) or "=")
  end
  return table.concat(out)
end
rexio.base64 = base64

-- OSC 7501 program status report (Program Status Protocol), as a string.
function rexio.osc_status(state, msg)
  local body = "state=" .. state .. ":app=rextutor"
  if msg then body = body .. ":msg=" .. base64(msg) end
  return "\27]7501;" .. body .. "\27\\"
end

function rexio.status(state, msg)
  io.write(rexio.osc_status(state, msg))
  io.flush()
end

-- The learner's keymap (lib/keys.lua). Read-only: the tutor reads the Mac app's Settings shortcuts
-- file and asks the server what each key does; it changes neither.
local SHORTCUTS = "/Library/Application Support/com.superlogical.rex/Shortcuts/shortcuts.json"

-- The Settings shortcuts file's contents, or nil (no file, not a Mac, too big to be one).
local function read_shortcuts()
  local home = os.getenv("HOME")
  if not home or home == "" or home:sub(1, 1) ~= "/" then return nil end
  local f = io.open(home .. SHORTCUTS, "rb")
  if not f then return nil end
  local raw = f:read(require("lib.keys").MAX_FILE + 1)
  f:close()
  if not raw or #raw > require("lib.keys").MAX_FILE then return nil end
  return raw
end

-- What changes when the app's Settings shortcuts change: the file itself (it's small).
function rexio.shortcuts_stamp() return read_shortcuts() or "" end

-- client.keymap with the app's defaults for what the course teaches, the Settings shortcuts (when
-- the app runs on this machine) and, from the server, the config file's bindings. Returns the
-- resolved bindings. Sends no actions, so the server keeps nothing for this connection.
function rexio.keymap(with_settings)
  local keys = require("lib.keys")
  local req = { defaults = { keys.default_layer() }, server_actions = "none" }
  local layer = with_settings and keys.settings_layer(read_shortcuts(), rex.json.decode) or nil
  if layer then req.overrides = { layer } end
  local r, err = rex.call("client.keymap", req)
  if not r and req.overrides then
    -- The server refused the Settings shortcuts (a newer file format, say): go on without them,
    -- so the config file's bindings still count.
    req.overrides = nil
    r, err = rex.call("client.keymap", req)
  end
  if not r then error("keymap: " .. tostring(err), 0) end
  return r.bindings or {}
end

return rexio
