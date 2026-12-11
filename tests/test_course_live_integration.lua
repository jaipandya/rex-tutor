-- Live: the real tutor through Sessions, Running things and Agents, typing each command into the
-- tutor session's Home pane and pressing keys through its key file. Agents' setup is skipped with
-- ⏎ (nothing is installed); rex skill status only reads.
local t = require("tests.t")
local store = require("lib.store")
local rexio = require("lib.rexio")
local layout = require("lib.layout")

local function run(argv) local r = rex.exec(argv); return (r.stdout or "") .. (r.stderr or ""), r.code end

t.describe("Sessions, Running things and Agents (live)", function()
  local ts = rex.test_run
  local dir = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", ""))
  local label = "rex-tutor-course-lab-" .. ts
  local args = { "rex", "do", rex.root .. "/rex-tutor.lua", "state=" .. dir, "chapters=tests.chapter_live_course",
    "lab_label=" .. label, "reload=false", "helper=false" }
  local s, lab, home
  local function screen() local f = io.open(dir .. "/screen", "rb"); if not f then return "" end; local d = f:read("*a"); f:close(); return (d:gsub("\27%[[%d;?]*[%a]", ""):gsub("\194\160", " "):gsub("\226\128\137", "")) end
  local function wait_for(text, secs) for _ = 1, (secs or 12) * 10 do if screen():find(text, 1, true) then return true end; rex.sleep(0.1) end; return false end
  local function key(k) local f = io.open(dir .. "/keys", "ab"); f:write(k == "enter" and "\n" or k); f:close(); rex.sleep(0.3) end
  local function type_in(text) run({ "rex", "send", "-s", lab, "-b", home, text }); run({ "rex", "send-key", "-s", lab, "-b", home, "enter" }) end
  local function step(text, secs) t.ok(wait_for(text, secs), "expected '" .. text .. "' on screen:\n" .. screen()) end
  -- Answer every question with a, then ⏎ past the feedback, until the chapter is complete.
  -- A chapter may open with a warm-up of earlier questions answered wrong; get past it to Start.
  local function start()
    for _ = 1, 12 do
      if wait_for("Start", 2) and not screen():find("Warm-up", 1, true) then break end
      if screen():find("Warm-up", 1, true) then key("a"); wait_for("Next", 3); key("enter") end
    end
    step("Start"); key("enter")
  end
  local function quiz()
    step("Quick check"); key("enter")
    for _ = 1, 8 do
      if wait_for("Chapter complete", 1) then return end
      if screen():find("Question", 1, true) then key("a"); wait_for("Next", 3); key("enter") end
    end
    step("Chapter complete")
  end

  t.it("starts", function()
    local out, code = run(args); t.eq(code, 0, out)
    for _ = 1, 100 do s = store.load(dir .. "/progress.json"); if s.viewer and s.viewer.block then break end; rex.sleep(0.1) end
    lab = s.owned.sessions.lab
    for _, w in ipairs(rexio.view(lab).windows) do if w.label == "Home" then for id in pairs(layout.rects(w)) do home = id end end end
    t.ok(home, "a Home pane")
  end)

  local practice
  t.it("Sessions: rex ls, rex new, visit, read, rex kill, questions", function()
    start()
    step("List every session"); rex.sleep(1.5)
    type_in("rex ls")
    step("Make a session called")
    practice = screen():match("Make a session called (%S+)")
    t.ok(practice, "a name to use")
    type_in("rex new " .. practice)
    step("Visit " .. practice); key("enter")
    step("Sessions keep running"); key("enter")
    step("Close the " .. practice .. " session")
    type_in("rex kill " .. practice)
    quiz()
    t.ok(not run({ "rex", "ls" }):find(practice .. " ", 1, true), "the practice session is gone")
    key("enter")
  end)

  t.it("Running things: rex run, send, send-key, capture, questions", function()
    start()
    step("Start a program in a new tab"); rex.sleep(1.5)
    type_in("rex run --keep-open -- ls")
    step("Steering one pane from another"); key("enter")
    step("Type into notes"); rex.sleep(1.5)
    type_in("rex send -b notes 'echo $((6*7))'")
    step("in notes, still from") -- "Press ⏎ in notes…": ⏎ is drawn as a keycap
    rex.sleep(1.2); type_in("rex send-key -b notes enter")
    step("Read the secret pane")
    rex.sleep(1.2); type_in("rex capture -b secret")
    step("Waiting for a program to finish"); key("enter")
    quiz()
    key("enter")
  end)

  t.it("Agents: skill status, skip setup, read, watch the pretend agent finish", function()
    start()
    step("See which agents Rex found"); rex.sleep(1.5)
    type_in("rex skill status")
    step("Set up your agents, if you'd like"); key("enter") -- not installing anything
    step("How agents use Rex"); key("enter")
    step("Watch an agent work")
    step("When Rex restarts", 35)
    key("enter")
    step("Quick check")
  end)

  t.it("reset removes progress and its sessions", function()
    local out = run({ args[1], args[2], args[3], args[4], args[5], args[6], args[7], "reset=true", "yes=true" })
    t.ok(out:find("Reset", 1, true), out)
    t.ok(not run({ "rex", "ls" }):find(label, 1, true), "gone")
  end)
end)
