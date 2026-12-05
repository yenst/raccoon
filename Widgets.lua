local _, ns = ...

-- Reusable flat UI primitives built in the style of EllesmereUI: plain frames
-- with pixel-perfect 4-strip borders, neutral dark surfaces, slim draggable
-- scrollbar, async item-link click handling, and EllesmereUI Skinning API
-- delegation when loaded.
local Theme = ns.Theme
local W = {}
ns.W = W

W.FLAT = "Interface\\Buttons\\WHITE8X8"
W.TITLE_BAR_HEIGHT = 25

local ICON_CROP = 0.07
local CLOSE_ATLAS = "uitools-icon-close"
local SCROLL_TRACK_WIDTH = 6
local SCROLL_THUMB_WIDTH = 4
local SCROLL_MIN_THUMB = 18

local trackedFonts = setmetatable({}, { __mode = "k" })
local trackedAccents = {}

-- Helpers -------------------------------------------------------------------

local function hasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local function disablePixelSnap(tex)
    if tex.SetSnapToPixelGrid then
        tex:SetSnapToPixelGrid(false)
        tex:SetTexelSnappingBias(0)
    end
end

function W.PixelSize(frame)
    local _, ph = GetPhysicalScreenSize and GetPhysicalScreenSize()
    local perfect = (ph and ph > 0) and (768 / ph) or 1
    local es = (frame and frame.GetEffectiveScale and frame:GetEffectiveScale())
        or (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
        or 1
    if type(es) ~= "number" or es <= 0 then
        es = 1
    end
    return perfect / es
end

local function makeBorderStrip(parent, layer, sublevel, r, g, b, a)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetColorTexture(r, g, b, a)
    disablePixelSnap(tex)
    return tex
end

function W.Border(frame, color, layer, sublevel)
    local c = color or Theme.border
    local r, g, b, a = c[1], c[2], c[3], c[4] or 1
    layer = layer or "BORDER"
    sublevel = sublevel or 0

    local top = makeBorderStrip(frame, layer, sublevel, r, g, b, a)
    local bottom = makeBorderStrip(frame, layer, sublevel, r, g, b, a)
    local left = makeBorderStrip(frame, layer, sublevel, r, g, b, a)
    local right = makeBorderStrip(frame, layer, sublevel, r, g, b, a)

    local lastPx
    local function snap()
        local px = W.PixelSize(frame)
        if px == lastPx then
            return
        end
        lastPx = px
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        top:SetHeight(px)

        bottom:ClearAllPoints()
        bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        bottom:SetHeight(px)

        left:ClearAllPoints()
        left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -px)
        left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, px)
        left:SetWidth(px)

        right:ClearAllPoints()
        right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -px)
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, px)
        right:SetWidth(px)
    end

    snap()
    if frame.HookScript then
        frame:HookScript("OnShow", snap)
        frame:HookScript("OnSizeChanged", snap)
    end

    local border = { top = top, bottom = bottom, left = left, right = right }
    function border:SetColor(nr, ng, nb, na)
        if type(nr) == "table" then
            nr, ng, nb, na = nr[1], nr[2], nr[3], nr[4]
        end
        na = na or 1
        top:SetColorTexture(nr, ng, nb, na)
        bottom:SetColorTexture(nr, ng, nb, na)
        left:SetColorTexture(nr, ng, nb, na)
        right:SetColorTexture(nr, ng, nb, na)
    end
    function border:SetShown(shown)
        top:SetShown(shown)
        bottom:SetShown(shown)
        left:SetShown(shown)
        right:SetShown(shown)
    end
    return border
end

local function setBorderColor(target, r, g, b, a)
    if type(r) == "table" then
        r, g, b, a = r[1], r[2], r[3], r[4]
    end
    a = a or 1
    if target.border and target.border.SetColor then
        target.border:SetColor(r, g, b, a)
        return
    end
    local eui = _G.EllesmereUI
    local pp = eui and (eui.PanelPP or eui.PP)
    if pp and pp.SetBorderColor then
        pp.SetBorderColor(target, r, g, b, a)
    end
end

local function makeSolid(parent, layer, color, sublevel)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    tex:SetAllPoints()
    return tex
end

