local SG = Spyglass
local Data = SG.Data
local icon = "Interface\\Icons\\INV_Chest_Plate04"

-- Class, dungeon set, upgrade set, then the Forever quest reward bundles (wrist item first).
-- Upgrade variants share a set ID, so their pieces are listed separately.
local setsByClass = {
    {
        "DRUID",
        { 185, 16706, "Wildheart Raiment" },
        { 1667, "Feralheart Raiment" },
        { 226775, 226772, 226773, 226774, 226776, 226777, 226778, 226779 },
        { 226782, 226780, 226781, 226783, 226784, 226785, 226786, 226787 },
        { 226788, 226789, 226790, 226791, 226792, 226793, 226794, 226795 },
        { 226796, 226797, 226798, 226799, 226801, 226802, 226803, 226804 },
    },
    {
        "HUNTER",
        { 186, 16674, "Beaststalker Armor" },
        { 1669, "Beastmaster Armor" },
        { 226885, 226881, 226882, 226883, 226884, 226886, 226887, 226888 },
    },
    {
        "MAGE",
        { 181, 16688, "Magister's Regalia" },
        { 1671, "Sorcerer's Regalia" },
        { 226929, 226930, 226931, 226932, 226933, 226934, 226935, 226936 },
    },
    {
        "PALADIN",
        { 188, 16726, "Lightforge Armor" },
        { 1673, "Soulforge Armor" },
        { 226970, 226969, 226971, 226972, 226973, 226974, 226975, 226976 },
        { 226977, 226978, 226979, 226980, 226981, 226982, 226983, 226984 },
        { 226985, 226986, 226987, 226988, 226989, 226990, 226991, 226992 },
    },
    {
        "PRIEST",
        { 182, 16690, "Devout Raiment" },
        { 1675, "Vestments of the Virtuous" },
        { 226949, 226945, 226946, 226947, 226948, 226950, 226951, 226952 },
        { 226953, 226954, 226955, 226956, 226957, 226958, 226959, 226960 },
    },
    {
        "ROGUE",
        { 184, 16721, "Shadowcraft Armor" },
        { 1676, "Darkmantle Armor" },
        { 226830, 226825, 226826, 226827, 226828, 226829, 226831, 226832 },
    },
    {
        "SHAMAN",
        { 187, 16666, "The Elements" },
        { 1679, "The Five Thunders" },
        { 227001, 227002, 227003, 227004, 227005, 227006, 227007, 227008 },
        { 227009, 227010, 227011, 227012, 227013, 227014, 227015, 227016 },
        { 227017, 227018, 227019, 227020, 227021, 227022, 227023, 227024 },
    },
    {
        "WARLOCK",
        { 183, 16700, "Dreadmist Raiment" },
        { 1681, "Deathmist Raiment" },
        { 226907, 226905, 226906, 226908, 226909, 226910, 226911, 226912 },
    },
    {
        "WARRIOR",
        { 189, 16730, "Battlegear of Valor" },
        { 1778, "Battlegear of Heroism" },
        { 226863, 226857, 226858, 226859, 226860, 226861, 226862, 226864 },
        { 226865, 226866, 226867, 226868, 226869, 226870, 226871, 226872 },
    },
}

-- Forever client ItemSet records 2098–2115 (build 1.60.1.71139).
-- Each row lists head, shoulders, chest, hands, legs, then feet.
local raidSets = {
    { "Druid", 2112, "Grovekeeper Raiment", "Restoration", { 280977, 280976, 280974, 280965, 280971, 280967 } },
    { "Druid", 2113, "Grovekeeper Rage", "Guardian", { 280986, 280987, 280988, 280991, 280989, 280990 } },
    { "Druid", 2114, "Grovekeeper Eclipse", "Balance", { 280998, 280999, 281000, 281003, 281001, 281002 } },
    { "Druid", 2115, "Grovekeeper Ferocity", "Feral", { 280992, 280993, 280994, 280997, 280995, 280996 } },
    { "Hunter", 2101, "Wildstalker Armor", nil, { 280898, 280897, 280896, 280893, 280895, 280894 } },
    { "Mage", 2098, "Manaflare Regalia", nil, { 280455, 280454, 280450, 280451, 280453, 280452 } },
    { "Paladin", 2107, "Justice Armor", "Holy", { 280936, 280935, 280934, 280931, 280933, 280932 } },
    { "Paladin", 2108, "Justice Battleplate", "Protection", { 280937, 280942, 280941, 280938, 280940, 280939 } },
    { "Paladin", 2106, "Justice Battlegear", "Retribution", { 280930, 280929, 280928, 280925, 280927, 280926 } },
    {
        "Priest",
        2104,
        "Vestments of Conviction",
        "Discipline / Holy",
        { 280918, 280917, 280912, 280913, 280915, 280914 },
    },
    { "Priest", 2105, "Raiments of Conviction", "Shadow", { 280924, 280923, 280919, 280920, 280922, 280921 } },
    { "Rogue", 2099, "Grimstitch Armor", nil, { 280877, 280876, 280879, 280875, 280872, 280878 } },
    { "Shaman", 2111, "The Spiritcaller's Storm", "Elemental", { 280963, 280962, 280961, 280958, 280960, 280959 } },
    { "Shaman", 2110, "The Spiritcaller's Rage", "Enhancement", { 280957, 280956, 280955, 280952, 280954, 280953 } },
    { "Shaman", 2109, "The Spiritcaller", "Restoration", { 280951, 280944, 280950, 280949, 280947, 280945 } },
    { "Warlock", 2100, "Demonheart Raiment", nil, { 280887, 280882, 280883, 280888, 280886, 280889 } },
    { "Warrior", 2102, "Battlegear of Glory", "Arms / Fury", { 280904, 280903, 280902, 280899, 280901, 280900 } },
    { "Warrior", 2103, "Battleplate of Glory", "Protection", { 280910, 280909, 280908, 280905, 280907, 280906 } },
}

