local version = select(4, GetBuildInfo())
if not Hemlock or version < 16000 or version >= 20000 then return end

--[[*** Question before a poison replaces another ***
	WoW Forever only: the Classic versions ask by themselves. Looks and sounds like the popups of the game, but it can't
	be one: "Replace" is the click that puts the poison on the weapon, and the game only allows that with a protected
	button.
	ns.Ask(item, rank, slot, active)     shows the question
	ns.HideQuestion()
]]--
local _, ns = ...
local L = ns.L

local MAINHAND = 16
local WIDTH, TEXT_WIDTH, PADDING = 420, 390, 18		-- like the wide popups of the game
local BUTTON_WIDTH, BUTTON_HEIGHT, BUTTON_GAP = 128, 21, 10

local question

function ns.HideQuestion()
	if question and question:IsShown() and not InCombatLockdown() then question:Hide() end
end

local function CreateButton(template, point)
	local button = CreateFrame("Button", nil, question, template)
	button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
	button:SetPoint(point, question, "BOTTOM", (point == "BOTTOMRIGHT" and -1 or 1) * BUTTON_GAP / 2, PADDING)
	button:SetNormalFontObject("GameFontNormal")
	button:SetHighlightFontObject("GameFontHighlight")
	button:SetNormalTexture("Interface\\Buttons\\UI-DialogBox-Button-Up")
	button:SetPushedTexture("Interface\\Buttons\\UI-DialogBox-Button-Down")
	button:SetHighlightTexture("Interface\\Buttons\\UI-DialogBox-Button-Highlight", "ADD")
	for _, texture in ipairs({ button:GetNormalTexture(), button:GetPushedTexture(), button:GetHighlightTexture() }) do
		texture:SetTexCoord(0, 1, 0, 0.71875)
	end
	return button
end

local function CreateQuestion()
	question = CreateFrame("Frame", "HemlockBrokerQuestion", UIParent)
	question:Hide()
	question:SetPoint("TOP", 0, -135)
	question:SetFrameStrata("DIALOG")
	question:EnableMouse(true)
	tinsert(UISpecialFrames, "HemlockBrokerQuestion")	-- closes with Escape

	local background = question:CreateTexture(nil, "BACKGROUND", nil, -7)
	background:SetAtlas("UI-DialogBox-Background-Dark")
	background:SetPoint("TOPLEFT", 7, -7)
	background:SetPoint("BOTTOMRIGHT", -7, 7)
	local border = question:CreateTexture(nil, "BACKGROUND", nil, -4)
	border:SetAtlas("UI-DiamondDialogBox-Border")
	border:SetAllPoints()

	question.text = question:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	question.text:SetWidth(TEXT_WIDTH)
	question.text:SetPoint("TOP", 0, -PADDING)

	question.yes = CreateButton("SecureActionButtonTemplate", "BOTTOMRIGHT")
	question.yes:SetText(L["replace"])
	question.yes:RegisterForClicks("LeftButtonUp")
	question.yes:SetAttribute("useOnKeyDown", false)
	question.yes:SetAttribute("type", "item")
	question.yes:SetScript("PostClick", function()
		ns.NoteApplied(question.slot)
		ns.HideQuestion()
	end)
	local no = CreateButton(nil, "BOTTOMLEFT")
	no:SetText(CANCEL)
	no:SetScript("OnClick", ns.HideQuestion)

	question:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_MAINMENU_OPEN) end)
	question:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE) end)
	-- Just before the game locks the button
	question:RegisterEvent("PLAYER_REGEN_DISABLED")
	question:SetScript("OnEvent", ns.HideQuestion)
end

-- item, rank: the new poison. active: from ns.GetActive
function ns.Ask(item, rank, slot, active)
	if not question then CreateQuestion() end
	question.yes:SetAttribute("item", "item:" .. item.ranks[rank])
	question.yes:SetAttribute("target-slot", slot)
	question.slot = slot

	-- Both with their rank, or none
	local function GetName(poison, poisonRank)
		return active.rank and Hemlock:GetLabel(poison, poisonRank) or poison.name
	end
	local current = active.item and GetName(active.item, active.rank) or L["other_poison"]
	local new = GetName(item, rank)
	-- Never a new line between the number and its unit
	local time = SecondsToTime(active.secondsLeft, active.secondsLeft >= 60):gsub(" ", "\194\160")
	question.text:SetFormattedText("%s\n\n%s",
		(slot == MAINHAND and L["active_main"] or L["active_off"]):format(current, time),
		new == current and L["ask_replace"] or L["ask_replace_with"]:format(new))
	question:SetSize(WIDTH, 3 * PADDING + question.text:GetStringHeight() + BUTTON_HEIGHT)
	question:Show()
end
