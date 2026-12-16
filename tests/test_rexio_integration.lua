-- Integration: talks to the real Rex server. Run: rex do tests/run.lua integration=true
local t = require("tests.t")
local rexio = require("lib.rexio")
local layout = require("lib.layout")

t.describe("rexio (live)", function()
  local stamp = rex.test_run
  local labels = { lab = "rex-tutor-test-lab-" .. stamp }
  local s = { owned = { sessions = {}, windows = {}, blocks = {} } }
  local ids

  t.it("creates its one session once and finds it again by its recorded id", function()
    ids = rexio.ensure_sessions(s, labels)
    t.ok(ids.lab, "created")
    local again = rexio.ensure_sessions(s, labels)
    t.eq(again, ids, "idempotent")
    local v = rexio.view(ids.lab)
    t.eq(#v.windows, 1, "lab starts with one tab")
    t.eq(v.windows[1].label, "Home")
    t.eq(v.active_window_id, v.windows[1].window_id)
  end)

  local fx
  t.it("builds a 3-pane fixture in its own tab without changing the active tab", function()
    local before = rexio.view(ids.lab).active_window_id
    fx = rexio.make_fixture(s, ids.lab, {
      { name = "A", kind = "window", window_label = "Lab", label = "A" },
      { name = "B", kind = "split", of = "A", dir = "right", ratio = 0.4, label = "B" },
      { name = "C", kind = "split", of = "B", dir = "below", label = "C" },
    })
    local v = rexio.view(ids.lab)
    t.eq(v.active_window_id, before, "focus=false kept the active tab")
    local win
    for _, w in ipairs(v.windows) do if layout.id_of(w, "A") then win = w end end
    t.eq(layout.shape(win), "H(A,V(B,C))")
    local r = layout.rects(win)
    t.ok(math.abs(r[fx.B][3] - 0.4) < 0.02, "B got 40% of the width")
  end)

  t.it("reads only what a pane printed since a point, cheaply", function()
    local p = rexio.make_fixture(s, ids.lab, { { name = "P", kind = "window", window_label = "Printer", label = "printer",
      command = { "sh", "-c", "i=0; while [ $i -lt 500 ]; do echo old-$i; i=$((i+1)); done; sleep 1.5; echo fresh-marker; sleep 30" } } })
    rex.sleep(0.8)
    local text, total = rexio.read_since(s, ids.lab, p.P, 0)
    t.ok(text:find("old-499", 1, true), "everything from the start")
    t.ok(not text:find("fresh-marker", 1, true), "not yet")
    rex.sleep(1.5)
    local new, total2 = rexio.read_since(s, ids.lab, p.P, total)
    t.ok(new:find("fresh-marker", 1, true) and not new:find("old-", 1, true), "only the new part: " .. new)
    t.ok(total2 > total)
    local none = rexio.read_since(s, ids.lab, p.P, total2)
    t.eq(none, "")
    t.ok(not pcall(rexio.read_since, s, "session:not-ours", p.P, 0), "never another session")
  end)

  t.it("reports fixture panes the learner closed", function()
    rex.exec({ "rex", "block", "close", "-s", ids.lab, fx.C })
    rex.sleep(0.3)
    t.eq(rexio.missing(s, rexio.view(ids.lab), fx), { "C" })
  end)

  t.it("refuses to close anything it does not own", function()
    t.raises(function() rexio.close_owned(s, "block", "block:not-mine") end, "not owned")
  end)

  t.it("finds the Mac app's process among connected clients", function()
    local n = 0
    for _ in pairs(rexio.app_pids()) do n = n + 1 end
    t.ok(n >= 1, "at least one app client")
  end)

  t.it("runs the tutor program hidden in the session: no tab, still running", function()
    local id = rexio.start_engine(s, ids.lab, { "sh", "-c", "sleep 30" })
    local found
    for _, b in ipairs(rexio.list_blocks(ids.lab)) do if b.block_id == id then found = b end end
    t.ok(found, "listed"); t.eq(found.placement, "detached"); t.eq(found.label, rexio.ENGINE_LABEL)
    t.eq((layout.find_block(rexio.view(ids.lab), id)), nil, "in no tab")
  end)

  t.it("removes its own session", function()
    rexio.close_owned(s, "session", ids.lab)
    local listed = rex.exec({ "rex", "ls" }).stdout
    t.ok(not listed:find(labels.lab, 1, true), "lab session gone")
  end)
end)

t.describe("rexio (live, lost progress)", function()
  t.it("finds its own session by label when it has no record of it (it holds the tutor)", function()
    local stamp = rex.test_run .. "r"
    local labels = { lab = "rex-tutor-test-lab-" .. stamp }
    local s1 = { owned = { sessions = {}, windows = {}, blocks = {} } }
    local first = rexio.ensure_sessions(s1, labels)
    rexio.start_engine(s1, first.lab, { "sh", "-c", "sleep 30" })
    local s2 = { owned = { sessions = {}, windows = {}, blocks = {} } }
    local second = rexio.ensure_sessions(s2, labels)
    rexio.close_owned(s1, "session", first.lab)
    t.eq(second, first, "no duplicate session")
  end)

  t.it("never adopts someone else's session that merely has the same name", function()
    local label = "rex-tutor-test-same-" .. rex.test_run
    local theirs = rex.call("session.create", { label = label })
    local s3 = { owned = { sessions = {}, windows = {}, blocks = {} } }
    local mine = rexio.ensure_sessions(s3, { lab = label })
    rex.call("session.destroy", { session_id = theirs.session_id })
    rexio.close_owned(s3, "session", mine.lab)
    t.ok(mine.lab ~= theirs.session_id, "made its own")
  end)
end)

t.describe("rexio (live, fresh connection)", function()
  t.it("creates panes in an empty session from a connection that has attached to nothing", function()
    local r = rex.exec({ "rex", "do", rex.root .. "/tests/support/fresh_fixture.lua", "root=" .. rex.root, "run=" .. rex.test_run })
    local out = (r.stdout or "") .. (r.stderr or "")
    t.ok(out:find("FIXTURE_OK", 1, true), out)
  end)
end)

t.describe("rexio.status (pure)", function()
  t.it("asks the server for the keymap with the app's defaults, and changes nothing", function()
    local keys = require("lib.keys")
    local before = rex.call("client.keymap", { server_actions = "none" })
    local bindings = rexio.keymap(false)
    t.ok(#bindings >= #keys.default_layer().bindings, "every default comes back")
    local plan = keys.plan(bindings)
    for token in pairs(plan) do t.ok(keys.TAUGHT[token] or token == "⌥⌘", "plans only taught keys: " .. token) end
    local after = rex.call("client.keymap", { server_actions = "none" })
    t.eq(after.config, before.config, "the config is untouched")
    t.eq(type(rexio.shortcuts_stamp()), "string")
  end)
  t.it("builds an OSC 7501 report with a base64 message", function()
    t.eq(rexio.osc_status("done", "hi"), "\27]7501;state=done:app=rextutor:msg=aGk=\27\\")
    t.eq(rexio.osc_status("working"), "\27]7501;state=working:app=rextutor\27\\")
  end)
end)