local function makeCloseGlyph(parent, size, restAlpha)
    if hasAtlas(CLOSE_ATLAS) then
        local glyph = parent:CreateTexture(nil, "OVERLAY")
        glyph:SetAtlas(CLOSE_ATLAS, false)
        glyph:SetSize(size, size)
        glyph:SetPoint("CENTER")
        glyph:SetVertexColor(1, 1, 1, restAlpha)
        return glyph, true
    end
    local label = W.Text(parent, size, Theme.muted, "CENTER")
    label:SetPoint("CENTER")
    label:SetText("x")
    return label, false
end

local function applyTextFont(fs, size, explicitFlags)
    local flags = explicitFlags ~= nil and explicitFlags or (Theme.fontFlags or "")
    local useShadow = flags == "" and Theme.fontShadow ~= false
    local eui = _G.EllesmereUI
    if eui and type(eui.PrimeFontShadow) == "function" then
        pcall(eui.PrimeFontShadow, fs, useShadow)
    end
    fs:SetFont(Theme.font, size, flags)
    if not fs:GetFont() then
        fs:SetFont(STANDARD_TEXT_FONT, size, flags)
    end
    if fs.SetShadowOffset then
        if useShadow then
            fs:SetShadowOffset(1, -1)
            if fs.SetShadowColor then
                fs:SetShadowColor(0, 0, 0, 0.85)
            end
        else
            fs:SetShadowOffset(0, 0)
        end
    end
end

Theme.OnChange(function()
    for fs, info in pairs(trackedFonts) do
        applyTextFont(fs, info.size, info.flags)
    end
    for i = 1, #trackedAccents do
        pcall(trackedAccents[i])
    end
end)

-- Typography, lines & panels ------------------------------------------------

function W.SetFont(fontString, size, flags)
    trackedFonts[fontString] = { size = size, flags = flags }
    applyTextFont(fontString, size, flags)
end

