local _, ns = ...

-- AllTheThings (ATT) adapter: traverses ATT's hierarchical database tree
-- (`GetDatabaseRoot` / legacy `GetDataCache`) to extract instance and world
-- boss encounters, creature IDs, encounter IDs, and item drops.
local MAX_DEPTH = 14

local function getATT(env)
    if env and env.att ~= nil then
        return env.att or nil
    end
    return _G.AllTheThings
end

local function getRoot(att)
    if type(att) ~= "table" then
        return nil
    end
    if type(att.GetDatabaseRoot) == "function" then
        local ok, root = pcall(att.GetDatabaseRoot)
        if ok and type(root) == "table" then
            return root
        end
    end
    if type(att.GetDataCache) == "function" then
        local ok, root = pcall(att.GetDataCache)
        if ok and type(root) == "table" then
            return root
        end
    end
    return nil
end

local function nodeName(node)
    local raw = type(node.name) == "string" and node.name or (type(node.text) == "string" and node.text or "")
    return ns.CleanText(raw)
end

local function collectNpcIDs(node)
    local out, seen = {}, {}
    local function add(id)
        if type(id) == "number" and id > 0 and not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    add(node.npcID)
    add(node.creatureID)
    if type(node.crs) == "table" then
        for _, id in ipairs(node.crs) do
            add(id)
        end
    end
    return out
end

local function isBossNode(node, inInstance)
    if node.questID or node.spellID or node.achievementID or node.itemID then
        return false
    end
    if type(node.encounterID) == "number" and node.encounterID > 0 then
        return true
    end
    if inInstance and (type(node.npcID) == "number" or type(node.creatureID) == "number" or (type(node.crs) == "table" and #node.crs > 0)) then
        return true
    end
    return false
end

local function collectBossItems(node, out, seen, visited, depth)
    if depth > MAX_DEPTH or type(node) ~= "table" or visited[node] then
        return
    end
    visited[node] = true
    local children = node.g
    if type(children) ~= "table" then
        return
    end
    for _, child in ipairs(children) do
        if type(child) == "table" then
            local itemID = tonumber(child.itemID)
            if itemID and itemID > 0 and not seen[itemID] then
                seen[itemID] = true
                out[#out + 1] = {
                    itemID = itemID,
                    name = type(child.name) == "string" and child.name or nil,
                    quality = type(child.q) == "number" and child.q or nil,
                }
            elseif not child.encounterID and not child.questID and not child.npcID and type(child.g) == "table" then
                collectBossItems(child, out, seen, visited, depth + 1)
            end
        end
    end
end

local function walkTree(idx, node, ctx, visited, depth)
    if depth > MAX_DEPTH or type(node) ~= "table" or visited[node] then
        return 0
    end
    visited[node] = true

    local nextCtx = ctx
    if type(node.instanceID) == "number" and node.instanceID > 0 then
        local instName = nodeName(node)
        nextCtx = {
            instanceID = node.instanceID,
            instanceName = instName ~= "" and instName or ctx.instanceName,
        }
    end

    if isBossNode(node, nextCtx.instanceID ~= nil) then
        local items = {}
        collectBossItems(node, items, {}, {}, depth + 1)
        if #items > 0 then
            local npcIDs = collectNpcIDs(node)
            ns.Index.AddBoss(idx, {
                name = nodeName(node),
                instance = nextCtx.instanceName,
                instanceID = nextCtx.instanceID,
                source = "AllTheThings",
                npcIDs = #npcIDs > 0 and npcIDs or nil,
                encounterIDs = type(node.encounterID) == "number" and node.encounterID > 0 and node.encounterID or nil,
                displayID = type(node.displayID) == "number" and node.displayID > 0 and node.displayID or nil,
                rare = node.rare == true or node.isRare == true,
                items = items,
            })
            return 1
        end
        return 0
    end

    local count = 0
    if type(node.g) == "table" then
        for _, child in ipairs(node.g) do
            count = count + walkTree(idx, child, nextCtx, visited, depth + 1)
        end
    end
    return count
end

local function loadAllTheThings(idx, env)
    local root = getRoot(getATT(env))
    if not root then
        return 0
    end
    return walkTree(idx, root, { instanceID = nil, instanceName = "" }, {}, 0)
end

ns.Providers.Register({
    id = "AllTheThings",
    label = "ATT",
    priority = 40,
    addons = { "AllTheThings" },
    isAvailable = function(env)
        return getRoot(getATT(env)) ~= nil
    end,
    load = loadAllTheThings,
})
