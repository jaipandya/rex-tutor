-- Chapter 11 · Your own actions — custom actions (what's in ⇧⌘P) and key bindings live in the
-- config file. The learner tries them in a practice file the tutor writes; their own init.lua is
-- theirs to change, and the tutor never touches it here.
local check = require("lib.check")

local PRACTICE = [[
-- A custom action, like the ones in ⇧⌘P.
-- Try it with: rex do practice.lua --action hello
rex.action{
  name = "hello",
  title = "Say hello",
  run = function(ctx)
    return "Hello from your own action!"
  end,
}
]]

local function where(ctx) return (ctx.files or "~/.local/state/rex-tutor") .. "/practice.lua" end

local try = { id = "try", kind = "action", title = "Run an action from a practice file", reads = true,
  cli = "rex do ~/.local/state/rex-tutor/practice.lua --action hello",
  setup = "I've written practice.lua in my folder: one action called hello. Have a look with cat if you like.",
  done_title = "Ran your own action",
  why = "rex.action defines an action: a name, a title and a function to run. --action runs one from a file.",
  learn = "It printed what the action returned. Actions can make layouts, ask questions with a picker, or run commands.",
  hint = "Type the whole line; tab completion helps with the path.",
  pass = function(ctx) return check.output_has(ctx, "Hello from your own action!") end }
try.on_arm = function(ctx) try.cli = "rex do " .. where(ctx) .. " --action hello" end

local check_step = { id = "check", kind = "config", title = "Check the file before you use it", reads = true,
  cli = "rex config check ~/.local/state/rex-tutor/practice.lua",
  done_title = "Checked a config file",
  why = "rex config check loads a config file without changing anything, and reports what it found.",
  learn = "actions: 1 is your hello action. A mistake in the file shows up here, before it can break anything.",
  habit = "Run rex config check after every edit to your config, before rex config reload.",
  hint = "config, then check, then the file's path.",
  pass = function(ctx) return check.output_has(ctx, "actions: 1") end }
check_step.on_arm = function(ctx) check_step.cli = "rex config check " .. where(ctx) end

return {
  id = "11-actions", tier = 4, title = "Your own actions", minutes = 7,
  intro = {
    "Everything in ⇧⌘P is an action. Your config file can add your own, and give any action a key.",
    "You'll try one in a practice file, so your real config stays exactly as it is.",
  },
  files = { ["practice.lua"] = PRACTICE },
  fixture = {},
  steps = {
    { id = "config", kind = "read", read = true, title = "Your config file",
      body = {
        "Rex reads a Lua file when it starts: ~/.config/rex/init.lua. It can add actions, bind keys and change settings.",
        "The Tutor actions in your ⇧⌘P were added this way, in a marked block of that file.",
      } },
    try,
    check_step,
    { id = "keep", kind = "read", read = true, title = "Making it yours",
      body = {
        "To keep an action, put it in ~/.config/rex/init.lua, then run rex config reload. It shows up in ⇧⌘P, and rex do hello runs it.",
        "The same file binds keys: rex.bind(\"cmd+shift+h\", \"hello\") runs it with ⇧⌘H. Shortcuts you set in the app's settings win over the file.",
      } },
  },
  quiz = {
    { id = "actions.where", taught = "config", chapter = "11-actions", format = "choice",
      prompt = "Where do your own actions and key bindings live?",
      choices = { "~/.config/rex/init.lua", "In each session", "In ~/.zshrc", "In the Tutor's folder" }, correct = 1,
      why = "init.lua is Rex's config file; Rex reads it when it starts and on rex config reload." },
    { id = "actions.try", taught = "try", chapter = "11-actions", format = "choice",
      prompt = "How do you run the action hello from a file, without installing it?",
      choices = { "rex do practice.lua --action hello", "rex run hello", "rex config hello", "rex api call hello" }, correct = 1,
      why = "rex do FILE --action NAME runs one action from a file." },
    { id = "actions.reload", taught = "keep", chapter = "11-actions", format = "fix",
      prompt = "You added an action to init.lua, but it isn't in ⇧⌘P. What's missing?",
      choices = { "rex config reload", "Restarting the Mac", "rex server stop", "rex skill setup" }, correct = 1,
      why = "Rex doesn't watch the file: rex config reload makes it read it again." },
    { id = "actions.check", taught = "check", chapter = "11-actions", format = "predict",
      prompt = "What does rex config check do to your running setup?",
      choices = { "Nothing: it only reports what the file contains", "Reloads it", "Resets your shortcuts", "Restarts the server" }, correct = 1,
      why = "check reads the file and reports; reload is what applies it." },
  },
  practice = { title = "your first real action", lines = {
    "Turn your layout script into an action in init.lua, called dev.",
    "rex config check, then rex config reload.",
    "Run it from ⇧⌘P, or bind it: rex.bind(\"cmd+shift+l\", \"dev\").",
  } },
  reflect = { mastered = { "rex.action", "rex do FILE --action NAME", "rex config check and reload", "rex.bind" } },
}
