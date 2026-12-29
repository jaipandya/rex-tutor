-- Chapter 13 · Beyond the terminal: panes that aren't terminals. Rex's file browser and viewer, then
-- a card the tutor wrote: open it, change its Lua while it's open, and add to it from the shell.
-- Needs a Rex that offers these (requires); without it the tutor says so and carries on.
local check = require("lib.check")

local CARD = "com.rextutor.today.card"
local BROWSER = "com.superlogical.fs.browser"
local VIEWER = "com.superlogical.viewer.file"
local OPEN_CARD = "rex block new --split=below --label today " .. CARD

local TODAY = [[
-- Today: a small card for a Rex pane. Change it, run rex config reload, and watch it update.
local TITLE = "Today"

local bold = rex.tui.style{ bold = true, fg = "yellow" }
local dim = rex.tui.style{ dim = true }

return rex.block_type{
  name = "com.rextutor.today.card",
  title = "Tutor card",
  description = "A short list for today, from Rex Tutor.",

  -- self.state is saved with the pane, so the list survives a reload.
  create = function(self)
    self.state.items = self.state.items or { "Try a block" }
  end,

  draw = function(self, frame)
    frame:print(3, 2, bold(TITLE))
    for i, item in ipairs(self.state.items) do
      frame:print(3, i + 3, rex.text.truncate("• " .. item, frame.width - 4))
    end
    frame:print(3, frame.height, dim("q  close"))
  end,

  keys = {
    q = function(self) self:close() end,
  },

  -- What others can ask the card to do: rex block call -b today add '{"text":"..."}'
  methods = {
    add = {
      description = "Add an item to the list.",
      args = { text = "string" },
      run = function(self, args)
        table.insert(self.state.items, args.text)
        self:redraw()
      end,
    },
    show = {
      description = "The card's title and items.",
      run = function(self) return { title = TITLE, items = self.state.items } end,
    },
  },
}
]]

