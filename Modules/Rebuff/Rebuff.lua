if not Hemlock then return end

--[[*** Poisons on the weapons ***
	Everything in this folder is only for that: applying them, and the alerts when they run out.
	Hemlock Broker works without it: delete the folder, and its lines in HemlockBroker.toc.
	The player chooses a poison and its rank for each hand, saved as the ID of the item. A click on the bar with Shift
	applies it.

	ns.Rebuff, called by HemlockBroker.lua:
	Start()             at login
	Update()            the bar has changed
	OnEnter(frame)      the mouse is on the bar
	AddHints(content)   lines for the panel
	AddMenu(menu)       lines for the menu of the bar
	option              turns it all on or off: while it is off, only Start, Update and AddMenu are called
	alertsOption        only the alerts, does nothing while the other one is off
]]--
local _, ns = ...
local L = ns.L

local Rebuff = {}
ns.Rebuff = Rebuff

local MAINHAND, OFFHAND = 16, 17
local JUST_APPLIED = 8	-- seconds: the cast, and the moment until the game tells what is on the weapon

local hands	-- [slot] = ID of the chosen poison or false, saved
local appliedAt = { [MAINHAND] = -JUST_APPLIED, [OFFHAND] = -JUST_APPLIED }

local function GetChosen(slot)
	for _, item in ipairs(ns.items) do
		for rank, itemID in ipairs(item.isPoison and item.name and item.ranks or {}) do
			if itemID == hands[slot] then return item, rank end
		end
	end
end

function ns.HasChosen(slot)
	return hands[slot] ~= false
end

function ns.Choose(slot, itemID)
	hands[slot] = itemID
	ns.Update()
end

-- For a click: { item, rank, slot, active }, { problem }, or { done } right after applying. active: what it replaces
function ns.GetApply(slot)
	local item, rank = GetChosen(slot)
	if not item then
		return { problem = (slot == MAINHAND and L["choose_main"] or L["choose_off"]):format(L["menu_poisons"]) }
	end
	if not GetInventoryItemID("player", slot) then return { problem = L["no_weapon"] } end
	-- Renewing can wait, that click was only one too many
	if GetTime() - appliedAt[slot] < JUST_APPLIED then return { done = true } end
	if not ns.IsCarried(item.ranks[rank]) then return { problem = L["none_left"]:format(Hemlock:GetLabel(item, rank)) } end
	return { item = item, rank = rank, slot = slot, active = ns.GetActive(slot) }
end

-- A click has just put a poison on this weapon
function ns.NoteApplied(slot)
	appliedAt[slot] = GetTime()
	ns.QueueUpdate()
	C_Timer.After(JUST_APPLIED + 0.1, ns.QueueUpdate)
end

--[[*** Panel ***]]--

local function GetHint(slot)
	local text = slot == MAINHAND and L["next_main"] or L["next_off"]
	if not GetChosen(slot) then return "|cff808080" .. text:format(L["a_poison"]) .. "|r" end	-- a click tells how to choose
	local apply = ns.GetApply(slot)
	if apply.done then return L["just_applied"] end
	if apply.problem then return "|cff808080" .. apply.problem .. "|r" end
	return text:format(Hemlock:GetLabel(apply.item, apply.rank))
end

function Rebuff.AddHints(content)
	for _, slot in ipairs({ MAINHAND, OFFHAND }) do
		if GetInventoryItemID("player", slot) then
			tinsert(content, { left = (slot == MAINHAND and L["shift_left"] or L["shift_right"]):format(GetHint(slot)) })
		end
	end
end

--[[*** Menu ***]]--

-- The tooltip of the game for a poison
function ns.ShowItemTooltip(owner, itemID)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink("item:" .. itemID)
	GameTooltip:Show()
end

