-- Exports what the Rex Tutor page on vimninja.com shows, from the tutor itself, so the page can't drift from the
-- course: the tutor's version and chapters (part, title, minutes, step titles, question count) as course.json, the
-- changelog as changelog.json, and the first chapter's real tutor screens as panes-frames.json (the same walk as the
-- README's GIFs, tools/demo/frames.lua), up to the first question's answer, which is as far as the page plays.
-- Nothing touches your server. Usage: rex do tools/site/export.lua out=DIR (the site's src/content/rex-tutor)
local here = debug.getinfo(1, "S").source:gsub("^@", "")
local root = here:match("^(.*)/tools/site/[^/]*$") or "."
package.path = root .. "/?.lua;" .. package.path
rex.root = rex.root or root

local out = assert(rex.args.out, "out=DIR is required")
local index = require("chapters.index")
local driver = require("lib.driver")

local chapters = {}
for _, c in ipairs(index.load()) do
  local steps = {}
  for _, s in ipairs(c.steps or {}) do steps[#steps + 1] = { id = s.id, title = s.title } end
  -- a recap has no steps of its own: questions from its part, then one build from memory (its boss goal)
  if #steps == 0 and c.boss and c.boss.goal then steps[1] = { id = "build", title = c.boss.goal } end
  chapters[#chapters + 1] = {
    id = c.id, tier = c.tier, part = driver.TIER_NAMES[c.tier] or ("Part " .. c.tier), title = c.title,
    minutes = c.minutes, recap = c.tier_end ~= nil, steps = steps, questions = #(c.quiz or {}), requires = c.requires,
  }
end
-- the version the bundle ships as (tools/bundle.lua writes it into dist/rex-tutor.lua)
local bundle = assert(io.open(root .. "/dist/rex-tutor.lua", "rb"))
local version = assert(bundle:read("*a"):match('REX_TUTOR_VERSION = "([^"]+)"'), "no REX_TUTOR_VERSION in dist/rex-tutor.lua")
bundle:close()

rex.exec({ "mkdir", "-p", out })
local f = assert(io.open(out .. "/course.json", "wb"))
f:write(rex.json.encode({ version = version, chapters = chapters })); f:close()
print(#chapters .. " chapters → " .. out .. "/course.json")

local log = assert(io.open(root .. "/CHANGELOG.md", "rb"))
local versions = require("tools.site.changelog").parse(log:read("*a")); log:close()
local lf = assert(io.open(out .. "/changelog.json", "wb"))
lf:write(rex.json.encode(versions)); lf:close()
print(#versions .. " versions → " .. out .. "/changelog.json")

-- the first chapter's screens, through the README's own walk
local file = out .. "/panes-frames.json"
rex.args.chapter, rex.args.height, rex.args.file = "01-panes", 26, file
dofile(root .. "/tools/demo/frames.lua")

-- keep the walk up to the first question's feedback: the page plays no further
local r = assert(io.open(file, "rb"))
local doc = rex.json.decode(r:read("*a")); r:close()
local kept = {}
for _, fr in ipairs(doc.frames) do
  kept[#kept + 1] = fr
  if fr.tag == "feedback" then break end
end
doc.frames = kept
local w = assert(io.open(file, "wb"))
w:write(rex.json.encode(doc)); w:close()
print(#kept .. " frames kept → " .. file)
