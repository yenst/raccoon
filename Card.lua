local ADDON, ns = ...

-- Ultra-minimal floating boss loot card with a top-pinned collapsible header
-- bar, clickable boss portrait picker, max-height cap and optional Daylight
-- or Ellesmere placement.
local Theme, W = ns.Theme, ns.W

local Card = {}
ns.Card = Card

local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local FALLBACK_PORTRAIT = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"

local DEFAULT_WIDTH = 348
local MIN_WIDTH = 240
local MAX_WIDTH = 600
local DEFAULT_MAX_HEIGHT = 400
local MIN_MAX_HEIGHT = 140
local MAX_MAX_HEIGHT = 800
local DRAG_THRESHOLD = 4

local HEADER_HEIGHT = 34
local HEADER_PORTRAIT = 24
local WING_BAR_HEIGHT = 22
local PORTRAIT_TILE = 26
local PORTRAIT_GAP = 4
local PORTRAIT_PAD_Y = 6
local ROW_HEIGHT = 26
local ICON_SIZE = 20
local PAD_X = 10
local PAD_Y = 4
local RATE_WIDTH = 36
local SCROLLBAR_GAP = 10
local NAV_BTN_SIZE = 18
local DEFAULT_POS = { point = "TOP", relPoint = "TOP", x = 240, y = -160 }

local MOVER_KEY = "card"
local daylightMover
local frame
local headerFrame
local headerPortraitBtn
local headerPortraitTex
local headerKillCross
local headerRareBadge
local headerTitle
local headerMeta
local prevBtn
local nextBtn
local minBtn
local wingBar
local wingDivider
local portraitBar
local portraitDivider
local scrollbar
local wingTabs = {}
local portraitTiles = {}
local rows = {}

local currentBoss = nil
local currentItems = {}
local currentBosses = nil
local currentKilled = nil
local currentOpts = nil
local currentIsPreview = false
local scrollOffset = 0
local pendingItemIDs = {}
local resizeState = nil
local unlockActive = false
local wasShownBeforeUnlock = false
local unlockPreviewAdded = false

-- Size & config helpers -----------------------------------------------------

local function clamp(value, lo, hi)
    return math.max(lo, math.min(hi, value))
end

local function cardWidth()
    local w = ns.db and tonumber(ns.db.width) or DEFAULT_WIDTH
    return clamp(math.floor(w + 0.5), MIN_WIDTH, MAX_WIDTH)
end

local function cardMaxHeight()
    local h = ns.db and tonumber(ns.db.maxHeight) or nil
    if not h and ns.db and tonumber(ns.db.maxRows) then
        h = HEADER_HEIGHT + 1 + PAD_Y * 2 + tonumber(ns.db.maxRows) * ROW_HEIGHT
    end
    return clamp(math.floor((h or DEFAULT_MAX_HEIGHT) + 0.5), MIN_MAX_HEIGHT, MAX_MAX_HEIGHT)
end

local function maxRowsForTop(listTop)
    local avail = cardMaxHeight() - listTop - PAD_Y
    return math.max(1, math.floor(avail / ROW_HEIGHT))
end

local function isCollapsible()
    return currentOpts ~= nil and currentOpts.collapsible == true
end

local function isMinimized()
    return not unlockActive and isCollapsible() and ns.db ~= nil and ns.db.minimized == true
end

local RARE_ATLASES = {
    "nameplates-icon-elite-silver",
    "nameplates-icon-rareelite",
    "VignetteKill",
}

local function resolveRareAtlas()
    if not (C_Texture and type(C_Texture.GetAtlasInfo) == "function") then
        return nil
    end
    for _, name in ipairs(RARE_ATLASES) do
        local ok, info = pcall(C_Texture.GetAtlasInfo, name)
        if ok and info then
            return name
        end
    end
    return nil
end

local function createRareBadge(parent, size)
    local badge = parent:CreateTexture(nil, "OVERLAY", nil, 5)
    local atlas = resolveRareAtlas()
    if atlas and type(badge.SetAtlas) == "function" then
        badge:SetSize(size, size)
        badge:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 3, 3)
        badge:SetAtlas(atlas, false)
    else
        badge:SetSize(5, 5)
        badge:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -1)
        badge:SetColorTexture(unpack(Theme.rare))
    end
    badge:Hide()
    return badge
end

local function makeDiagonalLine(parent, subLevel, thickness, color, x1, y1, x2, y2)
    local line = parent:CreateLine(nil, "OVERLAY", nil, subLevel)
    line:SetThickness(thickness)
    line:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    line:SetStartPoint("TOPLEFT", parent, x1, y1)
    line:SetEndPoint("TOPLEFT", parent, x2, y2)
    line:Hide()
    return line
end

local function createKillCross(parent, size, inset)
    local parts = {}
    local ok = type(parent.CreateLine) == "function" and pcall(function()
        local lo, hi = inset, size - inset
        local shadow = { 0, 0, 0, 0.78 }
        parts[1] = makeDiagonalLine(parent, 3, 2.8, shadow, lo, -lo, hi, -hi)
        parts[2] = makeDiagonalLine(parent, 3, 2.8, shadow, hi, -lo, lo, -hi)
        parts[3] = makeDiagonalLine(parent, 4, 1.6, Theme.killed, lo, -lo, hi, -hi)
        parts[4] = makeDiagonalLine(parent, 4, 1.6, Theme.killed, hi, -lo, lo, -hi)
    end)
    if not ok or #parts == 0 then
        local tex = parent:CreateTexture(nil, "OVERLAY", nil, 4)
        tex:SetSize(size - inset * 2, size - inset * 2)
        tex:SetPoint("CENTER", parent, "CENTER", 0, 0)
        tex:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
        tex:Hide()
        parts = { tex }
    end
    local visible = false
    return {
        SetShown = function(_, shown)
            visible = shown == true
            for i = 1, #parts do
                if visible then parts[i]:Show() else parts[i]:Hide() end
            end
        end,
        SetAlpha = function(_, alpha)
            for i = 1, #parts do
                parts[i]:SetAlpha(alpha)
            end
        end,
        IsShown = function()
            return visible
        end,
    }
