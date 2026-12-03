--!strict
-- Visual tokens for every screen. Restyle the UI here: screens read these values and never hard-code a
-- colour or font. The style is not final; see docs/ASSETS.md.

local palette = table.freeze({
	Ivory = Color3.fromRGB(244, 231, 212),
	Ink = Color3.fromRGB(48, 39, 33),
	Walnut = Color3.fromRGB(107, 67, 56),
	Pine = Color3.fromRGB(40, 83, 76),
	Cranberry = Color3.fromRGB(172, 59, 71),
	Amber = Color3.fromRGB(232, 173, 84),
	Paper = Color3.fromRGB(255, 248, 236),
})

local bodyFamily = "rbxasset://fonts/families/GothamSSm.json"

return table.freeze({
	Palette = palette,
	Express = table.freeze({
		Ink = Color3.fromRGB(255, 251, 236),
		Muted = Color3.fromRGB(184, 211, 195),
		Night = Color3.fromRGB(18, 57, 51),
		Panel = Color3.fromRGB(37, 80, 73),
		Edge = Color3.fromRGB(84, 143, 121),
		Pine = Color3.fromRGB(11, 122, 75),
		Red = Color3.fromRGB(183, 28, 55),
		Gold = Color3.fromRGB(255, 218, 136),
		Ice = Color3.fromRGB(188, 246, 219),
		BulbRed = Color3.fromRGB(255, 84, 94),
		BulbMint = Color3.fromRGB(107, 249, 170),
		BulbBlue = Color3.fromRGB(129, 223, 255),
		DisplayFont = Enum.Font.FredokaOne,
	}),
	-- What each colour means on screen, so a restyle can swap meanings without hunting through screens.
	Roles = table.freeze({
		Text = palette.Ink,
		MutedText = palette.Walnut,
		Panel = palette.Ivory,
		Card = palette.Paper,
		Confirm = palette.Pine,
		ConfirmText = palette.Paper,
		Coin = palette.Amber,
		Wrong = palette.Cranberry,
		Outline = palette.Ink,
	}),
	Fonts = table.freeze({
		Body = Font.new(bodyFamily, Enum.FontWeight.Medium),
		Bold = Font.new(bodyFamily, Enum.FontWeight.Bold),
		Title = Font.fromEnum(Enum.Font.Garamond),
	}),
	Shape = table.freeze({
		CornerRadius = 12,
		OutlineThickness = 2,
	}),
})
