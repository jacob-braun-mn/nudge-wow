-- Nudge: a small break reminder for WoW Forever.
--
-- /nudge                  show status and commands
-- /nudge now              show a reminder now
-- /nudge every <minutes>  change the interval (saved)
-- /nudge pause <minutes>  pause (default 60)
-- /nudge resume           resume and restart the countdown
-- /nudge sound            turn the sound on or off (saved)

local ADDON_NAME = ...

local BREAK_SECONDS = 25
local AFTER_COMBAT_DELAY = 5 -- seconds to wait after combat, for looting etc.
local DEFAULTS = { minutes = 25, sound = true }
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

-- Timing --------------------------------------------------------------------

local function tick()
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
        if number and number >= 1 and number <= 240 then
            db.minutes = number
            scheduleNext()
            say("reminding you every " .. number .. " min.")
        else
            say("use a number from 1 to 240, like /nudge every 25")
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
