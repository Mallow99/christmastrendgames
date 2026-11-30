--!strict
-- Co-op (docs/BIBLE.md: two players, one shop, one run; shared Bucks, rating and loan; both earn Legacy) through
-- the production Runtime with a fake world for three players: a Partner run opens the door; a friend joins and
-- their own shop is put away; the partner carries, grabs rolls and wraps with their own hands; sales and orders
-- use the owner's Bucks; outsiders can't use the shop; leaving by the door or by quitting returns the partner's
-- hands to the shop's stock and gives them their shop back; the owner leaving sends the partner home; and a
-- bankruptcy gives both players Legacy.

local ProfileSchema = require("../src/server/Data/ProfileSchema")
local Loop = require("../src/server/Loops/Shop/Loop")
local Runtime = require("../src/server/Services/LoopService/Runtime")
local Shop = require("../src/shared/Config/Shop")
local Store = require("../src/shared/Config/Store")
local Orders = require("../src/shared/Shop/Orders")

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

local host = { Name = "Host", DisplayName = "Holly", UserId = 1 } :: any
local friend = { Name = "Friend", DisplayName = "Ivy", UserId = 2 } :: any
local stranger = { Name = "Stranger", DisplayName = "Nick", UserId = 3 } :: any

local now = 0
local profiles: { [any]: any } = {}
local snapshots: { [any]: any } = {}
local handlers: { [any]: (string, any, any) -> () } = {}
local mounted: { [any]: boolean } = {}
local mounts: { [any]: number } = {}
local carrying: { [any]: any } = {}
local tools: { [any]: { [number]: any } } = {}
local notices: { [any]: { string } } = {}
local partnerDoor: { [any]: boolean } = {}
local partners: { [any]: any } = {}
local counter: { [any]: any } = {}
local counters: { [any]: { [number]: any } } = {}
local scheduled: { { At: number, Run: () -> () } } = {}

local function toolsOf(who: any): { [number]: any }
	tools[who] = tools[who] or {}
	return tools[who]
end
local function last(who: any): string
	local list = notices[who] or {}
	return list[#list] or ""
end

local world: Loop.World = {
	Mount = function(who)
		mounted[who] = true
		mounts[who] = (mounts[who] or 0) + 1
		return `Plot{who.UserId}`
	end,
	Unmount = function(who)
		mounted[who] = nil
		handlers[who] = nil
	end,
	Bind = function(who, fn)
		handlers[who] = fn
	end,
	ShowShelf = function() end,
	ShowBackroom = function() end,
	ShowCarry = function(owner, crate, actor)
		carrying[actor or owner] = if crate then table.clone(crate) else nil
	end,
	GiveRoll = function(owner, id, roll, actor)
		toolsOf(actor or owner)[id] = table.clone(roll)
	end,
	UpdateRoll = function(owner, id, uses, actor)
		local held = toolsOf(actor or owner)
		if uses < 1 then
			held[id] = nil
		elseif held[id] then
			held[id].Uses = uses
		end
	end,
	Notify = function(who, text)
		notices[who] = notices[who] or {}
		table.insert(notices[who], text)
	end,
	ShowCustomer = function() end,
	RemoveCustomer = function() end,
	SetPatience = function() end,
	ShowCounter = function(owner, view, spot)
		local slot = spot or 1
		counters[owner] = counters[owner] or {}
		counters[owner][slot] = view
		if slot == 1 then
			counter[owner] = view
		end
	end,
	Wrong = function() end,
	Paid = function() end,
	ShowRating = function() end,
	Hint = function() end,
	ShowDock = function() end,
	OpenComputer = function() end,
	SetPartnerDoor = function(owner, open)
		partnerDoor[owner] = open
	end,
	AddPartner = function(owner, partner)
		partners[owner] = partner
	end,
	RemovePartner = function(owner)
		partners[owner] = nil
	end,
	ShowStaff = function() end,
	ShowHoliday = function() end,
	SetStatus = function() end,
}

local data: Runtime.DataService = {
	GetProfile = function(_, who)
		return profiles[who]
	end,
	GetData = function(_, who)
		local profile = profiles[who]
		return if profile then profile.Data else nil
	end,
	AddCoins = function(_, who, amount)
		profiles[who].Data.Coins += amount
		return true, nil
	end,
	TrySpendCoins = function(_, who, amount)
		local d = profiles[who].Data
		if d.Coins < amount then
			return false, "InsufficientCoins"
		end
		d.Coins -= amount
		return true, nil
	end,
	Update = function(_, who, edit)
		local profile = profiles[who]
		local draft = assert(ProfileSchema.Copy(profile.Data), "the profile must stay saveable") :: any
		local ok, reason = edit(draft)
		if ok then
			profile.Data = draft
		end
		return ok, reason
	end,
}

local definition = Loop.Create({
	Shared = {
		Floor = require("../src/shared/Shop/Floor"),
		Stock = require("../src/shared/GiftShop/Stock"),
		Store = Store,
		Shop = Shop,
		Save = require("../src/shared/Shop/Save"),
		Recipes = require("../src/shared/Config/Recipes"),
		Materials = require("../src/shared/Config/Materials"),
		Customers = require("../src/shared/Shop/Customers"),
		Rating = require("../src/shared/GiftShop/Rating"),
		Orders = Orders,
		Staff = require("../src/shared/Shop/Staff"),
		Run = require("../src/shared/Shop/Run"),
		Lines = require("../src/shared/Shop/Lines"),
		Year = require("../src/shared/GiftShop/Year"),
	},
	World = world,
	Analytics = {
		Event = function()
			return true
		end,
		Step = function()
			return true
		end,
	},
	Now = function()
		return now
	end,
	Holiday = {
		Now = function()
			return 1000 + now
		end,
		IsOpen = function()
			return false
		end,
		EndsAt = 2000,
		PreviewDecor = false,
		StudioPreviewSeconds = 600,
	},
	Schedule = function(seconds, callback)
		table.insert(scheduled, { At = now + seconds, Run = callback })
	end,
	Random = function()
		return 0.1
	end,
	IsStudio = function()
		return true
	end,
})
local runtime = Runtime.new(definition, data, function(who, snap)
	snapshots[who] = snap
end, function()
	return now
end)
runtime:Start({ DataService = data })

local function join(who: any, saved: any?)
	profiles[who] = { Data = saved or { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} } }
	runtime:RefreshPlayer(who)
