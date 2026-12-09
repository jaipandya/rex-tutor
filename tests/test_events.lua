local t = require("tests.t")
local events = require("lib.events")

-- A stand-in driver that wants only "lab" and "coach", and records bursts.
local function setup()
  local timers, got = {}, {}
  local d = { wants = function(_, sid) return sid == "lab" or sid == "coach" end }
  local h = events.new(d, function(delay, fn) timers[#timers + 1] = fn end, function(sid, burst) got[#got + 1] = { sid = sid, burst = burst } end)
  local function flush() local ts = timers; timers = {}; for _, fn in ipairs(ts) do fn() end end
  return h, timers, got, flush
end

t.describe("events (burst collector)", function()
  t.it("ignores other sessions before scheduling anything (busy machine)", function()
    local h, timers, got = setup()
    for i = 1, 500 do h("session_view_changed", { session_id = "other-" .. (i % 10), client_id = "c" }, {}) end
    t.eq(#timers, 0); t.eq(#got, 0)
  end)

  t.it("collects one burst per session with every event type, every owner claim and the acting client", function()
    local h, timers, got, flush = setup()
    h("block_owner_changed", { session_id = "lab" }, { payload = { block_id = "home", owner = "client:app", reason = "request" } })
    h("block_owner_changed", { session_id = "lab" }, { payload = { block_id = "W", owner = "client:app", reason = "request" } })
    h("session_view_changed", { session_id = "lab", client_id = "client:cli" }, { payload = { revision = 9 } })
    t.eq(#timers, 1, "one timer per burst")
    flush()
    local b = got[1].burst
    t.ok(b.types.block_owner_changed and b.types.session_view_changed, "all types kept")
    t.eq(#b.owners, 2, "both claims kept")
    t.eq(b.owners[2].block_id, "W")
    t.eq(b.client, "client:cli")
  end)

  t.it("keeps a structural event even when an owner change outranks it in the same burst", function()
    local h, _, got, flush = setup()
    h("block_created", { session_id = "coach", client_id = "client:app" }, { payload = { block_id = "x" } })
    h("block_owner_changed", { session_id = "coach" }, { payload = { block_id = "x", owner = "client:app" } })
    flush()
    t.ok(got[1].burst.types.block_created, "block_created survives")
  end)

  t.it("starts a fresh burst after dispatching", function()
    local h, timers, got, flush = setup()
    h("session_view_changed", { session_id = "lab" }, {}); flush()
    h("session_view_changed", { session_id = "lab" }, {}); flush()
    t.eq(#got, 2)
  end)
end)

t.describe("events: server events (no session id)", function()
  local function setup_server(wants)
    local timers, got, server = {}, {}, {}
    local d = { wants = function(_, sid) return sid == "lab" end, wants_server = function(_, name, ev) return wants(name, ev) end }
    local h = events.new(d, function(delay, fn) timers[#timers + 1] = fn end,
      function(sid, burst) got[#got + 1] = burst end, 0.15, function(name, ev) server[#server + 1] = { name = name, ev = ev } end)
    return h, timers, got, server
  end

  t.it("a busy machine costs nothing: 500 unwanted client joins and leaves schedule nothing", function()
    local h, timers, got, server = setup_server(function() return false end)
    for i = 1, 250 do
      h("client_joined", {}, { payload = { client = { client_id = "c" .. i, info = { kind = "cli" } } } })
      h("client_left", {}, { payload = { client_id = "c" .. i } })
    end
    t.eq(#timers, 0); t.eq(#got, 0); t.eq(#server, 0)
  end)

  t.it("forwards a wanted server event straight away", function()
    local h, timers, got, server = setup_server(function(name) return name == "client_joined" end)
    h("client_joined", {}, { payload = { client = { client_id = "app2", info = { kind = "app" } } } })
    t.eq(#server, 1); t.eq(server[1].name, "client_joined"); t.eq(#timers, 0)
  end)

  t.it("a lab session_destroyed still goes to the lab's burst, not the server path", function()
    local h, timers, got, server = setup_server(function() return true end)
    h("session_destroyed", {}, { session_id = "lab", payload = { session_id = "lab" } })
    t.eq(#timers, 1); t.eq(#server, 0)
  end)
end)
