--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialConfig = require(ReplicatedStorage.Contracts.SocialConfig)

local GroupBonusService = {}
local lastRefresh: { [Player]: number } = {}

local function dress(player: Player, character: Model)
	if
		player.Character ~= character
		or not player:GetAttribute("ExpressFrostGroup")
		or character:FindFirstChild("ExpressFrostAura")
	then
		return
	end
	local frost = Instance.new("Highlight")
	frost.Name = "ExpressFrostAura"
	frost.Adornee = character
	frost.DepthMode = Enum.HighlightDepthMode.Occluded
	frost.FillColor = Color3.fromRGB(120, 206, 250)
	frost.FillTransparency = 0.89
	frost.OutlineColor = Color3.fromRGB(159, 233, 255)
	frost.OutlineTransparency = 0.45
	frost.Parent = character
end

function GroupBonusService.Refresh(player: Player): boolean
	if SocialConfig.GroupId <= 0 or player.Parent ~= Players then
		return false
	end
	if os.clock() - (lastRefresh[player] or -math.huge) < 15 then
		return player:GetAttribute("ExpressFrostGroup") == true
	end
	lastRefresh[player] = os.clock()
	local ok, member = pcall(player.IsInGroupAsync, player, SocialConfig.GroupId)
	if ok and player.Parent == Players then
		player:SetAttribute("ExpressFrostGroup", member)
		local character = player.Character
		if character then
			if member then
				dress(player, character)
			else
				local frost = character:FindFirstChild("ExpressFrostAura")
				if frost then
					frost:Destroy()
				end
			end
		end
	end
	return player:GetAttribute("ExpressFrostGroup") == true
end

function GroupBonusService.Multiplier(player: Player): number
	return if player:GetAttribute("ExpressFrostGroup") == true
		then 1 + SocialConfig.GroupOrnamentsBonus
		else 1
end

function GroupBonusService.Start()
	if SocialConfig.GroupId <= 0 then
		return
	end
	local function bind(player: Player)
		player.CharacterAdded:Connect(function(character)
			dress(player, character)
		end)
		task.spawn(GroupBonusService.Refresh, player)
	end
	Players.PlayerAdded:Connect(bind)
	Players.PlayerRemoving:Connect(function(player)
		lastRefresh[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		bind(player)
	end
end

return table.freeze(GroupBonusService)
