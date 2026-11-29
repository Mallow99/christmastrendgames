--!strict
-- Papers and ribbons as data. Swatches, tickets and parcel recolouring are drawn from these fields, so a
-- restyle edits this table (or adds a pattern field), not the screens. Keys are saved and must stay stable.

export type Kind = "Paper" | "Ribbon"
export type Material = {
	Key: string,
	Kind: Kind,
	Word: string,
	-- A text glyph shown with the word so colour is never the only cue. Placeholder until icons exist.
	Symbol: string,
	-- "#RRGGBB"; converted with Color3.fromHex where it is drawn.
	Color: string,
	-- Text colour that reads on Color.
	TextColor: string,
}

local list: { Material } = {
	{
		Key = "Cranberry",
		Kind = "Paper",
		Word = "Cranberry",
		Symbol = "///",
		Color = "#AC3B47",
		TextColor = "#FFF8EC",
	},
	{
		Key = "CreamSnow",
		Kind = "Paper",
		Word = "Cream",
		Symbol = "❄",
		Color = "#F4E7D4",
		TextColor = "#302721",
	},
	{
		Key = "PinePlaid",
		Kind = "Paper",
		Word = "Plaid",
		Symbol = "#",
		Color = "#28534C",
		TextColor = "#FFF8EC",
	},
	{
		Key = "GoldStar",
		Kind = "Ribbon",
		Word = "Gold",
		Symbol = "★",
		Color = "#E8AD54",
		TextColor = "#302721",
	},
	{
		Key = "RedBow",
		Kind = "Ribbon",
		Word = "Red Bow",
		Symbol = "∞",
		Color = "#D6504F",
		TextColor = "#FFF8EC",
	},
	{
		Key = "WhiteLoop",
		Kind = "Ribbon",
		Word = "White",
		Symbol = "○",
		Color = "#FFF8EC",
		TextColor = "#302721",
	},
}

local byKey: { [string]: Material } = {}
local papers: { string } = {}
local ribbons: { string } = {}
for _, material in list do
	table.freeze(material)
	assert(byKey[material.Key] == nil, `duplicate material {material.Key}`)
	byKey[material.Key] = material
	table.insert(if material.Kind == "Paper" then papers else ribbons, material.Key)
end

return table.freeze({
	List = table.freeze(list),
	ByKey = table.freeze(byKey),
	-- Display order of the two rows at the counter.
	Papers = table.freeze(papers),
	Ribbons = table.freeze(ribbons),
})