-- Token IDs by slot, in raidSets order. Each row is Warden, Sentinel, Harbinger.
local tokensBySlot = {
    { 279031, 279032, 279033 }, -- Head
    { 279028, 279029, 279030 }, -- Shoulders
    { 279024, 279025, 279026 }, -- Chest
    { 279034, 279035, 279036 }, -- Hands
    { 279037, 279038, 279039 }, -- Legs
    { 279040, 279041, 279042 }, -- Feet
}
local tokenGroupByClass = {
    Druid = 1,
    Hunter = 1,
    Mage = 1,
    Paladin = 2,
    Priest = 2,
    Rogue = 2,
    Shaman = 3,
    Warlock = 3,
    Warrior = 3,
}

local tokenRewards = {}
for _, set in ipairs(raidSets) do
    local group = tokenGroupByClass[set[1]]
    for slot, itemID in ipairs(set[5]) do
        local tokenID = tokensBySlot[slot][group]
        local rewards = tokenRewards[tokenID] or {}
        rewards[#rewards + 1] = itemID
        tokenRewards[tokenID] = rewards
    end
end
Data:AddItemTokenRewards(tokenRewards)

-- Item level 60 profession outputs in recipe order: legs, hands, shoulders, feet.
local craftedSets = {
    [2098] = { 273904, 273905, 273906, 273907 },
    [2099] = { 273928, 273929, 273930, 273931 },
    [2100] = { 273940, 273941, 273942, 273943 },
    [2101] = { 273900, 273901, 273902, 273903 },
    [2102] = { 273944, 273945, 273946, 273947 },
    [2103] = { 273948, 273949, 273950, 273951 },
    [2104] = { 273924, 273925, 273926, 273927 },
    [2105] = { 273920, 273921, 273922, 273923 },
    [2106] = { 273908, 273909, 273910, 273911 },
    [2107] = { 273912, 273913, 273914, 273915 },
    [2108] = { 273916, 273917, 273918, 273919 },
    [2109] = { 273936, 273937, 273938, 273939 },
    [2110] = { 273932, 273933, 273934, 273935 },
    [2111] = { 276538, 276539, 276540, 276541 },
    [2112] = { 273892, 273893, 273894, 273895 },
    [2113] = { 273896, 273897, 273898, 273899 },
    [2114] = { 273884, 273885, 273886, 273887 },
    [2115] = { 273888, 273889, 273890, 273891 },
}

local function setRow(setID, fallbackName, itemID, class, description, items, column, raidItems)
    local name = Data:GetSetName(setID)
    if name == ("Set #%d"):format(setID) then
        name = fallbackName
    end
    return SG.Custom({
        name = name,
        icon = "Interface\\Icons\\ClassIcon_" .. class,
        description = description,
        quality = items and Enum.ItemQuality.Epic or Enum.ItemQuality.Rare,
        column = column,
        setItemID = itemID,
        setItems = items,
        raidSetItems = raidItems,
        meta = { section = class },
    })
end

SG:RegisterModule({
    id = "itemsets",
    name = "Item Sets",
    icon = icon,
    order = 25,
    description = "Dungeon and raid armor sets.",
    getChildren = function()
        local rows = {}
        for _, sets in ipairs(setsByClass) do
            local token, base, upgrade = sets[1], sets[2], sets[3]
            local class = token:sub(1, 1) .. token:sub(2):lower()
            local className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token] or class
            rows[#rows + 1] = setRow(base[1], base[3], base[2], class, className .. " · Tier 0", nil, 1)
            for index = 4, #sets do
                local items = sets[index]
                local description = className .. " · Tier 0.5"
                if #sets > 4 then
                    local wristName, known = Data:GetItemName(items[1])
                    description = "Tier 0.5 · " .. (known and wristName or ("Variant %d"):format(index - 3))
                end
                rows[#rows + 1] = setRow(upgrade[1], upgrade[2], items[1], class, description, items, 2)
            end
        end
        local dungeonSets = SG.Folder("Tier 0/0.5", icon, rows, {
            columns = 2,
            meta = { listID = "tier-0" },
        })
        dungeonSets.panel = { { classDropdown = "Class" } }

        local raidRows = {}
        for _, set in ipairs(raidSets) do
            local class, setID, name, spec, items = unpack(set, 1, 5)
            local className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class:upper()] or class
            local description = spec and (className .. " · " .. spec) or className
            local legs, hands, shoulders, feet = unpack(craftedSets[setID])
            local craftedItems = { false, shoulders, false, hands, legs, feet }
            raidRows[#raidRows + 1] = setRow(setID, name, items[1], class, description, craftedItems, nil, items)
        end
        local tierOne = SG.Folder("Tier 1", icon, raidRows, {
            columns = 2,
            meta = { listID = "tier-1" },
        })
        tierOne.panel = { { classDropdown = "Class" } }
        return { dungeonSets, tierOne }
    end,
})
