-- Chapter 10 · Your first script — rex do runs Lua against the server: a one-liner, then a layout
-- script the tutor writes into its folder, run as is and with an argument; then the API's own docs.
local check = require("lib.check")

local LAYOUT = [[
-- Make a tab for a project: an editor on the left, its server and logs on the right.
-- Run it with: rex do layout.lua   or give the tab a name: rex do layout.lua name=Work
local name = rex.args.name or "Dev"
local shell = function(label)
  return rex.layout.block{ flavor = "com.superlogical.terminal.shell", label = label }
end
rex.session.new_window{
  window_label = name,
  focus = false,
  layout = rex.layout.horizontal(0.6, shell("editor"),
    rex.layout.vertical(0.5, shell("server"), shell("logs"))),
}
print("Made a tab called " .. name .. ".")
]]

local snap = {}
local function where(ctx) return (ctx.files or "~/.local/state/rex-tutor") .. "/layout.lua" end

local run = { id = "run", kind = "script", title = "Run a script that builds a tab",
  cli = "rex do ~/.local/state/rex-tutor/layout.lua",
  setup = "I've written a short script for you, layout.lua, in my folder. Have a look at it with cat if you like.",
  done_title = "Ran a layout script",
  why = "rex do runs a Lua script against the server. This one makes a tab with three named panes.",
  learn = "Look in your tab list: a tab called Dev, with editor, server and logs. One command, the same layout every time.",
  habit = "Keep scripts for the layouts you build every day, and run them instead of splitting by hand.",
  hint = "Type the whole path; tab completion helps." }
run.on_arm = function(ctx)
  run.cli = "rex do " .. where(ctx)
  snap.dev = check.count_labeled(ctx, "Dev")
end
run.pass = function(ctx) return check.count_labeled(ctx, "Dev") > snap.dev end

local args = { id = "args", kind = "script", title = "Run it again, naming the tab Work",
  cli = "rex do ~/.local/state/rex-tutor/layout.lua name=Work",
  done_title = "Gave a script an argument",
  why = "Anything after the script's path, like name=Work, reaches the script as rex.args.",
  learn = "The same script, a different tab. A number like n=2 arrives as a number; words arrive as text.",
  hint = "Same command, with name=Work at the end." }
args.on_arm = function(ctx)
  args.cli = "rex do " .. where(ctx) .. " name=Work"
  snap.work = check.count_labeled(ctx, "Work")
end
args.pass = function(ctx) return check.count_labeled(ctx, "Work") > snap.work end

return {
  id = "10-script", tier = 4, title = "Your first script", minutes = 8,
  intro = {
    "Everything Rex does, a script can do: make tabs, split panes, run things, react to events.",
    "Scripts are Lua, run with rex do. You'll run a one-liner, then a small script that builds a tab.",
  },
  files = { ["layout.lua"] = LAYOUT },
  fixture = {},
  steps = {
    { id = "oneliner", kind = "type", title = "Run a one-line script", cli = "rex do -e 'return 6*7'", reads = true,
      done_title = "Ran a one-liner",
      why = "rex do -e runs a line of Lua and prints what it returns.",
      learn = "It printed 42. Swap in rex.call(\"session.list\") and it returns your sessions.",
      hint = "Keep the single quotes around the Lua.",
      pass = function(ctx) return check.output_has(ctx, "42") end },
    run,
    args,
    { id = "api", kind = "type", title = "List everything a script can ask the server", cli = "rex api list", reads = true,
      done_title = "Listed the server's API",
      why = "rex api list shows every method the server offers, with a line about each.",
      learn = "rex api describe session.new_window explains one method in full. The docs come from the server you're talking to, so they always match it.",
      hint = "It's a long list: scroll up to see it all.",
      pass = function(ctx) return check.output_has(ctx, "session.new_window") end },
  },
  quiz = {
    { id = "script.run", taught = "run", chapter = "10-script", format = "choice",
      prompt = "How do you run a Lua script called layout.lua against Rex?",
      choices = { "rex do layout.lua", "rex run layout.lua", "lua layout.lua", "rex api layout.lua" }, correct = 1,
      why = "rex do runs Lua against the server; rex run starts a program in a new tab." },
    { id = "script.args", taught = "args", chapter = "10-script", format = "predict",
      prompt = "You run rex do layout.lua name=Work. How does the script see Work?",
      choices = { "As rex.args.name", "As the first line of input", "As an environment variable", "It doesn't: scripts take no arguments" }, correct = 1,
      why = "Each key=value after the path arrives in rex.args." },
    { id = "script.e", taught = "oneliner", chapter = "10-script", format = "fix",
      prompt = "rex do 'return 1+1' says there's no action by that name. What runs that line?",
      choices = { "rex do -e 'return 1+1'", "rex run 'return 1+1'", "rex api call 'return 1+1'", "rex do --lua 'return 1+1'" }, correct = 1,
      why = "-e runs Lua given on the command line; without it, rex do expects an action's name or a script's path." },
    { id = "script.api", taught = "api", chapter = "10-script", format = "choice",
      prompt = "How do you see what a server method like session.new_window takes?",
      choices = { "rex api describe session.new_window", "rex help session.new_window", "rex do session.new_window", "rex server status" }, correct = 1,
      why = "rex api list lists methods; rex api describe explains one." },
  },
  practice = { title = "a script for your day", lines = {
    "Copy layout.lua next to a project and change the panes to what you use.",
    "rex do layout.lua name=api builds the tab when you start work.",
    "rex api list and rex api describe show what else a script can do.",
  } },
  reflect = { mastered = { "rex do -e", "running a layout script", "script arguments", "rex api list and describe" } },
}
