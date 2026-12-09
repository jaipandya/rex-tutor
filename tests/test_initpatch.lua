local t = require("tests.t")
local initpatch = require("lib.initpatch")

local USER = 'rex.bind("cmd+d", "pane.split")'

t.describe("initpatch", function()
  t.it("the block loads the plugin inside pcall between markers", function()
    t.ok(initpatch.BLOCK:find('pcall(dofile, os.getenv("HOME") .. "/.local/share/rex-tutor/plugin.lua")', 1, true))
    t.ok(initpatch.BLOCK:find("^%-%- >>> rex%-tutor"))
    t.ok(initpatch.BLOCK:find("%-%- <<< rex%-tutor <<<\n$"))
  end)

  t.it("adds the block to an empty config", function()
    local out, changed = initpatch.add("")
    t.eq(out, initpatch.BLOCK); t.eq(changed, true)
  end)

  t.it("puts the block on its own lines after a config with no trailing newline, and says so", function()
    local out = initpatch.add(USER)
    t.eq(out:sub(1, #USER + 1), USER .. "\n")
    t.ok(out:find("-- <<< rex-tutor (newline added) <<<\n", 1, true), out)
  end)

  t.it("adds the block only once", function()
    local once = initpatch.add(USER .. "\n")
    local twice, changed = initpatch.add(once)
    t.eq(twice, once); t.eq(changed, false)
    t.ok(initpatch.has(once)); t.ok(not initpatch.has(USER))
  end)

  t.it("removing gives back the original text exactly", function()
    for _, original in ipairs({ "", "a\n", "a", USER .. "\n-- my theme\nrex.set(\"x\", 1)\n" }) do
      t.eq(initpatch.remove(initpatch.add(original)), original, "round trip of " .. t.show(original))
    end
  end)

  t.it("leaves a config without the block alone", function()
    local out, changed = initpatch.remove(USER .. "\n")
    t.eq(out, USER .. "\n"); t.eq(changed, false)
  end)

  t.it("treats Lua pattern characters in the user's config as plain text", function()
    local weird = "local p = '%d+ (.-) [^x]*'\n"
    t.eq(initpatch.remove(initpatch.add(weird)), weird)
  end)

  t.it("can load the plugin from a custom absolute path (tests and custom installs)", function()
    local out = initpatch.add("", "/tmp/x y/plugin.lua")
    t.ok(out:find('pcall(dofile, "/tmp/x y/plugin.lua")', 1, true), out)
    t.eq(initpatch.remove(out), "")
  end)
end)

t.describe("initpatch after the learner edits", function()
  t.it("keeps lines the learner added after the block on their own line when uninstalling", function()
    local original = "-- my last line is a comment"
    local edited = initpatch.add(original) .. 'rex.bind("cmd+shift+8", "pane.split")\n'
    t.eq(initpatch.remove(edited), original .. '\nrex.bind("cmd+shift+8", "pane.split")\n')
  end)
end)

t.describe("initpatch across versions", function()
  local OLD = '-- >>> rex-tutor (added by Rex Tutor; remove this block or run "Rex Tutor: Uninstall") >>>\n' ..
    'pcall(dofile, os.getenv("HOME") .. "/.local/share/rex-tutor/plugin.lua")\n-- <<< rex-tutor <<<\n'
  local MINE = "-- my config\n"

  t.it("recognises a block written by an older version (any marker wording)", function()
    t.ok(initpatch.has(MINE .. OLD))
  end)

  t.it("removes every Rex Tutor block, old and new", function()
    t.eq(initpatch.remove(MINE .. OLD .. initpatch.BLOCK), MINE)
  end)

  t.it("ensure() leaves exactly one current block, replacing old or duplicate ones", function()
    local out, changed = initpatch.ensure(MINE .. OLD .. OLD)
    t.eq(out, MINE .. initpatch.BLOCK); t.eq(changed, true)
    local again, changed2 = initpatch.ensure(out)
    t.eq(again, out); t.eq(changed2, false)
  end)
end)

t.describe("initpatch: the old rex-quest block", function()
  local OLD = "-- >>> rex-quest (added by Tutor; remove this block or run \"Uninstall Tutor\") >>>\n" ..
    'pcall(dofile, os.getenv("HOME") .. "/.local/share/rex-quest/plugin.lua")\n' ..
    "-- <<< rex-quest <<<\n"
  local USER = 'rex.bind("cmd+d", "pane.split", { direction = "right" })\n'

  t.it("ensure replaces an old block with exactly one new one, keeping the user's lines", function()
    local out = initpatch.ensure(USER .. OLD)
    t.ok(out:find(USER, 1, true) == 1, "user's line first, unchanged")
    t.ok(not out:find("rex-quest", 1, true), "old block gone: " .. out)
    local _, n = out:gsub("%-%- >>> rex%-tutor", "")
    t.eq(n, 1)
  end)

  t.it("remove takes out old and new blocks alike", function()
    local both = initpatch.add(USER .. OLD)
    local out = initpatch.remove(both)
    t.eq(out, USER)
  end)
end)
