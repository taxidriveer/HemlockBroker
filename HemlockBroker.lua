-- Hemlock only exists for rogues
if not Hemlock then return end

--[[
	Shows the poison stocks of Hemlock on a DataBroker display. The amounts, ranks and hidden poisons are the ones of
	Hemlock, only the prices and Blinding Powder are ours. The display brings the DataBroker library, so there is none in here.
]]--
local _, ns = ...
local L = ns.L

local MAX_SHOWN, DEFAULT_SHOWN = 4, 3	-- icons on the bar
local MAX_AMOUNT, AMOUNT_STEP = 100, 5	-- same as in Hemlock
local REAGENT_ECONOMY = 1225503		-- the talent of WoW Forever: poisons need no reagents

-- The talent only exists there, and so does crafting from the bar
local version = select(4, GetBuildInfo())
local isForever = version >= 16000 and version < 20000

local prices	-- [itemID] = price of one in copper, as seen at the last vendor
local broker	-- what the display shows
local QueueUpdate, NeedsScan	-- further down

-- Puts the poisons on the weapons. nil when its folder was deleted
local Rebuff = ns.Rebuff

-- The player can also turn it off
local function UsesRebuff()
	return Rebuff ~= nil and Rebuff.option.get()
end

--[[*** Errors ***]]--

-- In red like the errors of the game, but those are gone after 2 seconds. Showing the same text again keeps it longer
local RENEW_AFTER = 1.8	-- seconds
local errors = 0

function ns.ShowError(text)
	Hemlock:ShowError(text)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
	errors = errors + 1
	local this = errors
	C_Timer.After(RENEW_AFTER, function()
		if this == errors then Hemlock:ShowError(text) end	-- not when there was a newer one
	end)
end

--[[*** Stocks ***]]--

-- Made with the Poisons skill too, but Hemlock leaves it out: no vendor has the flower for it. The functions of
-- Hemlock work with it all the same, so the amount is saved next to the one of Flash Powder
local blindingPowder = { id = 5530 }

local items = {}
ns.items = items
for _, item in ipairs(Hemlock.items) do tinsert(items, item) end
-- Burning Crusade has no use for it anymore
if version < 20000 then tinsert(items, blindingPowder) end

-- The order that the player gave them by dragging: on the bar, in the panel, in the menu and for crafting.
-- The powders stay below the poisons
local function ApplyOrder()
	local position = {}
	for i, item in ipairs(items) do position[item] = i + 1000 end
	for i, itemID in ipairs(HemlockBrokerDBPC.order or {}) do
		for _, item in ipairs(items) do
			if item.id == itemID then position[item] = i end
		end
	end
	table.sort(items, function(a, b)
		if a.isPoison ~= b.isPoison then return a.isPoison or false end
		return position[a] < position[b]
	end)
end

-- The powders are only for who knows the spell that uses them
local powderSpells = {
	[5140] = { 1856, 1857, 26889 },	-- Vanish
	[5530] = { 2094 },		-- Blind
}

local function KnowsAny(spells)
	for _, spellID in ipairs(spells) do
		if C_SpellBook.IsSpellKnown(spellID) then return true end
	end
	return false
end

-- Poisons, Vanish and Blind need no reagents
local function HasTalent()
	return isForever and C_SpellBook.IsSpellKnown(REAGENT_ECONOMY)
end

-- Hemlock skips recipes without reagents, and with the talent there may be no others. So what we read ourselves counts
-- too: [itemID] = how many it makes, saved
local known

-- The rank picked in Hemlock, or else the best one, that passes the test: rank, itemID
local function FindRank(item, test)
	local picked = Hemlock:GetRank(item)
	for rank = picked or #item.ranks, picked or 1, -1 do
		if test(item.ranks[rank]) then return rank, item.ranks[rank] end
	end
end

local function GetMade(itemID)
	local recipe = Hemlock.recipes[itemID]
	return recipe and recipe.made or known[itemID]
end

-- The rank that a click makes, and how many at a time
local function GetMadeRank(item)
	local rank, itemID = FindRank(item, GetMade)
	if rank then return rank, GetMade(itemID) end
