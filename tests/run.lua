-- Tests for Nudge, using a pretend WoW client. From the repo folder, run:
--   luajit tests/run.lua

local now, lockdown, frames, ticker, output, sounds
local popup, done, events, slash

local METHODS = {
    "SetSize", "SetPoint", "SetFrameStrata", "SetAllPoints", "SetColorTexture",
    "SetWidth", "RegisterEvent", "UnregisterEvent",
}

local function object()
    local o = { shown = true, scripts = {}, texts = {} }
    function o:Show() self.shown = true end
    function o:Hide() self.shown = false end
    function o:SetScript(name, fn) self.scripts[name] = fn end
    function o:SetText(text) self.text = text end
    function o:CreateTexture() return object() end
    function o:CreateFontString()
        local t = object()
        table.insert(self.texts, t)
        return t
    end
    for _, name in ipairs(METHODS) do o[name] = function() end end
    return o
end

function CreateFrame()
    local f = object()
    table.insert(frames, f)
    return f
end
function GetTime() return now end
function InCombatLockdown() return lockdown end
function PlaySound() sounds = sounds + 1 end

local realPrint = print
local function fire(event, arg) events.scripts.OnEvent(events, event, arg) end
local function run(seconds)
    for _ = 1, seconds do now = now + 1; ticker() end
end

-- Loads a fresh copy of the addon, as at login or /reload.
local function login(saved)
    now, lockdown, frames, ticker, output, sounds = 1000, lockdown or false, {}, nil, {}, 0
    SlashCmdList, NudgeDB = {}, saved
    C_Timer = { NewTicker = function(_, fn) ticker = fn end }
    print = function(text) table.insert(output, text) end
    assert(loadfile("Nudge/Nudge.lua"))("Nudge", {})
    popup, done, events = frames[1], frames[2], frames[3]
    slash = SlashCmdList.NUDGE
    fire("ADDON_LOADED", "SomeOtherAddon")
    assert(ticker == nil, "started for another addon")
    fire("ADDON_LOADED", "Nudge")
end

local function fight() fire("PLAYER_REGEN_DISABLED"); lockdown = true end
local function win() lockdown = false; fire("PLAYER_REGEN_ENABLED") end
local function shown(expected, what)
    if popup.shown ~= expected then error(what .. ": popup shown = " .. tostring(popup.shown), 2) end
end

local passed, failed = 0, 0
local function test(name, body)
    lockdown = false
    login()
    local ok, err = pcall(body)
    if ok then passed = passed + 1 else failed = failed + 1 end
    realPrint((ok and "ok    " or "FAIL  ") .. name .. (ok and "" or "\n      " .. tostring(err)))
end

test("shows after 25 minutes, for 25 seconds, then again 25 minutes later", function()
    run(1499) shown(false, "one second early")
    run(1) shown(true, "on time")
    run(24) shown(true, "last second")
    run(1) shown(false, "finished")
    run(1499) shown(false, "second one, early")
    run(1) shown(true, "second one")
end)

test("shows the reminder text and a Done button", function()
    local all = {}
    for _, t in ipairs(popup.texts) do table.insert(all, t.text or "") end
    all = table.concat(all, "|")
    assert(all:find("Time to move", 1, true), all)
    assert(all:find("Turn your head, roll your shoulders, change posture!", 1, true), all)
    assert(done.text == "Done", done.text)
end)

test("Done closes it and starts a full interval", function()
    run(1503)
    done.scripts.OnClick() shown(false, "after Done")
    run(1499) shown(false, "early")
    run(1) shown(true, "next")
end)

test("waits for combat to end, plus 5 seconds", function()
    fight()
    for _ = 1, 3000 do run(1) shown(false, "in combat") end
    win()
    run(4) shown(false, "just after combat")
    run(1) shown(true, "after the delay")
end)

test("hides when combat starts and comes back afterwards", function()
    run(1500) shown(true, "before")
    fight() shown(false, "in combat")
    run(60) shown(false, "still in combat")
    win() run(5) shown(true, "afterwards")
end)

test("stays hidden if a tick lands before the game's combat check updates", function()
    run(1500)
    fire("PLAYER_REGEN_DISABLED") -- lockdown is still false here
    run(1) shown(false, "start of combat")
end)

test("a reload during combat does not show it mid-fight", function()
    lockdown = true
    login()
    run(1600) shown(false, "in combat")
    win() run(5) shown(true, "afterwards")
end)

test("pause, then a full interval", function()
    run(1500)
    slash("pause 30") shown(false, "after pausing")
    run(1800 + 1499) shown(false, "early")
    run(1) shown(true, "after the pause")
end)

test("pause without a number is 60 minutes, and resume ends it", function()
    slash("pause")
    assert(output[#output]:find("60 min"), output[#output])
    run(1700) shown(false, "paused")
    slash("resume")
    run(1499) shown(false, "early")
    run(1) shown(true, "after resuming")
end)

test("every changes the interval and is remembered", function()
    slash("every 10")
    assert(NudgeDB.minutes == 10)
    login(NudgeDB)
    run(599) shown(false, "early")
    run(1) shown(true, "on time")
end)

test("every ignores values that make no sense", function()
    for _, bad in ipairs({ "every", "every 0", "every -5", "every 999", "every soon" }) do slash(bad) end
    assert(NudgeDB.minutes == 25)
end)

test("now shows it, but not in combat, and does not restart one", function()
    slash("  NOW ") shown(true, "now")
    run(10) slash("now")
    run(15) shown(false, "countdown was not restarted")
    fight() slash("now") shown(false, "in combat")
end)

test("sound can be turned off", function()
    slash("now")
    assert(sounds == 1)
    done.scripts.OnClick()
    slash("sound") slash("now")
    assert(sounds == 1 and NudgeDB.sound == false)
end)

test("status works while running and paused", function()
    slash("")
    assert(output[1]:find("next reminder in 25 min"), output[1])
    slash("pause 10") slash("")
    assert(output[4]:find("paused for another 10 min"), output[4])
end)

realPrint(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
