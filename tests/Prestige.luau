--!strict

local Prestige = require("../src/server/Progression/Prestige")

local profile = {
	Coins = 300,
	Version = 1,
	Charges = { Voucher = 6 },
	Receipts = { PurchaseA = true },
	Loops = {
		Example = {
			PrestigeComplete = false,
			BaseEarned = 99,
			RunUpgrades = { Workshop = true } :: { [string]: boolean },
			Checkpoint = "Workshop" :: string?,
			TutorialComplete = true,
			Passes = { PassA = true },
			Cosmetics = { OriginalStyle = true } :: { [string]: boolean },
			Mastery = { RecipeA = 3 },
			History = { { Score = 75 } },
			PayoutBonus = 0,
			PackedData = buffer.fromstring("retained"),
		},
	},
}

type Profile = typeof(profile)
local starterUpgrades: { [string]: boolean } = {}
local config: Prestige.Config<Profile> = {
	CompletionPath = { "Loops", "Example", "PrestigeComplete" },
	Gate = function(data)
		local run = data.Loops.Example
		assert(run.Checkpoint == "Workshop", "the gate must only run before completion")
		assert(table.isfrozen(run), "the gate receives a read-only snapshot")
		local required = 100
		local progress: Prestige.Progress = { Earned = run.BaseEarned, Required = required }
		return {
			Eligible = run.RunUpgrades.Workshop == true and run.BaseEarned >= required,
			Progress = progress,
		}
	end,
	Reset = {
		{ Path = { "Coins" }, Value = 0 },
		{ Path = { "Loops", "Example", "RunUpgrades" }, Value = starterUpgrades },
		{ Path = { "Loops", "Example", "BaseEarned" }, Value = 0 },
		{ Path = { "Loops", "Example", "Checkpoint" } },
	},
	Keep = {
		{ "Loops", "Example", "Passes" },
		{ "Loops", "Example", "Cosmetics" },
		{ "Loops", "Example", "Mastery" },
		{ "Loops", "Example", "History" },
		{ "Loops", "Example", "TutorialComplete" },
		{ "Charges" },
		{ "Receipts" },
	},
	Rewards = {
		{ Path = { "Loops", "Example", "Cosmetics", "AwardStyle" }, Value = true },
		{ Path = { "Loops", "Example", "PayoutBonus" }, Value = 0.1 },
	},
}

local run = profile.Loops.Example
local locked = Prestige.Preview(profile, config)
assert(not locked.Eligible and not locked.Completed, "balance must not satisfy the earned gate")
assert(
	locked.Progress and locked.Progress.Earned == 99 and locked.Progress.Required == 100,
	"the locked preview must describe progress toward the gate"
)

run.BaseEarned = 100
run.RunUpgrades.Workshop = false
assert(not Prestige.Preview(profile, config).Eligible, "both gate requirements are needed")

run.RunUpgrades.Workshop = true
local preview = Prestige.Preview(profile, config)
assert(
	preview.Eligible and preview.Completion.Before == false and preview.Completion.After == true,
	"an eligible preview must describe the completion change"
)
assert(
	preview.Reset[1].Before == 300 and preview.Reset[1].After == 0,
	"preview must show the exact balance reset"
)
assert(
	(preview.Reset[2].Before :: { [string]: boolean }).Workshop and next(preview.Reset[2].After :: {}) == nil,
	"preview must show which run upgrades are being removed"
)
assert(
	preview.Reset[3].Before == 100 and preview.Reset[3].After == 0,
	"preview must show the earned counter reset"
)
assert(
	preview.Reset[4].Before == "Workshop" and preview.Reset[4].After == nil,
	"preview must show cleared fields"
)
assert(
	(preview.Keep[2].Before :: { [string]: boolean }).OriginalStyle
		and (preview.Keep[2].After :: { [string]: boolean }).AwardStyle,
	"preview must show existing and awarded styles"
)
assert((preview.Keep[6].After :: { Voucher: number }).Voucher == 6, "preview must show retained charges")
assert(
	preview.Rewards[1].Before == nil
		and preview.Rewards[1].After == true
		and preview.Rewards[2].Before == 0
		and preview.Rewards[2].After == 0.1,
	"preview must show the exact rewards"
)
assert(table.isfrozen(preview.Reset[2].Before :: {}), "nested preview tables must be frozen")
assert(
	profile.Coins == 300 and run.RunUpgrades.Workshop and not run.PrestigeComplete,
	"preview must be read-only"
)