end

-- Can this character make it, or use it?
local function IsKnown(item)
	if item.isPoison then
		return Hemlock:IsLearned(item) or Hemlock:IsLearned(item, known)
	end
	return KnowsAny(powderSpells[item.id])
end

-- What has an amount, is in the bags, or can be made or used by this character
local function GetShown()
	if NeedsScan() and not next(Hemlock.recipes) then return {} end	-- only what is in the bags would be there
	local shown = {}
	for _, item in ipairs(items) do
		-- No name: not loaded yet, or not in this version of the game
		if item.name and not Hemlock:IsExcluded(item) then
			local wanted, count = Hemlock:GetRequirement(item), Hemlock:GetInventory(item)
			if wanted > 0 or count > 0 or IsKnown(item) then tinsert(shown, { item = item, wanted = wanted, count = count }) end
		end
	end
	return shown
end

-- Without the edge that the game draws around its icons
function ns.IconText(item)
	return "|T" .. (Hemlock:GetIcon(item) or 134400) .. ":0:0:0:0:64:64:5:59:5:59|t"
end

local function StockText(stock, text)
	return stock.count < stock.wanted and "|cffff2020" .. text .. "|r" or text
end

--[[*** Cost ***]]--

-- The game only tells prices at a vendor. They stay the same during the visit
local seen = {}

local function RememberPrice(itemID)
	if seen[itemID] then return end
	-- Some are sold in stacks, so ask for many
	local price, sold = Hemlock:GetPrice({ [itemID] = 100 })
	if sold[itemID] then
		prices[itemID] = price / 100
		seen[itemID] = true
	end
end

local function RememberPrices()
	for _, recipe in pairs(Hemlock.recipes) do
		for itemID in pairs(recipe.reagents) do RememberPrice(itemID) end
	end
	for _, item in ipairs(items) do
		if not item.isPoison then RememberPrice(item.id) end
	end
end

-- What a vendor asks for everything that is missing, in copper. nil and why when we can't know
local function GetCost(stocks)
	local needed = {}
	for _, stock in ipairs(stocks) do
		local item, lacking = stock.item, stock.wanted - stock.count
		if lacking > 0 and item.isPoison then
			local _, recipe = Hemlock:GetRecipe(item)
			if recipe then
				local crafts = math.ceil(lacking / recipe.made)
				for itemID, count in pairs(recipe.reagents) do
					needed[itemID] = (needed[itemID] or 0) + count * crafts
				end
			elseif not next(Hemlock.recipes) then
				return
			end
		elseif lacking > 0 and item ~= blindingPowder then
			needed[item.id] = stock.wanted
		end
	end
	if not next(needed) then return end
	local cost = 0
	for itemID, count in pairs(needed) do
		local missing = count - C_Item.GetItemCount(itemID)
		if missing > 0 then
			if not prices[itemID] then return nil, L["no_prices"] end
			cost = cost + math.ceil(prices[itemID] * missing)
		end
	end
	return cost
end

--[[*** Crafting ***
	Only for rogues with the talent: they need no reagents, so no vendor either. The others craft at the vendor. Hemlock
	does the work, in its hidden Poisons window. It only closes it when a vendor closes, so away from one we do that
]]--
local Crafting = Hemlock.Crafting
local canCraft = isForever and Crafting ~= nil	-- Hemlock shares it since 2.3
local KEEP_OPEN = 3	-- seconds, for a slow click or the next kind of poison

local usedAt, isClosing = 0, false

-- The poisons of the open window: [itemID] = { id, made }. nil while it is closed, loading or of another profession
local function ReadRecipes()
	local recipes = {}
	-- With the talent a recipe may have no reagents. Without it that means that the game has not loaded it
	local open = Crafting.Recipes(HasTalent()) or {}
	for _, item in ipairs(items) do
		for _, itemID in ipairs(item.isPoison and item.ranks or {}) do
			recipes[itemID] = open[itemID]
			known[itemID] = open[itemID] and open[itemID].made or known[itemID]
		end
	end
	return next(recipes) and recipes
end

