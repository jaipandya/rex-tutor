-- Live: the real tutor on "Your first script". Typing into the Tutor's own Home pane must tick
-- the output-watching step; the layout script the tutor writes must build a Dev tab; the tutor
-- must stay in the tab it was in when a rex command makes a tab.
local t = require("tests.t")
local store = require("lib.store")
local rexio = require("lib.rexio")
local layout = require("lib.layout")

local function run(argv) local r = rex.exec(argv); return (r.stdout or "") .. (r.stderr or ""), r.code end
local function wait_for(fn, secs) for _ = 1, (secs or 10) * 10 do local v = fn(); if v then return v end; rex.sleep(0.1) end end

t.describe("script chapter (live)", function()
  local ts = rex.test_run
  local dir = (rex.exec({ "mktemp", "-d" }).stdout:gsub("%s+$", ""))
  local label = "rex-tutor-script-lab-" .. ts
  local args = { "rex", "do", rex.root .. "/rex-tutor.lua", "state=" .. dir, "chapters=tests.chapter_script_only", "lab_label=" .. label, "reload=false", "helper=false" }
  local s, lab, home
  local function screen() local f = io.open(dir .. "/screen", "rb"); if not f then return "" end; local d = f:read("*a"); f:close(); return (d:gsub("\27%[[%d;?]*[%a]", ""):gsub("\194\160", " "):gsub("\226\128\137", "")) end
  local function key(k) local f = io.open(dir .. "/keys", "ab"); f:write(k); f:close() end
  local function type_in(text) run({ "rex", "send", "-s", lab, "-b", home, text }); run({ "rex", "send-key", "-s", lab, "-b", home, "enter" }) end

  t.it("starts, and writes layout.lua into its folder", function()
    local out, code = run(args); t.eq(code, 0, out)
    t.ok(wait_for(function() s = store.load(dir .. "/progress.json"); return s.viewer and s.viewer.block end), "viewer up")
    lab = s.owned.sessions.lab
    for _, w in ipairs(rexio.view(lab).windows) do if w.label == "Home" then for id in pairs(layout.rects(w)) do home = id end end end
    t.ok(home, "a Home pane")
    t.ok(io.open(dir .. "/layout.lua", "r"), "layout.lua written")
  end)

  t.it("a one-liner typed in the Home pane ticks the step", function()
    t.ok(wait_for(function() return screen():find("Start", 1, true) end), "intro shown")
    key("\n")
    t.ok(wait_for(function() return screen():find("Run a one-line script", 1, true) end), "step 1:\n" .. screen())
    rex.sleep(1.5) -- the first poll notes where the output stands
    type_in("rex do -e 'return 6*7'")
    t.ok(wait_for(function() return screen():find("Run a script that builds a tab", 1, true) end, 12), "ticked:\n" .. screen())
  end)

  t.it("the layout script builds a Dev tab, ticks the step, and the tutor stays put", function()
    s = store.load(dir .. "/progress.json") -- ⏎ reopened the tutor's window: read it again
    local w = layout.find_block(rexio.view(lab), s.viewer.block)
    local before = w and w.window_id
    t.ok(before, "the tutor's tab")
    type_in("rex do " .. dir .. "/layout.lua")
    t.ok(wait_for(function() return screen():find("Run it again, naming the tab Work", 1, true) end, 12), "ticked:\n" .. screen())
    local dev
    for _, x in ipairs(rexio.view(lab).windows) do if x.label == "Dev" then dev = x end end
    t.ok(dev, "a Dev tab"); t.eq(layout.skeleton(dev), "H(x,V(x,x))")
    -- rex run makes its tab the server's active tab; the app doesn't follow, and nor should the tutor.
    local tabs = #rexio.view(lab).windows
    type_in("rex run --keep-open -- true")
    t.ok(wait_for(function() return #rexio.view(lab).windows > tabs end), "rex run made a tab")
    rex.sleep(2)
    s = store.load(dir .. "/progress.json")
    local w2 = layout.find_block(rexio.view(lab), s.viewer.block)
    t.eq(w2 and w2.window_id, before, "the tutor stayed in its tab")
  end)

  t.it("reset removes progress and its session", function()
    local out = run({ args[1], args[2], args[3], args[4], args[5], args[6], args[7], "reset=true", "yes=true" })
    t.ok(out:find("Reset", 1, true), out)
    t.ok(wait_for(function() return not run({ "rex", "ls" }):find(label, 1, true) end), "gone")
  end)
end)
