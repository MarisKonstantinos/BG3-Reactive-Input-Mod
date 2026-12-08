-- CLIENT SIDE --

--#region Config
local KEY = "SPACE"
local BAR_W, BAR_H = 600, 36
local GREEN  = {0.18, 0.66, 0.45, 1}
local YELLOW = {0.89, 0.70, 0.25, 1}
local TRACK  = {0.10, 0.14, 0.12, 1}
local WHITE  = {1, 1, 1, 1}
local DEFAULT_DURATION_MS = 3000
local PER_MS = 1   -- CALIBRATE: Ext.Timer.MonotonicTime() units per millisecond

local HOLD_MS = 400        -- how long the result stays visible
local holdToken = 0        -- stops an old timer from closing a newer bar

-- All values are fractions of the bar width, measured from the left
--local CENTER   = 0.35   -- where the middle of the green zone sits
local GREEN_W  = 0.08   -- width of the green zone (the hard one)
local YELLOW_W = 0.10   -- width of yellow zone

local MIN_X = 0.18   -- limits the left side
local MAX_X = 0.80   -- limits the right side

local ZONES, BASE = {}, {}   -- rebuilt by LayoutZones each time the bar opens
--#endregion

--#region Channels and state
local DodgeWindowChannel = Ext.Net.CreateChannel(ModuleUUID, "DodgeWindow")
local ButtonChannel = Ext.Net.CreateChannel(ModuleUUID, "Input channel")
local windowOpen = false
local startedAt = 0
local durationMs = DEFAULT_DURATION_MS
--#endregion

--#region UI (window and the zone row with the moving line)
local LINE_FRAC = 4 / BAR_W   -- the line's width as a fraction of the bar
local EPS = 1 / BAR_W         -- ignore pieces thinner than 1 pixel

local win = Ext.IMGUI.NewWindow("Dodge")
win.NoDecoration = true
win.NoInputs = true
win.NoFocusOnAppearing = true
win:SetSize({BAR_W + 24, BAR_H + 56})
win:SetBgAlpha(0.4)
win:SetStyle("ItemSpacing", 0, 0)
win.Open = false

local function Segment(index, width, color)
    local b = win:AddButton("##z" .. index)
    b.Size = {BAR_W * width, BAR_H}
    b.SameLine = index > 1
    b:SetStyle("ItemSpacing", 0, 0)
    b:SetColor("Button", color)
    b:SetColor("ButtonHovered", color)
    b:SetColor("ButtonActive", color)
end

-- The zones plus the empty stretches between them, as {from, to, color}
--local BASE = {}
local function LayoutZones(center)
    ZONES = {
        { from = center - GREEN_W / 2, to = center + GREEN_W / 2,
          tier = "perfect", color = GREEN },
        { from = center + GREEN_W / 2, to = center + GREEN_W / 2 + YELLOW_W,
          tier = "good", color = YELLOW },
    }
    BASE = {}
    local c = 0
    for _, z in ipairs(ZONES) do
        if z.from > c then BASE[#BASE + 1] = {c, z.from, TRACK} end
        BASE[#BASE + 1] = {z.from, z.to, z.color}
        c = z.to
    end
    if c < 1 then BASE[#BASE + 1] = {c, 1, TRACK} end
end

--math.randomseed(math.floor(Ext.Timer.MonotonicTime()))   -- otherwise every game launch repeats the same sequence

local function RandomizeZones()
    local lo = MIN_X + GREEN_W / 2
    local hi = MAX_X - GREEN_W / 2 - YELLOW_W
    LayoutZones(lo + math.random() * (hi - lo))
end

RandomizeZones()   -- must run before SetLine(1) below

-- Rebuilds the row with the line cut into it at position p (1.0 = right edge)
local function BuildRow(p)
    win:RemoveAllChildren()
    local lineFrom = math.max(0, p - LINE_FRAC / 2)
    local lineTo = math.min(1, p + LINE_FRAC / 2)
    local pieces = {{lineFrom, lineTo, WHITE}}
    for _, s in ipairs(BASE) do
        local leftEnd = math.min(s[2], lineFrom)
        if leftEnd - s[1] > EPS then pieces[#pieces + 1] = {s[1], leftEnd, s[3]} end
        local rightStart = math.max(s[1], lineTo)
        if s[2] - rightStart > EPS then pieces[#pieces + 1] = {rightStart, s[2], s[3]} end
    end
    table.sort(pieces, function(a, b) return a[1] < b[1] end)
    for i, piece in ipairs(pieces) do
        Segment(i, piece[2] - piece[1], piece[3])
    end

    -- label under the bar
    win:AddDummy(0, 6)
    win:AddDummy(BAR_W / 2 - 24, 0)
    local label = win:AddText("[ SPACE ]")
    label.SameLine = true

end

local function SetLine(p) BuildRow(p) end
SetLine(1)

local function PlaceWindow()
    local vp = Ext.IMGUI.GetViewportSize()
    win:SetPos({(vp[1] - (BAR_W + 24)) / 2, vp[2] * 0.62}, "Always")
end
--#endregion

--#region Timing helpers
-- Position of the line from the left: 1.0 at the start, 0.0 at the end
local function LinePosition()
    local elapsed = (Ext.Timer.MonotonicTime() - startedAt) / PER_MS
    return math.max(0, 1 - elapsed / durationMs)
end

local function TierAt(p)
    for _, z in ipairs(ZONES) do
        if p >= z.from and p < z.to then return z.tier end
    end
    return "miss"
end
--#endregion

--#region Handlers (register last)

local function CloseWithHold()
    windowOpen = false                      -- stops the Tick, so the line freezes
    local token = holdToken
    Ext.Timer.WaitForRealtime(HOLD_MS, function()
        if token == holdToken then win.Open = false end
    end)
end

local function OnWindowOpen(data)
    if data.open then
        holdToken = holdToken + 1
        windowOpen = true
        startedAt = Ext.Timer.MonotonicTime()
        durationMs = data.duration or DEFAULT_DURATION_MS
        RandomizeZones()        -- new layout for every attack
        SetLine(1)
        PlaceWindow()
        win.Open = true
    else
        if windowOpen then CloseWithHold() end
    end
end

DodgeWindowChannel:SetHandler(OnWindowOpen)

Ext.Events.Tick:Subscribe(function()
    if windowOpen then SetLine(LinePosition()) end
end)

Ext.Events.KeyInput:Subscribe(function(e)
    if not windowOpen then return end
    if e.Event == "KeyDown" and e.Key == KEY and not e.Repeat then
        local tier = TierAt(LinePosition())   -- judge the press first
        _P("Dodge key pressed, tier: " .. tier)
        local p = LinePosition()
        SetLine(p)                        -- draw the line exactly where you pressed
        local tier = TierAt(p)
        CloseWithHold()
        ButtonChannel:SendToServer({tier = tier})
    end
end)
--#endregion