--!strict

return table.freeze({
	-- Placeholder pop track 1836879421 removed; set a verified Christmas audio asset ID when uploaded.
	LobbyMusic = 0,
	ArrivalHorn = 0,
	UiHover = 0,
	UiClick = 0,
	-- Uploaded Blender meshes (tools/blender/*.py -> assets/Meshes/*.fbx -> tools/upload/upload_assets.py), keyed
	-- by car type. Each id is the Model asset the uploader returns; 0 = not uploaded yet, keep the Part body.
	-- Server/Gameplay/MeshLoader swaps them in; every model carries a tiny "Pivot" part at its design origin.
	Meshes = table.freeze({
		Locomotive = 135904323013716, -- tools/blender/locomotive.py, uploaded Dec 3
		SantaSleigh = 109736986526301, -- tools/blender/sleigh.py (sleigh + reindeer team), uploaded Dec 3
		PassengerCar = 0,
		Caboose = 0,
	}) :: { [string]: number },
})
