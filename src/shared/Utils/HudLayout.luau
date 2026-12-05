--!strict
-- Pure screen layout tokens and modal-coordination rules shared across HUD, Run, Computer, Opening,
-- and Shop controllers. Keeping the bounds here lets Lune verify mobile non-overlap and >= 44 px
-- touch targets without Studio.

local Tuning = require("../Config/Tuning")

export type Rect = {
	X: number,
	Y: number,
	Width: number,
	Height: number,
}

export type CalendarLayout = Rect & {
	Compact: boolean,
}

export type PanelSpec = {
	WidthScale: number,
	HeightScale: number,
	MinWidth: number,
	MinHeight: number,
	MaxWidth: number,
	MaxHeight: number,
}

local MARGIN = 12
local HEADER_TOP = 8
local TOP_GAP = 8
local MIN_TOUCH = Tuning.Counter.MinTouchPixels
local LEDGER_WIDTH = 124
local STORE_TAB_WIDTH = 78
local STORE_TAB_LEFT = MARGIN + LEDGER_WIDTH + TOP_GAP
local COMPACT_WIDTH = 430
local CALENDAR_HEIGHT = 40
local CALENDAR_COMPACT_HEIGHT = 36
local CALENDAR_WIDTH_SCALE = 0.44
local CALENDAR_MIN_WIDTH = 164
local CALENDAR_MAX_WIDTH = 360
local HOLIDAY_HEIGHT = 30

local MODAL_PRIORITY: { [string]: number } = table.freeze({
	Store = 1,
	Computer = 1,
	Run = 2,
	Opening = 3,
})

local HudLayout = {}

HudLayout.Margin = MARGIN
HudLayout.HeaderTop = HEADER_TOP
HudLayout.TopGap = TOP_GAP
HudLayout.MinTouch = MIN_TOUCH
HudLayout.LedgerWidth = LEDGER_WIDTH
HudLayout.StoreTabWidth = STORE_TAB_WIDTH
HudLayout.StoreTabLeft = STORE_TAB_LEFT
HudLayout.CompactWidth = COMPACT_WIDTH
HudLayout.CalendarHeight = CALENDAR_HEIGHT
HudLayout.CalendarCompactHeight = CALENDAR_COMPACT_HEIGHT
HudLayout.CalendarWidthScale = CALENDAR_WIDTH_SCALE
HudLayout.CalendarMinWidth = CALENDAR_MIN_WIDTH
HudLayout.CalendarMaxWidth = CALENDAR_MAX_WIDTH
HudLayout.HolidayHeight = HOLIDAY_HEIGHT

-- Distinct ScreenGui layers so toasts always appear above modals and phase panels sit above Store/Computer.
HudLayout.DisplayOrder = table.freeze({
	Hud = 1,
	Computer = 2,
	Run = 3,
	Opening = 4,
	Holiday = 5,
	Notices = 10,
})

HudLayout.ModalAttribute = "ActiveModal"
HudLayout.HolidayVisibleAttribute = "HolidayCountdownVisible"

HudLayout.RunPanel = table.freeze({
	WidthScale = 0.92,
	HeightScale = 0.88,
	MinWidth = 260,
	MinHeight = 200,
	MaxWidth = 460,
	MaxHeight = 500,
	ButtonHeight = MIN_TOUCH,
	Padding = 14,
})

HudLayout.ComputerPanel = table.freeze({
	WidthScale = 0.94,
	HeightScale = 0.88,
	MinWidth = 280,
	MinHeight = 200,
	MaxWidth = 520,
	MaxHeight = 440,
	HeaderHeight = 56,
	CloseSize = MIN_TOUCH,
	RowHeight = 52,
	RowButtonHeight = MIN_TOUCH,
	RowButtonMinWidth = 88,
	FooterHeight = 36,
	Padding = 12,
})

