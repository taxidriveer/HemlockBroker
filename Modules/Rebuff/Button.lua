if not Hemlock then return end

--[[*** Button over the bar, or over a poison in the menu ***
	The button on the bar belongs to the display, and the game doesn't let it put a poison on a weapon. So while the
	mouse is on it, an invisible protected button of ours lies over it and gets the clicks. In combat the game locks it,
	so it is hidden then. (Tried and removed: leaving it there during a fight. It can't follow the bar, and a second click
	uses up another poison.) Not attached to the display: the game would then lock that one too. Dragging goes on to the
	display, Titan Panel moves its buttons that way. The menus of the game can't do it either, so the same button also lies
	over the poison that the mouse is on there.
	ns.CoverButton(owner)    owner: the button of the display
	ns.CoverButton(owner, choice)    owner: a line of the menu. choice: { item, rank, slot }
	ns.UpdateCover()         when the display may have changed its size
]]--
local _, ns = ...

local MAINHAND, OFFHAND = 16, 17

local button, owner, choice
local applying = false	-- this click is for a weapon
local dragging = false	-- the display is moving its button
local dragged = false	-- letting go of the mouse is not a click then

local function Hide()
	if button:IsShown() and not dragging and not InCombatLockdown() then button:Hide() end
end

local function StartDrag()
	local script = owner:GetScript("OnDragStart")
	if not script then return end
	dragging, dragged = true, true
	ns.HidePanel()
	script(owner, "LeftButton")
end

local function StopDrag()
	if not dragging then return end
	dragging = false
	local script = owner:GetScript("OnDragStop")
	if script then script(owner) end
	Hide()
end

local function Place()
	local left, bottom = owner:GetLeft(), owner:GetBottom()
	if not left then return false end
	local scale = owner:GetEffectiveScale() / button:GetEffectiveScale()
	button:ClearAllPoints()
	button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
	button:SetSize(owner:GetWidth() * scale, owner:GetHeight() * scale)
	return true
end

-- Just before the click: what it puts on which weapon. On the bar that is a click with Shift, left for the main hand and
-- right for the off hand
local function Prepare(_, mouseButton)
	applying = false
	if InCombatLockdown() then return end
	button:SetAttribute("*type1", nil)
	button:SetAttribute("*type2", nil)
	local isLeft = mouseButton == "LeftButton"
	if dragged or not isLeft and mouseButton ~= "RightButton" then return end
	if choice and not isLeft or not choice and not IsShiftKeyDown() then return end
	applying = true
	if ns.HideQuestion then ns.HideQuestion() end
	if choice then ns.Choose(choice.slot, choice.item.ranks[choice.rank]) end
	if UnitCastingInfo("player") then return end	-- still busy with the other hand
	local nextApply = choice or ns.GetApply(isLeft and MAINHAND or OFFHAND)
	if choice then choice.active = ns.GetActive(choice.slot) end
	if nextApply.done then
		return
	elseif nextApply.problem then
		ns.ShowError(nextApply.problem)
	elseif nextApply.active and ns.Ask then
		ns.Ask(nextApply.item, nextApply.rank, nextApply.slot, nextApply.active)
	else
		button:SetAttribute("item", "item:" .. nextApply.item.ranks[nextApply.rank])
		button:SetAttribute("*target-slot" .. (isLeft and 1 or 2), nextApply.slot)
		button:SetAttribute("*type" .. (isLeft and 1 or 2), "item")
		ns.NoteApplied(nextApply.slot)
	end
end

local function Create()
	button = CreateFrame("Button", "HemlockBrokerButton", UIParent, "SecureActionButtonTemplate")
	button:Hide()
	button:RegisterForClicks("AnyUp")
	button:SetAttribute("useOnKeyDown", false)
	button:SetScript("PreClick", Prepare)
	button:SetScript("PostClick", function(_, mouseButton)
		if applying then
			if choice then Menu.GetManager():CloseMenus() end
		elseif not choice and not dragged then
			ns.OnBarClick(owner, mouseButton)
		end
	end)
	button.light = button:CreateTexture(nil, "ARTWORK")	-- the line of the menu loses its own
	button.light:SetAllPoints()
	button.light:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	button.light:SetBlendMode("ADD")
	button:HookScript("OnMouseDown", function(_, mouseButton)
		dragged = false
		if not choice and mouseButton == "LeftButton" and not IsShiftKeyDown() then ns.PrepareNextCraft() end
	end)
	button:RegisterForDrag("LeftButton")
	button:SetScript("OnDragStart", StartDrag)
	button:SetScript("OnDragStop", StopDrag)
	-- The line of the menu under it has shown the tooltip, but then loses the mouse
	button:SetScript("OnEnter", function()
		if choice then ns.ShowItemTooltip(button, choice.item.ranks[choice.rank]) end
	end)
	button:SetScript("OnLeave", function()
		ns.HideTooltip(button)
		Hide()
	end)
	button:SetScript("OnHide", ns.HideTooltip)
	button:SetScript("OnUpdate", function()
		if not owner:IsVisible() then Hide() end
	end)
	button:RegisterEvent("PLAYER_REGEN_DISABLED")	-- just before the game locks it
	button:SetScript("OnEvent", function()
		StopDrag()
		Hide()
	end)
end

function ns.CoverButton(newOwner, newChoice)
	if InCombatLockdown() or dragging then return end
	if not button then Create() end
	owner, choice = newOwner, newChoice
	button:SetFrameStrata(choice and "TOOLTIP" or "FULLSCREEN_DIALOG")	-- above the menus
	button.light:SetShown(choice ~= nil)
	if Place() then button:Show() end
end

function ns.UpdateCover()
	if button and button:IsShown() and not dragging and not InCombatLockdown() then Place() end
end
