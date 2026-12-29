-- The chapter on blocks meets things no other chapter does: a Rex without them, a Rex updated or
-- downgraded between two starts, a practice block Rex must run only for a while, its pane closed at
-- any moment, a crash. This walks the real driver through every state those can lead to, checks the
-- rules in each, and compares every move it saw with the chart in docs/blocks-statechart.md.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local render = require("lib.render")
local store_mod = require("lib.store")
local index = require("chapters.index")

local CARD, NEW = "com.rextutor.today.card", "13-blocks"
local golden = require("tests.golden")[NEW]
local real
-- The real chapter with the steps that can go differently here, and one question: the others only
-- repeat the same moves (tests/test_blocks_chapter.lua and test_chapters.lua go through them all).
for _, c in ipairs(index.load()) do
  if c.id == NEW then
    real = {}; for k, v in pairs(c) do real[k] = v end
    real.steps, real.quiz = {}, { c.quiz[1] }
    for _, st in ipairs(c.steps) do if st.id ~= "types" and st.id ~= "browser" and st.id ~= "viewer" then real.steps[#real.steps + 1] = st end end
  end
end
local function plain(id)
  return { id = id, title = id, tier = 4, minutes = 1, intro = { "Hi" }, quiz = {}, reflect = { mastered = { "x" } },
    steps = { { id = id .. "1", read = true, title = "One", body = { "Text." } } } }
end

-- One world: a Rex, saved progress, and a tutor that may or may not be running.
local function world(start)
  local w = { f = fake.new({ blocks = start.blocks }), marker = false }
  w.s = store_mod.default(); w.s.chapter = "a"
  if start.done then w.s.phase = "done"; w.s.chapter = "z"; w.s.done_chapters = { "a", "z" }; w.s.stars = { a = 3, z = 3 } end
  local seed = 1
  function w.start()
    -- What's saved is what a new tutor reads: through JSON, as on disk.
    w.s = rex.json.decode(rex.json.encode(w.s))
    w.d = driver.new({ io = w.f, store = w.s, chapters = { plain("a"), real, plain("z") }, now = function() return 0 end,
      declare_blocks = function(on)
        if not on and w.lab() and w.f.count_flavor(w.lab(), CARD) > 0 then w.orphaned = true end
        w.marker = on
      end })
    w.d:start()
  end
  function w.lab() return w.d and w.d.ids and w.f.sessions[w.d.ids.lab] and w.d.ids.lab end
  function w.running() return w.d ~= nil and not w.d.quit and not w.crashed end
  function w.cards() return w.lab() and w.f.count_flavor(w.lab(), CARD) or 0 end
  w.start()
  return w
end

local NEEDS_CARD = { edit = true, add = true }
local function place(w)
  if w.crashed then return "Crashed" end
  if w.d.quit then return "Closed" end
  local m, d = w.d:model(), w.d
  if m.mode == "gate" then return m.stay and "GateVisit" or "Gate" end
  if m.mode == "news" then return "Offer" end
  if m.mode == "finale" then return "Finale" end
  if m.mode == "menu" then return "Menu" end
  local id = d.chapters[d.idx].id
  if id ~= NEW then return id == "a" and "Before" or "After" end
  if m.mode == "intro" then return "Intro" end
  if m.mode == "step" then
    if NEEDS_CARD[m.step.id] then return w.cards() > 0 and "WithCard" or "NoCard" end
    return "Steps"
  end
  return "Questions"
end

local function answer(d)
  local m = d:model()
  if m.mode == "quiz" then d:key("a") else d:key("enter") end
end

-- Everything that can happen, and when it can. The menu, and a Rex that changes under a running
-- tutor, are tried only where they could matter, or the walk takes minutes.
local MENU_AT = { Before = true, Gate = true, GateVisit = true, WithCard = true, NoCard = true, Menu = true }
local CHANGE_AT = { Before = true, Gate = true, GateVisit = true, Intro = true, WithCard = true, Closed = true, Crashed = true }
local function changing(w) return CHANGE_AT[place(w)] end
local function up(w) return w.running() end
local function lab_open(w) return w.running() and w.lab() ~= nil end
local EVENTS = {
  { "enter", up, function(w) w.d:key("enter") end },
  { "menu", function(w) return up(w) and MENU_AT[place(w)] end, function(w) w.d:key("m") end },
  { "answer", function(w) return up(w) and place(w) == "Questions" end, function(w) answer(w.d) end },
  { "do step", function(w) return up(w) and w.d:model().mode == "step" and place(w):match("^[SWN]") ~= nil and w.d:model().step.id ~= "built" end,
    function(w)
      local id = w.d:model().step.id
      if NEEDS_CARD[id] then
        if id == "edit" then w.f.card = { title = w.f.card.title .. "+", items = w.f.card.items }
        else w.f.card = { title = w.f.card.title, items = { "1", "2", "3", (unpack or table.unpack)(w.f.card.items) } } end
        w.d:poll()
      else
        local more = golden[id](w.f, w.d.ids.lab, w.d.fx)
        if more and more.output then w.f.act_print(w.d.ids.lab, w.d.fx.S, more.output); w.d:poll()
        else w.d:event(w.d.ids.lab, "client:app", { type = "session_view_changed" }) end
      end
    end },
  { "skip", up, function(w) w.d:command("skip") end },
  { "go to blocks", up, function(w) w.d:command("goto " .. NEW) end },
  { "go to another", up, function(w) w.d:command("goto z") end },
  { "open the offer", function(w) return up(w) and place(w) == "Offer" end, function(w) w.d:key("g") end },
  { "open card", function(w) return lab_open(w) and w.marker and w.cards() == 0 end, function(w) w.f.act_card(w.lab()); w.d:poll() end },
  { "close card", function(w) return lab_open(w) and w.cards() > 0 end, function(w)
    for _, win in ipairs(w.f.sessions[w.lab()].windows) do for _, l in ipairs(win.layers) do for _, b in ipairs(l.blocks) do
      if b.flavor == CARD then w.f.act_close(w.lab(), b.block_id); w.d:poll(); return end
    end end end
  end },
  { "quit", up, function(w) w.d:command("close") end },
  { "crash", up, function(w) w.crashed = true end },
  { "start", function(w) return not w.running() end, function(w) w.crashed = nil; w.start() end },
  { "start at blocks", function(w) return not w.running() end, function(w) w.crashed = nil; w.start(); w.d:command("goto " .. NEW) end },
  { "Rex gains blocks", function(w) return changing(w) and w.f.blocks ~= true end, function(w) w.f.blocks = true end },
  { "Rex loses blocks", function(w) return changing(w) and w.f.blocks == true end, function(w) w.f.blocks = false end },
  { "palette file goes stale", function(w) return changing(w) and w.f.blocks == true end, function(w) w.f.blocks = "install" end },
}

-- Two histories are the same state when nothing that decides what comes next differs.
local function signature(w)
  local s, m = w.s, (not w.crashed and not w.d.quit) and w.d:model() or {}
  local b = s.back or {}
  -- A tutor that isn't running leaves only what it saved, and what Rex still has.
  local live = w.running() and { w.d.idx, tostring(w.d.all_done), tostring(w.d.gate ~= nil) } or {}
  return table.concat({ place(w), m.mode or "-", m.step and m.step.id or "-", m.n or "-", m.phase or "-", table.concat(live, ","),
    s.chapter, s.step or "-", s.phase or "-", s.quiz_i or "-", b.chapter or "-", b.step or "-", b.phase or "-",
    -- Having finished the chapter matters only if it's waiting to be offered. And a stale palette
    -- file is a Rex without blocks, but for the gate's words (tests/test_blocks_gate.lua has both).
    (s.waiting or {})[NEW] and (s.stars[NEW] ~= nil and "finished" or "waiting") or "-", tostring(w.f.blocks == true), tostring(w.marker), w.cards() }, "|")
end

local drawn = {} -- each different screen is drawn once
local function check_rules(w, trail, before, event)
  local at = place(w)
  local function rule(ok, what) if not ok then error(what .. "\n  at " .. at .. " after: " .. table.concat(trail, " > "), 0) end end
  rule(not w.orphaned, "a card was still open when its declaration went")
  if at ~= "Crashed" then
    local inside = w.d.chapters[w.d.idx].id == NEW and not w.d.quit and w.s.phase ~= "done" and not (w.d.gate and not w.d.gate.stay)
    rule(w.marker == inside, "declared " .. tostring(w.marker) .. ", in the chapter " .. tostring(inside))
    if not w.marker then rule(w.cards() == 0, "a card is open but not declared") end
  end
  if at == "Gate" or at == "GateVisit" then
    rule((w.s.waiting or {})[NEW] == true, "the gate forgot to offer the chapter later")
    rule(w.s.stars[NEW] == before.star, "the gate marked the chapter done")
  end
  if before.at == "Gate" and event == "enter" and before.back then
    rule(w.s.chapter == before.back.chapter and w.s.phase == before.back.phase, "lost the place the learner came from")
  end
  if event == "start" and w.f.blocks ~= true then rule(w.d.chapters[w.d.idx].id ~= NEW or w.d.gate or at == "Offer", "opened without blocks") end
  local m = w.running() and w.d:model() or nil
  local screen = m and table.concat({ at, m.mode, w.d.idx, m.step and m.step.id or "", tostring(m.message), m.reason or "" }, "|")
  if m and not drawn[screen] then
    drawn[screen] = true
    for line in (render.strip(render.screen(w.d:model(), 48)) .. "\n"):gmatch("(.-)\n") do
      rule(render.width(line) <= 48, "too wide: " .. line)
    end
  end
  if at == "NoCard" and event ~= "enter" and event ~= "do step" and event ~= "skip" and event ~= "start" then
    w.d:poll()
    rule((w.d:model().message or ""):find("rex block new", 1, true), "doesn't say how to reopen the card")
  end
end

local function walk()
  local by_name = {}; for _, e in ipairs(EVENTS) do by_name[e[1]] = e end
  local seen, moves, places, events, queue, exits = {}, {}, {}, {}, {}, {}
  local n = 0
  local function replay(node)
    local w = world(node.start)
    for _, name in ipairs(node.trail) do by_name[name][3](w) end
    return w
  end
  for _, start in ipairs({ { blocks = true }, { blocks = false }, { blocks = "install" }, { blocks = false, done = true }, { blocks = true, done = true } }) do
    local node = { start = start, trail = {} }
    local w = replay(node); local sig = signature(w)
    if not seen[sig] then seen[sig] = true; queue[#queue + 1] = node; places[place(w)] = true end
  end
  local head = 1
  while queue[head] do
    local node = queue[head]; head = head + 1; n = n + 1
    if n > 4000 then error("more states than expected: the signature must be missing something") end
    -- A move that leads back to the same state leaves a world that's as good as a fresh one.
    local w, own = replay(node), nil
    own = signature(w)
    for _, e in ipairs(EVENTS) do
      if signature(w) ~= own then w = replay(node) end
      if e[2](w) then
        local from = place(w)
        local before = { star = w.s.stars[NEW], at = from, back = w.s.back }
        local trail = { "blocks " .. tostring(node.start.blocks) .. (node.start.done and ", finished" or "") }
        for _, x in ipairs(node.trail) do trail[#trail + 1] = x end
        trail[#trail + 1] = e[1]
        local ok, err = pcall(e[3], w)
        if not ok then error(tostring(err) .. "\n  after: " .. table.concat(trail, " > "), 0) end
        local sig = signature(w)
        check_rules(w, trail, before, e[1])
        local to = place(w)
        events[e[1]] = true; places[to] = true
        if from ~= to then
          exits[from] = true
          moves[from .. " --> " .. to .. ": " .. e[1]] = trail
        end
        if not seen[sig] then
          seen[sig] = true
          local longer = { start = node.start, trail = {} }
          for i, x in ipairs(node.trail) do longer.trail[i] = x end
          longer.trail[#longer.trail + 1] = e[1]
          queue[#queue + 1] = longer
        end
      end
    end
  end
  return { moves = moves, places = places, events = events, states = n, exits = exits }
end

t.describe("the blocks chapter, every state", function()
  local r
  t.it("keeps its rules wherever the learner, Rex or a crash takes it", function()
    r = walk()
    t.ok(r.states > 100, "walked " .. r.states)
    if os.getenv("STATECHART") then
      local out = {}; for m in pairs(r.moves) do out[#out + 1] = m end
      table.sort(out); print(r.states .. " states"); print(table.concat(out, "\n"))
    end
  end)
  t.it("reaches every place and uses every event, and none is a dead end", function()
    for _, p in ipairs({ "Before", "Gate", "GateVisit", "Intro", "Steps", "WithCard", "NoCard", "Questions", "After", "Finale", "Offer", "Menu", "Closed", "Crashed" }) do
      t.ok(r.places[p], "never reached " .. p); t.ok(r.exits[p], "no way out of " .. p)
    end
    for _, e in ipairs(EVENTS) do t.ok(r.events[e[1]], "never used " .. e[1]) end
  end)

  t.it("matches docs/blocks-statechart.md, move for move", function()
    local f = assert(io.open("docs/blocks-statechart.md", "rb")); local doc = f:read("*a"); f:close()
    local written = {}
    for from, to, when in doc:match("## Every move(.*)$"):gmatch("| (%u%a+) | (%u%a+) | ([^|]+) |") do
      for e in (when .. ","):gmatch("%s*(.-),") do written[from .. " --> " .. to .. ": " .. e] = true end
    end
    for m, trail in pairs(r.moves) do t.ok(written[m], "not in the chart: " .. m .. "\n  after: " .. table.concat(trail, " > ")) end
    for m in pairs(written) do t.ok(r.moves[m] or m == "From --> To: When", "in the chart, but it never happens: " .. m) end
    for m in doc:match("```mermaid(.-)```"):gmatch("(%u%a+ %-%-> [^\n]+)") do t.ok(r.moves[m], "in the diagram, but it never happens: " .. m) end
  end)
end)
