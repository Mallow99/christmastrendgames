--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lore = require(ReplicatedStorage.Contracts.LoreConfig)
local ClientState = require("./ClientState")
local Ui = require("./Ui")

local function start(screen: Ui.Screen): () -> ()
	local function open()
		screen.Open("Journal", "Field Journal", function(body)
			local found = ClientState.Get().discoveredNotes
			local count = 0
			for _, note in Lore.Notes do
				if found[note.Id] then
					count += 1
				end
			end
			Ui.Label(body, string.format("%d/%d Notes Found", count, #Lore.Notes), 28, 17, Ui.Color.Gold)
			for _, note in Lore.Notes do
				local unlocked = found[note.Id]
				Ui.Label(
					body,
					string.format("%02d · %s", note.Number, if unlocked then note.Title else "Undiscovered"),
					28,
					16,
					if unlocked then Ui.Color.Ice else Ui.Color.Muted
				)
				local text = Ui.Label(
					body,
					if unlocked then note.Category .. "\n" .. note.Text else note.WhereFound,
					0,
					14,
					if unlocked then Ui.Color.Ink else Ui.Color.Muted
				)
				text.AutomaticSize = Enum.AutomaticSize.Y
			end
		end)
	end
	screen.Track(ClientState.Changed:Connect(function()
		if screen.Active() == "Journal" then
			open()
		end
	end))
	return open
end

return table.freeze({ Start = start })
