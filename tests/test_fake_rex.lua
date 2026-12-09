local t = require("tests.t")
local fake = require("tests.fake_rex")
local layout = require("lib.layout")

t.describe("fake_rex", function()
  local spec = {
    { name = "A", kind = "window", window_label = "Lab", label = "A" },
    { name = "B", kind = "split", of = "A", dir = "right", ratio = 0.4, label = "B" },
    { name = "C", kind = "split", of = "B", dir = "below", label = "C" },
  }

  t.it("builds the same shape and ratios the real server does for a fixture", function()
    local f = fake.new()
    local s = { owned = { sessions = {}, windows = {}, blocks = {} } }
    local ids = f.ensure_sessions(s)
    local fx = f.make_fixture(s, ids.lab, spec)
    local v = f.view(ids.lab)
    t.eq(#v.windows, 2, "Home + Lab")
    t.eq(v.active_window_id, v.windows[1].window_id, "Home stays active")
    local win = v.windows[2]
    t.eq(layout.shape(win), "H(A,V(B,C))")
    t.ok(math.abs(layout.rects(win)[fx.B][3] - 0.4) < 0.001, "B is 40% wide")
  end)

  t.it("simulates learner actions: split, zoom, focus, close", function()
    local f = fake.new()
    local s = { owned = { sessions = {}, windows = {}, blocks = {} } }
    local ids = f.ensure_sessions(s)
    local fx = f.make_fixture(s, ids.lab, spec)
    local d = f.act_split(ids.lab, fx.C, "right", "D")
    local win = f.view(ids.lab).windows[2]
    t.eq(layout.shape(win), "H(A,V(B,H(C,D)))")
    f.act_zoom(ids.lab, fx.C, true)
    t.eq(f.view(ids.lab).windows[2].zoomed_block_id, fx.C)
    f.act_close(ids.lab, d)
    t.eq(layout.shape(f.view(ids.lab).windows[2]), "H(A,V(B,C))")
    t.eq(f.calls.view, 3)
  end)
end)
