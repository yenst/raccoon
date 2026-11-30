local _, ns = ...

-- DungeonQuestAtlas (Dungeon Quest Atlas Forever) adapter: ingests Forever and
-- Classic dungeons and raids from `_G.DungeonQuestAtlas`, including npcIDs,
-- multi-member boss encounters, creature displayIDs, and drop percentages.
local function getDQA(env)
    if env and env.dqa ~= nil then
        return env.dqa or nil
    end
    return _G.DungeonQuestAtlas
end

local function readLoot(rawLoot)
    local items, seen = {}, {}
    if type(rawLoot) ~= "table" then
        return items
    end
    for _, entry in ipairs(rawLoot) do
        local itemID = type(entry) == "table" and tonumber(entry[1]) or tonumber(entry)
        if itemID and itemID > 0 and not seen[itemID] then
            seen[itemID] = true
            local rate = type(entry) == "table" and tonumber(entry[2]) or nil
            items[#items + 1] = {
                itemID = itemID,
                dropRate = rate and rate > 0 and rate or nil,
            }
        end
    end
    return items
end

local function collectNpcIDs(boss)
    local out, seen = {}, {}
    local function add(id)
        if type(id) == "number" and id > 0 and not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    if type(boss.npcID) == "table" then
        for _, id in ipairs(boss.npcID) do
            add(id)
        end
    else
        add(boss.npcID)
    end
    if type(boss.members) == "table" then
        for _, member in ipairs(boss.members) do
            if type(member) == "table" then
                add(member.npcID)
            end
        end
    end
    return out
end

local function resolveDungeonName(dqa, dungeon)
    if type(dqa.DungeonName) == "function" then
        local ok, localized = pcall(dqa.DungeonName, dungeon)
        if ok and type(localized) == "string" and localized ~= "" then
            return localized
        end
    end
    return dungeon.name
end

local function resolveBossName(dqa, boss, dungeon)
    if dungeon and type(dqa.BossName) == "function" then
        local ok, localized = pcall(dqa.BossName, boss, dungeon)
        if ok and type(localized) == "string" and localized ~= "" then
            return localized
        end
    end
    return boss.name
end

local function addBossList(idx, dqa, bossList, instName, instID, dungeon)
    if type(bossList) ~= "table" then
        return 0
    end
    local count = 0
    for _, boss in ipairs(bossList) do
        if type(boss) == "table" and boss.kind == "trash" then
            local trashItems = readLoot(boss.loot)
            if #trashItems > 0 then
                ns.Index.AddTrash(idx, {
                    instance = instName,
                    instanceID = type(instID) == "number" and instID > 0 and instID or nil,
                    source = "DungeonQuestAtlas",
                    items = trashItems,
                })
            end
        elseif type(boss) == "table" and (boss.kind == nil or boss.kind == "rare") then
            local items = readLoot(boss.loot)
            if #items > 0 then
                local npcIDs = collectNpcIDs(boss)
                ns.Index.AddBoss(idx, {
                    name = resolveBossName(dqa, boss, dungeon),
                    instance = instName,
                    instanceID = type(instID) == "number" and instID > 0 and instID or nil,
                    source = "DungeonQuestAtlas",
                    npcIDs = #npcIDs > 0 and npcIDs or nil,
                    displayID = type(boss.display) == "number" and boss.display > 0 and boss.display or nil,
                    rare = boss.kind == "rare",
                    items = items,
                })
                count = count + 1
            end
        end
    end
    return count
end

local function loadDQA(idx, env)
    local dqa = getDQA(env)
    if type(dqa) ~= "table" then
        return 0
    end
    local count = 0
    if type(dqa.Dungeons) == "table" and type(dqa.Bosses) == "table" then
        for _, dungeon in ipairs(dqa.Dungeons) do
            if type(dungeon) == "table" and dungeon.key then
                local instName = resolveDungeonName(dqa, dungeon)
                count = count + addBossList(idx, dqa, dqa.Bosses[dungeon.key], instName, dungeon.instanceID, dungeon)
            end
        end
    end
    if type(dqa.Raids) == "table" then
        for _, raid in ipairs(dqa.Raids) do
            if type(raid) == "table" and type(raid.bosses) == "table" then
                local instName = resolveDungeonName(dqa, raid)
                count = count + addBossList(idx, dqa, raid.bosses, instName, raid.instanceID, nil)
            end
        end
    end
    return count
end

ns.Providers.Register({
    id = "DungeonQuestAtlas",
    label = "DQA",
    priority = 12,
    addons = { "DungeonQuestAtlas" },
    isAvailable = function(env)
        local dqa = getDQA(env)
        return type(dqa) == "table" and (type(dqa.Bosses) == "table" or type(dqa.Raids) == "table")
    end,
    load = loadDQA,
})
