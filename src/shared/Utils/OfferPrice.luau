--!strict

local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

type Offer = {
	Id: number,
	Kind: "Pass" | "Product",
}

local function offerPrice(offer: Offer): number?
	if not RunService:IsClient() or offer.Id <= 0 or offer.Id % 1 ~= 0 then
		return nil
	end

	local infoType = if offer.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
	local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, offer.Id, infoType)
	if not ok or type(info) ~= "table" or info.IsForSale == false then
		return nil
	end
	local price = info.PriceInRobux
	return if type(price) == "number" and price >= 0 and price % 1 == 0 then price else nil
end

return offerPrice
