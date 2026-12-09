-- Chapter 5 · Running things — start a program in a new tab, type into another pane, read a pane,
-- and wait for a program to finish: the commands scripts and agents use to drive Rex.
local check = require("lib.check")

local snap = {}

-- The secret pane just shows a line and waits, so there's something to read from elsewhere.
local SECRET = "printf '\\n  The secret word is: velociraptor\\n'; while :; do sleep 3600; done"

-- Where the learner types: the tab they're in (where the tutor floats), by name.
local function tab_phrase(ctx) return ctx.tab_name and ("the " .. ctx.tab_name .. " tab") or "the tab I'm in" end

local send = { id = "send", kind = "type", title = "Type into notes, without leaving your tab", reads = true,
  setup = "I've opened a tab called Workbench, with two panes: notes and secret. Don't go there: type in a pane of the tab I'm in.",
  cli = "rex send -b notes 'echo $((6*7))'",
  done_title = "Typed into another pane",
  why = "rex send types text into a pane, exactly as given. It doesn't press ⏎ for you.",
  learn = "The text is waiting at the prompt in notes, in the Workbench tab, not yet run. Pressing keys is a separate command.",
  hint = "Use the single quotes exactly as shown.",
  pass = function(ctx) return check.output_in(ctx, "NOTES", "6*7") end }
send.on_arm = function(ctx)
  local where = tab_phrase(ctx)
  send.title = "Type into notes, without leaving " .. where
  send.setup = "I've opened a tab called Workbench, with two panes: notes and secret. Don't go there: type in a pane of " .. where .. ", beside me."
end

local key = { id = "key", kind = "type", title = "Press ⏎ in notes, still from your tab", reads = true,
  cli = "rex send-key -b notes enter",
  done_title = "Pressed a key in another pane",
  why = "rex send-key presses keys in a pane: enter, tab, ctrl+c and so on.",
  learn = "notes ran the command and printed 42. Look at the Workbench tab to see it.",
  habit = "Stopping a runaway program from elsewhere: rex send-key -b server ctrl+c.",
  hint = "send-key takes key names: enter, not a newline.",
  pass = function(ctx) return check.output_in(ctx, "NOTES", "42") end }
key.on_arm = function(ctx) key.title = "Press ⏎ in notes, still from " .. tab_phrase(ctx) end

local capture = { id = "capture", kind = "type", title = "Read the secret pane, still from your tab", reads = true,
  cli = "rex capture -b secret",
  done_title = "Read another pane",
  why = "rex capture prints what a pane shows, with its scrollback.",
  learn = "You read the secret without visiting the Workbench tab. Scripts check on builds this way; agents read errors this way.",
  hint = "It prints the secret pane's text in the pane you typed it in.",
  pass = function(ctx) return check.output_except(ctx, "SECRET", "velociraptor") end }
capture.on_arm = function(ctx) capture.title = "Read the secret pane, still from " .. tab_phrase(ctx) end

return {
  id = "05-running", tier = 2, title = "Running things", minutes = 10,
  intro = {
    "Every rex command works from any pane. You can start programs, type into other panes and read what they show, without leaving the one you're in.",
    "Scripts and AI agents drive Rex with exactly these commands.",
  },
  fixture = {
    { name = "NOTES", kind = "window", window_label = "Workbench", label = "notes", at = "send" },
    { name = "SECRET", kind = "split", of = "NOTES", dir = "right", label = "secret", at = "send",
      command = { "sh", "-c", SECRET } },
  },
  steps = {
    { id = "run", kind = "run", title = "Start a program in a new tab", cli = "rex run --keep-open -- ls",
      done_title = "Started a program in a new tab",
      why = "rex run starts a program in a new tab. --keep-open keeps the tab after the program ends, so you can read what it printed.",
      learn = "It didn't switch you there: look for the new tab in your tab list. Your pane stayed yours.",
      habit = "Name what you start: rex run --label server -- npm run dev. Then other commands can find it by that name.",
      hint = "Type it in one of the Tutor session's panes and press ⏎. The new tab appears in your tab list.",
      on_arm = function(ctx) snap.windows = check.windows(ctx) end,
      pass = function(ctx) return check.windows(ctx) > snap.windows end },
    { id = "by_name", kind = "read", read = true, title = "Steering one pane from another",
      body = {
        "Most rex commands take -b and a pane's name, so you can type into a pane, press keys in it, or read it, from wherever you are.",
        "That's how a script checks on a build, and how an AI agent runs your tests and reads the result.",
      } },
    send,
    key,
    capture,
    { id = "waiting", kind = "read", read = true, title = "Waiting for a program to finish",
      body = {
        "rex run --wait waits until the program ends, then returns its exit status: 0 when it worked, anything else when it didn't.",
        "So a script can say: rex run --wait -- npm test && echo passed. And rex wait does the same for a pane that's already running.",
      } },
  },
  quiz = {
    { id = "running.run", taught = "run", chapter = "05-running", format = "predict",
      prompt = "You type rex run -- npm test. Where does npm test run?",
      choices = { "In a new tab", "In the pane you typed in", "In a new session", "Nowhere until you press ⏎ there" }, correct = 1,
      why = "rex run starts a program in a new tab. rex split puts it beside your pane." },
    { id = "running.send", taught = "send", chapter = "05-running", format = "predict",
      prompt = "You run rex send -b notes 'ls'. What happens in notes?",
      choices = { "ls is typed at the prompt, but not run", "ls runs", "notes is renamed to ls", "Nothing: send needs a session" }, correct = 1,
      why = "rex send types text exactly as given; rex send-key -b notes enter then runs it." },
    { id = "running.key", taught = "key", chapter = "05-running", format = "fix",
      prompt = "rex send typed your command into notes, but it didn't run. What runs it?",
      choices = { "rex send-key -b notes enter", "rex send -b notes enter", "rex run notes", "rex capture -b notes" }, correct = 1,
      why = "send-key presses keys by name; send would type the word enter." },
    { id = "running.capture", taught = "capture", chapter = "05-running", format = "choice",
      prompt = "Which command shows what the pane called build is showing?",
      choices = { "rex capture -b build", "rex send -b build", "rex run build", "rex wait build" }, correct = 1,
      why = "rex capture prints a pane's screen and scrollback." },
    { id = "running.wait", taught = "waiting", chapter = "05-running", format = "predict",
      prompt = "When does rex run --wait -- npm test return?",
      choices = { "When npm test ends, with its exit status", "Right away", "When you close its tab", "After 10 seconds" }, correct = 1,
      why = "--wait waits for the program and passes on its exit status, so scripts can tell whether it worked." },
  },
  practice = { title = "a dev server, from anywhere", lines = {
    "rex run --label server -- npm run dev starts it in its own tab.",
    "rex capture -b server shows its latest output, wherever you are.",
    "rex send-key -b server ctrl+c stops it.",
    "rex run --wait -- npm test && echo passed runs the tests and checks they worked.",
  } },
  reflect = { mastered = { "rex run, and --keep-open", "rex send and rex send-key", "rex capture", "rex run --wait and exit status" } },
}
