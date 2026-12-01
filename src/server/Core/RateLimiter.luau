--!strict

local Players = game:GetService("Players")

local RateLimiter = {}

function RateLimiter.New(burst: number, perSecond: number): (Player) -> boolean
	local buckets: { [Player]: { time: number, tokens: number } } = {}
	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
	end)
	return function(player)
		local now = os.clock()
		local bucket = buckets[player]
		if not bucket then
			bucket = { time = now, tokens = burst }
			buckets[player] = bucket
		end
		bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.time) * perSecond)
		bucket.time = now
		if bucket.tokens < 1 then
			return false
		end
		bucket.tokens -= 1
		return true
	end
end

return table.freeze(RateLimiter)
