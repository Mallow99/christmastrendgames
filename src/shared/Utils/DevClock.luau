--!strict
-- The date the game believes it is. Normally the real clock; a debug command (/time) can push the whole server,
-- and every client in it, forward or back to test the Advent calendar, daily quests and dated holiday rewards.
-- The offset lives in a ReplicatedStorage attribute that only the server's debug commands write.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DevClock = {}

local ATTRIBUTE = "DevTimeOffset"

function DevClock.Offset(): number
	local offset = ReplicatedStorage:GetAttribute(ATTRIBUTE)
	return if type(offset) == "number" and offset == offset then offset else 0
end

-- Replaces os.time() wherever a date gates something the player sees.
function DevClock.Epoch(): number
	return os.time() + DevClock.Offset()
end

-- Replaces workspace:GetServerTimeNow() for the same purpose on clients.
function DevClock.ServerNow(): number
	return workspace:GetServerTimeNow() + DevClock.Offset()
end

function DevClock.SetOffset(seconds: number)
	ReplicatedStorage:SetAttribute(ATTRIBUTE, if seconds == 0 then nil else math.floor(seconds))
end

return table.freeze(DevClock)
