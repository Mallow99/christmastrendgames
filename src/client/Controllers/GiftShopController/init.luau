--!strict
-- Client side of the Gift Shop loop (W1-W5 presentation): renders the server's private snapshot, lets
-- the player pick paper and ribbon and tap Wrap, and plays the wrap before showing the next ticket. The
-- server decides every order, match and payout; this controller only presents and sends choices.
--
-- Recording aid (W5): in Studio, set the local player's attribute ReplayTeddyReveal to true from the
-- command bar to replay the teddy wrap locally, without touching saves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local config = ReplicatedStorage:WaitForChild("Config")
for _, name in { "Recipes", "Materials", "Fixtures", "Theme", "Tuning" } do
	config:WaitForChild(name)
end
ReplicatedStorage:WaitForChild("GiftShop"):WaitForChild("CounterModel")
ReplicatedStorage:WaitForChild("AssetRegistry")
ReplicatedStorage:WaitForChild("LoopClient")

local AssetRegistry = require(ReplicatedStorage.AssetRegistry)
local CounterModel = require(ReplicatedStorage.GiftShop.CounterModel)
local Fixtures = require(ReplicatedStorage.Config.Fixtures)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Recipes = require(ReplicatedStorage.Config.Recipes)
local Theme = require(ReplicatedStorage.Config.Theme)
local Tuning = require(ReplicatedStorage.Config.Tuning)

local CounterView = require(script.CounterView)
local Stage = require(script.Stage)

local LOOP_ID = "GiftShop"
local CONNECT_TIMEOUT_SECONDS = 60
local WRONG_CUE_SECONDS = 1.6
local REPLAY_ATTRIBUTE = "ReplayTeddyReveal"

type Snapshot = { [string]: any }

local view: CounterView.View? = nil
local stage: Stage.Stage? = nil
local stagePlot: string? = nil
local mounting = false
local connection: LoopClient.Connection? = nil
local connections: { RBXScriptConnection } = {}
local latest: Snapshot? = nil
local selection: CounterModel.Selection = CounterModel.NewSelection(nil)
local animating = false
local pendingWrapOrder: number? = nil
local lastPayoutSeq = 0
local lastFeedbackSeq = 0
local pictureRecipe: string? = nil
local reportedSelection: { [number]: boolean } = {}
local storeReported = false
local destroyed = false

local function currentOrder(): CounterModel.Order?
	local snapshot = latest
	return if snapshot then snapshot.Order else nil
end

local function coins(): number
	local value = Players.LocalPlayer:GetAttribute("Coins")
	return if type(value) == "number" then value else 0
end

local function request(action: string, payload: unknown?)
	local current = connection
	if current then
		current:Request(action, payload)
	end
end

local function tagFor(order: CounterModel.Order): string
	if order.Kind == "Tutorial" then
		return "Match the paper and the ribbon"
	elseif order.Kind == "Showpiece" then
		return "A huge order!"
	elseif order.Kind == "FirstAppearance" then
		return "New gift!"
	end
	return ""
end

local function refreshCue()
	local v = view
	if not v then
		return
	end
	local order = currentOrder()
	local cue = CounterModel.Cue(order, selection)
	if cue and order then
		CounterView.SetCue(v, CounterModel.CueText(order, cue))
		CounterView.HighlightRow(v, (if cue == "Wrap" then nil else cue) :: any, Theme.Roles.Confirm)
	else
		CounterView.SetCue(v, nil)
		CounterView.HighlightRow(v, nil)
	end
end

local function refreshFixture()
	local v = view
	local snapshot = latest
	if not v then
		return
	end
	local nextFixture = if snapshot then snapshot.NextFixture else nil
	if nextFixture then
		local fixture = Fixtures.ByKey[nextFixture.Key]
		local waiting = snapshot ~= nil and snapshot.WaitingFor == nextFixture.Key
		CounterView.SetFixture(
			v,
			`{fixture.Name} · {nextFixture.Cost}`,
			coins() >= nextFixture.Cost,
			waiting
		)
	else
		CounterView.SetFixture(v, nil, false, false)
	end
end