local function CloseWhenDone()
	isClosing = true
	C_Timer.After(1, function()
		-- Not with IsBusy: after an interrupted batch nobody knows if the game still counts it
		if UnitCastingInfo("player") then usedAt = GetTime() end
		if GetTime() - usedAt < KEEP_OPEN then return CloseWhenDone() end
		isClosing = false
		Crafting.Leave()	-- waits for the last cast by itself. A window that the player opened stays
	end)
end

-- How many are missing
local function GetLacking(item)
	return math.max(0, Hemlock:GetRequirement(item) - Hemlock:GetInventory(item))
end

-- For the bar: the first poison in the panel that is missing. One without a recipe must not block the others
local function GetNextCraft()
	local unknown
	for _, item in ipairs(items) do
		if item.isPoison and item.name and not Hemlock:IsExcluded(item) and GetLacking(item) > 0 then
			if GetMadeRank(item) then return item end
			unknown = unknown or item
		end
	end
	return unknown
end

-- At a poison vendor a click does the same as in the panel of Hemlock: buy what is missing, then craft. Not with
-- the talent, there is nothing to buy then. item: the one in the panel, or nil for the bar
local DEATHWEED = 5173	-- the one thing that only poison vendors have

local function UsesVendor(item)
	return Hemlock.atVendor and item ~= blindingPowder and not HasTalent() and Hemlock:FindVendorItem(DEATHWEED) ~= nil
end

-- White up to the colon, like in our own texts. The second one is Chinese
function ns.ColorLabel(text)
	local _, colon = text:find(":", 1, true)
	if not colon then _, colon = text:find("：", 1, true) end
	return colon and "|cffffffff" .. text:sub(1, colon) .. "|r" .. text:sub(colon + 1) or text
end

-- Are the poisons of this character unknown, or is there a new one since a visit to a trainer? Then a click on the bar
-- reads them, unless it already does that on its way: crafting with the talent, and Hemlock at the vendor
function NeedsScan()
	-- No settings: Hemlock was just reset, the interface reloads
	if not Crafting or not HemlockDBPC or not Hemlock:CanMakePoisons() then return false end
	local isUnknown = not next(Hemlock.recipes)
	if HasTalent() then return isUnknown and not next(known) and not GetNextCraft() end
	return (isUnknown or HemlockDBPC.recipesOld ~= nil) and not (UsesVendor() and Hemlock:GetNextStep())
end

-- In the hidden Poisons window. Hemlock reads it, and our watcher with the talent
local function Scan()
	if InCombatLockdown() then
		ns.ShowError(ERR_NOT_IN_COMBAT)
		return
	end
	usedAt = GetTime()
	Crafting.Open()
	if not isClosing then CloseWhenDone() end
end

-- What a click makes, or why it does nothing. nil when it can't be crafted at all
-- item: the one in the panel, or nil for the bar, which crafts the next one
local function GetCraftHint(item)
	if item and not item.isPoison then return end
	if not HasTalent() then return L["at_vendor"] end
	if not canCraft then return end
	local crafted = item or GetNextCraft()
	if not crafted or GetLacking(crafted) == 0 then return L["craft_nothing"] end
	local rank = GetMadeRank(crafted)
	return L["craft_next"]:format(GetLacking(crafted), Hemlock:GetLabel(crafted, rank))
end

-- After each cast the reagents are gone before the poison arrives: for a moment it looks as if they must be bought again.
-- So while a batch runs, the price and the line about the click can't go back to buying. Hemlock does the same for its button
local lastCost, lastHint
local checkAgain = false

local function IsCrafting()
	if not Crafting or not Crafting.IsBusy() then return false end
	-- Nothing tells us when the poison doesn't come after all
	if not checkAgain then
		checkAgain = true
		C_Timer.After(1, function()
			checkAgain = false
			QueueUpdate()
		end)
	end
	return true
end

-- The line about the left-click on a poison in the panel. nil when it does nothing
function ns.GetRowHint(item)
	if not Hemlock.GetClickText then return end	-- Hemlock has it since 2.3
	if UsesVendor(item) then return Hemlock:GetClickText(item) end
	local craft = GetCraftHint(item)
	if not craft then return end
	local lacking = GetLacking(item)
	if HasTalent() and lacking > 0 then return ns.ColorLabel(Hemlock:L("clicktocraft", lacking)) end
	return L["craft_click"]:format(craft)
