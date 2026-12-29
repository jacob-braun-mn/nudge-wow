-- Nudge: a small break reminder for WoW Forever.
--
-- /nudge                  show status and commands
-- /nudge now              show a reminder now
-- /nudge every <minutes>  change the interval (saved)
-- /nudge pause <minutes>  pause (default 60)
-- /nudge resume           resume and restart the countdown
-- /nudge sound            turn the sound on or off (saved)
--
-- The minimap icon shows the minutes left. The interval can also be set under
-- Options > AddOns > Nudge.

local ADDON_NAME = ...

local BREAK_SECONDS = 25
local AFTER_COMBAT_DELAY = 5 -- seconds to wait after combat, for looting etc.
local MIN_MINUTES, MAX_MINUTES = 1, 240
local DEFAULTS = {
    minutes = 25,
    sound = true,
    minimapAngle = 200, -- degrees counterclockwise from the right-hand side
}
local MESSAGE = "Turn your head, roll your shoulders, change posture!"

local db
local nextBreak, pausedUntil, breakEnds
local quietUntil = 0
local inCombat = false

local function say(text)
    print("|cff66ccffNudge:|r " .. text)
end

local function scheduleNext()
    nextBreak = GetTime() + db.minutes * 60
end

-- Used by both /nudge every and the settings pane. Returns false if the number
-- isn't usable. Setting the same number again leaves the countdown alone.
local function setMinutes(number)
    number = number and math.floor(number + 0.5)
    if not number or number < MIN_MINUTES or number > MAX_MINUTES then return false end
    if number ~= db.minutes then
        db.minutes = number
        scheduleNext()
    end
    return true
end

-- Popup ---------------------------------------------------------------------

local popup = CreateFrame("Frame", nil, UIParent)
popup:SetSize(360, 150)
popup:SetPoint("TOP", UIParent, "TOP", 0, -160)
popup:SetFrameStrata("HIGH")
popup:Hide()

local background = popup:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0, 0, 0, 0.8)

local title = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
title:SetPoint("TOP", 0, -12)
title:SetText("Time to move")

local message = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
message:SetPoint("TOP", 0, -36)
message:SetWidth(330)
message:SetText(MESSAGE)

local countdown = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
countdown:SetPoint("BOTTOM", 0, 44)

local function endBreak()
    breakEnds = nil
    popup:Hide()
    scheduleNext()
end

local done = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
done:SetSize(90, 22)
done:SetPoint("BOTTOM", 0, 12)
done:SetText("Done")
done:SetScript("OnClick", endBreak)

local function startBreak()
    if breakEnds then return end
    countdown:SetText(BREAK_SECONDS .. "s")
    breakEnds = GetTime() + BREAK_SECONDS
    popup:Show()
    if db.sound then
        PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175)
    end
end

-- Minimap icon --------------------------------------------------------------

local openSettings -- defined with the settings pane

local icon = CreateFrame("Button", "NudgeMinimapButton", Minimap)
icon:SetSize(31, 31)
icon:SetFrameStrata("MEDIUM")
icon:SetFrameLevel(8)
icon:RegisterForClicks("LeftButtonUp")
icon:RegisterForDrag("LeftButton")
icon:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local iconBackground = icon:CreateTexture(nil, "BACKGROUND")
iconBackground:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
iconBackground:SetSize(24, 24)
iconBackground:SetPoint("CENTER")

local iconBorder = icon:CreateTexture(nil, "OVERLAY")
iconBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
iconBorder:SetSize(50, 50)
iconBorder:SetPoint("TOPLEFT")

local iconText = icon:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
iconText:SetPoint("CENTER")

