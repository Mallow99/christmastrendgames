--!strict

export type Note = {
	Id: string,
	Title: string,
	Number: number,
	Category: string,
	WhereFound: string,
	Text: string,
	Site: string,
	Fraction: number,
}

local notes: { Note } = {}
local byId: { [string]: Note } = {}

local function add(
	id: string,
	title: string,
	category: string,
	where: string,
	site: string,
	fraction: number,
	text: string
)
	local note = table.freeze({
		Id = id,
		Title = title,
		Number = #notes + 1,
		Category = category,
		WhereFound = where,
		Text = text,
		Site = site,
		Fraction = fraction,
	})
	table.insert(notes, note)
	byId[id] = note
end

add(
	"LastDispatch",
	"Last Dispatch",
	"The Frost Seals",
	"Last Stop Depot",
	"Depot",
	0,
	"Krampus raised three Frost Seals and locked Santa inside the Sanctuary. Every elf who ever made the Naughty List now rides with his Krew, and they want this engine stopped: it is the last one still running. Deliver every present you can and bring the stranded home."
)
add(
	"BorrowedTracks",
	"Borrowed Tracks",
	"Railcraft",
	"A cabin near the first stretch",
	"SnowedInCabin",
	0.08,
	"The rail crew kept a shovel by every door after the rails began freezing solid. Aim at one ice-and-log section at a time so your train can pass."
)
add(
	"QuietChimney",
	"The Quiet Chimney",
	"Deliveries",
	"A roadside house",
	"House",
	0.15,
	"Leave the parcels while the household sleeps. A chimney delivery keeps an elf out of sight when the front room is too risky."
)
add(
	"CounterfeitFootprints",
	"Counterfeit Footprints",
	"Mimics",
	"An early passenger stop",
	"PassengerStop",
	0.20,
	"One traveler left the platform without a single footprint in the snow. Krampus sends his spies aboard in borrowed faces: look for red eyes or breath fog inside a warm car before the sun goes down."
)
add(
	"StationLedger",
	"Stationmaster’s Ledger",
	"Railcraft",
	"A supply station",
	"SafeZone",
	0.27,
	"The stationmaster tallied every lump of coal through the siege. Dock to repair and resupply before taking the next stretch."
)
add(
	"FirstSeal",
	"The First Seal",
	"The Frost Seals",
	"A frozen depot",
	"FrozenDepot",
	0.35,
	"The Abominable Snowman guards the first seal with more than raw strength. Clear its reinforcements and keep the crew supplied with ammo before closing in."
)
add(
	"Toymaker",
	"The Toymaker’s Warning",
	"The Frost Seals",
	"An abandoned toy shop",
	"AbandonedToyShop",
	0.47,
	"The Nutcracker King was built to guard the workshop before the frost reached his gears. When his wind-up key opens, aim for it while a crewmate draws his attention."
)
add(
	"ColdCocoa",
	"A Flask for the Whiteout",
	"Railcraft",
	"A late supply station",
	"SafeZone",
	0.62,
	"The station cook left cocoa for the crews who never made it back. Drink a thermos before crossing open snow to shake off chills and stay warm for fifteen seconds."
)
add(
	"BrokenSleigh",
	"The Broken Sleigh",
	"Secrets",
	"A sleigh crash site",
	"SleighCrashSite",
	0.67,
	"Naughty Elves dragged this sleigh down with chains and picked through the presents. The cargo didn’t scatter far, but the ice hid its trail. Salvage the site before moving the train and keep someone watching for the Krew."
)
add(
	"VaultCipher",
	"The Vault Cipher",
	"Secrets",
	"Santa’s Lost Vault or a late frozen depot",
	"SantasLostVault",
	0.77,
	"Santa sealed his best supplies beneath the old line, where the Naughty List could never reach. A vault breach can draw a Krew guard wave, so leave an escape path before you start."
)
add(
	"CrimsonBells",
	"Under the Crimson Bells",
	"The Frost Seals",
	"A late passenger stop",
	"PassengerStop",
	0.86,
	"When Krampus rings his bells, every Naughty Elf in the woods comes running. His coat hides a weak spot on his back: split the crew’s attention so one elf can shoot it while another draws him around."
)
add(
	"SanctuaryLetter",
	"A Letter from the Sanctuary",
	"The Frost Seals",
	"The Sanctuary approach",
	"Sanctuary",
	0.98,
	"Santa kept the beacon ready through every night of the siege. Break the last seal and hold until the way opens for the passengers still aboard."
)

return table.freeze({
	Notes = table.freeze(notes),
	ById = table.freeze(byId),
	Dispatch = table.freeze({
		"Krampus shattered the line and trapped Santa behind three Frost Seals.",
		"His Krew of Naughty Elves wants the last engine stopped and its presents stolen.",
		"Deliver presents and rescue stranded travelers along the way.",
		"Break the seals and reopen the North Pole Sanctuary before dawn.",
	}),
})
