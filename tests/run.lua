-- Tests for Nudge, using a pretend WoW client. From the repo folder, run:
--   luajit tests/run.lua

local now, lockdown, frames, ticker, output, sounds
local popup, done, events, slash
local icon, box, pane, category, opened, tooltip, cursorX, cursorY

local METHODS = {
    "SetSize", "SetPoint", "SetFrameStrata", "SetAllPoints", "SetColorTexture",
    "SetWidth", "RegisterEvent", "UnregisterEvent", "SetFrameLevel", "RegisterForClicks",
    "RegisterForDrag", "SetHighlightTexture", "SetTexture", "ClearAllPoints", "SetAutoFocus",
    "SetNumeric", "SetMaxLetters", "SetCursorPosition",
}

local function object()
    local o = { shown = true, scripts = {}, texts = {} }
    function o:Show() self.shown = true end
    function o:Hide() self.shown = false end
    function o:SetScript(name, fn) self.scripts[name] = fn end
    function o:SetText(text) self.text = tostring(text) end
    function o:GetText() return self.text end
    function o:SetTextColor(r) self.red = r end
    function o:HookScript(name, fn) assert(not self.scripts[name]); self.scripts[name] = fn end
    function o:ClearFocus() if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end
    function o:CreateTexture() return object() end
    function o:CreateFontString()
        local t = object()
        table.insert(self.texts, t)
        return t
    end
    for _, name in ipairs(METHODS) do o[name] = function() end end
    function o:SetPoint(...) self.point = { ... } end
    return o
end

function CreateFrame(kind, name)
    local f = object()
    f.kind, f.name = kind, name
    table.insert(frames, f)
    return f
end
Minimap = {
    GetWidth = function() return 200 end,
    GetCenter = function() return 500, 400 end,
    GetEffectiveScale = function() return 0.5 end,
}
function GetCursorPosition() return cursorX, cursorY end
GameTooltip = {
    SetOwner = function(_, owner) tooltip = { owner = owner, lines = {} } end,
    SetText = function(_, text) table.insert(tooltip.lines, text) end,
    AddLine = function(_, text) table.insert(tooltip.lines, text) end,
    IsOwned = function(_, owner) return tooltip ~= nil and tooltip.owner == owner end,
    Show = function() end,
    Hide = function() tooltip = nil end,
}
Settings = {
    RegisterCanvasLayoutCategory = function(frame, name)
        pane = frame
        category = { name = name, GetID = function() return 42 end }
        return category
    end,
    RegisterAddOnCategory = function(c) c.registered = true end,
    OpenToCategory = function(id) opened = id end,
}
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
    opened, tooltip, pane, category = nil, nil, nil, nil
    popup, done = frames[1], frames[2]
    for _, f in ipairs(frames) do
        if f.name == "NudgeMinimapButton" then icon = f end
    end
    events = frames[#frames]
    slash = SlashCmdList.NUDGE
    fire("ADDON_LOADED", "SomeOtherAddon")
    assert(ticker == nil, "started for another addon")
    fire("ADDON_LOADED", "Nudge")
    for _, f in ipairs(frames) do
        if f.kind == "EditBox" then box = f end
    end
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

local function iconText() return icon.texts[1].text end
local function enter(text)
    box:SetText(text)
    box.scripts.OnEnterPressed(box)
end

test("minimap icon counts down the minutes", function()
    assert(iconText() == "25", iconText())
    run(60) assert(iconText() == "24", iconText())
    run(1439) assert(iconText() == "1", iconText())
    run(1) assert(iconText() == "!", iconText())
    run(25) assert(iconText() == "25", iconText())
end)

test("minimap icon is gray with the minutes left while paused", function()
    slash("pause 30")
    assert(iconText() == "30" and icon.texts[1].red == 0.5)
    run(60) assert(iconText() == "29", iconText())
    slash("resume")
    assert(iconText() == "25" and icon.texts[1].red == 1)
end)

test("minimap icon shows ! while a nudge waits for combat to end", function()
    fight() run(1600)
    assert(iconText() == "!", iconText())
    icon.scripts.OnEnter()
    assert(tooltip.lines[2] == "Next nudge after combat", tooltip.lines[2])
end)

test("minimap tooltip shows the exact time and keeps counting", function()
    run(30) icon.scripts.OnEnter()
    assert(tooltip.lines[2] == "Next nudge in 24:30", tooltip.lines[2])
    run(1) assert(tooltip.lines[2] == "Next nudge in 24:29", tooltip.lines[2])
    icon.scripts.OnLeave() run(1)
    assert(tooltip == nil, "tooltip came back")
end)

test("minimap icon can be dragged, and the spot is remembered", function()
    icon.scripts.OnDragStart(icon)
    cursorX, cursorY = 500 * 0.5, (400 + 300) * 0.5 -- straight above the center
    icon.scripts.OnUpdate(icon)
    icon.scripts.OnDragStop(icon)
    assert(icon.scripts.OnUpdate == nil, "still following the cursor")
    assert(math.abs(NudgeDB.minimapAngle - 90) < 0.001, NudgeDB.minimapAngle)
    login(NudgeDB)
    assert(math.abs(icon.point[4]) < 0.001 and math.abs(icon.point[5] - 105) < 0.001, "position")
end)

test("clicking the icon opens the settings, but not in combat", function()
    fight() icon.scripts.OnClick()
    assert(opened == nil, "opened in combat")
    win() icon.scripts.OnClick()
    assert(opened == 42, "did not open")
end)

test("settings pane is under AddOns and starts at 25", function()
    assert(category.name == "Nudge" and category.registered)
    assert(box.text == "25", box.text)
end)

test("settings pane changes the interval and is remembered", function()
    enter("10")
    assert(NudgeDB.minutes == 10 and iconText() == "10")
    login(NudgeDB)
    assert(box.text == "10", box.text)
    run(599) shown(false, "early")
    run(1) shown(true, "on time")
end)

test("settings pane puts the old number back if the new one is not usable", function()
    for _, bad in ipairs({ "", "0", "241", "999" }) do
        enter(bad)
        assert(NudgeDB.minutes == 25 and box.text == "25", bad)
    end
end)

test("settings pane: Escape cancels, and Defaults goes back to 25", function()
    box:SetText("40")
    box.scripts.OnEscapePressed(box)
    assert(NudgeDB.minutes == 25 and box.text == "25", "Escape saved it")
    enter("40") assert(NudgeDB.minutes == 40)
    pane.OnDefault()
    assert(NudgeDB.minutes == 25 and box.text == "25", "Defaults")
end)

test("opening the settings without a change keeps the countdown", function()
    run(600)
    pane.scripts.OnShow() box:ClearFocus() pane.OnCommit()
    run(899) shown(false, "early")
    run(1) shown(true, "on time")
end)

test("settings pane shows a change made with /nudge every", function()
    slash("every 15") pane.scripts.OnShow()
    assert(box.text == "15", box.text)
end)

test("settings saved by version 1.0.0 still work", function()
    login({ minutes = 12, sound = false })
    assert(NudgeDB.minutes == 12 and NudgeDB.sound == false and NudgeDB.minimapAngle == 200)
end)

realPrint(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