local function placeIcon()
    local angle = math.rad(db.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 5
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function followCursor()
    local scale = Minimap:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    db.minimapAngle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
    placeIcon()
end

local function clock(seconds)
    seconds = math.max(0, math.ceil(seconds))
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function showTooltip()
    GameTooltip:SetOwner(icon, "ANCHOR_LEFT")
    GameTooltip:SetText("Nudge")
    if breakEnds then
        GameTooltip:AddLine("Time to move!", 1, 1, 1)
    elseif pausedUntil then
        GameTooltip:AddLine("Paused for another " .. clock(pausedUntil - GetTime()), 1, 1, 1)
    elseif nextBreak <= GetTime() then
        GameTooltip:AddLine("Next nudge after combat", 1, 1, 1)
    else
        GameTooltip:AddLine("Next nudge in " .. clock(nextBreak - GetTime()), 1, 1, 1)
    end
    GameTooltip:AddLine("Click for settings. Drag to move.")
    GameTooltip:Show()
end

-- White minutes until the next nudge, gray minutes left in a pause, or "!" when
-- a nudge is showing or waiting for combat to end.
local function updateIcon()
    local left = math.ceil(((pausedUntil or nextBreak) - GetTime()) / 60)
    if breakEnds or left <= 0 then
        iconText:SetText("!")
    else
        iconText:SetText(left)
    end
    if pausedUntil and not breakEnds then
        iconText:SetTextColor(0.5, 0.5, 0.5)
    else
        iconText:SetTextColor(1, 1, 1)
    end
    if GameTooltip:IsOwned(icon) then showTooltip() end
end

icon:SetScript("OnEnter", showTooltip)
icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
icon:SetScript("OnClick", function() openSettings() end)
icon:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", followCursor) end)
icon:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

-- Settings pane: Options > AddOns > Nudge ------------------------------------

local function createSettings()
    local pane = CreateFrame("Frame")
    pane:Hide()

    local heading = pane:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 16, -16)
    heading:SetText("Nudge")

    local label = pane:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -24)
    label:SetText("Minutes between nudges")

    local box = CreateFrame("EditBox", nil, pane, "InputBoxTemplate")
    box:SetSize(50, 20)
    box:SetPoint("LEFT", label, "RIGHT", 16, 0)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)

    local hint = pane:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -12)
    hint:SetText(("From %d to %d. The default is %d. Press Enter to save.")
        :format(MIN_MINUTES, MAX_MINUTES, DEFAULTS.minutes))

    local function refresh()
        box:SetText(tostring(db.minutes))
        box:SetCursorPosition(0)
    end
    local function save()
        setMinutes(tonumber(box:GetText()))
        refresh() -- puts the old number back if the new one wasn't usable
        updateIcon()
    end

    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        refresh()
        self:ClearFocus()
    end)
    box:HookScript("OnEditFocusLost", save)
    pane:SetScript("OnShow", refresh)

    -- The Options window calls these.
    pane.OnCommit = save
    pane.OnRefresh = refresh
    pane.OnDefault = function()
        setMinutes(DEFAULTS.minutes)
        refresh()
        updateIcon()
    end

    refresh()
    local category = Settings.RegisterCanvasLayoutCategory(pane, "Nudge")
    Settings.RegisterAddOnCategory(category)

    openSettings = function()
        if inCombat then
            say("settings can't be opened during combat.")
        else
            Settings.OpenToCategory(category:GetID())
        end
    end
end

-- Timing --------------------------------------------------------------------

local function advance()
    local now = GetTime()
    if breakEnds then
        local left = math.ceil(breakEnds - now)
        if left <= 0 then
            endBreak()
        else
            countdown:SetText(left .. "s")
        end
        return
    end
    if pausedUntil then
        if now < pausedUntil then return end
        pausedUntil = nil
        scheduleNext()
    end
    if now >= nextBreak and now >= quietUntil and not inCombat then
        startBreak()
    end
end

local function tick()
    advance()
    updateIcon()
end

-- Commands ------------------------------------------------------------------

SLASH_NUDGE1 = "/nudge"
SlashCmdList.NUDGE = function(input)
    if not db then return end
    local command, value = input:lower():match("^%s*(%S*)%s*(%S*)")
    local number = tonumber(value)

    if command == "now" then
        if inCombat then
            say("not during combat.")
        else
            startBreak()
        end
    elseif command == "every" then
        if setMinutes(number) then
            say("reminding you every " .. db.minutes .. " min.")
        else
            say(("use a number from %d to %d, like /nudge every 25"):format(MIN_MINUTES, MAX_MINUTES))
        end
    elseif command == "pause" then
        local minutes = number and number > 0 and number or 60
        breakEnds = nil
        popup:Hide()
        pausedUntil = GetTime() + minutes * 60
        say("paused for " .. minutes .. " min.")
    elseif command == "resume" then
        pausedUntil = nil
        scheduleNext()
        say("running. Next reminder in " .. db.minutes .. " min.")
    elseif command == "sound" then
        db.sound = not db.sound
        say("sound " .. (db.sound and "on." or "off."))
    else
        local target = pausedUntil or nextBreak
        local left = math.max(0, math.ceil((target - GetTime()) / 60))
        say((pausedUntil and "paused for another " or "next reminder in ") .. left .. " min.")
        say("commands: now, every <min>, pause <min>, resume, sound")
    end
    updateIcon()
end

-- Events --------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON_NAME then return end
        self:UnregisterEvent("ADDON_LOADED")
        NudgeDB = NudgeDB or {}
        db = NudgeDB
        for key, default in pairs(DEFAULTS) do
            if db[key] == nil then db[key] = default end
        end
        inCombat = InCombatLockdown() -- true if you /reload mid-fight
        scheduleNext()
        placeIcon()
        createSettings()
        updateIcon()
        C_Timer.NewTicker(1, tick)
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        -- Hide the popup and bring it back afterwards.
        if breakEnds then
            breakEnds = nil
            popup:Hide()
            nextBreak = GetTime()
        end
    else
        inCombat = false
        quietUntil = GetTime() + AFTER_COMBAT_DELAY
    end
end)
