-- =====================================================================
-- Vegas Faders  v1.0.1  (Ian Peterson, 2026-12-06)
--
-- Animated executor faders + colour-cycling appearances, driven straight
-- from Lua. Needs no patched fixtures, DMX remotes or per-colour macros, so
-- it works in any showfile.
--
--   Call Plugin "Vegas Faders"             running -> stop, else settings box
--   Call Plugin "Vegas Faders" "toggle"    start with saved settings / stop
--   Call Plugin "Vegas Faders" "start" | "stop" | "setup" | "settings"
--
-- Setup builds, in the DataPool you are in: N empty sequences "VEGAS 1..N",
-- N appearances "VEGAS 1..N", a page with them on executors 201.. and a
-- trigger macro "Vegas Faders Toggle" that toggles the effect. Settings live in global
-- variables VEGAS_* so they are saved with the show.
-- =====================================================================
local pluginName = select(1, ...)

local PREFIX = "[Vegas] "
local function log(msg) Printf("%s", PREFIX .. tostring(msg)) end
local function err(msg) ErrPrintf("%s", PREFIX .. tostring(msg)) end
local function cmd_ok(res) return res ~= nil and string.find(string.upper(tostring(res)), "OK") ~= nil end
local function run(c)
    local r = Cmd(c)
    if not cmd_ok(r) then err("FAILED: " .. c .. "  (" .. tostring(r) .. ")") end
    return cmd_ok(r)
end

-- ---------------------------------------------------------------- settings
local MACRO_NAME = "Vegas Faders Toggle"   -- unique, so re-running Setup finds it again
local PATTERNS = { "Wave", "Bounce", "Center", "Chase", "Meter", "Random" }
local COLOURS  = { "Rainbow", "By Level", "Meter", "White" }
local DEFAULTS = {
    COUNT = 15, PAGE = 99, EXEC = 201, SPEED = 1.0, FPS = 25,
    PATTERN = "Wave", COLOUR = "Rainbow", VIEW = "",
    DP = 0, SEQ = 0, APP = 0, MACRO = 0,
}
-- the 10 colours of the original remote-driven version (red -> magenta)
local PALETTE = {
    { 255, 0, 0 }, { 255, 127, 0 }, { 255, 255, 0 }, { 0, 255, 0 }, { 0, 255, 127 },
    { 0, 255, 255 }, { 0, 127, 255 }, { 0, 0, 255 }, { 127, 0, 255 }, { 255, 0, 255 },
}

local function getcfg()
    local c = {}
    for k, d in pairs(DEFAULTS) do
        local v = GetVar(GlobalVars(), "VEGAS_" .. k)
        if v == nil or v == "" then c[k] = d
        elseif type(d) == "number" then c[k] = tonumber(v) or d
        else c[k] = tostring(v) end
    end
    return c
end
local function savecfg(c)
    for k, _ in pairs(DEFAULTS) do SetVar(GlobalVars(), "VEGAS_" .. k, c[k]) end
end
local function indexOf(list, v)
    for i, x in ipairs(list) do if x == v then return i end end
    return 1
end

-- ---------------------------------------------------------------- running state
-- Shared Lua globals: a second call of the plugin stops the loop of the first.
local function isRunning()
    return VEGAS_RUN_ID ~= nil and VEGAS_HEARTBEAT ~= nil and (Time() - VEGAS_HEARTBEAT) < 2
end

-- ---------------------------------------------------------------- objects
local function pool(dpNo) return ShowData().DataPools[dpNo] end

local function ownedSeqs(c)
    local dp = pool(c.DP)
    if not dp or c.SEQ < 1 then return nil end
    local list = {}
    for i = 1, c.COUNT do
        local s = dp.Sequences[c.SEQ + i - 1]
        if not s or s.Name ~= ("VEGAS " .. i) then return nil end
        list[i] = s
    end
    return list
end
local function ownedApps(c)
    if c.APP < 1 then return nil end
    local list = {}
    for i = 1, c.COUNT do
        local a = ShowData().Appearances[c.APP + i - 1]
        if not a or a.Name ~= ("VEGAS " .. i) then return nil end
        list[i] = a
    end
    return list
end

local function freeBlock(container, n, from)
    for start = from, 9999 - n do
        local ok = true
        for k = 0, n - 1 do if container[start + k] then ok = false; break end end
        if ok then return start end
    end
    for start = 1, from - 1 do
        local ok = true
        for k = 0, n - 1 do if container[start + k] then ok = false; break end end
        if ok then return start end
    end
    return nil
end

