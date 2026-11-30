local _, ns = ...

-- Reusable flat UI primitives matching Marketplace, packRat, and Dancouncil:
-- skinned panels, typography helpers, slim draggable scrollbar, and async
-- item-link click handling.
local Theme = ns.Theme
local W = {}
ns.W = W

W.FLAT = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = W.FLAT, edgeFile = W.FLAT, edgeSize = 1 }

function W.Skin(frame, bg, border)
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(unpack(bg or Theme.bg))
    frame:SetBackdropBorderColor(unpack(border or Theme.border))
end

function W.Panel(parent, bg, border)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    W.Skin(frame, bg, border)
    return frame
end

function W.SetFont(fontString, size, flags)
    fontString:SetFont(Theme.font, size, flags or "")
    if not fontString:GetFont() then
        fontString:SetFont(STANDARD_TEXT_FONT, size, flags or "")
    end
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
    line:SetHeight(1)
    return line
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

-- Slim flat scrollbar with a draggable thumb; auto-hides when everything fits.
function W.ScrollBar(parent, onScroll)
    local track = CreateFrame("Frame", nil, parent)
    track:SetWidth(6)
    track:EnableMouse(true)
    local bg = track:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(Theme.hairline))

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(6)
    thumb:SetPoint("TOP")
    local tex = thumb:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()

    local curOffset, curVisible, curTotal = 0, 1, 0
    local dragging, hover = false, false

    local function paint()
        if dragging or hover then
            tex:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.9)
        else
            tex:SetColorTexture(Theme.muted[1], Theme.muted[2], Theme.muted[3], 0.65)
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
        local thumbH = math.max(18, math.floor(trackH * (curVisible / curTotal) + 0.5))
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
