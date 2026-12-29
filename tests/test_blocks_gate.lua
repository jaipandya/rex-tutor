-- A chapter can need something only newer Rex servers offer (requires = "blocks"). What the running
-- Rex offers decides, never its version: without it the tutor says so and carries on.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local render = require("lib.render")
local store_mod = require("lib.store")

local function chapter(id, requires)
  return { id = id, title = "Chapter " .. id, tier = 4, minutes = 1, intro = { "Hello from " .. id }, requires = requires,
    steps = { { id = "read", read = true, title = "Read " .. id, body = { "Text." } }, { id = "two", read = true, title = "More", body = { "Text." } } },
    quiz = {}, reflect = { mastered = { "x" } } }
end

local function setup(blocks, at, store, chapters)
  local f = fake.new({ blocks = blocks })
  local s = store or store_mod.default()
  if at then s.chapter = at end
  local d = driver.new({ io = f, store = s, chapters = chapters or { chapter("a"), chapter("new", "blocks"), chapter("z") },
    now = function() return 0 end })
  d:start()
  return d, s, f
end
local function text(d, w) return render.strip(render.screen(d:model(), w or 48)) end

t.describe("a chapter that needs newer Rex", function()
  t.it("opens as usual when Rex offers what it needs", function()
    t.eq(setup(true, "new"):model().mode, "intro")
  end)

  t.it("says what's missing when Rex doesn't, and Enter carries on without marking it done", function()
    local d, s = setup(false, "new")
    local m = d:model()
    t.eq(m.mode, "gate"); t.eq(m.reason, "version")
    t.ok(text(d):find("Update Rex", 1, true), "says to update")
    d:key("enter")
    t.eq(d:model().mode, "intro"); t.eq(s.chapter, "z")
    t.eq(s.stars.new, nil); t.eq(#s.done_chapters, 0)
  end)

  t.it("says so when only the palette entries are missing", function()
    local d = setup("install", "new")
    t.eq(d:model().reason, "install")
    t.ok(not text(d):find("Update Rex", 1, true))
  end)

  t.it("reached from the menu, Enter goes back to the same step", function()
    local d, s = setup(false, "a")
    d:key("enter"); d:key("enter")
    t.eq(d:model().step.id, "two")
    d:go_to("new"); t.eq(d:model().mode, "gate")
    d:key("enter")
    t.eq(d:model().step.id, "two"); t.eq(s.chapter, "a")
  end)

  t.it("reached from the finale, Enter goes back to it", function()
    local s = store_mod.default(); s.phase = "done"
    local d = setup(false, "z", s)
    t.eq(d:model().mode, "finale"); t.eq(d:model().chapters, 3)
    d:go_to("new"); d:key("enter")
    t.eq(d:model().mode, "finale"); t.eq(s.phase, "done")
    t.eq(d:model().chapters, 2, "doesn't count a chapter this Rex can't show")
  end)

  t.it("the last chapter gated: Enter finishes the course", function()
    local d, s = setup(false, "new", nil, { chapter("a"), chapter("new", "blocks") })
    d:key("enter")
    t.eq(d:model().mode, "finale"); t.eq(s.phase, "done")
  end)

  t.it("the menu still opens from it, and it fits narrow and default widths", function()
    for _, reason in ipairs({ false, "install" }) do
      local d = setup(reason, "new")
      for _, w in ipairs({ 36, 48 }) do
        for line in (text(d, w) .. "\n"):gmatch("(.-)\n") do t.ok(render.width(line) <= w, w .. ": " .. line) end
      end
      d:key("m"); t.eq(d:model().mode, "menu")
    end
  end)
end)

t.describe("a chapter that was waiting for newer Rex", function()
  local function skipped()
    local d, s = setup(false, "new"); d:key("enter")
    return s
  end

  t.it("is offered once when Rex can show it, and finishing it brings you back", function()
    local s = skipped()
    local d = setup(true, nil, s)
    t.eq(d:model().mode, "news"); t.eq(d:model().chapter, "new")
    d:key("g"); t.eq(d:model().mode, "intro"); t.eq(s.chapter, "new")
    d:key("enter"); d:key("enter"); d:key("enter"); d:key("enter")
    t.eq(s.chapter, "z")
    t.ok(setup(true, nil, s):model().mode ~= "news", "only once")
  end)

  t.it("isn't offered while Rex still can't, and stays waiting", function()
    local s = skipped()
    t.eq(setup(false, nil, s):model().mode, "intro")
    t.eq(setup(true, nil, s):model().mode, "news")
  end)

  t.it("isn't offered to someone who never met it, or who is still ahead of it", function()
    t.eq(setup(true, "z"):model().mode, "intro")
    local d, s = setup(false, "a"); d:go_to("new"); d:key("enter")
    t.ok(setup(true, nil, s):model().mode ~= "news", "they'll reach it")
  end)
end)

t.describe("news about a chapter this Rex can't show", function()
  local news = require("lib.news")
  local latest = news.LATEST
  local function with(chapter_id, fn)
    news.LATEST = { version = "99.0.0", title = "New", chapter = chapter_id, lines = { "A new chapter." } }
    local ok, err = pcall(fn); news.LATEST = latest
    if not ok then error(err, 0) end
  end
  local function finished() local s = store_mod.default(); s.phase = "done"; s.seen = "1.0.0"; return s end

  t.it("isn't a button that leads nowhere: it says to update Rex, then offers it once Rex can", function()
    with("new", function()
      local s = finished()
      local d = setup(false, "z", s)
      t.eq(d:model().mode, "news"); t.eq(d:model().chapter, nil)
      t.ok(text(d):find("update Rex", 1, true), text(d))
      d:key("enter"); t.eq(d:model().mode, "finale")
      s.seen = "99.0.0"
      local e = setup(true, nil, s)
      t.eq(e:model().mode, "news"); t.eq(e:model().chapter, "new")
    end)
  end)

  t.it("offers it right away when Rex can, and not a second time", function()
    with("new", function()
      local s = finished(); s.waiting = { new = true }
      local d = setup(true, "z", s)
      t.eq(d:model().chapter, "new"); d:key("enter")
      s.seen = "99.0.0"
      t.eq(setup(true, nil, s):model().mode, "finale")
    end)
  end)

  t.it("the release's own news names a real chapter and fits, with and without blocks", function()
    local chapters = require("chapters.index").load()
    for _, blocks in ipairs({ true, false }) do
      local s = finished(); s.chapter = "tier4-boss"
      local d = setup(blocks, nil, s, chapters)
      t.eq(d:model().mode, "news"); t.ok(d:model().chapter_name, "a chapter that exists")
      for _, w in ipairs({ 36, 48 }) do
        for line in (text(d, w) .. "\n"):gmatch("(.-)\n") do t.ok(render.width(line) <= w, line) end
      end
    end
  end)
end)
