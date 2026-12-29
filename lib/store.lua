-- Progress persistence: ~/.local/state/rex-tutor/progress.json (schema 1).
local store = {}

store.SCHEMA = 1
store.UNKNOWN_VERSION = "0"
store.NOTICE_RESET = "Your saved progress couldn't be read; started fresh (backup kept)."

function store.default_path()
  return (os.getenv("REX_TUTOR_STATE") or (os.getenv("HOME") .. "/.local/state/rex-tutor")) .. "/progress.json"
end

function store.default()
  return {
    schema = store.SCHEMA, chapter = "express", step = 1,
    done_chapters = {}, stars = {}, leitner = {}, timings = {},
    stats = { hints = 0, skips = 0 },
    owned = { sessions = {}, windows = {}, blocks = {} },
    seen = require("lib.version"),
  }
end

-- Fill keys missing from `s` with defaults (one level deep for nested tables).
local function fill(s, d)
  for k, v in pairs(d) do
    if s[k] == nil then
      s[k] = v
    elseif type(v) == "table" and type(s[k]) == "table" then
      for k2, v2 in pairs(v) do if s[k][k2] == nil then s[k][k2] = v2 end end
    end
  end
  return s
end

local function read(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local data = f:read("*a"); f:close()
  return data
end

function store.load(path)
  local data = read(path)
  if not data then return store.default(), nil end
  local ok, s = pcall(rex.json.decode, data)
  if ok and type(s) == "table" and s.schema == store.SCHEMA then
    -- Progress from before the tutor noted which version was last seen (1.2.0 and older): say so, or
    -- the defaults would fill in today's, and what's new would never be shown.
    if type(s.seen) ~= "string" then s.seen = store.UNKNOWN_VERSION end
    return fill(s, store.default()), nil
  end
  os.rename(path, path .. ".bak-" .. os.time())
  local fresh = store.default()
  -- A newer or partly broken file may still say which sessions are ours; keep that, so we never
  -- create duplicates of them (the rest of the progress starts fresh).
  if ok and type(s) == "table" and type(s.owned) == "table" and type(s.owned.sessions) == "table" then
    for role, id in pairs(s.owned.sessions) do
      if type(id) == "string" then fresh.owned.sessions[role] = id end
    end
  end
  return fresh, store.NOTICE_RESET
end

-- Move the saved position to the start of a chapter (its intro). XP, stars and answers stay.
function store.go_to(s, chapter_id)
  if type(chapter_id) ~= "string" or chapter_id == "" then return false end
  s.chapter, s.step, s.phase, s.quiz_i, s.fx, s.back = chapter_id, 1, "intro", nil, nil, nil
  return true
end

-- Visit a chapter and come back: go to its start, remembering where the learner was. When it's
-- finished, store.come_back returns them there. Choosing any other chapter forgets it.
function store.visit(s, chapter_id)
  local back = { chapter = s.chapter, step = s.step, phase = s.phase, quiz_i = s.quiz_i, visiting = chapter_id,
    back = s.back } -- a visit started during another returns to that one first
  if not store.go_to(s, chapter_id) then return false end
  s.back = back
  return true
end

-- The chapter just finished was a visit: restore the saved position. Returns true if it was.
function store.come_back(s, finished_id)
  local b = s.back
  if type(b) ~= "table" or b.visiting ~= finished_id or type(b.chapter) ~= "string" then return false end
  s.chapter, s.step, s.phase, s.quiz_i = b.chapter, tonumber(b.step) or 1, b.phase, tonumber(b.quiz_i)
  s.fx, s.back = nil, type(b.back) == "table" and b.back or nil
  return true
end

function store.save(path, s)
  local dir = path:match("^(.*)/[^/]*$")
  if dir then rex.exec({ "mkdir", "-p", dir }) end
  local tmp = path .. ".tmp"
  local f = assert(io.open(tmp, "w"))
  f:write(rex.json.encode(s, { indent = true }))
  f:close()
  assert(os.rename(tmp, path))
end

return store
