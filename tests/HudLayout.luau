--!strict
-- Mobile HUD geometry, >= 44 px touch targets, non-overlapping top-row rects, responsive modal clamps,
-- and modal precedence rules.

local Currency = require("../src/shared/Config/Currency")
local HudLayout = require("../src/shared/Utils/HudLayout")

local function overlaps(a: HudLayout.Rect, b: HudLayout.Rect): boolean
	return a.X < b.X + b.Width and b.X < a.X + a.Width and a.Y < b.Y + b.Height and b.Y < a.Y + a.Height
end

assert(Currency.Name == "Bucks", "HUD currency label must be Bucks")

-- Touch targets meet the 44 px mobile floor.
assert(HudLayout.MinTouch >= 44, "MinTouch must be >= 44")
assert(HudLayout.LedgerRect().Height >= 44, "CoinLedger height must be >= 44")
assert(HudLayout.StoreTabRect().Height >= 44, "StoreTab height must be >= 44")
assert(HudLayout.StoreTabRect().Width >= 44, "StoreTab width must be >= 44")
assert(HudLayout.RunPanel.ButtonHeight >= 44, "Run modal buttons must be >= 44")
assert(HudLayout.ComputerPanel.CloseSize >= 44, "Computer close button must be >= 44")
assert(HudLayout.ComputerPanel.RowButtonHeight >= 44, "Computer row buttons must be >= 44")
assert(HudLayout.ComputerPanel.RowButtonMinWidth >= 44, "Computer row buttons min width must be >= 44")

-- Top-row HUD items never collide on portrait phones, narrow landscape phones, or desktop.
local ledger = HudLayout.LedgerRect()
local storeTab = HudLayout.StoreTabRect()
assert(not overlaps(ledger, storeTab), "CoinLedger and StoreTab must not overlap")

for _, width in { 320, 360, 429, 430, 440, 500, 720, 1024, 1280 } do
	local calendar = HudLayout.CalendarRect(width)
	assert(
		calendar.X >= 0 and calendar.X + calendar.Width <= width,
		`Calendar out of bounds at width {width}`
	)
	assert(not overlaps(ledger, calendar), `Calendar overlaps CoinLedger at width {width}`)
	assert(not overlaps(storeTab, calendar), `Calendar overlaps StoreTab at width {width}`)
	local hintTop = HudLayout.HintTop(width)
	assert(hintTop >= ledger.Y + ledger.Height, `ShopHint overlaps CoinLedger at width {width}`)
	assert(hintTop >= calendar.Y + calendar.Height, `ShopHint overlaps Calendar at width {width}`)
	assert(
		HudLayout.HintTop(width, true) >= hintTop + HudLayout.HolidayHeight + HudLayout.TopGap,
		`ShopHint overlaps the holiday badge at width {width}`
	)
end

-- Responsive modals fit inside small landscape phone safe areas (500 x 280 and 720 x 330).
for _, viewport in { { 500, 280 }, { 720, 330 }, { 360, 640 }, { 1280, 720 } } do
	local vw, vh = viewport[1], viewport[2]
	local rw, rh = HudLayout.PanelSize(vw, vh, HudLayout.RunPanel)
	assert(rw <= vw and rh <= vh, `RunPanel overflows {vw}x{vh}: {rw}x{rh}`)
	local cw, ch = HudLayout.PanelSize(vw, vh, HudLayout.ComputerPanel)
	assert(cw <= vw and ch <= vh, `ComputerPanel overflows {vw}x{vh}: {cw}x{ch}`)
end

-- ScreenGui layer ordering keeps notices above all modals and phase modals above Store/Computer.
assert(HudLayout.DisplayOrder.Hud < HudLayout.DisplayOrder.Computer, "Computer above Hud")
assert(HudLayout.DisplayOrder.Computer < HudLayout.DisplayOrder.Run, "Run above Computer")
assert(HudLayout.DisplayOrder.Run < HudLayout.DisplayOrder.Opening, "Opening above Run")
assert(HudLayout.DisplayOrder.Opening < HudLayout.DisplayOrder.Notices, "Notices above all modals")

-- Modal precedence rules.
assert(HudLayout.CanOpenModal(nil, "Store"), "Store opens when no modal is active")
assert(HudLayout.CanOpenModal("", "Computer"), "Computer opens when no modal is active")
assert(HudLayout.CanOpenModal("Store", "Computer"), "Computer can replace Store")
assert(HudLayout.CanOpenModal("Computer", "Store"), "Store can replace Computer")
assert(HudLayout.CanOpenModal("Computer", "Run"), "Run preempts Computer")
assert(HudLayout.CanOpenModal("Store", "Run"), "Run preempts Store")
assert(not HudLayout.CanOpenModal("Run", "Computer"), "Computer cannot open over Run")
assert(not HudLayout.CanOpenModal("Run", "Store"), "Store cannot open over Run")
assert(HudLayout.CanOpenModal("Run", "Opening"), "Opening preempts Run")
assert(not HudLayout.CanOpenModal("Opening", "Run"), "Run cannot open over Opening")
assert(not HudLayout.CanOpenModal("", "UnknownModal"), "Unknown modal rejected")

print("HUD layout, >=44px touch targets, and modal precedence passed")
