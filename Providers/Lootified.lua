local _, ns = ...

-- Lootified / LootifiedContinued adapter: reads `_G.LootifiedAddon.Data`
-- instances, bosses, npcIDs, displayIDs, drop chances, and pre-baked item
-- name/slot hints (`Data.Items[id] = "name|slot|flags"`).
local function getLootified(env)
    if env and env.lootified ~= nil then
        return env.lootified or nil
    end
    return _G.LootifiedAddon
end

local function localize(lj, text)
    if type(text) ~= "string" then
        return text
    end
    if type(lj.L) == "function" then
        local ok, translated = pcall(lj.L, text)
        if ok and type(translated) == "string" and translated ~= "" then
            return translated
        end
    end
    return text
end

local function compactLootifiedSlot(rawSlot)
    if type(rawSlot) ~= "string" or rawSlot == "" then
        return nil
    end
    local compact = ns.CompactSlotHint(rawSlot)
    compact = compact:gsub("^One%-Hand ", "1H ")
    compact = compact:gsub("^Two%-Hand ", "2H ")
    compact = compact:gsub("^Main Hand ", "MH ")
    compact = compact:gsub("^Off Hand ", "OH ")
    return compact
end

local function parseItemMeta(itemsMap, itemID)
    local packed = type(itemsMap) == "table" and itemsMap[itemID] or nil
    if type(packed) ~= "string" then
        return nil, nil
    end
    local name, slot = packed:match("^([^|]*)|([^|]*)")
    return (name ~= "" and name or nil), compactLootifiedSlot(slot)
end

local function readBossItems(boss, itemsMap)
    local items, seen = {}, {}
    if type(boss.loot) ~= "table" then
        return items
    end
    local chances = type(boss.chance) == "table" and boss.chance or nil
    for i, rawID in ipairs(boss.loot) do
        local itemID = tonumber(rawID)
        if itemID and itemID > 0 and not seen[itemID] then
            seen[itemID] = true
            local name, slotType = parseItemMeta(itemsMap, itemID)
            local rate = chances and tonumber(chances[i]) or nil
            items[#items + 1] = {
                itemID = itemID,
                name = name,
                slotType = slotType,
                dropRate = rate and rate > 0 and rate or nil,
            }
        end
    end
    return items
end

local function resolveInstanceID(inst)
    if type(inst.instanceID) == "number" and inst.instanceID > 0 then
        return inst.instanceID
    end
    if type(inst.instanceIDs) == "table" and type(inst.instanceIDs[1]) == "number" and inst.instanceIDs[1] > 0 then
        return inst.instanceIDs[1]
    end
    return nil
end

local function readTrashItems(inst, itemsMap)
    local items, seen = {}, {}
    if type(inst.trash) ~= "table" then
        return items
    end
    local chances = type(inst.trashChance) == "table" and inst.trashChance or nil
    for i, rawID in ipairs(inst.trash) do
        local itemID = tonumber(rawID)
        if itemID and itemID > 0 and not seen[itemID] then
            seen[itemID] = true
            local name, slotType = parseItemMeta(itemsMap, itemID)
            local rate = chances and tonumber(chances[i]) or nil
            items[#items + 1] = {
                itemID = itemID,
                name = name,
                slotType = slotType,
                dropRate = rate and rate > 0 and rate or nil,
            }
        end
    end
    return items
end

local function loadLootified(idx, env)
    local lj = getLootified(env)
    local data = type(lj) == "table" and lj.Data or nil
    local instances = type(data) == "table" and data.Instances or nil
    if type(instances) ~= "table" then
        return 0
    end
    local itemsMap = data.Items
    local count = 0
    for _, inst in ipairs(instances) do
        if type(inst) == "table" and type(inst.bosses) == "table" then
            local instName = localize(lj, inst.name)
            local instID = resolveInstanceID(inst)
            for _, boss in ipairs(inst.bosses) do
                if type(boss) == "table" then
                    local items = readBossItems(boss, itemsMap)
                    if #items > 0 then
                        ns.Index.AddBoss(idx, {
                            name = localize(lj, boss.name),
                            instance = instName,
                            instanceID = instID,
                            source = "Lootified",
                            npcIDs = boss.npc or boss.npcID,
                            displayID = type(boss.display) == "number" and boss.display > 0 and boss.display or nil,
                            rare = boss.rare == true,
                            items = items,
                        })
                        count = count + 1
                    end
                end
            end
            local trashItems = readTrashItems(inst, itemsMap)
            if #trashItems > 0 then
                ns.Index.AddTrash(idx, {
                    instance = instName,
                    instanceID = instID,
                    source = "Lootified",
                    items = trashItems,
                })
            end
        end
    end
    return count
end

ns.Providers.Register({
    id = "Lootified",
    label = "Lootified",
    priority = 15,
    addons = { "LootifiedContinued", "Lootified" },
    isAvailable = function(env)
        local lj = getLootified(env)
        return type(lj) == "table" and type(lj.Data) == "table" and type(lj.Data.Instances) == "table"
    end,
    load = loadLootified,
})