end

local function portraitBorderColor(boss, selected)
    if selected then
        return Theme.accent
    end
    if boss and boss.rare then
        return Theme.rare
    end
    if boss and boss.trash then
        return Theme.trash
    end
    return Theme.border
end

-- Portrait & item resolution ------------------------------------------------

local function applyBossPortrait(tex, boss)
    if ns.Providers and ns.Providers.ApplyPortrait and ns.Providers.ApplyPortrait(tex, boss) then
        return
    end
    local displayID = boss and boss.displayID or nil
    if displayID and type(SetPortraitTextureFromCreatureDisplayID) == "function" then
        local ok = pcall(SetPortraitTextureFromCreatureDisplayID, tex, displayID)
        if ok then
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            return
        end
    end
    if boss and boss.icon then
        tex:SetTexture(boss.icon)
        tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        return
    end
    tex:SetTexture(FALLBACK_PORTRAIT)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

local function getItemInfo(itemID)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(itemID)
    end
    if GetItemInfo then
        return GetItemInfo(itemID)
    end
end

local function getItemInfoInstant(itemID)
    if C_Item and C_Item.GetItemInfoInstant then
        return C_Item.GetItemInfoInstant(itemID)
    end
    if GetItemInfoInstant then
        return GetItemInfoInstant(itemID)
    end
end

local function requestItemData(itemID)
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
end

local function resolveItemDisplay(item)
    local itemID = item.itemID
    local name, link, quality, _, _, itemType, itemSubType, _, equipLoc, icon = getItemInfo(itemID)
    if not name then
        pendingItemIDs[itemID] = true
        requestItemData(itemID)
        local _, instType, instSub, instEquip, instIcon = getItemInfoInstant(itemID)
        icon = icon or instIcon
        itemType = itemType or instType
        itemSubType = itemSubType or instSub
        equipLoc = equipLoc or instEquip
    else
        pendingItemIDs[itemID] = nil
    end

    local slotLabel = ns.FormatSlotType(equipLoc, itemType, itemSubType)
    if slotLabel == "" then
        slotLabel = item.slotType or ""
    end
    return {
        itemID = itemID,
        name = name or item.name or ("Item #" .. tostring(itemID)),
        link = link,
        quality = quality or item.quality or 1,
        icon = icon or FALLBACK_ICON,
        slotLabel = slotLabel,
        rateLabel = ns.FormatDropRate(item.dropRate),
    }
end

-- Tooltips & top-pinned positioning -----------------------------------------

local function tooltipAnchor(owner)
    local uiWidth = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 1200
    local centerX = owner.GetCenter and select(1, owner:GetCenter()) or nil
    if centerX and centerX > uiWidth * 0.55 then
        return "ANCHOR_LEFT"
    end
    return "ANCHOR_RIGHT"
end

local function showItemTooltip(row)
    if resizeState and resizeState.dragged then
        return
    end
    local itemID = row.itemID
    if not itemID then
        return
    end
    GameTooltip:SetOwner(row, tooltipAnchor(frame))
    if GameTooltip.SetItemByID then
        pcall(GameTooltip.SetItemByID, GameTooltip, itemID)
    elseif row.itemLink then
        pcall(GameTooltip.SetHyperlink, GameTooltip, row.itemLink)
    end
    GameTooltip:Show()
end

local function showBossTooltip(tile)
    if resizeState and resizeState.dragged then
        return
    end
    local boss = tile.bossRecord
    if type(boss) ~= "table" then
        return
    end
    GameTooltip:SetOwner(tile, tooltipAnchor(frame))
    if GameTooltip.SetText then
        GameTooltip:SetText(boss.name, 1, 1, 1)
    end
    if GameTooltip.AddLine then
        local count = #ns.Index.VisibleItems(boss, ns.db and ns.db.includeShared)
        local sub = count == 1 and "1 drop" or (tostring(count) .. " drops")
        if not boss.trash then
            if boss.rare then
                sub = "Rare · " .. sub
            end
            if currentKilled and currentKilled[boss] then
                sub = sub .. " · Defeated"
            end
        end
        GameTooltip:AddLine(sub, Theme.muted[1], Theme.muted[2], Theme.muted[3])
    end
    GameTooltip:Show()
end

-- Daylight owns a mouse-transparent rectangle at the full size of the card.
-- Pin the visible rows to its top left so collapsing never moves the header,
-- even when the profile stores the center of the mover.
local function setDefault(default, pos)
    default[1], default[2], default[3] = pos.point, UIParent, pos.relPoint or pos.point
    default[4], default[5] = pos.x, pos.y
end

local function registerDaylightMover()
    local api = Theme.daylight
    if not (api and api.IsUnlocked) then return end
    local me = api.For(ADDON)
    if not (me and me.RegisterMover and me.SaveMover and me.ResetMover) then return end
    local anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(cardWidth(), cardMaxHeight())
    anchor:EnableMouse(false)
    local default = {}
    setDefault(default, ns.db and ns.db.pos or DEFAULT_POS)
    if not me.RegisterMover(anchor, MOVER_KEY, ns.TITLE, default) then
        anchor:Hide()
        return
    end
    anchor:Show()
    daylightMover = { anchor = anchor, default = default, api = me }
end

local function persistMover(reset)
    local mover = daylightMover
    if not mover then return end
    if InCombatLockdown and InCombatLockdown() then
        mover.pendingReset = reset or mover.pendingReset
        mover.anchor:RegisterEvent("PLAYER_REGEN_ENABLED")
        mover.anchor:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            self:SetScript("OnEvent", nil)
            persistMover(mover.pendingReset)
            mover.pendingReset = nil
        end)
        return
    end
    if reset then
        setDefault(mover.default, DEFAULT_POS)
        mover.api.ResetMover(MOVER_KEY)
    else
        mover.api.SaveMover(MOVER_KEY)
    end
