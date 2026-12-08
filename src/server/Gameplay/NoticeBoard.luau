--!strict
-- A grounded notice board (playtest 1: the hiring and quest boards were "floating slabs"): two posts standing on
-- the floor, a plank panel between them, a little pitched-forward roof, a header plank and paper notices pinned to
-- the panel as thin parts with their text on a SurfaceGui. Used by the Hiring Board (HiredHandService) and the
-- Quest Board (SideQuestService) on every Safe Stop's workshop platform. Placeholder parts only.
--
-- Built in `feet`: the floor point under the middle of the panel, with local -X facing the reader.

local BuildUtil = require(script.Parent.BuildUtil)

local Palette = BuildUtil.Palette

local NoticeBoard = {}

export type Board = {
	panel: BasePart,
	feet: CFrame,
	-- The frame of notice `index` of `count` on the panel face (centre of the paper, facing -X).
	noteAt: (index: number, count: number) -> CFrame,
}

local WIDTH = 10 -- panel length along local z
local PANEL_Y = 4.4 -- panel centre height
local PANEL_HEIGHT = 4
local POST_HEIGHT = 8
local DECO = table.freeze({ CanCollide = false, CanQuery = false })

function NoticeBoard.Build(parent: Instance, feet: CFrame, title: string, trim: Color3): Board
	local function part(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		options: { [string]: any }?
	): BasePart
		return BuildUtil.Static(parent, name, size, feet * offset, color, material, options)
	end
	for _, side in { -1, 1 } do
		part(
			"BoardPost",
			Vector3.new(0.6, POST_HEIGHT, 0.6),
			CFrame.new(0, POST_HEIGHT / 2, side * (WIDTH / 2 + 0.3)),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	local panel = part(
		"BoardPanel",
		Vector3.new(0.4, PANEL_HEIGHT, WIDTH),
		CFrame.new(0, PANEL_Y, 0),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	local header = part(
		"BoardHeader",
		Vector3.new(0.3, 1, WIDTH - 1),
		CFrame.new(-0.35, PANEL_Y + PANEL_HEIGHT / 2 + 0.7, 0),
		trim,
		Enum.Material.Wood
	)
	BuildUtil.Sign(header, title, Enum.NormalId.Left, Palette.Gold)
	-- A plank roof over both posts, tipped toward the reader so snow and rain run off the front.
	part(
		"BoardRoof",
		Vector3.new(2.4, 0.3, WIDTH + 1.8),
		CFrame.new(-0.4, POST_HEIGHT + 0.2, 0) * CFrame.Angles(0, 0, math.rad(14)),
		trim,
		Enum.Material.WoodPlanks
	)
	part(
		"BoardRoofSnow",
		Vector3.new(2.2, 0.25, WIDTH + 1.6),
		CFrame.new(-0.4, POST_HEIGHT + 0.2, 0) * CFrame.Angles(0, 0, math.rad(14)) * CFrame.new(0, 0.3, 0),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	local function noteAt(index: number, count: number): CFrame
		local pitch = WIDTH / math.max(1, count)
		local z = -WIDTH / 2 + pitch * (index - 0.5)
		return feet * CFrame.new(-0.26, PANEL_Y - 0.3, z)
	end
	return { panel = panel, feet = feet, noteAt = noteAt }
end

-- A paper notice pinned at `cf` (from Board.noteAt), with `text` on its face. `height` and `width` in studs.
function NoticeBoard.Note(parent: Instance, cf: CFrame, text: string, width: number, height: number): BasePart
	local note = BuildUtil.Static(
		parent,
		"Notice",
		Vector3.new(0.1, height, width),
		cf,
		Palette.Snow,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false }
	)
	local gui = BuildUtil.Sign(note, text, Enum.NormalId.Left, Palette.DarkWood)
	gui.PixelsPerStud = 60
	BuildUtil.Static(
		parent,
		"NoticePin",
		Vector3.new(0.12, 0.25, 0.25),
		cf * CFrame.new(-0.1, height / 2 - 0.3, 0),
		Palette.Red,
		Enum.Material.SmoothPlastic,
		DECO
	)
	return note
end

return table.freeze(NoticeBoard)
