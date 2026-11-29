--!strict
-- Countdown text for limited-time content (H3). Pure, so Lune tests cover every boundary; the client's
-- HolidayController feeds it the snapshot's Holiday block and the synced server time.

local Countdown = {}

export type Holiday = { Open: boolean, EndsAt: number }

-- The two largest units, so the text stays short on a phone: "4d 7h", "7h 05m", "12m 30s", "9s".
function Countdown.Format(seconds: number): string
	local left = math.max(0, math.floor(seconds))
	local days = left // 86400
	local hours = (left % 86400) // 3600
	local minutes = (left % 3600) // 60
	local secs = left % 60
	if days > 0 then
		return `{days}d {hours}h`
	elseif hours > 0 then
		return string.format("%dh %02dm", hours, minutes)
	elseif minutes > 0 then
		return string.format("%dm %02ds", minutes, secs)
	end
	return `{secs}s`
end

-- The badge text, or nil when nothing limited is on. limitedName is the current ticket's name when that
-- ticket only exists during the event.
function Countdown.Label(holiday: Holiday?, now: number, limitedName: string?): string?
	if not holiday or holiday.Open ~= true or type(holiday.EndsAt) ~= "number" or now >= holiday.EndsAt then
		return nil
	end
	local left = Countdown.Format(holiday.EndsAt - now)
	if limitedName then
		return `Limited · {limitedName} · ends in {left}`
	end
	return `Holiday event · ends in {left}`
end

return table.freeze(Countdown)