end

local function sizeMover(save)
    if daylightMover then
        daylightMover.anchor:SetSize(cardWidth(), cardMaxHeight())
        if save then persistMover() end
    end
end

local function moveTarget()
    if daylightMover then return daylightMover.anchor end
    return frame
end

local function applyPosition()
    if not frame then
        return
    end
    if daylightMover then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", daylightMover.anchor, "TOPLEFT", 0, 0)
        return
    end
    local pos = ns.db and ns.db.pos or DEFAULT_POS
    frame:ClearAllPoints()
    frame:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
end

local function savePosition(point, relPoint, x, y)
    if not ns.db then
        return
    end
    ns.db.pos = { point = point, relPoint = relPoint, x = x, y = y }
end

local function moverScale()
    if not daylightMover then return 1 end
    return daylightMover.anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function saveCurrentPoint()
    local point, _, relPoint, x, y = moveTarget():GetPoint()
    if not (point and x and y and ns.db) then return end
    local scale = moverScale()
    savePosition(point, relPoint or point, math.floor(x * scale + 0.5), math.floor(y * scale + 0.5))
    if daylightMover then
        -- SaveMover leaves a never-moved Daylight default alone. A direct
        -- Raccoon drag must move that default too for the next login.
        setDefault(daylightMover.default, ns.db.pos)
        persistMover()
    end
end

local function pinTopLeft()
    local target = moveTarget()
    local left = target and target.GetLeft and target:GetLeft()
    local top = target and target.GetTop and target:GetTop()
    local uiHeight = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if left and top and uiHeight then
        local y = top - uiHeight / moverScale()
        target:ClearAllPoints()
        target:SetPoint("TOPLEFT", UIParent, "TOPLEFT", math.floor(left + 0.5), math.floor(y + 0.5))
        return true
    end
    return false
end

local function ensureTopAnchor()
    if not (frame and frame:IsShown()) then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    local point = frame:GetPoint()
    if point and not point:find("TOP", 1, true) then
        if pinTopLeft() then
            saveCurrentPoint()
        end
    end
end

-- Unlock previews -----------------------------------------------------------

local renderLayout

local function onUnlockModeChanged(active)
    if unlockActive == active then return end
    unlockActive = active == true
    if not frame then
        return
    end
    if unlockActive then
        wasShownBeforeUnlock = frame:IsShown() == true
        unlockPreviewAdded = false
        if not currentBoss and ns.index and #ns.index.bosses > 0 then
            local sample = ns.index.bosses[1]
            local items = ns.Index.VisibleItems(sample, ns.db and ns.db.includeShared)
            if #items > 0 then
                currentBoss = sample
                currentItems = items
                currentBosses = ns.Index.BossesForInstance(ns.index, sample.instance, sample.instanceID)
                currentOpts = { bosses = currentBosses, collapsible = true }
                currentIsPreview = true
                unlockPreviewAdded = true
            end
        end
        if currentBoss then
            renderLayout()
        else
            frame:SetWidth(cardWidth())
            frame:SetHeight(cardMaxHeight())
        end
        frame:Show()
        return
    end

    if not daylightMover and pinTopLeft() then
        saveCurrentPoint()
    end
    if unlockPreviewAdded then
        unlockPreviewAdded = false
        Card.Hide()
        return
    end
    if wasShownBeforeUnlock and currentBoss then
        renderLayout()
        frame:Show()
    elseif not wasShownBeforeUnlock then
        frame:Hide()
    end
end

local function registerUnlock()
    if daylightMover then
        local function update()
            onUnlockModeChanged(Theme.daylight.IsUnlocked())
        end
        Theme.daylight.On("UnlockChanged", update, ADDON)
        update()
        return
    end
    local eui = _G.EllesmereUI
    if not (Theme.ellesmere and type(eui) == "table" and type(eui.RegisterUnlockElements) == "function") then
        return
    end
    local spec = {
        key = "Raccoon_Card",
        label = ns.TITLE,
        group = ns.TITLE,
        order = 905,
        noSpecLayout = true,
        getFrame = function() return frame end,
        getSize = function() return cardWidth(), cardMaxHeight() end,
        setWidth = function(_, w)
            if w then Card.SetWidth(w) end
        end,
        setHeight = function(_, h)
            if h then Card.SetMaxHeight(h) end
        end,
        savePos = function(_, point, relPoint, x, y)
            if not point then return end
            savePosition(point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5))
        end,
        loadPos = function() return ns.db and ns.db.pos end,
        clearPos = function()
            if ns.db then ns.db.pos = nil end
            applyPosition()
        end,
        applyPos = applyPosition,
        savePosition = function(_, point, relPoint, x, y)
            if not point then return end
            savePosition(point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5))
        end,
        loadPosition = function() return ns.db and ns.db.pos end,
        clearPosition = function()
            if ns.db then ns.db.pos = nil end
            applyPosition()
        end,
        applyPosition = applyPosition,
    }
    local elem = type(eui.MakeUnlockElement) == "function" and eui.MakeUnlockElement(spec) or spec
    pcall(eui.RegisterUnlockElements, eui, { elem }, "Raccoon")
    if type(eui.RegisterUnlockModeListener) == "function" then
        pcall(eui.RegisterUnlockModeListener, eui, "Raccoon", onUnlockModeChanged)
    end
end

-- Move, lock, and hold-right-click resize -----------------------------------

function Card.ToggleLock()
    if not ns.db then
        return
    end
    ns.db.locked = not ns.db.locked
    ns.Print(ns.db.locked and "Card locked." or "Card unlocked. Drag to move, hold right-click to resize.")
end

local dragging = false

local function onDragStart()
    if unlockActive or (ns.db and ns.db.locked) then
        return
    end
    dragging = true
    moveTarget():StartMoving()
end

