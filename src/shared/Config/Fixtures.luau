--!strict
-- The Gift Shop upgrade ladder, bought in order. Costs live in Tuning.FixtureCosts. Asset names the model
-- under assets/Fixtures (docs/ASSETS.md). Keys are saved and must stay stable.

export type Fixture = {
	Key: string,
	Name: string,
	Benefit: string,
	Asset: string,
	-- FeatureFlags entry that must be on for this fixture to be offered, if any.
	Flag: string?,
}

local ladder: { Fixture } = {
	{
		Key = "StockRack",
		Name = "Stock Rack",
		Benefit = "Unlocks the teddy, the Sled Kit and the store",
		Asset = "StockRack",
	},
	{
		Key = "WrappingBench",
		Name = "Wrapping Bench",
		Benefit = "Faster wraps and the Scarf Box",
		Asset = "WrappingBench",
	},
	{
		Key = "ExpressCounter",
		Name = "Express Counter",
		Benefit = "See the next order and unlock the Ribbon Tower",
		Asset = "ExpressCounter",
	},
	{
		Key = "Apprentice",
		Name = "Apprentice",
		Benefit = "Wraps familiar orders while you're away",
		Asset = "Apprentice",
		Flag = "Apprentice",
	},
}

local byKey: { [string]: Fixture } = {}
for _, fixture in ladder do
	table.freeze(fixture)
	byKey[fixture.Key] = fixture
end

return table.freeze({
	Ladder = table.freeze(ladder),
	ByKey = table.freeze(byKey),
})
