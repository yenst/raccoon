local _, ns = ...

-- LoonBestInSlot (LBIS) adapter: inverts `LBIS.ItemSources` into boss-grouped
-- loot records for dungeon, raid, and world boss drops.
local DROP_TYPES = {
    drop = true,
    raid = true,
    dungeon = true,
    boss = true,
    ["world boss"] = true,
}

local IGNORED_SOURCES = {
    [""] = true,
    trash = true,
    ["trash mobs"] = true,
    ["trash drop"] = true,
    ["trash drops"] = true,
    ["zone drop"] = true,
    ["world drop"] = true,
    ["shared loot"] = true,
    ["shared drop"] = true,
    unknown = true,
    various = true,
    boe = true,
}

local function getLBIS(env)
    if env and env.lbis ~= nil then
        return env.lbis or nil
    end
    return _G.LBIS
end

local function isBossDropType(rawType)
    local norm = ns.NormalizeName(rawType or "")
    if DROP_TYPES[norm] then
        return true
    end
    return norm:find("drop", 1, true) ~= nil and norm:find("world drop", 1, true) == nil and norm:find("trash", 1, true) == nil
end

local function addSourceEntry(groups, itemID, entry)
    if type(entry) ~= "table" or not isBossDropType(entry.SourceType) then
        return
    end
    local bossName = ns.CleanText(entry.Source or "")
    if IGNORED_SOURCES[ns.NormalizeName(bossName)] then
        return
    end
    local instanceName = ns.CleanText(entry.SourceLocation or "")
    local key = ns.NormalizeName(instanceName) .. "\0" .. ns.NormalizeName(bossName)
    local group = groups[key]
    if not group then
        group = {
            name = bossName,
            instance = instanceName,
            npcID = tonumber(entry.NpcID or entry.SourceNumber),
            items = {},
            seen = {},
        }
        groups[key] = group
    end
    if not group.seen[itemID] then
        group.seen[itemID] = true
        group.items[#group.items + 1] = {
            itemID = itemID,
            name = type(entry.Name) == "string" and entry.Name or nil,
        }
    end
end

local function loadLBIS(idx, env)
    local lbis = getLBIS(env)
    local sources = type(lbis) == "table" and lbis.ItemSources or nil
    if type(sources) ~= "table" then
        return 0
    end

    local groups = {}
    for rawItemID, entry in pairs(sources) do
        local itemID = tonumber(rawItemID)
        if itemID and itemID > 0 and type(entry) == "table" then
            if entry.SourceType ~= nil or entry.Source ~= nil then
                addSourceEntry(groups, itemID, entry)
            else
                for _, sub in ipairs(entry) do
                    addSourceEntry(groups, itemID, sub)
                end
            end
        end
    end

    local keys = {}
    for k in pairs(groups) do
        keys[#keys + 1] = k
    end
    table.sort(keys)

    local count = 0
    for _, k in ipairs(keys) do
        local group = groups[k]
        table.sort(group.items, function(a, b) return a.itemID < b.itemID end)
        if #group.items > 0 then
            ns.Index.AddBoss(idx, {
                name = group.name,
                instance = group.instance,
                source = "LBIS",
                npcIDs = group.npcID,
                items = group.items,
            })
            count = count + 1
        end
    end
    return count
end

ns.Providers.Register({
    id = "LBIS",
    label = "LBIS",
    priority = 50,
    addons = { "LoonBestInSlot" },
    isAvailable = function(env)
        local lbis = getLBIS(env)
        return type(lbis) == "table" and type(lbis.ItemSources) == "table"
    end,
    load = loadLBIS,
})
