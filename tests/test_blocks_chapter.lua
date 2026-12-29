-- The chapter on panes that aren't terminals, through the real driver.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local render = require("lib.render")
local index = require("chapters.index")

local ch
for _, c in ipairs(index.load()) do if c.id == "13-blocks" then ch = c end end
local CARD, FILE = "com.rextutor.today.card", "blocks/rex_tutor_today.lua"

local function setup(step)
  local f, written = fake.new(), {}
  local s = store_mod.default(); s.chapter = "13-blocks"
  if step then
    s.phase = "steps"
    for i, st in ipairs(ch.steps) do if st.id == step then s.step = i end end
  end
  local d = driver.new({ io = f, store = s, chapters = { ch }, now = function() return 0 end, files_dir = "~/state",
    write_file = function(n, src) written[n] = src end })
  d:start()
  return d, f, written, s
end
local function id(d) local m = d:model(); return m.step and m.step.id or m.mode end
local function screen(d) return render.strip(render.screen(d:model(), 48)) end

t.describe("Beyond the terminal", function()
  t.it("comes after events and before the final recap", function()
    local at = {}; for i, x in ipairs(index.IDS) do at[x] = i end
    t.eq(at["13-blocks"], at["12-events"] + 1); t.eq(at["tier4-boss"], at["13-blocks"] + 1)
    t.eq(ch.requires, "blocks")
  end)

  t.it("writes the practice block, and it's Lua that parses", function()
    local _, _, written = setup()
    t.ok(loadstring(written[FILE]), "parses")
    t.ok(written[FILE]:find(CARD, 1, true))
  end)

  t.it("tells the file browser which folder to show, and starts the shell there", function()
    local _, _, written = setup()
    t.eq(rex.json.decode(written["blocks/here.json"]).working_dir, "~/state/blocks")
    t.eq(ch.fixture[1].folder, "blocks")
  end)

  t.it("the edit command changes exactly the line it means to", function()
    local d, _, written = setup("edit")
    local dir = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", ""))
    local fh = io.open(dir .. "/f.lua", "wb"); fh:write(written[FILE]); fh:close()
    local cmd = d:model().step.cli:match("^(perl.-) &&"):gsub("rex_tutor_today%.lua", dir .. "/f.lua")
    t.ok(rex.exec({ "sh", "-c", cmd }).ok)
    fh = io.open(dir .. "/f.lua", "rb"); local new = fh:read("*a"); fh:close()
    t.eq(new, (written[FILE]:gsub('local TITLE = "Today"', 'local TITLE = "My day"')))
    t.ok(new ~= written[FILE])
  end)

  t.it("editing: passes when the card's title changes, not while the file is broken", function()
    local d, f = setup("edit")
    f.act_card(d.ids.lab); d:poll(); t.eq(id(d), "edit")
    d:poll(); d:poll(); t.eq(id(d), "edit", "a broken file leaves the card as it was")
    f.card.title = "My day"; d:poll()
    t.eq(id(d), "add")
  end)

  t.it("adding: passes when the card has one more item", function()
    local d, f = setup("add")
    f.act_card(d.ids.lab); d:poll(); t.eq(id(d), "add")
    f.card.items[2] = "Ship it"; d:poll()
    t.eq(id(d), "built")
  end)

  for _, step in ipairs({ "edit", "add" }) do
    t.it(step .. ": with the card closed it says how to reopen it, and works again after", function()
      local d, f = setup(step)
      d:poll()
      t.eq(id(d), step); t.ok(screen(d):find("rex block new", 1, true), screen(d))
      f.act_card(d.ids.lab); d:poll()
      t.eq(id(d), step, "reopening it isn't the step"); t.eq(d:model().message, nil)
      if step == "edit" then f.card.title = "Mine" else f.card.items[2] = "x" end
      d:poll(); t.ok(id(d) ~= step)
    end)
  end

  t.it("adding still passes after the card was reopened with fewer items", function()
    local d, f = setup("add")
    f.act_card(d.ids.lab); f.card.items = { "a", "b", "c" }
    d:run({ { type = "arm" } }); d:poll()
    f.card.items = { "a" }; d:poll(); t.eq(id(d), "add")
    f.card.items = { "a", "b" }; d:poll(); t.eq(id(d), "built")
  end)

  t.it("opening the card too soon gets an explanation", function()
    local d, f = setup("card")
    d:poll(); f.act_print(d.ids.lab, d.fx.S, 'Error: unknown block flavor "' .. CARD .. '".\n'); d:poll()
    t.eq(id(d), "card"); t.ok(d:model().message:find("few seconds", 1, true))
  end)

  t.it("a card that doesn't answer never breaks the tutor", function()
    local d, f = setup("edit")
    f.act_card(d.ids.lab); f.cards = function() error("plugin crashed") end
    d:poll(); t.eq(id(d), "edit")
  end)

  t.it("starting the chapter again closes the old cards, so the label today stays unique", function()
    local d, f = setup("add")
    f.act_card(d.ids.lab)
    d:go_to("13-blocks")
    t.eq(f.count_flavor(d.ids.lab, CARD), 0)
  end)

  t.it("resuming keeps the open card, and the learner's own edits to its file", function()
    local d, f, _, s = setup("add")
    f.act_card(d.ids.lab)
    local kept = {}
    local again = driver.new({ io = f, store = s, chapters = { ch }, now = function() return 0 end,
      write_file = function(n, _, keep) kept[n] = keep end })
    again:start()
    t.eq(f.count_flavor(d.ids.lab, CARD), 1); t.eq(kept[FILE], true)
    again:go_to("13-blocks"); t.ok(not kept[FILE], "a new start gets a fresh file")
  end)

  for _, step in ipairs({ "browser", "card" }) do
    t.it(step .. ": a rex command older than the server gets an explanation", function()
      local d, f = setup(step)
      d:poll(); f.act_print(d.ids.lab, d.fx.S, 'Error: command "rex block new" is not implemented\n'); d:poll()
      t.eq(id(d), step); t.ok((d:model().message or ""):find("older than your Rex server", 1, true))
    end)
  end

  t.it("a card opened before its step counts: a second one would share its label", function()
    local d, f = setup("viewer")
    f.act_card(d.ids.lab); f.act_block(d.ids.lab, "com.superlogical.viewer.file")
    d:event(d.ids.lab, "client:app", { type = "session_view_changed" })
    d:event(d.ids.lab, "client:app", { type = "session_view_changed" })
    t.eq(id(d), "edit")
  end)
end)