local function onDragStop()
    if not dragging then return end
    dragging = false
    moveTarget():StopMovingOrSizing()
    pinTopLeft()
    saveCurrentPoint()
end

local function updateResize()
    if not (resizeState and GetCursorPosition) then
        return
    end
    local cx, cy = GetCursorPosition()
    local scale = frame:GetEffectiveScale() or 1
    if scale == 0 then
        scale = 1
    end
    local dx = (cx - resizeState.startX) / scale
    local dy = (resizeState.startY - cy) / scale
    if not resizeState.dragged then
        if math.abs(dx) < DRAG_THRESHOLD and math.abs(dy) < DRAG_THRESHOLD then
            return
        end
        resizeState.dragged = true
        pinTopLeft()
        frame.border:SetColor(Theme.accent)
        GameTooltip:Hide()
    end

    local nextWidth = clamp(math.floor(resizeState.startW + dx + 0.5), MIN_WIDTH, MAX_WIDTH)
    local nextHeight = clamp(math.floor(resizeState.startH + dy + 0.5), MIN_MAX_HEIGHT, MAX_MAX_HEIGHT)
    if ns.db then
        ns.db.width = nextWidth
        if not isMinimized() then
            ns.db.maxHeight = nextHeight
            ns.db.maxRows = nil
        end
    end
    frame:SetWidth(nextWidth)
    sizeMover(false)
    renderLayout()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

local function onRightDown()
    if unlockActive or not ns.db then
        return
    end
    if ns.db.locked or not GetCursorPosition then
        resizeState = { locked = true, dragged = false }
        return
    end
    local cx, cy = GetCursorPosition()
    resizeState = {
        startX = cx,
        startY = cy,
        startW = cardWidth(),
        startH = cardMaxHeight(),
        dragged = false,
    }
    frame:SetScript("OnUpdate", updateResize)
end

local function onRightUp()
    frame:SetScript("OnUpdate", nil)
    frame.border:SetColor(Theme.border)
    local state = resizeState
    resizeState = nil
    if not state then
        return
    end
    if state.dragged then
        pinTopLeft()
        saveCurrentPoint()
    else
        Card.ToggleLock()
    end
end

local function wireInteraction(widget)
    widget:EnableMouse(true)
    widget:RegisterForDrag("LeftButton")
    widget:SetScript("OnDragStart", onDragStart)
    widget:SetScript("OnDragStop", onDragStop)
    widget:HookScript("OnMouseDown", function(_, button)
        if button == "RightButton" then
            onRightDown()
        end
    end)
    widget:HookScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            onRightUp()
        end
    end)
end

-- Wing switcher tab bar -----------------------------------------------------

local function ensureWingTab(index)
    if wingTabs[index] then
        return wingTabs[index]
    end
    local tab = CreateFrame("Button", nil, wingBar)
    tab:SetHeight(WING_BAR_HEIGHT)
    tab:RegisterForClicks("LeftButtonUp")

    local label = W.Text(tab, 11, Theme.muted, "CENTER")
    label:SetPoint("LEFT", tab, "LEFT", 2, 1)
    label:SetPoint("RIGHT", tab, "RIGHT", -2, 1)
    tab.label = label

    local bar = tab:CreateTexture(nil, "OVERLAY")
    bar:SetHeight(2)
    bar:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 4, 0)
    bar:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, 0)
    bar:SetColorTexture(unpack(Theme.accent))
    bar:Hide()
    tab.bar = bar

    tab:SetScript("OnEnter", function(self)
        self.label:SetTextColor(unpack(Theme.text))
    end)
    tab:SetScript("OnLeave", function(self)
        local active = currentOpts and self.wingRecord == currentOpts.activeWing
        self.label:SetTextColor(unpack(active and Theme.text or Theme.muted))
    end)
    tab:SetScript("OnClick", function(self)
        if type(self.wingRecord) == "table" and currentOpts and type(currentOpts.onSelectWing) == "function" then
            currentOpts.onSelectWing(self.wingRecord)
        end
    end)
    wireInteraction(tab)
    tab:Hide()
    wingTabs[index] = tab
    return tab
end

