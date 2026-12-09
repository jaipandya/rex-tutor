local t = require("tests.t")
local leitner = require("lib.leitner")

local function store() return { leitner = {} } end

t.describe("leitner", function()
  t.it("moves a right answer up one box and a wrong answer back to box 1", function()
    local s = store()
    leitner.record(s, "q", true, true, 0); t.eq(s.leitner.q.box, 2)
    leitner.record(s, "q", true, true, 1); t.eq(s.leitner.q.box, 3)
    leitner.record(s, "q", false, false, 2); t.eq(s.leitner.q.box, 1)
  end)

  t.it("marks confident-but-wrong answers as priority", function()
    local s = store()
    leitner.record(s, "q", false, true, 0)
    t.eq(s.leitner.q.priority, true)
  end)

  t.it("makes items due after 1, 2, 4 and 8 chapters for boxes 1–4, and retires box 5", function()
    local s = store()
    s.leitner = {
      b1 = { box = 1, seen = 10 }, b2 = { box = 2, seen = 10 }, b3 = { box = 3, seen = 10 },
      b4 = { box = 4, seen = 10 }, b5 = { box = 5, seen = 10 },
    }
    t.eq(leitner.due(s, 10), {})
    t.eq(leitner.due(s, 11), { "b1" })
    t.eq(leitner.due(s, 12), { "b1", "b2" })
    t.eq(leitner.due(s, 14), { "b1", "b2", "b3" })
    t.eq(leitner.due(s, 18), { "b1", "b2", "b3", "b4" })
    t.eq(leitner.due(s, 99), { "b1", "b2", "b3", "b4" })
  end)

  t.it("lists priority items first", function()
    local s = store()
    s.leitner = { a = { box = 1, seen = 0 }, z = { box = 2, seen = 0, priority = true } }
    t.eq(leitner.due(s, 5), { "z", "a" })
  end)

  t.it("builds warm-ups from due items only, never from the current chapter, interleaving chapters", function()
    local s = store()
    local items = {}
    for _, spec in ipairs({ { "p1", "panes" }, { "p2", "panes" }, { "p3", "panes" }, { "t1", "tabs" }, { "h1", "hatch" } }) do
      items[spec[1]] = { id = spec[1], chapter = spec[2] }
      s.leitner[spec[1]] = { box = 1, seen = 0 }
    end
    items.x1 = { id = "x1", chapter = "palette" }; s.leitner.x1 = { box = 1, seen = 0 }
    local w = leitner.warmup(s, items, "palette", 1, 4)
    local per = {}
    for _, it in ipairs(w) do
      t.ok(it.chapter ~= "palette", "no current-chapter items")
      per[it.chapter] = (per[it.chapter] or 0) + 1
    end
    t.eq(#w, 4)
    t.ok((per.panes or 0) <= 2, "at most ceil(n/2) per chapter")
  end)

  t.it("returns an empty warm-up when nothing is due", function()
    t.eq(leitner.warmup(store(), {}, "panes", 0, 3), {})
  end)
end)
