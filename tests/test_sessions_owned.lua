-- The Sessions chapter has the learner make a session and close it. The tutor picks a name nobody
-- uses, owns a session only if it appears with exactly that name, and reset closes it if left.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")

local snap = {}
local function chapter()
  local make = { id = "make", kind = "new_session", title = "Make a session", cli = "rex new practice", why = "w", xp = 1, hint = "h",
    server = { session_created = true } }
  make.on_arm = function(ctx)
    local used = {}
    for _, s in ipairs(ctx.sessions()) do used[s.label or ""] = true end
    local n, label = 1, "practice"
    while used[label] do n = n + 1; label = "practice-" .. n end
    snap.label, snap.before = label, {}
    for _, s in ipairs(ctx.sessions()) do snap.before[s.id] = true end
    make.cli = "rex new " .. label
  end
  make.pass = function(ctx)
    for _, s in ipairs(ctx.sessions()) do
      if s.label == snap.label and not snap.before[s.id] then ctx.own_session("practice", s.id); snap.id = s.id; return true end
    end
    return false
  end
  local close = { id = "close", kind = "close_session", title = "Close it", cli = "rex kill practice", why = "w", xp = 1, hint = "h",
    server = { session_destroyed = true },
    pass = function(ctx) for _, s in ipairs(ctx.sessions()) do if s.id == snap.id then return false end end; return true end }
  return { id = "04-test", tier = 2, title = "Sessions", intro = { "Hi" }, fixture = {}, quiz = {}, steps = { make, close } }
end

local function setup(others)
  local f = fake.new(); f.other_sessions = others; local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end, now = function() return 0 end })
  d:start(); d:key("enter")
  return d, f, s
end

t.describe("sessions the learner makes", function()
  t.it("picks a name nobody uses", function()
    local d = setup({ "practice" })
    t.eq(d:model().step.cli, "rex new practice-2")
  end)

  t.it("a session with another name isn't claimed, and doesn't tick the step", function()
    local d, f, s = setup()
    f.act_new_session("someone-elses"); d:server_event("session_created", {})
    t.eq(d:model().step.id, "make")
    for role in pairs(s.owned.sessions) do t.ok(role == "lab", "owns only its own: " .. role) end
  end)

  t.it("the session with the chosen name is claimed; closing it ticks the next step", function()
    local d, f, s = setup()
    local id = f.act_new_session("practice"); d:server_event("session_created", {})
    t.eq(d:model().step.id, "close"); t.eq(s.owned.sessions.practice, id)
    f.act_destroy(id); d:server_event("session_destroyed", {})
    t.eq(d:model().mode, "celebrate")
  end)
end)