local function renderWingBar(width)
    local wings = currentOpts and currentOpts.wings or nil
    local showBar = not isMinimized() and type(wings) == "table" and #wings > 1
    if not showBar then
        if wingBar then
            wingBar:Hide()
            wingDivider:Hide()
        end
        for i = 1, #wingTabs do
            wingTabs[i].wingRecord = nil
            wingTabs[i]:Hide()
        end
        return 0
    end

    local count = #wings
    local usable = math.max(40, width - 2)
    local tabW = usable / count
    local activeWing = currentOpts.activeWing

    wingBar:SetHeight(WING_BAR_HEIGHT)
    wingBar:Show()
    wingDivider:Show()

    for i = 1, math.max(#wingTabs, count) do
        local tab = i <= count and ensureWingTab(i) or wingTabs[i]
        local wing = wings[i]
        if i <= count and wing then
            local active = wing == activeWing
            tab.wingRecord = wing
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", wingBar, "TOPLEFT", math.floor((i - 1) * tabW + 0.5), 0)
            tab:SetWidth(math.floor(i * tabW + 0.5) - math.floor((i - 1) * tabW + 0.5))
            tab.label:SetText(wing.label or wing.name or "")
            tab.label:SetTextColor(unpack(active and Theme.text or Theme.muted))
            if active then tab.bar:Show() else tab.bar:Hide() end
            tab:Show()
        elseif tab then
            tab.wingRecord = nil
            tab.bar:Hide()
            tab:Hide()
        end
    end
    return WING_BAR_HEIGHT
end

-- Boss portrait picker bar --------------------------------------------------

local function stepBoss(delta)
    if not (currentBosses and #currentBosses > 1 and currentOpts and type(currentOpts.onSelectBoss) == "function") then
        return
    end
    local idx = 1
    for i = 1, #currentBosses do
        if currentBosses[i] == currentBoss then
            idx = i
            break
        end
    end
    local nextIdx = ((idx - 1 + delta) % #currentBosses) + 1
    currentOpts.onSelectBoss(currentBosses[nextIdx])
end

local function bossIndexOf(boss)
    if not currentBosses then
        return nil
    end
    for i = 1, #currentBosses do
        if currentBosses[i] == boss then
            return i
        end
    end
    return nil
end

local function ensurePortraitTile(index)
    if portraitTiles[index] then
        return portraitTiles[index]
    end
    local tile = CreateFrame("Button", nil, portraitBar)
    tile:SetSize(PORTRAIT_TILE, PORTRAIT_TILE)
    tile:RegisterForClicks("LeftButtonUp")
    local tileBg = tile:CreateTexture(nil, "BACKGROUND")
    tileBg:SetAllPoints()
    tileBg:SetColorTexture(unpack(Theme.input))
    tile.border = W.Border(tile, Theme.border, "OVERLAY", 5)

    local tex = tile:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", tile, "TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -1, 1)
    tile.tex = tex
    tile.killCross = createKillCross(tile, PORTRAIT_TILE, 5)
    tile.rareBadge = createRareBadge(tile, 13)

    tile:SetScript("OnEnter", function(self)
        self.border:SetColor(Theme.accent)
        showBossTooltip(self)
    end)
    tile:SetScript("OnLeave", function(self)
        self.border:SetColor(portraitBorderColor(self.bossRecord, self.bossRecord == currentBoss))
        GameTooltip:Hide()
    end)
    tile:SetScript("OnClick", function(self)
        if type(self.bossRecord) == "table" and currentOpts and type(currentOpts.onSelectBoss) == "function" then
            currentOpts.onSelectBoss(self.bossRecord)
        end
    end)
    wireInteraction(tile)
    tile:Hide()
    portraitTiles[index] = tile
    return tile
end

local function renderPortraitBar(width, topY)
    local showBar = not isMinimized() and currentBosses ~= nil and #currentBosses > 1
    if not showBar then
        portraitBar:Hide()
        portraitDivider:Hide()
        for i = 1, #portraitTiles do
            portraitTiles[i]:Hide()
        end
        return 0
    end

    portraitBar:ClearAllPoints()
    portraitBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -(topY or (HEADER_HEIGHT + 1)))
    portraitBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -(topY or (HEADER_HEIGHT + 1)))

    local usable = math.max(PORTRAIT_TILE, width - PAD_X * 2)
    local cols = math.max(1, math.floor((usable + PORTRAIT_GAP) / (PORTRAIT_TILE + PORTRAIT_GAP)))
    local count = #currentBosses
    local numRows = math.ceil(count / cols)
    local barHeight = numRows * PORTRAIT_TILE + (numRows - 1) * PORTRAIT_GAP + PORTRAIT_PAD_Y * 2

    portraitBar:SetHeight(barHeight)
    portraitBar:Show()
    portraitDivider:Show()

    for i = 1, math.max(#portraitTiles, count) do
        local tile = i <= count and ensurePortraitTile(i) or portraitTiles[i]
        local boss = currentBosses[i]
        if i <= count and boss then
            local col = (i - 1) % cols
            local rowIdx = math.floor((i - 1) / cols)
            local x = PAD_X + col * (PORTRAIT_TILE + PORTRAIT_GAP)
            local y = -(PORTRAIT_PAD_Y + rowIdx * (PORTRAIT_TILE + PORTRAIT_GAP))
            local selected = boss == currentBoss
            local killed = currentKilled ~= nil and currentKilled[boss] == true

            tile.bossRecord = boss
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", portraitBar, "TOPLEFT", x, y)
            applyBossPortrait(tile.tex, boss)
            tile.border:SetColor(portraitBorderColor(boss, selected))
            if tile.tex.SetDesaturated then
                tile.tex:SetDesaturated(killed and not selected)
            end
            tile.tex:SetAlpha(killed and (selected and 0.85 or 0.38) or 1)
            tile.killCross:SetShown(killed)
            tile.killCross:SetAlpha(selected and 0.75 or 0.90)
            tile.rareBadge:SetShown(boss.rare == true)
            tile.rareBadge:SetAlpha(killed and not selected and 0.45 or 1)
            tile:Show()
        elseif tile then
            tile.bossRecord = nil
            tile.killCross:SetShown(false)
            tile.rareBadge:Hide()
            tile:Hide()
        end
    end
    return barHeight
end

-- Item row pool & rendering -------------------------------------------------

local function ensureRow(index)
    if rows[index] then
        return rows[index]
    end
    local btn = CreateFrame("Button", nil, frame)
    btn:SetHeight(ROW_HEIGHT)
    btn:RegisterForClicks("LeftButtonUp")

    local hover = btn:CreateTexture(nil, "BACKGROUND")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(Theme.rowHover))
    hover:Hide()
    btn.hover = hover

    local tile = W.IconTile(btn, ICON_SIZE)
    tile:SetPoint("LEFT", btn, "LEFT", PAD_X, 0)
    btn.tile = tile
    btn.icon = tile.icon

    btn.rate = W.Text(btn, 11, Theme.muted, "RIGHT")
    btn.rate:SetWidth(RATE_WIDTH)
    btn.slot = W.Text(btn, 11, Theme.muted, "RIGHT")
    btn.name = W.Text(btn, 12, Theme.text, "LEFT")

    btn:SetScript("OnEnter", function(self)
        self.hover:Show()
        showItemTooltip(self)
    end)
    btn:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    btn:SetScript("OnClick", function(self)
        W.ModifiedItemClick(self.itemID)
    end)
    wireInteraction(btn)
    btn:Hide()
    rows[index] = btn
    return btn
end

local function hasAnyDropRate(items)
    for i = 1, #items do
        if type(items[i].dropRate) == "number" and items[i].dropRate > 0 then
            return true
        end
    end
    return false
end