local function setBack(a, r, g, b)
    a.BackR = r; a.BackG = g; a.BackB = b; a.BackAlpha = 255
end

local function setup(c)
    local dp = DataPool()
    local dpNo = dp.No
    local n = c.COUNT
    if c.EXEC < 1 or (c.EXEC % 100) + n - 1 > 100 then
        err(("Executors %d..%d don't fit in one executor row."):format(c.EXEC, c.EXEC + n - 1))
        return false
    end

    -- reuse what a previous setup made here, if it's still intact
    local seqs = (c.DP == dpNo) and ownedSeqs(c) or nil
    local apps = ownedApps(c)

    if not seqs then
        local start = freeBlock(dp.Sequences, n, 9001)
        if not start then err("No free block of " .. n .. " sequences.") return false end
        seqs = {}
        for i = 1, n do
            local s = dp.Sequences:Create(start + i - 1)   -- empty sequence; never captures the programmer
            if not s then err("Could not create Sequence " .. (start + i - 1)) return false end
            s.Name = "VEGAS " .. i
            seqs[i] = s
        end
        c.SEQ = start
        log(("Created Sequences %d thru %d"):format(start, start + n - 1))
    end
    c.DP = dpNo

    if not apps then
        local start = freeBlock(ShowData().Appearances, n, 9001)
        if not start then err("No free block of " .. n .. " appearances.") return false end
        for i = 1, n do
            if not run(("Store Appearance %d \"VEGAS %d\" /NC"):format(start + i - 1, i)) then return false end
        end
        c.APP = start
        apps = ownedApps(c)
        if not apps then err("Appearances were not created.") return false end
        log(("Created Appearances %d thru %d"):format(start, start + n - 1))
    end
    for i = 1, n do
        local col = PALETTE[((i - 1) % #PALETTE) + 1]
        setBack(apps[i], col[1], col[2], col[3])
        run(("Assign Appearance %d At DataPool %d Sequence %d"):format(c.APP + i - 1, dpNo, c.SEQ + i - 1))
    end

    -- page + executors
    local pg = dp.Pages[c.PAGE]
    if not pg then
        if not run(("Store Page %d /NC"):format(c.PAGE)) then return false end
        pg = dp.Pages[c.PAGE]
    end
    local conflicts = {}
    if pg then
        for _, ex in ipairs(pg:Children()) do
            local no = ex.No
            if no >= c.EXEC and no < c.EXEC + n then
                local o = ex.Object
                local mine = o and o:GetClass() == "Sequence" and tostring(o.Name):find("^VEGAS %d+$")
                if o and not mine then conflicts[#conflicts + 1] = ("%d.%d (%s)"):format(c.PAGE, no, tostring(o.Name)) end
            end
        end
    end
    if #conflicts > 0 then
        local yes = Confirm("Vegas Faders",
            "These executors are in use and would be replaced:\n\n" .. table.concat(conflicts, "\n") ..
            "\n\nReplace them?", nil, true)
        if not yes then log("Setup cancelled (executors in use).") return false end
    end
    for i = 1, n do
        run(("Assign DataPool %d Sequence %d At Page %d.%d"):format(dpNo, c.SEQ + i - 1, c.PAGE, c.EXEC + i - 1))
    end
    run(("Label Page %d \"VEGAS\""):format(c.PAGE))

    -- trigger macro
    local M = dp.Macros
    local m = (c.MACRO > 0) and M[c.MACRO] or nil
    if not (m and m.Name == MACRO_NAME) then
        local no = freeBlock(M, 1, 9001)
        if no and run(("Store Macro %d \"%s\" /NC"):format(no, MACRO_NAME)) and run(("Store Macro %d.1 /NC"):format(no)) then
            local mm = M[no]
            if mm and mm[1] then
                mm[1].Command = ("Call Plugin \"%s\" \"toggle\""):format(pluginName)
                c.MACRO = no
                log(("Created trigger Macro %d \"%s\""):format(no, MACRO_NAME))
            end
        end
    end

    savecfg(c)
    log(("Setup done: DataPool %d, Page %d, executors %d..%d"):format(dpNo, c.PAGE, c.EXEC, c.EXEC + n - 1))
    return true
end

-- ---------------------------------------------------------------- animation
local TAU = math.pi * 2
local function hsv(h)
    h = h % 1
    local function ch(o) return math.floor(255 * math.max(0, math.min(1, math.abs(((h * 6 + o) % 6) - 3) - 1)) + 0.5) end
    return ch(0), ch(4), ch(2)
end

local function makePattern(name, n)
    local mem = {}
    for i = 1, n do mem[i] = { level = 0, target = 0, next = 0, phase = math.random() } end
    if name == "Bounce" then
        return function(i, t, sp) return 100 * math.abs(math.sin(math.pi * (sp * t * 0.5 - (i - 1) / n))) end
    elseif name == "Center" then
        return function(i, t, sp)
            local d = math.abs((i - 1) - (n - 1) / 2) / math.max(1, n / 2)
            return 50 + 50 * math.sin(TAU * (sp * t * 0.5 - d * 0.5))
        end
    elseif name == "Chase" then
        return function(i, t, sp)
            local span = math.max(1, n - 1)
            local p = (sp * t * n * 0.5) % (2 * span)
            if p > span then p = 2 * span - p end
            return math.max(0, 100 - math.abs((i - 1) - p) * 35)
        end
    elseif name == "Meter" then
        return function(i, t, sp, dt)
            local s = mem[i]
            if t >= s.next then
                s.target = 20 + math.random() * 80
                s.next = t + (0.08 + math.random() * 0.25) / sp
            end
            if s.target > s.level then s.level = s.level + (s.target - s.level) * math.min(1, dt * 18 * sp)
            else s.level = math.max(0, s.level - dt * 120 * sp) end
            if s.level >= s.target - 1 then s.target = 0 end
            return s.level
        end
    elseif name == "Random" then
        return function(i, t, sp, dt)
            local s = mem[i]
            if t >= s.next then s.target = math.random() * 100; s.next = t + (0.4 + math.random() * 0.8) / sp end
            s.level = s.level + (s.target - s.level) * math.min(1, dt * 4 * sp)
            return s.level
        end
    end
    -- Wave
    return function(i, t, sp) return 50 + 50 * math.sin(TAU * (sp * t * 0.5 - (i - 1) / n)) end
end

local function colourFor(mode, i, n, level, t, sp)
    if mode == "By Level" then
        local c = PALETTE[math.min(#PALETTE, math.floor(level / 10) + 1)]
        return c[1], c[2], c[3]
    elseif mode == "Meter" then
        if level >= 85 then return 255, 0, 0 elseif level >= 60 then return 255, 200, 0 else return 0, 255, 0 end
    elseif mode == "White" then
        local v = math.floor(60 + level * 1.95)
        return v, v, v
    end
    return hsv((i - 1) / n + t * sp * 0.1)
end

local function stop(quiet)
    if VEGAS_RUN_ID == nil then
        if not quiet then log("Not running.") end
        return
    end
    VEGAS_RUN_ID = nil   -- the loop sees this on its next frame and cleans up
    if not quiet then log("Stopping.") end
end

local function start(c)
    local seqs, apps = ownedSeqs(c), ownedApps(c)
    if not seqs or not apps or c.DP ~= DataPool().No then
        if c.DP > 0 and c.DP ~= DataPool().No and seqs then
            err(("Vegas faders were set up in DataPool %d. Switch to it, or run Setup here."):format(c.DP))
            return
        end
        log("Not set up in this DataPool yet - running Setup first.")
        if not setup(c) then return end
        c = getcfg()
        seqs, apps = ownedSeqs(c), ownedApps(c)
        if not seqs or not apps then err("Setup incomplete; not starting.") return end
    end

    local myId = {}
    VEGAS_RUN_ID = myId
    VEGAS_HEARTBEAT = Time()

    local okp, pageNo = pcall(function() return CurrentExecPage().No end)
    local returnPage = okp and pageNo or nil
    run(("Page %d"):format(c.PAGE))
    if c.VIEW ~= "" then run(("Call View \"%s\""):format(c.VIEW)) end
    log(("Running: %s / %s, %d faders, speed %.2f. Call again to stop."):format(c.PATTERN, c.COLOUR, c.COUNT, c.SPEED))

    local n, sp = c.COUNT, math.max(0.05, c.SPEED)
    local frame = 1 / math.max(5, math.min(40, c.FPS))
    local pat = makePattern(c.PATTERN, n)
    local lastF, lastC = {}, {}
    local t0 = Time()
    local prev = t0
    local ok, e = pcall(function()
        while VEGAS_RUN_ID == myId do
            local now = Time()
            local t, dt = now - t0, math.max(0.001, now - prev)
            prev = now
            VEGAS_HEARTBEAT = now
            for i = 1, n do
                local lv = math.max(0, math.min(100, pat(i, t, sp, dt)))
                if not lastF[i] or math.abs(lastF[i] - lv) >= 0.3 then
                    seqs[i]:SetFader({ value = lv, token = "FaderMaster" })
                    lastF[i] = lv
                end
                local r, g, b = colourFor(c.COLOUR, i, n, lv, t, sp)
                local key = r * 65536 + g * 256 + b
                if lastC[i] ~= key then setBack(apps[i], r, g, b); lastC[i] = key end
            end
            coroutine.yield(frame)
        end
    end)
    if not ok then err("Loop stopped: " .. tostring(e)) end
    if VEGAS_RUN_ID == myId then VEGAS_RUN_ID = nil end

    -- clean up: faders down, resting colours, back to the page we came from
    for i = 1, n do
        pcall(function() seqs[i]:SetFader({ value = 0, token = "FaderMaster" }) end)
        local col = PALETTE[((i - 1) % #PALETTE) + 1]
        pcall(setBack, apps[i], col[1], col[2], col[3])
    end
    if returnPage and returnPage ~= c.PAGE then run(("Page %d"):format(returnPage)) end
    log("Stopped.")
end

-- ---------------------------------------------------------------- settings box
local function settings(c)
    while true do
        local res = MessageBox({
            title = "Vegas Faders",
            message = ("Pattern: %s\nColours: %s\n\nSetup builds sequences, appearances, page %d and a toggle macro in this DataPool (%d)."):format(
                c.PATTERN, c.COLOUR, c.PAGE, DataPool().No),
            message_align_h = Enums.AlignmentH.Left,
            commands = {
                { value = 1, name = "Start" },
                { value = 2, name = "Pattern >" },
                { value = 3, name = "Colours >" },
                { value = 4, name = "Setup only" },
                { value = 0, name = "Cancel" },
            },
            inputs = {
                { name = "Faders", value = tostring(c.COUNT), whiteFilter = "0123456789" },
                { name = "Page", value = tostring(c.PAGE), whiteFilter = "0123456789" },
                { name = "First executor", value = tostring(c.EXEC), whiteFilter = "0123456789" },
                { name = "Speed", value = tostring(c.SPEED), whiteFilter = "0123456789." },
                { name = "Frames per second", value = tostring(c.FPS), whiteFilter = "0123456789" },
                { name = "View to open (optional)", value = c.VIEW },
            },
        })
        if not res or res.success == false or res.result == 0 then return nil end
        local inp = res.inputs or {}
        if inp[1] and type(inp[1]) == "table" then   -- some builds return an array
            local t = {}; for _, x in ipairs(inp) do t[x.name] = x.value end; inp = t
        end
        local function num(k, d, lo, hi)
            local v = tonumber(inp[k]); if not v then return d end
            return math.max(lo, math.min(hi, v))
        end
        local newCount = math.floor(num("Faders", c.COUNT, 1, 60))
        c.PAGE  = math.floor(num("Page", c.PAGE, 1, 9999))
        c.EXEC  = math.floor(num("First executor", c.EXEC, 1, 9999))
        c.SPEED = num("Speed", c.SPEED, 0.05, 10)
        c.FPS   = math.floor(num("Frames per second", c.FPS, 5, 40))
        c.VIEW  = tostring(inp["View to open (optional)"] or c.VIEW)
        if newCount ~= c.COUNT then c.COUNT = newCount; c.SEQ = 0; c.APP = 0 end   -- new count = rebuild
        -- pattern/colour picks are saved straight away, so "start"/"toggle" and
        -- the macro always use what the box last showed (even after Cancel)
        if res.result == 2 then
            c.PATTERN = PATTERNS[(indexOf(PATTERNS, c.PATTERN) % #PATTERNS) + 1]
            savecfg(c)
        elseif res.result == 3 then
            c.COLOUR = COLOURS[(indexOf(COLOURS, c.COLOUR) % #COLOURS) + 1]
            savecfg(c)
        else
            savecfg(c)
            return res.result
        end
    end
end

-- ---------------------------------------------------------------- main
local function Main(display, args)
    local a = string.lower(tostring(args or ""))
    a = a:gsub("^%s+", ""):gsub("%s+$", "")
    local c = getcfg()

    if a == "stop" then stop(false) return end
    if a == "toggle" then
        if isRunning() then stop(false) else start(c) end
        return
    end
    if a == "start" then
        if isRunning() then log("Already running.") else start(c) end
        return
    end
    if a == "setup" then setup(c) return end
    if a == "" and isRunning() then stop(false) return end

    local choice = settings(c)
    if choice == 1 then
        if isRunning() then stop(true); coroutine.yield(0.2) end
        start(getcfg())
    elseif choice == 4 then
        setup(getcfg())
    end
end

return Main