-- The poison for one hand, from what is in the bags. Each rank has its own line. A click applies it, with our button over
-- the line, and it is remembered for the bar. Without that button it is only remembered: in combat, or none in the bags
local function AddHand(menu, slot)
	local function IsChosen(itemID) return hands[slot] == itemID end
	local function Choose(itemID)
		ns.Choose(slot, itemID)
		if itemID and InCombatLockdown() then ns.ShowError(ERR_NOT_IN_COMBAT) end
	end
	local function AddChoice(text, itemID)
		local radio = menu:CreateRadio(text, IsChosen, Choose, itemID)
		radio:SetResponse(MenuResponse.Refresh)
		return radio
	end
	AddChoice(NONE, false)
	for _, item in ipairs(ns.items) do
		for rank, itemID in ipairs(item.isPoison and item.name and item.ranks or {}) do
			if ns.IsCarried(itemID) or IsChosen(itemID) then
				local radio = AddChoice(ns.IconText(item) .. " " .. Hemlock:GetLabel(item, rank), itemID)
				radio:SetOnLeave(ns.HideTooltip)
				radio:SetOnEnter(function(frame)
					ns.ShowItemTooltip(frame, itemID)
					if ns.IsCarried(itemID) and GetInventoryItemID("player", slot) then
						ns.CoverButton(frame, { item = item, rank = rank, slot = slot })
					end
				end)
			end
		end
	end
end

function Rebuff.AddMenu(menu)
	local poisons = menu:CreateButton(L["menu_poisons"])
	-- Grey while the mode is off, also when that changes in the open menu. The tooltip tells why
	poisons:SetEnabled(function() return Rebuff.option.get() end)
	poisons:SetOnEnter(function(frame)
		if Rebuff.option.get() then return end
		GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["menu_poisons"], 1, 1, 1)
		GameTooltip:AddLine(L["mode_is_off"]:format(Rebuff.option.title, L["menu_options"]), nil, nil, nil, true)
		GameTooltip:Show()
	end)
	poisons:SetOnLeave(ns.HideTooltip)
	AddHand(poisons:CreateButton(INVTYPE_WEAPONMAINHAND), MAINHAND)
	AddHand(poisons:CreateButton(INVTYPE_WEAPONOFFHAND), OFFHAND)
end

local bar	-- the button of the display that the mouse was on last

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		-- The mouse may still be on the bar
		if bar and bar:IsVisible() and bar:IsMouseOver() then ns.CoverButton(bar) end
		return
	end
	-- The cast was stopped: that hand has to be done again
	if event ~= "WEAPON_ENCHANT_CHANGED" then
		appliedAt[MAINHAND], appliedAt[OFFHAND] = -JUST_APPLIED, -JUST_APPLIED
	end
	-- These come all the time in a fight, and only the lines in the panel depend on them
	if ns.IsPanelShown() then ns.QueueUpdate() end
end)

-- While it is off nothing runs: no events, no look at the weapons
local function SetActive(isActive)
	ns.StopAlerts()
	eventFrame:UnregisterAllEvents()
	if not isActive then return end
	eventFrame:RegisterEvent("WEAPON_ENCHANT_CHANGED")
	eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
	eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
	eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
	if Rebuff.alertsOption.get() then ns.StartAlerts() end
end

-- Turns everything in this folder on or off. In the menu, and on our page in the options of the game
Rebuff.option = {
	key = "rebuff",
	title = L["menu_rebuff"],
	description = L["menu_rebuff_desc"],
	default = false,
	get = function() return HemlockBrokerDBPC.rebuff == true end,
	set = function(isOn)
		HemlockBrokerDBPC.rebuff = isOn or nil
		SetActive(isOn)
		ns.Update()
	end,
}

Rebuff.alertsOption = {
	key = "alerts",
	needs = Rebuff.option,
	title = L["menu_alerts"],
	description = L["menu_alerts_desc"],
	default = true,
	get = function() return not HemlockBrokerDBPC.noAlerts end,
	set = function(isOn)
		HemlockBrokerDBPC.noAlerts = not isOn or nil
		SetActive(Rebuff.option.get())
	end,
}

--[[*** Start ***]]--

function Rebuff.OnEnter(frame)
	bar = frame
	ns.CoverButton(frame)
end

Rebuff.Update = ns.UpdateCover

function Rebuff.Start()
	HemlockBrokerDBPC.hands = HemlockBrokerDBPC.hands or { [MAINHAND] = false, [OFFHAND] = false }
	hands = HemlockBrokerDBPC.hands
	SetActive(Rebuff.option.get())
end