function HudLayout.IsCompact(viewportWidth: number): boolean
	return viewportWidth > 0 and viewportWidth < COMPACT_WIDTH
end

function HudLayout.LedgerRect(): Rect
	return {
		X = MARGIN,
		Y = HEADER_TOP,
		Width = LEDGER_WIDTH,
		Height = MIN_TOUCH,
	}
end

function HudLayout.StoreTabRect(): Rect
	return {
		X = STORE_TAB_LEFT,
		Y = HEADER_TOP,
		Width = STORE_TAB_WIDTH,
		Height = MIN_TOUCH,
	}
end

function HudLayout.CalendarRect(viewportWidth: number): CalendarLayout
	if HudLayout.IsCompact(viewportWidth) then
		return {
			X = MARGIN,
			Y = HEADER_TOP + MIN_TOUCH + TOP_GAP,
			Width = math.max(120, viewportWidth - 2 * MARGIN),
			Height = CALENDAR_COMPACT_HEIGHT,
			Compact = true,
		}
	end
	local effectiveWidth = if viewportWidth > 0 then viewportWidth else 800
	local width =
		math.clamp(math.floor(effectiveWidth * CALENDAR_WIDTH_SCALE), CALENDAR_MIN_WIDTH, CALENDAR_MAX_WIDTH)
	return {
		X = effectiveWidth - MARGIN - width,
		Y = HEADER_TOP,
		Width = width,
		Height = CALENDAR_HEIGHT,
		Compact = false,
	}
end

function HudLayout.HintTop(viewportWidth: number, holidayVisible: boolean?): number
	local top = HEADER_TOP + MIN_TOUCH + TOP_GAP
	if HudLayout.IsCompact(viewportWidth) then
		top += CALENDAR_COMPACT_HEIGHT + TOP_GAP
	end
	return top + (if holidayVisible then HOLIDAY_HEIGHT + TOP_GAP else 0)
end

function HudLayout.PanelSize(viewportWidth: number, viewportHeight: number, spec: PanelSpec): (number, number)
	local width = math.clamp(math.floor(viewportWidth * spec.WidthScale), spec.MinWidth, spec.MaxWidth)
	local height = math.clamp(math.floor(viewportHeight * spec.HeightScale), spec.MinHeight, spec.MaxHeight)
	return width, height
end

function HudLayout.CanOpenModal(current: unknown, candidate: string): boolean
	local nextPriority = MODAL_PRIORITY[candidate]
	if not nextPriority then
		return false
	end
	if type(current) ~= "string" or current == "" or current == candidate then
		return true
	end
	local currentPriority = MODAL_PRIORITY[current] or 0
	return nextPriority >= currentPriority
end

local function rect(x: number, y: number, width: number, height: number): Rect
	return { X = x, Y = y, Width = width, Height = height }
end

-- Reserve the native mobile controls even when the player has not touched the movement pad yet.
function HudLayout.TouchZones(width: number, height: number): (Rect, Rect)
	return rect(0, height - 170, 170, 170), rect(width - 124, height - 170, 124, 170)
end