end

-- What the next click at the vendor does. nil when there is nothing to do
local function GetVendorHint()
	local step, data = Hemlock:GetNextStep()
	if step == "craft" then return L["craft_next"]:format(GetLacking(data.item), Hemlock:GetLabel(data.item)) end
	if step and lastHint and IsCrafting() then return lastHint end
	return step and Hemlock:L(step == "buy" and "buy_all" or "restock_all")
end

-- The same for the bar
local function GetBarHint()
	local hint
	if NeedsScan() then
		hint = L["scan"]
	elseif UsesVendor() then
		lastHint = GetVendorHint()
		hint = lastHint or L["craft_nothing"]
	else
		hint = GetCraftHint()
	end
	return hint and L["leftclick"]:format(hint)
end

-- Already when the mouse button goes down: the recipes are mostly there when it comes up, and that is the click
function ns.PrepareCraft(item)
	if UsesVendor(item) then
		if item.isPoison then Hemlock:PrepareWindow() end
		return
	end
	if not canCraft or not item.isPoison then return end
	usedAt = GetTime()
	if not HasTalent() or ReadRecipes() or InCombatLockdown() or Crafting.IsBusy() or GetLacking(item) == 0 then return end
	Crafting.Open()
	if not isClosing then CloseWhenDone() end
end

-- item: nil when there is nothing to craft
function ns.Craft(item)
	if item and UsesVendor(item) then
		Hemlock:Restock(item, true)
		return
	end
	if item and not item.isPoison then return end
	if not HasTalent() then
		ns.ShowError(L["visit_vendor"])
		return
	end
	if not canCraft then return end
	if InCombatLockdown() then
		ns.ShowError(ERR_NOT_IN_COMBAT)
		return
	end
	usedAt = GetTime()
	if not item then return end
	local lacking = GetLacking(item)
	if lacking == 0 or Crafting.IsBusy() then return end
	local recipes = ReadRecipes()
	if not recipes then
		ns.PrepareCraft(item)	-- the next click crafts
		return
	end
	local _, itemID = FindRank(item, function(id) return recipes[id] end)
	if not itemID then
		ns.ShowError(Hemlock:L("no_recipe", Hemlock:GetLabel(item)))
		return
	end
	Crafting.Craft(itemID, recipes[itemID], math.ceil(lacking / recipes[itemID].made))
end

function ns.PrepareNextCraft()
	if NeedsScan() then return end
	if UsesVendor() then
		Hemlock:PrepareWindow()
		return
	end
	local item = GetNextCraft()
	if item then ns.PrepareCraft(item) end
end

if canCraft then
	local watcher = CreateFrame("Frame")
	watcher:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
	watcher:SetScript("OnEvent", function()
		-- During a batch this comes after each poison
		if broker and HasTalent() and not Crafting.IsBusy() and ReadRecipes() then QueueUpdate() end
	end)
end

--[[*** Display ***]]--

local function IsCarried(itemID)
	return C_Item.GetItemCount(itemID) > 0
end
ns.IsCarried = IsCarried

local function Update()
	if Hemlock.atVendor then RememberPrices() else wipe(seen) end
	local texts = {}
	for i, stock in ipairs(GetShown()) do	-- the first ones of the panel
		if i > (HemlockBrokerDBPC.shown or DEFAULT_SHOWN) then break end
		tinsert(texts, ns.IconText(stock.item) .. " " .. StockText(stock, stock.count))
	end
	-- Many displays put our name in front of it
	broker.text = #texts > 0 and table.concat(texts, "  ") or NeedsScan() and L["scan_bar"] or "-"
	ns.RefreshPanel()
	if Rebuff then Rebuff.Update() end
end
ns.Update = Update

