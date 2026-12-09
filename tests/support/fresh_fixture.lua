-- Run in a fresh `rex do` process (a connection that has attached to nothing yet).
package.path = rex.args.root .. "/?.lua;" .. package.path
local rexio = require("lib.rexio")
local s = { owned = { sessions = {}, windows = {}, blocks = {} } }
local stamp = rex.args.run or tostring(os.time())
local ids = rexio.ensure_sessions(s, { lab = "rex-tutor-test-lab-f" .. stamp })
local ok, err = pcall(rexio.make_fixture, s, ids.lab, { { name = "A", kind = "window", window_label = "Lab", label = "A" } })
pcall(rexio.close_owned, s, "session", ids.lab)
print(ok and "FIXTURE_OK" or ("FIXTURE_ERR " .. tostring(err)))
