if not Hemlock then return end

--[[*** Panel under the bar ***
	Looks like a tooltip, but its poisons can be clicked to craft them, and dragged to change their order.
	ns.ShowPanel(owner, getContent)    owner: the button of the display. getContent: returns a list of
	                                   { left, right, icon, item }    a poison or powder
	                                   { left }                       a line of text
	                                   {}                             a separator
	ns.RefreshPanel()                  when the stocks have changed
	ns.HidePanel()
	ns.IsPanelShown()
	ns.HideTooltip(owner)              only if it is still the one of owner
]]--
local _, ns = ...

local PADDING, ROW_HEIGHT, LINE_HEIGHT, SEPARATOR_HEIGHT = 10, 24, 16, 11
local ICON_SIZE, GAP, MIN_WIDTH = 20, 6, 220
local DRAG_START = 3	-- pixels that the mouse may move during a click
local SLIDE_SPEED = 15	-- higher is faster
local HIDE_DELAY = 0.2	-- seconds, to get from the bar to the panel

local panel, owner, getContent
local rows = {}		-- [item] = its button
local lines, separators = {}, {}
local away = 0
local menuOpen = false	-- the one of a poison, next to the panel
local pressed, pressedAt	-- the row under the button of the mouse, and where the mouse was
local dragged, grabbedAt	-- the item that the player is moving, and where in its row the mouse holds it
local noClick		-- was just dragged: letting go of the button must not craft it

-- Is there room on the right of the panel?
local function HasRoom(width)
	return (panel:GetRight() or 0) + width < UIParent:GetWidth() * UIParent:GetEffectiveScale() / panel:GetEffectiveScale()
end

-- What a click on the poison does, next to the panel so that it covers nothing
local function ShowRowTooltip(row)
	if menuOpen or dragged then return end
	GameTooltip:SetOwner(row, "ANCHOR_NONE")
	if HasRoom(250) then
		GameTooltip:SetPoint("TOPLEFT", row, "TOPRIGHT", PADDING + 4, 0)
	else
		GameTooltip:SetPoint("TOPRIGHT", row, "TOPLEFT", -PADDING - 4, 0)
	end
	GameTooltip:SetText(row.left:GetText(), 1, 1, 1)
	local hint = ns.GetRowHint(row.item)
	if hint then GameTooltip:AddLine(hint, nil, nil, nil, true) end
	GameTooltip:AddLine(ns.ColorLabel(Hemlock:L("clicktoset")))
	GameTooltip:AddLine(ns.L["set_order"])
	GameTooltip:Show()
end

function ns.HideTooltip(owner)
	if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

-- Like a submenu: level with the poison, and the panel stays
local function OpenRowMenu(row)
	ns.HideTooltip(row)
	local y = row:GetTop() - panel:GetTop()
	local menu = ns.OpenItemMenu(panel, row.item)
	if not menu then return end
	menuOpen = true
	menu:SetClosedCallback(function() menuOpen = false end)
	menu:ClearAllPoints()
	if HasRoom(300) then
		menu:SetPoint("TOPLEFT", panel, "TOPRIGHT", 2, y)
	else
		menu:SetPoint("TOPRIGHT", panel, "TOPLEFT", -2, y)
	end
end

-- y: from the top of the panel, down
local function SetRowY(row, y)
	row.y = y
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", PADDING, -y)
	row:SetPoint("TOPRIGHT", -PADDING, -y)
end

local function MouseY()
	local _, y = GetCursorPosition()
	return panel:GetTop() - y / panel:GetEffectiveScale()
end

local function SetLifted(row, lifted)
	row.back:SetShown(lifted)
	row:SetFrameLevel(panel:GetFrameLevel() + (lifted and 10 or 1))
end

local function Drop()
	if not dragged then return end
	SetLifted(rows[dragged], false)
	dragged = nil
	-- The click would come in the same moment
	C_Timer.After(0.1, function() noClick = nil end)
end

local function StartDrag(row)
	ns.HideTooltip(row)
	dragged, noClick = row.item, row.item
	grabbedAt = pressedAt - row.y
	SetLifted(row, true)
end

local function CreateRow()
	local row = CreateFrame("Button", nil, panel)
	row:SetHeight(ROW_HEIGHT)
	row:RegisterForClicks("AnyUp")
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.back = row:CreateTexture(nil, "BACKGROUND")	-- while it lies over the others
	row.back:SetAllPoints()
	row.back:SetColorTexture(0.1, 0.1, 0.12, 0.95)
	row.back:Hide()
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ICON_SIZE, ICON_SIZE)
	row.icon:SetPoint("LEFT")
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.left = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	row.right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	row.left:SetPoint("LEFT", row.icon, "RIGHT", GAP, 0)
	row.right:SetPoint("RIGHT", -2, 0)
	row:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			OpenRowMenu(row)
		elseif button == "LeftButton" and row.item ~= noClick then
			ns.Craft(row.item)
		end
	end)
	-- The game has its own dragging, but it only starts after more pixels, and then the mouse is not where it was
	row:HookScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		pressed, pressedAt = row, MouseY()
		ns.PrepareCraft(row.item)
	end)
	-- Also comes when the mouse is somewhere else by then
	row:HookScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" then return end
		pressed = nil
		Drop()
	end)
	row:SetScript("OnEnter", ShowRowTooltip)
	row:SetScript("OnLeave", ns.HideTooltip)
	row:SetScript("OnHide", ns.HideTooltip)
	return row
