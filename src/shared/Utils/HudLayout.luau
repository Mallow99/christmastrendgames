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

return table.freeze(HudLayout)