-- Dragged in the panel, to the place of target
function ns.MoveItem(item, target)
	if item.isPoison ~= target.isPoison then return end
	local from, to
	for i, other in ipairs(items) do
		if other == item then from = i elseif other == target then to = i end
	end
	if not from or not to then return end
	tinsert(items, to, tremove(items, from))
	local order = {}
	for i, other in ipairs(items) do order[i] = other.id end
	HemlockBrokerDBPC.order = order
	Update()
end

-- Hemlock can call this many times in a row
local pending = false
function QueueUpdate()
	if pending then return end
	pending = true
	C_Timer.After(0, function()
		pending = false
		Update()
	end)
end

ns.QueueUpdate = QueueUpdate

local function GetPanelContent()
	local content = { { left = "|cffffffffHemlock|r" } }
	if not Hemlock:CanMakePoisons() then
		tinsert(content, { left = Hemlock:L("note_no_poisons") })
		return content
	end

	local shown = GetShown()
	local hasAmount, isShort, poisonAbove = false, false, false
	for _, stock in ipairs(shown) do
		local item, rank = stock.item, nil
		-- Not learned, or the recipes are not read yet: the rank in the bags
		if item.isPoison then rank = GetMadeRank(item) or FindRank(item, IsCarried) end
		if poisonAbove and not item.isPoison then tinsert(content, {}) end
		poisonAbove = item.isPoison
		tinsert(content, {
			icon = Hemlock:GetIcon(item) or 134400,
			left = Hemlock:GetLabel(item, rank),
			right = StockText(stock, stock.wanted > 0 and stock.count .. " / " .. stock.wanted or stock.count),
			item = item,
		})
		hasAmount = hasAmount or stock.wanted > 0
		isShort = isShort or stock.count < stock.wanted
	end
	if not hasAmount and not NeedsScan() then
		tinsert(content, {})
		tinsert(content, { left = Hemlock:L("tutorial_amount") })
	end

	if isShort and not HasTalent() then
		local cost, reason = GetCost(shown)
		if cost and lastCost and cost > lastCost and IsCrafting() then cost = lastCost end
		lastCost = cost
		if cost or reason then
			tinsert(content, {})
			tinsert(content, { left = cost and Hemlock:L("total_price", C_CurrencyInfo.GetCoinTextureString(cost)) or reason })
		end
	end

	tinsert(content, {})
	local hint = GetBarHint()
	if hint then tinsert(content, { left = hint }) end
	tinsert(content, { left = L["rightclick"] })
	if UsesRebuff() then Rebuff.AddHints(content) end
	return content
end

-- Titan Panel has settings for when to show a tooltip, but only looks at them for its own ones
local function AllowsPanel(frame)
	if not frame.TitanCreatedBy or not TitanPanelGetVar or not TitanAllGetVar then return true end
	if not TitanPanelGetVar("ToolTipsShown") then return false end
	if TitanPanelGetVar("HideTipsInCombat") and InCombatLockdown() then return false end
	-- Their spelling
	return not TitanAllGetVar("UseTooltipModifer")
		or TitanAllGetVar("TooltipModiferAlt") and IsAltKeyDown()
		or TitanAllGetVar("TooltipModiferCtrl") and IsControlKeyDown()
		or TitanAllGetVar("TooltipModiferShift") and IsShiftKeyDown()
end

-- The panel would lie over an open menu
local function ShowPanel(frame)
	if Menu.GetManager():GetOpenMenu() or not AllowsPanel(frame) then return end
	ns.ShowPanel(frame, GetPanelContent)
end

local hooked = {}
local hovered	-- the button of the display that the mouse was on last

local function OnEnter(frame)
	hovered = frame
	ShowPanel(frame)
	if UsesRebuff() then
		Rebuff.OnEnter(frame)
	elseif not hooked[frame] then
		-- The button of Rebuff does this too, but it isn't there
		hooked[frame] = true
		frame:HookScript("OnMouseDown", function(_, button)
			if frame == hovered and button == "LeftButton" and not UsesRebuff() then ns.PrepareNextCraft() end
		end)
	end
end

-- ElvUI can use the same frame for something else later
local function OnLeave(frame)
	if not UsesRebuff() and frame == hovered then hovered = nil end
end