end
local function leave(who: any): any
	local saved = deepCopy(profiles[who].Data)
	runtime:RemovePlayer(who)
	return saved
end
local function run(seconds: number)
	local target = now + seconds
	while true do
		local soonest: number? = nil
		for index, item in scheduled do
			if item.At <= target and (soonest == nil or item.At < scheduled[soonest].At) then
				soonest = index
			end
		end
		if not soonest then
			break
		end
		local item = table.remove(scheduled, soonest) :: any
		now = math.max(now, item.At)
		item.Run()
	end
	now = target
end
local function shopSave(who: any): any
	return profiles[who].Data.Loops.Shop
end
local function coins(who: any): number
	return profiles[who].Data.Coins
end
-- Presses a prompt in `owner`'s shop as `actor`.
local function press(owner: any, actor: any, action: string, payload: any?)
	local fn = assert(handlers[owner], "the owner's shop is bound")
	fn(action, payload, actor)
end
local function idOf(who: any, material: string): number
	for id, roll in toolsOf(who) do
		if roll.Material == material then
			return id
		end
	end
	error(`{who.Name} holds no {material}`)
end

-- Everyone opens their own shop
join(host)
join(friend)
join(stranger)
assert(mounted[host] and mounted[friend] and mounted[stranger], "three shops on the street")
runtime:Receive(host, "StartRun", { Mode = "Partner" })
assert(snapshots[host].Run.Mode == "Partner" and partnerDoor[host] == true, "a Partner run opens the door")
runtime:Receive(stranger, "StartRun", { Mode = "Solo" })
assert(partnerDoor[stranger] == false, "a Solo run doesn't")

-- The friend joins: their own shop is put away
runtime:Receive(friend, "StartRun", { Mode = "Solo" })
press(friend, friend, "TakeCrate", "CookieTin")
assert(carrying[friend], "setup: the friend holds a crate in their own shop")
local friendCookies = shopSave(friend).Stock.CookieTin.Backroom + carrying[friend].Units
press(host, friend, "JoinAsPartner")
assert(partners[host] == friend and not mounted[friend], "the friend is the partner; their shop is put away")
assert(
	carrying[friend] == nil and shopSave(friend).Stock.CookieTin.Backroom == friendCookies,
	"their crate went home"
)
assert(partnerDoor[host] == false, "the door closes: one partner")
assert(last(host):find("Ivy is helping"), "the owner hears")
assert(
	snapshots[friend].Helping == "Holly" and snapshots[friend].Run.Mode == "Partner",
	"the partner sees this shop"
)
press(host, stranger, "JoinAsPartner")
assert(partners[host] == friend and last(stranger):find("isn't looking"), "no second partner")
runtime:Receive(friend, "Debug", { Command = "OpenHoliday" })
assert(snapshots[friend].Holiday.Open and snapshots[host].Holiday.Open, "partner sees the host countdown")
assert(snapshots[stranger].Holiday.Open, "the Studio holiday preview updates the shared street")
runtime:Receive(friend, "Debug", { Command = "CloseHoliday" })
assert(
	not snapshots[friend].Holiday.Open and not snapshots[host].Holiday.Open,
	"partner sees the event close"
)

