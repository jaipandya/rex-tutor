local t = require("tests.t")
local Engine = require("lib.engine")

local LAB, COACH = "session:lab", "session:coach"

-- A step whose predicate reads a mutable flag from ctx.
local function flag_step(id, extra)
  local s = { id = id, kind = id, title = id, app = "⌘X", cli = "rex x", why = "w", xp = 20, hint = "h",
    pass = function(ctx) return ctx.flag == true end }
  for k, v in pairs(extra or {}) do s[k] = v end
  return s
end

local function opts()
  return { lab_session = LAB, coach_session = COACH, app_pids = { [100] = true },
    client_pid = function(cid) return ({ ["client:app"] = 100, ["client:cli"] = 200 })[cid] end }
end

local ev = { type = "session_view_changed" }

t.describe("engine", function()
  t.it("passes a step when its predicate turns true after arming", function()
    local e = Engine.new({ flag_step("a"), flag_step("b") }, opts())
    t.eq(e:arm({ flag = false }), "armed")
    t.eq(e:on_event({ flag = false, ev = ev }, LAB, "client:cli"), nil)
    local r = e:on_event({ flag = true, ev = ev }, LAB, "client:cli")
    t.eq(r.passed.id, "a")
    t.eq(e:current().id, "b")
  end)

  t.it("never passes a step whose predicate is already true when armed (transition rule)", function()
    local e = Engine.new({ flag_step("a") }, opts())
    t.eq(e:arm({ flag = true }), "blocked")
    t.eq(e:on_event({ flag = true, ev = ev }, LAB, "client:cli"), nil, "still true: no pass")
    t.eq(e:on_event({ flag = false, ev = ev }, LAB, "client:cli"), nil, "goes false: no pass")
    t.ok(e:on_event({ flag = true, ev = ev }, LAB, "client:cli"), "false→true: pass")
  end)

  t.it("uses retarget when the predicate is already true, and arms normally if that makes it false", function()
    local step = flag_step("a", { retarget = function(ctx) ctx.flag = false; return true end })
    local e = Engine.new({ step }, opts())
    local ctx = { flag = true }
    t.eq(e:arm(ctx), "retargeted")
    t.ok(e:on_event({ flag = true, ev = ev }, LAB, "client:cli"), "passes on the next true")
  end)

  t.it("reports via=app for events from the app's process and via=cli otherwise", function()
    local e = Engine.new({ flag_step("a"), flag_step("b") }, opts())
    e:arm({ flag = false })
    t.eq(e:on_event({ flag = true, ev = ev }, LAB, "client:app").via, "app")
    e:arm({ flag = false })
    t.eq(e:on_event({ flag = true, ev = ev }, LAB, "client:cli").via, "cli")
  end)

  t.it("prefers ctx.via when the event itself says who acted (owner-based steps)", function()
    local e = Engine.new({ flag_step("a") }, opts())
    e:arm({ flag = false })
    t.eq(e:on_event({ flag = true, ev = ev, via = "app" }, LAB, nil).via, "app")
  end)

  t.it("flags layout changes in the coach's own session as the wrong window, without passing", function()
    local e = Engine.new({ flag_step("a") }, opts())
    e:arm({ flag = false })
    local r = e:on_event({ flag = true, ev = { type = "block_created" } }, COACH, "client:app")
    t.eq(r, { wrong_window = true })
    t.eq(e:current().id, "a")
  end)

  t.it("ignores events from unrelated sessions", function()
    local e = Engine.new({ flag_step("a") }, opts())
    e:arm({ flag = false })
    t.eq(e:on_event({ flag = true, ev = { type = "block_created" } }, "session:other", "client:app"), nil)
    t.eq(e:current().id, "a")
  end)

  t.it("confirm() passes only self-report steps", function()
    local e = Engine.new({ flag_step("a"), flag_step("b", { self_report = true, pass = nil }) }, opts())
    e:arm({ flag = false })
    t.eq(e:confirm(), nil)
    e:on_event({ flag = true, ev = ev }, LAB, "client:cli")
    e:arm({})
    t.eq(e:on_event({ flag = true, ev = ev }, LAB, "client:cli"), nil, "self-report ignores events")
    local r = e:confirm()
    t.eq(r.passed.id, "b")
    t.eq(e:current(), nil)
  end)

  t.it("gives the step's hint", function()
    local e = Engine.new({ flag_step("a") }, opts())
    t.eq(e:hint(), "h")
  end)

  t.it("skips and seeks", function()
    local e = Engine.new({ flag_step("a"), flag_step("b"), flag_step("c") }, opts())
    t.eq(e:skip().id, "a")
    t.eq(e:index(), 2)
    e:seek(3)
    t.eq(e:current().id, "c")
  end)
end)

t.describe("engine extensions", function()
  t.it("calls on_arm with the current ctx before checking, so steps can snapshot state", function()
    local snap
    local step = flag_step("a", { on_arm = function(ctx) snap = ctx.n end,
      pass = function(ctx) return ctx.n ~= snap end })
    local e = Engine.new({ step }, opts())
    t.eq(e:arm({ n = 1 }), "armed")
    t.eq(e:on_event({ n = 1, ev = ev }, LAB, "client:cli"), nil)
    t.ok(e:on_event({ n = 2, ev = ev }, LAB, "client:cli"), "changed since arming")
  end)

  t.it("lets also_confirm steps be passed with ⏎ as well as by events", function()
    local e = Engine.new({ flag_step("a", { also_confirm = true }) }, opts())
    e:arm({ flag = false })
    t.eq(e:confirm().passed.id, "a")
  end)
end)

t.describe("engine and bursts", function()
  t.it("treats a coach-session burst containing block_created as the wrong window, whatever its main event", function()
    local e = Engine.new({ flag_step("a") }, opts())
    e:arm({ flag = false })
    local r = e:on_event({ ev = { type = "block_owner_changed" }, types = { block_owner_changed = true, block_created = true } }, COACH, nil)
    t.eq(r, { wrong_window = true })
  end)

  t.it("asks is_app() so a restarted app's new process is recognised", function()
    local o = opts(); o.app_pids = nil
    o.is_app = function(pid) return pid == 300 end
    o.client_pid = function(cid) return ({ ["client:new-app"] = 300 })[cid] end
    local e = Engine.new({ flag_step("a") }, o)
    e:arm({ flag = false })
    t.eq(e:on_event({ flag = true, ev = ev }, LAB, "client:new-app").via, "app")
  end)
end)