function W.Text(parent, size, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    W.SetFont(fs, size or 12)
    fs:SetTextColor(unpack(color or Theme.text))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

function W.Line(parent, color)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(unpack(color or Theme.hairline))
    line:SetHeight(W.PixelSize(parent))
    disablePixelSnap(line)
    return line
end

local PANEL_STYLES = {
    inset = { bg = "inset", border = "border", eui = { inset = true } },
    raised = { bg = "bgRaised", border = "border", eui = {} },
    input = { bg = "input", border = "border" },
}

function W.Panel(parent, styleOrBg, borderColor)
    local frame = CreateFrame("Frame", nil, parent)
    local bgFrame = CreateFrame("Frame", nil, frame)
    bgFrame:SetAllPoints()
    if frame.GetFrameLevel and bgFrame.SetFrameLevel then
        bgFrame:SetFrameLevel(frame:GetFrameLevel() or 0)
    end
    frame.bgFrame = bgFrame

    local spec = type(styleOrBg) == "string" and PANEL_STYLES[styleOrBg] or nil
    local S = Theme.skin
    if S and spec and spec.eui and not borderColor then
        S.Panel(bgFrame, spec.eui)
    else
        local fill = (spec and Theme[spec.bg])
            or (type(styleOrBg) == "table" and styleOrBg)
            or Theme.bgRaised
        local edge = borderColor or (spec and Theme[spec.border]) or Theme.border
        bgFrame.bg = makeSolid(bgFrame, "BACKGROUND", fill, -6)
        bgFrame.border = W.Border(bgFrame, edge, "BORDER", -7)
    end

    function frame:SetBorderColor(r, g, b, a)
        setBorderColor(bgFrame, r, g, b, a)
    end
    return frame
end

function W.IconTile(parent, size)
    local tile = W.Panel(parent, "input")
    tile:SetSize(size, size)
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetPoint("TOPLEFT", 1, -1)
    tile.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    tile.icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
    function tile:SetQuality(quality)
        local r, g, b = Theme.QualityBorderColor(quality)
        if r then
            self:SetBorderColor(r, g, b, 1)
        else
            self:SetBorderColor(Theme.border)
        end
    end
    return tile
end

function W.Button(parent, label, width, height, onClick)
    local button = CreateFrame("Button", nil, parent)
    button.hover = false
    button:SetSize(width, height or 24)
    button:RegisterForClicks("LeftButtonUp")

    local S = Theme.skin
    if S and S.Button then
        S.Button(button)
        button._euiSkinned = true
    else
        button.bg = makeSolid(button, "BACKGROUND", Theme.bgRaised)
        button.border = W.Border(button, Theme.borderControl, "BORDER")
        button.hoverTex = makeSolid(button, "HIGHLIGHT", Theme.hoverWash)
    end

    button.text = W.Text(button, 12, Theme.text, "CENTER")
    button.text:SetPoint("CENTER")
    button.text:SetText(label)

    button:HookScript("OnEnter", function(self)
        self.hover = true
        if not self._euiSkinned and self.border then
            self.border:SetColor(Theme.muted)
        end
    end)
    button:HookScript("OnLeave", function(self)
        self.hover = false
        if not self._euiSkinned and self.border then
            self.border:SetColor(Theme.borderControl)
        end
    end)
    button:SetScript("OnClick", onClick)
    return button
end

function W.Toggle(parent, label, get, set)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(24)
    button:RegisterForClicks("LeftButtonUp")

    local box = CreateFrame("Frame", nil, button)
    box:SetSize(14, 14)
    box:SetPoint("LEFT")
    makeSolid(box, "BACKGROUND", Theme.input)
    local border = W.Border(box, Theme.borderControl, "BORDER")
    local wash = makeSolid(box, "ARTWORK", { 1, 1, 1, 0.10 })
    wash:Hide()
    local check = box:CreateTexture(nil, "OVERLAY")
    check:SetPoint("TOPLEFT", 3, -3)
    check:SetPoint("BOTTOMRIGHT", -3, 3)

    local text = W.Text(button, 12, Theme.text, "LEFT")
    text:SetPoint("LEFT", box, "RIGHT", 8, 0)
    text:SetPoint("RIGHT", button, "RIGHT", 0, 0)
    text:SetText(label)

    function button:Update()
        check:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)
        check:SetShown(get() == true)
    end
    button:SetScript("OnClick", function(self)
        set(not (get() == true))
        self:Update()
    end)
    button:SetScript("OnEnter", function()
        wash:Show()
        border:SetColor(Theme.accent)
    end)
    button:SetScript("OnLeave", function()
        wash:Hide()
        border:SetColor(Theme.borderControl)
    end)
    trackedAccents[#trackedAccents + 1] = function()
        button:Update()
    end
    button:Update()
    return button
end

-- Window shell --------------------------------------------------------------

local function buildCloseButton(bar, frame)
    local close = CreateFrame("Button", nil, bar)
    close:SetSize(22, 22)
    close:SetPoint("RIGHT", -2, 0)
    if bar.GetFrameLevel and close.SetFrameLevel then
        close:SetFrameLevel((bar:GetFrameLevel() or 0) + 1)
    end
    local S = Theme.skin
    if S and S.CloseButton then
        S.CloseButton(close)
    else
        local glyph, isTex = makeCloseGlyph(close, 12, 0.72)
        close:SetScript("OnEnter", function()
            if isTex then
                glyph:SetVertexColor(1, 1, 1, 1)
            else
                glyph:SetTextColor(1, 1, 1, 1)
            end
        end)
        close:SetScript("OnLeave", function()
            if isTex then
                glyph:SetVertexColor(1, 1, 1, 0.72)
            else
                glyph:SetTextColor(unpack(Theme.muted))
            end
        end)
    end
    close:SetScript("OnClick", function() frame:Hide() end)
    return close
end

function W.Window(globalName, width, height, title)
    local frame = CreateFrame("Frame", globalName, UIParent)
    frame:SetSize(width, height)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:Hide()
    if UISpecialFrames then
        tinsert(UISpecialFrames, globalName)
    end

    local S = Theme.skin
    if S and S.Shell then
        S.Shell(frame)
    else
        makeSolid(frame, "BACKGROUND", Theme.bg, -8)
        local topStrip = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
        topStrip:SetColorTexture(unpack(Theme.barBg))
        topStrip:SetPoint("TOPLEFT")
        topStrip:SetPoint("TOPRIGHT")
        topStrip:SetHeight(W.TITLE_BAR_HEIGHT)
        frame.border = W.Border(frame, Theme.border, "OVERLAY", 6)
    end

    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(W.TITLE_BAR_HEIGHT)
    if frame.GetFrameLevel and bar.SetFrameLevel then
        bar:SetFrameLevel((frame:GetFrameLevel() or 0) + 10)
    end
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

    local topRule = W.Line(bar, Theme.hairline)
    topRule:SetPoint("BOTTOMLEFT")
    topRule:SetPoint("BOTTOMRIGHT")

    frame.title = W.Text(bar, 13)
    frame.title:SetPoint("LEFT", 10, 0)
    local function paintTitle()
        local suffix = title and (Theme.Hex(Theme.muted) .. "  ·  " .. title .. "|r") or ""
        frame.title:SetText(Theme.Hex(Theme.accent) .. ns.TITLE .. "|r" .. suffix)
    end
    paintTitle()
    trackedAccents[#trackedAccents + 1] = paintTitle

    frame.close = buildCloseButton(bar, frame)
    return frame
end

-- Item link helpers (never inserts a bare "item:123" string into chat) ------

local function getItemLink(itemID)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    return itemID and getInfo and select(2, getInfo(itemID)) or nil
end

local function withItemLink(itemID, fn)
    local link = getItemLink(itemID)
    if link then
        fn(link)
    elseif Item and Item.CreateFromItemID then
        local item = Item:CreateFromItemID(itemID)
        item:ContinueOnItemLoad(function()
            local loaded = item:GetItemLink() or getItemLink(itemID)
            if loaded then
                fn(loaded)
            end
        end)
    end
end

local function insertChatLink(link)
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        return ChatFrameUtil.InsertLink(link)
    elseif ChatEdit_InsertLink then
        return ChatEdit_InsertLink(link)
    end
end

-- Shift-click links the item in chat; Ctrl-click previews in Dressing Room.
function W.ModifiedItemClick(itemID)
    if not (itemID and IsModifiedClick) then
        return
    end
    if IsModifiedClick("CHATLINK") then
        withItemLink(itemID, insertChatLink)
    elseif IsModifiedClick("DRESSUP") and DressUpItemLink then
        withItemLink(itemID, DressUpItemLink)
    end
end

-- Slim trackless scrollbar matching EllesmereUI's 4px translucent thumb.
function W.ScrollBar(parent, onScroll)
    local track = CreateFrame("Frame", nil, parent)
    track:SetWidth(SCROLL_TRACK_WIDTH)
    track:EnableMouse(true)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(SCROLL_TRACK_WIDTH)
    thumb:SetPoint("TOP")
    local tex = thumb:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOP")
    tex:SetPoint("BOTTOM")
    tex:SetWidth(SCROLL_THUMB_WIDTH)

    local curOffset, curVisible, curTotal = 0, 1, 0
    local dragging, hover = false, false

    local function paint()
        if dragging then
            tex:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.85)
        elseif hover then
            tex:SetColorTexture(1, 1, 1, 0.55)
        else
            tex:SetColorTexture(1, 1, 1, 0.28)
        end
    end
    paint()

    local function setFromCursor()
        local maxOffset = math.max(0, curTotal - curVisible)
        local trackH = track:GetHeight() or 0
        local thumbH = thumb:GetHeight() or 0
        local range = trackH - thumbH
        if maxOffset == 0 or range <= 0 or not GetCursorPosition then
            return
        end
        local top = track:GetTop()
        local scale = track:GetEffectiveScale() or 1
        if not top or scale == 0 then
            return
        end
        local _, cy = GetCursorPosition()
        local y = top - (cy / scale) - thumbH / 2
        local frac = math.max(0, math.min(1, y / range))
        local nextOffset = math.floor(frac * maxOffset + 0.5)
        if nextOffset ~= curOffset then
            curOffset = nextOffset
            onScroll(nextOffset)
        end
    end

    thumb:SetScript("OnEnter", function() hover = true; paint() end)
    thumb:SetScript("OnLeave", function() hover = false; paint() end)
    thumb:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            dragging = true
            paint()
            track:SetScript("OnUpdate", setFromCursor)
        end
    end)
    thumb:SetScript("OnMouseUp", function()
        dragging = false
        track:SetScript("OnUpdate", nil)
        paint()
    end)
    track:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            setFromCursor()
        end
    end)

    function track:Update(offset, visible, total)
        curOffset, curVisible, curTotal = offset or 0, visible or 1, total or 0
        if curTotal <= curVisible then
            self:Hide()
            return
        end
        self:Show()
        local trackH = self:GetHeight() or 0
        if trackH <= 0 then
            return
        end
        local thumbH = math.max(SCROLL_MIN_THUMB, math.floor(trackH * (curVisible / curTotal) + 0.5))
        local maxOffset = curTotal - curVisible
        local travel = math.max(0, trackH - thumbH)
        local y = math.floor((math.max(0, math.min(curOffset, maxOffset)) / maxOffset) * travel + 0.5)
        thumb:SetHeight(thumbH)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", self, "TOP", 0, -y)
    end

    track:Hide()
    return track
end
