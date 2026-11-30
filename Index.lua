local _, ns = ...

-- Unified boss loot index. Merges boss records from multiple providers
-- (ForeverDungeonJournal, AtlasLoot, etc.) keyed by creature npcID with
-- instance-aware normalized name fallback. Pure Lua 5.1 (no WoW UI calls).
local Index = {}
ns.Index = Index

function Index.New()
    return {
        byNpcID = {},
        byName = {},
        byInstance = {},
        byInstanceID = {},
        byEncounterID = {},
        bosses = {},
        sources = {},
        itemCount = 0,
    }
end

local function appendUnique(list, record)
    for _, existing in ipairs(list) do
        if existing == record then
            return
        end
    end
    list[#list + 1] = record
end

local function stripLeadingThe(norm)
    return norm:gsub("^the%s+", "")
end

local function registerInstance(idx, record, normInst, instanceID)
    if normInst ~= "" then
        idx.byInstance[normInst] = idx.byInstance[normInst] or {}
        appendUnique(idx.byInstance[normInst], record)
    end
    if type(instanceID) == "number" and instanceID > 0 then
        idx.byInstanceID[instanceID] = idx.byInstanceID[instanceID] or {}
        appendUnique(idx.byInstanceID[instanceID], record)
    end
end

local function registerEncounterIDs(idx, record, encounterIDs)
    if type(encounterIDs) == "number" and encounterIDs > 0 then
        idx.byEncounterID[encounterIDs] = record
    elseif type(encounterIDs) == "table" then
        for _, id in ipairs(encounterIDs) do
            if type(id) == "number" and id > 0 then
                idx.byEncounterID[id] = record
            end
        end
    end
end

local function normalizeNpcIDs(npcIDs)
    local out = {}
    if type(npcIDs) == "number" then
        out[1] = npcIDs
    elseif type(npcIDs) == "table" then
        for _, id in ipairs(npcIDs) do
            if type(id) == "number" and id > 0 then
                out[#out + 1] = id
            end
        end
    end
    return out
end

local function addUniqueNpcID(record, npcID)
    for _, existing in ipairs(record.npcIDs) do
        if existing == npcID then
            return
        end
    end
    record.npcIDs[#record.npcIDs + 1] = npcID
end

local function addSourceTag(record, source)
    if not source or source == "" then
        return
    end
    if not record.sources[source] then
        record.sources[source] = true
    end
end

local function registerNameKey(idx, normName, record)
    if normName == "" then
        return
    end
    local bucket = idx.byName[normName]
    if not bucket then
        idx.byName[normName] = { record }
        return
    end
    for _, existing in ipairs(bucket) do
        if existing == record then
            return
        end
    end
    bucket[#bucket + 1] = record
end

local function findExisting(idx, npcIDs, normName, normInstance)
    for _, id in ipairs(npcIDs) do
        if idx.byNpcID[id] then
            return idx.byNpcID[id]
        end
    end
    local bucket = normName ~= "" and idx.byName[normName] or nil
    if not bucket then
        return nil
    end
    for _, record in ipairs(bucket) do
        if normInstance == "" or record.normInstance == "" or record.normInstance == normInstance then
            return record
        end
    end
    return nil
end

local function mergeItem(existing, incoming)
    if not existing.name and incoming.name then
        existing.name = incoming.name
    end
    if (not existing.slotType or existing.slotType == "") and incoming.slotType and incoming.slotType ~= "" then
        existing.slotType = incoming.slotType
    end
    if not existing.quality and incoming.quality then
        existing.quality = incoming.quality
    end
    if (not existing.dropRate or existing.dropRate <= 0) and type(incoming.dropRate) == "number" and incoming.dropRate > 0 then
        existing.dropRate = incoming.dropRate
    end
    if existing.shared and not incoming.shared then
        existing.shared = false
    end
end

-- Adds or merges a boss entry into `idx`.
-- entry = {
--   name = "Taragaman the Hungerer",
--   instance = "Ragefire Chasm",
--   source = "AtlasLoot" | "FDJ",
--   npcIDs = 11520 | { 3865, 3864 } | nil,
--   aliases = { ... } | nil,
--   items = { { itemID = 14149, name = ..., slotType = ..., quality = ..., dropRate = ..., shared = ... }, ... },
-- }
function Index.AddBoss(idx, entry)
    if type(entry) ~= "table" or type(entry.items) ~= "table" or #entry.items == 0 then
        return nil
    end
    local cleanName = ns.CleanText(entry.name or "")
    local normName = ns.NormalizeName(cleanName)
    local cleanInst = ns.CleanText(entry.instance or "")
    local normInst = ns.NormalizeName(cleanInst)
    local npcIDs = normalizeNpcIDs(entry.npcIDs)
    if #npcIDs == 0 and normName == "" then
        return nil
    end

    local instanceID = type(entry.instanceID) == "number" and entry.instanceID > 0 and entry.instanceID or nil
    local displayID = type(entry.displayID) == "number" and entry.displayID > 0 and entry.displayID or nil
    local icon = (type(entry.icon) == "string" and entry.icon ~= "" or type(entry.icon) == "number" and entry.icon > 0) and entry.icon or nil
    local record = findExisting(idx, npcIDs, normName, normInst)
    if not record then
        record = {
            name = cleanName ~= "" and cleanName or ("NPC " .. tostring(npcIDs[1])),
            instance = cleanInst,
            normInstance = normInst,
            instanceID = instanceID,
            displayID = displayID,
            icon = icon,
            rare = entry.rare == true,
            npcIDs = {},
            items = {},
            itemsByID = {},
            sources = {},
        }
        idx.bosses[#idx.bosses + 1] = record
    else
        if record.instance == "" and cleanInst ~= "" then
            record.instance = cleanInst
            record.normInstance = normInst
        end
        if not record.instanceID and instanceID then
            record.instanceID = instanceID
        end
        if not record.displayID and displayID then
            record.displayID = displayID
        end
        if not record.icon and icon then
            record.icon = icon
        end
        if entry.rare == true then
            record.rare = true
        end
    end

    registerInstance(idx, record, normInst, instanceID or record.instanceID)
    if record.normInstance ~= normInst then
        registerInstance(idx, record, record.normInstance, instanceID or record.instanceID)
    end
    registerEncounterIDs(idx, record, entry.encounterIDs)

    addSourceTag(record, entry.source)
    if entry.source then
        idx.sources[entry.source] = (idx.sources[entry.source] or 0) + 1
    end

    for _, id in ipairs(npcIDs) do
        addUniqueNpcID(record, id)
        idx.byNpcID[id] = record
    end
    registerNameKey(idx, normName, record)
    if type(entry.aliases) == "table" then
        for _, alias in ipairs(entry.aliases) do
            registerNameKey(idx, ns.NormalizeName(alias), record)
        end
    end

    for _, item in ipairs(entry.items) do
        local itemID = type(item) == "table" and tonumber(item.itemID) or nil
        if itemID and itemID > 0 then
            local existing = record.itemsByID[itemID]
            if existing then
                mergeItem(existing, item)
            else
                local copy = {
                    itemID = itemID,
                    name = item.name,
                    slotType = item.slotType,
                    quality = item.quality,
                    dropRate = item.dropRate,
                    shared = item.shared and true or false,
                }
                record.items[#record.items + 1] = copy
                record.itemsByID[itemID] = copy
                idx.itemCount = idx.itemCount + 1
            end
        end
    end
    return record
end

-- Enriches every indexed boss item with drop rates using `getRate(npcID, itemID)`.
function Index.EnrichDropRates(idx, getRate)
    if type(getRate) ~= "function" then
        return
    end
    for _, record in ipairs(idx.bosses) do
        for _, item in ipairs(record.items) do
            if not item.dropRate or item.dropRate <= 0 then
                for _, npcID in ipairs(record.npcIDs) do
                    local rate = getRate(npcID, item.itemID)
                    if type(rate) == "number" and rate > 0 then
                        item.dropRate = rate
                        break
                    end
                end
            end
        end
    end
end

-- Resolves a target to a boss record: npcID first, then instance-aware name.
function Index.Lookup(idx, npcID, unitName, instanceName)
    if not idx then
        return nil
    end
    if type(npcID) == "number" and idx.byNpcID[npcID] then
        return idx.byNpcID[npcID]
    end
    local normName = ns.NormalizeName(unitName or "")
    if normName == "" then
        return nil
    end
    local bucket = idx.byName[normName]
    if not bucket or #bucket == 0 then
        return nil
    end
    if #bucket == 1 then
        return bucket[1]
    end
    local normInst = ns.NormalizeName(instanceName or "")
    if normInst ~= "" then
        for _, record in ipairs(bucket) do
            if record.normInstance == normInst or record.normInstance:find(normInst, 1, true) or normInst:find(record.normInstance, 1, true) then
                return record
            end
        end
    end
    return bucket[1]
end

local function findSubstringInList(list, needle)
    if not list or needle == "" then
        return nil
    end
    for _, record in ipairs(list) do
        local norm = ns.NormalizeName(record.name)
        if norm == needle or norm:find(needle, 1, true) or needle:find(norm, 1, true) then
            return record
        end
    end
    return nil
end

local function collectUnique(out, seen, list)
    if not list then
        return
    end
    for _, record in ipairs(list) do
        if not seen[record] then
            seen[record] = true
            out[#out + 1] = record
        end
    end
end

local function collectWingMatches(out, seen, byInstance, bare)
    local keys = {}
    for key in pairs(byInstance) do
        local keyBare = stripLeadingThe(key)
        if keyBare == bare or keyBare:find(bare .. ":", 1, true) == 1 then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        collectUnique(out, seen, byInstance[key])
    end
end

-- Returns ordered, deduplicated boss records for the given instance name/ID.
function Index.BossesForInstance(idx, instanceName, instanceID)
    if not idx then
        return {}
    end
    local out, seen = {}, {}
    if type(instanceID) == "number" and instanceID > 0 then
        collectUnique(out, seen, idx.byInstanceID[instanceID])
    end
    local normInst = ns.NormalizeName(instanceName or "")
    if normInst == "" then
        return out
    end
    collectUnique(out, seen, idx.byInstance[normInst])
    local bare = stripLeadingThe(normInst)
    if bare ~= normInst then
        collectUnique(out, seen, idx.byInstance[bare])
    end
    if #out == 0 then
        collectWingMatches(out, seen, idx.byInstance, bare)
    end
    return out
end

-- Binds a WoW ENCOUNTER_START encounterID to an indexed boss record.
function Index.RegisterEncounter(idx, encounterID, bossName, instanceName)
    if not idx or type(encounterID) ~= "number" or encounterID <= 0 then
        return nil
    end
    local record = Index.Lookup(idx, nil, bossName, instanceName)
    if not record then
        local instBosses = Index.BossesForInstance(idx, instanceName, nil)
        record = findSubstringInList(instBosses, ns.NormalizeName(bossName or ""))
    end
    if record then
        idx.byEncounterID[encounterID] = record
    end
    return record
end

-- Resolves ENCOUNTER_START / BOSS_KILL to a boss record: encounterID first,
-- then exact name, then instance-scoped substring match.
function Index.LookupEncounter(idx, encounterID, encounterName, instanceName, instanceID)
    if not idx then
        return nil
    end
    if type(encounterID) == "number" and idx.byEncounterID[encounterID] then
        return idx.byEncounterID[encounterID]
    end
    local exact = Index.Lookup(idx, nil, encounterName, instanceName)
    if exact then
        return exact
    end
    local needle = ns.NormalizeName(encounterName or "")
    if needle == "" then
        return nil
    end
    return findSubstringInList(Index.BossesForInstance(idx, instanceName, instanceID), needle)
end

-- Filters a boss record's items for display (optionally excluding FDJ shared loot).
function Index.VisibleItems(record, includeShared)
    if not record then
        return {}
    end
    local out = {}
    for _, item in ipairs(record.items) do
        if includeShared or not item.shared then
            out[#out + 1] = item
        end
    end
    return out
end

-- Finds a boss by npcID, exact name, or substring for /rac test <query>.
function Index.FindByQuery(idx, query)
    if not idx or #idx.bosses == 0 then
        return nil
    end
    local trimmed = ns.CleanText(query or "")
    if trimmed == "" then
        return idx.bosses[1]
    end
    local asID = tonumber(trimmed)
    if asID and idx.byNpcID[asID] then
        return idx.byNpcID[asID]
    end
    local needle = ns.NormalizeName(trimmed)
    local exact = idx.byName[needle]
    if exact and exact[1] then
        return exact[1]
    end
    for _, record in ipairs(idx.bosses) do
        if ns.NormalizeName(record.name):find(needle, 1, true) then
            return record
        end
    end
    return nil
end
