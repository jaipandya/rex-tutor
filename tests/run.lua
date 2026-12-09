-- Runs every tests/test_*.lua (or only those matching rex.args.only).
-- Usage: rex do tests/run.lua [only=layout] [integration=true]
local here = debug.getinfo(1, "S").source:gsub("^@", "")
local root = here:match("^(.*)/tests/[^/]*$") or "."
package.path = root .. "/?.lua;" .. package.path
rex.root = rex.root or root

local t = require("tests.t")
-- A unique id for this run. Live tests put it in every session label they create, and the leftover
-- check below only ever touches sessions carrying it — never another builder's sessions.
math.randomseed(os.time() + math.floor(os.clock() * 1e6))
rex.test_run = tostring(os.time()) .. "r" .. tostring(math.random(100000, 999999))
local r = rex.exec({ "sh", "-c", "ls " .. root .. "/tests/test_*.lua" })
local files = {}
for line in (r and r.stdout or ""):gmatch("[^\n]+") do
  local name = line:match("tests/(test_[%w_]+)%.lua$")
  local integ = name and name:find("_integration$")
  if name and ((rex.args.integration and integ) or (not rex.args.integration and not integ)) and (not rex.args.only or name:find(rex.args.only, 1, true)) then
    files[#files + 1] = name
  end
end
table.sort(files)

for _, name in ipairs(files) do
  local ok, err = pcall(require, "tests." .. name)
  if not ok then
    t.failed = t.failed + 1
    t.failures[#t.failures + 1] = name .. " (load error)\n    " .. tostring(err)
  end
end

-- Live tests must leave nothing behind in the user's Rex. Any leftover test session is a failure
-- (and gets removed, so it never clutters the sidebar).
if rex.args.integration then
  local r = rex.call("session.list") or {}
  for _, sess in ipairs(r.sessions or {}) do
    if (sess.label or ""):find(rex.test_run, 1, true) then
      t.failed = t.failed + 1
      t.failures[#t.failures + 1] = "leftover test session " .. sess.label .. " (removed)"
      rex.exec({ "rex", "kill", sess.session_id })
    end
  end
end

for _, f in ipairs(t.failures) do print("FAIL " .. f) end
print(string.format("%d passed, %d failed", t.passed, t.failed))
if t.failed > 0 then rex.stop(1) end
