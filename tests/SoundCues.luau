--!strict
-- Sound cues from real loop snapshots: silent on join, wrap/bow/bell timed to the wrap animation, wrong
-- wraps, fixtures, earned unlocks staggered after the payout, the holiday sting, Rush start/end/Silver
-- Bow, and quiet automatic deliveries. Every cue named exists in Config/Sounds with a valid id and volume.

local Harness = require("./support/GiftShopHarness")
local SoundCues = require("../src/shared/GiftShop/SoundCues")
local Sounds = require("../src/shared/Config/Sounds")

local emitted: { [string]: boolean } = {}

local function names(cues: { SoundCues.Cue }): string
	local list = {}
	for _, cue in cues do
		table.insert(list, cue.Name)
		emitted[cue.Name] = true
	end
	return table.concat(list, ",")
end
local function delayOf(cues: { SoundCues.Cue }, name: string): number?
	for _, cue in cues do
		if cue.Name == name then
			return cue.Delay
		end
	end
	return nil
end

-- Runs an action and returns the cues for the change it caused.
local function watch(h: any): ((() -> ()) -> { SoundCues.Cue }, () -> ())
	local previous = h.View()
	local function step(action: () -> ()): { SoundCues.Cue }
		action()
		local current = h.View()
		local cues = SoundCues.Between(previous, current)
		for _, cue in cues do
			emitted[cue.Name] = true
		end
		previous = current
		return cues
	end
	local function resync()
		previous = h.View()
	end
	return step, resync
end

-- Config: every cue is silent or a real asset id, with a volume from 0 to 1
for name, cue in Sounds.Cues do
	assert(cue.Id >= 0 and cue.Id % 1 == 0, `{name}: Id must be 0 (silent) or an asset id`)
	assert(cue.Volume >= 0 and cue.Volume <= 1, `{name}: Volume must be 0 to 1`)
end
assert(Sounds.StaggerSeconds > 0, "StaggerSeconds must be positive")

-- Joining is silent
local h = Harness.new()
h.Join()
assert(#SoundCues.Between(nil, h.View()) == 0, "no cues on the first snapshot")

local step = watch(h)
local order = h.View().Order
local cues = step(function()
	h.Advance(1)
	h.Send("Wrap", { OrderId = order.Id, Paper = "PinePlaid", Ribbon = "RedBow" })
end)
assert(names(cues) == "Wrong", `wrong wrap, got {names(cues)}`)

cues = step(h.WrapCurrent)
assert(names(cues) == "Wrap,BowSnap,Register", `hand wrap, got {names(cues)}`)
local wrapSeconds = h.View().WrapSeconds
assert(delayOf(cues, "Wrap") == 0 and delayOf(cues, "BowSnap") == wrapSeconds, "bow snaps as the wrap ends")
assert(delayOf(cues, "Register") == wrapSeconds, "the bell rings as the Coins land")

step(h.WrapCurrent)
cues = step(function()
	h.Send("BuyFixture", "StockRack")
end)
assert(string.find(names(cues), "Fixture", 1, true) == 1, `Rack purchase, got {names(cues)}`)

-- Mastery on a third delivery earns a shelf piece: the Unlock waits for the payout cues
local unlockSeen = false
for _ = 1, 30 do
	cues = step(h.WrapCurrent)
	local unlockDelay = delayOf(cues, "Unlock")
	if unlockDelay then
		unlockSeen = true
		local landing = assert(delayOf(cues, "Register"), "an unlock from a wrap comes with its payout")
		assert(unlockDelay == landing + Sounds.StaggerSeconds, "Unlock is staggered after the bell")
		break
	end
end
assert(unlockSeen, "an earned unlock plays the Unlock cue")

-- Holiday delivery plays the sting
local holiday = Harness.new({ Holiday = true })
holiday.Join()
local hStep = watch(holiday)
hStep(holiday.PlayFirstSession)
local stung = false
for _ = 1, 6 do
	cues = hStep(holiday.WrapCurrent)
	if delayOf(cues, "HolidaySting") then
		stung = true
		assert(
			delayOf(cues, "HolidaySting") == holiday.View().WrapSeconds,
			"the sting plays as the wrap ends"
		)
		break
	end
end
assert(stung, "the Sleigh Parcel delivery plays the holiday sting")

-- Rush: start, timed handoffs, Silver Bow on six of six
local rush = Harness.new({ Flags = { Rush = true } })
rush.Join()
rush.PlayFirstSession()
local rStep = watch(rush)
cues = rStep(function()
	rush.Send("StartRush")
end)
assert(names(cues) == "RushStart", `Rush start, got {names(cues)}`)
cues = rStep(rush.RushWrap)
assert(delayOf(cues, "BowSnap") == rush.View().RushWrapSeconds, "Rush handoffs use the Rush wrap time")
local final = {}
for _ = 2, 6 do
	final = rStep(rush.RushWrap)
end
assert(
	delayOf(final, "SilverBow") ~= nil and delayOf(final, "RushEnd") == nil,
	"six of six plays the Silver Bow"
)
cues = rStep(function()
	rush.Send("StartRush")
	rush.RushWrap(false)
end)
cues = rStep(function()
	rush.Send("EndRush")
end)
assert(names(cues) == "RushEnd", `an early end plays RushEnd, got {names(cues)}`)

-- Automatic deliveries are quiet: one AutoPayout, no wrap, bow or bell
local auto = Harness.new()
auto.Join()
auto.PlayFirstSession()
for _ = 1, 10 do -- Auto-wrap takes basic rotation tickets only
	if auto.View().Order.Kind == "Rotation" then
		break
	end
	auto.WrapCurrent()
end
assert(auto.View().Order.Kind == "Rotation", "reached a rotation ticket")
auto.Passes.AutoWrap = true
auto.Run(1) -- the tick republishes for the new pass
auto.Send("SetAutoWrap", true)
local aStep = watch(auto)
local autoCues = {}
for _ = 1, 20 do
	autoCues = aStep(function()
		auto.Advance(1)
	end)
	if #autoCues > 0 then
		break
	end
end
local autoNames = names(autoCues)
assert(string.find(autoNames, "AutoPayout", 1, true) == 1, `Auto-wrap delivery, got {autoNames}`)
assert(delayOf(autoCues, "Wrap") == nil and delayOf(autoCues, "Register") == nil, "no hand-wrap cues")

for name in emitted do
	assert(Sounds.Cues[name] ~= nil, `cue {name} is missing from Config/Sounds`)
end
for name in Sounds.Cues do
	-- Delivery is specific to the walkable supplier truck and covered in ShopSoundCues.
	assert(name == "Delivery" or emitted[name], `cue {name} is never played (remove it or cover it here)`)
end

print(
	"Sound cues: silent join, wrap timing, wrong, fixture, staggered unlock, holiday sting, Rush, auto passed"
)