local snap = {}
local function most(ctx)
  local n
  for _, c in ipairs(check.cards(ctx)) do n = math.max(n or 0, #(c.items or {})) end
  return n
end

-- One more pane of this kind than when the step began.
local function one_more(step, flavor)
  step.on_arm = function(ctx) snap.n = check.flavor_count(ctx, flavor) end
  step.pass = function(ctx)
    local n = check.flavor_count(ctx, flavor)
    if n < snap.n then snap.n = n end -- closed one: count from here
    return n > snap.n
  end
  return step
end

-- The server has blocks, but the rex command on the learner's PATH is from before them.
local OLD_CLI = { text = "is not implemented", say = "The rex command in this shell is older than your Rex server. Run which rex to find it and update it, or skip this step." }

local browser = one_more({ id = "browser", kind = "block", title = "Open the file browser", reads = true, reacts = { OLD_CLI },
  cli = "rex block new " .. BROWSER .. " @here.json",
  done_title = "Opened the file browser",
  why = "rex block new opens a pane of any type, beside the one you're in.",
  learn = "Some types take options. here.json holds the browser's: which folder to show. It's a pane like any other, so you can split, zoom, float and move it.",
  habit = "Keep a browser beside a shell in projects where you look things up a lot.",
  hint = "Run it in the Blocks tab. Its shell starts in the folder that has here.json." }, BROWSER)

local NO_CARD = "The Today card isn't open. Open it again: " .. OPEN_CARD

local edit = { id = "edit", kind = "block", title = "Change the card while it's open", polls = true, needs = CARD, missing = NO_CARD,
  cli = "perl -pi -e 's/\"Today\"/\"My day\"/' rex_tutor_today.lua && rex config reload",
  setup = "This puts a new title in the card's file, then asks Rex to read it again. Or change TITLE in your own editor, then run rex config reload.",
  done_title = "Changed a running block",
  why = "rex config reload restarts a block whose file changed, and keeps its pane.",
  learn = "The title changed and the list stayed: the card keeps its list in self.state, which Rex saves.",
  habit = "Keep the block open beside your editor while you work on it.",
  hint = "Run it in the Blocks tab's shell. If the reload prints a warning, it names the line to fix, and the card keeps running. If Rex doesn't know the card, rex config check says why.",
  -- Changed from the file as the tutor wrote it, whether the card was open at the time or not. The
  -- engine asks once as the step begins, and wants a no before it takes a yes.
  on_arm = function() snap.begun = false end,
  pass = function(ctx)
    if not snap.begun then snap.begun = true; return false end
    local c = check.cards(ctx)[1]
    return c ~= nil and c.title ~= "Today"
  end }

return {
  id = "13-blocks", tier = 4, title = "Beyond the terminal", minutes = 10, requires = "blocks",
  intro = {
    "A pane doesn't have to be a terminal. Rex calls what's in a pane a block, and there are other types.",
    "You'll open Rex's file browser and viewer, then change a small block I wrote for you, while it runs.",
  },
  keep_files = true,
  -- {{files}} is the tutor's own folder (lib/driver.lua fills it in).
  files = { ["blocks/rex_tutor_today.lua"] = TODAY, ["blocks/here.json"] = '{"working_dir":"{{files}}/blocks"}\n' },
  fixture = { { name = "S", kind = "window", window_label = "Blocks", label = "shell", folder = "blocks" } },
  steps = {
    { id = "types", kind = "type", title = "See what a pane can be", cli = "rex block types", reads = true,
      setup = "I've opened a tab called Blocks. Click it and work there.",
      done_title = "Listed the block types",
      why = "Every pane holds a block, and each block has a type.",
      learn = "Shell is the one you've been using. File browser and Viewer are blocks too.",
      hint = "It's block types, after rex.",
      pass = function(ctx) return check.output_has(ctx, VIEWER) end },
    browser,
    one_more({ id = "viewer", kind = "block", polls = true, needs = BROWSER,
      missing = "The file browser isn't open. Open it again: rex block new " .. BROWSER .. " @here.json", title = "Open a file from the browser", app = "Click the file browser, then ⏎ on the file",
      done_title = "Opened a file in the viewer",
      why = "The browser opens a file in a viewer pane beside it.",
      learn = "That file is the Lua behind the block you'll open next. The viewer only shows files, it never changes them.",
      hint = "The file is called rex_tutor_today.lua. Arrow keys move, ⏎ opens." }, VIEWER),
    -- Any open card will do: a second one would share its label, and rex block call couldn't tell them apart.
    { id = "card", kind = "block", title = "Open a block written in Lua", cli = OPEN_CARD, reads = true,
      done_title = "Opened the Today card",
      why = "The card is the file you just looked at, running in a pane. --split=below opens it under your shell.",
      learn = "I told Rex about it for this chapter only. When you leave the chapter, I close the card and take it out again.",
      hint = "Run it in the shell pane, not in the browser or the viewer.",
      reacts = { { text = "unknown block flavor", say = "Rex is still loading the card. Give it a few seconds, then run the command again." }, OLD_CLI },
      -- The engine asks once as the step begins, and wants a no before it takes a yes.
      on_arm = function() snap.begun = false end,
      pass = function(ctx)
        if not snap.begun then snap.begun = true; return false end
        return check.flavor_count(ctx, CARD) > 0
      end },
    edit,
    { id = "add", kind = "block", title = "Add to the card from the shell", polls = true, needs = CARD, missing = NO_CARD,
      cli = "rex block call -b today add '{\"text\":\"Ship it\"}'",
      done_title = "Added an item from the shell",
      why = "A block can offer methods, and rex block call runs one.",
      learn = "Anything that can run a command can do this, so an agent can keep a card up to date for you while it works.",
      hint = "today is the label the card got when you opened it. If Rex finds two, close one with q.",
      on_arm = function(ctx) snap.items = most(ctx) end,
      pass = function(ctx)
        local n = most(ctx)
        if not n then return false end
        if not snap.items or n < snap.items then snap.items = n end
        return n > snap.items
      end },
    { id = "built", kind = "read", read = true, title = "What people build",
      body = {
        "A canvas with a live diagram and open pull requests. A kanban board kept in a Markdown file. A todo list. All of them are blocks in a pane.",
        "github.com/beejmaxx/awesome-rex lists many. A block runs as a program on your computer, so read one before you install it.",
        "To keep your own, put its Lua file beside init.lua and add a rex.plugin line that names it.",
      } },
  },
  quiz = {
    { id = "blocks.types", taught = "types", chapter = "13-blocks", format = "choice",
      prompt = "How do you see which types of pane your Rex can open?",
      choices = { "rex block types", "rex api list", "rex ls", "rex actions" }, correct = 1,
      why = "rex block types lists every type this server offers, with a line about each." },
    { id = "blocks.new", taught = "browser", chapter = "13-blocks", format = "fix",
      prompt = "rex split gives you another shell. What opens a file browser instead?",
      choices = { "rex block new com.superlogical.fs.browser", "rex run browser", "rex open .", "rex split --browser" }, correct = 1,
      why = "rex block new takes the type of pane you want." },
    { id = "blocks.reload", taught = "edit", chapter = "13-blocks", format = "predict",
      prompt = "You change a block's Lua file and run rex config reload. What happens to its open pane?",
      choices = { "It stays and shows the change", "It closes", "Nothing, until you reopen it", "It turns into a shell" }, correct = 1,
      why = "The reload restarts the block and keeps its pane, with whatever it saved." },
    { id = "blocks.call", taught = "add", chapter = "13-blocks", format = "choice",
      prompt = "An agent finishes a task and should add it to your card. What can it run?",
      choices = { "rex block call -b today add", "rex send today", "rex capture -b today", "rex block new today" }, correct = 1,
      why = "rex block call runs a method the block offers, here add." },
  },
  practice = { title = "a block of your own", lines = {
    "Copy rex_tutor_today.lua and make it show something you check often.",
    "Give it a method, and call it from a script or an agent.",
    "rex config check shows whether Rex can read your file.",
  } },
  reflect = { mastered = { "rex block types and new", "the file browser and viewer", "changing a block while it runs", "rex block call" } },
}
