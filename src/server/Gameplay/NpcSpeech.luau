--!strict
-- A short speech bubble over an NPC's head, seen by everyone nearby (playtest 1: "give npcs dialogue"). One bubble
-- per NPC at a time; a new line replaces the old one.

local BuildUtil = require(script.Parent.BuildUtil)

local NpcSpeech = {}

function NpcSpeech.Say(npc: Model?, line: string, seconds: number?)
	local head = npc and npc:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local old = head:FindFirstChild("Speech")
	if old then
		old:Destroy()
	end
	local bubble = BuildUtil.Billboard(head, line, 4.2, BuildUtil.Palette.Snow, 40)
	bubble.Name = "Speech"
	bubble.Size = UDim2.fromOffset(300, 60)
	task.delay(seconds or 4, function()
		if bubble.Parent then
			bubble:Destroy()
		end
	end)
end

-- One line at random from `lines` (nil when there are none).
function NpcSpeech.Pick(lines: { string }?, rng: Random?): string?
	if not lines or #lines == 0 then
		return nil
	end
	local random = rng or Random.new()
	return lines[random:NextInteger(1, #lines)]
end

return table.freeze(NpcSpeech)
