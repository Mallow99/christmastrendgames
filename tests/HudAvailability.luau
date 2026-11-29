--!strict

local canOpenStore = require("../src/client/Controllers/UIController/StoreAvailability")

assert(canOpenStore(true, true, true, false), "store should open between orders after the unlock")
assert(canOpenStore(true, true, true, nil), "a loop without Rush should still allow its store")
assert(not canOpenStore(nil, true, true, false), "missing profile readiness should block store")
assert(not canOpenStore(false, true, true, false), "lost profile readiness should block store")
assert(not canOpenStore(true, false, true, false), "store must stay locked before the upgrade")
assert(not canOpenStore(true, true, nil, false), "missing loop allowance should block store")
assert(not canOpenStore(true, true, false, false), "store must stay closed during a live order")
assert(not canOpenStore(true, true, true, true), "Rush should override a stale allowance")
assert(not canOpenStore(true, "true", true, false), "unlock must be an explicit boolean")

print("HUD store availability passed")
