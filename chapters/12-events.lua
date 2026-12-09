-- Chapter 12 · Reacting to events — a script that keeps running and reacts: every new tab in the
-- session gets a numbered name. The learner runs it, opens a tab, and watches it happen.
local check = require("lib.check")

local EVENTS = [[
-- React to events: every new tab in this session gets a numbered name.
-- Run it with: rex do events.lua    Stop it with Ctrl-C.
local n = 0
rex.on("window_created", function(ctx, ev)
  n = n + 1
  local p = ev.payload or ev
  rex.session.set_window_label{ window_id = p.window_id, label = "Tab " .. n }
  print("Named a new tab: Tab " .. n)
end)
print("Listening. Press ⌘T to open a tab; Ctrl-C to stop.")
]]

local function numbered(ctx)
  local n = 0
  for _, w in ipairs(ctx.view.windows or {}) do if (w.label or ""):match("^Tab %d+$") then n = n + 1 end end
  return n
end

local snap = {}
local function where(ctx) return (ctx.files or "~/.local/state/rex-tutor") .. "/events.lua" end

local start = { id = "start", kind = "script", title = "Start a script that listens", reads = true,
  cli = "rex do ~/.local/state/rex-tutor/events.lua",
  setup = "I've written events.lua in my folder. Run it in a pane you can leave it in: it keeps running.",
  done_title = "Started a listening script",
  why = "rex.on runs a function each time something happens in Rex. The script stays running to listen.",
  learn = "It's waiting for a tab to open. It only hears this session, unless you run it with --all.",
  hint = "Type the whole path; tab completion helps.",
  pass = function(ctx) return check.output_has(ctx, "Listening.") end }
start.on_arm = function(ctx) start.cli = "rex do " .. where(ctx) end

return {
  id = "12-events", tier = 4, title = "Reacting to events", minutes = 7,
  intro = {
    "A script can stay running and react to what happens in Rex: a tab opening, a program finishing, a pane changing folder.",
    "You'll run one that names every new tab, then see it work.",
  },
  files = { ["events.lua"] = EVENTS },
  fixture = {},
  steps = {
    start,
    { id = "react", kind = "react", title = "Open a tab and watch it get a name", app = "⌘T",
      done_title = "Watched a script react",
      why = "Opening a tab sends a window_created event. The script heard it and named the tab.",
      learn = "Look at your tab list: the new tab is called Tab 1. Every tab you open while the script runs gets the next number.",
      habit = "Leave helper scripts running in a tab of their own, named for what they do.",
      hint = "⌘T in this session, while the script is running.",
      on_arm = function(ctx) snap.n = numbered(ctx) end,
      pass = function(ctx) return numbered(ctx) > snap.n end },
    { id = "stop", kind = "stop", title = "Stop the script", app = "Click its pane, then Ctrl-C",
      reads = true, also_confirm = true,
      done_title = "Stopped it",
      why = "A listening script runs until you stop it, or until it calls rex.stop itself.",
      learn = "rex do printed Error: interrupted. That's normal for Ctrl-C: it's saying you stopped it, not that something broke.",
      hint = "Click the pane where it's running, then press Ctrl-C.",
      -- rex do prints "Error: interrupted" when Ctrl-C stops it; nothing else here prints that.
      pass = function(ctx) return check.output_has(ctx, "interrupted") end },
    { id = "next", kind = "read", read = true, title = "What else can listen",
      body = {
        "Events cover panes, tabs and sessions opening and closing, programs exiting, a pane's folder or title changing, a bell. A script can name tabs after their folder, or ping you when a build fails.",
        "rex events -s Tutor prints this session's events as they happen, its panes' too: a quick way to see what's there. The docs list them all.",
      } },
  },
  quiz = {
    { id = "events.on", taught = "start", chapter = "12-events", format = "choice",
      prompt = "Which function runs your code each time something happens in Rex?",
      choices = { "rex.on", "rex.action", "rex.bind", "rex.call" }, correct = 1,
      why = "rex.on listens for events; rex.action adds an action; rex.bind binds a key." },
    { id = "events.all", taught = "start", chapter = "12-events", format = "predict",
      prompt = "You run a listening script with plain rex do. Which sessions does it hear?",
      choices = { "Only the one it runs in", "Every session", "None until you press ⏎", "Only new sessions" }, correct = 1,
      why = "Add --all to hear every session." },
    { id = "events.react", taught = "react", chapter = "12-events", format = "predict",
      prompt = "The script is running. You open two tabs. What are they called?",
      choices = { "Tab 1 and Tab 2", "Both Tab 1", "Their usual names", "Nothing: the script only renames once" }, correct = 1,
      why = "It counts each window_created event it hears." },
    { id = "events.see", taught = "next", chapter = "12-events", format = "fix",
      prompt = "You want to see the events in the session called api while you work. What shows them?",
      choices = { "rex events -s api", "rex api list", "rex capture -s api", "rex server logs" }, correct = 1,
      why = "rex events -s prints a session's events as they happen; rex api list lists methods, not events." },
  },
  practice = { title = "a helper that runs all day", lines = {
    "Name tabs after their folder with a terminal.pwd_changed handler.",
    "Run it in its own tab with rex do, and stop it with Ctrl-C.",
    "rex events -s Tutor shows you what's there to react to.",
  } },
  reflect = { mastered = { "rex.on", "scripts that keep running", "rex events -s" } },
}
