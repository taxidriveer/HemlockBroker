if not Hemlock then return end

--[[*** What is on the weapons ***
	The game tells no names, only a number, and on WoW Forever an icon.
	ns.GetActive(slot)    the poison on the weapon: { item, rank, secondsLeft, charges }, item and rank only when we know
	                      them. nil for none, and then true when the game keeps it secret
]]--
local _, ns = ...

local MAINHAND = 16

-- The numbers of the ranks, by first item. The last ones are only in Burning Crusade
local ENCHANTS = {
	[6947] = { 323, 324, 325, 623, 624, 625, 2641 },	-- Instant Poison
	[2892] = { 7, 8, 626, 627, 2630, 2642, 2643 },		-- Deadly Poison
	[3775] = { 22, 603 },					-- Crippling Poison
	[5237] = { 35, 23, 643 },				-- Mind-numbing Poison
	[10918] = { 703, 704, 705, 706, 2644 },			-- Wound Poison
	[21835] = { 2640 },					-- Anesthetic Poison
}

local function IsSecret(value)
	return issecretvalue and issecretvalue(value) or false
end

local function FindPoison(enchantID, iconID)
	for _, item in ipairs(Hemlock.items) do
		for rank, knownID in ipairs(item.isPoison and ENCHANTS[item.id] or {}) do
			if knownID == enchantID then return item, rank end
		end
	end
	for _, item in ipairs(Hemlock.items) do
		if iconID and item.isPoison and Hemlock:GetIcon(item) == iconID then return item end
	end
end

if C_Item.GetWeaponEnchantInfo then
	function ns.GetActive(slot)
		local enchants = C_Item.GetWeaponEnchantInfo(slot == MAINHAND and Enum.WeaponSlot.MainHand or Enum.WeaponSlot.OffHand)
		if IsSecret(enchants) then return nil, true end
		for _, enchant in pairs(enchants) do
			if IsSecret(enchant.hasEnchant) or IsSecret(enchant.timeLeft) or IsSecret(enchant.enchantID) or IsSecret(enchant.enchantIconID)
				or IsSecret(enchant.charges) then
				return nil, true
			end
			if enchant.hasEnchant and enchant.enchantType ~= Enum.ItemEnchantType.Permanent then
				local item, rank = FindPoison(enchant.enchantID, enchant.enchantIconID)
				-- Stones and oils are of another type, and stay next to a poison
				if item or enchant.enchantType == Enum.ItemEnchantType.Imbue then
					return { item = item, rank = rank, secondsLeft = enchant.timeLeft / 1000, charges = enchant.charges }
				end
			end
		end
	end
else
	function ns.GetActive(slot)
		local has, timeLeft, charges, enchantID = select(slot == MAINHAND and 1 or 5, GetWeaponEnchantInfo())
		if not has then return end
		local item, rank = FindPoison(enchantID)
		return { item = item, rank = rank, secondsLeft = (timeLeft or 0) / 1000, charges = charges or 0 }
	end
end
