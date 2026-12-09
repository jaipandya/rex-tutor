-- "Type this command" steps: typing makes no server event, but the panes in the Tutor session
-- are the tutor's own, so it reads what they print. Only output printed after the step started
-- counts, so old text never ticks a step and a typed command can't match its own output marker.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local check = require("lib.check")
local layout = require("lib.layout")

local function chapter()
  return { id = "07-test", tier = 3, title = "T", intro = { "Hi" }, fixture = {}, quiz = {},
    steps = {
      { id = "status", kind = "type", title = "Run rex server status", cli = "rex server status", why = "w", xp = 1, hint = "h",
        reads = true, pass = function(ctx) return check.output_has(ctx, "listener:") end },
      { id = "clients", kind = "type", title = "Run rex client ls", cli = "rex client ls", why = "w", xp = 1, hint = "h",
        reads = true, pass = function(ctx) return check.output_has(ctx, "PRINCIPAL") end },
    } }
end

local function setup()
  local f = fake.new(); local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end,
    now = function() return 0 end, viewer = { command = { "sh" } } })
  d:start(); d:key("enter")
  d:poll() -- the first poll notes where each pane's output stands
  local pane
  for _, w in ipairs(f.view(d.ids.lab).windows) do for id in pairs(layout.rects(w)) do pane = pane or id end end
  return d, f, s, pane
end

t.describe("steps that watch for a command's output", function()
  t.it("ticks when the pane prints the marker", function()
    local d, f, _, pane = setup()
    f.act_print(d.ids.lab, pane, "$ rex server status\nversion: 1.0.1\nlistener: unix:///x\n")
    d:poll()
    t.eq(d:model().step.id, "clients")
  end)

  t.it("output from before the step doesn't count", function()
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end, now = function() return 0 end,
      viewer = { command = { "sh" } } })
    d:start()
    local pane
    for _, w in ipairs(f.view(d.ids.lab).windows) do for id in pairs(layout.rects(w)) do pane = pane or id end end
    f.act_print(d.ids.lab, pane, "listener: old\n")
    d:key("enter"); d:poll(); d:poll()
    t.eq(d:model().step.id, "status")
  end)

  t.it("the next step starts fresh: the last step's output doesn't tick it", function()
    local d, f, _, pane = setup()
    f.act_print(d.ids.lab, pane, "listener: x\nPRINCIPAL\n")
    d:poll()
    t.eq(d:model().step.id, "clients", "PRINCIPAL came in the same output as the first step's marker")
    d:poll()
    t.eq(d:model().step.id, "clients")
    f.act_print(d.ids.lab, pane, "LABEL CLIENT KIND PRINCIPAL\n"); d:poll()
    t.eq(d:model().mode, "celebrate")
  end)

  t.it("a cleared pane starts over instead of getting stuck", function()
    local d, f, _, pane = setup()
    f.act_print(d.ids.lab, pane, "lots of text\n"); d:poll()
    f.act_clear_output(d.ids.lab, pane); d:poll()
    f.act_print(d.ids.lab, pane, "listener: y\n"); d:poll()
    t.eq(d:model().step.id, "clients")
  end)

  t.it("never reads the tutor's own window", function()
    local d, f, s = setup()
    f.act_print(d.ids.lab, s.viewer.block, "listener: shown by the tutor\n"); d:poll()
    t.eq(d:model().step.id, "status")
  end)

  t.it("reads nothing when the step doesn't watch output", function()
    local f = fake.new(); local s = store_mod.default()
    local ch = chapter(); ch.steps[1].reads = nil
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter"); d:poll(); d:poll()
    t.eq(f.calls.read or 0, 0)
  end)
end)

t.describe("which pane printed it", function()
  t.it("a step can ask for output in one named pane, or in any pane but one", function()
    local ch = { id = "05-test", tier = 2, title = "T", intro = { "Hi" }, quiz = {},
      fixture = { { name = "NOTES", kind = "window", window_label = "Workbench", label = "notes" },
        { name = "SECRET", kind = "split", of = "NOTES", dir = "right", label = "secret" } },
      steps = {
        { id = "send", kind = "type", title = "Send", cli = "rex send", why = "w", xp = 1, hint = "h", reads = true,
          pass = function(ctx) return check.output_in(ctx, "NOTES", "42") end },
        { id = "capture", kind = "type", title = "Capture", cli = "rex capture -b secret", why = "w", xp = 1, hint = "h", reads = true,
          pass = function(ctx) return check.output_except(ctx, "SECRET", "velociraptor") end },
      } }
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end,
      viewer = { command = { "sh" } } })
    d:start(); d:key("enter"); d:poll()
    local home
    for _, w in ipairs(f.view(d.ids.lab).windows) do if w.label == "Home" then for id in pairs(layout.rects(w)) do home = id end end end
    f.act_print(d.ids.lab, home, "$ rex send -b notes 'echo 42'\n"); d:poll()
    t.eq(d:model().step.id, "send", "42 in the learner's own pane doesn't count")
    f.act_print(d.ids.lab, d.fx.NOTES, "echo 42\n42\n"); d:poll()
    t.eq(d:model().step.id, "capture")
    d:poll()
    f.act_print(d.ids.lab, d.fx.SECRET, "The secret word is: velociraptor\n"); d:poll()
    t.eq(d:model().step.id, "capture", "the secret pane showing it doesn't count")
    f.act_print(d.ids.lab, home, "The secret word is: velociraptor\n"); d:poll()
    t.eq(d:model().mode, "celebrate")
  end)
end)

t.describe("reacting to what a command printed", function()
  t.it("a known error in the output gets a plain explanation on the step", function()
    local ch = { id = "08-test", tier = 3, title = "T", intro = { "Hi" }, fixture = {}, quiz = {},
      steps = { { id = "open", kind = "open", title = "Open a link", cli = "rex open https://x", why = "w", xp = 1, hint = "h",
        self_report = true, reads = true,
        reacts = { { text = "Remote Control", say = "Remote Control is off." } } } } }
    local f = fake.new(); local s = store_mod.default()
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end })
    d:start(); d:key("enter"); d:poll()
    local pane
    for _, w in ipairs(f.view(d.ids.lab).windows) do for id in pairs(layout.rects(w)) do pane = pane or id end end
    f.act_print(d.ids.lab, pane, "Error: Rex.app is not accepting actions. Turn on Remote Control in its Settings under General.\n")
    d:poll()
    t.eq(d:model().message, "Remote Control is off.")
    t.eq(d:model().step.id, "open", "still on the step")
  end)
end)
