-- Live: runs the real coach in throwaway sessions and drives it. rex do tests/run.lua integration=true
local t = require("tests.t")
local rexio = require("lib.rexio")
local store = require("lib.store")
local input = require("lib.input")
local layout = require("lib.layout")

local function sh(cmd) local r = rex.exec({ "sh", "-c", cmd }); return (r.stdout or "") .. (r.stderr or "") end
local function wait_for(fn, secs, on_wait)
  for _ = 1, (secs or 8) * 10 do if fn() then return true end; if on_wait then on_wait() end; rex.sleep(0.1) end
  return false
end

t.describe("coach (live)", function()
  local ts = rex.test_run
  local dir = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", ""))
  local labels = { lab = "rex-tutor-smoke-lab-" .. ts }
  local s = store.default()
  local ids = rexio.ensure_sessions(s, labels)
  store.save(dir .. "/progress.json", s)
  local keyfile = dir .. "/keys"
  local argv = { "rex", "do", rex.root .. "/coach.lua", "keys=" .. keyfile, "state=" .. dir,
    "chapters=tests.chapter_smoke", "lab_label=" .. labels.lab, "reload=false", "helper=false", "--all" }
  rexio.start_engine(s, ids.lab, argv)
  -- What the floating tutor shows is the screen file; keys go into the key file, as the viewer's do.
  local function screen()
    local f = io.open(dir .. "/screen", "rb"); if not f then return "" end
    local d = f:read("*a"); f:close(); return (d:gsub("\27%[[%d;?]*[%a]", ""):gsub("\194\160", " "))
  end
  local function key(k)
    -- The "✓ Done" card after a step takes a ⏎ first.
    if screen():find("✓ Done", 1, true) then
      local f = assert(io.open(keyfile, "ab")); f:write("\n"); f:close(); rex.sleep(0.3)
    end
    local f = assert(io.open(keyfile, "ab")); f:write(k == "enter" and "\n" or k); f:close()
  end

  t.it("starts and shows the chapter intro", function()
    t.ok(wait_for(function() return screen():find("Smoke test chapter.", 1, true) end), "intro shown:\n" .. screen())
  end)

  t.it("builds the practice pane and shows the first step after ⏎", function()
    key("enter")
    t.ok(wait_for(function() return screen():find("Split pane A", 1, true) end), "step shown:\n" .. screen())
  end)

  t.it("ticks the step when the learner splits the pane with the CLI", function()
    local a
    for _, win in ipairs(rexio.view(ids.lab).windows) do a = a or layout.id_of(win, "A") end
    t.ok(a, "fixture pane A exists")
    sh("rex split -s " .. ids.lab .. " -b " .. a .. " --split=right --focus=false")
    t.ok(wait_for(function() return screen():find("Press enter", 1, true) end), "advanced:\n" .. screen())
    t.ok(screen():find("✓ Done", 1, true) or screen():find("Press enter", 1, true), "shows the Done card or the next step")
  end)

  t.it("finishes the chapter on ⏎ and saves progress", function()
    key("enter")
    t.ok(wait_for(function() return screen():find("Chapter complete: Smoke test", 1, true) end, 8, function()
      if screen():find("✓ Done", 1, true) then local f = assert(io.open(keyfile, "ab")); f:write("\n"); f:close(); rex.sleep(0.3) end
    end), "celebrated:\n" .. screen())
    local saved = store.load(dir .. "/progress.json")
    t.eq(saved.done_chapters, { "smoke" })
    t.eq(saved.stars.smoke, 1, "marked done")
  end)

  t.it("cleans up", function()
    rexio.close_owned(s, "session", ids.lab)
    t.ok(not sh("rex ls"):find("rex-tutor-smoke", 1, true), "smoke sessions gone")
  end)
end)