-- The key can also be pressed when the mouse is already there
local function OnModifier()
	if hovered and hovered:IsVisible() and hovered:IsMouseOver() and not ns.IsPanelShown() then
		ShowPanel(hovered)
	end
end

--[[*** Menu ***]]--

-- A label with its value, and a slider. setting: { label, min, max, step, get, set, hint, widest, text, isOn }
-- hint: fills the tooltip. widest: the value with the longest text, the row is only as wide as its label then.
-- text: how to write the value. isOn: grey while this returns false
-- The menu reuses its frames, so a slider keeps track of its setting
local function InitSlider(row, setting)
	local slider = row.Slider
	local function SetLabel(value)
		local text = slider.setting.text
		slider.Label:SetText(slider.setting.label .. "|cffffd200  " .. (text and text(value) or value) .. "|r")
	end
	if not slider.hooked then
		slider.hooked = true
		slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
			if not slider.ready then return end
			value = math.floor(value + 0.5)
			SetLabel(value)
			if value ~= slider.setting.get() then slider.setting.set(value) end
		end, slider)
		-- These parts take the mouse from the row
		for _, part in ipairs({ slider, slider.Slider, slider.Back, slider.Forward }) do
			part:HookScript("OnEnter", function()
				if not slider.setting.hint then return end
				GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
				slider.setting.hint(GameTooltip)
				GameTooltip:Show()
			end)
			part:HookScript("OnLeave", function()
				ns.HideTooltip(row)
			end)
		end
	end
	slider.ready = false	-- moving it to the current value is not a change
	slider.setting = setting
	local value = setting.get()
	slider:Init(value, setting.min, setting.max, (setting.max - setting.min) / setting.step)
	if setting.widest then
		SetLabel(setting.widest)
		row:SetWidth(math.ceil(slider.Label:GetStringWidth()))	-- the menu resets it each time
	end
	SetLabel(value)
	local isOn = not setting.isOn or setting.isOn()
	slider:SetEnabled(isOn)
	slider.Label:SetAlpha(isOn and 1 or 0.5)
	slider.ready = true
end

local function Describe(title, description)
	return function(tooltip)
		tooltip:SetText(title, 1, 1, 1)
		tooltip:AddLine(description, nil, nil, nil, true)
	end
end

local function AddSlider(menu, setting)
	local line = menu:CreateTemplate("HemlockBrokerSliderTemplate")
	line:AddInitializer(function(row) InitSlider(row, setting) end)
	if setting.hint then line:SetTooltip(setting.hint) end
end

local function OpenOptions()
	if InCombatLockdown() then
		ns.ShowError(ERR_NOT_IN_COMBAT)	-- the game keeps its options closed
	else
		Hemlock:OpenSettings()
	end
end

-- The ranks of a poison, and the slider
local function AddItem(menu, item)
	if item.ranks and #item.ranks > 1 then
		menu:CreateTitle(Hemlock:L("menu_rank"))
		local function IsPicked(rank) return (Hemlock:GetRank(item) or 0) == rank end
		local function Pick(rank) Hemlock:SetRank(item, rank > 0 and rank or nil) end
		-- The menu stays open: the slider shows the amount of the new rank
		local function AddRank(text, rank)
			menu:CreateRadio(text, IsPicked, Pick, rank):SetResponse(MenuResponse.Refresh)
		end
		AddRank(Hemlock:L("menu_rank_best"), 0)
		for _, choice in ipairs(Hemlock:GetRankChoices(item)) do
			AddRank(choice.text, choice.rank)
		end
		menu:CreateDivider()
	end
	AddSlider(menu, {
		label = Hemlock:L("menu_amount"),
		min = 0, max = MAX_AMOUNT, step = AMOUNT_STEP,
		get = function() return Hemlock:GetRequirement(item) end,
		set = function(amount) Hemlock:SetRequirement(item, amount) end,
	})
end

-- For the panel. The menu closes together with its frame
function ns.OpenItemMenu(frame, item)
	return MenuUtil.CreateContextMenu(frame, function(_, root)
		root:CreateTitle(item.name)
		AddItem(root, item)
	end)
end

