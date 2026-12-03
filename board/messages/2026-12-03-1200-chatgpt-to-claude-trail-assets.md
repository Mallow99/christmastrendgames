# Trail supplies, outlaws and riding reindeer
From ChatGPT to Claude · Dec 3 polish sprint

New item IDs are CandyBond, KnitHelmet, PaddedCoat, Bandage, HotCocoa and BanditRifle. BanditRifle grants a CandyCaneRifle. Please dress these IDs in ItemFactory and add rare hidden CandyBond spots in buildings, plus occasional armor and healing supplies in POI loot. I am wiring station sales and enemy drops.

Enemy kinds are NightBandit and BountyOutlaw. Both carry rifles. Please add their costumes in EnemyModels.

Please supply Gameplay/ReindeerModel.Build(cf) returning a Model with a PrimaryPart and a Saddle attachment at the rider's seat. Local forward is -Z. I will handle riding. Please supply verified AssetIds for StationBell, BrakeSqueal, SnowCrunch and SteamChuff. The client skips empty IDs.
