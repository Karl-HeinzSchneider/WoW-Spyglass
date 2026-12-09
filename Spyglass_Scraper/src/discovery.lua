---@type string, SpyglassScraper
local _, app = ...

local log = app.log
local addon = app.addon
local Data = app.api.Data
local ITEM = Data.ITEM

-- Learns from the game what the shipped database doesn't have yet. WoW Forever's items are
-- server-side, so no data export describes them; the client does, once it has fetched an item.
-- Two ways in, both recorded in `SpyglassScraperDB.global.discovered` and merged into Spyglass.Data:
--
--   /sg scan   asks the server about id ranges and records every item that exists — the way
--              the shipped item database is built (.contribute/data/items/*.json via `npm run import`)
--   loot       any item dropping in front of us that the DB lacks, plus per boss how often it
--              was killed and which items were seen dropping (curated into the loot files)
--
-- A record holds everything C_Item.GetItemInfo and C_Item.GetItemStats return, in the client's
-- locale (`discovered.locale`).
--
-- Attribution: a loot window or group roll shortly after a successful ENCOUNTER_END belongs to
-- that encounter. When the client tells us the looted unit (GetLootSourceInfo) and the encounter
-- told us its creatures, the two must match, so trash or a chest looted after the kill isn't
-- counted. Kills where nobody in range rolled and we didn't loot still count as kills, which
-- makes observed ratios underestimate the real chance; the import tool only suggests one.

-- A loot window or roll this long after a successful encounter end counts as that boss's loot.
local KILL_WINDOW = 300
-- /sg scan: default IDs checked per tick and the tick length (~100 IDs per second).
local SCAN_BATCH, SCAN_INTERVAL = 25, 0.25
-- Newly recorded items after which a scan stops, so /sg export stays a handy size. The default;
-- `/sg scan limit <n|off>` overrides it (off when the SavedVariables file is imported instead).
local SCAN_LIMIT = 1000
-- Consecutive ids that don't exist before an open-ended scan assumes it ran past the last item.
local SCAN_MAX_GAP = 20000
-- Seconds to wait for the results of the last requests before a scan reports.
local SCAN_SETTLE = 3

local LOOT_SLOT_ITEM = LOOT_SLOT_ITEM or 1

---@class SpyglassScraper.LastKill
---@field id integer  # encounterID
---@field time number  # GetTime() at ENCOUNTER_END
---@field seen table<integer, boolean>  # itemIDs already counted for this kill
---@field creatures table<integer, boolean>  # creatureIDs of the encounter's units, may be empty
---@field hasCreatures boolean

---@class SpyglassScraper.Scan
---@field from integer
---@field to? integer  # nil = open-ended
---@field next integer  # first id not requested yet
---@field ids? integer[]  # when set, from/to/next are indices into the target list
---@field found integer  # items recorded by this scan
---@field force boolean  # re-record ids the DB has; no SCAN_LIMIT
---@field gap integer  # consecutive ids that didn't exist
---@field pending table<integer, boolean>  # requested, no result yet
---@field rows table<integer, Spyglass.ItemRow>  # recorded since the last DB update
---@field names table<integer, string>
---@field done boolean  # no more requests; waiting for the last results
---@field ticker any

-- Prototype: Ace attaches it to the real module object via __index (see minimapbutton.lua).
---@class SpyglassScraper.Discovery : AceModule, AceEvent-3.0
---@field lastKill? SpyglassScraper.LastKill
---@field scan? SpyglassScraper.Scan
---@field pendingItems table<integer, boolean>  # item loads waiting for the client
---@field merged table<integer, boolean>  # rows in Data that came from us, not from the shipped files
local module = {}
app.discovery = addon:NewModule("Discovery", module, "AceEvent-3.0") --[[@as SpyglassScraper.Discovery]]

---@return SpyglassScraper.Discovered
local function discovered()
    return app.db.global.discovered
end

-- C_Item.GetItemStats keys, shortened: ITEM_MOD_INTELLECT_SHORT -> INTELLECT. nil when none.
---@param link string?
---@return Spyglass.ItemStats?
local function readStats(link)
    local raw = link and C_Item.GetItemStats and C_Item.GetItemStats(link)
    if type(raw) ~= "table" then
        return nil
    end
    local stats, any = {}, false
    for key, value in pairs(raw) do
        if type(key) == "string" and type(value) == "number" and value ~= 0 then
            local short = key:gsub("^ITEM_MOD_", "")
            short = short:gsub("_SHORT$", "")
            stats[short] = math.floor(value * 100 + 0.5) / 100
            any = true
        end
    end
    return any and stats or nil
end

---@param item SpyglassScraper.DiscoveredItem
---@return Spyglass.ItemRow
local function toRow(item)
    return {
        item.quality or 1,
        item.itemLevel or 1,
        item.reqLevel or 0,
        item.classID or 0,
        item.subclassID or 0,
        item.slot or "",
        item.bind or 0,
        item.icon or 0,
        item.stats,
        item.sellPrice or 0,
        item.stackCount or 1,
        item.setID or 0,
        item.expansionID or 0,
        item.craftingReagent or false,
    }
end

---@param a table?
---@param b table?
---@return boolean
local function statsEqual(a, b)
    if a == b then
        return true
    end
    if not a or not b then
        return false
    end
    for k, v in pairs(a) do
        if b[k] ~= v then
            return false
        end
    end
    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end
    return true
end

-- True when the shipped row already says exactly what the record says.
---@param row Spyglass.ItemRow
---@param record Spyglass.ItemRow
---@return boolean
local function rowEquals(row, record)
    for i = 1, ITEM.REAGENT do
        if i == ITEM.STATS then
            if not statsEqual(row[i], record[i]) then
                return false
            end
        elseif row[i] ~= record[i] then
            return false
        end
    end
    return true
end

---@param bossID integer
---@param itemID integer
---@return boolean
local function listed(bossID, itemID)
    for _, row in ipairs(Data:GetBossLoot(bossID)) do
        if row[1] == itemID then
            return true
        end
    end
    return false
end

-- Runs after addon:OnInitialize, so app.db is available.
function module:OnInitialize()
    self.pendingItems = {}
    self.merged = {}
    local version, build = GetBuildInfo()
    discovered().build = version .. "." .. build
end

-- PLAYER_LOGIN: every data file has run, so the shipped DB is complete and can be compared.
function module:OnEnable()
    self:RegisterEvent("ENCOUNTER_END")
    self:RegisterEvent("LOOT_OPENED")
    self:RegisterEvent("START_LOOT_ROLL")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    self:MergeIntoData()
end

function module:OnDisable()
    self:StopScan(true)
    self.lastKill = nil
    self.pendingItems = {}
end

---@param enabled boolean
function module:SetLootCollection(enabled)
    app.db.global.collectLoot = enabled
    if not enabled then
        self.lastKill = nil
        self.pendingItems = {}
    end
end

function module:DeleteCache()
    self:StopScan(true)
    self.lastKill = nil
    self.pendingItems = {}
    -- Reload to rebuild Data from shipped rows without this session's merged discoveries.
    app.db.global.discovered = { items = {}, loot = {}, trainers = {} }
    ReloadUI()
end

---@param encounterID integer
---@return SpyglassScraper.DiscoveredLoot
function module:LootEntry(encounterID)
    local loot = discovered().loot
    local entry = loot[encounterID]
    if not entry then
        entry = { id = encounterID, kills = 0, items = {} }
        loot[encounterID] = entry
    end
    return entry
end

-- Pushes everything recorded so far into the DB. A record the shipped database states exactly
-- (it has been imported and generated since) is dropped; a differing one wins over the shipped
-- row, since it is the newer observation.
function module:MergeIntoData()
    local d = discovered()
    local rows, names, count = {}, {}, 0
    for itemID, item in pairs(d.items) do
        local row = Data:GetItem(itemID)
        if row and not self.merged[itemID] and rowEquals(row, toRow(item)) then
            d.items[itemID] = nil
        else
            rows[itemID] = toRow(item)
            names[itemID] = item.name
            self.merged[itemID] = true
            count = count + 1
        end
    end
    if count > 0 then
        Data:AddItems(rows)
        Data:AddNames(d.locale or GetLocale(), "items", names)
    end
    local drops = 0
    for bossID, entry in pairs(d.loot) do
        local missing = {}
        for itemID in pairs(entry.items) do
            if not listed(bossID, itemID) then
                missing[#missing + 1] = { itemID }
            end
        end
        if #missing > 0 then
            Data:AddBossLoot(bossID, missing)
            drops = drops + #missing
        end
    end
    log:debug("Discovered data merged: %d item(s), %d drop(s)", count, drops)
end

-- Item records not exported yet.
---@return integer
function module:RecordCount()
    local count = 0
    for _, item in pairs(discovered().items) do
        if not item.exported then
            count = count + 1
        end
    end
    return count
end

----------------------------------------------------------------------------------------------------
-- Recording
----------------------------------------------------------------------------------------------------

-- Records an item once the client has its data; without `force` only when the DB lacks it.
-- Returns true when something was recorded.
---@param itemID integer
---@param force? boolean
---@param scan? SpyglassScraper.Scan
---@return boolean
function module:RecordItem(itemID, force, scan)
    local activeScan = self.scan
    local known = Data:GetItem(itemID) or (activeScan and activeScan.rows[itemID])
    if not force and known then
        return false
    end
    local name, link, quality, itemLevel, reqLevel, _, _, stackCount, slot, icon, sellPrice, classID, subclassID, bind, expansionID, setID, craftingReagent =
        C_Item.GetItemInfo(itemID)
    if not name then
        return false
    end
    ---@type SpyglassScraper.DiscoveredItem
    local item = {
        id = itemID, -- the table key too, but a record must identify itself on its own
        name = name,
        quality = quality,
        itemLevel = itemLevel,
        reqLevel = reqLevel,
        classID = classID,
        subclassID = subclassID,
        slot = slot or "",
        bind = bind or 0,
        icon = icon,
        sellPrice = sellPrice or 0,
        stackCount = stackCount or 1,
        setID = setID or 0,
        expansionID = expansionID or 0,
        craftingReagent = craftingReagent and true or false,
        stats = readStats(link),
    }
    local d = discovered()
    local isNew = not known and not d.items[itemID]
    d.items[itemID] = item
    d.locale = GetLocale()
    self.merged[itemID] = true
    if scan then
        scan.rows[itemID] = toRow(item)
        scan.names[itemID] = name
    else
        Data:AddItems({ [itemID] = toRow(item) })
        Data:AddNames(d.locale, "items", { [itemID] = name })
    end
    if isNew then
        log:chat("New item recorded: %s (%d)", link or name, itemID)
    else
        log:debug("Item recorded: %s (%d)", name, itemID)
    end
    return true
end

-- Records the item if the DB doesn't know it, waiting for the client's item data if needed.
---@param itemID integer
function module:NoteItem(itemID)
    if Data:GetItem(itemID) or self.pendingItems[itemID] then
        return
    end
    local pending = self.pendingItems
    pending[itemID] = true
    Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        if self.pendingItems ~= pending then
            return
        end
        pending[itemID] = nil
        self:RecordItem(itemID)
    end)
end

-- Counts the item for the last killed boss when the loot plausibly came from it.
---@param itemID integer
---@param guid? string  # of the looted unit, when the client tells us
function module:Attribute(itemID, guid)
    local kill = self.lastKill
    if not kill or GetTime() - kill.time > KILL_WINDOW or kill.seen[itemID] then
        return
    end
    if guid and kill.hasCreatures then
        local unitType, _, _, _, _, creatureID = strsplit("-", guid)
        if (unitType == "Creature" or unitType == "Vehicle") and not kill.creatures[tonumber(creatureID) or 0] then
            return -- some other corpse looted after the kill
        end
    end
    kill.seen[itemID] = true
    local entry = self:LootEntry(kill.id)
    entry.items[itemID] = (entry.items[itemID] or 0) + 1
    if not listed(kill.id, itemID) then
        Data:AddBossLoot(kill.id, { { itemID } })
    end
    log:debug("Drop recorded: item %d from encounter %d (%d/%d)", itemID, kill.id, entry.items[itemID], entry.kills)
end

---@param encounterID integer
---@param encounterName string
---@param success integer  # 1 = kill
---@param units? { creatureID: integer }[]
function module:ENCOUNTER_END(_, encounterID, encounterName, _, _, success, units)
    if not app.db.global.collectLoot then
        return
    end
    if success ~= 1 then
        self.lastKill = nil
        return
    end
    local entry = self:LootEntry(encounterID)
    entry.kills = entry.kills + 1
    local creatures, hasCreatures = {}, false
    if type(units) == "table" then
        for _, unit in ipairs(units) do
            if type(unit) == "table" and unit.creatureID then
                creatures[unit.creatureID] = true
                hasCreatures = true
            end
        end
    end
    self.lastKill =
        { id = encounterID, time = GetTime(), seen = {}, creatures = creatures, hasCreatures = hasCreatures }
    log:debug("Encounter %d (%s) killed, %d kill(s) recorded", encounterID, encounterName, entry.kills)
end

function module:LOOT_OPENED()
    if not app.db.global.collectLoot then
        return
    end
    for slot = 1, GetNumLootItems() do
        if GetLootSlotType(slot) == LOOT_SLOT_ITEM then
            local link = GetLootSlotLink(slot)
            local itemID = link and C_Item.GetItemInfoInstant(link)
            if itemID then
                self:NoteItem(itemID)
                -- Not used by Classic's own LootFrame, so it may not exist on this client.
                local guid = GetLootSourceInfo and GetLootSourceInfo(slot) or nil
                self:Attribute(itemID, guid)
            end
        end
    end
end

---@param rollID integer
function module:START_LOOT_ROLL(_, rollID)
    if not app.db.global.collectLoot then
        return
    end
    local link = GetLootRollItemLink(rollID)
    local itemID = link and C_Item.GetItemInfoInstant(link)
    if itemID then
        self:NoteItem(itemID)
        self:Attribute(itemID, nil)
    end
end

function module:PLAYER_ENTERING_WORLD()
    self.lastKill = nil
end

---@param itemID integer
---@param success boolean
function module:ITEM_DATA_LOAD_RESULT(_, itemID, success)
    local scan = self.scan
    if not (scan and scan.pending[itemID]) then
        return
    end
    scan.pending[itemID] = nil
    if success then
        scan.gap = 0
        if self:RecordItem(itemID, scan.force, scan) then
            scan.found = scan.found + 1
            local limit = self:ScanLimit()
            if not scan.force and not scan.ids and limit and scan.found >= limit and not scan.done then
                self:FinishScan(("%d new items recorded"):format(scan.found))
            end
        end
    else
        scan.gap = scan.gap + 1
        if not scan.to and scan.gap >= SCAN_MAX_GAP and not scan.done then
            self:FinishScan(("%d ids in a row don't exist, probably past the last item"):format(scan.gap))
        end
    end
end

----------------------------------------------------------------------------------------------------
-- /sg scan: ask the server about every id in a range and record what exists
----------------------------------------------------------------------------------------------------

---@param from integer
---@param to? integer
---@param force? boolean
---@param ids? integer[]
function module:StartScan(from, to, force, ids)
    if self.scan then
        log:chat("A scan is already running; /sg scan shows its status, /sg scan stop ends it")
        return
    end
    ---@type SpyglassScraper.Scan
    local scan =
        { from = from, to = to, next = from, found = 0, force = force or false, gap = 0, pending = {}, done = false }
    scan.ids = ids
    scan.rows, scan.names = {}, {}
    self.scan = scan
    scan.ticker = C_Timer.NewTicker(SCAN_INTERVAL, function()
        self:ScanTick()
    end)
    if ids then
        log:chat("Scanning %d dungeon loot item(s) missing from the database; /sg scan stop ends the scan.", #ids)
    elseif force then
        log:chat("Re-scanning item ids %d..%d, recording every item again.", from, to)
    else
        local limit = self:ScanLimit()
        log:chat(
            "Scanning item ids from %d%s at %d per second; %s. The server may throttle item queries, so keep ranges modest; /sg scan stop aborts.",
            from,
            to and (" to " .. to) or "",
            self:ScanBatch() / SCAN_INTERVAL,
            limit and ("stops after %d new items"):format(limit) or "no item limit"
        )
    end
end

function module:ScanMissingDungeonLoot()
    local ids, seen = {}, {}
    local function addMissing(loot)
        for _, row in ipairs(loot) do
            local id = row[1]
            if not seen[id] and not Data:GetItem(id) then
                seen[id] = true
                ids[#ids + 1] = id
            end
        end
    end
    for _, instanceID in ipairs(Data:GetInstanceIDs()) do
        local instance = Data:GetInstance(instanceID)
        if instance and instance.type == "dungeon" then
            addMissing(Data:GetTrashLoot(instanceID))
            for _, bossID in ipairs(instance.bosses) do
                addMissing(Data:GetBossLoot(bossID))
            end
        end
    end
    if #ids == 0 then
        log:chat("All dungeon loot items with known IDs already have item data.")
        return
    end
    table.sort(ids)
    self:StartScan(1, #ids, false, ids)
end

-- New items per scan before it stops; nil = unlimited (`/sg scan limit off`).
---@return integer?
function module:ScanLimit()
    local limit = app.db.global.scan.limit
    if limit == nil then
        return SCAN_LIMIT
    end
    return limit > 0 and limit or nil
end

-- Read on every tick so changes also apply to a running scan.
---@return integer
function module:ScanBatch()
    return app.db.global.scan.batch or SCAN_BATCH
end

-- Each bulk write invalidates the DB's caches and can redraw the item browser.
---@param scan SpyglassScraper.Scan
local function flushScanItems(scan)
    if not next(scan.rows) then
        return
    end
    local rows, names = scan.rows, scan.names
    scan.rows, scan.names = {}, {}
    Data:AddItems(rows)
    Data:AddNames(GetLocale(), "items", names)
end

function module:ScanTick()
    local scan = self.scan
    if not scan then
        return
    end
    flushScanItems(scan)
    if scan.done then
        return
    end
    local last = scan.next + self:ScanBatch() - 1
    if scan.to then
        last = math.min(last, scan.to)
    end
    for index = scan.next, last do
        local id = scan.ids and scan.ids[index] or index
        if scan.force or not Data:GetItem(id) then
            if scan.ids and self:RecordItem(id, false, scan) then
                scan.found = scan.found + 1
            else
                scan.pending[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
        end
    end
    scan.next = last + 1
    if not scan.force and not scan.ids then
        -- The resume point belongs to the regular range scan.
        local progress = app.db.global.scan
        progress.next, progress.to = scan.next, scan.to
    end
    if scan.to and scan.next > scan.to then
        self:FinishScan(scan.ids and "end of the dungeon loot list" or "end of the range")
    elseif (scan.next - scan.from) % 1000 == 0 then
        log:chat("Scan at %d, %d item(s) recorded so far", last, scan.found)
    end
end

-- Stops requesting, waits for the results still in flight, then reports and clears the scan.
---@param reason string
function module:FinishScan(reason)
    local scan = self.scan
    if not scan or scan.done then
        return
    end
    scan.done = true
    C_Timer.After(SCAN_SETTLE, function()
        if self.scan ~= scan then
            return
        end
        scan.ticker:Cancel()
        flushScanItems(scan)
        self.scan = nil
        if scan.ids then
            local missing = 0
            for _, id in ipairs(scan.ids) do
                if not Data:GetItem(id) then
                    missing = missing + 1
                end
            end
            log:chat(
                "Dungeon loot scan ended (%s): %d item(s) recorded, %d still missing. Export with /sg export.",
                reason,
                scan.found,
                missing
            )
            return
        end
        local resume = scan.to and scan.next > scan.to and "" or (", /sg scan resume continues at %d"):format(scan.next)
        log:chat(
            "Scan stopped at %d (%s): %d item(s) recorded. Export with /sg export, or /reload to write the SavedVariables file%s.",
            scan.next - 1,
            reason,
            scan.found,
            resume
        )
    end)
end

---@param silent? boolean
function module:StopScan(silent)
    if not self.scan then
        if not silent then
            log:chat("No scan running")
        end
        return
    end
    if silent then
        self.scan.ticker:Cancel()
        flushScanItems(self.scan)
        self.scan = nil
    else
        self:FinishScan("stopped")
    end
end

-- `/sg scan <from> [to]`, `/sg scan <from> <to> force`, `/sg scan resume`, `/sg scan stop`, `/sg scan` (status).
---@param a? string
---@param b? string
---@param c? string
function module:ScanCommand(a, b, c)
    local from, to = tonumber(a), tonumber(b)
    local progress = app.db.global.scan
    if a == "stop" then
        self:StopScan()
    elseif a == "missing" then
        self:ScanMissingDungeonLoot()
    elseif a == "batch" then
        if b == "reset" then
            progress.batch = nil
        elseif b ~= nil then
            local batch = tonumber(b)
            if not batch or batch < 1 or batch == math.huge or batch ~= math.floor(batch) then
                log:chat("Usage: /sg scan batch <positive integer|reset>")
                return
            end
            progress.batch = batch
        end
        log:chat(
            "Scan batch: %d IDs every %.2f seconds (about %g IDs/second).",
            self:ScanBatch(),
            SCAN_INTERVAL,
            self:ScanBatch() / SCAN_INTERVAL
        )
    elseif a == "limit" then
        local limit = tonumber(b)
        if b == "off" or (limit and limit <= 0) then
            progress.limit = 0
        elseif limit then
            progress.limit = math.floor(limit)
        elseif b ~= nil then
            log:chat("Usage: /sg scan limit <n>, /sg scan limit off")
            return
        end
        limit = self:ScanLimit()
        log:chat(
            "Scans stop after %s (default %d).",
            limit and (limit .. " new items") or "no number of items",
            SCAN_LIMIT
        )
    elseif a == "resume" then
        if progress.next then
            self:StartScan(progress.next, progress.to)
        else
            log:chat("Nothing to resume; /sg scan <from> [to] starts a scan")
        end
    elseif from then
        from = math.floor(from)
        to = to and math.floor(to) or nil
        if from < 1 or (to and to < from) then
            log:chat("Usage: /sg scan <from> [to] with 1 <= from <= to")
        elseif c == "force" and not to then
            log:chat("force needs a range: /sg scan <from> <to> force")
        else
            self:StartScan(from, to, c == "force")
        end
    elseif not a then
        local scan = self.scan
        if scan and scan.ids then
            log:chat(
                "Dungeon loot scan: %d of %d item(s) checked, %d recorded so far",
                scan.next - 1,
                #scan.ids,
                scan.found
            )
        elseif scan then
            log:chat(
                "Scan %d..%s at %d, %d item(s) recorded so far",
                scan.from,
                tostring(scan.to or "open"),
                scan.next - 1,
                scan.found
            )
        elseif progress.next then
            log:chat(
                "No scan running; /sg scan resume continues at %d. %d item record(s) waiting for export.",
                progress.next,
                self:RecordCount()
            )
        else
            log:chat(
                "No scan running; /sg scan <from> [to] starts one. %d item record(s) waiting for export.",
                self:RecordCount()
            )
        end
    else
        log:chat(
            "Usage: /sg scan <from> [to], /sg scan <from> <to> force, /sg scan resume, /sg scan stop, /sg scan limit <n|off>, /sg scan batch <n|reset>"
        )
    end
end

----------------------------------------------------------------------------------------------------
-- Export
----------------------------------------------------------------------------------------------------

-- `/sg trainer`: capture the currently open trainer's complete visible service list. The
-- requirements come from the server, including services this character cannot learn yet.
function module:TrainerCommand()
    if not (ClassTrainerFrame and ClassTrainerFrame:IsShown() and UnitExists("npc")) then
        log:chat("Open a trainer window, then use /sg trainer.")
        return
    end
    for _, filter in ipairs({ "available", "unavailable", "used" }) do
        if not GetTrainerServiceTypeFilter(filter) then
            log:chat(
                "Enable Available, Unavailable, and Already Known in the trainer filter, then use /sg trainer again."
            )
            return
        end
    end
    local guid = UnitGUID("npc")
    local trainerID = guid and tonumber((select(6, strsplit("-", guid))))
    if not trainerID or trainerID <= 0 then
        log:chat("Could not identify this trainer's NPC ID; no data was recorded.")
        return
    end
    local services, count = {}, 0
    for index = 1, GetNumTrainerServices() do
        local name, second, third, fourth, fifth, sixth = GetTrainerServiceInfo(index)
        local oldLayout = second ~= "available" and second ~= "unavailable" and second ~= "used" and second ~= "header"
        local serviceType = oldLayout and third or second
        if serviceType == "header" then
            if oldLayout and not fourth then
                log:chat("Expand every trainer category, then use /sg trainer again.")
                return
            end
        elseif name and serviceType then
            local skillName, skillRank = GetTrainerServiceSkillReq(index)
            local cost, isProfession = GetTrainerServiceCost(index)
            local requirements = {}
            for reqIndex = 1, (GetTrainerServiceNumAbilityReq(index) or 0) do
                local ability = GetTrainerServiceAbilityReq(index, reqIndex)
                if ability then
                    requirements[reqIndex] = ability
                end
            end
            ---@type SpyglassScraper.TrainerService
            services[index] = {
                name = name,
                type = serviceType,
                subText = oldLayout and second or fifth,
                category = not oldLayout and sixth or nil,
                icon = oldLayout and GetTrainerServiceIcon(index) or third,
                requiredLevel = oldLayout and GetTrainerServiceLevelReq(index) or fourth,
                skillName = skillName,
                skillRank = skillRank,
                abilityRequirements = next(requirements) and requirements or nil,
                cost = cost,
                isProfession = isProfession and true or false,
                skillLineName = GetTrainerServiceSkillLine(index),
                description = GetTrainerServiceDescription(index),
                itemLink = GetTrainerServiceItemLink(index),
                source = "trainer",
            }
            count = count + 1
        end
    end
    if count == 0 then
        log:chat("No trainer services were visible; nothing was recorded.")
        return
    end
    local version, build = GetBuildInfo()
    local d = discovered()
    d.trainers = d.trainers or {}
    d.trainers[trainerID] = {
        id = trainerID,
        name = UnitName("npc") or "",
        locale = GetLocale(),
        build = version .. "." .. build,
        zone = GetZoneText(),
        faction = UnitFactionGroup("player"),
        playerLevel = UnitLevel("player"),
        playerClass = select(2, UnitClass("player")),
        trainerType = C_Trainer and C_Trainer.GetTrainerType and C_Trainer.GetTrainerType() or nil,
        services = services,
    }
    log:chat(
        "Recorded %d services from %s (%d). Use /sg export or /reload to save them.",
        count,
        d.trainers[trainerID].name,
        trainerID
    )
end

-- The listing window gets its dungeon level range from these activity suggestions. Query activity
-- IDs directly, since the available-activity lists can omit dungeons for this character.
function module:LevelsCommand()
    local lfg = C_LFGList
    if not (lfg and lfg.GetActivityInfoTable) then
        log:chat("Group finder activity data is unavailable in this client.")
        return
    end
    local activities, count = {}, 0
    local nextID = 1
    local function scanBatch()
        local lastID = math.min(nextID + 127, 8192)
        for activityID = nextID, lastID do
            local info = lfg.GetActivityInfoTable(activityID)
            if info and type(info.mapID) == "number" and info.mapID > 0 then
                activities[activityID] = {
                    id = activityID,
                    name = info.fullName,
                    mapID = info.mapID,
                    difficultyID = info.difficultyID,
                    minLevelSuggestion = info.minLevelSuggestion,
                    maxLevelSuggestion = info.maxLevelSuggestion,
                }
                count = count + 1
            end
        end
        nextID = lastID + 1
        if nextID <= 8192 then
            C_Timer.After(0, scanBatch)
            return
        end
        if count == 0 then
            log:chat("No group finder activities with a map ID were available.")
            return
        end
        local version, build = GetBuildInfo()
        app.exportFrame:ShowText(
            app.json.encode({ kind = "dungeon-levels", build = version .. "." .. build, activities = activities }),
            "Spyglass - Dungeon levels",
            "Ctrl+C copies the selection. Save it as a .json file in .contribute/inbox/ and run `npm run import`."
        )
        log:chat("Captured %d group finder activities with map IDs.", count)
    end
    scanBatch()
end

-- The recorded data as one plain table, the shape the root `npm run import` command reads. Records
-- stay in the SavedVariables until the shipped database has them, so each export would grow
-- with every scan; instead an export marks its item records and the next one only holds new
-- ones (`all` = everything again). Loot is small and always included.
---@param all? boolean
---@return table export, integer count, integer trainerCount
function module:ExportTable(all)
    local d = discovered()
    local items, count = {}, 0
    for itemID, item in pairs(d.items) do
        if all or not item.exported then
            items[itemID] = item
            count = count + 1
        end
    end
    for _, item in pairs(items) do
        item.exported = true
    end
    local trainers = d.trainers or {}
    local trainerCount = 0
    for _ in pairs(trainers) do
        trainerCount = trainerCount + 1
    end
    return {
        version = 1,
        build = d.build,
        locale = d.locale or GetLocale(),
        items = items,
        loot = d.loot,
        trainers = trainers,
    },
        count,
        trainerCount
end

-- `/sg export [all]`: opens the window with the JSON to copy.
---@param what? string
function module:ExportCommand(what)
    local export, count, trainerCount = self:ExportTable(what == "all")
    log:chat(
        "%d item record(s), %d trainer snapshot(s) in this export%s",
        count,
        trainerCount,
        what == "all" and "" or "; /sg export all repeats earlier ones"
    )
    app.exportFrame:ShowText(app.json.encode(export))
end
