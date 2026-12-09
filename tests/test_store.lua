local t = require("tests.t")
local store = require("lib.store")

local function tmpdir()
  local r = rex.exec({ "mktemp", "-d" })
  return (r.stdout:gsub("%s+$", ""))
end
local function write(path, s) local f = assert(io.open(path, "w")); f:write(s); f:close() end
local function exists(path) local f = io.open(path, "r"); if f then f:close() return true end return false end
local function ls(dir) return rex.exec({ "ls", dir }).stdout end

t.describe("store", function()
  t.it("returns the default store when there is no file", function()
    local s, notice = store.load(tmpdir() .. "/progress.json")
    t.eq(s.schema, 1); t.eq(s.chapter, "express"); t.eq(s.step, 1); t.eq(notice, nil)
  end)

  t.it("round-trips a saved store, creating missing directories", function()
    local path = tmpdir() .. "/deep/er/progress.json"
    local s = store.load(path)
    s.chapter = "02-tabs"; s.step = 3; s.stars["01-panes"] = 1
    store.save(path, s)
    local back = store.load(path)
    t.eq(back.chapter, "02-tabs"); t.eq(back.step, 3); t.eq(back.stars["01-panes"], 1)
  end)

  t.it("backs up a corrupt file and starts fresh with a notice", function()
    local dir = tmpdir(); local path = dir .. "/progress.json"
    write(path, "{not json")
    local s, notice = store.load(path)
    t.eq(s.chapter, "express")
    t.eq(notice, "Your saved progress couldn't be read; started fresh (backup kept).")
    t.ok(ls(dir):find("progress.json.bak-"), "backup kept")
    t.ok(not exists(path), "original moved aside")
  end)

  t.it("treats a future schema like a corrupt file", function()
    local dir = tmpdir(); local path = dir .. "/progress.json"
    write(path, '{"schema": 2, "xp": 999}')
    local s, notice = store.load(path)
    t.eq(s.chapter, "express"); t.ok(notice ~= nil, "notice given")
  end)

  t.it("fills fields missing from an older save with defaults", function()
    local dir = tmpdir(); local path = dir .. "/progress.json"
    write(path, '{"schema": 1, "xp": 50}')
    local s = store.load(path)
    t.eq(s.xp, 50, "unknown keys from older files are kept"); t.eq(s.leitner, {}); t.eq(s.owned.sessions, {})
  end)

  t.it("keeps the record of its own sessions when backing up a future-schema file", function()
    local dir = tmpdir(); local path = dir .. "/progress.json"
    write(path, '{"schema": 2, "xp": 999, "owned": {"sessions": {"coach": "session:c", "lab": "session:l"}, "windows": {}, "blocks": {}}}')
    local s = store.load(path)
    t.eq(s.chapter, "express")
    t.eq(s.owned.sessions, { coach = "session:c", lab = "session:l" })
  end)
end)