local function paintRow(row, item, anyRate, rightPad, topY)
    local info = resolveItemDisplay(item)
    row.itemID = info.itemID
    row.itemLink = info.link
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -topY)
    row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -topY)
    row.icon:SetTexture(info.icon)
    row.tile:SetQuality(info.quality)
    row.name:SetText(info.name)
    row.name:SetTextColor(unpack(Theme.QualityColor(info.quality)))

    row.rate:ClearAllPoints()
    row.rate:SetPoint("RIGHT", row, "RIGHT", -rightPad, 0)
    row.slot:ClearAllPoints()
    if anyRate then
        row.rate:SetText(info.rateLabel)
        row.rate:Show()
        row.slot:SetPoint("RIGHT", row.rate, "LEFT", -6, 0)
    else
        row.rate:Hide()
        row.slot:SetPoint("RIGHT", row, "RIGHT", -rightPad, 0)
    end

    row.slot:SetText(info.slotLabel)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.tile, "RIGHT", 8, 0)
    if info.slotLabel ~= "" then
        row.name:SetPoint("RIGHT", row.slot, "LEFT", -8, 0)
    elseif anyRate then
        row.name:SetPoint("RIGHT", row.rate, "LEFT", -8, 0)
    else
        row.name:SetPoint("RIGHT", row, "RIGHT", -rightPad, 0)
    end
    row:Show()
end

-- Header controls & master layout -------------------------------------------

local HEADER_ICONS = {
    ["<"] = "Interface\\AddOns\\Raccoon\\Media\\Icons\\prev.tga",
    [">"] = "Interface\\AddOns\\Raccoon\\Media\\Icons\\next.tga",
    ["+"] = "Interface\\AddOns\\Raccoon\\Media\\Icons\\expand.tga",
    ["-"] = "Interface\\AddOns\\Raccoon\\Media\\Icons\\collapse.tga",
}

