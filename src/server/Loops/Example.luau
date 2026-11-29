--!strict

local Runtime = require("../Services/LoopService/Runtime")

type State = { Claimed: boolean }

local Example: Runtime.Definition = {
	Id = "Example",
	CreateState = function(_session): State
		return { Claimed = false }
	end,
	GetSnapshot = function(_session, state: State): Runtime.Snapshot
		return { Claimed = state.Claimed }
	end,
	Requests = {
		Claim = {
			Validate = function(payload): (boolean, nil)
				return payload == nil, nil
			end,
			Handle = function(session, state: State, _payload)
				if not state.Claimed and session:AwardCoins(1) then
					state.Claimed = true
					session:Publish()
				end
			end,
		},
	},
}

return Example
