local _, ns = ...

-- Provider registry and lifecycle orchestrator. Individual loot-addon adapters
-- live under Providers/*.lua and register themselves here. External addons can
-- also plug in at runtime via _G.RaccoonAPI.RegisterProvider(spec).
-- Pure Lua 5.1: no WoW UI dependencies so headless unit tests run directly.
local Providers = {}
ns.Providers = Providers

local registry = {}
local byID = {}
local watchedAddons = {}

local function sortRegistry()
    table.sort(registry, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        return a.id < b.id
    end)
end

local function rebuildWatchedAddons()
    watchedAddons = {}
    for _, provider in ipairs(registry) do
        if type(provider.addons) == "table" then
            for _, addonName in ipairs(provider.addons) do
                if type(addonName) == "string" and addonName ~= "" then
                    watchedAddons[addonName] = true
                end
            end
        end
    end
end

-- Registers (or replaces) a loot provider descriptor:
--   {
--     id = "AtlasLoot",             -- unique string ID
--     label = "AtlasLoot",          -- display label for /rac probe
--     priority = 20,                -- lower loads first (default 100)
--     addons = { "AddonName", ... },-- watched on ADDON_LOADED
--     isAvailable = function(env) -> bool,
--     ensureLoaded = function(onReady) -> true | false | nil,
--     load = function(idx, env) -> count,
--     enrich = function(idx, env),
--     status = function(env) -> string | nil,
--     applyPortrait = function(tex, boss) -> bool,
--   }
function Providers.Register(spec)
    if type(spec) ~= "table" or type(spec.id) ~= "string" or spec.id == "" then
        return false
    end
    local entry = {
        id = spec.id,
        label = type(spec.label) == "string" and spec.label ~= "" and spec.label or spec.id,
        priority = type(spec.priority) == "number" and spec.priority or 100,
        addons = type(spec.addons) == "table" and spec.addons or nil,
        isAvailable = type(spec.isAvailable) == "function" and spec.isAvailable or nil,
        ensureLoaded = type(spec.ensureLoaded) == "function" and spec.ensureLoaded or nil,
        load = type(spec.load) == "function" and spec.load or nil,
        enrich = type(spec.enrich) == "function" and spec.enrich or nil,
        status = type(spec.status) == "function" and spec.status or nil,
        applyPortrait = type(spec.applyPortrait) == "function" and spec.applyPortrait or nil,
    }

    local existing = byID[entry.id]
    if existing then
        for i, item in ipairs(registry) do
            if item == existing then
                registry[i] = entry
                break
            end
        end
    else
        registry[#registry + 1] = entry
    end
    byID[entry.id] = entry
    sortRegistry()
    rebuildWatchedAddons()
    return true
end

function Providers.Unregister(id)
    local existing = byID[id]
    if not existing then
        return false
    end
    byID[id] = nil
    for i, item in ipairs(registry) do
        if item == existing then
            table.remove(registry, i)
            break
        end
    end
    rebuildWatchedAddons()
    return true
end

function Providers.Get(id)
    return byID[id]
end

function Providers.List()
    local out = {}
    for i = 1, #registry do
        out[i] = registry[i]
    end
    return out
end

function Providers.IsWatchedAddon(addonName)
    return type(addonName) == "string" and watchedAddons[addonName] == true
end

-- Runs optional LoadOnDemand loaders across all providers. Returns true when no
-- provider reports a pending load (e.g. deferred by combat lockdown).
function Providers.EnsureAllLoaded(onReady)
    local anyPending = false
    for _, provider in ipairs(registry) do
        if provider.ensureLoaded then
            local ok, ready = pcall(provider.ensureLoaded, onReady)
            if ok and ready == false then
                anyPending = true
            end
        end
    end
    return not anyPending
end

-- Two-phase unified index build: all `load` hooks run in priority order first,
-- then all `enrich` hooks (drop rates, encounter IDs) enrich the merged index.
function Providers.BuildIndex(env)
    env = env or {}
    local idx = ns.Index.New()
    for _, provider in ipairs(registry) do
        if provider.load then
            pcall(provider.load, idx, env)
        end
    end
    for _, provider in ipairs(registry) do
        if provider.enrich then
            pcall(provider.enrich, idx, env)
        end
    end
    return idx
end

-- Returns per-provider readiness and optional status notes for /rac probe.
function Providers.Status(env)
    env = env or {}
    local out = {}
    for _, provider in ipairs(registry) do
        local available = false
        if provider.isAvailable then
            local ok, val = pcall(provider.isAvailable, env)
            available = ok and val == true
        end
        local detail = nil
        if provider.status then
            local ok, text = pcall(provider.status, env)
            if ok and type(text) == "string" and text ~= "" then
                detail = text
            end
        end
        out[#out + 1] = {
            id = provider.id,
            label = provider.label,
            available = available,
            detail = detail,
        }
    end
    return out
end

-- Lets providers supply custom boss portrait rendering before falling back to
-- creature displayIDs or static icons.
function Providers.ApplyPortrait(tex, boss)
    for _, provider in ipairs(registry) do
        if provider.applyPortrait then
            local ok, applied = pcall(provider.applyPortrait, tex, boss)
            if ok and applied == true then
                return true
            end
        end
    end
    return false
end

-- Minimal public API so external loot addons can register themselves cleanly.
_G.RaccoonAPI = {
    GetVersion = function()
        return ns.VERSION
    end,
    RegisterProvider = function(spec)
        local ok = Providers.Register(spec)
        if ok and ns.index and type(ns.OnProvidersChanged) == "function" then
            ns.OnProvidersChanged()
        end
        return ok
    end,
    UnregisterProvider = function(id)
        local ok = Providers.Unregister(id)
        if ok and ns.index and type(ns.OnProvidersChanged) == "function" then
            ns.OnProvidersChanged()
        end
        return ok
    end,
    ListProviders = function()
        local ids = {}
        for _, provider in ipairs(registry) do
            ids[#ids + 1] = provider.id
        end
        return ids
    end,
    GetIndex = function()
        return ns.index
    end,
}
