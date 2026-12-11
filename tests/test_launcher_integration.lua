-- Live: the launcher and the single-file bundle. rex do tests/run.lua integration=true
local t = require("tests.t")
local rexio = require("lib.rexio")
local store = require("lib.store")
local layout = require("lib.layout")

local function run(argv)
  local r = rex.exec(argv)
  return (r.stdout or "") .. (r.stderr or ""), r.code
end
local function tmpdir() return (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", "")) end

local function engine_blocks(sid)
  local n = 0
  for _, b in ipairs(rexio.list_blocks(sid)) do if b.label == rexio.ENGINE_LABEL then n = n + 1 end end
  return n
end

t.describe("launcher (live)", function()
  local ts = rex.test_run
  local dir = tmpdir()
  local args = { "rex", "do", rex.root .. "/rex-tutor.lua", "state=" .. dir, "chapters=tests.chapter_smoke",
    "lab_label=rex-tutor-launch-lab-" .. ts, "reload=false", "helper=false" }

  t.it("starts one coach pane and prints the next steps", function()
    local out, code = run(args)
    t.eq(code, 0, out)
    t.ok(out:find("Press ⌘K and choose rex-tutor-launch-lab-" .. ts, 1, true), out)
  end)

  t.it("does not start a second coach when run again", function()
    rex.sleep(1.5)
    local out = run(args)
    t.ok(out:find("already running", 1, true), out)
    local s = store.load(dir .. "/progress.json")
    t.eq(engine_blocks(s.owned.sessions.lab), 1)
  end)

  local function floating_coach(s)
    local view = rexio.view(s.owned.sessions.lab)
    local w, layer, b = layout.find_block(view, s.viewer and s.viewer.block)
    return w, layer, b, view
  end
  local function capture(sid, bid)
    return (run({ "rex", "capture", "-s", sid, "-b", bid, "--trim" }))
  end
  local function wait_for(fn, secs)
    for _ = 1, (secs or 8) * 10 do local v = fn(); if v then return v end; rex.sleep(0.1) end
  end

  t.it("floats a coach viewer in the lab's active tab that shows the coach's screen", function()
    local s
    local w = wait_for(function() s = store.load(dir .. "/progress.json"); return (floating_coach(s)) end)
    t.ok(w, "a floating Coach pane in the lab")
    local _, layer, _, view = floating_coach(s)
    t.eq(layer.kind, "floating")
    t.eq(w.window_id, view.active_window_id, "in the active tab")
    local _, _, vb = layout.find_block(view, s.viewer.block)
    t.eq(vb.owner, nil, "the tutor gave it up, so the app sizes it (no 'sized by another client')")
    t.ok(wait_for(function() return capture(s.owned.sessions.lab, s.viewer.block):find("Smoke test chapter.", 1, true) end),
      "shows the intro:\n" .. capture(s.owned.sessions.lab, s.viewer.block))
  end)

  t.it("keys typed in the viewer reach the coach, and a new task hands focus back to a pane", function()
    local s = store.load(dir .. "/progress.json")
    local lab, old = s.owned.sessions.lab, s.viewer.block
    run({ "rex", "focus", "-s", lab, old })
    run({ "rex", "send-key", "-s", lab, "-b", old, "enter" })
    local shown = wait_for(function()
      s = store.load(dir .. "/progress.json")
      return s.viewer.block and s.viewer.block ~= old and capture(lab, s.viewer.block):find("Split pane A", 1, true)
    end)
    t.ok(shown, "⏎ started the chapter in a fresh, unfocused tutor window:\n" .. capture(lab, s.viewer.block or old))
    local w, layer, _, view = floating_coach(s)
    t.eq(layer.kind, "floating"); t.eq(w.window_id, view.active_window_id)
    t.ok(w.focused_block_id ~= s.viewer.block and layout.rects(w)[w.focused_block_id], "focus is on a pane, not the tutor")
  end)

  t.it("a split that lands in the tutor's window is moved to a real pane", function()
    local s = store.load(dir .. "/progress.json")
    local lab = s.owned.sessions.lab
    local function tiled() local n = 0; for _, w in ipairs(rexio.view(lab).windows) do for _ in pairs(layout.rects(w)) do n = n + 1 end end; return n end
    local before = tiled()
    run({ "rex", "split", "-s", lab, "-b", s.viewer.block, "--split=right", "--focus=false" })
    t.ok(wait_for(function()
      local _, layer = layout.find_block(rexio.view(lab), s.viewer.block)
      return layer and #layer.blocks == 1 and tiled() == before + 1
    end), "stray pane removed and a real pane split instead")
  end)

  t.it("stays put when a rex command changes the active tab, and comes back after being closed", function()
    -- The app doesn't follow tab changes made from the command line (here, rex focus), and claims
    -- no pane there, so the tutor stays where the learner is looking.
    local s = store.load(dir .. "/progress.json")
    local lab = s.owned.sessions.lab
    local old = s.viewer.block
    local before = (floating_coach(s))
    before = before and before.window_id
    local A
    for _, w in ipairs(rexio.view(lab).windows) do A = A or layout.id_of(w, "A") end
    run({ "rex", "focus", "-s", lab, A })
    rex.sleep(1.5)
    s = store.load(dir .. "/progress.json")
    t.eq(s.viewer.block, old, "the tutor didn't move")
    run({ "rex", "block", "close", "-s", lab, old })
    t.ok(wait_for(function()
      s = store.load(dir .. "/progress.json")
      local w = floating_coach(s)
      return s.viewer.block ~= old and w and w.window_id == before
    end), "came back, in the same tab")
  end)

  t.it("Close Tutor (close=true) closes the running tutor and its session, keeping progress", function()
    local out, code = run({ args[1], args[2], args[3], args[4], args[5], args[6], args[7], "close=true" })
    t.eq(code, 0, out)
    t.ok(out:find("Closed", 1, true), out)
    t.ok(wait_for(function() return not run({ "rex", "ls" }):find("rex-tutor-launch-", 1, true) end), "the Tutor session closed")
    t.ok(io.open(dir .. "/progress.json", "r"), "progress kept")
    local again = run({ args[1], args[2], args[3], args[4], args[5], args[6], args[7], "close=true" })
    t.ok(again:find("isn't running", 1, true), again)
    t.ok(not run({ "rex", "ls" }):find("rex-tutor-launch-", 1, true), "closing when closed doesn't start anything")
    -- Start it again for the tests below.
    local o2, c2 = run(args); t.eq(c2, 0, o2)
    t.ok(wait_for(function() local s = store.load(dir .. "/progress.json"); return s.viewer and s.viewer.block end), "back")
  end)

  t.it("q, q in the coach closes the whole tutorial and keeps progress", function()
    local s = store.load(dir .. "/progress.json")
    local lab = s.owned.sessions.lab
    run({ "rex", "send", "-s", lab, "-b", s.viewer.block, "q" })
    rex.sleep(0.4)
    run({ "rex", "send", "-s", lab, "-b", s.viewer.block, "q" })
    t.ok(wait_for(function() return not run({ "rex", "ls" }):find("rex-tutor-launch-", 1, true) end), "both sessions closed")
    t.ok(io.open(dir .. "/progress.json", "r"), "progress kept")
  end)

  t.it("starting again after q brings the floating coach back", function()
    local out, code = run(args)
    t.eq(code, 0, out)
    local s
    t.ok(wait_for(function() s = store.load(dir .. "/progress.json"); return (floating_coach(s)) end), "viewer is back")
    rex.sleep(1)
    t.ok((floating_coach(store.load(dir .. "/progress.json"))), "and it stays (no stale quit)")
  end)

  t.it("reset (yes=true) removes progress and its own sessions", function()
    local s = store.load(dir .. "/progress.json")
    local out = run({ "rex", "do", rex.root .. "/rex-tutor.lua", "state=" .. dir, "reset=true", "yes=true", "reload=false", "helper=false" })
    t.ok(out:find("Reset", 1, true), out)
    t.ok(not io.open(dir .. "/progress.json", "r"), "progress removed")
    t.ok(not run({ "rex", "ls" }):find("rex-tutor-launch-", 1, true), "sessions removed")
  end)

  t.it("refuses to run on an older Rex", function()
    local out, code = run({ "rex", "do", rex.root .. "/rex-tutor.lua", "state=" .. tmpdir(), "min_api=999" })
    t.eq(code, 1)
    t.ok(out:find("Tutor needs Rex 1.0.1 or newer (api revision 999). You have revision 31.", 1, true), out)
  end)
end)

t.describe("bundle (live)", function()
  t.it("builds one self-contained file that runs from anywhere", function()
    local out, code = run({ "rex", "do", rex.root .. "/tools/bundle.lua" })
    t.eq(code, 0, out)
    local dir = tmpdir()
    run({ "cp", rex.root .. "/dist/rex-tutor.lua", dir .. "/rex-tutor.lua" })
    local out2 = run({ "sh", "-c", "cd / && rex do " .. dir .. "/rex-tutor.lua selftest=true" })
    t.ok(out2:find("ok", 1, true), out2)
  end)
end)