local function makeHeaderButton(parent, label, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(NAV_BTN_SIZE, NAV_BTN_SIZE)
    btn:RegisterForClicks("LeftButtonUp")
    if Theme.skin and not Theme.daylight then
        local text = W.Text(btn, 12, Theme.muted, "CENTER")
        text:SetPoint("CENTER")
        function btn:SetSymbol(symbol) text:SetText(symbol) end
        btn:SetScript("OnEnter", function() text:SetTextColor(unpack(Theme.accent)) end)
        btn:SetScript("OnLeave", function() text:SetTextColor(unpack(Theme.muted)) end)
    else
        local icon = btn:CreateTexture(nil, "OVERLAY")
        icon:SetSize(11, 11)
        icon:SetPoint("CENTER")
        icon:SetVertexColor(unpack(Theme.muted))
        function btn:SetSymbol(symbol) icon:SetTexture(HEADER_ICONS[symbol]) end
        btn:SetScript("OnEnter", function() icon:SetVertexColor(unpack(Theme.accent)) end)
        btn:SetScript("OnLeave", function() icon:SetVertexColor(unpack(Theme.muted)) end)
    end
    btn:SetSymbol(label)
    btn:SetScript("OnClick", onClick)
    btn:Hide()
    return btn
end

local function updateHeader()
    if not (headerFrame and currentBoss) then
        return
    end
    applyBossPortrait(headerPortraitTex, currentBoss)
    local killed = currentKilled ~= nil and currentKilled[currentBoss] == true
    headerPortraitBtn.border:SetColor(portraitBorderColor(currentBoss, false))
    if headerPortraitTex.SetDesaturated then
        headerPortraitTex:SetDesaturated(killed)
    end
    headerPortraitTex:SetAlpha(killed and 0.65 or 1)
    if headerKillCross then
        headerKillCross:SetShown(killed)
        headerKillCross:SetAlpha(0.85)
    end
    if headerRareBadge then
        headerRareBadge:SetShown(currentBoss.rare == true)
    end
    headerTitle:SetText(currentBoss.name)

    local mini = isMinimized()
    local multi = currentBosses ~= nil and #currentBosses > 1
    local meta
    if mini and multi then
        meta = string.format("%d/%d", bossIndexOf(currentBoss) or 1, #currentBosses)
    elseif currentBoss.instance ~= "" then
        meta = currentBoss.instance
    else
        meta = tostring(#currentItems) .. " drops"
    end
    if currentIsPreview then
        meta = "Preview · " .. meta
    end
    headerMeta:SetText(meta)

    minBtn:SetSymbol(mini and "+" or "-")
    local anchor, anchorPoint, offsetX = headerFrame, "RIGHT", -(PAD_X - 2)
    local function place(btn, visible)
        if not visible then
            btn:Hide()
            return
        end
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", anchor, anchorPoint, offsetX, -1)
        btn:Show()
        anchor, anchorPoint, offsetX = btn, "LEFT", -1
    end

    place(minBtn, isCollapsible())
    place(nextBtn, mini and multi)
    place(prevBtn, mini and multi)

    headerMeta:ClearAllPoints()
    if anchor == headerFrame then
        headerMeta:SetPoint("RIGHT", headerFrame, "RIGHT", -PAD_X, -1)
    else
        headerMeta:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
    end
end

local lastListTop = HEADER_HEIGHT + 1 + PAD_Y

renderLayout = function()
    if not (frame and currentBoss) then
        return
    end
    local width = cardWidth()
    frame:SetWidth(width)
    updateHeader()

    if isMinimized() then
        renderWingBar(width)
        renderPortraitBar(width, HEADER_HEIGHT + 1)
        for i = 1, #rows do
            rows[i].itemID = nil
            rows[i].itemLink = nil
            rows[i]:Hide()
        end
        scrollbar:Hide()
        frame:SetHeight(HEADER_HEIGHT + 2)
        return
    end

    local wingHeight = renderWingBar(width)
    local barTop = HEADER_HEIGHT + 1 + (wingHeight > 0 and (wingHeight + 1) or 0)
    local barHeight = renderPortraitBar(width, barTop)
    local listTop = barTop + (barHeight > 0 and (barHeight + 1) or 0) + PAD_Y
    lastListTop = listTop

    local limit = maxRowsForTop(listTop)
    local total = #currentItems
    local visible = math.min(total, limit)
    local maxOffset = math.max(0, total - visible)
    if scrollOffset > maxOffset then
        scrollOffset = maxOffset
    end

    local rightPad = total > visible and (PAD_X + SCROLLBAR_GAP) or PAD_X
    local anyRate = hasAnyDropRate(currentItems)

    for i = 1, math.max(#rows, visible) do
        local row = i <= visible and ensureRow(i) or rows[i]
        local item = currentItems[scrollOffset + i]
        if i <= visible and item then
            paintRow(row, item, anyRate, rightPad, listTop + (i - 1) * ROW_HEIGHT)
        elseif row then
            row.itemID = nil
            row.itemLink = nil
            row:Hide()
        end
    end

    local contentHeight = listTop + math.max(1, visible) * ROW_HEIGHT + PAD_Y
    if unlockActive or (resizeState and resizeState.dragged) then
        frame:SetHeight(cardMaxHeight())
    else
        frame:SetHeight(math.min(cardMaxHeight(), contentHeight))
    end
    scrollbar:ClearAllPoints()
    scrollbar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -listTop)
    scrollbar:SetHeight(visible * ROW_HEIGHT)
    scrollbar:Update(scrollOffset, visible, total)
end

-- Frame construction --------------------------------------------------------

local accentBar

local function buildHeader(parent)
    headerFrame = CreateFrame("Frame", nil, parent)
    headerFrame:SetHeight(HEADER_HEIGHT)
    headerFrame:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    headerFrame:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -1)
    headerFrame:EnableMouseWheel(true)
    headerFrame:SetScript("OnMouseWheel", function(_, delta)
        if currentBosses and #currentBosses > 1 then
            stepBoss(delta > 0 and -1 or 1)
        end
    end)
    local headerBg = headerFrame:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()
    headerBg:SetColorTexture(unpack(Theme.barBg))

    accentBar = headerFrame:CreateTexture(nil, "OVERLAY")
    accentBar:SetHeight(2)
    accentBar:SetPoint("TOPLEFT", headerFrame, "TOPLEFT", 0, 0)
    accentBar:SetPoint("TOPRIGHT", headerFrame, "TOPRIGHT", 0, 0)
    accentBar:SetColorTexture(unpack(Theme.accent))

    local divider = W.Line(headerFrame, Theme.hairline)
    divider:SetPoint("TOPLEFT", headerFrame, "BOTTOMLEFT", 0, 0)
    divider:SetPoint("TOPRIGHT", headerFrame, "BOTTOMRIGHT", 0, 0)

    headerPortraitBtn = CreateFrame("Button", nil, headerFrame)
    headerPortraitBtn:SetSize(HEADER_PORTRAIT, HEADER_PORTRAIT)
    headerPortraitBtn:SetPoint("LEFT", headerFrame, "LEFT", PAD_X, -1)
    headerPortraitBtn:RegisterForClicks("LeftButtonUp")
    local pBg = headerPortraitBtn:CreateTexture(nil, "BACKGROUND")
    pBg:SetAllPoints()
    pBg:SetColorTexture(unpack(Theme.input))
    headerPortraitBtn.border = W.Border(headerPortraitBtn, Theme.border, "OVERLAY", 5)
    headerPortraitTex = headerPortraitBtn:CreateTexture(nil, "ARTWORK")
    headerPortraitTex:SetPoint("TOPLEFT", headerPortraitBtn, "TOPLEFT", 1, -1)
    headerPortraitTex:SetPoint("BOTTOMRIGHT", headerPortraitBtn, "BOTTOMRIGHT", -1, 1)
    headerKillCross = createKillCross(headerPortraitBtn, HEADER_PORTRAIT, 5)
    headerRareBadge = createRareBadge(headerPortraitBtn, 12)
    headerPortraitBtn:SetScript("OnEnter", function(self)
        if isCollapsible() then
            self.border:SetColor(Theme.accent)
        end
    end)
    headerPortraitBtn:SetScript("OnLeave", function(self)
        self.border:SetColor(portraitBorderColor(currentBoss, false))
    end)
    headerPortraitBtn:SetScript("OnClick", function()
        if isCollapsible() then
            Card.ToggleMinimized()
        end
    end)
    wireInteraction(headerPortraitBtn)

    minBtn = makeHeaderButton(headerFrame, "-", function() Card.ToggleMinimized() end)
    nextBtn = makeHeaderButton(headerFrame, ">", function() stepBoss(1) end)
    prevBtn = makeHeaderButton(headerFrame, "<", function() stepBoss(-1) end)

    headerMeta = W.Text(headerFrame, 11, Theme.muted, "RIGHT")
    headerMeta:SetPoint("RIGHT", headerFrame, "RIGHT", -PAD_X, -1)

    headerTitle = W.Text(headerFrame, 13, Theme.text, "LEFT")
    headerTitle:SetPoint("LEFT", headerPortraitBtn, "RIGHT", 8, 0)
    headerTitle:SetPoint("RIGHT", headerMeta, "LEFT", -8, 0)

    wireInteraction(headerFrame)
end

function Card.Init()
    if frame then
        return frame
    end
    registerDaylightMover()
    local parent = daylightMover and daylightMover.anchor or UIParent
    frame = CreateFrame("Frame", "RaccoonCardFrame", parent)
    frame:SetWidth(cardWidth())
    frame:SetHeight(HEADER_HEIGHT + ROW_HEIGHT + PAD_Y * 2)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(not daylightMover)
    frame:SetMovable(true)
    frame:EnableMouseWheel(true)
    local bgFrame = CreateFrame("Frame", nil, frame)
    bgFrame:SetAllPoints()
    if frame.GetFrameLevel and bgFrame.SetFrameLevel then
        bgFrame:SetFrameLevel(frame:GetFrameLevel() or 0)
    end
    local S = Theme.skin
    if S and S.Shell then
        S.Shell(bgFrame, { noTopBar = true, noBorder = true })
    else
        local bg = bgFrame:CreateTexture(nil, "BACKGROUND", nil, -8)
        bg:SetAllPoints()
        bg:SetColorTexture(unpack(Theme.bg))
    end
    frame.border = W.Border(frame, Theme.border, "OVERLAY", 6)
    wireInteraction(frame)

    buildHeader(frame)

    wingBar = CreateFrame("Frame", nil, frame)
    wingBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -(HEADER_HEIGHT + 1))
    wingBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -(HEADER_HEIGHT + 1))
    wingBar:Hide()

    wingDivider = W.Line(frame, Theme.hairline)
    wingDivider:SetPoint("TOPLEFT", wingBar, "BOTTOMLEFT", 0, 0)
    wingDivider:SetPoint("TOPRIGHT", wingBar, "BOTTOMRIGHT", 0, 0)
    wingDivider:Hide()

    portraitBar = CreateFrame("Frame", nil, frame)
    portraitBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -(HEADER_HEIGHT + 1))
    portraitBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -(HEADER_HEIGHT + 1))
    portraitBar:Hide()

    portraitDivider = W.Line(frame, Theme.hairline)
    portraitDivider:SetPoint("TOPLEFT", portraitBar, "BOTTOMLEFT", 0, 0)
    portraitDivider:SetPoint("TOPRIGHT", portraitBar, "BOTTOMRIGHT", 0, 0)
    portraitDivider:Hide()

    scrollbar = W.ScrollBar(frame, function(nextOffset)
        scrollOffset = nextOffset
        renderLayout()
    end)

    frame:SetScript("OnMouseWheel", function(_, delta)
        if isMinimized() then
            if currentBosses and #currentBosses > 1 then
                stepBoss(delta > 0 and -1 or 1)
            end
            return
        end
        local maxOffset = math.max(0, #currentItems - maxRowsForTop(lastListTop))
        if maxOffset == 0 then
            return
        end
        local nextOffset = math.max(0, math.min(maxOffset, scrollOffset - delta))
        if nextOffset ~= scrollOffset then
            scrollOffset = nextOffset
            renderLayout()
        end
    end)

    for i = 1, 12 do
        ensureRow(i)
    end

    applyPosition()
    frame:Hide()
    registerUnlock()
    return frame
end

function Card.ShowBoss(boss, items, isPreview, opts)
    if not frame then
        Card.Init()
    end
    if not boss or type(items) ~= "table" or #items == 0 then
        Card.Hide()
        return
    end
    unlockPreviewAdded = false
    currentBoss = boss
    currentItems = items
    currentIsPreview = isPreview == true
    currentOpts = opts
    currentBosses = opts and opts.bosses or nil
    currentKilled = opts and opts.killed or nil
    scrollOffset = 0
    pendingItemIDs = {}

    ensureTopAnchor()
    renderLayout()
    frame:Show()
end

function Card.Hide()
    if frame then
        frame:SetScript("OnUpdate", nil)
        frame.border:SetColor(Theme.border)
    end
    resizeState = nil
    currentBoss = nil
    currentItems = {}
    currentBosses = nil
    currentKilled = nil
    currentOpts = nil
    currentIsPreview = false
    pendingItemIDs = {}
    if frame then
        frame:Hide()
    end
end

function Card.IsShown()
    return frame ~= nil and frame:IsShown() == true
end

function Card.CurrentBoss()
    return currentBoss
end

function Card.IsMinimized()
    return isMinimized()
end

function Card.HasDaylightMover()
    return daylightMover ~= nil
end

function Card.SizeRange()
    return MIN_WIDTH, MAX_WIDTH, MIN_MAX_HEIGHT, MAX_MAX_HEIGHT
end

function Card.GetWidth()
    return cardWidth()
end

function Card.GetMaxHeight()
    return cardMaxHeight()
end

function Card.SetWidth(w)
    if not ns.db then
        return
    end
    ns.db.width = clamp(math.floor(tonumber(w) + 0.5), MIN_WIDTH, MAX_WIDTH)
    sizeMover(true)
    if frame then
        ensureTopAnchor()
        frame:SetWidth(cardWidth())
        if currentBoss then
            renderLayout()
        end
    end
end

function Card.SetMaxHeight(h)
    if not ns.db then
        return
    end
    ns.db.maxHeight = clamp(math.floor(tonumber(h) + 0.5), MIN_MAX_HEIGHT, MAX_MAX_HEIGHT)
    ns.db.maxRows = nil
    sizeMover(true)
    if frame then
        ensureTopAnchor()
        if currentBoss then
            renderLayout()
        elseif unlockActive then
            frame:SetHeight(cardMaxHeight())
        end
    end
end

function Card.SetMinimized(flag)
    if not ns.db then
        return
    end
    ns.db.minimized = flag == true
    if frame and frame:IsShown() and currentBoss then
        ensureTopAnchor()
        renderLayout()
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function Card.ToggleMinimized()
    Card.SetMinimized(not (ns.db and ns.db.minimized == true))
end

function Card.ResetLayout()
    if ns.db then
        ns.db.pos = nil
        ns.db.width = nil
        ns.db.maxHeight = nil
        ns.db.maxRows = nil
    end
    sizeMover(false)
    persistMover(true)
    applyPosition()
    if frame and frame:IsShown() and currentBoss then
        renderLayout()
    elseif frame then
        frame:SetWidth(cardWidth())
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function Card.OnItemLoaded(itemID)
    if not (frame and frame:IsShown() and not isMinimized() and pendingItemIDs[itemID]) then
        return
    end
    pendingItemIDs[itemID] = nil
    renderLayout()
end

Theme.OnChange(function()
    if accentBar then
        accentBar:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)
    end
    if frame and frame:IsShown() and currentBoss then
        renderLayout()
    end
end)
