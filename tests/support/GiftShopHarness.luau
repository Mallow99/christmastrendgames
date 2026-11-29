--!strict
-- Runs the real Gift Shop loop through the production Runtime with a fake profile store, world, analytics,
-- purchase service and a controllable clock. Used by the Gift Shop tests (not run on its own).

local Loop = require("../../src/server/Loops/GiftShop/Loop")
local Runtime = require("../../src/server/Services/LoopService/Runtime")

local Harness = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in value do
		copy[key] = deepCopy(entry)
	end
	return copy
end
Harness.DeepCopy = deepCopy

export type Options = {
	Flags: { [string]: boolean }?,
	Holiday: boolean?,
	Studio: boolean?,
}

function Harness.new(options: Options?)
	local opts = options or {}
	local flags = table.clone(require("../../src/shared/Config/FeatureFlags") :: any)
	for key, value in opts.Flags or {} do
		flags[key] = value
	end
	local shared = {
		Orders = require("../../src/shared/GiftShop/Orders"),
		Payout = require("../../src/shared/GiftShop/Payout"),
		Progress = require("../../src/shared/GiftShop/Progress"),
		Recipes = require("../../src/shared/Config/Recipes"),
		Materials = require("../../src/shared/Config/Materials"),
		Fixtures = require("../../src/shared/Config/Fixtures"),
		Funnel = require("../../src/shared/Config/Funnel"),
		Tuning = require("../../src/shared/Config/Tuning"),
		Rush = require("../../src/shared/GiftShop/Rush"),
		FeatureFlags = flags,
		Cosmetics = require("../../src/shared/GiftShop/Cosmetics"),
		CosmeticsConfig = require("../../src/shared/Config/Cosmetics"),
		Offers = require("../../src/shared/Config/Offers"),
		Stock = require("../../src/shared/GiftShop/Stock"),
		Store = require("../../src/shared/Config/Store"),
		Rating = require("../../src/shared/GiftShop/Rating"),
		Year = require("../../src/shared/GiftShop/Year"),
	}

	local h: { [string]: any } = {
		Shared = shared,
		Player = { Name = "Tester", UserId = 7 } :: any,
		Profiles = {} :: { [any]: { Data: Runtime.ProfileData } },
		Snapshots = {} :: { [any]: any },
		Steps = {} :: { [number]: number },
		Events = {} :: { [string]: number },
		EventValues = {} :: { [string]: number? }, -- the last value logged with each event
		Status = {} :: { [string]: any },
		Passes = {} :: { [string]: boolean },
		Scheduled = {} :: { { At: number, Run: () -> () } },
		Now = 1000,
		FixturesCleared = 0,
		Holiday = opts.Holiday == true, -- flip it to open or close the holiday window mid-session
		Decor = {} :: { [string]: boolean }, -- decor layers currently in the shop
		DecorChanges = 0,
	}

	local data: Runtime.DataService = {
		GetProfile = function(_, player)
			return h.Profiles[player]
		end,
		GetData = function(_, player)
			local profile = h.Profiles[player]
			return if profile then profile.Data else nil
		end,
		AddCoins = function(_, player, amount)
			h.Profiles[player].Data.Coins += amount
			return true, nil
		end,
		TrySpendCoins = function(_, player, amount)
			local profileData = h.Profiles[player].Data
			if profileData.Coins < amount then
				return false, "InsufficientCoins"
			end
			profileData.Coins -= amount
			return true, nil
		end,
		Update = function(_, player, edit)
			local profile = h.Profiles[player]
			local draft = deepCopy(profile.Data)
			local ok, reason = edit(draft)
			if ok then
				profile.Data = draft
			end
			return ok, reason
		end,
	}

	local definition = Loop.Create({
		Shared = shared,
		Analytics = {
			Step = function(_, _player, index)
				h.Steps[index] = (h.Steps[index] or 0) + 1
				return true
			end,
			Event = function(_, _player, name, value)
				h.Events[name] = (h.Events[name] or 0) + 1
				h.EventValues[name] = value
				return true
			end,
		},
		World = {
			Mount = function()
				return "Shop7"
			end,
			Unmount = function() end,
			ShowFixture = function() end,
			ClearFixtures = function()
				h.FixturesCleared += 1
			end,
			SetDecor = function(_player, layer, shown)
				h.Decor[layer] = shown
				h.DecorChanges += 1
			end,
			SetStatus = function(_player, values)
				for key, value in values do
					h.Status[key] = value
				end
			end,
		},
		IsHolidayOpen = function()
			return h.Holiday
		end,
		Now = function()
			return h.Now
		end,
		Schedule = function(seconds, callback)
			table.insert(h.Scheduled, { At = h.Now + seconds, Run = callback })
		end,
		IsStudio = function()
			return opts.Studio == true
		end,
	})

	local runtime = Runtime.new(definition, data, function(player, snapshot)
		h.Snapshots[player] = snapshot
	end, function()
		return h.Now
	end)
	runtime:Start({
		DataService = data,
		PurchaseService = {
			OwnsPass = function(_, _player, key)
				return h.Passes[key] == true, true
			end,
			ConsumeCharge = function(draft, key)
				local count = draft.Charges[key] or 0
				if count < 1 then
					return false
				end
				draft.Charges[key] = count - 1
				return true
			end,
		},
	})
	h.Runtime = runtime

	function h.Join(saved: Runtime.ProfileData?)
		h.Profiles[h.Player] = {
			Data = saved or { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} },
		}
		runtime:RefreshPlayer(h.Player)
	end
	function h.Leave(): Runtime.ProfileData
		local saved = deepCopy(h.Profiles[h.Player].Data)
		runtime:RemovePlayer(h.Player)
		return saved
	end
	-- Moves the clock forward and runs any scheduled callbacks that came due.
	function h.Advance(seconds: number)
		h.Now += seconds
		local due = {}
		for index = #h.Scheduled, 1, -1 do
			local item = h.Scheduled[index]
			if item.At <= h.Now then
				table.insert(due, item)
				table.remove(h.Scheduled, index)
			end
		end
		for _, item in due do
			item.Run()
		end
	end
	-- Lets time pass one second at a time so per-second timers run as they would live.
	function h.Run(seconds: number)
		for _ = 1, seconds do
			h.Advance(1)
		end
	end
	function h.Send(action: string, payload: unknown?)
		h.Advance(0.25) -- stays clear of the per-player request limit
		runtime:Receive(h.Player, action, payload)
	end
	function h.View(): any
		return assert(h.Snapshots[h.Player], "expected a snapshot")
	end
	function h.Coins(): number
		return h.Profiles[h.Player].Data.Coins
	end
	function h.Save(): any
		return h.Profiles[h.Player].Data.Loops.GiftShop
	end
	function h.WrapCurrent()
		h.Advance(1) -- a real player can't wrap again before the animation ends
		local order = assert(h.View().Order, "expected an order")
		local recipe = shared.Recipes.ByKey[order.Recipe]
		h.Send("Wrap", { OrderId = order.Id, Paper = recipe.Paper, Ribbon = recipe.Ribbon })
	end
	function h.RushWrap(correct: boolean?)
		h.Advance(1)
		local rush = assert(h.View().Rush, "expected an active Rush")
		local recipe = shared.Recipes.ByKey[rush.Recipe]
		local paper = if correct == false then "PinePlaid" else recipe.Paper
		if correct == false and paper == recipe.Paper then
			paper = "Cranberry"
		end
		h.Send("RushWrap", { Ticket = rush.Ticket, Paper = paper, Ribbon = recipe.Ribbon })
	end
	-- Plays the first session through the teddy: 20, 40, Rack, 25.
	function h.PlayFirstSession()
		h.WrapCurrent()
		h.WrapCurrent()
		h.Send("BuyFixture", "StockRack")
		h.WrapCurrent()
	end

	return h
end

return Harness