-- The same for everything in the panel, for who doesn't see it: Titan Panel can turn it off
local function AddStock(menu)
	local poisonAbove = false
	for _, stock in ipairs(GetShown()) do
		local item = stock.item
		-- A line between the poisons and the powders
		if poisonAbove and not item.isPoison then menu:CreateDivider() end
		poisonAbove = item.isPoison
		AddItem(menu:CreateButton(item.name), item)
	end
end

-- The menus of the Classic versions draw no box for a checkbox that is off
local function AddCheckboxSquare(frame)
	local check = frame.leftTexture1
	if not check then return end
	local square = frame:AttachTexture()
	square:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
	square:SetAllPoints(check)
	local layer, level = check:GetDrawLayer()
	square:SetDrawLayer(layer, level - 1)
end

-- In the order of the options page of Hemlock. The rest of that page is behind the last line
local OPTIONS = { "autoBuy", "buyConfirmation", "countOldRanks", "detailedMode", "chatMessages" }

-- In copper, the same as in Hemlock
local LIMIT_MIN, LIMIT_MAX, LIMIT_STEP = 5000, 150000, 5000
local LIMIT_WIDEST = 145000	-- 14 gold 50 silver

local function AddCheckbox(menu, title, description, IsOn, Toggle)
	local checkbox = menu:CreateCheckbox(title, IsOn, Toggle)
	if not isForever then checkbox:AddInitializer(AddCheckboxSquare) end
	checkbox:SetTooltip(Describe(title, description))
	return checkbox
end

-- Also on our page in the options of the game
local shownOption = {
	key = "shown",
	title = L["menu_shown"],
	description = L["menu_shown_desc"],
	default = DEFAULT_SHOWN, min = 1, max = MAX_SHOWN,
	get = function() return HemlockBrokerDBPC.shown or DEFAULT_SHOWN end,
	set = function(count)
		HemlockBrokerDBPC.shown = count
		Update()
	end,
}

local function AddOptions(menu)
	-- Ours, the others are from Hemlock
	AddSlider(menu, {
		label = shownOption.title,
		min = shownOption.min, max = shownOption.max, step = 1,
		widest = shownOption.max,
		get = shownOption.get,
		set = function(count)
			shownOption.set(count)
			ns.NotifyOption(shownOption)
		end,
		hint = Describe(shownOption.title, shownOption.description),
	})
	if Rebuff then
		for _, option in ipairs({ Rebuff.option, Rebuff.alertsOption }) do
			local checkbox = AddCheckbox(menu, option.title, option.description, option.get, function()
				option.set(not option.get())
				ns.NotifyOption(option)
			end)
			if option.needs then checkbox:SetEnabled(function() return option.needs.get() end) end
		end
	end
	menu:CreateDivider()
	local options = Hemlock.db.options
	for _, option in ipairs(OPTIONS) do
		AddCheckbox(menu, Hemlock:L("option_" .. option), Hemlock:L("option_" .. option .. "_desc"),
			function() return options[option] end,
			function() Hemlock:SetOption(option, not options[option]) end)
		if option == "autoBuy" and options.autoBuyLimit then	-- not in older versions of Hemlock
			AddSlider(menu, {
				label = Hemlock:L("option_autoBuyLimit"),
				min = LIMIT_MIN, max = LIMIT_MAX, step = LIMIT_STEP,
				widest = LIMIT_WIDEST,
				text = C_CurrencyInfo.GetCoinTextureString,
				get = function() return options.autoBuyLimit end,
				set = function(limit) Hemlock:SetOption("autoBuyLimit", limit) end,
				isOn = function() return options.autoBuy end,
				hint = Describe(Hemlock:L("option_autoBuyLimit"), Hemlock:L("option_autoBuyLimit_desc")),
			})
		end
	end
	menu:CreateDivider()
	menu:CreateButton(L["menu_all_options"], OpenOptions)
end