local function assertRejected(expected: Prestige.Preview?, reason: string)
	local success, rejection = Prestige.Confirm(profile, config, expected)
	assert(not success and rejection == reason, `expected rejection reason {reason}`)
	assert(
		profile.Loops.Example == run and not run.PrestigeComplete and not run.Cosmetics.AwardStyle,
		"a rejected confirm must leave the profile intact"
	)
end

assertRejected(nil, "PreviewChanged")
assertRejected(locked, "PreviewChanged")
run.BaseEarned = 99
assertRejected(preview, "Ineligible")
assert(run.BaseEarned == 99, "an ineligible confirm must preserve the current counter")
run.BaseEarned = 100
profile.Coins = 325
assertRejected(preview, "PreviewChanged")
assert(
	profile.Coins == 325 and preview.Reset[1].Before == 300,
	"profile and preview balances must be independent"
)
profile.Coins = 300
profile.Charges.Voucher = 7
assertRejected(preview, "PreviewChanged")
assert(
	profile.Charges.Voucher == 7 and (preview.Keep[6].Before :: { Voucher: number }).Voucher == 6,
	"profile and preview charges must be independent"
)
profile.Charges.Voucher = 6
run.History[1].Score = 80
assertRejected(preview, "PreviewChanged")
run.History[1].Score = 75

local conflicting = table.clone(config)
conflicting.Reset = { { Path = { "Charges", "Voucher" }, Value = 0 } }
assert(
	not pcall(Prestige.Confirm, profile, conflicting, preview),
	"configuration cannot reset retained charges"
)
assert(
	profile.Charges.Voucher == 6 and not run.PrestigeComplete,
	"invalid configuration must leave data intact"
)

-- Unlisted fields can change independently and survive a matching confirm.
profile.Version = 2
local success, reason = Prestige.Confirm(profile, config, preview)
assert(success and reason == nil, "the current eligible preview must confirm")
local newRun = profile.Loops.Example
assert(
	profile.Coins == preview.Reset[1].After and newRun.BaseEarned == preview.Reset[3].After,
	"actual currency and progress resets must match the preview"
)
assert(
	next(newRun.RunUpgrades) == nil
		and newRun.Checkpoint == nil
		and newRun.TutorialComplete
		and newRun.PrestigeComplete,
	"completion must reset upgrades and the checkpoint and preserve tutorial completion"
)
assert(
	newRun.PayoutBonus == preview.Rewards[2].After and newRun.Cosmetics.AwardStyle,
	"the confirmed rewards must match the preview"
)
assert(
	newRun.Passes.PassA and newRun.Cosmetics.OriginalStyle and profile.Charges.Voucher == 6,
	"prestige must retain entitlements and unused charges"
)
assert(
	newRun.Mastery.RecipeA == 3 and newRun.History[1].Score == 75 and profile.Receipts.PurchaseA,
	"prestige must retain mastery, history and receipts"
)
assert(
	profile.Version == 2 and buffer.tostring(newRun.PackedData) == "retained",
	"prestige must retain current values of unlisted fields"
)

run.History[1].Score = 85
buffer.writeu8(run.PackedData, 0, 0)
starterUpgrades.Workshop = true
assert(
	newRun.History[1].Score == 75 and not newRun.RunUpgrades.Workshop,
	"confirmed tables must be detached from the source and config"
)
assert(buffer.tostring(newRun.PackedData) == "retained", "confirmed buffers must be detached from the source")
local completed = Prestige.Preview(profile, config)
assert(
	not completed.Eligible and completed.Completed and #completed.Reset == 0,
	"completed prestige is unavailable"
)
profile.Coins = 45
local duplicate, duplicateReason = Prestige.Confirm(profile, config, preview)
assert(not duplicate and duplicateReason == "AlreadyCompleted", "prestige can only confirm once")
assert(profile.Coins == 45 and profile.Loops.Example == newRun, "a duplicate confirm must leave data intact")

print("Prestige gate, exact preview, stale confirmation, retention and one-time completion passed")
