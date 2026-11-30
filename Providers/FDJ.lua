local _, ns = ...

-- ForeverDungeonJournal adapter: ingests WoW Forever custom and classic
-- dungeon boss tables, shared drops, static displayIDs, and encounter IDs.
local function getFDJ(env)
    if env and env.fdj ~= nil then
        return env.fdj or nil
    end
    return _G.ForeverDungeonJournal_NS
end

local function readItems(rawList, isShared)
    local items = {}
    if type(rawList) ~= "table" then
        return items
    end
    for _, entry in ipairs(rawList) do
        local itemID = type(entry) == "table" and tonumber(entry[1]) or nil
        if itemID and itemID > 0 then
            items[#items + 1] = {
                itemID = itemID,
                name = type(entry[2]) == "string" and entry[2] or nil,
                slotType = ns.CompactSlotHint(entry[3]),
                quality = type(entry[4]) == "number" and entry[4] or nil,
                shared = isShared,
            }
        end
    end
    return items
end

local function resolveDisplayID(fdj, boss)
    if type(boss.displayID) == "number" and boss.displayID > 0 then
        return boss.displayID
    end
    local static = type(fdj.STATIC_DISPLAY_IDS) == "table" and fdj.STATIC_DISPLAY_IDS or nil
    if not static then
        return nil
    end
    if type(boss.npcID) == "number" and type(static[boss.npcID]) == "number" then
        return static[boss.npcID]
    end
    if type(boss.npcID) == "table" then
        for _, id in ipairs(boss.npcID) do
            if type(static[id]) == "number" then
                return static[id]
            end
        end
    end
    return nil
end

local function collectBossItems(fdj, dungeonName, boss)
    local items = readItems(boss.loot, false)
    if type(fdj.GetBossSharedLoot) ~= "function" then
        return items
    end
    local ok, shared = pcall(fdj.GetBossSharedLoot, dungeonName, boss)
    if ok and type(shared) == "table" then
        for _, sItem in ipairs(readItems(shared, true)) do
            items[#items + 1] = sItem
        end
    end
    return items
end

local function loadFDJ(idx, env)
    local fdj = getFDJ(env)
    if type(fdj) ~= "table" or type(fdj.DB) ~= "table" then
        return 0
    end
    local count = 0
    for dungeonName, dungeon in pairs(fdj.DB) do
        if type(dungeon) == "table" and type(dungeon.bosses) == "table" then
            for _, boss in ipairs(dungeon.bosses) do
                if type(boss) == "table" and boss.trash then
                    local trashItems = readItems(boss.loot, false)
                    if #trashItems > 0 then
                        ns.Index.AddTrash(idx, {
                            instance = dungeonName,
                            source = "FDJ",
                            items = trashItems,
                        })
                    end
                elseif type(boss) == "table" and not boss.recipeTab and not boss.fdjDungeon then
                    local items = collectBossItems(fdj, dungeonName, boss)
                    if #items > 0 then
                        ns.Index.AddBoss(idx, {
                            name = boss.name,
                            instance = dungeonName,
                            source = "FDJ",
                            npcIDs = boss.npcID,
                            aliases = boss.aliases,
                            displayID = resolveDisplayID(fdj, boss),
                            icon = type(boss.customIcon) == "string" and boss.customIcon or nil,
                            rare = boss.rare == true,
                            items = items,
                        })
                        count = count + 1
                    end
                end
            end
        end
    end
    return count
end

local function enrichEncounters(idx, env)
    local fdj = getFDJ(env)
    local encounters = type(fdj) == "table" and fdj.RUNLOG_ENCOUNTERS or nil
    if type(encounters) ~= "table" then
        return 0
    end
    local count = 0
    for encounterID, entry in pairs(encounters) do
        if type(encounterID) == "number" and type(entry) == "table" then
            if ns.Index.RegisterEncounter(idx, encounterID, entry[2], entry[1]) then
                count = count + 1
            end
        end
    end
    return count
end

local function applyFDJPortrait(tex, boss)
    local displayID = boss and boss.displayID or nil
    local fdj = _G.ForeverDungeonJournal_NS
    if not (displayID and type(fdj) == "table" and type(fdj.SetBakedPortrait) == "function") then
        return false
    end
    local ok, applied = pcall(fdj.SetBakedPortrait, tex, displayID)
    if ok and applied then
        tex:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        return true
    end
    return false
end

ns.Providers.Register({
    id = "FDJ",
    label = "FDJ",
    priority = 10,
    addons = { "ForeverDungeonJournal" },
    isAvailable = function(env)
        local fdj = getFDJ(env)
        return type(fdj) == "table" and type(fdj.DB) == "table"
    end,
    load = loadFDJ,
    enrich = enrichEncounters,
    applyPortrait = applyFDJPortrait,
})