-- The partner works with their own hands
press(host, friend, "TakeCrate", "BoxedToy")
assert(
	carrying[friend] and carrying[friend].Line == "BoxedToy" and carrying[host] == nil,
	"the partner carries"
)
assert(#shopSave(host).Helpers.Crates == 1, "saved in the owner's shop")
press(host, friend, "ReturnCrate")
press(host, friend, "GrabRoll", { Kind = "Paper", Material = "Cranberry" })
press(host, friend, "GrabRoll", { Kind = "Ribbon", Material = "GoldStar" })
press(host, host, "GrabRoll", { Kind = "Paper", Material = "PinePlaid" })
local paperId, ribbonId = idOf(friend, "Cranberry"), idOf(friend, "GoldStar")
assert(idOf(host, "PinePlaid") ~= paperId and idOf(host, "PinePlaid") ~= ribbonId, "roll ids don't clash")
assert(#shopSave(host).Helpers.Rolls == 2 and #shopSave(host).Rolls == 1, "everyone's rolls saved")

-- Outsiders can't use the shop
local toys = shopSave(host).Stock.BoxedToy.Backroom
press(host, stranger, "TakeCrate", "BoxedToy")
assert(carrying[stranger] == nil and shopSave(host).Stock.BoxedToy.Backroom == toys, "a stranger can't")

-- The partner wraps the first customer: shared Bucks go to the owner's run
local ownerBucks, friendBucks = coins(host), coins(friend)
local waited = 0
while not counter[host] do
	run(Shop.Customers.TickSeconds)
	waited += Shop.Customers.TickSeconds
	assert(waited < 30, "a customer reaches the counter")
end
press(host, friend, "Wrap", paperId)
assert(snapshots[friend].Sound.Kind == "Paper" and snapshots[host].Sound.Seq == 0, "paper cue is local")
press(host, friend, "Wrap", ribbonId)
assert(
	snapshots[host].Sound.Kind == "Sale" and snapshots[friend].Sound.Kind == "Sale",
	"payout cue is shared"
)
assert(snapshots[stranger].Sound.Seq == 0, "other shops do not hear the sale")
local partnerSaleSeq = snapshots[friend].Sound.Seq
assert(shopSave(host).Served == 1, "served by the partner")
assert(coins(host) > ownerBucks and coins(friend) == friendBucks, "the sale went to the owner's run")
assert(toolsOf(friend)[paperId].Uses == Shop.UsesPerRoll - 1, "from the partner's roll")

-- The partner orders at the computer: the owner's Bucks, the owner's truck
local cost = Orders.Cost("BoxedToy") :: number
profiles[host].Data.Coins = cost
runtime:Receive(friend, "Order", "BoxedToy")
assert(
	coins(host) == 0 and #shopSave(host).Pending == 1 and #(shopSave(friend).Pending or {}) == 0,
	"ordered"
)
assert(last(friend):find("Ordered"), "the partner hears")

-- Going back by the door: hands return to this shop, and the partner's own shop comes back
local paperBefore = shopSave(host).Stock.PaperRoll.Backroom
local mountsBefore = mounts[friend]
press(host, friend, "TakeCrate", "CookieTin")
local cookies = shopSave(host).Stock.CookieTin.Backroom + carrying[friend].Units
press(host, friend, "LeavePartner")
assert(
	partners[host] == nil and mounted[friend] and mounts[friend] == mountsBefore + 1,
	"back in their own shop"
)
assert(shopSave(host).Stock.CookieTin.Backroom == cookies and carrying[friend] == nil, "the crate stays here")
assert(
	shopSave(host).Stock.PaperRoll.Backroom > paperBefore and next(toolsOf(friend)) == nil,
	"and the rolls"
)
assert(#shopSave(host).Helpers.Crates == 0 and #shopSave(host).Helpers.Rolls == 0, "nothing of theirs left")
assert(partnerDoor[host] == true and snapshots[friend].Helping == nil, "the door reopens")
assert(snapshots[friend].Sound.Seq == partnerSaleSeq, "remount does not reset the viewer's cue sequence")
assert(handlers[friend] ~= nil, "their own shop's prompts work again")

-- Quitting while helping: the same, from the owner's side
press(host, friend, "JoinAsPartner")
press(host, friend, "TakeCrate", "BoxedToy")
local hostToys = shopSave(host).Stock.BoxedToy.Backroom + carrying[friend].Units
local friendSave = leave(friend)
assert(partners[host] == nil and shopSave(host).Stock.BoxedToy.Backroom == hostToys, "the crate came back")
assert(partnerDoor[host] == true, "the door reopens")
join(friend, friendSave)
assert(mounted[friend], "their shop is there next time")

-- The owner quits while the partner helps: the partner goes home
press(host, friend, "JoinAsPartner")
assert(not mounted[friend], "helping again")
local hostSave = leave(host)
assert(mounted[friend] and last(friend):find("own shop"), "back home when the owner leaves")
join(host, hostSave)
assert(snapshots[host].Run.Mode == "Partner" and partnerDoor[host] == true, "the owner's run is as it was")

-- Bankruptcy: both players earn Legacy
press(host, friend, "JoinAsPartner")
local friendLegacy = shopSave(friend).Run.Legacy
profiles[host].Data.Coins = 0
run(Store.Year.SeasonSeconds + 1)
assert(snapshots[host].Run.Phase == "Bankrupt", "bankrupt")
local earned = snapshots[host].Run.Summary.Legacy
assert(
	earned > 0 and shopSave(friend).Run.Legacy == friendLegacy + earned,
	"the partner earned the same Legacy"
)
assert(snapshots[friend].Run.Phase == "Bankrupt", "the partner sees the bankruptcy screen")

-- Restarting in Partner mode keeps the partner in the shared fresh business
runtime:Receive(host, "StartRun", { Mode = "Partner" })
assert(partners[host] == friend and not mounted[friend], "partner stays connected in Partner restart")
assert(snapshots[host].Run.Phase == "Season" and snapshots[friend].Helping == "Holly", "both see new season")

-- Second Wrap Station in co-op (WS9): partner buys the upgrade and both wrap side-by-side at stations 1 & 2
profiles[host].Data.Coins = Shop.Upgrades.SecondWrapStation.Cost
runtime:Receive(friend, "BuyShopUpgrade", "SecondWrapStation")
assert(snapshots[host].Stations == 2 and snapshots[friend].Stations == 2, "both partners see Station 2 open")
local waitedDual = 0
while not (counters[host] and counters[host][1] and counters[host][2]) do
	run(Shop.Customers.TickSeconds)
	waitedDual += Shop.Customers.TickSeconds
	assert(waitedDual < 60, "two customers stand at stations 1 and 2 in co-op")
end
local view1, view2 = counters[host][1], counters[host][2]
press(host, host, "GrabRoll", { Kind = "Paper", Material = view1.Paper })
press(host, host, "GrabRoll", { Kind = "Ribbon", Material = view1.Ribbon })
press(host, friend, "GrabRoll", { Kind = "Paper", Material = view2.Paper })
press(host, friend, "GrabRoll", { Kind = "Ribbon", Material = view2.Ribbon })
local hostPaper, hostRibbon = idOf(host, view1.Paper), idOf(host, view1.Ribbon)
local friendPaper, friendRibbon = idOf(friend, view2.Paper), idOf(friend, view2.Ribbon)
local servedBeforeDual = shopSave(host).Served
press(host, host, "Wrap", { RollId = hostPaper, Spot = 1 })
press(host, friend, "Wrap", { RollId = friendPaper, Spot = 2 })
assert(
	counters[host][1] and counters[host][1].PaperOn and counters[host][2] and counters[host][2].PaperOn,
	"host and partner wrap stations 1 & 2 simultaneously"
)
press(host, host, "Wrap", { RollId = hostRibbon, Spot = 1 })
-- The partner taps station 2's Wrap prompt with nothing held out (Config/Shop.AutoPickRoll): their own ribbon
local hostRibbonUses = toolsOf(host)[hostRibbon] and toolsOf(host)[hostRibbon].Uses
press(host, friend, "Wrap", { Spot = 2, Prompt = true })
assert(shopSave(host).Served == servedBeforeDual + 2, "both side-by-side co-op sales count")
assert(
	toolsOf(friend)[friendRibbon].Uses == Shop.UsesPerRoll - 1,
	"the partner's prompt used the partner's ribbon"
)
assert(
	(toolsOf(host)[hostRibbon] and toolsOf(host)[hostRibbon].Uses) == hostRibbonUses,
	"and never the owner's"
)

-- Bankruptcy again, then switching to Solo cleanly sends the partner back to their own shop
profiles[host].Data.Coins = 0
run(Store.Year.SeasonSeconds + 1)
assert(snapshots[host].Run.Phase == "Bankrupt", "bankrupt again")
runtime:Receive(host, "StartRun", { Mode = "Solo" })
assert(partners[host] == nil and mounted[friend], "switching to Solo ends partnership and remounts partner")
assert(snapshots[host].Run.Phase == "Season" and snapshots[host].Run.Mode == "Solo", "host starts Solo run")
assert(snapshots[friend].Helping == nil, "partner is back in their own shop")

print("Co-op: partner door, joining, own hands, shared Bucks, dual stations, outsiders, leaving, Legacy")