end

local function CreateLine()
	return panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
end

local function CreateSeparator()
	local separator = panel:CreateTexture(nil, "ARTWORK")
	separator:SetHeight(1)
	separator:SetColorTexture(1, 1, 1, 0.2)
	return separator
end

local function Refresh()
	local used, shown = { line = 0, separator = 0 }, {}
	local function Next(kind, pool, create)
		used[kind] = used[kind] + 1
		local element = pool[used[kind]]
		if not element then
			element = create()
			pool[used[kind]] = element
		end
		return element
	end

	local y, width = PADDING, MIN_WIDTH
	for _, entry in ipairs(getContent()) do
		if entry.icon then
			local row = rows[entry.item]
			if not row then
				row = CreateRow()
				row.item = entry.item
				rows[entry.item] = row
			end
			shown[row] = true
			row.icon:SetTexture(entry.icon)
			row.left:SetText(entry.left)
			row.right:SetText(entry.right)
			row.target = y
			-- Or else it slides there. A new row is already shown, but has no place yet
			if not row.y or not panel:IsShown() or not row:IsShown() then SetRowY(row, y) end
			row:Show()
			width = math.max(width, ICON_SIZE + GAP + row.left:GetStringWidth() + 20 + row.right:GetStringWidth())
			y = y + ROW_HEIGHT
		elseif entry.left then
			local line = Next("line", lines, CreateLine)
			line:SetText(entry.left)
			line:SetPoint("TOPLEFT", PADDING, -y)
			width = math.max(width, line:GetStringWidth())
			y = y + LINE_HEIGHT
		else
			local separator = Next("separator", separators, CreateSeparator)
			separator:SetPoint("TOPLEFT", PADDING, -(y + 5))
			separator:SetPoint("TOPRIGHT", -PADDING, -(y + 5))
			separator:Show()
			y = y + SEPARATOR_HEIGHT
		end
	end
	for _, row in pairs(rows) do
		if not shown[row] then row:Hide() end
		if GameTooltip:IsOwned(row) then ShowRowTooltip(row) end	-- its numbers may have changed
	end
	for i = used.line + 1, #lines do lines[i]:SetText("") end
	for i = used.separator + 1, #separators do separators[i]:Hide() end
	panel:SetSize(width + 2 * PADDING, y + PADDING)
end

-- The dragged row follows the mouse, the others slide to the place that Refresh gave them
local function MoveRows(elapsed)
	if pressed and not dragged and math.abs(MouseY() - pressedAt) >= DRAG_START then
		StartDrag(pressed)
	end
	if dragged then
		local mouse = MouseY()
		local first, last
		for item, row in pairs(rows) do
			if row:IsShown() and item.isPoison == dragged.isPoison then
				first = math.min(first or row.target, row.target)
				last = math.max(last or row.target, row.target)
			end
		end
		SetRowY(rows[dragged], math.max(first, math.min(last, mouse - grabbedAt)))
		for item, row in pairs(rows) do
			if item ~= dragged and row:IsShown() and mouse >= row.target and mouse < row.target + ROW_HEIGHT then
				ns.MoveItem(dragged, item)
				break
			end
		end
	end
	for item, row in pairs(rows) do
		if item ~= dragged and row:IsShown() and row.y ~= row.target then
			local distance = row.target - row.y
			SetRowY(row, math.abs(distance) < 0.5 and row.target or row.y + distance * math.min(1, elapsed * SLIDE_SPEED))
		end
	end
end

-- Under the bar, or above it when the bar is at the bottom
local function Place()
	local _, y = owner:GetCenter()
	if not y then return false end
	panel:ClearAllPoints()
	if y * owner:GetEffectiveScale() > UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2 then
		panel:SetPoint("TOPLEFT", owner, "BOTTOMLEFT")
	else
		panel:SetPoint("BOTTOMLEFT", owner, "TOPLEFT")
	end
	return true
end

function ns.IsPanelShown()
	return panel and panel:IsShown()
end

function ns.HidePanel()
	if not panel or not panel:IsShown() then return end
	pressed = nil
	Drop()
	panel:Hide()
end

local function CreatePanel()
	panel = CreateFrame("Frame", "HemlockBrokerPanel", UIParent, "TooltipBackdropTemplate")
	panel:Hide()
	panel:SetFrameStrata("TOOLTIP")
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	panel:SetScript("OnUpdate", function(_, elapsed)
		MoveRows(elapsed)
		if pressed or menuOpen or panel:IsMouseOver() or owner:IsVisible() and owner:IsMouseOver() then
			away = 0
			return
		end
		away = away + elapsed
		if away > HIDE_DELAY then ns.HidePanel() end
	end)
end

function ns.ShowPanel(newOwner, newContent)
	if not panel then CreatePanel() end
	owner, getContent, away = newOwner, newContent, 0
	Refresh()
	if Place() then panel:Show() end
end

function ns.RefreshPanel()
	if panel and panel:IsShown() then Refresh() end
end
