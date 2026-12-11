-- Scripted playtest: the real bundle, the real Chapter 1, driven like a learner would with the CLI.
-- Usage: rex do tests/playtest.lua      (creates and removes its own sessions; never touches yours)
local here = debug.getinfo(1, "S").source:gsub("^@", "")
local root = here:match("^(.*)/tests/[^/]*$")
package.path = root .. "/?.lua;" .. package.path
local rexio = require("lib.rexio")
local layout = require("lib.layout")
local store = require("lib.store")

local function sh(argv) local r = rex.exec(argv) or {}; return (r.stdout or "") .. (r.stderr or ""), r.code end
local tmp = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", ""))
local ts = tostring(os.time())
local labels = { lab = "rex-tutor-play-lab-" .. ts }
local results, failed = {}, false
local function note(ok, msg) results[#results + 1] = (ok and "✔ " or "✘ ") .. msg; if not ok then failed = true end end

-- Start at Chapter 1 (Chapter 0's first step needs the app to display the lab).
local s = store.default(); s.chapter = "01-panes"; s.done_chapters = { "00-hatch" }
store.save(tmp .. "/progress.json", s)

sh({ "rex", "do", root .. "/tools/bundle.lua" })
local out = sh({ "rex", "do", root .. "/dist/rex-tutor.lua", "state=" .. tmp, "install_dir=" .. tmp,
  "lab_label=" .. labels.lab, "reload=false", "helper=false" })
note(out:find("The tutor is ready", 1, true) ~= nil, "launcher starts the tutor")

-- Everything below runs in pcall, so a crash still reaches the cleanup.
local ran, crash = pcall(function()
s = store.load(tmp .. "/progress.json")
local ids = { lab = s.owned.sessions.lab }
local function find_label(sid, label)
  for _, w in ipairs(rexio.view(sid).windows) do local id = layout.id_of(w, label); if id then return id, w end end
end
-- The screen the floating tutor shows, and keys typed into it (the viewer appends to this file).
local function screen()
  local f = io.open(tmp .. "/screen", "rb"); if not f then return "" end
  local d = f:read("*a"); f:close(); return (d:gsub("\27%[[%d;?]*[%a]", ""):gsub("\194\160", " "):gsub("\226\128\137", ""))
end
-- The "✓ Done" card after a step waits for ⏎: press it when the text we want isn't on it.
local function wait_for(text, secs)
  for _ = 1, (secs or 8) * 10 do
    local scr = screen()
    if scr:find(text, 1, true) then return true end
    if scr:find("✓ Done", 1, true) then
      local f = io.open(tmp .. "/keys", "ab"); f:write("\n"); f:close(); rex.sleep(0.3)
    end
    rex.sleep(0.1)
  end
  return false
end
local function key(k)
  -- The "✓ Done" card after a step takes a ⏎ first.
  if screen():find("✓ Done", 1, true) then
    local f = io.open(tmp .. "/keys", "ab"); f:write("\n"); f:close(); rex.sleep(0.3)
  end
  local f = assert(io.open(tmp .. "/keys", "ab")); f:write(k == "enter" and "\n" or k); f:close()
  rex.sleep(0.25)
end
-- Choices are shuffled: press the letter the right answer landed on.
local quiz_items = {}
for _, q in ipairs(dofile(root .. "/chapters/01-panes.lua").quiz) do quiz_items[q.id] = q end
local function answer(id)
  local q = quiz_items[id]
  local want = q.choices[q.correct]
  for line in screen():gmatch("[^\n]+") do
    local letter, text = line:match("^%s*(%a)%s%s+(.-)%s*$")
    local squash = function(x) return (x:gsub("%s", "")) end -- keycaps pad shortcuts with spaces
    if letter and text and squash(want):sub(1, 16) == squash(text):sub(1, 16) then key(letter) return end
  end
  note(false, "couldn't find the answer to " .. id .. " on screen")
end
local function rexl(...) local a = { "rex", ... }; return sh(a) end
local function expect_next(action, title)
  local ok = wait_for(title)
  note(ok, action .. " → shows '" .. title .. "'")
  if not ok then print(screen()) end
end

note(wait_for("about 10 min"), "intro for Chapter 1 shown")
key("enter")
expect_next("⏎ on intro", "Split pane A to the right")
local A = find_label(ids.lab, "A")
local function panes_win() for _, w in ipairs(rexio.view(ids.lab).windows) do if w.label == "Panes" then return w end end end

rexl("split", "-s", ids.lab, "-b", A, "--split=right", "--focus=false"); expect_next("rex split right", "Now split a pane downward")
rexl("split", "-s", ids.lab, "-b", A, "--split=below", "--focus=false"); expect_next("rex split below", "Move focus to another pane")
local w = panes_win(); local other
for id in pairs(layout.rects(w)) do if id ~= w.focused_block_id then other = id end end
rexl("focus", "-s", ids.lab, other); expect_next("rex focus", "Zoom the focused pane")
rexl("zoom", "-s", ids.lab, "-b", panes_win().focused_block_id, "--on"); expect_next("rex zoom --on", "Unzoom it")
rexl("zoom", "-s", ids.lab, "-b", panes_win().focused_block_id, "--off"); expect_next("rex zoom --off", "Close one pane")
w = panes_win(); local victim
for id in pairs(layout.rects(w)) do if id ~= A then victim = id end end
rexl("block", "close", "-s", ids.lab, victim); expect_next("rex block close", "Bring the pane back")
key("enter"); expect_next("⏎ (Undo Close has no CLI)", "How many panes?")
key("enter"); expect_next("⏎ on the reading page", "Challenge: give the Panes tab four panes")
rexl("split", "-s", ids.lab, "-b", A, "--split=right", "--focus=false")
rexl("split", "-s", ids.lab, "-b", A, "--split=below", "--focus=false")
expect_next("two more splits", "Quick check")
key("enter"); expect_next("⏎ to start the questions", "Question 1 of 5")

-- Quiz: show-me questions are answered by doing it, choice questions with one letter.
expect_next("show-me question", "Press the shortcut in any pane")
rexl("zoom", "-s", ids.lab, "-b", A, "--on"); expect_next("zoomed a pane", "✓ Right"); key("enter")
expect_next("next question", "Question 2 of 5"); answer("panes.zoompredict"); expect_next("predict answer", "✓ Right"); key("enter")
expect_next("next question", "Question 3 of 5"); answer("panes.undo"); expect_next("undo answer", "✓ Right"); key("enter")
expect_next("next question", "Question 4 of 5"); answer("panes.diagram"); expect_next("diagram answer", "✓ Right"); key("enter")
expect_next("second show-me", "Press the shortcut in any pane")
rexl("split", "-s", ids.lab, "-b", A, "--split=right", "--focus=false"); expect_next("split right", "✓ Right"); key("enter")
expect_next("quiz done", "Final challenge")

-- The learner opens a new tab (as ⌘T would) and builds the layout there.
rexio.attach(ids.lab)
local nw = rex.session.new_window{ session_id = ids.lab, window_label = "mine",
  layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", label = "mine" } }
local BOSS = nw.block_ids[1]
local b2 = (sh({ "rex", "split", "-s", ids.lab, "-b", BOSS, "--split=right", "--focus=false", "--json" })):match('"block_ids":%s*%[%s*"([^"]+)"')
rexl("split", "-s", ids.lab, "-b", b2, "--split=below", "--focus=false")
expect_next("boss layout built", "Chapter complete: Panes")

local saved = store.load(tmp .. "/progress.json")
note(saved.done_chapters[#saved.done_chapters] == "01-panes", "progress saved: chapter done")
note((saved.stars or {})["01-panes"] == 1, "progress saved: Panes marked done")
key("enter"); expect_next("⏎ after celebrating", "Tabs gro")

end)
if not ran then note(false, "crashed: " .. tostring(crash)) end

-- Clean up through the product's own reset.
sh({ "rex", "do", root .. "/rex-tutor.lua", "state=" .. tmp, "reset=true", "yes=true", "reload=false" })
local gone = false
for _ = 1, 50 do
  local ls = sh({ "rex", "ls" })
  if not ls:find(labels.lab, 1, true) then gone = true break end
  rex.sleep(0.1)
end
note(gone, "reset removed the playtest sessions")

print(table.concat(results, "\n"))
print(failed and "PLAYTEST FAILED" or "PLAYTEST PASSED")
if failed then rex.stop(1) end