local function showWrong(feedback: Snapshot)
	local v = view
	if not v then
		return
	end
	local row: ("Paper" | "Ribbon")? = if feedback.Paper == false then "Paper" else "Ribbon"
	local word = if feedback.Paper == false and feedback.Ribbon == false
		then "paper and ribbon don't"
		elseif feedback.Paper == false then "paper doesn't"
		else "ribbon doesn't"
	CounterView.SetCue(v, `That {word} match the ticket`, Theme.Roles.Wrong)
	CounterView.HighlightRow(v, row, Theme.Roles.Wrong)
	task.delay(WRONG_CUE_SECONDS, function()
		if not destroyed then
			refreshCue()
		end
	end)
end

local function applySnapshot(snapshot: Snapshot)
	local v = view
	if not v then
		return
	end
	CounterView.SetMessage(v, nil)
	local order: CounterModel.Order? = snapshot.Order
	if order then
		if selection.OrderId ~= order.Id then
			selection = CounterModel.NewSelection(order.Id)
			pendingWrapOrder = nil
		end
		local recipe = Recipes.ByKey[order.Recipe]
		CounterView.SetTicket(v, recipe, tagFor(order))
		if pictureRecipe ~= order.Recipe then
			pictureRecipe = order.Recipe
			CounterView.SetPicture(v, AssetRegistry.Clone("Gifts", recipe.Gift, 10))
		end
	else
		selection = CounterModel.NewSelection(nil)
		pictureRecipe = nil
		CounterView.SetPicture(v, nil)
		local waitingFor = snapshot.WaitingFor
		local fixture = if waitingFor then Fixtures.ByKey[waitingFor] else nil
		CounterView.SetTicket(
			v,
			nil,
			if fixture then `Buy the {fixture.Name} to take bigger orders` else "Waiting for a customer"
		)
	end
	CounterView.SetSelected(v.Papers, selection.Paper)
	CounterView.SetSelected(v.Ribbons, selection.Ribbon)
	local preview = snapshot.Preview
	CounterView.SetPreview(v, if preview then `Next: {Recipes.ByKey[preview].Name}` else nil)
	refreshFixture()
	refreshCue()
	CounterView.SetInputEnabled(v, order ~= nil)

	local s = stage
	if s then
		Stage.ShowOrder(s, if order then order.Recipe else nil)
		Stage.Preview(s, selection.Paper, selection.Ribbon)
	end

	local feedback = snapshot.Feedback
	if feedback and feedback.Seq > lastFeedbackSeq then
		lastFeedbackSeq = feedback.Seq
		pendingWrapOrder = nil
		if order and feedback.OrderId == order.Id then
			showWrong(feedback)
		end
	end
end

local function ensureStage(plotName: string?)
	if not plotName or (stage and stagePlot == plotName) or mounting then
		return
	end
	mounting = true
	task.spawn(function()
		local mounted = Stage.mount(plotName)
		mounting = false
		if destroyed or not mounted then
			if mounted then
				Stage.destroy(mounted)
			end
			return
		end
		if stage then
			Stage.destroy(stage)
		end
		stage = mounted
		stagePlot = plotName
		local snapshot = latest
		if snapshot and not animating then
			applySnapshot(snapshot)
		end
	end)
end

local function playWrap(recipeKey: string, seconds: number)
	local v = view
	animating = true
	if v then
		CounterView.SetInputEnabled(v, false)
		CounterView.SetCue(v, nil)
		CounterView.HighlightRow(v, nil)
	end
	local function finish()
		animating = false
		pendingWrapOrder = nil
		local snapshot = latest
		if snapshot and not destroyed then
			applySnapshot(snapshot)
		end
	end
	local s = stage
	if s then
		Stage.PlayWrap(s, recipeKey, seconds, finish)
	else
		task.delay(seconds, finish)
	end
end

local function onSnapshot(snapshot: Snapshot?)
	if destroyed then
		return
	end
	local v = view
	if snapshot == nil then
		latest = nil
		if v then
			CounterView.SetMessage(
				v,
				"Your shop isn't available right now. Your progress is safe; try rejoining."
			)
			CounterView.SetInputEnabled(v, false)
		end
		return
	end
	latest = snapshot
	ensureStage(snapshot.Plot)

	local payout = snapshot.Payout
	if payout and payout.Seq > lastPayoutSeq then
		lastPayoutSeq = payout.Seq
		if v then
			CounterView.Pop(v, `+{payout.Amount}`, 1.2)
		end
		playWrap(payout.Recipe, snapshot.WrapSeconds or Tuning.Counter.WrapSeconds)
		return
	end
	if not animating then
		applySnapshot(snapshot)
	end