function HudLayout.Express(width: number, height: number, touch: boolean)
	local dashboardWidth = math.min(if width < 500 then 282 else 296, width - 24)
	local wide = width >= 660
	local routeWidth = if wide then 176 else math.min(176, math.floor(width / 2) - 44)
	local dashboardX = width - dashboardWidth - 12
	local cash = if wide then rect(64, 10, 124, 44) else rect(12, 122, routeWidth, 32)
	local badgesY = if wide then 60 else 160
	local narrowDashboard = dashboardX < 64
	local toggleY = if narrowDashboard then badgesY + 70 else 10
	local trackerY = badgesY + (if narrowDashboard then 122 else 70)
	local routeBottom = if touch then height - 178 else height - 112
	local routeHeight = math.max(0, math.min(164, routeBottom - trackerY))

	local thumb, jump = HudLayout.TouchZones(width, height)
	local betweenControls = jump.X - thumb.Width - 24
	local touchBeside = betweenControls >= 5 * MIN_TOUCH + 4 * 8
	local touchWidth = math.min(460, if touchBeside then betweenControls else width - 24)
	local touchX = if touchBeside
		then math.floor((thumb.Width + jump.X - touchWidth) / 2)
		else math.floor((width - touchWidth) / 2)
	local touchY = height - (if touchBeside then 12 else 178) - 96
	local compactCue = touch and wide and height < 382
	local subtitleHeight = if compactCue then 44 elseif touch and touchBeside then 48 else 54
	local preferredSubtitle = if touch
		then touchY - (if touchBeside then 18 else 8) - subtitleHeight
		else height - 70 - subtitleHeight
	local subtitleY = if compactCue
		then 118
		elseif wide then preferredSubtitle
		else math.max(198, preferredSubtitle)
	local showLegend = not touch and width >= 760 and height >= 400
	local compactX = math.max(dashboardX, math.ceil(width / 2 + 36))
	local compactRight = if subtitleY + subtitleHeight <= jump.Y then width else jump.X
	local centerSubtitleWidth = math.min(560, width - (if showLegend then 488 else 24))
	local alignWithTouch = touch and touchBeside
	local subtitleWidth = if compactCue
		then compactRight - compactX - 12
		elseif alignWithTouch then touchWidth
		else centerSubtitleWidth
	local subtitleX = if compactCue
		then compactX
		elseif alignWithTouch then touchX
		else math.floor((width - subtitleWidth) / 2)

	local railX = if wide
		then math.max(200, math.min(math.floor((width - 432) / 2), dashboardX - 280))
		else routeWidth + 24
	local railY = if wide then 10 else 122
	local railWidth = math.min(432, (if wide then dashboardX else width) - railX - 12)
	local railBottom = math.min(
		math.max(railY + 68, height / 2 - 26),
		math.max((if compactCue then height else subtitleY) - 8, railY + 68)
	)
	local available = railBottom - railY
	local compactNote = available < 168
	local noteY = if compactNote then railY else railY + 68

	local modalX = if wide then math.max(math.floor(width * 0.61), width - 532) else 12
	local modalY = if wide then 10 else math.floor(height * 0.56)
	local ammoRight = if compactCue then jump.X - 8 else width - 12
	local ammoX = math.max(ammoRight - 162, math.ceil(width / 2 + 36))
	local ammoY = if compactCue
		then math.max(subtitleY + subtitleHeight + 6, height / 2 - 16)
		else math.floor(height / 2) - 16
	local modal = rect(modalX, modalY, width - modalX - 12, math.min(620, height - modalY - 12))
	return {
		Dashboard = rect(dashboardX, 10, dashboardWidth, 102),
		Currency = cash,
		Badges = rect(12, badgesY, routeWidth, 64),
		RouteToggle = rect(12, toggleY, MIN_TOUCH, MIN_TOUCH),
		RouteTracker = rect(12, trackerY, routeWidth, routeHeight),
		TouchControls = rect(touchX, touchY, touchWidth, 96),
		Subtitle = rect(subtitleX, math.max(2, subtitleY), subtitleWidth, subtitleHeight),
		Boss = rect(railX, railY, railWidth, 24),
		Noticed = rect(railX, railY + 32, railWidth, 28),
		Toasts = rect(railX, railY + 68, railWidth, math.max(0, math.min(76, available - 68))),
		FieldNote = rect(railX, noteY, railWidth, math.min(220, railBottom - noteY)),
		Ammo = rect(ammoX, ammoY, ammoRight - ammoX, 32),
		Legend = rect(width - 232, height - 108, 220, 96),
		ShowLegend = showLegend,
		CompactSubtitle = false,
		CompactNote = compactNote,
		RunModal = modal,
	}
end

return table.freeze(HudLayout)
