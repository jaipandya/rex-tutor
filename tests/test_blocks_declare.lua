-- The practice block is declared (the tutor's palette file asks Rex to run it) only while its
-- chapter is open, and its panes are closed before it goes: Rex leaves a pane whose plugin is gone
-- on screen as "unavailable".
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")

local CARD = "com.rextutor.today.card"
local function chapter(id, requires)
  return { id = id, title = id, tier = 4, minutes = 1, intro = { "Hi" }, requires = requires, quiz = {}, reflect = { mastered = { "x" } },
    steps = { { id = "read", read = true, title = "Read", body = { "Text." } } } }
end

local function setup(blocks, at)
  local f, log = fake.new({ blocks = blocks }), {}
  local s = store_mod.default(); s.chapter = at
  local d
  d = driver.new({ io = f, store = s, chapters = { chapter("a"), chapter("new", "blocks"), chapter("z") }, now = function() return 0 end,
    declare_blocks = function(on) log[#log + 1] = { on = on, cards = d.ids and f.count_flavor(d.ids.lab, CARD) or 0 } end })
  d:start()
  return d, f, log, s
end
local function last(log) return log[#log] or {} end

t.describe("the practice block's declaration", function()
  t.it("starts with its chapter", function()
    local _, _, log = setup(true, "new")
    t.eq(last(log).on, true)
  end)

  t.it("is cleared when the tutor starts anywhere else (it may have crashed in the chapter)", function()
    local _, _, log = setup(true, "a")
    t.eq(#log, 1); t.eq(last(log).on, false)
  end)

  t.it("never happens on a Rex without blocks", function()
    local d, _, log = setup(false, "new")
    d:key("enter")
    for _, l in ipairs(log) do t.eq(l.on, false) end
  end)

  for name, leave in pairs({
    ["finishing the chapter"] = function(d) for _ = 1, 4 do d:key("enter") end end,
    ["going to another chapter"] = function(d) d:go_to("a") end,
    ["quitting"] = function(d) d:key("q"); d:key("q") end,
  }) do
    t.it(name .. " closes the cards first, then removes it", function()
      local d, f, log = setup(true, "new")
      f.act_block(d.ids.lab, CARD); f.act_block(d.ids.lab, CARD)
      t.eq(f.count_flavor(d.ids.lab, CARD), 2)
      leave(d)
      t.eq(last(log).on, false); t.eq(last(log).cards, 0, "no card left when it goes")
    end)
  end

  t.it("leaving closes only cards, never another pane", function()
    local d, f = setup(true, "new")
    f.act_block(d.ids.lab, "com.superlogical.fs.browser"); f.act_block(d.ids.lab, CARD)
    d:go_to("a")
    t.eq(f.count_flavor(d.ids.lab, "com.superlogical.fs.browser"), 1)
  end)
end)