end

local function choose(kind: "Paper" | "Ribbon", key: string)
	local order = currentOrder()
	local v = view
	if animating or not order or not v or selection.OrderId ~= order.Id then
		return
	end
	if kind == "Paper" then
		selection.Paper = key
		CounterView.SetSelected(v.Papers, key)
	else
		selection.Ribbon = key
		CounterView.SetSelected(v.Ribbons, key)
	end
	local s = stage
	if s then
		Stage.Preview(s, selection.Paper, selection.Ribbon)
	end
	if not reportedSelection[order.Id] then
		reportedSelection[order.Id] = true
		request("Selected")
	end
	refreshCue()
end

local function wrap()
	local order = currentOrder()
	local v = view
	if animating or not v or (order and pendingWrapOrder == order.Id) then
		return
	end
	local action = CounterModel.OnWrap(order, selection)
	if action == "Send" and order then
		pendingWrapOrder = order.Id
		request("Wrap", { OrderId = order.Id, Paper = selection.Paper, Ribbon = selection.Ribbon })
	elseif action == "Paper" or action == "Ribbon" then
		CounterView.SetCue(v, if action == "Paper" then "Pick a paper first" else "Pick a ribbon first")
		CounterView.HighlightRow(v, action :: any, Theme.Roles.Confirm)
	end
end

local function buyFixture()
	local snapshot = latest
	local nextFixture = if snapshot then snapshot.NextFixture else nil
	if nextFixture and coins() >= nextFixture.Cost then
		request("BuyFixture", nextFixture.Key)
	end
end

local function replayTeddy()
	local s = stage
	if not s or animating then
		return
	end
	Stage.ShowOrder(s, Recipes.Showpiece)
	playWrap(Recipes.Showpiece, Tuning.Counter.WrapSeconds)
end

local function start(_self: any)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local v = CounterView.create()
	view = v

	for _, swatch in v.Papers do
		table.insert(
			connections,
			swatch.Button.Activated:Connect(function()
				choose("Paper", swatch.Key)
			end)
		)
	end
	for _, swatch in v.Ribbons do
		table.insert(
			connections,
			swatch.Button.Activated:Connect(function()
				choose("Ribbon", swatch.Key)
			end)
		)
	end
	table.insert(connections, v.WrapButton.Activated:Connect(wrap))
	table.insert(connections, v.FixtureButton.Activated:Connect(buyFixture))
	table.insert(connections, player:GetAttributeChangedSignal("Coins"):Connect(refreshFixture))
	table.insert(
		connections,
		player:GetAttributeChangedSignal(REPLAY_ATTRIBUTE):Connect(function()
			if player:GetAttribute(REPLAY_ATTRIBUTE) == true then
				player:SetAttribute(REPLAY_ATTRIBUTE, false)
				replayTeddy()
			end
		end)
	)

	CounterView.SetTicket(v, nil, "Opening your shop…")
	CounterView.SetInputEnabled(v, false)
	v.Gui.Parent = playerGui

	task.spawn(function()
		local joined = LoopClient.Connect(LOOP_ID, onSnapshot, CONNECT_TIMEOUT_SECONDS)
		if destroyed then
			if joined then
				joined:Disconnect()
			end
			return
		end
		connection = joined
		if not joined and view then
			CounterView.SetMessage(view, "Couldn't reach your shop. Try rejoining.")
		end
	end)

	-- Funnel step 10: the HUD marks its store as open on its ScreenGui.
	task.spawn(function()
		local hud = playerGui:WaitForChild("BaseHUD", CONNECT_TIMEOUT_SECONDS)
		if not hud or destroyed then
			return
		end
		table.insert(
			connections,
			hud:GetAttributeChangedSignal("StoreOpen"):Connect(function()
				if hud:GetAttribute("StoreOpen") == true and not storeReported then
					storeReported = true
					request("StoreOpened")
				end
			end)
		)
	end)
end

local function destroy(_self: any)
	destroyed = true
	for _, item in connections do
		item:Disconnect()
	end
	table.clear(connections)
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if stage then
		Stage.destroy(stage)
		stage = nil
	end
	if view then
		view.Gui:Destroy()
		view = nil
	end
end

local GiftShopController: Lifecycle.System = {
	Name = "GiftShopController",
	Start = start,
	Destroy = destroy,
}

return GiftShopController