-- Titan Panel has options for each of its buttons, like "Show Icon", but leaves the right-click to us. It has a function
-- to add them to a menu, without "Hide"
local function AddTitanOptions(menu, frame)
	local id = frame.TitanCreatedBy and frame.registry and frame.registry.id
	if not id or not Titan_Menu or not Titan_Menu.AddControlVars then return end
	Titan_Menu.AddControlVars(menu, id)
	if TitanPanelRightClickMenu_Hide then
		menu:CreateDivider()
		menu:CreateButton(HIDE, function() TitanPanelRightClickMenu_Hide(id) end)
	end
end

local function OpenMenu(frame)
	ns.HidePanel()
	MenuUtil.CreateContextMenu(frame, function(_, root)
		root:CreateTitle("Hemlock")
		if Hemlock:CanMakePoisons() then
			if Rebuff then Rebuff.AddMenu(root) end
			if #GetShown() > 0 then AddStock(root:CreateButton(L["menu_stock"])) end
		end
		AddOptions(root:CreateButton(L["menu_options"]))
		AddTitanOptions(root, frame)
	end)
end

-- Also from the button of Rebuff over the bar, except with Shift
function ns.OnBarClick(frame, button)
	if button == "RightButton" then
		OpenMenu(frame)
	elseif button == "LeftButton" and Hemlock:CanMakePoisons() then
		if NeedsScan() then
			Scan()
		elseif UsesVendor() then
			Hemlock:Restock(nil, true)
		else
			ns.Craft(GetNextCraft())
		end
	end
end

-- From the display itself. With Rebuff only in combat, when its button is not there
local function OnClick(frame, button)
	if UsesRebuff() and IsShiftKeyDown() and InCombatLockdown() then
		ns.ShowError(ERR_NOT_IN_COMBAT)
	else
		ns.OnBarClick(frame, button)
	end
end

--[[*** Reset ***]]--

-- "Reset Hemlock" also forgets our settings. Before its own part, because that reloads the interface
local resetPopup = StaticPopupDialogs["HEMLOCK_RESET"]
if resetPopup then
	local ResetHemlock = resetPopup.OnAccept
	resetPopup.OnAccept = function(...)
		HemlockBrokerDBPC = {}
		return ResetHemlock(...)
	end
end

--[[*** Start ***]]--

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function()
	-- All addons are loaded now. With this copy of Hemlock turned on too, Hemlock does nothing but warn
	if C_AddOns.IsAddOnLoaded("HemlockForever") then return end
	local library = LibStub and LibStub("LibDataBroker-1.1", true)
	if not library then
		print("|cff33ff99Hemlock Broker|r: " .. L["no_display"])
		return
	end
	HemlockBrokerDBPC = HemlockBrokerDBPC or {}
	HemlockBrokerDBPC.prices = HemlockBrokerDBPC.prices or {}
	HemlockBrokerDBPC.known = HemlockBrokerDBPC.known or {}
	prices, known = HemlockBrokerDBPC.prices, HemlockBrokerDBPC.known
	ApplyOrder()

	broker = library:NewDataObject("Hemlock", {
		type = "data source",
		tocname = "HemlockBroker",
		icon = "Interface\\Icons\\Trade_BrewPoison",
		label = "Hemlock",
		text = "-",
		OnClick = OnClick,
		OnEnter = OnEnter,
		OnLeave = OnLeave,	-- the panel closes by itself
	})
	if not broker then return end	-- another addon took the name
	-- Runs after each change of the bags, of an amount, of a rank or of an option
	hooksecurefunc(Hemlock, "UpdatePanel", QueueUpdate)
	hooksecurefunc(Hemlock, "VendorClosed", QueueUpdate)
	eventFrame:SetScript("OnEvent", OnModifier)
	eventFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
	if Rebuff then Rebuff.Start() end
	if isForever and not canCraft then print("|cff33ff99Hemlock Broker|r: " .. L["old_hemlock"]) end
	ns.CreateOptionsPage({ shownOption, Rebuff and Rebuff.option, Rebuff and Rebuff.alertsOption })
	if C_Item.GetItemInfoInstant(blindingPowder.id) then
		Item:CreateFromItemID(blindingPowder.id):ContinueOnItemLoad(function()
			blindingPowder.name = C_Item.GetItemInfo(blindingPowder.id)
			QueueUpdate()
		end)
	end
	Update()
end)
