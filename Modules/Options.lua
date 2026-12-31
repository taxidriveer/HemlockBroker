if not Hemlock then return end

--[[*** Page in the options of the game, below the one of Hemlock ***
	option: { key, title, description, default, get, set }, a checkbox. With min and max a slider.
	needs: another option, this one is grey while that is off
	ns.CreateOptionsPage(options)
	ns.NotifyOption(option)    changed in the menu: the page may be open
]]--
local _, ns = ...

local function Variable(option)
	return "HEMLOCKBROKER_" .. option.key
end

--[[*** Title of the page ***
	As on the page of Hemlock: the version in grey, and without the "Defaults" button of the game. One wrong click there
	resets the whole interface. The game has nothing for that, but it calls Init when it shows a row, and Release after
]]--
HemlockBrokerTitleMixin = {}

local isPageShown = false

function HemlockBrokerTitleMixin:Init()
	isPageShown = true
	local header = SettingsPanel:GetSettingsList().Header
	header.Title:SetText(
		"Hemlock Broker |cff808080v" .. C_AddOns.GetAddOnMetadata("HemlockBroker", "Version") .. "|r")
	-- After a search the game shows it again just after the rows, so once more a moment later
	local function HideDefaults()
		if isPageShown then header.DefaultsButton:Hide() end
	end
	HideDefaults()
	C_Timer.After(0, HideDefaults)
end

function HemlockBrokerTitleMixin:Release()
	isPageShown = false
	SettingsPanel:GetSettingsList().Header.DefaultsButton:Show()	-- all pages share it
end

function ns.CreateOptionsPage(options)
	local parent
	for _, category in ipairs(SettingsPanel:GetAllCategories()) do
		if category:GetName() == "Hemlock" then parent = category end
	end
	if not parent then return end

	local category, layout = Settings.RegisterVerticalLayoutSubcategory(parent, "Hemlock Broker")
	for _, option in ipairs(options) do
		local isSlider = option.min ~= nil
		local setting = Settings.RegisterProxySetting(category, Variable(option),
			isSlider and Settings.VarType.Number or Settings.VarType.Boolean, option.title, option.default, option.get,
			isSlider and function(value) option.set(math.floor(value + 0.5)) end or option.set)
		if isSlider then
			local slider = Settings.CreateSliderOptions(option.min, option.max, 1)
			slider:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
				return math.floor(value + 0.5)
			end)
			Settings.CreateSlider(category, setting, slider, option.description)
		else
			local row = Settings.CreateCheckbox(category, setting, option.description)
			if option.needs then
				-- Not with SetParentInitializer: the search of the options reads that, and then the game blocks it.
				-- These two are only read when the row is drawn. Despite its name the second one is for any setting
				row:AddModifyPredicate(option.needs.get)
				row:AddEvaluateStateCVar(Variable(option.needs))
				row:Indent()
			end
		end
	end
	-- Made like this it has no search words, so the search of the options skips it
	layout:AddInitializer(Settings.CreateElementInitializer("HemlockBrokerTitleTemplate", {}))
	Settings.RegisterAddOnCategory(category)
end

function ns.NotifyOption(option)
	Settings.NotifyUpdate(Variable(option))
end
