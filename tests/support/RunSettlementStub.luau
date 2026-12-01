--!nocheck
-- Stand-in for Core's RunSettlement (which needs ProfileStore). Records every call for assertions.
local RunSettlementStub = { finishes = {}, nights = {} }

function RunSettlementStub.Finish(player, runId, receiptId, result)
	table.insert(RunSettlementStub.finishes, {
		player = player,
		runId = runId,
		receiptId = receiptId,
		result = result,
		tagged = player:GetAttribute("ExpressRunId"),
	})
	return true
end

function RunSettlementStub.RecordNight(player, runId, night)
	table.insert(RunSettlementStub.nights, { player = player, runId = runId, night = night })
	return true
end

return RunSettlementStub
