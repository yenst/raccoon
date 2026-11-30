local _, ns = ...

-- /rac probe: reports loaded loot providers, indexed boss counts, and live
-- WoW Forever 16001 target GUID / Secret Values behavior.
local Probe = {}
ns.Probe = Probe

local function yesNo(ok)
    return ok and "|cff4dcc73yes|r" or "|cffff5c5cno|r"
end

local function describeValue(v)
    if ns.IsSecret(v) then
        return "|cffffb84dSECRET (" .. type(v) .. ")|r"
    end
    if v == nil then
        return "nil"
    end
    return tostring(v)
end

local function tryUnit(fn, ...)
    if type(fn) ~= "function" then
        return "n/a"
    end
    local ok, val = pcall(fn, ...)
    if not ok then
        return "err"
    end
    return describeValue(val)
end

local function countMap(tbl)
    local n = 0
    if type(tbl) == "table" then
        for _ in pairs(tbl) do
            n = n + 1
        end
    end
    return n
end

function Probe.Run()
    local version, build, _, toc = GetBuildInfo()
    ns.Print(string.format("client %s (%s), interface %s, combat=%s",
        tostring(version), tostring(build), tostring(toc), tostring(InCombatLockdown and InCombatLockdown() or false)))

    local idx = ns.index
    local sources = idx and idx.sources or {}
    local parts = {}
    for _, entry in ipairs(ns.Providers.Status()) do
        local n = sources[entry.id] or 0
        local tag = entry.label .. "=" .. yesNo(entry.available)
        if entry.detail then
            tag = tag .. " (" .. entry.detail .. ")"
        elseif n > 0 then
            tag = tag .. " (" .. tostring(n) .. ")"
        end
        parts[#parts + 1] = tag
    end
    ns.Print("providers: " .. table.concat(parts, "  "))

    local bossCount = idx and #idx.bosses or 0
    local itemCount = idx and idx.itemCount or 0
    local encCount = idx and countMap(idx.byEncounterID) or 0
    ns.Print(string.format("indexed: %d bosses, %d drops, %d encounters", bossCount, itemCount, encCount))

    local instName, instID = "", nil
    if GetInstanceInfo then
        local rawInst, _, _, _, _, _, _, rawID = GetInstanceInfo()
        instName = ns.SafeString(rawInst) or ""
        instID = (not ns.IsSecret(rawID) and type(rawID) == "number") and rawID or nil
    end
    local instBosses = ns.Index.BossesForInstance(idx, instName, instID)
    local subZone = GetSubZoneText and describeValue(GetSubZoneText()) or ""
    ns.Print(string.format("instance: %s (id=%s, bosses=%d, subzone=%s)",
        instName ~= "" and instName or "none", tostring(instID), #instBosses, subZone))

    if C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldUnitIdentityBeSecret, "target")
        ns.Print("C_Secrets.ShouldUnitIdentityBeSecret(target): " .. (ok and tostring(secret) or ("err: " .. tostring(secret))))
    end

    if not (UnitExists and UnitExists("target")) then
        ns.Print("target: none")
        return
    end
    local guid = UnitGUID and UnitGUID("target") or nil
    local name = UnitName and UnitName("target") or nil
    local npcID = ns.ParseNpcID(guid)
    ns.Print(string.format("target: name=%s  guid=%s  npcID=%s",
        describeValue(name), describeValue(guid), tostring(npcID)))
    ns.Print(string.format("meta: bossMob=%s  class=%s  level=%s  type=%s",
        tryUnit(UnitIsBossMob, "target"), tryUnit(UnitClassification, "target"),
        tryUnit(UnitLevel, "target"), tryUnit(UnitCreatureType, "target")))

    local match = ns.Index.Lookup(idx, npcID, ns.SafeString(name), instName)
    if match then
        local visible = ns.Index.VisibleItems(match, ns.db and ns.db.includeShared)
        ns.Print(string.format("match: %s (%s) — %d visible drops", match.name, match.instance, #visible))
    else
        ns.Print("match: none")
    end
end
