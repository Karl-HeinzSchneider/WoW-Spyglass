-- Built-in module: Dungeons. Each instance ID is listed explicitly below so only dungeons
-- with curated loot show up; uncomment an ID once its drops are in
-- .contribute/data/dungeons/*.json. Bosses and levels come from the item database (Spyglass/db/generated).
local SG = Spyglass
local ALCAZ_PRISON = 2994

-- By level range (instances without a curated one go last), then name.
local function sortsBefore(a, b)
    local la, lb = a.minLevel or 999, b.minLevel or 999
    if la ~= lb then
        return la < lb
    end
    local ha, hb = a.maxLevel or 999, b.maxLevel or 999
    if ha ~= hb then
        return ha < hb
    end
    return (a.name or "") < (b.name or "")
end

SG:RegisterModule({
    id = "dungeons",
    name = "Dungeons",
    icon = "Interface\\Icons\\Achievement_Dungeon_ClassicDungeonMaster",
    order = 10,
    description = "Loot tables for 5-man dungeons.",
    display = "tiles",
    panel = {
        {
            checkbox = "Hide low-level dungeons",
            filterFolders = true,
            filter = function(entry, node)
                if not entry.instanceID then
                    return true
                end
                for _, dungeon in ipairs(node.children or {}) do
                    if dungeon.instanceID == ALCAZ_PRISON then
                        return not sortsBefore(entry, dungeon)
                    end
                end
                return true
            end,
        },
    },
    getChildren = function()
        local ids = {
            389, -- Ragefire Chasm
            43, -- Wailing Caverns
            36, -- Deadmines
            33, -- Shadowfang Keep
            48, -- Blackfathom Deeps
            34, -- Stormwind Stockade
            90, -- Gnomeregan
            47, -- Razorfen Kraul
            18901, -- Scarlet Monastery: Graveyard
            18902, -- Scarlet Monastery: Library
            18903, -- Scarlet Monastery: Armory
            18904, -- Scarlet Monastery: Cathedral
            129, -- Razorfen Downs
            70, -- Uldaman
            209, -- Zul'Farrak
            349, -- Maraudon
            109, -- Sunken Temple
            230, -- Blackrock Depths
            22901, -- Blackrock Spire: Lower
            22902, -- Blackrock Spire: Upper
            42901, -- Dire Maul: East
            42902, -- Dire Maul: West
            42903, -- Dire Maul: North
            329, -- Stratholme
            289, -- Scholomance
            ALCAZ_PRISON,
            2970,
            3001,
            2974,
            3039,
            -- 2921, -- Naxxramas (5-man)
            2959, -- City of Dalaran
            2998, -- Excavation Site: Wetlands
            2999, -- Ruins of Lordaeron
            3065, -- The Hall of Thanes
        }
        local children = {}
        for _, id in ipairs(ids) do
            local folder = SG.InstanceFolder(id)
            if folder then
                children[#children + 1] = folder
            end
        end
        return children
    end,
    sortChildren = sortsBefore,
})
