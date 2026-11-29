--!strict

local Charges = require("./Charges")

type Receipt = {
	ProductId: number,
	PurchaseId: string,
}

export type ChargeGrant = {
	Key: string,
	Amount: number,
}

export type Profile = {
	Data: {
		Charges: { [string]: number },
		Receipts: { [string]: boolean },
	},
	LastSavedData: { [string]: any },
	IsActive: (self: any) -> boolean,
	Save: (self: any) -> (),
}

type LookupProfile = () -> (Profile?, boolean)
type SavingReceipts = { [string]: boolean? }

local ReceiptProcessor = {}
ReceiptProcessor.__index = ReceiptProcessor

function ReceiptProcessor.new(
	products: { [number]: ChargeGrant },
	timeoutSeconds: number,
	pollSeconds: number,
	now: () -> number,
	wait: (number) -> ()
): Processor
	return setmetatable({
		_products = products,
		_timeoutSeconds = timeoutSeconds,
		_pollSeconds = pollSeconds,
		_now = now,
		_wait = wait,
		_saving = {},
	}, ReceiptProcessor)
end

local function isSaved(profile: Profile, purchaseId: string): boolean
	local receipts = profile.LastSavedData.Receipts
	return type(receipts) == "table" and receipts[purchaseId] == true
end

function ReceiptProcessor._waitBefore(self: Processor, deadline: number): boolean
	local remaining = deadline - self._now()
	if remaining <= 0 then
		return false
	end
	self._wait(math.min(self._pollSeconds, remaining))
	return true
end

function ReceiptProcessor._waitForSave(
	self: Processor,
	profile: Profile,
	purchaseId: string,
	deadline: number
): boolean
	while not isSaved(profile, purchaseId) do
		if not profile:IsActive() or not self:_waitBefore(deadline) then
			return false
		end
	end
	return true
end

function ReceiptProcessor.Process(
	self: Processor,
	receipt: Receipt,
	lookupProfile: LookupProfile
): (boolean, boolean)
	local productId, purchaseId = receipt.ProductId, receipt.PurchaseId
	if productId <= 0 or productId % 1 ~= 0 or purchaseId == "" then
		return false, false
	end
	local grant = self._products[productId]
	if not grant or grant.Key == "" or grant.Amount <= 0 or grant.Amount % 1 ~= 0 then
		return false, false
	end

	local deadline = self._now() + self._timeoutSeconds
	local profile, canWait = lookupProfile()
	while not profile and canWait and self:_waitBefore(deadline) do
		profile, canWait = lookupProfile()
	end
	if not profile then
		return false, false
	end
	if isSaved(profile, purchaseId) then
		return true, false
	end
	if not profile:IsActive() then
		return false, false
	end

	local saving = self._saving[profile] or {}
	if saving[purchaseId] then
		return self:_waitForSave(profile, purchaseId, deadline), false
	end
	self._saving[profile] = saving
	saving[purchaseId] = true

	local data = profile.Data
	local addedCharges = data.Receipts[purchaseId] ~= true
	if addedCharges then
		-- Both mutations must be visible to the same save.
		data.Charges[grant.Key] = Charges.Get(data, grant.Key) + grant.Amount
		data.Receipts[purchaseId] = true
	end

	-- Save schedules the write. Only LastSavedData confirms the receipt made it to storage.
	local saveRequested = pcall(profile.Save, profile)
	local saved = if saveRequested
		then self:_waitForSave(profile, purchaseId, deadline)
		else isSaved(profile, purchaseId)
	saving[purchaseId] = nil
	if next(saving) == nil then
		self._saving[profile] = nil
	end
	return saved, addedCharges
end

type Fields = {
	_products: { [number]: ChargeGrant },
	_timeoutSeconds: number,
	_pollSeconds: number,
	_now: () -> number,
	_wait: (number) -> (),
	_saving: { [Profile]: SavingReceipts? },
}

export type Processor = typeof(setmetatable({} :: Fields, ReceiptProcessor))

return ReceiptProcessor
