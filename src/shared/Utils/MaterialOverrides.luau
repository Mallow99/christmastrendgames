--!strict
-- Points Roblox's built-in materials at the game's AI-generated MaterialVariants (playtest 1: "there's no textures").
-- The variants live in MaterialService.ExpressMaterials (materials/ExpressMaterials.rbxm, tools/rbx/export_generated),
-- and every part using these base materials picks them up: walls, roofs, platforms, benches, rails. (The generated
-- snow read as blue water on the ground in Studio, so Snow keeps the built-in look.)
-- Called once on the server and once on each client at startup; harmless to call twice.

local MaterialOverrides = {}

MaterialOverrides.Map = table.freeze({
	[Enum.Material.WoodPlanks] = "ExpressPlanks",
	[Enum.Material.Wood] = "ExpressWood",
	[Enum.Material.Fabric] = "ExpressFabric",
	[Enum.Material.Brick] = "ExpressBrick",
	[Enum.Material.Metal] = "ExpressMetal",
}) :: { [Enum.Material]: string }

-- Applies every override whose variant is present. Returns how many were applied.
function MaterialOverrides.Apply(): number
	local found, service = pcall(function()
		return game:GetService("MaterialService")
	end)
	if not found or not service then
		return 0
	end
	local MaterialService = service :: MaterialService
	local folder = MaterialService:FindFirstChild("ExpressMaterials")
	if not folder then
		return 0
	end
	local applied = 0
	for material, name in MaterialOverrides.Map do
		if folder:FindFirstChild(name) then
			local ok = pcall(function()
				MaterialService:SetBaseMaterialOverride(material, name)
			end)
			if ok then
				applied += 1
			end
		end
	end
	return applied
end

return table.freeze(MaterialOverrides)
