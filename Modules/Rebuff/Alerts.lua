if not Hemlock then return end

--[[*** Alerts ***
	A text and a sound when a poison is almost gone from a weapon, and when it is gone. Only for a hand that has a poison
	chosen in the menu, and nothing runs while the tracking or the alerts are off. The game has no event for the charges on every
	version, so it looks once per second.
]]--
local _, ns = ...
local L = ns.L

local MAINHAND, OFFHAND = 16, 17
local SLOTS = { MAINHAND, OFFHAND }
local LOW_SECONDS, LOW_CHARGES = 60, 10
local QUIET_AFTER_LOADING = 4	-- seconds

local quietUntil = 0
local watched = { [MAINHAND] = {}, [OFFHAND] = {} }	-- weapon, active, warned, missing
local messages

local function Announce(text, active, color, sound)
	if not messages then
		messages = CreateFrame("MessageFrame", nil, UIParent)
		messages:SetSize(512, 80)
		messages:SetPoint("CENTER", 0, 120)
		messages:SetFrameStrata("HIGH")
		messages:SetFontObject(GameFontNormalLarge)
		messages:SetJustifyH("CENTER")
		messages:SetInsertMode("BOTTOM")
		messages:SetTimeVisible(4)
		messages:SetFadeDuration(1)
	end
	local name = active.item and Hemlock:GetLabel(active.item, active.rank) or L["other_poison"]
	messages:AddMessage(text:format(name), color:GetRGB())
	PlaySound(sound, "Master")
end

local locations = {}
for _, slot in ipairs(SLOTS) do locations[slot] = ItemLocation:CreateFromEquipmentSlot(slot) end

-- Tells two weapons of the same kind apart
local function GetWeapon(slot)
	return C_Item.DoesItemExist(locations[slot]) and C_Item.GetItemGUID(locations[slot]) or nil
end

local function Check(slot)
	local weapon = GetWeapon(slot)
	if watched[slot].weapon ~= weapon then watched[slot] = { weapon = weapon } end	-- changed by the player
	local state = watched[slot]
	local active, isUnknown = ns.GetActive(slot)
	if isUnknown then return end

	if active then
		state.active = active
		state.missing = false
		local isLow = active.secondsLeft > 0 and active.secondsLeft <= LOW_SECONDS
			or active.charges > 0 and active.charges <= LOW_CHARGES
		if isLow and not state.warned then
			Announce(slot == MAINHAND and L["low_main"] or L["low_off"], active, YELLOW_FONT_COLOR,
				SOUNDKIT.ALARM_CLOCK_WARNING_3)
		end
		state.warned = isLow
	elseif state.active then
		-- Not at the first look: while a poison is replaced there may be none for a moment
		if state.missing then
			Announce(slot == MAINHAND and L["gone_main"] or L["gone_off"], state.active, RED_FONT_COLOR,
				SOUNDKIT.RAID_WARNING)
			watched[slot] = { weapon = weapon }
		else
			state.missing = true
		end
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:SetScript("OnEvent", function() quietUntil = GetTime() + QUIET_AFTER_LOADING end)

local ticker

function ns.StopAlerts()
	if not ticker then return end
	ticker:Cancel()
	ticker = nil
	watched = { [MAINHAND] = {}, [OFFHAND] = {} }
end

-- Stopped before
function ns.StartAlerts()
	ticker = C_Timer.NewTicker(1, function()
		if GetTime() < quietUntil then return end
		for _, slot in ipairs(SLOTS) do
			if ns.HasChosen(slot) then
				Check(slot)
			elseif next(watched[slot]) then
				watched[slot] = {}	-- start over when one is chosen again
			end
		end
	end)
end
