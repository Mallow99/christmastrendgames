--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Art = require(ReplicatedStorage.Contracts.SeasonalArt)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)

local function apply(engine: Model, id: string)
	local livery = Config.TrainLiveries[id]
	if not livery or livery.Pattern == "" then
		return
	end
	local body, trim = Color3.fromHex(livery.Body), Color3.fromHex(livery.Trim)
	for _, piece in engine:GetChildren() do
		if not piece:IsA("BasePart") then
			continue
		end
		if
			piece.Name == "Boiler"
			or piece.Name == "SmokeBox"
			or piece.Name == "CabFront"
			or piece.Name == "WallLower"
			or piece.Name == "WallUpper"
		then
			piece.Color = body
			piece.Material = Enum.Material.Metal
			piece.Reflectance = 0.12
		elseif piece.Name == "BoilerBand" or piece.Name == "SteamDome" then
			piece.Color = trim
			piece.Material = Enum.Material.Metal
			piece.Reflectance = 0.2
		elseif piece.Name == "Cowcatcher" then
			piece.Color = body:Lerp(trim, 0.28)
			piece.Material = Enum.Material.DiamondPlate
		elseif piece.Name == "NamePlate" then
			piece.Color = trim
			local surface = piece:FindFirstChildOfClass("SurfaceGui")
			local title = surface and surface:FindFirstChildOfClass("TextLabel")
			if surface and title then
				surface.LightInfluence = 0.3
				Art.Paint(surface, body, body:Lerp(Color3.new(0, 0, 0), 0.66), trim, livery.Pattern)
				title.Text = string.upper(livery.Name)
				title.Size = UDim2.fromScale(0.69, 0.65)
				title.Position = UDim2.fromScale(0.155, 0.175)
				title.TextColor3 = Color3.fromRGB(255, 247, 223)
				title.ZIndex = 4
			end
		end
	end
	engine:SetAttribute("TrainLivery", id)
end

return table.freeze({ Apply = apply })
