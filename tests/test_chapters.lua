local t = require("tests.t")
local fake = require("tests.fake_rex")
local quiz = require("lib.quiz")
local layout = require("lib.layout")
local store_mod = require("lib.store")
local golden = require("tests.golden")
local chapters = require("chapters.index").load()

local FORMATS = { recall = true, choice = true, predict = true, fix = true, diagram = true, ["do"] = true }

t.describe("chapters: schema", function()
  local quiz_ids = {}
  for _, ch in ipairs(chapters) do
    t.it(ch.id .. " has the chapter fields", function()
      t.ok(ch.id and ch.title and ch.tier and ch.intro and ch.steps and ch.quiz, "fields")
      t.ok(#ch.intro >= 1, "intro text")
    end)

    t.it(ch.id .. " steps are complete", function()
      local tasks, pages = 0, 0
      for _, st in ipairs(ch.steps) do
        if st.read then
          -- A reading page: a title and a few short paragraphs, no task.
          pages = pages + 1
          t.ok(st.id and st.title and st.body and #st.body >= 1 and #st.body <= 3, st.id .. ": title and 1–3 paragraphs")
          t.ok(not st.pass and not st.app, st.id .. ": a reading page has no task")
        else
          tasks = tasks + 1
          t.ok(st.id and st.title and st.why and st.hint, st.id .. ": id/title/why/hint")
          t.ok(st.pass or st.self_report, st.id .. ": pass or self_report")
          t.ok(st.app or st.cli or st.faded, st.id .. ": shows the app way, the CLI way, or is a challenge")
        end
      end
      t.ok(tasks <= 8, "≤ 8 tasks (≤ 6 new ideas plus a challenge)")
      t.ok(pages <= 2, "at most two reading pages: the tutor is mostly doing")
    end)

    t.it(ch.id .. " quiz items are well formed and use at least 3 formats", function()
      local formats = {}
      t.ok(#ch.quiz >= 4, "at least 4 items")
      for _, q in ipairs(ch.quiz) do
        t.ok(not quiz_ids[q.id], "unique id " .. q.id); quiz_ids[q.id] = true
        t.eq(q.chapter, ch.id, q.id .. " chapter")
        t.ok(FORMATS[q.format], q.id .. " format"); formats[q.format] = true
        t.ok(q.prompt and q.why, q.id .. " prompt and why")
        if q.format == "do" then
          t.ok(q.measure and require("lib.check").measure({ view = { windows = {} } }, q.measure) == 0, q.id .. " measures something")
        end
        if q.format == "recall" or q.format == "do" then
          t.ok(q.answer and q.choices and #q.choices == 4, q.id .. " needs an answer and 4 fallback choices")
          local f = quiz.fallback(q); t.eq(#f.choices, 4, q.id .. " answer is among its choices")
          if q.answer:find("[⌘⇧⌥⌃]") then t.ok(quiz.normalize_keys(q.answer), q.id .. " answer normalises") end
        else
          t.ok(q.choices and q.correct and q.choices[q.correct], q.id .. " correct choice exists")
        end
      end
      local n = 0; for _ in pairs(formats) do n = n + 1 end
      t.ok(n >= 3, "formats used: " .. n)
    end)
  end
end)

t.describe("chapters: golden path (no step can tick early; every step can be done)", function()
  for _, ch in ipairs(chapters) do
    t.it(ch.id, function()
      local f = fake.new(); local s = store_mod.default()
      local ids = f.ensure_sessions(s)
      -- Practice panes appear as in the real flow: those without `at` first, the rest when their step starts.
      local function specs(at) local out = {}; for _, x in ipairs(ch.fixture or {}) do if x.at == at then out[#out + 1] = x end end; return out end
      local fx = f.make_fixture(s, ids.lab, specs(nil))
      local g = golden[ch.id] or {}
      local closed = {}
      local function ctx(extra)
        local c = { view = f.view(ids.lab), lab = fx, output = "",
          cards = function() return f.cards(s) end,
          signals = { wider = 0, narrower = 0, font_bigger = 0, font_smaller = 0 },
          sessions = function() return f.list_sessions() end,
          own_session = function(role, id) f.own_session(s, role, id) end,
          owned_session = function(role) return s.owned.sessions[role] end,
          other_session = function() return nil end }
        for k, v in pairs(extra or {}) do c[k] = v end
        return c
      end
      for _, st in ipairs(ch.steps) do
        for k, v in pairs(f.make_fixture(s, ids.lab, specs(st.id))) do fx[k] = v end
        local c0 = ctx()
        if st.on_arm then st.on_arm(c0) end
        if not st.self_report and not st.read then
          t.eq(st.pass(c0), false, st.id .. " must not already be true when armed")
          local act = g[st.id]
          t.ok(act, st.id .. " needs a golden action in tests/golden.lua")
          local extra = act(f, ids.lab, fx)
          t.eq(st.pass(ctx(extra)), true, st.id .. " passes after its golden action")
          for _, name in ipairs(st.closes or {}) do closed[name] = true end
          for name, bid in pairs(fx) do
            local present = false
            for _, w in ipairs(f.view(ids.lab).windows) do
              for _, l in ipairs(w.layers) do for _, b in ipairs(l.blocks) do if b.block_id == bid then present = true end end end
            end
            t.ok(present or closed[name], st.id .. " closed fixture " .. name .. " without declaring closes")
          end
        end
      end
      if ch.boss then
        -- The boss happens in a new tab the learner opens (⌘T): only tabs made after it starts count.
        local known = {}
        for _, w in ipairs(f.view(ids.lab).windows) do known[w.window_id] = true end
        local accepted = type(ch.boss.skeleton) == "table" and ch.boss.skeleton or { ch.boss.skeleton }
        local function boss_ok()
          for _, w in ipairs(f.view(ids.lab).windows) do
            if not known[w.window_id] then
              for _, want in ipairs(accepted) do if layout.skeleton(w) == want then return true end end
            end
          end
          return false
        end
        t.eq(boss_ok(), false, "boss not already solved")
        t.ok(g.boss, "boss needs a golden action")
        local _, first = f.act_new_window(ids.lab, "boss", "x")
        g.boss(f, ids.lab, { BOSS = first })
        t.ok(boss_ok(), "boss solvable")
      end
    end)
  end
end)

t.describe("chapters: every real screen fits in 48 columns", function()
  local render = require("lib.render")
  local head = { rank = "Hatchling", xp = 999, next_at = 1400, chapter_title = "Palette & polish", chapter_n = 3, steps_done = 3, steps_total = 8 }
  local function fits(model, what)
    for k, v in pairs(head) do if model[k] == nil then model[k] = v end end
    local s = render.strip(render.screen(model, 48))
    for line in (s .. "\n"):gmatch("(.-)\n") do
      t.ok(render.width(line) <= 48, what .. ": " .. render.width(line) .. " cols: " .. line)
    end
  end
  for _, ch in ipairs(chapters) do
    t.it(ch.id, function()
      fits({ mode = "intro", title = ch.title, minutes = ch.minutes, lines = ch.intro, diagram = ch.diagram }, ch.id .. " intro")
      for _, st in ipairs(ch.steps) do
        fits({ mode = "step", step = st, hint = st.hint, message = "✔ Something done  +20 XP · via app\n🏆 Shortcut Ninja" }, st.id)
      end
      for _, q in ipairs(ch.quiz) do
        fits({ mode = "quiz", phase = "answer", item = q, n = 1, total = #ch.quiz, typed = "shift cmd enter" }, q.id)
        if q.format == "recall" or q.format == "do" then
          fits({ mode = "quiz", phase = "answer", item = require("lib.quiz").fallback(q), n = 1, total = 1 }, q.id .. " fallback")
        end
        fits({ mode = "feedback", correct = false, answer = q.answer or q.choices[q.correct], why = q.why }, q.id .. " feedback")
      end
      if ch.boss then fits({ mode = "boss", goal = ch.boss.goal, diagram = ch.boss.diagram, elapsed = 59, target = ch.boss.target_seconds }, "boss") end
    end)
  end
end)

t.describe("chapters: steps measure change since they started (replays and extra panes)", function()
  local function chapter(id) for _, ch in ipairs(chapters) do if ch.id == id then return ch end end end
  local function step(ch, id) for _, st in ipairs(ch.steps) do if st.id == id then return st end end end
  local function world(ch)
    local f = fake.new(); local s = store_mod.default(); local ids = f.ensure_sessions(s)
    local fx = f.make_fixture(s, ids.lab, ch.fixture or {})
    return f, ids.lab, fx, function() return { view = f.view(ids.lab), lab = fx } end
  end

  t.it("Ch1 challenge passes from 5 panes up when you arrive with 4 already", function()
    local ch = chapter("01-panes"); local st = step(ch, "challenge")
    local f, lab, fx, ctx = world(ch)
    for _ = 1, 3 do f.act_split(lab, fx.A, "right", "x") end
    st.on_arm(ctx()); t.eq(st.pass(ctx()), false)
    f.act_split(lab, fx.A, "below", "x"); t.eq(st.pass(ctx()), true)
  end)

  t.it("Ch1 'Bring the pane back' ticks when the closed pane returns, not for a new split", function()
    local ch = chapter("01-panes"); local close, undo = step(ch, "close"), step(ch, "undo_close")
    local f, lab, fx, ctx = world(ch)
    local B = f.act_split(lab, fx.A, "right", "B")
    close.on_arm(ctx()); f.act_close(lab, B); t.eq(close.pass(ctx()), true)
    undo.on_arm(ctx()); t.eq(undo.pass(ctx()), false)
    f.act_split(lab, fx.A, "right", "new"); t.eq(undo.pass(ctx()), false, "a new split isn't Undo Close")
    f.act_undo_close(lab); t.eq(undo.pass(ctx()), true)
    t.ok(undo.also_confirm, "⏎ still works if Undo Close makes a new pane")
  end)


  t.it("Introduction split passes for a new side-by-side split, even if the tab already has two panes", function()
    local ch = chapter("express"); local st = step(ch, "split")
    local f, lab, fx, ctx = world(ch)
    local home = f.view(lab).windows[1].focused_block_id
    f.act_split(lab, home, "right", "x")
    st.on_arm(ctx()); t.eq(st.pass(ctx()), false)
    f.act_split(lab, home, "below", "x"); t.eq(st.pass(ctx()), false, "a downward split isn't this step")
    f.act_split(lab, home, "right", "x"); t.eq(st.pass(ctx()), true)
  end)

  t.it("Ch1 split right needs a side-by-side split, not a downward one", function()
    local ch = chapter("01-panes"); local st = step(ch, "split_right")
    local f, lab, fx, ctx = world(ch)
    if st.on_arm then st.on_arm(ctx()) end
    f.act_split(lab, fx.A, "below", "x"); t.eq(st.pass(ctx()), false)
    f.act_split(lab, fx.A, "right", "x"); t.eq(st.pass(ctx()), true)
  end)

  t.it("Ch2 rename and Logs challenge pass for new ones even if Notes/Logs tabs exist already", function()
    local ch = chapter("02-tabs"); local f, lab, fx, ctx = world(ch)
    local wid = f.act_new_window(lab, "Notes", "shell")
    local wid2, b = f.act_new_window(lab, "Logs", "shell"); f.act_split(lab, b, "right", "x")
    local rename, logs = step(ch, "rename"), step(ch, "challenge")
    if rename.on_arm then rename.on_arm(ctx()) end
    t.eq(rename.pass(ctx()), false)
    local tw = f.act_new_window(lab, "x", "shell"); f.act_rename_window(lab, tw, "Notes")
    t.eq(rename.pass(ctx()), true)
    if logs.on_arm then logs.on_arm(ctx()) end
    t.eq(logs.pass(ctx()), false)
    local lw, lb = f.act_new_window(lab, "Logs", "shell"); f.act_split(lab, lb, "below", "x")
    t.eq(logs.pass(ctx()), true)
  end)
end)

t.describe("course order", function()
  t.it("starts with a short introduction, with no choices before the chapters", function()
    local first = chapters[1]
    t.eq(first.id, "express"); t.eq(first.title, "Introduction"); t.ok(first.minutes <= 10, "about 10 minutes")
    t.eq(first.then_map, nil, "no map or choice after it")
    t.eq(require("lib.store").default().chapter, "express")
    for _, ch in ipairs(chapters) do t.ok(ch.id ~= "00-hatch", "Hatch is retired") end
  end)
end)

t.describe("the introduction's session step", function()
  local function sessions_step() for _, st in ipairs(chapters[1].steps) do if st.id == "sessions" then return st end end end
  t.it("names one of the learner's own sessions", function()
    local st = sessions_step()
    st.on_arm({ other_session = function() return "paperplane" end })
    t.ok(st.title:find("paperplane", 1, true), st.title)
    t.ok(st.app:find("type paperplane", 1, true), st.app)
    t.eq(st.done_text, "Back in Tutor? Press ⏎.")
  end)
  t.it("with no other session, asks only for a look at the list", function()
    local st = sessions_step()
    st.on_arm({ other_session = function() return nil end })
    t.eq(st.title, "Look at your sessions")
  end)
end)

-- A question only tests what a step taught in words: each names that step (`taught`, as
-- "step" in its own chapter or "chapter:step" in an earlier one).
t.describe("chapters: every question was taught first", function()
  local order, steps = {}, {}
  for i, ch in ipairs(chapters) do
    order[ch.id] = i
    steps[ch.id] = {}
    for _, st in ipairs(ch.steps) do steps[ch.id][st.id] = true end
  end
  for _, ch in ipairs(chapters) do
    do
      t.it(ch.id .. " questions each name the step that taught them", function()
        for _, q in ipairs(ch.quiz) do
          local taught = q.taught
          t.ok(taught, q.id .. ": which step taught this? (taught = ...)")
          if taught then
            for ref in taught:gmatch("[^,%s]+") do
              local cid, sid = ref:match("^(.-):(.+)$")
              if not cid then cid, sid = ch.id, ref end
              t.ok(order[cid] and order[cid] <= order[ch.id], q.id .. ": " .. cid .. " comes before it")
              t.ok(steps[cid] and steps[cid][sid], q.id .. ": no step " .. ref)
            end
          end
        end
      end)
    end
  end
end)
