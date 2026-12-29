-- Ordinary sequences around the blocks chapter that once left a learner stuck or in the wrong place.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local render = require("lib.render")
local store_mod = require("lib.store")
local news = require("lib.news")
local index = require("chapters.index")

local CARD, BROWSER, FILE = "com.rextutor.today.card", "com.superlogical.fs.browser", "blocks/rex_tutor_today.lua"
local all = index.load()
local function pick(...) local out = {}; for _, id in ipairs({ ... }) do for _, c in ipairs(all) do if c.id == id then out[#out + 1] = c end end end return out end

local function setup(o)
  local f = o.f or fake.new({ blocks = o.blocks })
  local s = o.s or store_mod.default()
  if o.chapter then s.chapter = o.chapter end
  local w = { declares = 0, f = f, s = s }
  if o.step then
    s.phase = "steps"
    for _, c in ipairs(all) do if c.id == s.chapter then for i, st in ipairs(c.steps) do if st.id == o.step then s.step = i end end end end
  end
  w.d = driver.new({ io = f, store = s, chapters = o.chapters or pick("12-events", "13-blocks", "tier4-boss"), now = function() return 0 end,
    declare_blocks = function(on) if on then w.declares = w.declares + 1 end end, write_file = function() end })
  w.d:start()
  return w.d, f, s, w
end
local function id(d) local m = d:model(); return m.step and m.step.id or m.mode end
local function text(d, w) return (render.strip(render.screen(d:model(), w or 48)):gsub("%s+", " ")) end

t.describe("blocks chapter: sequences that went wrong", function()
  t.it("starting it over runs the fresh file: Rex is told to load it again", function()
    local d, _, _, w = setup({ chapter = "13-blocks", step = "add" })
    t.eq(w.declares, 1); d:go_to("13-blocks"); t.eq(w.declares, 2)
  end)

  t.it("the edit counts when the file was changed before the card was opened", function()
    local d, f = setup({ chapter = "13-blocks", step = "edit" })
    f.card.title = "My day"; f.act_card(d.ids.lab)
    d:poll(); d:poll(); t.eq(id(d), "add")
  end)

  t.it("a rebuilt Blocks shell starts in the same folder", function()
    local d, f = setup({ chapter = "13-blocks", step = "edit" })
    f.act_focus(d.ids.lab, d.fx.S); f.act_card(d.ids.lab); f.act_close(d.ids.lab, d.fx.S) -- the card keeps the tab open
    local made; local real = f.make_fixture
    f.make_fixture = function(s, lab, spec) made = spec; return real(s, lab, spec) end
    d:rebuild("main", { "S" })
    t.eq(made[1].folder, "blocks")
  end)

  t.it("the viewer step says how to open the browser when it's closed, and only then", function()
    local d, f = setup({ chapter = "13-blocks", step = "viewer" })
    d:poll(); t.ok(text(d):find("@here.json", 1, true), text(d))
    f.act_block(d.ids.lab, BROWSER); d:poll(); t.eq(d:model().message, nil)
  end)

  t.it("says to install the tutor again, not to update Rex, when only its palette file is old", function()
    local latest = news.LATEST
    news.LATEST = { version = "99.0.0", title = "New", chapter = "13-blocks", lines = { "x" } }
    local s = store_mod.default(); s.phase, s.chapter, s.seen = "done", "tier4-boss", "1.3.0"
    local d = setup({ s = s, blocks = "install" })
    news.LATEST = latest
    t.ok(not text(d):find("newer Rex", 1, true), text(d)); t.ok(text(d):find("nstall the tutor again", 1, true), text(d))
    s.seen = "99.0.0"
    d = setup({ s = s, blocks = true })
    t.eq(d:model().mode, "news"); t.ok(not text(d):find("newer Rex", 1, true), text(d))
  end)

  t.it("someone in the middle of a visit is offered it, and gets all the way back", function()
    local latest = news.LATEST
    news.LATEST = { version = "99.0.0", title = "New", chapter = "13-blocks", lines = { "x" } }
    local s = store_mod.default(); s.phase, s.chapter = "done", "tier4-boss"
    store_mod.visit(s, "12-events"); s.phase, s.step, s.seen = "steps", 2, "1.3.0"
    local d = setup({ s = s, blocks = true })
    news.LATEST = latest
    t.eq(d:model().chapter, "13-blocks", "it's behind them: they finished the course")
    d:key("g"); t.eq(s.chapter, "13-blocks")
    t.ok(store_mod.come_back(s, "13-blocks")); t.eq(s.chapter, "12-events"); t.eq(s.step, 2)
    t.ok(store_mod.come_back(s, "12-events")); t.eq(s.phase, "done"); t.eq(s.chapter, "tier4-boss")
  end)

  t.it("the finale doesn't count it until it's done", function()
    local s = store_mod.default(); s.phase, s.chapter, s.waiting = "done", "tier4-boss", { ["13-blocks"] = true }
    local d = setup({ s = s, blocks = true })
    d:key("enter"); t.eq(d:model().mode, "finale"); t.eq(d:model().chapters, 2)
    s.stars["13-blocks"] = 2
    t.eq(setup({ s = s, blocks = true }):model().chapters, 3)
  end)

  t.it("skip and hint do nothing to the step behind the gate", function()
    local d, _, s = setup({ chapter = "12-events", step = pick("12-events")[1].steps[2].id, blocks = false })
    local step, hints = s.step, s.stats.hints
    d:go_to("13-blocks"); t.eq(d:model().mode, "gate")
    t.eq(d:command("skip"), false); t.eq(d:command("hint"), false)
    t.eq(s.step, step); t.eq(s.stats.hints, hints)
  end)

  t.it("the AI helper and context.json are told what the gate says", function()
    local d = setup({ chapter = "13-blocks", blocks = false })
    local where = require("lib.ask").where(d:model(), all[1])
    t.ok(where:find("Beyond the terminal", 1, true) and where:find("needs a newer Rex", 1, true), where)
    local c = require("lib.context").build(d:model(), d.store, { version = "1", running = true, now = 0 })
    t.eq(c.gate, { title = "Beyond the terminal", reason = "version" })
  end)

  t.it("isn't offered while it's the chapter they're in: visits would pile up", function()
    local s = store_mod.default(); s.phase, s.chapter = "done", "tier4-boss"
    store_mod.visit(s, "13-blocks"); s.waiting = { ["13-blocks"] = true }
    local d = setup({ s = s, blocks = true })
    t.eq(d:model().mode, "intro"); t.eq(s.waiting["13-blocks"], nil); t.eq(s.back.back, nil)
  end)
end)
