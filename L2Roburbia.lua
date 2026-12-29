-- ============================================================
-- L2 ROBURBIA v1.2 (2026-12-29)
-- Semua fitur JUSTIPLAY ditulis ulang jadi script sendiri,
-- UI memakai pola L2Pentolan (library lifeorlose yang sama),
-- tanpa logic Pentolan. Log lengkap di Roburbia_LogHistory.txt.
-- Pasang sebagai FILE di folder scripts executor, jangan
-- copy-paste ke editor (file besar, bisa terpotong).
-- ============================================================

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

while not Players.LocalPlayer do task.wait() end
local LP = Players.LocalPlayer

local VERSION = "2026-12-29 v1.2"
print("[L2Roburbia] versi " .. VERSION)

local Env = (type(getgenv) == "function" and getgenv()) or _G
if type(Env.__L2RoburbiaUnload) == "function" then
    pcall(Env.__L2RoburbiaUnload)
    task.wait(0.3)
end

local IsRoburbia = (game.PlaceId == 88188124447968) or (game.GameId == 10323282681)

-- ============================ CONFIG (default asli JUSTIPLAY) ============================
local S = {
    autoDelivery = false, autoFish = false, autoCook = false,
    autoFlorist = false, autoToymaker = false, autoMarket = false,
    marketInstantClean = false, marketPauseInstantWhenOccupied = false,
    marketOnlyWhenEmpty = false, marketCartTrain = "Auto (Smart Batch)",
    autoPaint = false, autoSellPaint = true, paintFillAll = false,
    autoSkills = false, skillsMode = "All (Lowest First)",
    skillsTargetLevel = 10, skillsPauseLowNeeds = true,
    autoRecover = false, autoAntiFaint = false, autoSelfCare = false,
    careHunger = false, careEnergy = false, careHygiene = false,
    careBladder = false, careFun = false, careComfort = false,
    careUsePublic = true, careAllowSpend = false,
    careLowPct = 25, careTargetPct = 100,
    antiAfk = true,
    espFriends = false, espNpcs = false, espPlayers = false, espBabies = false,
    autoSendDaycare = false, childcareDaycareTrigger = "Always (Anytime)",
    childcareDaycareAction = "Off (Ask Me)", childcareFallbackNanny = false,
    autoHireNanny = false, childcareTrigger = "Always (Anytime)",
    childcareLowNeedPct = 40, childcareNanny = "Mabel (Warm)",
    childcareMinutes = "20 min ($150+)", childcareAutoExtend = true,
    childcareAutoDismissFull = false, childcareDismissNotes = true,
    childcareMinBalance = 0,
    -- extra kita
    notify = true, logHistory = true, webhookEnabled = false,
}

local Session = {
    alive = true, stage = "Loading", busy = nil, gen = 0,
    marketCartSteerDir = nil,
    stepInstantClean = nil, recoverStep = nil, needsSelfCare = nil,
    childcareActions = nil, paintManualSellAll = nil,
    espSetEnabled = nil, webhookTest = nil, onBeforeShift = nil,
    startBalance = nil, startedAt = os.clock(),
}
local LastResult = {}

-- ============================ LOG ============================
local LogStart = os.clock()
local LogLines = {}
local LogFile = "Roburbia_LogHistory.txt"
local function logHist(category, message)
    local line = string.format("[%8.2fs] %-8s %s", os.clock() - LogStart, tostring(category), tostring(message))
    LogLines[#LogLines + 1] = line
    if #LogLines > 2000 then table.remove(LogLines, 1) end
    print("[L2Roburbia] " .. line)
    if S.logHistory and writefile then
        pcall(writefile, LogFile, table.concat(LogLines, "\n") .. "\n")
    end
end
local function logText() return table.concat(LogLines, "\n") end
Env.L2RoburbiaLog = logText

local function setLast(tabKey, text) LastResult[tabKey] = tostring(text) end
local function setStage(text) Session.stage = tostring(text) end

-- ============================ UI LIBRARY ============================
local LIBRARY_URL = "https://raw.githubusercontent.com/euloxa/luau/refs/heads/main/lifeorlose.lua"
local rawLib = game:HttpGet(LIBRARY_URL)
if not rawLib or rawLib == "" or string.find(rawLib, "404: Not Found", 1, true) then
    warn("[L2Roburbia] Gagal download UI library")
    return
end
local libChunk, libErr = loadstring(rawLib)
if not libChunk then
    warn("[L2Roburbia] Gagal membuka UI library: " .. tostring(libErr))
    return
end
local L2Hub = libChunk()

local Window = L2Hub:CreateWindow({
    Title = "L2 HUB",
    Size = UDim2.new(0, 520, 0, 320),
    Uitransparent = 0.05,
    ConfigFolder = "L2Hub_Configs/Roburbia",
    Config = { AutoSaveFile = "Default", AutoSave = true, AutoLoad = true },
})

local function notify(title, text)
    if not S.notify then return end
    pcall(function() Window:Notify({ Title = title, Content = text, Duration = 4 }) end)
end

-- ============================ HELPERS ============================
local function char() return LP.Character end
local function root()
    local c = LP.Character
    return c and c:FindFirstChild("HumanoidRootPart") or nil
end
local function hum()
    local c = LP.Character
    return c and c:FindFirstChildOfClass("Humanoid") or nil
end
local function attr(inst, name, default)
    if not inst then return default end
    local ok, v = pcall(function() return inst:GetAttribute(name) end)
    if ok and v ~= nil then return v end
    return default
end
local function lpAttr(name, default) return attr(LP, name, default) end
local function balance() return tonumber(lpAttr("EconomyBalance", 0)) or 0 end
local function jobShift() return lpAttr("JobShift", nil) end
local function jobTasks() return tonumber(lpAttr("JobShiftTasks", 0)) or 0 end
local function jobEarnings() return tonumber(lpAttr("JobShiftEarnings", 0)) or 0 end
local function needPct(name) return tonumber(lpAttr("Need_" .. name, nil)) end
local function skillLevel(name) return tonumber(lpAttr("SkillLevel_" .. name, 1)) or 1 end
local function skillXP(name) return tonumber(lpAttr("SkillXP_" .. name, 0)) or 0 end

local function waitUntil(fn, timeout, interval)
    local deadline = os.clock() + (timeout or 5)
    while os.clock() < deadline do
        if not Session.alive then return false end
        local ok, res = pcall(fn)
        if ok and res then return true end
        task.wait(interval or 0.1)
    end
    local ok, res = pcall(fn)
    return ok and res and true or false
end

local function findPath(rootInst, names)
    local cur = rootInst
    for _, name in ipairs(names) do
        if not cur then return nil end
        cur = cur:FindFirstChild(name)
    end
    return cur
end

local function teleportCF(cf)
    local r = root()
    if not r then return false end
    r.CFrame = cf
    r.AssemblyLinearVelocity = Vector3.zero
    r.AssemblyAngularVelocity = Vector3.zero
    return true
end

local function snapTo(pos, lookAtPos)
    if lookAtPos then
        local flat = Vector3.new(lookAtPos.X, pos.Y, lookAtPos.Z)
        if (flat - pos).Magnitude > 0.05 then
            return teleportCF(CFrame.lookAt(pos, flat))
        end
    end
    return teleportCF(CFrame.new(pos))
end

local function facePos(pos, timeout)
    local deadline = os.clock() + (timeout or 1.5)
    while os.clock() < deadline do
        local r = root()
        if not r then return false end
        local to = Vector3.new(pos.X - r.Position.X, 0, pos.Z - r.Position.Z)
        if to.Magnitude < 0.1 then return true end
        local look = r.CFrame.LookVector
        local flatLook = Vector3.new(look.X, 0, look.Z)
        if flatLook.Magnitude > 0.01 and flatLook.Unit:Dot(to.Unit) >= 0.96 then
            return true
        end
        local target = CFrame.lookAt(r.Position, Vector3.new(pos.X, r.Position.Y, pos.Z))
        r.CFrame = r.CFrame:Lerp(target, 0.5)
        task.wait(0.03)
    end
    return false
end

-- Jalan MoveTo di bidang XZ, re-issue berkala, lompat bila stuck.
local function walkNear(pos, stopDist, timeout, checkFn)
    stopDist = stopDist or 2
    local deadline = os.clock() + (timeout or 20)
    local lastPos, lastMoveAt = nil, os.clock()
    while os.clock() < deadline do
        if not Session.alive then return false, "cancelled" end
        if checkFn and not checkFn() then return false, "cancelled" end
        local r, h = root(), hum()
        if not r or not h then
            task.wait(0.3)
        else
            local dx, dz = pos.X - r.Position.X, pos.Z - r.Position.Z
            local dist = math.sqrt(dx * dx + dz * dz)
            if dist <= stopDist then
                h:MoveTo(r.Position)
                return true
            end
            if h.Sit then h.Sit = false end
            h:MoveTo(Vector3.new(pos.X, r.Position.Y, pos.Z))
            if lastPos and (r.Position - lastPos).Magnitude > 0.5 then
                lastPos, lastMoveAt = r.Position, os.clock()
            elseif not lastPos then
                lastPos = r.Position
            elseif os.clock() - lastMoveAt > 0.65 then
                h.Jump = true
                lastMoveAt = os.clock()
                lastPos = r.Position
            end
            task.wait(0.3)
        end
    end
    return false, "walk timeout"
end

-- ============================ JOB REQUEST / SHIFT ============================
local JobRequestRemote = nil
local function resolveJobRequest()
    if JobRequestRemote and JobRequestRemote.Parent then return JobRequestRemote end
    JobRequestRemote = findPath(RS, { "EconomySystem", "Remotes", "JobRequest" })
    return JobRequestRemote
end

local function invokeJobRequest(action, arg)
    local remote = resolveJobRequest()
    if not remote then return false, "JobRequest unavailable.", nil end
    local done, result = false, nil
    task.spawn(function()
        local ok, res = pcall(function() return remote:InvokeServer(action, arg) end)
        result = ok and res or { Ok = false, Message = tostring(res) }
        done = true
    end)
    local deadline = os.clock() + 8
    while not done and os.clock() < deadline do task.wait(0.05) end
    if not done then return false, "JobRequest timed out.", nil end
    if type(result) == "table" then
        return result.Ok == true, result.Message, result.Target
    end
    return result == true, nil, nil
end

local function clockOutJob()
    if not jobShift() then return true end
    local ok, msg = invokeJobRequest("ClockOut")
    logHist("SHIFT", "ClockOut -> " .. tostring(ok) .. " " .. tostring(msg or ""))
    waitUntil(function() return not jobShift() end, 4, 0.1)
    return not jobShift()
end

local function skipTutorial(jobId)
    if lpAttr("JobTutorial", nil) ~= jobId then return end
    local folder = RS:FindFirstChild("JobTutorial")
    local remote = folder and folder:FindFirstChild("Remote")
    if remote then
        pcall(function() remote:FireServer("Skip", jobId) end)
        logHist("SHIFT", "Skip tutorial " .. tostring(jobId))
    end
end

local function ensureJobShift(jobId, checkFn)
    checkFn = checkFn or function() return Session.alive end
    if jobShift() == jobId then
        skipTutorial(jobId)
        return true
    end
    if not checkFn() then return false, "cancelled" end
    if jobShift() then
        setStage("Clocking out")
        logHist("SHIFT", "ClockOut dari " .. tostring(jobShift()) .. " untuk pindah ke " .. tostring(jobId))
        invokeJobRequest("ClockOut")
        waitUntil(function() return not jobShift() end, 4, 0.1)
    end
    if not checkFn() then return false, "cancelled" end
    setStage("Teleporting to " .. tostring(jobId))
    local ok, msg, target = invokeJobRequest("TeleportToWork", jobId)
    if not ok and msg then
        local cooldown = tonumber(string.match(tostring(msg), "(%d+)%s*s"))
        if cooldown and cooldown >= 1 and cooldown <= 30 then
            notify("Teleport cooldown", "Tunggu " .. cooldown .. " detik")
            logHist("SHIFT", "TeleportToWork cooldown " .. cooldown .. "s, tunggu lalu coba lagi")
            local untilAt = os.clock() + cooldown + 0.6
            while os.clock() < untilAt do
                if not checkFn() then return false, "cancelled" end
                task.wait(0.2)
            end
            ok, msg, target = invokeJobRequest("TeleportToWork", jobId)
        end
    end
    logHist("SHIFT", "TeleportToWork " .. tostring(jobId) .. " -> " .. tostring(ok) .. " " .. tostring(msg or ""))
    if type(target) == "Vector3" then
        waitUntil(function()
            local r = root()
            return r and (r.Position - target).Magnitude <= 45
        end, 2, 0.1)
    end
    if not checkFn() then return false, "cancelled" end
    if jobShift() ~= jobId then
        if type(Session.onBeforeShift) == "function" then
            pcall(Session.onBeforeShift)
        end
        setStage("Clocking in")
        local okIn, msgIn = invokeJobRequest("ClockIn", jobId)
        logHist("SHIFT", "ClockIn " .. tostring(jobId) .. " -> " .. tostring(okIn) .. " " .. tostring(msgIn or ""))
        local arrived = waitUntil(function() return jobShift() == jobId end, 5, 0.1)
        if not arrived then
            return false, "ClockIn " .. tostring(jobId) .. " gagal: " .. tostring(msgIn or "shift tidak berubah")
        end
    end
    skipTutorial(jobId)
    logHist("SHIFT", "PASS shift aktif: " .. tostring(jobShift()))
    return true
end

-- ============================ WEBHOOK (diisi fragment E) ============================
local FragmentEnvRef = {}
local function webhookEmit(event, title, desc, fields, color, dedupeKey, cooldown)
    if type(FragmentEnvRef.WebhookEmit) == "function" then
        pcall(FragmentEnvRef.WebhookEmit, event, title, desc, fields, color, dedupeKey, cooldown)
    end
end
local function webhookToggle(key, label, isOn, reason)
    if type(FragmentEnvRef.WebhookToggle) == "function" then
        pcall(FragmentEnvRef.WebhookToggle, key, label, isOn, reason)
    end
end

-- ============================ FEATURE REGISTRY ============================
local Features = {}
local FeatureOrder = {}
local ToggleObjs = {}
local SyncingToggle = {}

local function registerFeature(key, def)
    def.key = key
    def.enabled = false
    def.priority = def.priority or 100
    def.watchdog = def.watchdog or 150
    if def.exclusive == nil then def.exclusive = true end
    def.failures, def.crashes, def.timeouts = 0, 0, 0
    def.retryAfter = 0
    Features[key] = def
    FeatureOrder[#FeatureOrder + 1] = def
    table.sort(FeatureOrder, function(a, b) return a.priority < b.priority end)
end

local function featureEnabled(key)
    local def = Features[key]
    return def ~= nil and def.enabled == true
end

local function aliveCheck(key)
    return function() return Session.alive and featureEnabled(key) end
end

local function syncToggle(key, value)
    local obj = ToggleObjs[key]
    if not obj then return end
    SyncingToggle[key] = true
    if type(obj.SetValue) == "function" then
        pcall(function() obj:SetValue(value) end)
    elseif type(obj.Set) == "function" then
        pcall(function() obj:Set(value) end)
    end
    task.defer(function() SyncingToggle[key] = nil end)
end

local ExclusiveKeys = {
    "autoDelivery", "autoFish", "autoCook", "autoFlorist",
    "autoToymaker", "autoMarket", "autoPaint", "autoSkills",
}

local enableFeature
enableFeature = function(key, value, quiet, reason)
    local def = Features[key]
    if not def then
        S[key] = value == true
        return false
    end
    value = value == true
    if value and not IsRoburbia then
        S[key] = false
        syncToggle(key, false)
        logHist("SYSTEM", "WARN " .. def.label .. " ditolak: bukan Roburbia")
        notify("L2 Roburbia", def.label .. " hanya jalan di Roburbia")
        return false
    end
    if def.enabled == value then
        S[key] = value
        return true
    end
    if value and def.exclusive then
        for _, otherKey in ipairs(ExclusiveKeys) do
            if otherKey ~= key and featureEnabled(otherKey) then
                logHist("SYSTEM", "Mutual exclusion: " .. Features[otherKey].label .. " OFF karena " .. def.label .. " ON")
                enableFeature(otherKey, false, true, "diganti " .. def.label)
            end
        end
    end
    def.enabled = value
    S[key] = value
    syncToggle(key, value)
    def.failures, def.crashes, def.timeouts, def.retryAfter = 0, 0, 0, 0
    logHist("SYSTEM", def.label .. " " .. (value and "ON" or "OFF") .. (reason and (" (" .. tostring(reason) .. ")") or ""))
    setLast(def.tab or "Settings", def.label .. (value and " ON" or " OFF"))
    if value then
        setStage(def.label .. " aktif")
        if type(def.onEnable) == "function" then
            local ok, err = pcall(def.onEnable)
            if not ok then logHist("SYSTEM", "WARN onEnable " .. def.label .. ": " .. tostring(err)) end
        end
    else
        if type(def.stop) == "function" then
            local ok, err = pcall(def.stop, reason)
            if not ok then logHist("SYSTEM", "WARN stop " .. def.label .. ": " .. tostring(err)) end
        end
    end
    webhookToggle(key, def.label, value, reason)
    if not quiet then
        notify("L2 Roburbia", def.label .. (value and " ON" or " OFF"))
    end
    return true
end

local function stopFeatureWithMessage(key, message)
    local def = Features[key]
    if not def then return end
    logHist("SYSTEM", "FAIL " .. def.label .. " berhenti: " .. tostring(message))
    setLast(def.tab or "Settings", tostring(message))
    notify(def.label, tostring(message))
    enableFeature(key, false, true, message)
end

-- ============================ CONTROL LOCK ============================
local ControlsObj, OrigGetMoveVector, ControlLocked = nil, nil, false
local function resolveControls()
    if ControlsObj then return ControlsObj end
    local ok, controls = pcall(function()
        local playerModule = LP:WaitForChild("PlayerScripts", 5):WaitForChild("PlayerModule", 5)
        return require(playerModule):GetControls()
    end)
    if ok then ControlsObj = controls end
    return ControlsObj
end

local function syncControlLock()
    local anyJob = false
    for _, key in ipairs(ExclusiveKeys) do
        if featureEnabled(key) then anyJob = true break end
    end
    local steer = Session.marketCartSteerDir
    local controls = resolveControls()
    if not controls then return end
    if anyJob and ControlLocked then
        -- Saat steer cart aktif, controls harus Enable agar GetMoveVector
        -- override dibaca game; selain itu Disable (kunci input manual).
        if steer then
            pcall(function() controls:Enable() end)
        else
            pcall(function() controls:Disable() end)
        end
        return
    end
    if anyJob and not ControlLocked then
        if not OrigGetMoveVector then OrigGetMoveVector = controls.GetMoveVector end
        controls.GetMoveVector = function()
            local dir = Session.marketCartSteerDir
            if type(dir) == "Vector3" and dir.Magnitude > 0.01 then
                local camera = Workspace.CurrentCamera
                if camera then
                    local look = camera.CFrame.LookVector
                    local right = camera.CFrame.RightVector
                    local flatLook = Vector3.new(look.X, 0, look.Z)
                    local flatRight = Vector3.new(right.X, 0, right.Z)
                    if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
                        local x = dir.Unit:Dot(flatRight.Unit)
                        local z = -dir.Unit:Dot(flatLook.Unit)
                        return Vector3.new(x, 0, z)
                    end
                end
                return Vector3.zero
            end
            return Vector3.zero
        end
        pcall(function() controls:Disable() end)
        ControlLocked = true
        logHist("SYSTEM", "Control lock ON (movement manual dikunci selama auto)")
    elseif not anyJob and ControlLocked then
        if OrigGetMoveVector then controls.GetMoveVector = OrigGetMoveVector end
        pcall(function() controls:Enable() end)
        ControlLocked = false
        Session.marketCartSteerDir = nil
        logHist("SYSTEM", "Control lock OFF")
    end
end

local function releaseControlLock()
    Session.marketCartSteerDir = nil
    if ControlsObj and OrigGetMoveVector then
        ControlsObj.GetMoveVector = OrigGetMoveVector
    end
    if ControlsObj then pcall(function() ControlsObj:Enable() end) end
    ControlLocked = false
end

-- ============================ ANTI-AFK ============================
local AntiAfkLastPulse = 0
local function antiAfkPulse(reason)
    if not S.antiAfk then return end
    if os.clock() - AntiAfkLastPulse < 1.5 then return end
    AntiAfkLastPulse = os.clock()
    pcall(function()
        local virtualUser = game:GetService("VirtualUser")
        virtualUser:CaptureController()
        local camera = Workspace.CurrentCamera
        if camera then
            virtualUser:Button2Down(Vector2.new(0, 0), camera.CFrame)
            task.wait(0.1)
            virtualUser:Button2Up(Vector2.new(0, 0), camera.CFrame)
        end
    end)
    logHist("SYSTEM", "Anti-AFK pulse (" .. tostring(reason) .. ")")
end

local CoreConns = {}
local function startAntiAfk()
    local conn = LP.Idled:Connect(function()
        if Session.alive then antiAfkPulse("Idled") end
    end)
    CoreConns[#CoreConns + 1] = conn
end

-- ============================ DRIVER ============================
local function runCycleGuarded(def)
    local done, okCycle, reason = false, false, nil
    task.spawn(function()
        local ok, a, b = xpcall(def.runCycle, function(err)
            return tostring(err) .. "\n" .. debug.traceback("", 2)
        end)
        if ok then
            okCycle, reason = a, b
        else
            okCycle, reason = false, "CRASH:" .. tostring(a)
        end
        done = true
    end)
    local deadline = os.clock() + def.watchdog
    while not done and os.clock() < deadline and Session.alive do
        task.wait(0.1)
    end
    if not done then
        return false, "WATCHDOG"
    end
    return okCycle, reason
end

local function handleCycleResult(def, okCycle, reason)
    if okCycle then
        def.failures, def.crashes = 0, 0
        return
    end
    reason = tostring(reason or "gagal tanpa pesan")
    if reason == "cancelled" or not def.enabled then
        def.failures, def.crashes = 0, 0
        return
    end
    if reason == "WATCHDOG" then
        def.timeouts = def.timeouts + 1
        logHist("SYSTEM", "WARN " .. def.label .. " watchdog timeout ke-" .. def.timeouts .. " (" .. def.watchdog .. "s)")
        if type(def.stop) == "function" then pcall(def.stop, "watchdog") end
        if def.timeouts >= 4 and def.key ~= "autoSelfCare" then
            stopFeatureWithMessage(def.key, "The " .. def.label .. " action timed out.")
        else
            def.retryAfter = os.clock() + 2.5
            setStage(def.label .. ": recovering (timeout)...")
        end
        return
    end
    if string.sub(reason, 1, 6) == "CRASH:" then
        def.crashes = def.crashes + 1
        logHist("SYSTEM", "FAIL " .. def.label .. " crash ke-" .. def.crashes .. ": " .. string.sub(reason, 7, 400))
        if type(def.stop) == "function" then pcall(def.stop, "crash") end
        if def.crashes >= 3 then
            stopFeatureWithMessage(def.key, def.label .. " error: " .. string.sub(reason, 7, 160))
        else
            def.retryAfter = os.clock() + 3
            setStage(def.label .. ": recovering...")
        end
        return
    end
    if def.key == "autoFish" and reason == "fish-lost" then
        def.failures = def.failures + 1
        if def.failures >= 3 then
            def.failures = 0
            setStage("Fishing: resetting spot...")
            def.retryAfter = os.clock() + 2
        end
        return
    end
    if def.key == "autoFish" and (reason == "fishing-reset" or reason == "fishing-stopped") then
        setStage("Fishing: re-entering spot...")
        def.retryAfter = os.clock() + 1.5
        return
    end
    def.failures = def.failures + 1
    logHist("SYSTEM", "WARN " .. def.label .. " gagal ke-" .. def.failures .. "/10: " .. reason)
    setLast(def.tab or "Settings", reason)
    if def.failures >= 10 then
        stopFeatureWithMessage(def.key, reason)
    else
        setStage(def.label .. ": recovering (" .. def.failures .. "/10)...")
        def.retryAfter = os.clock() + math.min(12, 1.5 * def.failures)
    end
end

local function startDriver()
    -- Loop cepat: instant clean standalone + recover step
    task.spawn(function()
        local tickCount = 0
        while Session.alive do
            tickCount = tickCount + 1
            if S.marketInstantClean and not featureEnabled("autoMarket")
                and type(Session.stepInstantClean) == "function" then
                local ok, err = pcall(Session.stepInstantClean)
                if not ok then logHist("MARKET", "WARN stepInstantClean: " .. tostring(err)) end
            end
            if tickCount % 2 == 0 and (featureEnabled("autoRecover") or featureEnabled("autoAntiFaint"))
                and type(Session.recoverStep) == "function" then
                local ok, err = pcall(Session.recoverStep)
                if not ok then logHist("RECOVER", "WARN recoverStep: " .. tostring(err)) end
            end
            task.wait(0.25)
        end
    end)

    -- Driver utama: satu cycle dalam satu waktu, prioritas sesuai urutan fitur
    task.spawn(function()
        local lastKeepalive = os.clock()
        while Session.alive do
            syncControlLock()
            if os.clock() - lastKeepalive >= 90 then
                lastKeepalive = os.clock()
                antiAfkPulse("keepalive 90s")
            end
            local dispatched = false
            if Session.busy == nil then
                for _, def in ipairs(FeatureOrder) do
                    if def.enabled and type(def.runCycle) == "function"
                        and os.clock() >= def.retryAfter then
                        if def.key == "autoSelfCare" then
                            local needs = false
                            if type(Session.needsSelfCare) == "function" then
                                local ok, res = pcall(Session.needsSelfCare)
                                needs = ok and res == true
                            end
                            if not needs then
                                -- lewati, lanjut ke fitur berikutnya
                            else
                                Session.busy = def.key
                                local okCycle, reason = runCycleGuarded(def)
                                Session.busy = nil
                                handleCycleResult(def, okCycle, reason)
                                dispatched = true
                                break
                            end
                        else
                            Session.busy = def.key
                            local okCycle, reason = runCycleGuarded(def)
                            Session.busy = nil
                            handleCycleResult(def, okCycle, reason)
                            dispatched = true
                            break
                        end
                    end
                end
            end
            if not dispatched then
                local anyFast = false
                for _, key in ipairs(ExclusiveKeys) do
                    if featureEnabled(key) then anyFast = true break end
                end
                task.wait(anyFast and 0.1 or 0.5)
            end
        end
    end)
end

-- ============================ UNLOAD ============================
local function unloadAll()
    if not Session.alive then return end
    Session.alive = false
    Session.gen = Session.gen + 1
    for _, def in ipairs(FeatureOrder) do
        if def.enabled and type(def.stop) == "function" then
            pcall(def.stop, "unload")
        end
        def.enabled = false
    end
    if Session.espSetEnabled then
        for _, category in ipairs({ "friends", "npcs", "players", "babies" }) do
            pcall(Session.espSetEnabled, category, false)
        end
    end
    releaseControlLock()
    for _, conn in ipairs(CoreConns) do pcall(function() conn:Disconnect() end) end
    CoreConns = {}
    logHist("SYSTEM", "Unload L2 Roburbia")
    pcall(function() Window:Destroy() end)
    pcall(function() Window:Unload() end)
    pcall(function() Window:Close() end)
end
Env.__L2RoburbiaUnload = unloadAll

-- ============================ FRAGMENT LOADER ============================
-- Tiap kelompok fitur di-compile sebagai chunk terpisah (loadstring sendiri)
-- supaya batas 200 local aktif Luau tidak terlampaui oleh satu file besar.
-- Nama core dibagikan lewat environment chunk.
local FragmentEnv = FragmentEnvRef
local CoreAPI = {
    Players = Players, RS = RS, Workspace = Workspace,
    CollectionService = CollectionService, HttpService = HttpService,
    TweenService = TweenService, PathfindingService = PathfindingService,
    RunService = RunService, UserInputService = UserInputService,
    ContextActionService = ContextActionService,
    LP = LP, Env = Env, IsRoburbia = IsRoburbia, S = S, Session = Session,
    logHist = logHist, notify = notify, setLast = setLast, setStage = setStage,
    char = char, root = root, hum = hum, attr = attr, lpAttr = lpAttr,
    balance = balance, jobShift = jobShift, jobTasks = jobTasks,
    jobEarnings = jobEarnings, needPct = needPct, skillLevel = skillLevel,
    skillXP = skillXP, waitUntil = waitUntil, findPath = findPath,
    teleportCF = teleportCF, snapTo = snapTo, facePos = facePos,
    walkNear = walkNear, invokeJobRequest = invokeJobRequest,
    ensureJobShift = ensureJobShift, clockOutJob = clockOutJob,
    registerFeature = registerFeature, featureEnabled = featureEnabled,
    aliveCheck = aliveCheck, syncToggle = syncToggle,
    enableFeature = enableFeature, webhookEmit = webhookEmit,
    webhookToggle = webhookToggle,
}
setmetatable(FragmentEnv, {
    __index = function(_, key)
        local v = CoreAPI[key]
        if v ~= nil then return v end
        v = _G[key]
        if v ~= nil then return v end
        return Env[key]
    end,
})

local function runFragment(name, source)
    local fn, err = loadstring(source, "L2Roburbia/" .. name)
    if not fn then
        warn("[L2Roburbia] Fragment " .. name .. " gagal compile: " .. tostring(err))
        logHist("SYSTEM", "FAIL fragment " .. name .. " compile: " .. tostring(err))
        return false
    end
    if setfenv then
        pcall(setfenv, fn, FragmentEnv)
    end
    local ok, runErr = pcall(fn)
    if not ok then
        warn("[L2Roburbia] Fragment " .. name .. " error: " .. tostring(runErr))
        logHist("SYSTEM", "FAIL fragment " .. name .. " runtime: " .. tostring(runErr))
        return false
    end
    logHist("SYSTEM", "Fragment " .. name .. " loaded")
    return true
end

runFragment("a_delivery_fishing", [===[
-- ============================================================
-- Fragment A: Delivery + Fishing (L2Roburbia)
-- Ditulis sendiri mengikuti spec fungsional JUSTIPLAY Roburbia
-- (specs/core_delivery_fishing.md). Kontrak core: IMPL_API.md.
-- ============================================================

-- ---------- helper bersama fragment A ----------
local dfStats = {
    attempts = 0, submitted = 0, acknowledged = 0, succeeded = 0,
    catches = 0, missedBites = 0, hookAttempts = 0,
}

local function dfIsVector3(v)
    if type(v) ~= "userdata" then return false end
    local ok, x = pcall(function() return v.X end)
    return ok and type(x) == "number"
end

local function dfIsInstance(v, className)
    if type(v) ~= "userdata" then return false end
    local ok, res = pcall(function() return v:IsA(className) end)
    return ok and res == true
end

local function dfXZDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

-- require ModuleScript game dengan timeout; di executor Xeno modul
-- WorkGuide/Fishing.UI perlu unlock CharacterStudioUIKit dulu.
local function dfSafeRequire(inst, label, timeoutSec)
    if not inst then return nil end
    local done, okReq, result = false, false, nil
    task.spawn(function()
        local unlocker, studioKit, didUnlock = nil, nil, false
        if label == "WorkGuide" or label == "Fishing.UI" then
            local xeno = Env.Xeno
            if type(xeno) == "table" and type(xeno.UnlockModule) == "function" then
                unlocker = xeno
            elseif type(Env.UnlockModule) == "function" then
                unlocker = Env
            end
            studioKit = RS:FindFirstChild("CharacterStudioUIKit")
            if unlocker and studioKit then
                didUnlock = pcall(unlocker.UnlockModule, studioKit)
            end
        end
        okReq, result = pcall(require, inst)
        if didUnlock and unlocker and type(unlocker.LockModule) == "function" then
            pcall(unlocker.LockModule, studioKit)
        end
        done = true
    end)
    local deadline = os.clock() + (timeoutSec or 5)
    while not done and os.clock() < deadline do
        task.wait(0.03)
    end
    if not done then
        logHist("SYSTEM", "WARN require " .. tostring(label) .. " timeout")
        return nil
    end
    if not okReq then
        logHist("SYSTEM", "WARN require " .. tostring(label) .. " gagal: " .. tostring(result))
        return nil
    end
    return result
end

-- ============================================================
-- DELIVERY
-- ============================================================
local dfGuideModule = nil
local dfGuideRetryAt = 0
local dfMountPending = nil -- {bike=, deadline=}
local dfBikeMenu = nil
local dfTween = nil
local dfAlignLease = nil -- {align=, enabled=}
local dfTravelDir = nil

local function dfResolveGuide()
    if type(dfGuideModule) == "table" and type(dfGuideModule.Snapshot) == "function" then
        return dfGuideModule
    end
    if os.clock() < dfGuideRetryAt then return nil end
    dfGuideRetryAt = os.clock() + 5
    local economy = RS:FindFirstChild("EconomySystem")
    local guideInst = economy and economy:FindFirstChild("WorkGuide")
    local mod = dfSafeRequire(guideInst, "WorkGuide", 5)
    if type(mod) == "table" and type(mod.Snapshot) == "function" then
        dfGuideModule = mod
        return mod
    end
    return nil
end

local function dfSnapshot(guide)
    local ok, snap = pcall(guide.Snapshot)
    if ok and type(snap) == "table" then return snap end
    return nil
end

local function dfRestoreAlign()
    if dfAlignLease then
        local lease = dfAlignLease
        dfAlignLease = nil
        if lease.align and lease.align.Parent then
            pcall(function() lease.align.Enabled = lease.enabled end)
        end
    end
end

local function dfCancelTween()
    if dfTween then
        local tw = dfTween
        dfTween = nil
        pcall(function() tw:Cancel() end)
    end
end

-- Bike delivery yang sedang dinaiki LP dan valid, atau nil.
local function dfRiddenBike(character)
    if not character then return nil end
    local ref = character:FindFirstChild("BikeRef")
    local bike = ref and ref.Value
    if not dfIsInstance(bike, "Model") then return nil end
    if not bike:IsDescendantOf(Workspace) then return nil end
    if attr(character, "BikeRiding") ~= true then return nil end
    if attr(bike, "BikeRiderUserId") ~= LP.UserId then return nil end
    if attr(bike, "BikeJob") ~= "Delivery" then return nil end
    if not bike:FindFirstChild("Root") then return nil end
    return bike
end

local function dfWaitRiddenBike(character, deadline, aliveFn)
    while aliveFn() and LP.Character == character and os.clock() < deadline do
        local bike = dfRiddenBike(character)
        if bike then return bike end
        task.wait(0.2)
    end
    return nil
end

-- Pastikan naik bike delivery. Return bike, character, rootPart
-- atau nil, alasan.
local function dfEnsureBike(aliveFn)
    local character, rootPart, humanoid = char(), root(), hum()
    if not character or not rootPart or not humanoid or humanoid.Health <= 0 then
        return nil, "Your character is unavailable."
    end
    local bike = dfRiddenBike(character)
    if bike then
        dfMountPending = nil
        return bike, character, rootPart
    end
    if dfMountPending then
        bike = dfWaitRiddenBike(character, dfMountPending.deadline, aliveFn)
        if bike then
            dfMountPending = nil
            logHist("DELIVERY", "PASS mount rider=" .. tostring(LP.UserId) .. " bike=" .. bike:GetFullName())
            return bike, character, rootPart
        end
        if not aliveFn() then return nil, "cancelled" end
        dfMountPending = nil
    end
    local bikeRef = character:FindFirstChild("BikeRef")
    if attr(character, "BikeActive") == true or (bikeRef and bikeRef.Value) then
        bike = dfWaitRiddenBike(character, os.clock() + 15, aliveFn)
        if bike then return bike, character, rootPart end
        if not aliveFn() then return nil, "cancelled" end
        return nil, "The current bike has not finished mounting."
    end
    local depot = Workspace:FindFirstChild("DowntownBikes")
    if not depot then
        return nil, "Find a courier bike at Parcel Co. first."
    end
    local bestBike, bestDist = nil, nil
    for _, item in ipairs(CollectionService:GetTagged("RoburbiaBike")) do
        local owner = attr(item, "OwnerUserId")
        if dfIsInstance(item, "Model") and item:IsDescendantOf(depot)
            and attr(item, "BikeJob") == "Delivery"
            and attr(item, "BikeReady") == true
            and attr(item, "BikeRacked") ~= false
            and not attr(item, "BikeRiderUserId")
            and (owner == nil or owner == 0) then
            local dist = (item:GetPivot().Position - rootPart.Position).Magnitude
            if dist <= 120 and (not bestDist or dist < bestDist) then
                bestBike, bestDist = item, dist
            end
        end
    end
    if not bestBike then
        return nil, "No available courier bike at Parcel Co."
    end
    if bestDist > 9 then
        setStage("Walking to courier bike")
        setLast("Delivery", "Walking to courier bike")
        logHist("DELIVERY", string.format("intent walk to bike=%s distance=%.1f", bestBike:GetFullName(), bestDist))
        walkNear(bestBike:GetPivot().Position, 8.5, 8, aliveFn)
        if not aliveFn() then return nil, "cancelled" end
        character, rootPart, humanoid = char(), root(), hum()
        if not character or not rootPart or not humanoid or humanoid.Health <= 0 then
            return nil, "Your character is unavailable."
        end
        bestDist = (bestBike:GetPivot().Position - rootPart.Position).Magnitude
    end
    if not aliveFn() or jobShift() ~= "Delivery"
        or attr(bestBike, "BikeRiderUserId")
        or not bestBike:IsDescendantOf(depot) then
        return nil, "Courier bike is no longer available."
    end
    dfMountPending = { bike = bestBike, deadline = os.clock() + 20 }
    dfStats.submitted = dfStats.submitted + 1
    logHist("DELIVERY", string.format("intent mount bike=%s distance=%.1f rider=%d",
        bestBike:GetFullName(), bestDist, LP.UserId))
    local okReq, errReq = pcall(function()
        local bikeSystem = RS:FindFirstChild("BikeSystem")
        local menuInst = bikeSystem and bikeSystem:FindFirstChild("BikeMenu")
        if menuInst and not dfBikeMenu then
            dfBikeMenu = dfSafeRequire(menuInst, "BikeMenu", 5)
        end
        if type(dfBikeMenu) == "table" and type(dfBikeMenu.Perform) == "function" then
            dfBikeMenu.Perform(bestBike, { BikeCommand = "Ride" })
            return
        end
        local request = bikeSystem and bikeSystem:FindFirstChild("BikeRequest")
        if not request then
            request = RS:FindFirstChild("BikeRequest", true)
        end
        if not request or type(request.FireServer) ~= "function" then
            error("BikeRequest unavailable")
        end
        request:FireServer("Ride", bestBike)
    end)
    if not okReq then
        dfMountPending = nil
        return nil, "Could not request the courier bike: " .. tostring(errReq)
    end
    bike = dfWaitRiddenBike(character, dfMountPending.deadline, aliveFn)
    if not bike then
        dfMountPending = nil
        if not aliveFn() then return nil, "cancelled" end
        return nil, "Bike mount was not acknowledged; mount it manually."
    end
    dfMountPending = nil
    dfStats.acknowledged = dfStats.acknowledged + 1
    logHist("DELIVERY", "PASS mount rider=" .. tostring(LP.UserId) .. " bike=" .. bike:GetFullName())
    return bike, character, rootPart
end

-- Tunggu rute valid dari WorkGuide (maks 12 dtk).
-- Return snapshot, note, mode atau nil, nil, nil, alasan.
local function dfWaitRoute(guide, aliveFn)
    setStage("Waiting for route")
    local deadline = os.clock() + 12
    while aliveFn() and os.clock() < deadline do
        if jobShift() ~= "Delivery" then
            return nil, nil, nil, "Delivery shift ended."
        end
        local note = lpAttr("JobShiftNote", "") or ""
        local noteLow = string.lower(tostring(note))
        local mode = nil
        if string.find(noteLow, "depot", 1, true) then
            mode = "reload"
        elseif string.find(noteLow, "parcel", 1, true) then
            mode = "delivery"
        end
        local snap = dfSnapshot(guide)
        if mode and snap and dfIsVector3(snap.Target)
            and type(snap.Points) == "table" and #snap.Points >= 2 then
            local labelLow = string.lower(tostring(snap.Label or ""))
            local depotLabel = string.find(labelLow, "reload", 1, true)
                or string.find(labelLow, "parcel co", 1, true)
                or string.find(labelLow, "depot", 1, true)
            local lastPoint = snap.Points[#snap.Points]
            if dfIsVector3(lastPoint) and dfXZDist(lastPoint, snap.Target) <= 5
                and ((mode == "reload" and depotLabel) or (mode == "delivery" and not depotLabel)) then
                return snap, note, mode
            end
        end
        task.wait(0.2)
    end
    if not aliveFn() then return nil, nil, nil, "cancelled" end
    return nil, nil, nil, "The game has not provided a delivery route."
end

local function dfRaycastParams(character, bike)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local filter = { character, bike }
    for _, name in ipairs({ "WorkGuide", "DeliveryFX", "DeliveredParcels" }) do
        local inst = Workspace:FindFirstChild(name)
        if inst then table.insert(filter, inst) end
    end
    for _, other in ipairs(Players:GetPlayers()) do
        if other.Character then table.insert(filter, other.Character) end
    end
    params.FilterDescendantsInstances = filter
    return params
end

-- Y dasar titik rute: pakai Y titik/target bila masuk akal (>20).
local function dfBaseY(point, target, refY)
    if point and point.Y > 20 then return point.Y end
    if target and target.Y > 20 then return target.Y end
    return refY - 3.0
end

-- Garis lurus fromPos -> toVec bersih dari rintangan/air/jurang?
local function dfClearPath(fromPos, toVec, target, params)
    local baseY = dfBaseY(toVec, target, fromPos.Y)
    local dest = Vector3.new(toVec.X, baseY + 3.0, toVec.Z)
    local delta = dest - fromPos
    local distXZ = dfXZDist(dest, fromPos)
    if distXZ <= 3 then return true end
    local rayDir = delta.Unit * math.max(0.5, delta.Magnitude - 2.0)
    for _, yOff in ipairs({ 1.2, 2.8 }) do
        local origin = Vector3.new(fromPos.X, fromPos.Y + yOff, fromPos.Z)
        if Workspace:Raycast(origin, rayDir, params) then
            return false
        end
    end
    if distXZ > 36 then
        local samples = math.floor(distXZ / 40)
        local startBaseY = fromPos.Y - 3.0
        for i = 1, samples do
            local t = i / (samples + 1)
            local pos = fromPos:Lerp(dest, t)
            local expectY = startBaseY + (baseY - startBaseY) * t
            local hit = Workspace:Raycast(
                Vector3.new(pos.X, expectY + 5.5, pos.Z), Vector3.new(0, -14, 0), params)
            if not hit or hit.Material == Enum.Material.Water
                or math.abs(hit.Position.Y - expectY) > 5.5 then
                return false
            end
        end
    end
    return true
end

-- Y tujuan langkah: 3 stud di atas tanah hasil raycast turun.
local function dfStepY(point, target, refY, params)
    local baseY = dfBaseY(point, target, refY)
    local topY = math.max(baseY, refY - 3.0)
    local hit = Workspace:Raycast(
        Vector3.new(point.X, topY + 5.5, point.Z), Vector3.new(0, -16, 0), params)
    if hit and hit.Material ~= Enum.Material.Water and hit.Position.Y <= topY + 2.5 then
        return hit.Position.Y + 3.0
    end
    return baseY + 3.0
end

-- Pilih titik langkah berikutnya: DIRECT / LOS#j / road#k / fallback.
local function dfPickStep(curPos, target, points, params)
    if dfXZDist(target, curPos) <= 14 or dfClearPath(curPos, target, target, params) then
        return target, "DIRECT"
    end
    for j = #points, 2, -1 do
        local point = points[j]
        if dfIsVector3(point) and dfXZDist(point, curPos) > 3
            and dfClearPath(curPos, point, target, params) then
            return point, "LOS#" .. j .. "/" .. #points
        end
    end
    for k = 2, #points do
        local point = points[k]
        if dfIsVector3(point) and dfXZDist(point, curPos) > 3 then
            local nextPoint = points[k + 1]
            local skip = false
            if dfIsVector3(nextPoint)
                and dfXZDist(nextPoint, curPos) < dfXZDist(nextPoint, point) then
                skip = true
            end
            if not skip then
                return point, "road#" .. k
            end
        end
    end
    if dfIsVector3(points[2]) then
        return points[2], "fallback"
    end
    return target, "fallback"
end

-- Satu leg rute delivery.
local function dfRunDeliveryCycle()
    local aliveFn = aliveCheck("autoDelivery")
    local guide = dfResolveGuide()
    if not guide then
        return false, "WorkGuide unavailable on this executor."
    end
    local okShift, shiftReason = ensureJobShift("Delivery", aliveFn)
    if not okShift then return false, shiftReason end

    local bike, character, rootPart = dfEnsureBike(aliveFn)
    if not bike then return false, character end
    if not aliveFn() then return false, "cancelled" end

    local snap, note, mode, routeReason = dfWaitRoute(guide, aliveFn)
    if not snap then return false, routeReason end
    local target = snap.Target
    local before = {
        tasks = jobTasks() or 0,
        earnings = jobEarnings() or 0,
        cash = balance(),
        note = note,
    }
    dfStats.attempts = dfStats.attempts + 1
    setStage(mode == "reload" and "Returning to Parcel Co." or "Delivering parcel")
    setLast("Delivery", mode == "reload" and "Returning to Parcel Co." or "Delivering parcel")
    logHist("DELIVERY", string.format("intent mode=%s target=%s stops=%d tasks=%s earnings=%s note=%s",
        mode, tostring(target), #snap.Points, tostring(before.tasks),
        tostring(before.earnings), tostring(note)))

    local function checkState()
        if not aliveFn() then return false, "cancelled" end
        if jobShift() ~= "Delivery" then return false, "Delivery shift ended." end
        if LP.Character ~= character or not rootPart.Parent then
            return false, "Your character changed."
        end
        if dfRiddenBike(character) ~= bike then
            return false, "Courier bike or rider changed."
        end
        return true
    end

    local function arrived()
        if mode == "delivery" then
            return (jobTasks() or 0) > before.tasks
                or (jobEarnings() or 0) > before.earnings
        end
        local nowNote = tostring(lpAttr("JobShiftNote", "") or "")
        if nowNote == tostring(before.note) then return false end
        if not string.find(string.lower(nowNote), "parcel", 1, true) then return false end
        local newSnap = dfSnapshot(guide)
        return newSnap ~= nil and dfIsVector3(newSnap.Target)
            and (newSnap.Target - target).Magnitude > 3
    end

    local okState, stateReason = checkState()
    if not okState then return false, stateReason end

    -- Lease steering: matikan BikeAlign selama tween rute.
    local align = rootPart:FindFirstChild("BikeAlign")
    local alignDeadline = os.clock() + 3
    while not align and aliveFn() and os.clock() < alignDeadline do
        task.wait(0.1)
        align = rootPart:FindFirstChild("BikeAlign")
    end
    if not aliveFn() then return false, "cancelled" end
    if not align or not align:IsA("AlignOrientation") then
        return false, "Bike steering is not ready."
    end
    if dfAlignLease and dfAlignLease.align ~= align then
        dfRestoreAlign()
    end
    if not dfAlignLease then
        dfAlignLease = { align = align, enabled = align.Enabled }
        local okOff, errOff = pcall(function() align.Enabled = false end)
        if not okOff or align.Enabled then
            dfAlignLease = nil
            return false, "Could not control bike facing: " .. tostring(errOff)
        end
        logHist("DELIVERY", "PASS temporary bike alignment lease acquired")
    end

    local params = dfRaycastParams(character, bike)
    local targetChanged = false
    local stepNo = 0
    local moveDeadline = os.clock() + 65

    while os.clock() < moveDeadline do
        local okNow, reasonNow = checkState()
        if not okNow then return false, reasonNow end
        if arrived() then break end
        local liveSnap = dfSnapshot(guide)
        if not liveSnap or not dfIsVector3(liveSnap.Target) then
            return false, "Delivery guide disappeared."
        end
        if (liveSnap.Target - target).Magnitude > 3 then
            targetChanged = true
            break
        end
        local points = type(liveSnap.Points) == "table" and liveSnap.Points or snap.Points
        local stepPoint, tag = dfPickStep(rootPart.Position, target, points, params)
        local destY = dfStepY(stepPoint, target, rootPart.Position.Y, params)
        local dest = Vector3.new(stepPoint.X, destY, stepPoint.Z)
        local flatDelta = Vector3.new(dest.X - rootPart.Position.X, 0, dest.Z - rootPart.Position.Z)
        local distXZ = flatDelta.Magnitude
        if distXZ <= 2 then
            if tag == "DIRECT" then break end
            task.wait(0.1)
        else
            stepNo = stepNo + 1
            local startPos = rootPart.Position
            local dir = flatDelta.Unit
            dfTravelDir = dir
            -- Putar menghadap arah jalan dulu bila perlu.
            local dot = rootPart.CFrame.LookVector:Dot(dir)
            if dot < 0.96 then
                logHist("DELIVERY", string.format("intent turn step=%d tag=%s dot=%.2f", stepNo, tag, dot))
                local turnTween = TweenService:Create(rootPart,
                    TweenInfo.new(0.06, Enum.EasingStyle.Linear),
                    { CFrame = CFrame.lookAt(startPos, startPos + dir) })
                dfTween = turnTween
                turnTween:Play()
                local turnDeadline = os.clock() + 2
                local turnArrived = false
                while turnTween.PlaybackState == Enum.PlaybackState.Playing
                    and os.clock() < turnDeadline do
                    local okTurn, reasonTurn = checkState()
                    if not okTurn then
                        dfCancelTween()
                        return false, reasonTurn
                    end
                    if arrived() then
                        dfCancelTween()
                        turnArrived = true
                        break
                    end
                    task.wait(0.02)
                end
                dfTween = nil
                if turnArrived then break end
                if not aliveFn() then
                    pcall(function() turnTween:Cancel() end)
                    return false, "cancelled"
                end
                if arrived() then break end
                if turnTween.PlaybackState ~= Enum.PlaybackState.Completed then
                    pcall(function() turnTween:Cancel() end)
                    return false, "Bike turn timed out."
                end
                local dotAfter = rootPart.CFrame.LookVector:Dot(dir)
                if dotAfter < 0.9 then
                    return false, string.format("Bike did not face the route (%.2f).", dotAfter)
                end
                logHist("DELIVERY", string.format("PASS turn step=%d dot=%.2f", stepNo, dotAfter))
            end
            -- Tween gerak ke titik langkah (~27 stud/dtk).
            local duration = math.clamp(distXZ / 27, 0.10, 20)
            logHist("DELIVERY", string.format("intent tween step=%d tag=%s distance=%.1f duration=%.1f",
                stepNo, tag, distXZ, duration))
            local moveTween = TweenService:Create(rootPart,
                TweenInfo.new(duration, Enum.EasingStyle.Linear),
                { CFrame = CFrame.lookAt(dest, dest + dir) })
            dfTween = moveTween
            moveTween:Play()
            local cutStraight = false
            local lastCutCheck = os.clock()
            local tweenDeadline = os.clock() + duration + 3
            while moveTween.PlaybackState == Enum.PlaybackState.Playing
                and os.clock() < tweenDeadline do
                local okMove, reasonMove = checkState()
                if not okMove then
                    dfCancelTween()
                    return false, reasonMove
                end
                if arrived() then
                    dfCancelTween()
                    break
                end
                local snapNow = dfSnapshot(guide)
                if snapNow and dfIsVector3(snapNow.Target)
                    and (snapNow.Target - target).Magnitude > 3 then
                    targetChanged = true
                    dfCancelTween()
                    break
                end
                if tag ~= "DIRECT" and os.clock() - lastCutCheck >= 0.22 then
                    lastCutCheck = os.clock()
                    if dfClearPath(rootPart.Position, target, target, params) then
                        cutStraight = true
                        dfCancelTween()
                        logHist("DELIVERY", "PASS mid-tween cut straight to target")
                        break
                    end
                end
                task.wait(0.05)
            end
            dfTween = nil
            if not aliveFn() then
                pcall(function() moveTween:Cancel() end)
                return false, "cancelled"
            end
            if moveTween.PlaybackState == Enum.PlaybackState.Playing then
                pcall(function() moveTween:Cancel() end)
                return false, "Movement timed out."
            end
            if not arrived() and not targetChanged and not cutStraight then
                local remaining = dfXZDist(rootPart.Position, dest)
                if moveTween.PlaybackState ~= Enum.PlaybackState.Completed or remaining > 6 then
                    return false, string.format(
                        "Bike did not reach the route point (%.1f studs away).", remaining)
                end
                logHist("DELIVERY", string.format("PASS tween step=%d remaining=%.1f", stepNo, remaining))
                if tag == "DIRECT" then break end
            end
        end
        if targetChanged or arrived() then break end
    end

    -- Verifikasi kedatangan dari attribute/note/guide (maks 10 dtk).
    local verifyDeadline = os.clock() + 10
    while not arrived() and os.clock() < verifyDeadline do
        local okVerify, reasonVerify = checkState()
        if not okVerify then return false, reasonVerify end
        task.wait(0.2)
    end
    if not arrived() then
        return false, "The game did not acknowledge arrival."
    end
    dfStats.acknowledged = dfStats.acknowledged + 1
    dfStats.succeeded = dfStats.succeeded + 1
    logHist("DELIVERY", string.format(
        "PASS mode=%s tasks=%s->%s earnings=%s->%s cash=%s->%s note=%s",
        mode, tostring(before.tasks), tostring(jobTasks()),
        tostring(before.earnings), tostring(jobEarnings()),
        tostring(before.cash), tostring(balance()),
        tostring(lpAttr("JobShiftNote", ""))))
    setLast("Delivery", "PASS " .. mode .. " tasks=" .. tostring(jobTasks())
        .. " earnings=" .. tostring(jobEarnings()))
    return true
end

local function dfStopDelivery(reason)
    dfCancelTween()
    dfRestoreAlign()
    dfTravelDir = nil
    logHist("DELIVERY", "stop cleanup tween/orientation" .. (reason and (" reason=" .. tostring(reason)) or ""))
end

registerFeature("autoDelivery", {
    label = "Auto Delivery",
    tab = "Delivery",
    priority = 90,
    watchdog = 240,
    runCycle = dfRunDeliveryCycle,
    stop = dfStopDelivery,
    onEnable = function()
        task.spawn(dfResolveGuide)
    end,
})

-- ============================================================
-- FISHING
-- ============================================================
local dfFishEvent = nil
local dfFishEventConn = nil
local dfFishUI = nil
local dfFishUiRetryAt = 0
local dfPendingStart = nil -- {spot=, deadline=, cancelled=, cancelledAt=, acknowledged=, stopAfterStartSent=}
local dfPreferredSpot = nil
local dfCycle = nil
local dfControlConn = nil
local dfReelHeld = false
local dfReelActive = false
local dfActionLabel = nil
local dfStrayHookAt = 0

local function dfFishFire(...)
    if not dfFishEvent then return false, "fishing event missing" end
    local args = { ... }
    return pcall(function()
        dfFishEvent:FireServer(unpack(args))
    end)
end

-- Lepas reel + putus koneksi kontrol fight. Dideklarasikan awal
-- karena dipakai event handler.
local dfSetReelHeld -- forward declaration
local function dfStopReelControl()
    if dfControlConn then
        local conn = dfControlConn
        dfControlConn = nil
        pcall(function() conn:Disconnect() end)
    end
    if dfReelActive or dfReelHeld then
        dfReelActive = false
        if dfSetReelHeld then
            pcall(dfSetReelHeld, false)
        end
        dfReelHeld = false
    end
end

local function dfTryHook(cycle, source)
    if not featureEnabled("autoFish") or not dfFishEvent then
        return false
    end
    local now = os.clock()
    if not cycle then
        -- Stray hook (bite di luar cycle), throttle 0.35 dtk.
        if now - dfStrayHookAt < 0.35 then return false end
        dfStrayHookAt = now
        dfStats.hookAttempts = dfStats.hookAttempts + 1
        logHist("FISH", "intent hook source=" .. tostring(source or "stray") .. " (stray)")
        local okHook = dfFishFire("Hook")
        return okHook
    end
    if cycle.fightAt or cycle.caught or cycle.lost then return false end
    if cycle.lastHookAt and (now - cycle.lastHookAt) < 0.28 then return false end
    if (cycle.hookAttempts or 0) >= 4 then return false end
    cycle.hookSent = true
    cycle.hookAttempts = (cycle.hookAttempts or 0) + 1
    cycle.lastHookAt = now
    cycle.biteAt = cycle.biteAt or now
    dfStats.hookAttempts = dfStats.hookAttempts + 1
    logHist("FISH", string.format("intent hook source=%s attempt=%d",
        tostring(source or "event"), cycle.hookAttempts))
    local okHook, errHook = dfFishFire("Hook")
    if not okHook then
        cycle.error = "Could not hook fish: " .. tostring(errHook)
        return false
    end
    return true
end

local function dfOnFishingEvent(name, first, second)
    if name == "Started" and dfIsInstance(second, "BasePart")
        and CollectionService:HasTag(second, "FishingSpot") then
        dfPreferredSpot = second
        Env.__roburbiaPreferredFishSpot = second
        local pending = dfPendingStart
        if pending and pending.spot == second then
            pending.acknowledged = true
            if pending.cancelled and not pending.stopAfterStartSent then
                pending.stopAfterStartSent = true
                dfFishFire("Stop")
            end
        end
    elseif name == "Stopped" then
        if dfPendingStart and dfPendingStart.cancelled then
            dfPendingStart = nil
        end
    end
    local cycle = dfCycle
    if not featureEnabled("autoFish") then return end
    if not cycle then
        if name == "Bite" then
            dfTryHook(nil, "stray-event")
        end
        return
    end
    if name == "Bobber" then
        cycle.bobber = true
        cycle.bobberAt = os.clock()
        logHist("FISH", "PASS server placed the bobber")
    elseif name == "Bite" then
        if not cycle.fightAt and not cycle.caught and not cycle.lost then
            local now = os.clock()
            if not cycle.biteAt or (now - cycle.biteAt) > 1.5 then
                cycle.hookSent = false
                cycle.hookAttempts = 0
                cycle.lastHookAt = 0
            end
            cycle.biteAt = now
            dfTryHook(cycle, "event")
        end
    elseif name == "Missed" then
        cycle.hookSent = false
        cycle.biteAt = nil
        cycle.hookAttempts = 0
        cycle.lastHookAt = 0
        dfStats.missedBites = dfStats.missedBites + 1
        logHist("FISH", "WARN server reported Missed bite; re-armed hook for next bite")
    elseif name == "Fight" then
        cycle.fightAt = os.clock()
        cycle.biteAt = nil
        logHist("FISH", "PASS server started the fight")
        setLast("Fishing", "Fight")
    elseif name == "Caught" then
        cycle.caught = true
        cycle.paid = type(first) == "table" and first.Paid or nil
        dfStopReelControl()
    elseif name == "Lost" then
        cycle.lost = true
        dfStopReelControl()
    elseif name == "Stopped" then
        cycle.error = "fishing-stopped"
        dfStopReelControl()
    end
end

-- Resolve + connect event fishing sekali (re-connect bila instance ganti).
local function dfResolveFishEvent()
    local system = RS:FindFirstChild("FishingSystem")
    local event = system and system:FindFirstChild("Event")
    if not event then return nil end
    if dfFishEvent ~= event then
        if dfFishEventConn then
            pcall(function() dfFishEventConn:Disconnect() end)
            dfFishEventConn = nil
        end
        -- Putus handler instance script sebelumnya (re-execute).
        if Env.__L2RoburbiaFishConn then
            pcall(function() Env.__L2RoburbiaFishConn:Disconnect() end)
            Env.__L2RoburbiaFishConn = nil
        end
        dfFishEvent = event
        dfFishEventConn = event.OnClientEvent:Connect(dfOnFishingEvent)
        Env.__L2RoburbiaFishConn = dfFishEventConn
        logHist("FISH", "PASS fishing event connected")
    end
    return dfFishEvent
end

local function dfSpotUsable(spot, rootPart)
    local spotsFolder = Workspace:FindFirstChild("FishingSpots")
    if not dfIsInstance(spot, "BasePart") or not spotsFolder
        or not spot:IsDescendantOf(spotsFolder)
        or not CollectionService:HasTag(spot, "FishingSpot")
        or (spot.Position - rootPart.Position).Magnitude > 5.5 then
        return false
    end
    local owner = attr(spot, "OwnerUserId")
    if type(owner) == "number" and owner ~= 0 and owner ~= LP.UserId then
        return false
    end
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= LP and other.Character then
            local otherRoot = other.Character:FindFirstChild("HumanoidRootPart")
            if otherRoot and (otherRoot.Position - spot.Position).Magnitude < 5 then
                return false
            end
        end
    end
    return true
end

local function dfHudActive()
    local gui = LP:FindFirstChild("PlayerGui")
    local hud = gui and gui:FindFirstChild("FishingHUD")
    if not hud then return false end
    if hud:IsA("LayerCollector") and hud.Enabled == false then
        return false
    end
    return true
end

local function dfHookPromptActive()
    local gui = LP:FindFirstChild("PlayerGui")
    if not gui then return false end
    if gui:FindFirstChild("FishingBite") ~= nil then
        return true
    end
    local hud = gui:FindFirstChild("FishingHUD")
    if not hud or (hud:IsA("LayerCollector") and hud.Enabled == false) then
        dfActionLabel = nil
        return false
    end
    local label = dfActionLabel
    if not (label and label.Parent and label:IsDescendantOf(hud)) then
        local action = hud:FindFirstChild("Action", true)
        label = nil
        if action then
            if action:IsA("TextButton") or action:IsA("TextLabel") then
                label = action
            else
                label = action:FindFirstChildWhichIsA("TextLabel", true)
                    or action:FindFirstChildWhichIsA("TextButton", true)
            end
        end
        dfActionLabel = label
    end
    if label and label.Parent then
        local text = string.upper(tostring(label.Text or ""))
        if string.find(text, "HOOK", 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function dfWaitFishStopped(character, maxWait, aliveFn)
    local deadline = os.clock() + (maxWait or 1.5)
    while aliveFn() and LP.Character == character and os.clock() < deadline do
        if attr(character, "FishState") == nil and not dfHudActive() then
            return true
        end
        task.wait(0.08)
    end
    return attr(character, "FishState") == nil
end

-- Pastikan sesi fishing aktif di spot. Return character atau nil, alasan.
local function dfEnsureFishing(aliveFn)
    local okShift, shiftReason = ensureJobShift("Fisher", aliveFn)
    if not okShift then return nil, shiftReason end
    local character, rootPart, humanoid = char(), root(), hum()
    if not character or not rootPart or not humanoid or humanoid.Health <= 0 then
        return nil, "Your character is unavailable."
    end
    if jobShift() ~= "Fisher" then
        return nil, "Fisher shift ended."
    end
    if attr(character, "FishState") ~= nil
        and lpAttr("FishingActive") == true and dfHudActive() then
        dfPendingStart = nil
        return character
    end
    local pending = dfPendingStart
    if pending then
        local settleAt
        if pending.cancelled then
            settleAt = math.min((pending.cancelledAt or os.clock()) + 2.5,
                pending.deadline or os.clock())
        else
            settleAt = pending.deadline or 0
        end
        if pending.cancelled or os.clock() >= settleAt then
            setStage("Finishing previous fishing start")
            while aliveFn() and dfPendingStart == pending and os.clock() < settleAt do
                task.wait(0.1)
            end
            if not aliveFn() then return nil, "cancelled" end
            if dfPendingStart == pending then
                dfPendingStart = nil
            end
            pending = dfPendingStart
        end
    end
    if not pending then
        local spot = dfPreferredSpot or Env.__roburbiaPreferredFishSpot
        if not dfSpotUsable(spot, rootPart) then
            local spotsFolder = Workspace:FindFirstChild("FishingSpots")
            local bestSpot, bestDist = nil, math.huge
            if spotsFolder then
                for _, cand in ipairs(spotsFolder:GetChildren()) do
                    if cand:IsA("BasePart") and CollectionService:HasTag(cand, "FishingSpot") then
                        local owner = attr(cand, "OwnerUserId")
                        local free = not (type(owner) == "number" and owner ~= 0
                            and owner ~= LP.UserId)
                        if free then
                            for _, other in ipairs(Players:GetPlayers()) do
                                if other ~= LP and other.Character then
                                    local otherRoot = other.Character:FindFirstChild("HumanoidRootPart")
                                    if otherRoot and (otherRoot.Position - cand.Position).Magnitude < 5 then
                                        free = false
                                        break
                                    end
                                end
                            end
                        end
                        if free then
                            local dist = (cand.Position - rootPart.Position).Magnitude
                            if dist <= 80 and dist < bestDist then
                                bestSpot, bestDist = cand, dist
                            end
                        end
                    end
                end
            end
            if bestSpot then
                if bestDist > 4.5 then
                    setStage("Walking to pier spot")
                    setLast("Fishing", "Walking to pier spot")
                    logHist("FISH", string.format("intent walk to spot=%s distance=%.1f",
                        bestSpot:GetFullName(), bestDist))
                    walkNear(bestSpot.Position, 3.8, 10, aliveFn)
                    if not aliveFn() then return nil, "cancelled" end
                    character, rootPart, humanoid = char(), root(), hum()
                    if not character or not rootPart or not humanoid or humanoid.Health <= 0 then
                        return nil, "Your character is unavailable."
                    end
                end
                if dfSpotUsable(bestSpot, rootPart) then
                    spot = bestSpot
                    dfPreferredSpot = spot
                    Env.__roburbiaPreferredFishSpot = spot
                end
            end
            if not dfSpotUsable(spot, rootPart) then
                return nil, "No free pier fishing spot nearby."
            end
        end
        pending = { spot = spot, deadline = os.clock() + 12, cancelled = false }
        dfPendingStart = pending
        logHist("FISH", string.format("intent start spot=%s distance=%.1f",
            spot:GetFullName(), (spot.Position - rootPart.Position).Magnitude))
        local okStart, errStart = dfFishFire("Start", spot, false)
        if not okStart then
            dfPendingStart = nil
            return nil, "Could not start fishing: " .. tostring(errStart)
        end
    end
    while aliveFn() and LP.Character == character and os.clock() < pending.deadline do
        if pending.acknowledged and attr(character, "FishState") ~= nil
            and lpAttr("FishingActive") == true then
            dfPendingStart = nil
            logHist("FISH", "PASS server acknowledged the selected fishing spot")
            return character
        end
        task.wait(0.1)
    end
    if not aliveFn() then return nil, "cancelled" end
    if dfPendingStart == pending then
        dfPendingStart = nil
    end
    dfPreferredSpot = nil
    return nil, "Fishing start was not acknowledged."
end

-- Tahan/lepas reel: modul UI game dulu, fallback firesignal tombol HUD.
dfSetReelHeld = function(held)
    held = held == true
    local ui = dfFishUI
    if type(ui) ~= "table" or type(ui.Holding) ~= "function" then
        local now = os.clock()
        if now >= dfFishUiRetryAt then
            dfFishUiRetryAt = now + 5
            local system = RS:FindFirstChild("FishingSystem")
            local uiInst = system and system:FindFirstChild("UI")
            local mod = dfSafeRequire(uiInst, "Fishing.UI", 2)
            if type(mod) == "table" and type(mod.Holding) == "function" then
                dfFishUI = mod
                ui = mod
            end
        end
    end
    if type(ui) == "table" and type(ui.Holding) == "function" then
        local okHold = pcall(function() ui.Holding(held) end)
        if okHold then
            dfReelHeld = held
            return true
        end
    end
    if type(firesignal) == "function" then
        local gui = LP:FindFirstChild("PlayerGui")
        local hud = gui and gui:FindFirstChild("FishingHUD")
        local action = hud and hud:FindFirstChild("Action", true)
        if action and not action:IsA("GuiButton") then
            action = action:FindFirstChildWhichIsA("GuiButton", true)
        end
        if action and action:IsA("GuiButton") then
            local signal = held and action.MouseButton1Down or action.MouseButton1Up
            local okSignal, errSignal = pcall(firesignal, signal)
            if okSignal then
                dfReelHeld = held
                return true
            end
            return false, tostring(errSignal)
        end
    end
    return false, "Reel control unavailable"
end

-- Kontrol reel RenderStepped selama fight. Return true bila jalan.
local function dfStartReelControl(cycle, character)
    local gui = LP:FindFirstChild("PlayerGui")
    local hud = gui and gui:FindFirstChild("FishingHUD")
    local fight = hud and hud:FindFirstChild("Fight")
    local water = fight and fight:FindFirstChild("Water")
    local bar = water and water:FindFirstChild("Bar")
    local fish = water and water:FindFirstChild("Fish")
    if not bar or not fish then return false end
    local prevErr, prevAt = nil, nil
    local held = false
    cycle.samples, cycle.switches = 0, 0
    cycle.controlStarted = true
    dfReelActive = true
    logHist("FISH", "intent tracking the fish and reel bar")
    dfControlConn = RunService.RenderStepped:Connect(function()
        if not featureEnabled("autoFish") or LP.Character ~= character
            or not bar.Parent or not fish.Parent then
            dfStopReelControl()
            return
        end
        local now = os.clock()
        local barCenterY = bar.Position.Y.Offset + bar.Size.Y.Offset / 2
        local err = barCenterY - fish.Position.Y.Offset
        local velocity = 0
        if prevAt then
            local dt = math.clamp(now - prevAt, 0.016, 0.15)
            velocity = math.clamp((err - prevErr) / dt, -420, 420)
        end
        prevErr, prevAt = err, now
        local wantHeld = (err + velocity * 0.14) > 0
        if wantHeld ~= held then
            held = wantHeld
            cycle.switches = cycle.switches + 1
            local okReel, errReel = dfSetReelHeld(held)
            if not okReel then
                cycle.error = "Reel control failed: " .. tostring(errReel)
            end
        end
        cycle.samples = cycle.samples + 1
    end)
    return true
end

-- Satu siklus cast -> catch.
local function dfRunFishingCycle()
    local aliveFn = aliveCheck("autoFish")
    if not dfResolveFishEvent() then
        return false, "Fishing system still loading — retry in a moment."
    end
    local character, ensureReason = dfEnsureFishing(aliveFn)
    if not character then return false, ensureReason end

    setStage("Waiting to cast")
    setLast("Fishing", "Waiting to cast")
    local waitDeadline = os.clock() + 14
    while aliveFn() and LP.Character == character and os.clock() < waitDeadline do
        local state = attr(character, "FishState")
        if state == "Idle" or state == nil then break end
        if state == "Bite" or dfHookPromptActive() then
            dfTryHook(nil, state == "Bite" and "precycle-attr" or "precycle-hud")
        end
        task.wait(0.08)
    end
    if not aliveFn() then return false, "cancelled" end
    if LP.Character ~= character or jobShift() ~= "Fisher" then
        return false, "Fisher shift or character changed."
    end
    if attr(character, "FishState") ~= "Idle" then
        dfFishFire("Stop")
        dfWaitFishStopped(character, 1.5, aliveFn)
        logHist("FISH", "WARN FishState bukan Idle sebelum cast; sesi di-reset")
        return false, "fishing-reset"
    end

    local before = {
        tasks = jobTasks() or 0,
        earnings = jobEarnings() or 0,
        cash = balance(),
    }
    local cycle = {
        before = before, castAt = os.clock(), hookSent = false,
        hookAttempts = 0, lastHookAt = 0, biteAt = nil,
        castRetries = 0, samples = 0, switches = 0,
    }
    dfCycle = cycle
    dfStats.attempts = dfStats.attempts + 1
    setStage("Fishing")
    setLast("Fishing", "Fishing")
    logHist("FISH", string.format("intent cast power=0.08 tasks=%s earnings=%s cash=%s",
        tostring(before.tasks), tostring(before.earnings), tostring(before.cash)))
    local okCast, errCast = dfFishFire("Cast", 0.08)
    if not okCast then
        dfCycle = nil
        return false, "Could not cast: " .. tostring(errCast)
    end

    local deadline = os.clock() + 45
    local fightDeadlineSet = false
    local biteExtended = false
    local caughtAt = nil
    while aliveFn() and LP.Character == character
        and jobShift() == "Fisher" and os.clock() < deadline do
        if cycle.error then
            dfStopReelControl()
            dfCycle = nil
            return false, cycle.error
        end
        if cycle.lost then
            dfStopReelControl()
            dfCycle = nil
            logHist("FISH", "WARN fish lost")
            setLast("Fishing", "Fish lost")
            return false, "fish-lost"
        end
        local state = attr(character, "FishState")
        if state == nil and not cycle.caught and not cycle.lost
            and (os.clock() - cycle.castAt) >= 2.0 then
            dfStopReelControl()
            dfCycle = nil
            return false, "fishing-stopped"
        end
        if not cycle.fightAt and not cycle.caught and not cycle.lost then
            local hudPrompt = dfHookPromptActive()
            local now = os.clock()
            local inBiteWindow = cycle.biteAt ~= nil and (now - cycle.biteAt) <= 1.45
            if state == "Bite" or hudPrompt or inBiteWindow then
                if cycle.biteAt and not biteExtended and now >= (deadline - 2) then
                    biteExtended = true
                    deadline = deadline + 6
                end
                local source = "retry"
                if state == "Bite" then
                    source = "attr"
                elseif hudPrompt then
                    source = "hud"
                end
                dfTryHook(cycle, source)
            elseif cycle.hookSent and state == "Wait" and cycle.biteAt
                and (now - cycle.biteAt) > 1.6 then
                cycle.hookSent = false
                cycle.biteAt = nil
                cycle.hookAttempts = 0
                cycle.lastHookAt = 0
                logHist("FISH", "WARN bite window elapsed in FishState=Wait; re-armed hook for next bite")
            elseif not cycle.bobber and state == "Idle"
                and (now - cycle.castAt) >= 3.5 and (cycle.castRetries or 0) < 2 then
                cycle.castRetries = (cycle.castRetries or 0) + 1
                cycle.castAt = now
                logHist("FISH", string.format(
                    "WARN no Bobber after 3.5s in Idle; recasting attempt=%d", cycle.castRetries))
                dfFishFire("Cast", 0.08)
            end
        end
        if cycle.fightAt and not fightDeadlineSet then
            fightDeadlineSet = true
            deadline = math.max(deadline, os.clock() + 32)
        end
        if cycle.fightAt and not cycle.controlStarted and not cycle.caught then
            if not dfStartReelControl(cycle, character)
                and os.clock() - cycle.fightAt > 4 then
                dfCycle = nil
                return false, "Fishing reel controls are unavailable."
            end
        end
        if cycle.caught then
            if not caughtAt then
                caughtAt = os.clock()
                deadline = math.max(deadline, caughtAt + 4.0)
            end
            local nowTasks = jobTasks() or 0
            local nowEarnings = jobEarnings() or 0
            local confirmed = nowTasks > before.tasks
                or nowEarnings > before.earnings
                or (os.clock() - caughtAt >= 2.2 and (state == "Idle" or state == "Land"))
            if confirmed then
                dfStopReelControl()
                dfCycle = nil
                dfStats.acknowledged = dfStats.acknowledged + 1
                dfStats.succeeded = dfStats.succeeded + 1
                dfStats.catches = dfStats.catches + 1
                logHist("FISH", string.format(
                    "PASS tasks=%s->%s earnings=%s->%s cash=%s->%s paid=%s samples=%d switches=%d",
                    tostring(before.tasks), tostring(nowTasks),
                    tostring(before.earnings), tostring(nowEarnings),
                    tostring(before.cash), tostring(balance()),
                    tostring(cycle.paid), cycle.samples, cycle.switches))
                setLast("Fishing", "Caught paid=" .. tostring(cycle.paid)
                    .. " earnings=" .. tostring(nowEarnings))
                return true
            end
        end
        task.wait(0.05)
    end

    dfStopReelControl()
    dfCycle = nil
    if not aliveFn() then return false, "cancelled" end
    if LP.Character ~= character or jobShift() ~= "Fisher" then
        return false, "Fisher shift or character changed."
    end
    dfFishFire("Stop")
    dfWaitFishStopped(character, 1.5, aliveFn)
    return false, "The game did not confirm a catch."
end

local function dfStopFishing(reason)
    dfStopReelControl()
    local pending = dfPendingStart
    if pending and not pending.cancelled then
        pending.cancelled = true
        pending.cancelledAt = pending.cancelledAt or os.clock()
    end
    local character = char()
    local inSession = character and attr(character, "FishState") ~= nil
    if dfFishEvent and (inSession or pending) then
        dfFishFire("Stop")
    end
    dfCycle = nil
    logHist("FISH", "stop cleanup reel/session" .. (reason and (" reason=" .. tostring(reason)) or ""))
end

registerFeature("autoFish", {
    label = "Auto Fish",
    tab = "Fishing",
    priority = 20,
    watchdog = 150,
    runCycle = dfRunFishingCycle,
    stop = dfStopFishing,
    onEnable = function()
        task.spawn(dfResolveFishEvent)
    end,
})

]===])

runFragment("b_diner_florist_toymaker", [===[
-- ============================================================
-- Fragment B: Diner Cook + Florist + Toymaker (L2Roburbia)
-- Ditulis sendiri dari spec fungsional JUSTIPLAY Roburbia.
-- Bergantung pada core sesuai IMPL_API.md; jangan definisikan
-- ulang nama core. Semua nama lokal berprefix diner/florist/toy/b.
-- ============================================================

-- ===================== helper bersama =====================

local function bCsvCounts(text)
    local counts = {}
    if type(text) == "string" and text ~= "" then
        for item in string.gmatch(text, "[^,]+") do
            counts[item] = (counts[item] or 0) + 1
        end
    end
    return counts
end

local function bCsvList(text)
    local list = {}
    if type(text) == "string" and text ~= "" then
        for item in string.gmatch(text, "[^,]+") do
            table.insert(list, item)
        end
    end
    return list
end

local function bWaitActive(checkFn, seconds)
    local deadline = os.clock() + seconds
    while checkFn() and os.clock() < deadline do
        task.wait(math.min(0.04, math.max(0.01, deadline - os.clock())))
    end
    return checkFn()
end

-- Poll verifikasi setelah FireServer. Return true, atau false+reason.
-- getRefusal() -> tabel {reason=..., at=...} atau nil.
local function bConfirm(checkFn, activeFn, window, poll, getRefusal, firedAt)
    local deadline = os.clock() + window
    while activeFn() and os.clock() < deadline do
        if checkFn() then
            return true
        end
        local refusal = getRefusal()
        if refusal and refusal.at >= firedAt then
            return false, refusal.reason
        end
        task.wait(poll)
    end
    if checkFn() then
        return true
    end
    if not activeFn() then
        return false, "cancelled"
    end
    local refusal = getRefusal()
    if refusal and refusal.at >= firedAt then
        return false, refusal.reason
    end
    return false, "unconfirmed"
end

local function bPackArgs(...)
    return { n = select("#", ...), ... }
end

-- Resolve folder job di ReplicatedStorage + require config (timeout 3 dtk).
-- Return ctx {folder, config, remote, state} atau nil.
local function bResolveJob(folderName, configName)
    local folder = RS:FindFirstChild(folderName)
    if not folder then return nil end
    local configModule = folder:FindFirstChild(configName)
    local remote = folder:FindFirstChild("Remote")
    local state = folder:FindFirstChild("State")
    if not configModule or not remote or not state then return nil end
    local config = nil
    local done = false
    task.spawn(function()
        local ok, result = pcall(require, configModule)
        if ok and type(result) == "table" then
            config = result
        end
        done = true
    end)
    waitUntil(function() return done end, 3, 0.05)
    if not config or type(config.Frame) ~= "function" then return nil end
    return { folder = folder, config = config, remote = remote, state = state }
end

local function bFrameOf(config)
    local ok, frame = pcall(config.Frame)
    if ok and frame and frame.Position and frame.PointToObjectSpace then
        return frame
    end
    return nil
end

local function bCharAlive()
    local character = char()
    local rootPart = root()
    local humanoid = hum()
    if not character or not rootPart or not humanoid or humanoid.Health <= 0 then
        return nil, nil, nil
    end
    return character, rootPart, humanoid
end

-- ============================================================
-- DINER COOK
-- ============================================================

local dinerCtx = nil
local dinerConnectedRemote = nil
local dinerLastRefusal = nil
local dinerLastMark = nil
local dinerStats = { attempts = 0, served = 0, tips = 0 }
local dinerActive = aliveCheck("autoCook")

local function dinerOnEvent(kind, arg1, arg2)
    if kind == "Refused" then
        dinerLastRefusal = { reason = tostring(arg1), arg2 = arg2, at = os.clock() }
        if dinerActive() then logHist("DINER", "Refused reason=" .. tostring(arg1)) end
    elseif kind == "Mark" then
        dinerLastMark = { slot = arg1, grade = tostring(arg2), at = os.clock() }
        if dinerActive() then logHist("DINER", "Mark slot=" .. tostring(arg1) .. " grade=" .. tostring(arg2)) end
    end
end

local function dinerResolve()
    if dinerCtx and dinerCtx.remote and dinerCtx.remote.Parent
        and dinerCtx.orders and dinerCtx.orders.Parent
        and dinerCtx.slots and dinerCtx.slots.Parent then
        return dinerCtx
    end
    local ctx = bResolveJob("DinerJob", "DinerConfig")
    if not ctx then return nil end
    local cfg = ctx.config
    if not (cfg.FloorY and cfg.CookZone and cfg.Counter and cfg.Scrap and cfg.Pans
        and cfg.Bins and cfg.Stools and cfg.Slots and cfg.Items and cfg.Dishes
        and cfg.TrayMax and cfg.Perfect and cfg.Window and cfg.Scorch) then
        return nil
    end
    ctx.orders = ctx.state:FindFirstChild("Orders")
    ctx.slots = ctx.state:FindFirstChild("Slots")
    if not ctx.orders or not ctx.slots then return nil end
    if dinerConnectedRemote ~= ctx.remote then
        dinerConnectedRemote = ctx.remote
        ctx.remote.OnClientEvent:Connect(dinerOnEvent)
    end
    dinerCtx = ctx
    logHist("DINER", "PASS resolve DinerJob config+remote+state")
    return ctx
end

local function dinerParseHold(config, holdText)
    if type(holdText) ~= "string" or holdText == "" then
        return nil, nil, 0, {}, {}
    end
    local mode, body, rest = string.match(holdText, "^(%w+)|([^|]*)|?(.*)$")
    if mode == "Raw" and config.Items[body] then
        return "Raw", body, tonumber(rest) or 1, {}, {}
    elseif mode == "Tray" then
        local items, counts = {}, {}
        for item in string.gmatch(body or "", "[^,]+") do
            if config.Items[item] then
                table.insert(items, item)
                counts[item] = (counts[item] or 0) + 1
            end
        end
        return "Tray", nil, #items, items, counts
    end
    return nil, nil, 0, {}, {}
end

-- Timing masak satu item di slot. Return tabel atau nil bila kind tak dikenal.
local function dinerSlotTiming(config, kind, placedAt, flipAt, serverNow)
    local item = config.Items[kind]
    if not item then return nil end
    local readyAt, stage
    if item.Side1 and not flipAt then
        readyAt = placedAt + item.Side1
        stage = "Side1"
    elseif item.Side1 then
        readyAt = flipAt + (item.Side2 or 0)
        stage = "Side2"
    else
        readyAt = placedAt + (item.Cook or 0)
        stage = "Cook"
    end
    local over = serverNow - readyAt
    local phase = "Cooking"
    if over >= 0 then
        if over <= config.Perfect then
            phase = "Perfect"
        elseif over <= config.Window then
            phase = "Good"
        elseif over <= config.Window + config.Scorch then
            phase = "Late"
        else
            phase = item.Auto and "Perfect" or "Burnt"
        end
    end
    return { stage = stage, ready = readyAt, over = over, phase = phase, auto = item.Auto == true }
end

-- Apakah rawKind boleh ditaruh di slot berstation slotKind; hasil kind-nya apa.
local function dinerSlotMatch(config, slotKind, rawKind)
    local item = config.Items[rawKind]
    if not item then return false, nil end
    if item.Station == slotKind then
        return true, rawKind
    end
    if item.Also and item.Also[slotKind] then
        return true, item.Also[slotKind]
    end
    return false, nil
end

-- Teleport snap di dalam cook zone. Return false bila fitur dimatikan.
local function dinerSnap(ctx, rootPart, lx, lz, faceX, faceZ, maxObjDist)
    local config = ctx.config
    local frame = bFrameOf(config)
    if not frame then return false end
    local targetX = math.clamp(lx, config.CookZone.X0 + 0.8, config.CookZone.X1 - 0.8)
    local targetZ = math.clamp(lz, config.CookZone.Z0 + 0.5, 10.35)
    local localPos = frame:PointToObjectSpace(rootPart.Position)
    local distStand = Vector2.new(localPos.X - targetX, localPos.Z - targetZ).Magnitude
    local distFace = faceX and Vector2.new(localPos.X - faceX, localPos.Z - faceZ).Magnitude or 999
    local insideZone = localPos.X >= config.CookZone.X0 and localPos.X <= config.CookZone.X1
        and localPos.Z >= config.CookZone.Z0 and localPos.Z <= config.CookZone.Z1
        and math.abs(localPos.Y - (config.FloorY + 3)) <= 2.5
    if insideZone and (distStand <= 0.75 or (maxObjDist and distFace <= maxObjDist)) then
        return true
    end
    local standWorld = frame * Vector3.new(targetX, config.FloorY + 3, targetZ)
    local faceWorld
    if faceX then
        faceWorld = frame * Vector3.new(faceX, config.FloorY + 3, faceZ)
    else
        faceWorld = standWorld + Vector3.new(0, 0, -1)
    end
    rootPart.AssemblyLinearVelocity = Vector3.zero
    rootPart.CFrame = CFrame.lookAt(standWorld, Vector3.new(faceWorld.X, standWorld.Y, faceWorld.Z))
    return bWaitActive(dinerActive, distStand <= 4.5 and 0.30 or 0.50)
end

-- Fire aksi diner: maks 2 attempt, attempt 2 khusus retry setelah TooFar.
local function dinerFire(ctx, rootPart, actionName, intent, lx, lz, faceX, faceZ, maxObjDist, checkFn, ...)
    local args = bPackArgs(...)
    logHist("DINER", actionName .. " intent " .. intent)
    for attempt = 1, 2 do
        if not dinerActive() then return false, "cancelled" end
        local isRetry = attempt == 2
        if not dinerSnap(ctx, rootPart, lx, lz, faceX, faceZ, isRetry and nil or maxObjDist) then
            return false, "cancelled"
        end
        if isRetry and not bWaitActive(dinerActive, 0.25) then
            return false, "cancelled"
        end
        dinerLastRefusal = nil
        local firedAt = os.clock()
        local ok, fireErr = pcall(function()
            ctx.remote:FireServer(unpack(args, 1, args.n))
        end)
        if not ok then
            logHist("DINER", actionName .. " FAIL fire error " .. tostring(fireErr))
            return false, tostring(fireErr)
        end
        local confirmed, reason = bConfirm(checkFn, dinerActive, 0.9, 0.04,
            function() return dinerLastRefusal end, firedAt)
        if confirmed then
            logHist("DINER", actionName .. " PASS " .. intent
                .. string.format(" tasks=%s earnings=%s balance=%s",
                    tostring(jobTasks()), tostring(jobEarnings()), tostring(balance())))
            return true
        end
        if reason == "TooFar" and attempt == 1 then
            logHist("DINER", actionName .. " retrying after TooFar settle")
        elseif reason == "TooFar" then
            logHist("DINER", actionName .. " FAIL TooFar " .. intent)
            return false, "TooFar"
        elseif reason == "cancelled" then
            return false, "cancelled"
        elseif reason ~= "unconfirmed" then
            logHist("DINER", actionName .. " FAIL refused:" .. tostring(reason) .. " " .. intent)
            return false, "refused:" .. tostring(reason)
        else
            logHist("DINER", actionName .. " FAIL unconfirmed " .. intent)
            return false, "unconfirmed"
        end
    end
    return false, "TooFar"
end

local function dinerGrabStand(config, grabKind)
    if grabKind == "Coffee" or grabKind == "Shake" or grabKind == "Pie" then
        local bin = config.Bins[grabKind]
        return bin.X, math.min(bin.Z - 1.9, 10.35), bin.X, bin.Z, 2.2
    end
    return config.Pans.X, config.Pans.Z - 1.2, config.Pans.X, config.Pans.Z, 2.1
end

local function dinerCycle()
    local ctx = dinerResolve()
    if not ctx then
        return false, "Diner system still loading — retry in a moment."
    end
    local config = ctx.config
    local shiftOk, shiftReason = ensureJobShift("Diner", dinerActive)
    if not shiftOk then
        return false, shiftReason
    end
    setStage("Cooking")
    local deadline = os.clock() + 12
    while dinerActive() and os.clock() < deadline do
        if jobShift() ~= "Diner" then
            return false, "Diner shift ended."
        end
        local character, rootPart = bCharAlive()
        if not character then
            return false, "Your character is unavailable."
        end
        setStage("Cooking")
        local serverNow = Workspace:GetServerTimeNow()
        local holdText = attr(character, "DinerHold")
        local holdMode, holdKind, holdCount, trayItems, trayCounts =
            dinerParseHold(config, holdText)

        -- Baca order
        local seated, cooking, tips = {}, {}, {}
        local totalNeed = {}
        for _, orderInst in ipairs(ctx.orders:GetChildren()) do
            local orderId = tonumber(orderInst.Name)
            local state = attr(orderInst, "State")
            local seat = attr(orderInst, "Seat")
            local dish = attr(orderInst, "Dish")
            if orderId and seat and config.Stools[seat] then
                if state == "Seated" then
                    table.insert(seated, { id = orderId, inst = orderInst, seat = seat,
                        seatedAt = attr(orderInst, "SeatedAt", 0) })
                elseif state == "Tip" then
                    table.insert(tips, { id = orderId, inst = orderInst, seat = seat })
                elseif state == "Cooking" and dish and config.Dishes[dish] then
                    local need, needTotal = {}, 0
                    for _, item in ipairs(config.Dishes[dish].Items) do
                        need[item] = (need[item] or 0) + 1
                        needTotal = needTotal + 1
                    end
                    for gotItem in string.gmatch(attr(orderInst, "Got", ""), "[^,]+") do
                        if (need[gotItem] or 0) > 0 then
                            need[gotItem] = need[gotItem] - 1
                            needTotal = needTotal - 1
                        end
                    end
                    for item, cnt in pairs(need) do
                        if cnt > 0 then
                            totalNeed[item] = (totalNeed[item] or 0) + cnt
                        end
                    end
                    local orderDeadline = attr(orderInst, "SeatedAt", serverNow)
                        + attr(orderInst, "Patience", 120)
                    table.insert(cooking, { id = orderId, inst = orderInst, seat = seat,
                        dish = dish, need = need, needTotal = needTotal, deadline = orderDeadline })
                end
            end
        end
        table.sort(seated, function(a, b) return a.seatedAt < b.seatedAt end)
        table.sort(cooking, function(a, b) return a.deadline < b.deadline end)

        -- Baca slot + kandidat aksi
        local emptyByStation = { Griddle = {}, Fryer = {}, Urn = {}, Iron = {}, Mixer = {} }
        local inSlotCounts = {}
        local flipCand, takeCand, scrapeCand, upcomingCand = nil, nil, nil, nil
        local anySlotFilled = false
        for idx, slotCfg in ipairs(config.Slots) do
            local slotInst = ctx.slots:FindFirstChild(tostring(idx))
            local slotKind = slotInst and attr(slotInst, "Kind")
            local placedAt = slotInst and attr(slotInst, "PlacedAt")
            local flipAt = slotInst and attr(slotInst, "FlipAt")
            if slotInst and slotKind and placedAt then
                anySlotFilled = true
                inSlotCounts[slotKind] = (inSlotCounts[slotKind] or 0) + 1
                local timing = dinerSlotTiming(config, slotKind, placedAt, flipAt, serverNow)
                if timing then
                    if timing.phase == "Burnt" and not timing.auto then
                        if not scrapeCand then
                            scrapeCand = { idx = idx, cfg = slotCfg, inst = slotInst, kind = slotKind }
                        end
                    elseif timing.stage == "Side1" then
                        if timing.over >= 0.04 then
                            if not flipCand or timing.over > flipCand.over then
                                flipCand = { idx = idx, cfg = slotCfg, inst = slotInst,
                                    kind = slotKind, over = timing.over }
                            end
                        elseif timing.over >= -0.85 then
                            if not upcomingCand or timing.over > upcomingCand.over then
                                upcomingCand = { idx = idx, cfg = slotCfg, kind = slotKind,
                                    stage = "Side1", over = timing.over }
                            end
                        end
                    else
                        if timing.over >= 0.04 then
                            local urgency = timing.auto and (timing.over - 100) or timing.over
                            if not takeCand or urgency > takeCand.urgency then
                                takeCand = { idx = idx, cfg = slotCfg, inst = slotInst,
                                    kind = slotKind, over = timing.over, auto = timing.auto,
                                    urgency = urgency }
                            end
                        elseif timing.over >= -0.85 then
                            if not upcomingCand or timing.over > upcomingCand.over then
                                upcomingCand = { idx = idx, cfg = slotCfg, kind = slotKind,
                                    stage = timing.stage, over = timing.over }
                            end
                        end
                    end
                end
            else
                if not emptyByStation[slotCfg.Kind] then
                    emptyByStation[slotCfg.Kind] = {}
                end
                table.insert(emptyByStation[slotCfg.Kind], idx)
            end
        end

        local stillNeeded = {}
        for item, cnt in pairs(totalNeed) do
            stillNeeded[item] = cnt - (inSlotCounts[item] or 0) - (trayCounts[item] or 0)
        end

        local acted = false
        local trayHasRoom = holdMode == nil or (holdMode == "Tray" and holdCount < config.TrayMax)

        if flipCand then
            local cand = flipCand
            local ok = dinerFire(ctx, rootPart, "Flip",
                string.format("slot=%d kind=%s over=%.2f", cand.idx, cand.kind, cand.over),
                cand.cfg.X, math.min(cand.cfg.Z - 1.45, 10.35), cand.cfg.X, cand.cfg.Z, 2.0,
                function()
                    return not cand.inst.Parent or attr(cand.inst, "FlipAt") ~= nil
                        or attr(cand.inst, "Kind") == nil
                end,
                "Flip", cand.idx, Workspace:GetServerTimeNow())
            if ok then
                dinerStats.attempts = dinerStats.attempts + 1
                acted = true
                setLast("Diner", "Flip " .. cand.kind)
            end
        elseif takeCand and trayHasRoom then
            local cand = takeCand
            local beforeHold = holdText
            local ok = dinerFire(ctx, rootPart, "Take",
                string.format("slot=%d kind=%s over=%.2f", cand.idx, cand.kind, cand.over),
                cand.cfg.X, math.min(cand.cfg.Z - 1.45, 10.35), cand.cfg.X, cand.cfg.Z, 2.0,
                function()
                    return attr(cand.inst, "Kind") == nil
                        or attr(character, "DinerHold") ~= beforeHold
                end,
                "Take", cand.idx, Workspace:GetServerTimeNow())
            if ok then
                dinerStats.attempts = dinerStats.attempts + 1
                acted = true
                setLast("Diner", "Take " .. cand.kind)
            end
        elseif takeCand and not takeCand.auto and holdMode == "Raw" then
            -- Bebaskan tangan: place raw bila hasilnya dibutuhkan, else drop di Pans.
            local placed = false
            for idx, slotCfg in ipairs(config.Slots) do
                local slotInst = ctx.slots:FindFirstChild(tostring(idx))
                local matches, resultKind = dinerSlotMatch(config, slotCfg.Kind, holdKind)
                if matches and slotInst and not attr(slotInst, "Kind")
                    and (stillNeeded[resultKind] or 0) > 0 then
                    local beforeHold = holdText
                    local ok = dinerFire(ctx, rootPart, "Place",
                        string.format("slot=%d kind=%s as=%s", idx, holdKind, resultKind),
                        slotCfg.X, math.min(slotCfg.Z - 1.45, 10.35), slotCfg.X, slotCfg.Z, 2.0,
                        function()
                            return attr(slotInst, "Kind") ~= nil
                                or attr(character, "DinerHold") ~= beforeHold
                        end,
                        "Place", idx)
                    if ok then
                        dinerStats.attempts = dinerStats.attempts + 1
                        placed = true
                        acted = true
                        setLast("Diner", "Place " .. holdKind)
                        break
                    end
                end
            end
            if not placed then
                local beforeHold = holdText
                local ok = dinerFire(ctx, rootPart, "Drop",
                    "put back raw=" .. tostring(holdKind) .. " to free hands",
                    config.Pans.X, config.Pans.Z - 1.2, config.Pans.X, config.Pans.Z, 2.1,
                    function() return attr(character, "DinerHold") ~= beforeHold end,
                    "Drop", nil)
                if ok then acted = true end
            end
        elseif scrapeCand then
            local cand = scrapeCand
            local ok = dinerFire(ctx, rootPart, "Scrape",
                string.format("slot=%d kind=%s", cand.idx, cand.kind),
                cand.cfg.X, math.min(cand.cfg.Z - 1.45, 10.35), cand.cfg.X, cand.cfg.Z, 2.0,
                function() return attr(cand.inst, "Kind") == nil end,
                "Scrape", cand.idx)
            if ok then
                acted = true
                setLast("Diner", "Scrape " .. cand.kind)
            end
        elseif upcomingCand and (upcomingCand.stage == "Side1" or trayHasRoom) then
            local cand = upcomingCand
            dinerSnap(ctx, rootPart, cand.cfg.X, math.min(cand.cfg.Z - 1.45, 10.35),
                cand.cfg.X, cand.cfg.Z, 2.0)
            bWaitActive(dinerActive, math.clamp(-cand.over + 0.05, 0.03, 0.9))
            acted = true
            setLast("Diner", "Waiting " .. cand.kind .. " " .. cand.stage)
        elseif holdMode == "Tray" then
            local bestOrder, bestOverlap = nil, -1
            for _, order in ipairs(cooking) do
                local overlap = 0
                for item, haveCnt in pairs(trayCounts) do
                    local needCnt = order.need[item] or 0
                    if needCnt > 0 then
                        overlap = overlap + math.min(haveCnt, needCnt)
                    end
                end
                if overlap > 0 then
                    if not bestOrder or order.deadline < bestOrder.deadline - 2
                        or (math.abs(order.deadline - bestOrder.deadline) <= 2
                            and overlap > bestOverlap) then
                        bestOrder = order
                        bestOverlap = overlap
                    end
                end
            end
            if bestOrder then
                local order = bestOrder
                local stoolX = config.Stools[order.seat].X
                local beforeGot = attr(order.inst, "Got", "")
                local beforeHold = holdText
                local beforeEarnings = jobEarnings()
                local ok = dinerFire(ctx, rootPart, "Serve",
                    string.format("order=%d dish=%s seat=%d earnings=%s->?",
                        order.id, order.dish, order.seat, tostring(beforeEarnings)),
                    stoolX, config.Counter.CookZ + 1.2, stoolX, config.Counter.GuestZ, 2.5,
                    function()
                        return not order.inst.Parent or attr(order.inst, "State") ~= "Cooking"
                            or attr(order.inst, "Got", "") ~= beforeGot
                            or attr(character, "DinerHold") ~= beforeHold
                    end,
                    "Give", order.id)
                if ok then
                    dinerStats.attempts = dinerStats.attempts + 1
                    if not order.inst.Parent or attr(order.inst, "State") ~= "Cooking" then
                        dinerStats.served = dinerStats.served + 1
                    end
                    acted = true
                    setLast("Diner", "Serve " .. order.dish
                        .. " served=" .. dinerStats.served)
                end
            elseif #seated > 0 and holdCount < config.TrayMax then
                local order = seated[1]
                local stoolX = config.Stools[order.seat].X
                local ok = dinerFire(ctx, rootPart, "Greet",
                    string.format("order=%d seat=%d", order.id, order.seat),
                    stoolX, config.Counter.CookZ + 1.2, stoolX, config.Counter.GuestZ, 2.5,
                    function()
                        return not order.inst.Parent or attr(order.inst, "State") ~= "Seated"
                    end,
                    "Give", order.id)
                if ok then
                    dinerStats.attempts = dinerStats.attempts + 1
                    acted = true
                    setLast("Diner", "Greet seat " .. tostring(order.seat))
                end
            elseif #seated == 0 or holdCount >= config.TrayMax then
                local beforeHold = holdText
                local ok = dinerFire(ctx, rootPart, "TossTray",
                    "scrap unwanted tray=" .. tostring(holdText),
                    config.Scrap.X, config.Scrap.Z - 1.5, config.Scrap.X, config.Scrap.Z, 2.0,
                    function() return attr(character, "DinerHold") ~= beforeHold end,
                    "Drop", nil)
                if ok then acted = true end
            end
        elseif holdMode == "Raw" then
            local chosenIdx, chosenResult = nil, nil
            for idx, slotCfg in ipairs(config.Slots) do
                local slotInst = ctx.slots:FindFirstChild(tostring(idx))
                if slotInst and not attr(slotInst, "Kind") then
                    local matches, resultKind = dinerSlotMatch(config, slotCfg.Kind, holdKind)
                    if matches and (stillNeeded[resultKind] or 0) > 0 then
                        chosenIdx, chosenResult = idx, resultKind
                        if slotCfg.Kind == "Iron" then break end
                    end
                end
            end
            if chosenIdx then
                local slotCfg = config.Slots[chosenIdx]
                local slotInst = ctx.slots:FindFirstChild(tostring(chosenIdx))
                local beforeHold = holdText
                local ok = dinerFire(ctx, rootPart, "Place",
                    string.format("slot=%d raw=%s as=%s", chosenIdx, holdKind, chosenResult),
                    slotCfg.X, math.min(slotCfg.Z - 1.45, 10.35), slotCfg.X, slotCfg.Z, 2.0,
                    function()
                        return attr(slotInst, "Kind") ~= nil
                            or attr(character, "DinerHold") ~= beforeHold
                    end,
                    "Place", chosenIdx)
                if ok then
                    dinerStats.attempts = dinerStats.attempts + 1
                    acted = true
                    setLast("Diner", "Place " .. holdKind)
                end
            else
                local beforeHold = holdText
                local ok = dinerFire(ctx, rootPart, "Drop",
                    "put back spare raw=" .. tostring(holdKind),
                    config.Pans.X, config.Pans.Z - 1.2, config.Pans.X, config.Pans.Z, 2.1,
                    function() return attr(character, "DinerHold") ~= beforeHold end,
                    "Drop", nil)
                if ok then acted = true end
            end
        end

        if not acted and holdMode == "Tray" and holdCount < config.TrayMax
            and (stillNeeded["Pie"] or 0) > 0 then
            local sx, sz, fx, fz, maxDist = dinerGrabStand(config, "Pie")
            local beforeHold = holdText
            local ok = dinerFire(ctx, rootPart, "Grab", "item=Pie",
                sx, sz, fx, fz, maxDist,
                function() return attr(character, "DinerHold") ~= beforeHold end,
                "Grab", "Pie")
            if ok then
                dinerStats.attempts = dinerStats.attempts + 1
                acted = true
            end
        end

        if not acted and #seated > 0 then
            local order = seated[1]
            local stoolX = config.Stools[order.seat].X
            local ok = dinerFire(ctx, rootPart, "Greet",
                string.format("order=%d seat=%d", order.id, order.seat),
                stoolX, config.Counter.CookZ + 1.2, stoolX, config.Counter.GuestZ, 2.5,
                function()
                    return not order.inst.Parent or attr(order.inst, "State") ~= "Seated"
                end,
                "Give", order.id)
            if ok then
                dinerStats.attempts = dinerStats.attempts + 1
                acted = true
                setLast("Diner", "Greet seat " .. tostring(order.seat))
            end
        end

        if not acted and holdMode == nil then
            if (stillNeeded["Pie"] or 0) > 0 then
                local sx, sz, fx, fz, maxDist = dinerGrabStand(config, "Pie")
                local ok = dinerFire(ctx, rootPart, "Grab", "item=Pie",
                    sx, sz, fx, fz, maxDist,
                    function() return attr(character, "DinerHold") ~= nil end,
                    "Grab", "Pie")
                if ok then
                    dinerStats.attempts = dinerStats.attempts + 1
                    acted = true
                end
            else
                local grabKind, bestDeadline, bestCookTime = nil, math.huge, -1
                for _, order in ipairs(cooking) do
                    for item, cnt in pairs(order.need) do
                        if cnt > 0 and (stillNeeded[item] or 0) > 0 then
                            local itemCfg = config.Items[item]
                            if itemCfg and itemCfg.Station
                                and emptyByStation[itemCfg.Station]
                                and #emptyByStation[itemCfg.Station] > 0 then
                                local cookTime = itemCfg.Cook
                                    or ((itemCfg.Side1 or 0) + (itemCfg.Side2 or 0))
                                if order.deadline < bestDeadline - 1
                                    or (math.abs(order.deadline - bestDeadline) <= 1
                                        and cookTime > bestCookTime) then
                                    grabKind = itemCfg.From or item
                                    bestDeadline = order.deadline
                                    bestCookTime = cookTime
                                end
                            end
                        end
                    end
                end
                if grabKind then
                    local sx, sz, fx, fz, maxDist = dinerGrabStand(config, grabKind)
                    local ok = dinerFire(ctx, rootPart, "Grab", "item=" .. grabKind,
                        sx, sz, fx, fz, maxDist,
                        function() return attr(character, "DinerHold") ~= nil end,
                        "Grab", grabKind)
                    if ok then
                        dinerStats.attempts = dinerStats.attempts + 1
                        acted = true
                        setLast("Diner", "Grab " .. grabKind)
                    end
                end
            end
        end

        if not acted and #tips > 0 then
            local order = tips[1]
            local stoolX = config.Stools[order.seat].X
            local beforeBalance = balance()
            local ok = dinerFire(ctx, rootPart, "Tip",
                string.format("order=%d seat=%d balance=%s->?",
                    order.id, order.seat, tostring(beforeBalance)),
                stoolX, config.Counter.CookZ + 1.2, stoolX, config.Counter.GuestZ, 2.5,
                function()
                    return not order.inst.Parent or attr(order.inst, "State") ~= "Tip"
                        or (balance() or 0) > (beforeBalance or 0)
                end,
                "Give", order.id)
            if ok then
                dinerStats.tips = dinerStats.tips + 1
                acted = true
                setLast("Diner", "Tip tips=" .. dinerStats.tips)
            end
        end

        if not acted then
            if anySlotFilled then
                local bestCfg, bestOver = nil, -9999
                for idx, slotCfg in ipairs(config.Slots) do
                    local slotInst = ctx.slots:FindFirstChild(tostring(idx))
                    local slotKind = slotInst and attr(slotInst, "Kind")
                    local placedAt = slotInst and attr(slotInst, "PlacedAt")
                    if slotKind and placedAt then
                        local timing = dinerSlotTiming(config, slotKind, placedAt,
                            attr(slotInst, "FlipAt"), serverNow)
                        if timing and timing.over > bestOver then
                            bestOver = timing.over
                            bestCfg = slotCfg
                        end
                    end
                end
                if bestCfg then
                    dinerSnap(ctx, rootPart, bestCfg.X,
                        math.min(bestCfg.Z - 1.45, 10.35), bestCfg.X, bestCfg.Z, 2.0)
                end
                bWaitActive(dinerActive, 0.08)
            else
                setStage("Waiting for guests")
                setLast("Diner", "Waiting for guests")
                bWaitActive(dinerActive, 0.25)
            end
        end
    end
    if not dinerActive() then
        return false, "cancelled"
    end
    logHist("DINER", string.format("PASS cycle served=%d tips=%d attempts=%d tasks=%s earnings=%s",
        dinerStats.served, dinerStats.tips, dinerStats.attempts,
        tostring(jobTasks()), tostring(jobEarnings())))
    return true
end

registerFeature("autoCook", {
    label = "Auto Cook",
    tab = "Diner",
    priority = 30,
    runCycle = dinerCycle,
    onEnable = function()
        dinerLastRefusal = nil
        dinerLastMark = nil
        logHist("DINER", "intent enabled=true target=Diner")
    end,
    stop = function(reason)
        dinerLastRefusal = nil
        logHist("DINER", "stop reason=" .. tostring(reason))
    end,
})

-- ============================================================
-- FLORIST
-- ============================================================

local floristCtx = nil
local floristConnectedRemote = nil
local floristLastRefusal = nil
local floristStats = { attempts = 0, cuts = 0, wrapsDone = 0, served = 0, rung = 0 }
local floristActive = aliveCheck("autoFlorist")

local function floristOnEvent(kind, arg1, arg2)
    if kind == "Refused" then
        floristLastRefusal = { reason = tostring(arg1), arg2 = arg2, at = os.clock() }
        if floristActive() then logHist("FLORIST", "Refused reason=" .. tostring(arg1)) end
    end
end

local function floristResolve()
    if floristCtx and floristCtx.remote and floristCtx.remote.Parent
        and floristCtx.orders and floristCtx.orders.Parent
        and floristCtx.beds and floristCtx.beds.Parent
        and floristCtx.wraps and floristCtx.wraps.Parent then
        return floristCtx
    end
    local ctx = bResolveJob("FloristJob", "FloristConfig")
    if not ctx then return nil end
    local cfg = ctx.config
    if not (cfg.FloorY and cfg.Work and cfg.BasketMax and cfg.Flowers
        and cfg.Bouquets and cfg.Beds and cfg.Wrap and cfg.Wrap.Stand and cfg.Wrap.Seconds
        and cfg.Serve and cfg.Till and cfg.Till.Stand) then
        return nil
    end
    ctx.orders = ctx.state:FindFirstChild("Orders")
    ctx.beds = ctx.state:FindFirstChild("Beds")
    ctx.wraps = ctx.state:FindFirstChild("Wraps")
    if not ctx.orders or not ctx.beds or not ctx.wraps then return nil end
    if floristConnectedRemote ~= ctx.remote then
        floristConnectedRemote = ctx.remote
        ctx.remote.OnClientEvent:Connect(floristOnEvent)
    end
    floristCtx = ctx
    logHist("FLORIST", "PASS resolve FloristJob config+remote+state")
    return ctx
end

local function floristFire(ctx, actionName, intent, checkFn, ...)
    local args = bPackArgs(...)
    logHist("FLORIST", actionName .. " intent " .. intent)
    floristLastRefusal = nil
    local firedAt = os.clock()
    local ok, fireErr = pcall(function()
        ctx.remote:FireServer(unpack(args, 1, args.n))
    end)
    if not ok then
        logHist("FLORIST", actionName .. " FAIL fire error " .. tostring(fireErr))
        return false, tostring(fireErr)
    end
    local confirmed, reason = bConfirm(checkFn, floristActive, 0.55, 0.03,
        function() return floristLastRefusal end, firedAt)
    if confirmed then
        logHist("FLORIST", actionName .. " PASS " .. intent
            .. string.format(" tasks=%s earnings=%s balance=%s",
                tostring(jobTasks()), tostring(jobEarnings()), tostring(balance())))
        return true
    end
    logHist("FLORIST", actionName .. " FAIL " .. tostring(reason) .. " " .. intent)
    return false, reason
end

-- Spot bed yang siap dipotong + sisa detik spot tercepat berikutnya.
local function floristBedReady(config, bedInst, bedCfg, speed, serverNow)
    local growTime = ((config.Flowers[bedCfg.Kind] and config.Flowers[bedCfg.Kind].Grow) or 5) / speed
    local readyCount, nextRem = 0, math.huge
    for i = 1, #bedCfg.Spots do
        local cutAt = bedInst and attr(bedInst, "Cut" .. i)
        if not cutAt then
            readyCount = readyCount + 1
            nextRem = 0
        else
            local rem = (cutAt + growTime) - serverNow
            if rem <= 0 then
                readyCount = readyCount + 1
                nextRem = 0
            elseif rem < nextRem then
                nextRem = rem
            end
        end
    end
    return readyCount, nextRem
end

-- Satu langkah jalan menuju target lokal (dipanggil tiap iterasi).
local function floristMoveStep(ctx, rootPart, humanoid, moveState, targetLocal)
    local config = ctx.config
    local frame = bFrameOf(config)
    if not frame then return end
    local clampedX = math.clamp(targetLocal.X, config.Work.X0 + 0.4, config.Work.X1 - 0.4)
    local clampedZ = math.clamp(targetLocal.Z, config.Work.Z0 + 0.15, config.Work.Z1 - 0.15)
    local worldTarget = frame * Vector3.new(clampedX, config.FloorY, clampedZ)
    local now = os.clock()
    local pos = rootPart.Position
    if not moveState.lastPos then
        moveState.lastPos = pos
        moveState.movedAt = now
    elseif Vector2.new(pos.X - moveState.lastPos.X, pos.Z - moveState.lastPos.Z).Magnitude > 0.65 then
        moveState.lastPos = pos
        moveState.movedAt = now
    elseif now - moveState.movedAt > 0.65 then
        humanoid.Jump = true
        moveState.movedAt = now
        moveState.nextMoveAt = 0
    end
    local targetChanged = not moveState.lastTarget
        or (moveState.lastTarget - worldTarget).Magnitude > 0.8
    if targetChanged or now >= (moveState.nextMoveAt or 0) then
        moveState.lastTarget = worldTarget
        moveState.nextMoveAt = now + 0.25
        humanoid:MoveTo(worldTarget)
    end
end

local function floristStopMove()
    local rootPart, humanoid = root(), hum()
    if rootPart and humanoid then
        pcall(function() humanoid:MoveTo(rootPart.Position) end)
    end
end

local function floristCycle()
    local ctx = floristResolve()
    if not ctx then
        return false, "Florist system still loading — retry in a moment."
    end
    local config = ctx.config
    local shiftOk, shiftReason = ensureJobShift("Florist", floristActive)
    if not shiftOk then
        return false, shiftReason
    end
    setStage("Florist working")
    local deadline = os.clock() + 12
    local moveState = {}
    local cooldowns = {}
    local function cooldownReady(key)
        return os.clock() >= (cooldowns[key] or 0)
    end
    local function setCooldown(key, seconds)
        cooldowns[key] = os.clock() + (seconds or 0.32)
    end

    while floristActive() and os.clock() < deadline do
        if jobShift() ~= "Florist" then
            floristStopMove()
            return false, "Florist shift ended."
        end
        local character, rootPart, humanoid = bCharAlive()
        if not character then
            return false, "Your character is unavailable."
        end
        setStage("Florist working")
        local serverNow = Workspace:GetServerTimeNow()
        local speed = tonumber(attr(ctx.state, "Speed", 1)) or 1
        if speed <= 0 then speed = 1 end
        local frame = bFrameOf(config)
        if not frame then
            return false, "Florist system still loading — retry in a moment."
        end
        local localPos = frame:PointToObjectSpace(rootPart.Position)
        local holdText = attr(character, "FloristHold", "")
        local holdList = bCsvList(holdText)
        local holdCounts = bCsvCounts(holdText)
        local basketFull = #holdList >= config.BasketMax

        -- Wrap mats
        local wrapMats = {}
        local emptyMatIdx, wrapReadyNeeded = nil, nil
        local wrappingCounts = {}
        local nextWrapRem, nextWrapIdx = math.huge, nil
        for idx = 1, 2 do
            local matInst = ctx.wraps:FindFirstChild(tostring(idx))
            local bouquet = matInst and attr(matInst, "Bouquet")
            local placedAt = matInst and attr(matInst, "PlacedAt")
            local rem, ready = math.huge, false
            if bouquet and placedAt then
                rem = (placedAt + config.Wrap.Seconds / speed) - serverNow
                ready = rem <= 0
                wrappingCounts[bouquet] = (wrappingCounts[bouquet] or 0) + 1
                if not ready and rem < nextWrapRem then
                    nextWrapRem = rem
                    nextWrapIdx = idx
                end
            elseif not emptyMatIdx then
                emptyMatIdx = idx
            end
            wrapMats[idx] = { idx = idx, inst = matInst, bouquet = bouquet,
                ready = ready, rem = rem, stand = config.Wrap.Stand[idx] }
        end

        -- Orders
        local waiting, queue = {}, {}
        local minRemTill = math.huge
        for _, orderInst in ipairs(ctx.orders:GetChildren()) do
            local orderId = tonumber(orderInst.Name)
            local state = attr(orderInst, "State")
            local spot = attr(orderInst, "Spot")
            if orderId and state == "Waiting" and spot and config.Serve[spot] then
                local itemsStr = attr(orderInst, "Items", "")
                local gotStr = attr(orderInst, "Got", "")
                local remPat = (attr(orderInst, "SeatedAt", serverNow)
                    + attr(orderInst, "Patience", 80)) - serverNow
                local isBouquet = string.sub(itemsStr, 1, 2) == "B:"
                local bouquetName = isBouquet and string.sub(itemsStr, 3) or nil
                local missing = {}
                if not isBouquet then
                    local need = bCsvCounts(itemsStr)
                    for gotItem in string.gmatch(gotStr, "[^,]+") do
                        if (need[gotItem] or 0) > 0 then
                            need[gotItem] = need[gotItem] - 1
                        end
                    end
                    for item, cnt in pairs(need) do
                        for _ = 1, cnt do
                            table.insert(missing, item)
                        end
                    end
                elseif gotStr ~= itemsStr then
                    missing[1] = itemsStr
                end
                if #missing > 0 then
                    table.insert(waiting, { id = orderId, inst = orderInst, spot = spot,
                        stand = config.Serve[spot], isBouquet = isBouquet,
                        bouquetName = bouquetName, missing = missing, remPat = remPat,
                        itemsStr = itemsStr, gotStr = gotStr })
                end
            elseif orderId and state == "Queue" and attr(orderInst, "AtTill") == true then
                local remTill = (attr(orderInst, "ServedAt", serverNow)
                    + attr(orderInst, "TillPatience", 96)) - serverNow
                if remTill < minRemTill then minRemTill = remTill end
                table.insert(queue, { id = orderId, inst = orderInst, remTill = remTill })
            end
        end
        table.sort(waiting, function(a, b) return a.remPat < b.remPat end)

        -- Alokasi reservasi agar item tidak dijanjikan dobel
        local holdAvail, wrappingAvail = {}, {}
        for k, v in pairs(holdCounts) do holdAvail[k] = v end
        for k, v in pairs(wrappingCounts) do wrappingAvail[k] = v end
        local reserved = {}
        local serveable, wrapQueue, cutNeed = {}, {}, {}
        local wrapNeededNames = {}
        for _, order in ipairs(waiting) do
            if order.isBouquet and order.bouquetName and config.Bouquets[order.bouquetName] then
                local holdKey = "B:" .. order.bouquetName
                if (holdAvail[holdKey] or 0) > 0 then
                    holdAvail[holdKey] = holdAvail[holdKey] - 1
                    reserved[holdKey] = (reserved[holdKey] or 0) + 1
                    table.insert(serveable, order)
                elseif (wrappingAvail[order.bouquetName] or 0) > 0 then
                    wrappingAvail[order.bouquetName] = wrappingAvail[order.bouquetName] - 1
                    wrapNeededNames[order.bouquetName] = true
                else
                    local lacking = {}
                    for _, flower in ipairs(config.Bouquets[order.bouquetName].Flowers) do
                        if (holdAvail[flower] or 0) > 0 then
                            holdAvail[flower] = holdAvail[flower] - 1
                            reserved[flower] = (reserved[flower] or 0) + 1
                        else
                            table.insert(lacking, flower)
                            cutNeed[flower] = (cutNeed[flower] or 0) + 1
                        end
                    end
                    if #lacking == 0 then
                        table.insert(wrapQueue, { bouquet = order.bouquetName, remPat = order.remPat })
                    end
                end
            else
                local canServe = false
                for _, flower in ipairs(order.missing) do
                    if (holdAvail[flower] or 0) > 0 then
                        holdAvail[flower] = holdAvail[flower] - 1
                        reserved[flower] = (reserved[flower] or 0) + 1
                        canServe = true
                    else
                        cutNeed[flower] = (cutNeed[flower] or 0) + 1
                    end
                end
                if canServe then
                    table.insert(serveable, order)
                end
            end
        end
        for idx = 1, 2 do
            local mat = wrapMats[idx]
            if mat.ready and mat.bouquet and wrapNeededNames[mat.bouquet] then
                wrapReadyNeeded = mat
                break
            end
        end
        if not wrapReadyNeeded then
            for idx = 1, 2 do
                local mat = wrapMats[idx]
                if mat.ready and mat.bouquet then
                    wrapReadyNeeded = mat
                    break
                end
            end
        end
        local hasCutNeed = next(cutNeed) ~= nil

        -- Toss kelebihan pegangan (tanpa syarat jarak)
        local tossed = false
        if (#holdList >= config.BasketMax - 1 and (hasCutNeed or wrapReadyNeeded))
            or (#holdList >= 3 and #waiting == 0 and #queue == 0) then
            local seenCounts = {}
            for slotIdx, itemKey in ipairs(holdList) do
                seenCounts[itemKey] = (seenCounts[itemKey] or 0) + 1
                if seenCounts[itemKey] > (reserved[itemKey] or 0) then
                    if cooldownReady("toss" .. slotIdx) then
                        setCooldown("toss" .. slotIdx, 0.35)
                        local beforeHold = holdText
                        local ok = floristFire(ctx, "Toss",
                            string.format("slot=%d item=%s", slotIdx, itemKey),
                            function()
                                return attr(character, "FloristHold", "") ~= beforeHold
                            end,
                            "Toss", slotIdx)
                        if ok then
                            tossed = true
                            setLast("Florist", "Toss " .. itemKey)
                        end
                    end
                    break
                end
            end
        end

        if not tossed then
            local function distTo(vec)
                return Vector2.new(localPos.X - vec.X, localPos.Z - vec.Z).Magnitude
            end
            local acted = false

            -- Ring till
            if #queue > 0 and distTo(config.Till.Stand) <= 1.65 and cooldownReady("ring") then
                setCooldown("ring", 0.4)
                local beforeTasks = jobTasks() or 0
                local queueSnapshot = queue
                local ok = floristFire(ctx, "Ring",
                    string.format("guests=%d tasks=%s->?", #queue, tostring(beforeTasks)),
                    function()
                        if (jobTasks() or 0) > beforeTasks then return true end
                        for _, entry in ipairs(queueSnapshot) do
                            local inst = ctx.orders:FindFirstChild(tostring(entry.id))
                            if not inst or attr(inst, "State") ~= "Queue" then
                                return true
                            end
                        end
                        return false
                    end,
                    "Ring")
                if ok then
                    floristStats.attempts = floristStats.attempts + 1
                    floristStats.rung = floristStats.rung + #queue
                    acted = true
                    setLast("Florist", "Ring guests=" .. #queue)
                end
            end

            -- Give ke guest
            if not acted then
                for _, order in ipairs(serveable) do
                    if distTo(order.stand) <= 1.65 and cooldownReady("give" .. order.id) then
                        setCooldown("give" .. order.id, 0.35)
                        local beforeGot, beforeHold = order.gotStr, holdText
                        local ok = floristFire(ctx, "Give",
                            string.format("order=%d spot=%s items=%s",
                                order.id, tostring(order.spot), order.itemsStr),
                            function()
                                return not order.inst.Parent
                                    or attr(order.inst, "State") ~= "Waiting"
                                    or attr(order.inst, "Got", "") ~= beforeGot
                                    or attr(character, "FloristHold", "") ~= beforeHold
                            end,
                            "Give", order.id)
                        if ok then
                            floristStats.attempts = floristStats.attempts + 1
                            if not order.inst.Parent
                                or attr(order.inst, "State") ~= "Waiting" then
                                floristStats.served = floristStats.served + 1
                            end
                            acted = true
                            setLast("Florist", "Give order=" .. order.id
                                .. " served=" .. floristStats.served)
                            break
                        end
                    end
                end
            end

            -- Ambil bouquet jadi dari wrap mat
            if not acted and wrapReadyNeeded and not basketFull
                and distTo(wrapReadyNeeded.stand) <= 1.65
                and cooldownReady("wrap" .. wrapReadyNeeded.idx) then
                local mat = wrapReadyNeeded
                setCooldown("wrap" .. mat.idx, 0.35)
                local beforeHold = holdText
                local ok = floristFire(ctx, "TakeWrap",
                    string.format("mat=%d bouquet=%s", mat.idx, tostring(mat.bouquet)),
                    function()
                        return attr(mat.inst, "Bouquet") == nil
                            or attr(character, "FloristHold", "") ~= beforeHold
                    end,
                    "TakeWrap", mat.idx)
                if ok then
                    floristStats.attempts = floristStats.attempts + 1
                    floristStats.wrapsDone = floristStats.wrapsDone + 1
                    acted = true
                    setLast("Florist", "TakeWrap " .. tostring(mat.bouquet))
                end
            end

            -- Mulai wrap bouquet baru
            if not acted and emptyMatIdx and #wrapQueue > 0
                and distTo(config.Wrap.Stand[emptyMatIdx]) <= 1.65
                and cooldownReady("wrap" .. emptyMatIdx) then
                local matIdx = emptyMatIdx
                local bouquetName = wrapQueue[1].bouquet
                local matInst = wrapMats[matIdx].inst
                setCooldown("wrap" .. matIdx, 0.35)
                local beforeHold = holdText
                local ok = floristFire(ctx, "Wrap",
                    string.format("mat=%d bouquet=%s", matIdx, bouquetName),
                    function()
                        return (matInst and attr(matInst, "Bouquet") == bouquetName)
                            or attr(character, "FloristHold", "") ~= beforeHold
                    end,
                    "Wrap", matIdx, bouquetName)
                if ok then
                    floristStats.attempts = floristStats.attempts + 1
                    acted = true
                    setLast("Florist", "Wrap " .. bouquetName)
                end
            end

            -- Potong bunga dari bed
            if not acted and not basketFull and hasCutNeed then
                for _, bedCfg in ipairs(config.Beds) do
                    if (cutNeed[bedCfg.Kind] or 0) > 0 and distTo(bedCfg.Stand) <= 1.35
                        and cooldownReady("bed" .. bedCfg.Id) then
                        local bedInst = ctx.beds:FindFirstChild(tostring(bedCfg.Id))
                        local readyCount = floristBedReady(config, bedInst, bedCfg, speed, serverNow)
                        if readyCount > 0 then
                            setCooldown("bed" .. bedCfg.Id, 0.33)
                            local beforeHold = holdText
                            local ok = floristFire(ctx, "Cut",
                                string.format("bed=%s kind=%s", tostring(bedCfg.Id), bedCfg.Kind),
                                function()
                                    return attr(character, "FloristHold", "") ~= beforeHold
                                end,
                                "Cut", bedCfg.Id)
                            if ok then
                                floristStats.attempts = floristStats.attempts + 1
                                floristStats.cuts = floristStats.cuts + 1
                                acted = true
                                setLast("Florist", "Cut " .. bedCfg.Kind
                                    .. " cuts=" .. floristStats.cuts)
                                break
                            end
                        end
                    end
                end
            end

            -- Jalan ke target skor terbaik
            if not acted then
                local bestTarget, bestScore = nil, math.huge
                if #queue > 0 and minRemTill < 20 then
                    bestTarget = config.Till.Stand
                    bestScore = -1000
                end
                if bestScore > -1000 then
                    for _, order in ipairs(serveable) do
                        if order.remPat < 18 then
                            local score = distTo(order.stand) - 1000
                            if score < bestScore then
                                bestScore, bestTarget = score, order.stand
                            end
                        end
                    end
                end
                if bestScore > -1000 then
                    for _, order in ipairs(serveable) do
                        local score = distTo(order.stand) - 3.0
                            - math.max(0, 30 - order.remPat) * 0.25
                        if score < bestScore then
                            bestScore, bestTarget = score, order.stand
                        end
                    end
                    if wrapReadyNeeded and not basketFull then
                        local score = distTo(wrapReadyNeeded.stand) - 3.5
                        if score < bestScore then
                            bestScore, bestTarget = score, wrapReadyNeeded.stand
                        end
                    end
                    if emptyMatIdx and #wrapQueue > 0 then
                        local score = distTo(config.Wrap.Stand[emptyMatIdx]) - 2.5
                        if score < bestScore then
                            bestScore, bestTarget = score, config.Wrap.Stand[emptyMatIdx]
                        end
                    end
                    if not basketFull and hasCutNeed then
                        for _, bedCfg in ipairs(config.Beds) do
                            if (cutNeed[bedCfg.Kind] or 0) > 0 then
                                local bedInst = ctx.beds:FindFirstChild(tostring(bedCfg.Id))
                                local readyCount = floristBedReady(config, bedInst, bedCfg,
                                    speed, serverNow)
                                if readyCount > 0 then
                                    local score = distTo(bedCfg.Stand)
                                    if score < bestScore then
                                        bestScore, bestTarget = score, bedCfg.Stand
                                    end
                                end
                            end
                        end
                    end
                    if #queue > 0 then
                        local score = distTo(config.Till.Stand) + (#queue >= 2 and -2.0 or 1.5)
                        if score < bestScore then
                            bestScore, bestTarget = score, config.Till.Stand
                        end
                    end
                end
                if not bestTarget then
                    local waitTarget, waitRem = nil, 6.0
                    if nextWrapIdx and nextWrapRem < waitRem and not basketFull then
                        waitRem = nextWrapRem
                        waitTarget = config.Wrap.Stand[nextWrapIdx]
                    end
                    if not basketFull and hasCutNeed then
                        for _, bedCfg in ipairs(config.Beds) do
                            if (cutNeed[bedCfg.Kind] or 0) > 0 then
                                local bedInst = ctx.beds:FindFirstChild(tostring(bedCfg.Id))
                                local _, bedRem = floristBedReady(config, bedInst, bedCfg,
                                    speed, serverNow)
                                if bedRem < waitRem then
                                    waitRem = bedRem
                                    waitTarget = bedCfg.Stand
                                end
                            end
                        end
                    end
                    if waitTarget then
                        bestTarget = waitTarget
                    elseif #waiting == 0 and #queue == 0 then
                        setStage("Waiting for guests")
                        setLast("Florist", "Waiting for guests")
                        local idlePoint = Vector3.new(0, config.FloorY, 1.5)
                        if distTo(idlePoint) > 2.5 then
                            bestTarget = idlePoint
                        end
                    end
                end
                if bestTarget and distTo(bestTarget) > 1.1 then
                    floristMoveStep(ctx, rootPart, humanoid, moveState, bestTarget)
                else
                    humanoid:MoveTo(rootPart.Position)
                end
            end
        end
        bWaitActive(floristActive, 0.04)
    end
    floristStopMove()
    if not floristActive() then
        return false, "cancelled"
    end
    logHist("FLORIST", string.format(
        "PASS cycle served=%d cuts=%d wraps=%d rung=%d tasks=%s earnings=%s",
        floristStats.served, floristStats.cuts, floristStats.wrapsDone,
        floristStats.rung, tostring(jobTasks()), tostring(jobEarnings())))
    return true
end

registerFeature("autoFlorist", {
    label = "Auto Florist",
    tab = "Florist",
    priority = 40,
    runCycle = floristCycle,
    onEnable = function()
        floristLastRefusal = nil
        logHist("FLORIST", "intent enabled=true target=Florist")
    end,
    stop = function(reason)
        floristLastRefusal = nil
        floristStopMove()
        logHist("FLORIST", "stop reason=" .. tostring(reason))
    end,
})

-- ============================================================
-- TOYMAKER
-- ============================================================

local toyCtx = nil
local toyConnectedRemote = nil
local toyLastRefusal = nil
local toyLastPackOpen = nil
local toyStats = { attempts = 0, made = 0, packed = 0, served = 0, rung = 0, shipped = 0 }
local toyActive = aliveCheck("autoToymaker")

local function toyOnEvent(kind, arg1, arg2)
    if kind == "Refused" then
        toyLastRefusal = { reason = tostring(arg1), arg2 = arg2, at = os.clock() }
        if toyActive() then logHist("TOY", "Refused reason=" .. tostring(arg1)) end
    elseif kind == "PackOpen" then
        toyLastPackOpen = { bench = arg1, toy = arg2, at = os.clock() }
        if toyActive() then logHist("TOY", "PackOpen bench=" .. tostring(arg1) .. " toy=" .. tostring(arg2)) end
    end
end

local function toyResolve()
    if toyCtx and toyCtx.remote and toyCtx.remote.Parent
        and toyCtx.orders and toyCtx.orders.Parent
        and toyCtx.toys and toyCtx.toys.Parent
        and toyCtx.bench and toyCtx.bench.Parent then
        return toyCtx
    end
    local ctx = bResolveJob("ToyWorkshop", "ToyConfig")
    if not ctx then return nil end
    local cfg = ctx.config
    if not (cfg.JobId and cfg.FloorY and cfg.Papers and cfg.Serve
        and cfg.Till and cfg.Till.Stand and cfg.Chute and cfg.Chute.Stand
        and cfg.Bench and cfg.Bench.Stand and cfg.Tray and cfg.Tray.Stand
        and cfg.Machine and cfg.Machine.Stand) then
        return nil
    end
    ctx.orders = ctx.state:FindFirstChild("Orders")
    ctx.toys = ctx.state:FindFirstChild("Toys")
    ctx.bench = ctx.state:FindFirstChild("Bench")
    if not ctx.orders or not ctx.toys or not ctx.bench then return nil end
    if toyConnectedRemote ~= ctx.remote then
        toyConnectedRemote = ctx.remote
        ctx.remote.OnClientEvent:Connect(toyOnEvent)
    end
    toyCtx = ctx
    logHist("TOY", "PASS resolve ToyWorkshop config+remote+state jobId=" .. tostring(cfg.JobId))
    return ctx
end

local function toyFire(ctx, actionName, intent, checkFn, ...)
    local args = bPackArgs(...)
    logHist("TOY", actionName .. " intent " .. intent)
    toyLastRefusal = nil
    local firedAt = os.clock()
    local ok, fireErr = pcall(function()
        ctx.remote:FireServer(unpack(args, 1, args.n))
    end)
    if not ok then
        logHist("TOY", actionName .. " FAIL fire error " .. tostring(fireErr))
        return false, tostring(fireErr)
    end
    local window = actionName == "PackDone" and 1.6 or 0.7
    local confirmed, reason = bConfirm(checkFn, toyActive, window, 0.03,
        function() return toyLastRefusal end, firedAt)
    if confirmed then
        logHist("TOY", actionName .. " PASS " .. intent
            .. string.format(" tasks=%s earnings=%s balance=%s",
                tostring(jobTasks()), tostring(jobEarnings()), tostring(balance())))
        return true
    end
    logHist("TOY", actionName .. " FAIL " .. tostring(reason) .. " " .. intent)
    return false, reason
end

local function toyParseHold(holdText)
    local items = {}
    if type(holdText) == "string" and holdText ~= "" then
        local idx = 0
        for token in string.gmatch(holdText, "[^,]+") do
            idx = idx + 1
            local prefix, kind, rest = string.match(token, "^([^:]+):([^:]+):?(.*)$")
            if prefix == "T" and kind then
                table.insert(items, { idx = idx, raw = token, wrapped = false,
                    kind = kind, grade = tonumber(rest) or 1 })
            elseif prefix and kind then
                local paper = string.match(rest or "", "^([^:]+)") or ""
                table.insert(items, { idx = idx, raw = token, wrapped = true,
                    kind = kind, paper = paper })
            end
        end
    end
    return items
end

-- Jalan lurus ke titik lokal; true bila sampai dalam toleransi.
local function toyWalkRaw(ctx, targetLocal, tol, maxSec)
    local config = ctx.config
    local frame = bFrameOf(config)
    if not frame then return false end
    local worldTarget = frame * Vector3.new(targetLocal.X, config.FloorY, targetLocal.Z)
    local deadline = os.clock() + (maxSec or 8)
    local lastPos, movedAt, nextMoveAt = nil, os.clock(), 0
    while toyActive() and os.clock() < deadline do
        local character, rootPart, humanoid = bCharAlive()
        if not character then return false end
        local pos = rootPart.Position
        if Vector2.new(pos.X - worldTarget.X, pos.Z - worldTarget.Z).Magnitude <= (tol or 1.6) then
            humanoid:MoveTo(pos)
            return true
        end
        if not lastPos then
            lastPos = pos
            movedAt = os.clock()
        elseif Vector2.new(pos.X - lastPos.X, pos.Z - lastPos.Z).Magnitude > 0.55 then
            lastPos = pos
            movedAt = os.clock()
        elseif os.clock() - movedAt > 0.7 then
            humanoid.Jump = true
            movedAt = os.clock()
            nextMoveAt = 0
        end
        if os.clock() >= nextMoveAt then
            humanoid:MoveTo(worldTarget)
            nextMoveAt = os.clock() + 0.22
        end
        task.wait(0.05)
    end
    return false
end

-- Graph waypoint hardcoded layout workshop (dari spec).
local toyNodes = {
    { x = 4.2, z = 14.3 }, { x = 5.6, z = 14.3 }, { x = 22.5, z = 14.3 },
    { x = 34.5, z = 14.3 }, { x = 42.5, z = 14.3 }, { x = 5.6, z = 19.1 },
    { x = 13.0, z = 19.1 }, { x = 22.5, z = 19.1 }, { x = 33.0, z = 19.8 },
}
local toyEdges = {
    { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 2, 6 },
    { 6, 7 }, { 7, 8 }, { 3, 8 }, { 8, 9 }, { 4, 9 },
}

local function toyShortestPath(sx, sz, tx, tz)
    local nodeCount = #toyNodes
    local adjacency = {}
    for i = 1, nodeCount do adjacency[i] = {} end
    for _, edge in ipairs(toyEdges) do
        local a, b = edge[1], edge[2]
        local weight = Vector2.new(toyNodes[a].x - toyNodes[b].x,
            toyNodes[a].z - toyNodes[b].z).Magnitude
        table.insert(adjacency[a], { to = b, w = weight })
        table.insert(adjacency[b], { to = a, w = weight })
    end
    local function nearestNode(px, pz)
        local bestIdx, bestDist = 1, math.huge
        for i, node in ipairs(toyNodes) do
            local inWallBand = px >= 6.8 and px <= 21.6
            local sameSide = (pz >= 16.8) == (node.z >= 16.8)
            local penalty = (inWallBand and not sameSide) and 100 or 0
            local dist = Vector2.new(px - node.x, pz - node.z).Magnitude + penalty
            if dist < bestDist then
                bestDist, bestIdx = dist, i
            end
        end
        return bestIdx
    end
    local startNode = nearestNode(sx, sz)
    local goalNode = nearestNode(tx, tz)
    local distTo, prevNode, visited = {}, {}, {}
    for i = 1, nodeCount do distTo[i] = math.huge end
    distTo[startNode] = 0
    for _ = 1, nodeCount do
        local current, currentDist = nil, math.huge
        for i = 1, nodeCount do
            if not visited[i] and distTo[i] < currentDist then
                currentDist, current = distTo[i], i
            end
        end
        if not current or current == goalNode then break end
        visited[current] = true
        for _, edge in ipairs(adjacency[current]) do
            local candidate = distTo[current] + edge.w
            if candidate < distTo[edge.to] then
                distTo[edge.to] = candidate
                prevNode[edge.to] = current
            end
        end
    end
    local path = {}
    local cursor = goalNode
    while cursor do
        table.insert(path, 1, toyNodes[cursor])
        if cursor == startNode then break end
        cursor = prevNode[cursor]
    end
    return path
end

local function toyWalkTo(ctx, target, tol, maxSec)
    local rootPart = root()
    if not rootPart then return false end
    local frame = bFrameOf(ctx.config)
    if not frame then return false end
    local localPos = frame:PointToObjectSpace(rootPart.Position)
    if localPos.Z < 13.5 and target.Z > 13.5 then
        toyWalkRaw(ctx, Vector3.new(4.2, 0, 14.3), 1.6, 6)
        rootPart = root()
        if not rootPart then return false end
        localPos = frame:PointToObjectSpace(rootPart.Position)
    end
    local crossesWallBand = math.min(localPos.X, target.X) < 21.6
        and math.max(localPos.X, target.X) > 7.0
    local crossesWallLine = (localPos.Z < 18.6 and target.Z > 15.0)
        or (target.Z < 18.6 and localPos.Z > 15.0)
    local farEast = math.max(localPos.X, target.X) > 41.5
        and math.max(localPos.Z, target.Z) > 16.0
    if (crossesWallBand and crossesWallLine) or farEast then
        local path = toyShortestPath(localPos.X, localPos.Z, target.X, target.Z)
        for _, waypoint in ipairs(path) do
            if not toyActive() then return false end
            if Vector2.new(localPos.X - waypoint.x, localPos.Z - waypoint.z).Magnitude > 1.8 then
                toyWalkRaw(ctx, Vector3.new(waypoint.x, 0, waypoint.z), 1.6, 5)
                rootPart = root()
                if not rootPart then return false end
                localPos = frame:PointToObjectSpace(rootPart.Position)
            end
        end
    end
    return toyWalkRaw(ctx, target, tol or 1.6, maxSec or 8)
end

local function toyStopMove()
    local rootPart, humanoid = root(), hum()
    if rootPart and humanoid then
        pcall(function() humanoid:MoveTo(rootPart.Position) end)
    end
end

local function toyCycle()
    local ctx = toyResolve()
    if not ctx then
        return false, "Toy Workshop still loading — retry in a moment."
    end
    local config = ctx.config
    local shiftOk, shiftReason = ensureJobShift(config.JobId, toyActive)
    if not shiftOk then
        return false, shiftReason
    end
    setStage("Toymaker working")
    local deadline = os.clock() + 18
    while toyActive() and os.clock() < deadline do
        if jobShift() ~= config.JobId then
            toyStopMove()
            return false, "Toymaker shift ended."
        end
        local character = bCharAlive()
        if not character then
            return false, "Your character is unavailable."
        end
        setStage("Toymaker working")
        local serverNow = Workspace:GetServerTimeNow()
        local holdText = attr(character, "ToyHold", "")
        local holdItems = toyParseHold(holdText)
        local holdFull = #holdItems >= (config.HoldMax or 3)

        local guests, mails, queue = {}, {}, {}
        local minRemTill = math.huge
        for _, orderInst in ipairs(ctx.orders:GetChildren()) do
            local orderId = tonumber(orderInst.Name)
            local state = attr(orderInst, "State")
            local isMail = attr(orderInst, "Mail") == true
            if orderId and state == "Waiting" then
                local itemsStr = attr(orderInst, "Items", "")
                local gotStr = attr(orderInst, "Got", "")
                local paper = attr(orderInst, "Paper")
                if type(paper) ~= "string" or paper == "" or not config.Papers[paper] then
                    paper = "RedStripes"
                end
                local need = bCsvCounts(itemsStr)
                for gotItem in string.gmatch(gotStr, "[^,]+") do
                    if (need[gotItem] or 0) > 0 then
                        need[gotItem] = need[gotItem] - 1
                    end
                end
                local missing = {}
                for item, cnt in pairs(need) do
                    for _ = 1, cnt do
                        table.insert(missing, item)
                    end
                end
                if #missing > 0 then
                    local remPat = (attr(orderInst, "SeatedAt", serverNow)
                        + attr(orderInst, "Patience", 60)) - serverNow
                    local order = { id = orderId, inst = orderInst, isMail = isMail,
                        spot = attr(orderInst, "Spot"), paper = paper,
                        missing = missing, remPat = remPat, gotStr = gotStr }
                    if isMail then
                        table.insert(mails, order)
                    elseif order.spot and config.Serve[order.spot] then
                        table.insert(guests, order)
                    end
                end
            elseif orderId and (state == "Queue" or state == "Served")
                and attr(orderInst, "AtTill") == true then
                local remTill = (attr(orderInst, "ServedAt", serverNow)
                    + attr(orderInst, "TillPatience", 34)) - serverNow
                if remTill < minRemTill then minRemTill = remTill end
                table.insert(queue, { id = orderId, inst = orderInst, remTill = remTill })
            end
        end
        table.sort(guests, function(a, b) return a.remPat < b.remPat end)
        table.sort(mails, function(a, b) return a.remPat < b.remPat end)

        local acted = false

        -- 1. Ring urgent
        if #queue > 0 and minRemTill < 18 then
            if toyWalkTo(ctx, config.Till.Stand, 1.6, 8) then
                local beforeEarnings = jobEarnings() or 0
                local firstQueue = queue[1]
                local ok = toyFire(ctx, "Ring",
                    string.format("urgent till=%d earnings=%s->?", #queue, tostring(beforeEarnings)),
                    function()
                        return (jobEarnings() or 0) > beforeEarnings
                            or not firstQueue.inst.Parent
                            or attr(firstQueue.inst, "AtTill") ~= true
                    end,
                    "Ring")
                if ok then
                    toyStats.attempts = toyStats.attempts + 1
                    toyStats.rung = toyStats.rung + 1
                    acted = true
                    setLast("Toymaker", "Ring urgent")
                end
            end
        end

        -- 2. Ship pesanan mail dari pegangan terbungkus
        if not acted then
            for _, held in ipairs(holdItems) do
                if held.wrapped then
                    for _, order in ipairs(mails) do
                        for _, needKind in ipairs(order.missing) do
                            if needKind == held.kind
                                and (held.paper == "" or held.paper == order.paper) then
                                if toyWalkTo(ctx, config.Chute.Stand, 1.6, 8) then
                                    local beforeEarnings = jobEarnings() or 0
                                    local beforeHold = holdText
                                    local ok = toyFire(ctx, "Ship",
                                        string.format("letter=%d toy=%s earnings=%s->?",
                                            order.id, held.kind, tostring(beforeEarnings)),
                                        function()
                                            return attr(character, "ToyHold", "") ~= beforeHold
                                                or not order.inst.Parent
                                                or (jobEarnings() or 0) > beforeEarnings
                                        end,
                                        "Ship")
                                    if ok then
                                        toyStats.attempts = toyStats.attempts + 1
                                        toyStats.shipped = toyStats.shipped + 1
                                        acted = true
                                        setLast("Toymaker", "Ship " .. held.kind
                                            .. " shipped=" .. toyStats.shipped)
                                    end
                                end
                                break
                            end
                        end
                        if acted then break end
                    end
                end
                if acted then break end
            end
        end

        -- 3. Give mainan terbungkus ke guest
        if not acted then
            for _, held in ipairs(holdItems) do
                if held.wrapped then
                    for _, order in ipairs(guests) do
                        for _, needKind in ipairs(order.missing) do
                            if needKind == held.kind
                                and (held.paper == "" or held.paper == order.paper) then
                                if toyWalkTo(ctx, config.Serve[order.spot], 1.6, 8) then
                                    local beforeHold = holdText
                                    local ok = toyFire(ctx, "Give",
                                        string.format("order=%d spot=%s toy=%s",
                                            order.id, tostring(order.spot), held.kind),
                                        function()
                                            return attr(character, "ToyHold", "") ~= beforeHold
                                                or attr(order.inst, "Got", "") ~= order.gotStr
                                                or attr(order.inst, "State") ~= "Waiting"
                                        end,
                                        "Give", order.id)
                                    if ok then
                                        toyStats.attempts = toyStats.attempts + 1
                                        toyStats.served = toyStats.served + 1
                                        acted = true
                                        setLast("Toymaker", "Give " .. held.kind
                                            .. " served=" .. toyStats.served)
                                    end
                                end
                                break
                            end
                        end
                        if acted then break end
                    end
                end
                if acted then break end
            end
        end

        -- 4. Pack di bench kosong
        if not acted then
            local allOrders = {}
            for _, order in ipairs(guests) do table.insert(allOrders, order) end
            for _, order in ipairs(mails) do table.insert(allOrders, order) end
            local emptyBench = nil
            for benchIdx = 1, 2 do
                local benchInst = ctx.bench:FindFirstChild(tostring(benchIdx))
                if not benchInst or attr(benchInst, "By") == nil then
                    emptyBench = benchIdx
                    break
                end
            end
            if emptyBench then
                for _, held in ipairs(holdItems) do
                    if not held.wrapped then
                        local paper, needed = "RedStripes", false
                        for _, order in ipairs(allOrders) do
                            for _, needKind in ipairs(order.missing) do
                                if needKind == held.kind then
                                    paper = order.paper
                                    needed = true
                                    break
                                end
                            end
                            if needed then break end
                        end
                        if needed and toyWalkTo(ctx, config.Bench.Stand[emptyBench], 1.6, 8) then
                            local benchIdx = emptyBench
                            toyLastPackOpen = nil
                            local beforeHold = holdText
                            local startOk = toyFire(ctx, "PackStart",
                                string.format("bench=%d toy=%s", benchIdx, held.kind),
                                function()
                                    local benchInst = ctx.bench:FindFirstChild(tostring(benchIdx))
                                    return (benchInst and attr(benchInst, "By") == LP.UserId)
                                        or (toyLastPackOpen and toyLastPackOpen.bench == benchIdx)
                                        or attr(character, "ToyHold", "") ~= beforeHold
                                end,
                                "PackStart", benchIdx, held.kind)
                            if startOk then
                                bWaitActive(toyActive, 0.25)
                                local holdBeforeDone = attr(character, "ToyHold", "")
                                local doneOk = toyFire(ctx, "PackDone",
                                    string.format("bench=%d paper=%s", benchIdx, paper),
                                    function()
                                        local benchInst = ctx.bench:FindFirstChild(tostring(benchIdx))
                                        return attr(character, "ToyHold", "") ~= holdBeforeDone
                                            or (benchInst and attr(benchInst, "By") == nil)
                                    end,
                                    "PackDone", benchIdx, paper, 1)
                                if doneOk then
                                    toyStats.attempts = toyStats.attempts + 1
                                    toyStats.packed = toyStats.packed + 1
                                    bWaitActive(toyActive, 0.2)
                                    acted = true
                                    setLast("Toymaker", "Pack " .. held.kind
                                        .. " paper=" .. paper)
                                end
                            end
                        end
                        if acted then break end
                    end
                end
            end
        end

        -- 5-8. Take / Make / Ring biasa / Idle
        if not acted then
            local allOrders = {}
            for _, order in ipairs(guests) do table.insert(allOrders, order) end
            for _, order in ipairs(mails) do table.insert(allOrders, order) end
            local needCounts, needOrder = {}, {}
            for _, order in ipairs(allOrders) do
                for _, needKind in ipairs(order.missing) do
                    if not needCounts[needKind] then
                        table.insert(needOrder, needKind)
                    end
                    needCounts[needKind] = (needCounts[needKind] or 0) + 1
                end
            end
            for _, held in ipairs(holdItems) do
                if (needCounts[held.kind] or 0) > 0 then
                    needCounts[held.kind] = needCounts[held.kind] - 1
                end
            end
            local trayToys, pendingCounts = {}, {}
            local trayCount, pendingCount = 0, 0
            for _, toyInst in ipairs(ctx.toys:GetChildren()) do
                local toyId = tonumber(toyInst.Name)
                local toyKind = attr(toyInst, "Kind")
                if toyId and toyKind then
                    if attr(toyInst, "Slot") ~= nil then
                        trayCount = trayCount + 1
                        table.insert(trayToys, { id = toyId, inst = toyInst, kind = toyKind })
                    else
                        pendingCount = pendingCount + 1
                        pendingCounts[toyKind] = (pendingCounts[toyKind] or 0) + 1
                    end
                end
            end

            if not holdFull then
                for _, trayToy in ipairs(trayToys) do
                    if (needCounts[trayToy.kind] or 0) > 0 then
                        if toyWalkTo(ctx, config.Tray.Stand, 1.6, 8) then
                            local beforeHold = holdText
                            local ok = toyFire(ctx, "Take",
                                string.format("toyId=%d kind=%s", trayToy.id, trayToy.kind),
                                function()
                                    return not trayToy.inst.Parent
                                        or attr(character, "ToyHold", "") ~= beforeHold
                                end,
                                "Take", trayToy.id)
                            if ok then
                                toyStats.attempts = toyStats.attempts + 1
                                acted = true
                                setLast("Toymaker", "Take " .. trayToy.kind)
                            end
                        end
                        break
                    end
                end
            end

            if not acted and pendingCount < (config.Machine.Pending or 3)
                and trayCount < (config.Tray.Max or 6) then
                local trayCounts = {}
                for _, trayToy in ipairs(trayToys) do
                    trayCounts[trayToy.kind] = (trayCounts[trayToy.kind] or 0) + 1
                end
                local makeKind = nil
                for _, kind in ipairs(needOrder) do
                    local supply = (trayCounts[kind] or 0) + (pendingCounts[kind] or 0)
                    if (needCounts[kind] or 0) > supply then
                        makeKind = kind
                        break
                    end
                end
                if makeKind and toyWalkTo(ctx, config.Machine.Stand, 1.6, 9) then
                    local beforeCount = #ctx.toys:GetChildren()
                    local ok = toyFire(ctx, "Make", "kind=" .. makeKind .. " grade=1",
                        function()
                            return #ctx.toys:GetChildren() > beforeCount
                        end,
                        "Make", makeKind, 1)
                    if ok then
                        toyStats.attempts = toyStats.attempts + 1
                        toyStats.made = toyStats.made + 1
                        acted = true
                        setLast("Toymaker", "Make " .. makeKind .. " made=" .. toyStats.made)
                    end
                end
            end

            if not acted and #queue > 0 then
                if toyWalkTo(ctx, config.Till.Stand, 1.6, 8) then
                    local beforeEarnings = jobEarnings() or 0
                    local firstQueue = queue[1]
                    local ok = toyFire(ctx, "Ring",
                        string.format("till=%d earnings=%s->?", #queue, tostring(beforeEarnings)),
                        function()
                            return (jobEarnings() or 0) > beforeEarnings
                                or not firstQueue.inst.Parent
                                or attr(firstQueue.inst, "AtTill") ~= true
                        end,
                        "Ring")
                    if ok then
                        toyStats.attempts = toyStats.attempts + 1
                        toyStats.rung = toyStats.rung + 1
                        acted = true
                        setLast("Toymaker", "Ring till=" .. #queue)
                    end
                end
            end

            if not acted then
                if pendingCount > 0 then
                    setStage("Waiting for conveyor")
                    setLast("Toymaker", "Waiting for conveyor")
                    toyWalkTo(ctx, config.Tray.Stand, 1.8, 5)
                else
                    setStage("Waiting for guests")
                    setLast("Toymaker", "Waiting for guests")
                end
                bWaitActive(toyActive, 0.25)
            end
        end
        bWaitActive(toyActive, 0.06)
    end
    toyStopMove()
    if not toyActive() then
        return false, "cancelled"
    end
    logHist("TOY", string.format(
        "PASS cycle made=%d packed=%d served=%d shipped=%d rung=%d tasks=%s earnings=%s",
        toyStats.made, toyStats.packed, toyStats.served, toyStats.shipped,
        toyStats.rung, tostring(jobTasks()), tostring(jobEarnings())))
    return true
end

registerFeature("autoToymaker", {
    label = "Auto Toymaker",
    tab = "Toymaker",
    priority = 50,
    runCycle = toyCycle,
    onEnable = function()
        toyLastRefusal = nil
        toyLastPackOpen = nil
        logHist("TOY", "intent enabled=true target=ToyWorkshop")
    end,
    stop = function(reason)
        toyLastRefusal = nil
        toyStopMove()
        logHist("TOY", "stop reason=" .. tostring(reason))
    end,
})

]===])

runFragment("c_market_paint", [===[
-- ============================================================
-- Fragment C: Market + Painting (L2Roburbia)
-- Ditulis sendiri dari spec fungsional market_paint.md.
-- Market: natural mop / instant clean / cart train / guard.
-- Paint: easel scan, lukis, monitor stall, jual satuan/batch.
-- ============================================================

-- ============================ MARKET: STATE ============================
local mktCfg = nil          -- MarketConfig (module game)
local mktRemote = nil       -- MarketJob.Remote
local mktSpillsFolder = nil -- MarketJob.State.Spills
local mktDoorToggle = nil   -- DowntownDoorToggle
local mktCartsMod = nil     -- lazy module client (false = gagal)
local mktSpillsMod = nil
local mktMotionMod = nil
local mktEventConn = nil
local mktLastRefusal = nil  -- {reason=, arg=, at=}
local mktPausedBy = nil     -- nama intruder (only-when-empty)
local mktPauseClearAt = 0
local mktInstantPausedBy = nil
local mktInstantPauseClearAt = 0
local mktSoapCooldown = {}      -- spillId -> os.clock siap lagi
local mktInstantCooldown = {}   -- spillId -> os.clock siap lagi (standalone)
local mktRecentDone = {}        -- spillId -> os.clock kadaluarsa abaikan
local mktSpillsCleaned = 0
local mktCartsDocked = 0
local mktLastWetPct = 100
local mktNextRinseAt = 0
local mktCartsCache = nil
local mktCartsCacheAt = 0
local mktCartsCacheModel = nil
local mktDoorsCache = nil
local mktDoorsCacheAt = 0
local mktDoorCooldown = {}
local mktLastDoorCheck = 0
local mktValidEdges = nil
local mktValidEdgesModel = nil
local mktHudCache = nil
local mktSteerSide = 0
local mktSteerSideUntil = 0
local mktCornerRescued = {}

local function mktNow()
    return os.clock()
end

local function mktClamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function mktServerTime()
    local ok, t = pcall(function() return Workspace:GetServerTimeNow() end)
    if ok and type(t) == "number" then return t end
    return os.time()
end

-- Resolve semua object market; return true bila siap.
local function mktResolve()
    if mktCfg and mktRemote and mktSpillsFolder then return true end
    local job = RS:FindFirstChild("MarketJob")
    if not job then return false end
    if not mktCfg then
        local cfgMod = job:FindFirstChild("MarketConfig")
        if cfgMod then
            local ok, res = pcall(require, cfgMod)
            if ok and type(res) == "table" then mktCfg = res end
        end
    end
    if not mktRemote then mktRemote = job:FindFirstChild("Remote") end
    if not mktSpillsFolder then
        local state = job:FindFirstChild("State")
        if state then mktSpillsFolder = state:FindFirstChild("Spills") end
    end
    if not mktDoorToggle then mktDoorToggle = RS:FindFirstChild("DowntownDoorToggle") end
    if mktRemote and not mktEventConn and mktRemote.OnClientEvent then
        mktEventConn = mktRemote.OnClientEvent:Connect(function(kind, arg1)
            if kind == "ToolRefused" or kind == "CartRefused" then
                mktLastRefusal = { reason = kind, arg = arg1, at = mktNow() }
                logHist("MARKET", "WARN refusal " .. tostring(kind))
            end
        end)
    end
    return mktCfg ~= nil and mktRemote ~= nil and mktSpillsFolder ~= nil
end

local function mktLazyModule(name, current)
    if current ~= nil then return current end
    local job = RS:FindFirstChild("MarketJob")
    local mod = job and job:FindFirstChild(name)
    if not mod then return false end
    local ok, res = pcall(require, mod)
    if ok and type(res) == "table" then return res end
    return false
end

local function mktJobId()
    return mktCfg and mktCfg.JobId or nil
end

local function mktFloorY()
    return (mktCfg and type(mktCfg.FloorY) == "number" and mktCfg.FloorY) or 0
end

local function mktLotY()
    return (mktCfg and type(mktCfg.LotY) == "number" and mktCfg.LotY) or mktFloorY()
end

local function mktMarketModel()
    if not mktCfg or type(mktCfg.Market) ~= "function" then return nil end
    local ok, res = pcall(mktCfg.Market)
    if ok then return res end
    return nil
end

local function mktLocal(worldPos)
    if not mktCfg or type(mktCfg.Local) ~= "function" then return nil end
    local ok, res = pcall(mktCfg.Local, worldPos)
    if ok and res then return res end
    return nil
end

local function mktWorld(x, z, y)
    if mktCfg and type(mktCfg.World) == "function" then
        local ok, res = pcall(mktCfg.World, x, z, y)
        if ok and res then return res end
    end
    return Vector3.new(x, y or mktFloorY(), z)
end

local function mktPlayerLocal()
    local r = root()
    if not r then return nil end
    return mktLocal(r.Position)
end

local function mktIsInsideLocal(l)
    return l ~= nil and l.X >= 1 and l.Z >= 1.5
end

local function mktInInterior(l)
    return l ~= nil and l.X >= -0.5 and l.X <= 64.5 and l.Z >= -0.5 and l.Z <= 54.5
end

local function mktInWorkZone(l)
    return l ~= nil and l.X >= -62 and l.X <= 72 and l.Z >= -18 and l.Z <= 72
end

local function mktDistXZ(a, b)
    local dx, dz = a.X - b.X, a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function mktFire(...)
    if not mktRemote then return false end
    local args = { ... }
    local ok = pcall(function() mktRemote:FireServer(unpack(args)) end)
    return ok
end

-- ============================ MARKET: PINTU ============================
local function mktOpenNearDoors()
    if not mktDoorToggle then return end
    local now = mktNow()
    if now - mktLastDoorCheck < 0.25 then return end
    mktLastDoorCheck = now
    local r = root()
    local model = mktMarketModel()
    if not r or not model then return end
    if not mktDoorsCache or now - mktDoorsCacheAt > 15 then
        mktDoorsCache = {}
        mktDoorsCacheAt = now
        local ok, tagged = pcall(function() return CollectionService:GetTagged("DowntownDoor") end)
        if ok and tagged then
            for _, door in ipairs(tagged) do
                if door:IsDescendantOf(model) then
                    mktDoorsCache[#mktDoorsCache + 1] = door
                end
            end
        end
    end
    for _, door in ipairs(mktDoorsCache) do
        if door.Parent and attr(door, "DoorOpen", false) ~= true then
            if (mktDoorCooldown[door] or 0) <= now then
                local ok, pivot = pcall(function() return door:GetPivot() end)
                if ok and pivot then
                    local point = (pivot * CFrame.new(-1.65, 0, 0)).Position
                    if mktDistXZ(point, r.Position) < 18 then
                        mktDoorCooldown[door] = now + 1.2
                        pcall(function() mktDoorToggle:FireServer(door) end)
                    end
                end
            end
        end
    end
end

-- ============================ MARKET: GUARD PEMAIN LAIN ============================
-- Posisi lokal pemain lain: HRP bila ter-replikasi, fallback MapPos.
local function mktOtherLocal(player)
    local ch = player.Character
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if hrp then return mktLocal(hrp.Position), hrp end
    local mp = attr(player, "MapPos", nil)
    if mp and mktCfg and type(mktCfg.Frame) == "function" then
        local ok, frame = pcall(mktCfg.Frame)
        if ok and frame then
            return mktLocal(Vector3.new(mp.X, frame.Position.Y, mp.Y)), nil
        end
    end
    return nil, nil
end

local function mktFindIntruder()
    -- only-when-empty: shift Market ATAU di dalam interior
    local jobId = mktJobId()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LP then
            if jobId and attr(player, "JobShift", nil) == jobId then
                return player, "working Market"
            end
            local l = mktOtherLocal(player)
            if l and mktInInterior(l) and math.abs(l.Y - mktFloorY()) < 18 then
                return player, "inside Market"
            end
        end
    end
    return nil, nil
end

local function mktFindOccupant()
    -- pause-instant: siapa pun di interior (tanpa cek shift)
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LP then
            local l = mktOtherLocal(player)
            if l and mktInInterior(l) and math.abs(l.Y - mktFloorY()) < 18 then
                return player, "inside the store"
            end
        end
    end
    return nil, nil
end

local function mktModeLabel()
    if S.autoMarket and S.marketInstantClean then return "Auto Market" end
    if S.autoMarket then return "Auto Market (Natural Fallback)" end
    if S.marketInstantClean then return "Standalone Instant Clean" end
    return "Instant Clean"
end

-- true = sedang pause (jangan kerja). Mengurus notify/webhook/resume.
local function mktCheckEmptyGuard()
    if not S.marketOnlyWhenEmpty then
        mktPausedBy = nil
        mktPauseClearAt = 0
        return false
    end
    local intruder, reason = mktFindIntruder()
    if intruder then
        if mktPausedBy ~= intruder.Name then
            local first = mktPausedBy == nil
            mktPausedBy = intruder.Name
            if first then
                logHist("MARKET", "WARN paused: " .. intruder.Name .. " is " .. tostring(reason)
                    .. ". Waiting until the market is empty...")
                notify("Market Paused", intruder.Name .. " is " .. tostring(reason))
                webhookEmit("marketPause", "Market Paused",
                    intruder.Name .. " is " .. tostring(reason),
                    { { name = "Mode", value = mktModeLabel(), inline = true } },
                    0xF59E0B, "marketPause:pause", 5)
            end
        end
        mktPauseClearAt = 0
        return true
    end
    if mktPausedBy then
        if mktPauseClearAt == 0 then mktPauseClearAt = mktNow() + 1.2 end
        if mktNow() < mktPauseClearAt then return true end
        logHist("MARKET", "PASS market empty (was " .. tostring(mktPausedBy) .. ") mode=" .. mktModeLabel())
        notify("Market Resumed", "Market is empty - resuming.")
        webhookEmit("marketPause", "Market Resumed", "Market is empty - resuming cleaning.",
            { { name = "Mode", value = mktModeLabel(), inline = true } },
            0x22C55E, "marketPause:resume", 5)
        mktPausedBy = nil
        mktPauseClearAt = 0
    end
    return false
end

-- Instant clean efektif saat ini? Mengurus pause-instant + webhook.
local function mktInstantEffective()
    if not S.marketInstantClean then return false end
    if mktPausedBy then return false end
    if not S.marketPauseInstantWhenOccupied then
        mktInstantPausedBy = nil
        mktInstantPauseClearAt = 0
        return true
    end
    local occupant, reason = mktFindOccupant()
    if occupant then
        if mktInstantPausedBy ~= occupant.Name then
            local first = mktInstantPausedBy == nil
            mktInstantPausedBy = occupant.Name
            if first then
                local mode = S.autoMarket and "Auto Market (Natural Fallback)" or "Standalone Instant Clean"
                logHist("MARKET", "WARN Instant Clean paused: " .. occupant.Name .. " is " .. tostring(reason))
                notify("Instant Clean Paused", occupant.Name .. " is " .. tostring(reason))
                webhookEmit("marketPause", "Instant Clean Paused",
                    occupant.Name .. " is " .. tostring(reason),
                    { { name = "Mode", value = mode, inline = true } },
                    0xF59E0B, "marketInstantPause:pause", 5)
            end
        end
        mktInstantPauseClearAt = 0
        return false
    end
    if mktInstantPausedBy then
        if mktInstantPauseClearAt == 0 then mktInstantPauseClearAt = mktNow() + 1.5 end
        if mktNow() < mktInstantPauseClearAt then return false end
        local mode = S.autoMarket and "Auto Market" or "Standalone Instant Clean"
        logHist("MARKET", "PASS store clear (was " .. tostring(mktInstantPausedBy) .. ") mode=" .. mode)
        notify("Instant Clean Resumed", "Store is clear - Instant Clean is back on.")
        webhookEmit("marketPause", "Instant Clean Resumed", "Store is clear - Instant Clean is back on.",
            { { name = "Mode", value = mode, inline = true } },
            0x22C55E, "marketInstantPause:resume", 5)
        mktInstantPausedBy = nil
        mktInstantPauseClearAt = 0
    end
    return true
end

-- ============================ MARKET: GRAF NAVIGASI ============================
local mktNodes = {
    { 29.8, -5.5 }, { 29.8, 5.2 }, { 5.15, 5.2 }, { 38.5, 5.2 }, { 5.15, 17 },
    { 12.75, 16.3 }, { 20.25, 16.3 }, { 28.5, 16.3 }, { 29.8, 16.3 }, { 39, 16.3 },
    { 5.15, 37.6 }, { 12.75, 37.6 }, { 20.25, 37.6 }, { 28.5, 37.6 }, { 40.5, 37.6 },
    { 40.5, 20.8 }, { 56.8, 20.8 }, { 41, 33.5 }, { 56.8, 33.5 }, { 56.8, 5.2 },
    { 9.5, 17 }, { -4.5, 17 }, { -10.75, 15.5 }, { -4.5, -5.5 },
}
local mktEdges = {
    { 1, 2 }, { 2, 3 }, { 2, 4 }, { 2, 9 }, { 4, 20 }, { 3, 5 }, { 5, 21 },
    { 21, 6 }, { 6, 7 }, { 7, 8 }, { 8, 9 }, { 9, 10 }, { 5, 11 }, { 6, 12 },
    { 7, 13 }, { 8, 14 }, { 11, 12 }, { 12, 13 }, { 13, 14 }, { 14, 15 },
    { 10, 16 }, { 16, 17 }, { 16, 18 }, { 15, 18 }, { 18, 19 }, { 17, 19 },
    { 17, 20 }, { 5, 22 }, { 22, 23 }, { 1, 24 }, { 24, 22 },
}
local mktOutsideNode = { [1] = true, [22] = true, [23] = true, [24] = true }

local function mktNodeDist(a, b)
    local dx = mktNodes[a][1] - mktNodes[b][1]
    local dz = mktNodes[a][2] - mktNodes[b][2]
    return math.sqrt(dx * dx + dz * dz)
end

-- Raycast garis lantai antar dua titik lokal; true = bebas.
local function mktLineClear(x1, z1, x2, z2)
    local y = (x1 >= 1 and z1 >= 1.5) and (mktFloorY() + 2.2) or (mktLotY() + 2.2)
    local from = mktWorld(x1, z1, y)
    local to = mktWorld(x2, z2, y)
    local dir = to - from
    if dir.Magnitude < 0.1 then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local exclude = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then exclude[#exclude + 1] = player.Character end
    end
    local props = Workspace:FindFirstChild("MarketJobProps")
    if props then exclude[#exclude + 1] = props end
    params.FilterDescendantsInstances = exclude
    params.RespectCanCollide = true
    params.IgnoreWater = true
    local ok, hit = pcall(function() return Workspace:Raycast(from, dir, params) end)
    if not ok then return true end
    return hit == nil
end

local function mktGetValidEdges()
    local model = mktMarketModel()
    if mktValidEdges and mktValidEdgesModel == model then return mktValidEdges end
    local valid = {}
    for _, e in ipairs(mktEdges) do
        local a, b = e[1], e[2]
        if mktOutsideNode[a] or mktOutsideNode[b]
            or mktLineClear(mktNodes[a][1], mktNodes[a][2], mktNodes[b][1], mktNodes[b][2]) then
            valid[#valid + 1] = e
        end
    end
    if #valid < 10 then valid = mktEdges end
    mktValidEdges = valid
    mktValidEdgesModel = model
    return valid
end

local function mktNearestNode(l, wantOutside)
    local best, bestScore = nil, math.huge
    for i, node in ipairs(mktNodes) do
        local outside = mktOutsideNode[i] == true
        if outside == wantOutside then
            local dx, dz = node[1] - l.X, node[2] - l.Z
            local d = math.sqrt(dx * dx + dz * dz)
            local score = d
            if d <= 26 and mktLineClear(l.X, l.Z, node[1], node[2]) then
                score = d - 4 -- prefer garis lurus bebas
            end
            if score < bestScore then
                bestScore = score
                best = i
            end
        end
    end
    return best
end

-- Dijkstra; return daftar indeks node dari start ke goal (tanpa start).
local function mktFindPath(startNode, goalNode)
    if not startNode or not goalNode then return {} end
    if startNode == goalNode then return { goalNode } end
    local adj = {}
    for _, e in ipairs(mktGetValidEdges()) do
        adj[e[1]] = adj[e[1]] or {}
        adj[e[2]] = adj[e[2]] or {}
        local w = mktNodeDist(e[1], e[2])
        adj[e[1]][#adj[e[1]] + 1] = { to = e[2], w = w }
        adj[e[2]][#adj[e[2]] + 1] = { to = e[1], w = w }
    end
    local dist, prev, done = {}, {}, {}
    for i = 1, #mktNodes do dist[i] = math.huge end
    dist[startNode] = 0
    while true do
        local u, best = nil, math.huge
        for i = 1, #mktNodes do
            if not done[i] and dist[i] < best then
                best = dist[i]
                u = i
            end
        end
        if not u or u == goalNode then break end
        done[u] = true
        for _, edge in ipairs(adj[u] or {}) do
            local nd = dist[u] + edge.w
            if nd < dist[edge.to] then
                dist[edge.to] = nd
                prev[edge.to] = u
            end
        end
    end
    if dist[goalNode] == math.huge then return {} end
    local path = {}
    local cur = goalNode
    while cur and cur ~= startNode do
        table.insert(path, 1, cur)
        cur = prev[cur]
    end
    return path
end

-- ============================ MARKET: JALAN ============================
-- Jalan lurus ke titik lokal. Return true / false, reason.
local function mktWalkRaw(x, z, y, tol, maxSec, abortFn)
    tol = tol or 2
    maxSec = maxSec or 9
    local target = mktWorld(x, z, y)
    local deadline = mktNow() + maxSec
    local lastMoveTo = 0
    local lastPos, lastPosAt = nil, mktNow()
    local lastGuard = 0
    while mktNow() < deadline do
        if abortFn and abortFn() then
            local h, rr = hum(), root()
            if h and rr then pcall(function() h:MoveTo(rr.Position) end) end
            return false, "cancelled"
        end
        local r, h = root(), hum()
        if not r or not h or h.Health <= 0 then return false, "character unavailable" end
        if mktDistXZ(r.Position, target) <= tol then return true end
        if mktNow() - lastGuard >= 0.4 then
            lastGuard = mktNow()
            if mktCheckEmptyGuard() then
                pcall(function() h:MoveTo(r.Position) end)
                return false, "guard"
            end
        end
        mktOpenNearDoors()
        if mktNow() - lastMoveTo >= 0.22 then
            lastMoveTo = mktNow()
            pcall(function() h:MoveTo(target) end)
        end
        if not lastPos then
            lastPos, lastPosAt = r.Position, mktNow()
        elseif mktNow() - lastPosAt >= 0.75 then
            if (r.Position - lastPos).Magnitude <= 0.55 then
                pcall(function() h.Jump = true end)
            end
            lastPos, lastPosAt = r.Position, mktNow()
        end
        task.wait(0.05)
    end
    local r = root()
    if r and mktDistXZ(r.Position, target) <= tol + 0.5 then return true end
    return false, "timeout"
end

-- Jalan via graf bila jauh/beda kelas indoor-outdoor.
local function mktWalkTo(x, z, y, tol, maxSec, stopAtTargetTol, abortFn)
    tol = tol or 1.8
    maxSec = maxSec or 8
    local l = mktPlayerLocal()
    if not l then return false, "character unavailable" end
    local targetLocal = Vector3.new(x, y or mktFloorY(), z)
    local dist = mktDistXZ(l, targetLocal)
    local sameClass = mktIsInsideLocal(l) == (x >= 1 and z >= 1.5)
    if dist <= tol and sameClass then return true end
    if dist > 7.5 or not sameClass then
        local startNode = mktNearestNode(l, not mktIsInsideLocal(l))
        local goalNode = mktNearestNode(targetLocal, not (x >= 1 and z >= 1.5))
        local path = mktFindPath(startNode, goalNode)
        -- buang node pertama bila sudah melewati 15% segmen pertama
        if #path >= 2 and startNode then
            local a, b = mktNodes[startNode], mktNodes[path[1]]
            local segLen = mktNodeDist(startNode, path[1])
            local dA = math.sqrt((l.X - a[1]) ^ 2 + (l.Z - a[2]) ^ 2)
            local dB = math.sqrt((l.X - b[1]) ^ 2 + (l.Z - b[2]) ^ 2)
            if segLen > 0 and dB < dA and dA > segLen * 0.15 then
                table.remove(path, 1)
            end
        end
        for idx, nodeIdx in ipairs(path) do
            if abortFn and abortFn() then return false, "cancelled" end
            local cur = mktPlayerLocal()
            if cur and stopAtTargetTol and mktDistXZ(cur, targetLocal) <= stopAtTargetTol then
                return true
            end
            local node = mktNodes[nodeIdx]
            local nodeY = mktOutsideNode[nodeIdx] and mktLotY() or mktFloorY()
            if cur then
                local dNode = math.sqrt((cur.X - node[1]) ^ 2 + (cur.Z - node[2]) ^ 2)
                if dNode > 2.2 then
                    local ok, reason = mktWalkRaw(node[1], node[2], nodeY, 2.2, 8, abortFn)
                    if not ok then return false, reason end
                end
            end
            if stopAtTargetTol and idx < #path then
                local cur2 = mktPlayerLocal()
                if cur2 and mktDistXZ(cur2, targetLocal) <= 7.5
                    and mktDistXZ(cur2, targetLocal) <= stopAtTargetTol then
                    return true
                end
            end
        end
    end
    return mktWalkRaw(x, z, y, tol, maxSec, abortFn)
end

local function mktFaceLocal(x, z)
    local r = root()
    if not r then return end
    local target = mktWorld(x, z, r.Position.Y)
    pcall(function()
        local h = hum()
        if h then h:MoveTo(r.Position) end
        r.CFrame = CFrame.lookAt(r.Position, Vector3.new(target.X, r.Position.Y, target.Z))
    end)
end

-- ============================ MARKET: TOOL / HUD ============================
local function mktTool()
    local ch = char()
    return ch and attr(ch, "MarketTool", nil) or nil
end

local function mktWaitToolCooldown(cd)
    local ch = char()
    if not ch then return end
    local at = attr(ch, "MarketToolAt", nil)
    if type(at) == "number" then
        local remain = cd - (mktServerTime() - at)
        if remain > 0 then task.wait(math.min(remain, cd)) end
    end
end

local function mktEnsureCarryTool(fast)
    if mktTool() == "Carry" then return true end
    local ch, r = char(), root()
    if not ch or not r then return false end
    -- bucket tertinggal 4.2..33.5 stud: jalan dulu ke bucket
    local bucket = attr(ch, "MarketBucket", nil)
    if bucket and type(bucket) == "userdata" then
        local ok, pos = pcall(function() return bucket.Position end)
        if ok and pos then
            local d = mktDistXZ(r.Position, pos)
            if d > 4.2 and d <= 33.5 and not fast then
                local bl = mktLocal(pos)
                if bl then mktWalkTo(bl.X, bl.Z, bl.Y, 2.8, 8, 2.8, nil) end
            end
        end
    end
    for attempt = 1, 2 do
        mktWaitToolCooldown(0.85)
        local now = mktServerTime()
        pcall(function()
            ch:SetAttribute("MarketBucket", nil)
            ch:SetAttribute("MarketToolAt", now)
            ch:SetAttribute("MarketTool", "Carry")
        end)
        mktFire("Tool", "Carry", now, nil)
        if fast then
            task.wait(0.06)
            return true
        end
        task.wait(0.38)
        if mktTool() == "Carry" then return true end
        if attempt == 1 then task.wait(0.85) end
    end
    return mktTool() == "Carry"
end

local function mktEnsureMopTool()
    if mktTool() == "Mop" then return true end
    local ch, r = char(), root()
    if not ch or not r then return false end
    -- game sedang mengganti tool: beri waktu
    if mktTool() ~= nil then task.wait(0.55) end
    if mktTool() == "Mop" then return true end
    mktWaitToolCooldown(0.82)
    local bucket = attr(ch, "MarketBucket", nil)
    local bucketCF = nil
    if bucket and type(bucket) == "userdata" then
        local ok = pcall(function() return bucket.Position end)
        if ok then bucketCF = bucket end
    end
    if not bucketCF then
        bucketCF = CFrame.new(r.Position + Vector3.new(1, -2.5, 0))
    end
    local now = mktServerTime()
    pcall(function()
        ch:SetAttribute("MarketBucket", bucketCF)
        ch:SetAttribute("MarketToolAt", now)
        ch:SetAttribute("MarketTool", "Mop")
    end)
    mktFire("Tool", "Mop", now, bucketCF)
    task.wait(0.18)
    return mktTool() == "Mop"
end

local function mktHud()
    local gui = LP:FindFirstChild("PlayerGui")
    local hud = gui and gui:FindFirstChild("MarketJobHUD")
    if not hud then
        mktHudCache = nil
        return nil
    end
    if mktHudCache and mktHudCache.hud == hud
        and mktHudCache.soapBtn and mktHudCache.soapBtn.Parent
        and mktHudCache.actionBtn and mktHudCache.actionBtn.Parent then
        return mktHudCache
    end
    local cache = { hud = hud, soapBtn = nil, actionBtn = nil, wetLabel = nil }
    local dryLabel, pctLabel = nil, nil
    for _, inst in ipairs(hud:GetDescendants()) do
        if (inst:IsA("TextButton") or inst:IsA("ImageButton")) and inst.Name == "Button" and inst.Parent then
            if inst.Parent.Name == "Soap" then cache.soapBtn = inst end
            if inst.Parent.Name == "Action" then cache.actionBtn = inst end
        elseif inst:IsA("TextLabel") then
            local text = tostring(inst.Text or "")
            if text == "MOP" and inst.Parent then
                for _, sib in ipairs(inst.Parent:GetChildren()) do
                    if sib:IsA("TextLabel") and sib ~= inst then cache.wetLabel = sib end
                end
            elseif text == "DRY" then
                dryLabel = inst
            elseif string.match(text, "^%d+%%$") then
                if not (inst.Parent and inst.Parent.Name == "Soap") then pctLabel = inst end
            end
        end
    end
    if not cache.wetLabel then cache.wetLabel = dryLabel or pctLabel end
    mktHudCache = cache
    return cache
end

local function mktWetPct()
    local hud = mktHud()
    if hud and hud.wetLabel and hud.wetLabel.Parent then
        local text = tostring(hud.wetLabel.Text or "")
        if text == "DRY" then
            mktLastWetPct = 0
            return 0
        end
        local pct = tonumber(string.match(text, "(%d+)%%"))
        if pct then
            mktLastWetPct = pct
            return pct
        end
    end
    return mktLastWetPct
end

local function mktFireButton(btn)
    if not btn or type(firesignal) ~= "function" then return false end
    local ok = pcall(firesignal, btn.Activated)
    return ok
end

-- ============================ MARKET: SPILL ============================
local function mktSpillInfo(inst)
    if not inst or not inst.Parent then return nil end
    local count = mktClamp(math.floor(tonumber(attr(inst, "Count", 6)) or 6), 1, 20)
    local clean = tonumber(attr(inst, "Clean", 0)) or 0
    local full = 2 ^ count - 1
    local id = tonumber(inst.Name) or inst.Name
    return {
        inst = inst, id = id,
        x = tonumber(attr(inst, "X", 0)) or 0,
        z = tonumber(attr(inst, "Z", 0)) or 0,
        count = count, clean = clean, full = full,
        kind = tostring(attr(inst, "Kind", "Water")),
        seed = attr(inst, "Seed", 1),
        dir = attr(inst, "Dir", 0),
        urgent = attr(inst, "Urgent", nil) ~= nil,
        active = clean < full,
    }
end

local function mktRefreshSpill(info)
    if not info or not info.inst or not info.inst.Parent then return nil end
    return mktSpillInfo(info.inst)
end

local function mktListSpills()
    local out = {}
    if not mktSpillsFolder then return out end
    for _, inst in ipairs(mktSpillsFolder:GetChildren()) do
        local info = mktSpillInfo(inst)
        if info and info.active then out[#out + 1] = info end
    end
    return out
end

local function mktSpillSticky(info)
    local kinds = mktCfg and mktCfg.Kinds
    local kind = kinds and kinds[info.kind]
    return kind ~= nil and kind.Sticky == true
end

local function mktRecordCleaned(info, earnBefore, failed)
    local fresh = mktRefreshSpill(info)
    local earnNow = jobEarnings()
    if failed then
        mktRecentDone[info.id] = mktNow() + 25
        logHist("MARKET", "FAIL spill id=" .. tostring(info.id) .. " kind=" .. info.kind
            .. " earn=" .. tostring(earnBefore) .. "->" .. tostring(earnNow))
        return false
    end
    mktRecentDone[info.id] = mktNow() + 4.5
    if earnNow > earnBefore then
        mktSpillsCleaned = mktSpillsCleaned + 1
        logHist("MARKET", string.format("PASS spill id=%s kind=%s clean=%d/%d earn=%s->%s total=%d",
            tostring(info.id), info.kind, fresh and fresh.clean or info.full, info.full,
            tostring(earnBefore), tostring(earnNow), mktSpillsCleaned))
        setLast("Market", "Spill bersih (" .. tostring(mktSpillsCleaned) .. ")")
    else
        logHist("MARKET", "INFO spill id=" .. tostring(info.id) .. " finished externally (earn="
            .. tostring(earnBefore) .. "->" .. tostring(earnNow) .. ")")
    end
    return true
end

-- Contestant: pemain lain yang sedang mengerjakan/mendekati spill ini.
-- Return "strong", "weak", atau nil.
local function mktContestant(info)
    local spillWorld = mktWorld(info.x, info.z, mktFloorY())
    local myLocal = mktPlayerLocal()
    local myDist = myLocal and mktDistXZ(myLocal, Vector3.new(info.x, 0, info.z)) or math.huge
    local jobId = mktJobId()
    local weak = false
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LP and player.Character then
            local hrp = player.Character:FindFirstChild("HumanoidRootPart")
            if hrp and math.abs(hrp.Position.Y - spillWorld.Y) < 12 then
                local tool = attr(player.Character, "MarketTool", nil)
                local working = (jobId and attr(player, "JobShift", nil) == jobId)
                    or tool == "Mop" or tool == "Fetch" or tool == "Carry"
                if working then
                    local d = mktDistXZ(hrp.Position, spillWorld)
                    if d <= 6.8 then return "strong" end
                    if tool == "Mop" and d <= (info.clean > 0 and 9.0 or 7.5) then return "strong" end
                    local vel = hrp.AssemblyLinearVelocity
                    local speedXZ = math.sqrt(vel.X ^ 2 + vel.Z ^ 2)
                    if speedXZ > 2 and d <= 12.5 and d < myDist - 2.5 then
                        local toSpill = Vector3.new(spillWorld.X - hrp.Position.X, 0, spillWorld.Z - hrp.Position.Z)
                        if toSpill.Magnitude > 0.1 then
                            local dot = Vector3.new(vel.X, 0, vel.Z).Unit:Dot(toSpill.Unit)
                            if dot > 0.68 then weak = true end
                        end
                    end
                    if d <= 9.0 then weak = true end
                end
            end
        end
    end
    if weak then return "weak" end
    return nil
end

local function mktChooseSpill()
    local l = mktPlayerLocal()
    if not l then return nil end
    local best, bestScore, reserve, reserveScore = nil, math.huge, nil, math.huge
    for _, info in ipairs(mktListSpills()) do
        if (mktRecentDone[info.id] or 0) <= mktNow() then
            local d = mktDistXZ(l, Vector3.new(info.x, 0, info.z))
            local contest = mktContestant(info)
            local remaining = info.count - 0 -- blob sisa kasar dari mask di bawah
            local cleanBits, tmp = 0, info.clean
            while tmp > 0 do
                if tmp % 2 == 1 then cleanBits = cleanBits + 1 end
                tmp = math.floor(tmp / 2)
            end
            remaining = info.count - cleanBits
            if contest == "strong" then
                if info.urgent and remaining >= 4 then
                    local score = d - 800
                    if score < reserveScore then reserve, reserveScore = info, score end
                end
            else
                local score = d
                if info.urgent then score = score - 1000 end
                if contest then score = score + 75 end
                if info.clean > 0 and remaining <= 2 then score = score + 30 end
                if score < bestScore then best, bestScore = info, score end
            end
        end
    end
    if best then return best, bestScore end
    return reserve, reserveScore
end

local function mktSpillAbortNeeded(info)
    local fresh = mktRefreshSpill(info)
    if not fresh or not fresh.active then return true end
    local l = mktPlayerLocal()
    if not l then return true end
    local d = mktDistXZ(l, Vector3.new(info.x, 0, info.z))
    if d > 6.2 then
        local contest = mktContestant(fresh)
        if contest == "strong" then return true end
        local cleanBits, tmp = 0, fresh.clean
        while tmp > 0 do
            if tmp % 2 == 1 then cleanBits = cleanBits + 1 end
            tmp = math.floor(tmp / 2)
        end
        if fresh.count - cleanBits <= 2 and contest ~= nil then return true end
    end
    return false
end

-- Semprot sabun ke spill. Return true bila terkirim/sudah ada sabun.
local function mktSquirtSoap(info)
    if mktTool() ~= "Mop" then return false end
    if (mktSoapCooldown[info.id] or 0) > mktNow() then return false end
    local worldPos = mktWorld(info.x, info.z, mktFloorY())
    mktSpillsMod = mktLazyModule("MarketSpills", mktSpillsMod)
    if mktSpillsMod and type(mktSpillsMod.SoapAt) == "function" then
        local ok, has = pcall(mktSpillsMod.SoapAt, worldPos)
        if ok and has == true then return true end
    end
    local ch = char()
    local squirtBefore = ch and attr(ch, "MarketSquirtAt", nil) or nil
    local hud = mktHud()
    if hud and hud.soapBtn and hud.soapBtn.Parent and type(firesignal) == "function" then
        if mktFireButton(hud.soapBtn) then
            task.wait(0.15)
            local squirtAfter = ch and attr(ch, "MarketSquirtAt", nil) or nil
            if squirtAfter ~= squirtBefore then
                mktSoapCooldown[info.id] = mktNow() + 5.5
                return true
            end
            return false -- tombol ada tapi tidak memicu: tanpa fallback remote
        end
    end
    mktFire("Squirt", mktServerTime(), worldPos)
    mktSoapCooldown[info.id] = mktNow() + 6.5
    return true
end

-- Bilas mop bila wet <= threshold. Return true bila wet naik.
local function mktRinseIfDry(threshold)
    threshold = threshold or 35
    if mktWetPct() > threshold then return false end
    if mktNow() < mktNextRinseAt then return false end
    local ch, r = char(), root()
    if not ch or not r then return false end
    local tool = mktTool()
    if tool ~= "Mop" and tool ~= "Fetch" then
        if not mktEnsureMopTool() then
            mktNextRinseAt = mktNow() + 1.5
            return false
        end
    end
    local bucket = attr(ch, "MarketBucket", nil)
    if not bucket or type(bucket) ~= "userdata" then
        if not mktEnsureMopTool() then
            mktNextRinseAt = mktNow() + 1.5
            return false
        end
        bucket = attr(ch, "MarketBucket", nil)
        if not bucket then
            mktNextRinseAt = mktNow() + 1.5
            return false
        end
    end
    local okPos, bucketPos = pcall(function() return bucket.Position end)
    if not okPos or not bucketPos then return false end
    if mktDistXZ(r.Position, bucketPos) > 4.2 then
        local bl = mktLocal(bucketPos)
        if bl then mktWalkTo(bl.X, bl.Z, bl.Y, 3.0, 8, 3.0, nil) end
    end
    task.wait(0.18)
    local wetBefore = mktWetPct()
    local hud = mktHud()
    if hud and hud.actionBtn then mktFireButton(hud.actionBtn) end
    task.wait(0.22)
    local act = attr(ch, "MarketAct", nil)
    local r2 = root()
    if act ~= "Rinse" and mktWetPct() <= wetBefore + 5
        and r2 and mktDistXZ(r2.Position, bucketPos) <= 5.0 then
        mktFire("Rinse", mktServerTime(), bucket)
    end
    local deadline = mktNow() + 3.2
    while mktNow() < deadline do
        if mktWetPct() >= 90 and attr(ch, "MarketAct", nil) == nil then break end
        task.wait(0.1)
    end
    local wetAfter = mktWetPct()
    if wetAfter > wetBefore then
        logHist("MARKET", string.format("PASS rinse wet=%d%%->%d%%", wetBefore, wetAfter))
        return true
    end
    mktNextRinseAt = mktNow() + 2.0
    logHist("MARKET", string.format("WARN rinse tidak menaikkan wet (%d%%->%d%%)", wetBefore, wetAfter))
    return false
end

-- Titik berdiri bebas di sekitar spill sejauh ~3.1 (untuk reposisi).
local function mktStandPoint(info, forceDir)
    local dirs = {}
    if forceDir then dirs[#dirs + 1] = forceDir end
    -- arah aisle terdekat: sumbu x/z dari posisi pemain ke spill
    local l = mktPlayerLocal()
    if l then
        local dx, dz = l.X - info.x, l.Z - info.z
        local len = math.sqrt(dx * dx + dz * dz)
        if len > 0.1 then dirs[#dirs + 1] = { dx / len, dz / len } end
    end
    dirs[#dirs + 1] = { 1, 0 }
    dirs[#dirs + 1] = { -1, 0 }
    dirs[#dirs + 1] = { 0, 1 }
    dirs[#dirs + 1] = { 0, -1 }
    dirs[#dirs + 1] = { 0.707, 0.707 }
    dirs[#dirs + 1] = { -0.707, 0.707 }
    dirs[#dirs + 1] = { 0.707, -0.707 }
    dirs[#dirs + 1] = { -0.707, -0.707 }
    for _, d in ipairs(dirs) do
        local px = mktClamp(info.x + d[1] * 3.1, 2.2, 60.5)
        local pz = mktClamp(info.z + d[2] * 3.1, 2.5, 42)
        if mktLineClear(px, pz, info.x, info.z) then
            return px, pz
        end
    end
    return mktClamp(info.x + 3.1, 2.2, 60.5), mktClamp(info.z, 2.5, 42)
end

local function mktPositionForSpill(info, forceDir)
    local l = mktPlayerLocal()
    if not l then return false end
    local d = mktDistXZ(l, Vector3.new(info.x, 0, info.z))
    if d > 3.8 then
        local ok = mktWalkTo(info.x, info.z, mktFloorY(), 3.3, 12, 3.3, function()
            return not featureEnabled("autoMarket") or mktSpillAbortNeeded(info)
        end)
        if not ok then
            local l2 = mktPlayerLocal()
            if not l2 or mktDistXZ(l2, Vector3.new(info.x, 0, info.z)) > 4.4 then
                return false
            end
        end
    elseif d < 2.1 or forceDir then
        local px, pz = mktStandPoint(info, forceDir)
        local deadline = mktNow() + 2
        while mktNow() < deadline do
            local cur = mktPlayerLocal()
            if not cur then break end
            local dSpill = mktDistXZ(cur, Vector3.new(info.x, 0, info.z))
            local dPoint = math.sqrt((cur.X - px) ^ 2 + (cur.Z - pz) ^ 2)
            if dSpill >= 2.5 or dPoint <= 0.7 then break end
            mktWalkRaw(px, pz, mktFloorY(), 0.7, 0.6, nil)
        end
    end
    mktFaceLocal(info.x, info.z)
    return true
end

-- Natural mop: berdiri menghadap spill, game membersihkan blob sendiri.
local function mktCleanSpillNatural(info)
    local earnBefore = jobEarnings()
    logHist("MARKET", string.format("intent natural spill=%s kind=%s @ (%.1f,%.1f)",
        tostring(info.id), info.kind, info.x, info.z))
    setStage("Mopping natural")
    if not mktPositionForSpill(info, nil) then
        logHist("MARKET", "WARN natural spill=" .. tostring(info.id) .. " gagal posisi")
        return false
    end
    if not mktEnsureMopTool() then
        logHist("MARKET", "WARN natural spill=" .. tostring(info.id) .. " gagal tool Mop")
        return false
    end
    mktRinseIfDry(35)
    mktPositionForSpill(info, nil)
    mktFaceLocal(info.x, info.z)
    task.wait(0.22)
    mktSquirtSoap(info)

    local deadline = mktNow() + 24
    local lastClean = info.clean
    local lastChangeAt = mktNow()
    local lastSoapAt = mktNow()
    local repositions = 0
    local notSeekingSince = nil
    local forceDirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    while mktNow() < deadline do
        if not Session.alive or not featureEnabled("autoMarket") then return false, "cancelled" end
        if mktCheckEmptyGuard() then return false, "guard" end
        local fresh = mktRefreshSpill(info)
        if not fresh or not fresh.active then
            task.wait(0.28)
            return mktRecordCleaned(info, earnBefore, false)
        end
        if fresh.clean ~= lastClean then
            lastClean = fresh.clean
            lastChangeAt = mktNow()
            setLast("Market", string.format("Mopping %s %d/%d", info.kind, fresh.clean, fresh.full))
        end
        if mktInstantEffective() then
            logHist("MARKET", "INFO instant menjadi efektif, serahkan spill=" .. tostring(info.id))
            return nil -- sinyal: lanjut instant
        end
        if mktSpillAbortNeeded(fresh) then
            logHist("MARKET", "WARN spill=" .. tostring(info.id) .. " diambil orang/selesai, abort")
            return false
        end
        if mktWetPct() <= 25 then
            if mktRinseIfDry(25) then
                mktPositionForSpill(fresh, nil)
                mktFaceLocal(info.x, info.z)
            end
        end
        -- hadap melenceng?
        local r = root()
        if r then
            local target = mktWorld(info.x, info.z, r.Position.Y)
            local toTarget = Vector3.new(target.X - r.Position.X, 0, target.Z - r.Position.Z)
            if toTarget.Magnitude > 0.1 then
                local look = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
                if look.Magnitude > 0.1 and look.Unit:Dot(toTarget.Unit) < 0.92 then
                    mktFaceLocal(info.x, info.z)
                end
            end
            local l = mktPlayerLocal()
            local dSpill = l and mktDistXZ(l, Vector3.new(info.x, 0, info.z)) or 99
            local needReposition = dSpill > 4.4 or dSpill < 2.0
            -- MarketMotion Seeking
            mktMotionMod = mktLazyModule("MarketMotion", mktMotionMod)
            if mktMotionMod and type(mktMotionMod.State) == "function" then
                local ok, st = pcall(mktMotionMod.State, char())
                if ok and type(st) == "table" and st.Seeking ~= true then
                    if not notSeekingSince then notSeekingSince = mktNow() end
                    if mktNow() - notSeekingSince >= 0.75 then needReposition = true end
                else
                    notSeekingSince = nil
                end
            end
            if needReposition and repositions < 4 then
                repositions = repositions + 1
                local dir = repositions >= 2 and forceDirs[(repositions % 4) + 1] or nil
                logHist("MARKET", "WARN reposisi #" .. repositions .. " spill=" .. tostring(info.id)
                    .. " dist=" .. string.format("%.1f", dSpill))
                mktPositionForSpill(fresh, dir)
                mktFaceLocal(info.x, info.z)
                notSeekingSince = nil
            end
        end
        if mktNow() - lastSoapAt >= 1.0 then
            lastSoapAt = mktNow()
            mktSquirtSoap(fresh)
        end
        if mktNow() - lastChangeAt >= 3.0 then
            if repositions >= 4 then
                logHist("MARKET", "FAIL natural spill=" .. tostring(info.id) .. " stall, menyerah")
                return mktRecordCleaned(info, earnBefore, true)
            end
            repositions = repositions + 1
            if mktWetPct() <= 25 then mktRinseIfDry(25) end
            local dir = forceDirs[(repositions % 4) + 1]
            logHist("MARKET", "WARN stall spill=" .. tostring(info.id) .. " reposisi #" .. repositions)
            mktPositionForSpill(fresh, dir)
            mktFaceLocal(info.x, info.z)
            mktSquirtSoap(fresh)
            lastChangeAt = mktNow()
        end
        task.wait(0.15)
    end
    local fresh = mktRefreshSpill(info)
    if fresh and not fresh.active then
        return mktRecordCleaned(info, earnBefore, false)
    end
    return mktRecordCleaned(info, earnBefore, true)
end

-- Instant clean satu spill (di dalam Auto Market): dekati lalu Scrub maks 5x.
local function mktCleanSpillInstant(info)
    local earnBefore = jobEarnings()
    logHist("MARKET", string.format("intent instant spill=%s kind=%s @ (%.1f,%.1f)",
        tostring(info.id), info.kind, info.x, info.z))
    setStage("Instant cleaning")
    local ok = mktWalkTo(info.x, info.z, mktFloorY(), 1.5, 12, 1.5, function()
        return not featureEnabled("autoMarket") or mktSpillAbortNeeded(info)
    end)
    local fresh = mktRefreshSpill(info)
    if not fresh or not fresh.active then
        return mktRecordCleaned(info, earnBefore, false)
    end
    if not ok then
        local l = mktPlayerLocal()
        if not l or mktDistXZ(l, Vector3.new(info.x, 0, info.z)) > 4.4 then
            logHist("MARKET", "WARN instant spill=" .. tostring(info.id) .. " gagal mendekat")
            return false
        end
    end
    if not mktInstantEffective() then
        logHist("MARKET", "INFO instant tidak efektif, fallback natural spill=" .. tostring(info.id))
        return nil
    end
    if not mktEnsureMopTool() then
        logHist("MARKET", "WARN instant spill=" .. tostring(info.id) .. " gagal tool Mop")
        return false
    end
    if mktSpillSticky(info) then
        mktSquirtSoap(info)
        task.wait(0.30)
    end
    local layout = nil
    if mktCfg and type(mktCfg.Layout) == "function" then
        local okL, res = pcall(mktCfg.Layout, {
            Kind = info.kind, Seed = info.seed, Count = info.count,
            X = info.x, Z = info.z, Dir = info.dir,
        })
        if okL and type(res) == "table" then layout = res end
    end
    for attempt = 1, 5 do
        if not Session.alive or not featureEnabled("autoMarket") then return false, "cancelled" end
        if mktCheckEmptyGuard() then return false, "guard" end
        fresh = mktRefreshSpill(info)
        if not fresh or not fresh.active then
            return mktRecordCleaned(info, earnBefore, false)
        end
        if not mktInstantEffective() then
            logHist("MARKET", "INFO instant berhenti efektif di tengah, fallback natural")
            return nil
        end
        if attempt > 1 and layout then
            -- jalan ke blob sisa pertama
            for i = 1, info.count do
                local bit = 2 ^ (i - 1)
                if math.floor(fresh.clean / bit) % 2 == 0 and layout[i] then
                    mktWalkTo(layout[i].X, layout[i].Z, mktFloorY(), 1.4, 4, 1.4, nil)
                    break
                end
            end
            fresh = mktRefreshSpill(info) or fresh
        end
        local remainingMask = fresh.full - fresh.clean
        logHist("MARKET", string.format("intent Scrub spill=%s attempt=%d mask=%d",
            tostring(info.id), attempt, remainingMask))
        mktFire("Scrub", info.id, remainingMask)
        task.wait(0.45)
    end
    fresh = mktRefreshSpill(info)
    if fresh and not fresh.active then
        mktRecordCleaned(info, earnBefore, false)
        mktEnsureCarryTool(false)
        return true
    end
    logHist("MARKET", "FAIL instant spill=" .. tostring(info.id) .. " mask belum penuh setelah 5x")
    mktRecordCleaned(info, earnBefore, true)
    mktEnsureCarryTool(false)
    return false
end

local function mktCleanSpill(info)
    if mktInstantEffective() then
        local res, reason = mktCleanSpillInstant(info)
        if res ~= nil then return res, reason end
        -- nil = fallback natural
        local fresh = mktRefreshSpill(info)
        if not fresh or not fresh.active then return true end
        return mktCleanSpillNatural(fresh)
    end
    local res, reason = mktCleanSpillNatural(info)
    if res == nil then
        local fresh = mktRefreshSpill(info)
        if not fresh or not fresh.active then return true end
        return mktCleanSpillInstant(fresh)
    end
    return res, reason
end

-- Standalone Instant Clean: dipanggil driver tiap 0.25 dtk.
Session.stepInstantClean = function()
    if not S.marketInstantClean or S.autoMarket then return end
    if not Session.alive then return end
    if not mktResolve() then return end
    if jobShift() ~= mktJobId() then
        mktPausedBy = nil
        mktInstantPausedBy = nil
        return
    end
    if mktCheckEmptyGuard() then return end
    if not mktInstantEffective() then return end
    local r, h = root(), hum()
    if not r or not h or h.Health <= 0 then return end
    local best, bestDist = nil, 8.01
    for _, info in ipairs(mktListSpills()) do
        if (mktInstantCooldown[info.id] or 0) <= mktNow() then
            local worldPos = mktWorld(info.x, info.z, mktFloorY())
            local d = mktDistXZ(r.Position, worldPos)
            if d < bestDist then
                best, bestDist = info, d
            end
        end
    end
    if not best then return end
    if mktSpillSticky(best) and mktTool() == "Mop" then
        mktSquirtSoap(best)
    end
    local earnBefore = jobEarnings()
    local cleanBefore = best.clean
    local remainingMask = best.full - best.clean
    logHist("MARKET", string.format("intent standalone Scrub spill=%s dist=%.1f mask=%d",
        tostring(best.id), bestDist, remainingMask))
    mktFire("Scrub", best.id, remainingMask)
    mktInstantCooldown[best.id] = mktNow() + 0.75
    local spillId = best.id
    task.delay(0.40, function()
        if not Session.alive then return end
        local fresh = mktRefreshSpill(best)
        local earnNow = jobEarnings()
        if (fresh and not fresh.active) or earnNow > earnBefore then
            mktRecordCleaned(best, earnBefore, false)
        elseif fresh and fresh.clean <= cleanBefore then
            mktInstantCooldown[spillId] = mktNow() + 2.2
            logHist("MARKET", "WARN standalone Scrub spill=" .. tostring(spillId)
                .. " tidak naik, cooldown 2.2")
        end
    end)
end

-- ============================ MARKET: CART ============================
local function mktCartCap()
    local titles = mktCfg and mktCfg.Titles
    local cartCfg = mktCfg and mktCfg.Cart
    local caps = cartCfg and cartCfg.Cap
    if type(caps) == "table" then
        local title = lpAttr("JobShiftTitle", nil)
        local idx = 1
        if type(titles) == "table" and title then
            for i, t in ipairs(titles) do
                if t == title then idx = i break end
            end
        end
        local cap = caps[idx] or caps[1]
        if type(cap) == "number" and cap >= 1 then return math.floor(cap) end
    end
    return 2
end

local function mktCartConst(name, default)
    local cartCfg = mktCfg and mktCfg.Cart
    local v = cartCfg and cartCfg[name]
    if type(v) == "number" then return v end
    return default
end

-- batch, target, goalDriven
local function mktDesiredTrainSize()
    local cap = mktCartCap()
    local maxStray = math.floor(mktCartConst("MaxStray", 5))
    local mode = tostring(S.marketCartTrain or "Auto (Smart Batch)")
    if mode == "Single (1 Cart)" then return 1, 1, false end
    local n = tonumber(string.match(mode, "^(%d+)"))
    if n then
        local target = mktClamp(n, 1, cap)
        return math.min(target, maxStray), target, n > 1
    end
    local goal = tostring(lpAttr("MarketGoal", "") or "")
    local goalN = tonumber(string.match(goal, "train of (%d+)"))
    if goalN and goalN >= 2 then
        local target = mktClamp(goalN, 2, cap)
        return math.min(target, maxStray), target, true
    end
    return math.min(2, cap), cap, false
end

local function mktListCarts()
    local model = mktMarketModel()
    if not model then return {} end
    local now = mktNow()
    if mktCartsCache and mktCartsCacheModel == model and now - mktCartsCacheAt < 12 then
        local alive = {}
        for _, cart in ipairs(mktCartsCache) do
            if cart.Parent then alive[#alive + 1] = cart end
        end
        mktCartsCache = alive
        return alive
    end
    local carts = {}
    local lot = model:FindFirstChild("ParkingLot")
    if lot then
        for _, inst in ipairs(lot:GetChildren()) do
            if attr(inst, "CartState", nil) ~= nil then carts[#carts + 1] = inst end
        end
    end
    if #carts == 0 then
        for _, inst in ipairs(model:GetDescendants()) do
            if attr(inst, "CartState", nil) ~= nil then carts[#carts + 1] = inst end
        end
    end
    mktCartsCache = carts
    mktCartsCacheAt = now
    mktCartsCacheModel = model
    return carts
end

local function mktCartLocal(cart)
    local ok, pivot = pcall(function() return cart:GetPivot() end)
    if not ok or not pivot then return nil, nil end
    return mktLocal(pivot.Position), pivot
end

local function mktHeldCarts()
    local held = {}
    for _, cart in ipairs(mktListCarts()) do
        if attr(cart, "CartState", nil) == "Train"
            and attr(cart, "CartPusher", nil) == LP.UserId then
            held[#held + 1] = cart
        end
    end
    table.sort(held, function(a, b)
        return (tonumber(attr(a, "CartIndex", 99)) or 99) < (tonumber(attr(b, "CartIndex", 99)) or 99)
    end)
    return held
end

local function mktStrayCarts()
    local strays = {}
    for _, cart in ipairs(mktListCarts()) do
        if attr(cart, "CartState", nil) == "Stray"
            and attr(cart, "CartPusher", nil) == nil then
            local l = mktCartLocal(cart)
            if l and mktInWorkZone(l) and math.abs(l.Y - mktLotY()) <= 12 then
                strays[#strays + 1] = { cart = cart, localPos = l, inside = mktIsInsideLocal(l) }
            end
        end
    end
    return strays
end

local function mktReleaseTrain()
    Session.marketCartSteerDir = nil
    mktCartsMod = mktLazyModule("MarketCarts", mktCartsMod)
    if mktCartsMod and type(mktCartsMod.Release) == "function" then
        pcall(mktCartsMod.Release)
    else
        mktFire("Release")
    end
    logHist("MARKET", "intent Release cart train")
end

-- Hadap arah bebas sebelum grab (indoor saja).
local function mktAlignOutwardBeforeGrab()
    local l = mktPlayerLocal()
    local r = root()
    if not l or not r or not mktIsInsideLocal(l) then return end
    local bestDir, bestScore = nil, -math.huge
    for i = 0, 7 do
        local ang = i * math.pi / 4
        local dx, dz = math.cos(ang), math.sin(ang)
        -- ruang bebas: garis 4.5 stud ke arah itu
        local free = mktLineClear(l.X, l.Z, l.X + dx * 4.5, l.Z + dz * 4.5) and 4.5 or 1.5
        -- bonus arah aisle: sumbu dominan posisi lokal
        local aisleDot = math.abs(dx) > math.abs(dz) and math.abs(dx) or math.abs(dz)
        local score = free + 3.5 * aisleDot
        if score > bestScore then
            bestScore = score
            bestDir = { dx, dz }
        end
    end
    if bestDir and bestScore >= 4.5 then
        mktFaceLocal(l.X + bestDir[1] * 5, l.Z + bestDir[2] * 5)
    end
end

-- Grab/couple satu cart. index = CartIndex yang diklaim.
local function mktGrabCart(cart, index)
    if not cart or not cart.Parent then return false end
    if attr(cart, "CartState", nil) ~= "Stray" then return false end
    local ch = char()
    if not ch then return false end
    mktEnsureCarryTool(true)
    if index == 1 then mktAlignOutwardBeforeGrab() end
    local grabAt = mktNow()
    mktCartsMod = mktLazyModule("MarketCarts", mktCartsMod)
    if mktCartsMod and type(mktCartsMod.Grab) == "function" then
        pcall(mktCartsMod.Grab, cart)
    else
        pcall(function()
            cart:SetAttribute("CartPusher", LP.UserId)
            cart:SetAttribute("CartIndex", index)
            cart:SetAttribute("CartState", "Train")
            if index == 1 then
                ch:SetAttribute("MarketToolAt", mktServerTime())
                ch:SetAttribute("MarketTool", "Cart")
            end
        end)
        mktFire("Grab", cart)
    end
    -- verifikasi 0.26..0.60 dtk
    local deadline = mktNow() + 0.60
    task.wait(0.26)
    while mktNow() < deadline do
        if mktLastRefusal and mktLastRefusal.reason == "CartRefused"
            and mktLastRefusal.arg == cart and mktLastRefusal.at >= grabAt then
            logHist("MARKET", "FAIL grab CartRefused index=" .. tostring(index))
            return false
        end
        if attr(cart, "CartState", nil) == "Train"
            and attr(cart, "CartPusher", nil) == LP.UserId then
            if mktTool() ~= "Cart" then
                pcall(function() ch:SetAttribute("MarketTool", "Cart") end)
            end
            logHist("MARKET", "PASS grab cart index=" .. tostring(index))
            return true
        end
        task.wait(0.05)
    end
    logHist("MARKET", "FAIL grab cart index=" .. tostring(index) .. " state tidak berubah")
    return false
end

-- Ruang bebas blockcast dari posisi pemain ke arah unit (XZ).
local function mktFreeSpace(dirUnit, maxDist)
    local r = root()
    if not r then return 0 end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local exclude = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then exclude[#exclude + 1] = player.Character end
    end
    local props = Workspace:FindFirstChild("MarketJobProps")
    if props then exclude[#exclude + 1] = props end
    for _, cart in ipairs(mktListCarts()) do exclude[#exclude + 1] = cart end
    params.FilterDescendantsInstances = exclude
    params.RespectCanCollide = true
    params.IgnoreWater = true
    local origin = r.Position + Vector3.new(0, 1, 0)
    local ok, hit = pcall(function()
        return Workspace:Blockcast(CFrame.new(origin), Vector3.new(1.9, 2.2, 0.4),
            dirUnit * maxDist, params)
    end)
    if not ok or not hit then return maxDist end
    return hit.Distance
end

local function mktRotateXZ(v, degrees)
    local rad = math.rad(degrees)
    local cos, sin = math.cos(rad), math.sin(rad)
    return Vector3.new(v.X * cos - v.Z * sin, 0, v.X * sin + v.Z * cos)
end

-- Arah steer cerdas: hindari train mentok dinding saat belok.
local function mktComputeSteer(targetWorld, heldCount)
    local r = root()
    if not r then return nil end
    local toTarget = Vector3.new(targetWorld.X - r.Position.X, 0, targetWorld.Z - r.Position.Z)
    if toTarget.Magnitude < 0.1 then return nil end
    local targetUnit = toTarget.Unit
    local look = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
    if look.Magnitude < 0.1 then look = targetUnit else look = look.Unit end
    local hold = mktCartConst("Hold", 3.05)
    local pitch = mktCartConst("Pitch", 1.0)
    local nose = mktCartConst("Nose", 1.61)
    local need = hold + math.max(0, heldCount - 1) * pitch + nose + 0.45
    local freeFront = mktFreeSpace(look, need + 2)
    local freeTarget = mktFreeSpace(targetUnit, need + 2)
    local dotTarget = look:Dot(targetUnit)
    if freeFront >= need * 0.94 and dotTarget > -0.35 and freeTarget >= need * 0.88 then
        return targetUnit
    end
    -- ruang sangat sempit + belakang lega: mundur dulu
    local freeBack = mktFreeSpace(-look, 4)
    if freeFront < need * 0.6 and freeBack > 2.0 then
        return -look
    end
    -- belok menyamping, commit sisi 1.4 dtk
    local now = mktNow()
    if now >= mktSteerSideUntil or mktSteerSide == 0 then
        local leftDir = mktRotateXZ(look, 66)
        local rightDir = mktRotateXZ(look, -66)
        local leftScore = mktFreeSpace(leftDir, need) + 1.8 * leftDir:Dot(targetUnit)
        local rightScore = mktFreeSpace(rightDir, need) + 1.8 * rightDir:Dot(targetUnit)
        mktSteerSide = leftScore >= rightScore and 1 or -1
        mktSteerSideUntil = now + 1.4
    end
    local sideDir = mktRotateXZ(look, 66 * mktSteerSide)
    local mixed = look * 0.30 + sideDir * 0.95
    if mixed.Magnitude < 0.1 then return sideDir end
    return mixed.Unit
end

-- Drive train ke titik lokal. opts: {stopWhenNoCart, stopFn}
local function mktDriveTo(x, z, y, tol, timeout, opts)
    opts = opts or {}
    tol = tol or 2.2
    timeout = timeout or 10
    local target = mktWorld(x, z, y)
    local deadline = mktNow() + timeout
    local lastPos, lastPosAt = nil, mktNow()
    local stuckCycles = 0
    local reverseUntil = 0
    local waypointKey = string.format("%.1f,%.1f", x, z)
    while mktNow() < deadline do
        if not Session.alive or not featureEnabled("autoMarket") then
            Session.marketCartSteerDir = nil
            return false, "cancelled"
        end
        local r, h = root(), hum()
        if not r or not h or h.Health <= 0 then
            Session.marketCartSteerDir = nil
            return false, "character unavailable"
        end
        if mktDistXZ(r.Position, target) <= tol then
            Session.marketCartSteerDir = nil
            return true
        end
        if opts.stopFn and opts.stopFn() then
            Session.marketCartSteerDir = nil
            return true
        end
        local held = mktHeldCarts()
        if opts.stopWhenNoCart and #held == 0 then
            Session.marketCartSteerDir = nil
            return false, "no cart"
        end
        if mktCheckEmptyGuard() then
            Session.marketCartSteerDir = nil
            mktReleaseTrain()
            return false, "guard"
        end
        local l = mktPlayerLocal()
        if l and not mktInWorkZone(l) then
            Session.marketCartSteerDir = nil
            mktReleaseTrain()
            logHist("MARKET", "WARN keluar work zone saat drive, Release")
            return false, "out of work zone"
        end
        mktOpenNearDoors()
        if mktTool() ~= "Cart" and #held > 0 then
            local ch = char()
            if ch then pcall(function() ch:SetAttribute("MarketTool", "Cart") end) end
        end
        -- stuck detection
        if not lastPos then
            lastPos, lastPosAt = r.Position, mktNow()
        elseif mktNow() - lastPosAt >= 0.75 then
            if (r.Position - lastPos).Magnitude <= 0.45 and mktNow() >= reverseUntil then
                stuckCycles = stuckCycles + 1
                local reverseSec = math.min(1.55, 0.85 + 0.25 * stuckCycles)
                reverseUntil = mktNow() + reverseSec
                mktSteerSide = (stuckCycles % 2 == 0) and 1 or -1
                mktSteerSideUntil = reverseUntil + 1.4
                logHist("MARKET", "WARN drive stuck #" .. stuckCycles .. " mundur "
                    .. string.format("%.2f", reverseSec) .. "s")
                -- corner-stuck: 1 cart indoor, stuck >= 3, sekali per waypoint
                if stuckCycles >= 3 and #held == 1 and l and mktIsInsideLocal(l)
                    and not mktCornerRescued[waypointKey] then
                    mktCornerRescued[waypointKey] = true
                    Session.marketCartSteerDir = nil
                    logHist("MARKET", "WARN corner-stuck, Release + grab ulang")
                    mktReleaseTrain()
                    task.wait(0.30)
                    local cart = held[1]
                    local cl = mktCartLocal(cart)
                    if cl then
                        mktWalkTo(cl.X + 2.5, cl.Z, mktFloorY(), 1.4, 3, 1.4, nil)
                        mktGrabCart(cart, 1)
                    end
                    return mktDriveTo(x, z, y, tol, math.max(3, deadline - mktNow()), opts)
                end
            end
            lastPos, lastPosAt = r.Position, mktNow()
        end
        if mktNow() < reverseUntil then
            local look = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
            Session.marketCartSteerDir = look.Magnitude > 0.1 and -look.Unit or nil
        else
            Session.marketCartSteerDir = mktComputeSteer(target, math.max(1, #held))
        end
        task.wait(0.05)
    end
    Session.marketCartSteerDir = nil
    local r = root()
    if r and mktDistXZ(r.Position, target) <= tol + 0.5 then return true end
    return false, "timeout"
end

-- Drive mengikuti waypoint graf ke titik lokal.
local function mktDriveViaGraph(x, z, y, tol, timeoutPerNode)
    local l = mktPlayerLocal()
    if not l then return false, "character unavailable" end
    local targetLocal = Vector3.new(x, y or mktLotY(), z)
    local startNode = mktNearestNode(l, not mktIsInsideLocal(l))
    local goalNode = mktNearestNode(targetLocal, not (x >= 1 and z >= 1.5))
    local path = mktFindPath(startNode, goalNode)
    for _, nodeIdx in ipairs(path) do
        local node = mktNodes[nodeIdx]
        local nodeY = mktOutsideNode[nodeIdx] and mktLotY() or mktFloorY()
        local cur = mktPlayerLocal()
        if cur then
            local d = math.sqrt((cur.X - node[1]) ^ 2 + (cur.Z - node[2]) ^ 2)
            if d > 2.2 then
                local ok, reason = mktDriveTo(node[1], node[2], nodeY, 2.2,
                    timeoutPerNode or 12, { stopWhenNoCart = true })
                if not ok then return false, reason end
            end
        end
    end
    return mktDriveTo(x, z, y, tol or 2.2, timeoutPerNode or 12, { stopWhenNoCart = true })
end

-- Keluar toko dengan train: rute barat / selatan.
local function mktExitStoreWithTrain()
    local l = mktPlayerLocal()
    if not l or not mktIsInsideLocal(l) then return true end
    local held = #mktHeldCarts()
    local southFirst = held >= 3 or l.X >= 17
    local routes = {}
    local west = { { 9.5, 17 }, { 4.2, 17 }, { -4.5, 17 } }
    local south = { { 29.8, 5.2 }, { 29.8, -5.5 }, { -4.5, -5.5 } }
    if southFirst then
        routes = { south, west }
    else
        routes = { west, south }
    end
    for routeIdx, route in ipairs(routes) do
        local okAll = true
        -- ke titik pertama via graf, sisanya drive langsung
        local first = route[1]
        local ok = mktDriveViaGraph(first[1], first[2], mktFloorY(), 2.2, 12)
        if not ok then okAll = false end
        if okAll then
            for i = 2, #route do
                local p = route[i]
                local py = (p[1] < 1 or p[2] < 1.5) and mktLotY() or mktFloorY()
                local ok2 = mktDriveTo(p[1], p[2], py, 2.2, 12, { stopWhenNoCart = true })
                if not ok2 then okAll = false break end
            end
        end
        local cur = mktPlayerLocal()
        if okAll and cur and not mktIsInsideLocal(cur) then
            logHist("MARKET", "PASS keluar toko rute " .. (routeIdx == 1 and (southFirst and "selatan" or "barat") or "alternatif"))
            return true
        end
        if #mktHeldCarts() == 0 then return false end
        logHist("MARKET", "WARN rute keluar gagal, coba rute lain")
    end
    return false
end

local function mktTrainNose()
    local held = mktHeldCarts()
    local nose = mktCartConst("Nose", 1.61)
    if #held > 0 then
        local last = held[#held]
        local ok, pivot = pcall(function() return last:GetPivot() end)
        if ok and pivot then
            return pivot.Position + pivot.LookVector * nose
        end
    end
    local r = root()
    if not r then return nil end
    local hold = mktCartConst("Hold", 3.05)
    local pitch = mktCartConst("Pitch", 1.0)
    local look = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
    if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) else look = look.Unit end
    return r.Position + look * (hold + math.max(0, #held - 1) * pitch + nose)
end

-- Pilih stray berikutnya untuk couple. tried = set cart yang sudah dicoba.
local function mktPickNextStray(tried)
    local l = mktPlayerLocal()
    if not l then return nil end
    local held = #mktHeldCarts()
    local playerInside = mktIsInsideLocal(l)
    local bestIn, bestInDist, bestOut, bestOutDist = nil, math.huge, nil, math.huge
    for _, entry in ipairs(mktStrayCarts()) do
        if not tried[entry.cart] then
            local d = mktDistXZ(l, entry.localPos)
            if entry.inside then
                if d < bestInDist then bestIn, bestInDist = entry, d end
            else
                if d < bestOutDist then bestOut, bestOutDist = entry, d end
            end
        end
    end
    if playerInside then
        if bestIn and (held < 2 or (held == 2 and not bestOut and bestInDist < 22)) then
            return bestIn
        end
        if bestOut then return bestOut end
        return bestIn
    else
        if bestOut then return bestOut end
        return nil -- target indoor dari outdoor tidak bisa
    end
end

local function mktDockTrain()
    local held = mktHeldCarts()
    if #held == 0 then return true end
    local heldCount = #held
    local earnBefore = jobEarnings()
    local l = mktPlayerLocal()
    if l and mktIsInsideLocal(l) then
        if not mktExitStoreWithTrain() then
            logHist("MARKET", "FAIL dock: gagal keluar toko")
            mktReleaseTrain()
            task.wait(0.35)
            return false
        end
    end
    local cartCfg = mktCfg and mktCfg.Cart
    local rowX = (cartCfg and cartCfg.Row and type(cartCfg.Row.X) == "number" and cartCfg.Row.X) or -22
    local startZ = math.max(23.5, 19.5 + 2 * heldCount)
    local cur = mktPlayerLocal()
    -- detour menyeberang x~-10.75 pada z<21.5
    if cur and cur.Z < startZ - 2 then
        local detourX = cur.X < -10.75 and -19.5 or -3.5
        mktDriveTo(detourX, 24.5, mktLotY(), 2.6, 14, { stopWhenNoCart = true })
    end
    local waypoints = {
        { rowX, startZ, 3.2 },
        { rowX, math.max(18.5, startZ - 5.5), 2.6 },
        { rowX, 16.5, 2.4 },
        { rowX, 13.0, 2.2 },
        { rowX, 10.0, 2.2 },
    }
    for _, wp in ipairs(waypoints) do
        local ok, reason = mktDriveTo(wp[1], wp[2], mktLotY(), wp[3], 14, { stopWhenNoCart = true })
        if not ok then
            logHist("MARKET", "WARN dock waypoint (" .. wp[1] .. "," .. wp[2] .. ") " .. tostring(reason))
            if #mktHeldCarts() == 0 then break end
        end
    end
    Session.marketCartSteerDir = nil
    logHist("MARKET", "intent Dock held=" .. heldCount)
    mktFire("Dock")
    task.wait(0.6)
    Session.marketCartSteerDir = nil
    local earnNow = jobEarnings()
    if #mktHeldCarts() == 0 or earnNow > earnBefore then
        mktCartsDocked = mktCartsDocked + heldCount
        logHist("MARKET", string.format("PASS dock carts=%d earn=%s->%s total=%d",
            heldCount, tostring(earnBefore), tostring(earnNow), mktCartsDocked))
        setLast("Market", "Cart docked (" .. tostring(mktCartsDocked) .. ")")
        return true
    end
    logHist("MARKET", "FAIL dock, Release")
    mktReleaseTrain()
    task.wait(0.35)
    return false
end

-- Collect cart sampai target lalu dock. Anggaran 65 dtk.
local function mktCollectAndDock()
    local deadline = mktNow() + 65
    local tried = {}
    local waitedForSpawn = false
    while mktNow() < deadline do
        if not Session.alive or not featureEnabled("autoMarket") then
            Session.marketCartSteerDir = nil
            return false, "cancelled"
        end
        if mktCheckEmptyGuard() then
            Session.marketCartSteerDir = nil
            if #mktHeldCarts() > 0 then mktReleaseTrain() end
            return false, "guard"
        end
        local held = mktHeldCarts()
        if #held == 0 then
            Session.marketCartSteerDir = nil
            return true
        end
        local _, target, goalDriven = mktDesiredTrainSize()
        local cap = mktCartCap()
        if #held >= target or #held >= cap then
            return mktDockTrain()
        end
        setStage(string.format("Coupling cart %d/%d", #held + 1, target))
        local entry = mktPickNextStray(tried)
        if not entry then
            -- goal-driven: tunggu stray outdoor baru sekali
            local hasHome = false
            for _, cart in ipairs(mktListCarts()) do
                if attr(cart, "CartState", nil) == "Home" then hasHome = true break end
            end
            if goalDriven and #held < target and hasHome and not waitedForSpawn then
                waitedForSpawn = true
                logHist("MARKET", "intent tunggu stray baru (goal train " .. target .. ")")
                local l = mktPlayerLocal()
                if l and mktIsInsideLocal(l) then mktExitStoreWithTrain() end
                mktDriveTo(-22, 28, mktLotY(), 2.6, 14, { stopWhenNoCart = true })
                Session.marketCartSteerDir = nil
                local waitDeadline = math.min(deadline, mktNow() + 30)
                local found = false
                while mktNow() < waitDeadline do
                    if not featureEnabled("autoMarket") then return false, "cancelled" end
                    if mktCheckEmptyGuard() then
                        if #mktHeldCarts() > 0 then mktReleaseTrain() end
                        return false, "guard"
                    end
                    for _, e in ipairs(mktStrayCarts()) do
                        if not e.inside and not tried[e.cart] then found = true break end
                    end
                    if found then break end
                    task.wait(0.25)
                end
                if found then
                    -- lanjut loop collect
                else
                    logHist("MARKET", "WARN stray baru tidak muncul, dock apa adanya")
                    return mktDockTrain()
                end
            else
                return mktDockTrain()
            end
        else
            -- drive ke cart target, couple saat hidung dekat
            local cart = entry.cart
            local cl = entry.localPos
            local l = mktPlayerLocal()
            if entry.inside and l and not mktIsInsideLocal(l) then
                tried[cart] = true
            else
                if not entry.inside and l and mktIsInsideLocal(l) then
                    if not mktExitStoreWithTrain() then
                        tried[cart] = true
                    end
                end
                if not tried[cart] then
                    local coupled = false
                    local lastCoupleTry = 0
                    local driveTimeout = entry.inside and 14 or 20
                    local function tryCouple()
                        if coupled then return true end
                        if mktNow() - lastCoupleTry < 0.55 then return false end
                        local nose = mktTrainNose()
                        local r = root()
                        local okC, pivot = pcall(function() return cart:GetPivot() end)
                        if not okC or not pivot then return false end
                        local noseDist = nose and mktDistXZ(nose, pivot.Position) or math.huge
                        local hrpDist = r and mktDistXZ(r.Position, pivot.Position) or math.huge
                        if noseDist <= 3.6 or hrpDist <= 5.4 then
                            lastCoupleTry = mktNow()
                            Session.marketCartSteerDir = nil
                            if mktGrabCart(cart, #mktHeldCarts() + 1) then
                                coupled = true
                                return true
                            end
                            tried[cart] = true
                            return true -- berhenti drive, cart ini gagal
                        end
                        return false
                    end
                    local driveOk
                    if entry.inside then
                        driveOk = mktDriveViaGraph(cl.X, cl.Z, mktFloorY(), 2.2, driveTimeout)
                        if not coupled then tryCouple() end
                    else
                        driveOk = mktDriveTo(cl.X, cl.Z, mktLotY(), 2.2, driveTimeout, {
                            stopWhenNoCart = true,
                            stopFn = tryCouple,
                        })
                    end
                    if not coupled and not tried[cart] then
                        -- percobaan terakhir di titik akhir drive
                        lastCoupleTry = 0
                        tryCouple()
                    end
                    if not coupled then
                        tried[cart] = true
                        logHist("MARKET", "WARN couple gagal driveOk=" .. tostring(driveOk))
                    end
                end
            end
        end
        task.wait(0.1)
    end
    Session.marketCartSteerDir = nil
    if #mktHeldCarts() > 0 then return mktDockTrain() end
    return true
end

-- Pilih stray pertama: target>=2 -> indoor terjauh dari pintu; selain itu terdekat.
local function mktPickFirstStray(target)
    local l = mktPlayerLocal()
    if not l then return nil end
    local strays = mktStrayCarts()
    if #strays == 0 then return nil end
    if target >= 2 then
        local best, bestScore = nil, -math.huge
        for _, entry in ipairs(strays) do
            if entry.inside then
                local d1 = math.sqrt((entry.localPos.X - 29.8) ^ 2 + entry.localPos.Z ^ 2)
                local d2 = math.sqrt(entry.localPos.X ^ 2 + (entry.localPos.Z - 17) ^ 2)
                local score = math.min(d1, d2)
                if score > bestScore then best, bestScore = entry, score end
            end
        end
        if best then return best end
    end
    local best, bestDist = nil, math.huge
    for _, entry in ipairs(strays) do
        local d = mktDistXZ(l, entry.localPos)
        if d < bestDist then best, bestDist = entry, d end
    end
    return best
end

-- ============================ MARKET: RUN CYCLE ============================
local function mktRunCycle()
    if not mktResolve() then
        return false, "Market system still loading - retry in a moment."
    end
    if mktCheckEmptyGuard() then
        setStage("Paused (" .. tostring(mktPausedBy) .. " in Market)")
        setLast("Market", "Paused: " .. tostring(mktPausedBy))
        Session.marketCartSteerDir = nil
        task.wait(1.0)
        return true
    end
    local jobId = mktJobId()
    if jobId and jobShift() ~= jobId then
        local ok, reason = ensureJobShift(jobId, aliveCheck("autoMarket"))
        if not ok then return false, reason or "Could not start Market shift." end
    end
    if jobId and jobShift() ~= jobId then
        return false, "Market Attendant shift ended."
    end
    local r, h = root(), hum()
    if not r or not h or h.Health <= 0 then
        return false, "Your character is unavailable."
    end

    -- Prioritas 1: sedang pegang cart -> collect + dock
    if #mktHeldCarts() > 0 then
        local ok, reason = mktCollectAndDock()
        if reason == "cancelled" then return false, "cancelled" end
        task.wait(0.1)
        return true
    end

    -- Prioritas 2: rinse bila kering (instant tidak efektif)
    if not mktInstantEffective() and mktWetPct() <= 35 then
        if mktRinseIfDry(35) then
            task.wait(0.08)
            return true
        end
    end

    local spill, spillScore = mktChooseSpill()
    local strays = mktStrayCarts()
    local batch, target, goalDriven = mktDesiredTrainSize()

    -- Cart didahulukan?
    local cartFirst = false
    if #strays >= batch and batch > 0 then
        local hasUrgent = spill ~= nil and spill.urgent
        if not hasUrgent then
            if not spill or goalDriven or #strays >= target then
                cartFirst = true
            else
                local first = mktPickFirstStray(target)
                local l = mktPlayerLocal()
                if first and l then
                    local cartDist = mktDistXZ(l, first.localPos)
                    if cartDist < (spillScore or math.huge) - 10 then
                        cartFirst = true
                    end
                end
            end
        end
    end

    if cartFirst then
        local entry = mktPickFirstStray(target)
        if entry then
            setStage("Grabbing cart")
            logHist("MARKET", string.format("intent grab first cart @ (%.1f,%.1f) strays=%d target=%d",
                entry.localPos.X, entry.localPos.Z, #strays, target))
            local walkY = entry.inside and mktFloorY() or mktLotY()
            local ok = mktWalkTo(entry.localPos.X, entry.localPos.Z, walkY, 3.8, 14, 3.8, function()
                return not featureEnabled("autoMarket")
            end)
            if mktCheckEmptyGuard() then
                setStage("Paused (" .. tostring(mktPausedBy) .. " in Market)")
                return true
            end
            local freshState = attr(entry.cart, "CartState", nil)
            if freshState == "Stray" then
                if mktGrabCart(entry.cart, 1) then
                    local cok, reason = mktCollectAndDock()
                    if reason == "cancelled" then return false, "cancelled" end
                    return true
                end
            else
                logHist("MARKET", "WARN cart pertama sudah tidak Stray (walk ok=" .. tostring(ok) .. ")")
            end
            task.wait(0.2)
            return true
        end
    end

    if spill then
        local res, reason = mktCleanSpill(spill)
        if reason == "cancelled" then return false, "cancelled" end
        if reason == "guard" then
            setStage("Paused (" .. tostring(mktPausedBy) .. " in Market)")
            return true
        end
        task.wait(0.08)
        return true
    end

    if #strays > 0 then
        setStage(string.format("Waiting for spills / carts (%d/%d)", #strays, batch))
    else
        setStage("Waiting for spills")
    end
    setLast("Market", "Waiting for spills")
    task.wait(0.4)
    return true
end

registerFeature("autoMarket", {
    label = "Auto Market",
    tab = "Market",
    priority = 60,
    watchdog = 150,
    runCycle = mktRunCycle,
    onEnable = function()
        mktLastRefusal = nil
        mktCornerRescued = {}
        logHist("MARKET", "intent enabled=true mode=" .. tostring(S.marketCartTrain))
    end,
    stop = function(reason)
        Session.marketCartSteerDir = nil
        logHist("MARKET", "stop reason=" .. tostring(reason))
    end,
})

-- ============================ PAINT: STATE ============================
local paintCfg = nil        -- PaintingConfig
local paintMenu = nil       -- PaintingMenu (Is)
local paintRequest = nil    -- PaintingSystem.Remotes.Request
local paintReturnRemote = nil -- LifeSystem.ReturnToClaimedLot
local paintLifeRemotes = nil
local paintSoldCount = 0
local paintUnstuckTotal = 0
local paintState = { lastProg = nil, lastProgAt = 0, unstuckCount = 0 }
local paintRequestSellAll = false
local paintManualSelling = false
local paintAllFilledNotified = false
local paintPrevAutoSell = nil
local paintPrevFillAll = nil

local function paintResolve()
    if paintRequest and paintCfg then return true end
    local system = RS:FindFirstChild("PaintingSystem")
    if system then
        if not paintCfg then
            local mod = system:FindFirstChild("PaintingConfig")
            if mod then
                local ok, res = pcall(require, mod)
                if ok and type(res) == "table" then paintCfg = res end
            end
        end
        if not paintMenu then
            local mod = system:FindFirstChild("PaintingMenu")
            if mod then
                local ok, res = pcall(require, mod)
                if ok and type(res) == "table" then paintMenu = res end
            end
        end
        if not paintRequest then
            local remotes = system:FindFirstChild("Remotes")
            if remotes then paintRequest = remotes:FindFirstChild("Request") end
        end
    end
    local life = RS:FindFirstChild("LifeSystem")
    if life then
        if not paintReturnRemote then paintReturnRemote = life:FindFirstChild("ReturnToClaimedLot") end
        if not paintLifeRemotes then paintLifeRemotes = life:FindFirstChild("Remotes") end
    end
    return paintRequest ~= nil
end

local function paintStandDistance()
    local v = paintCfg and paintCfg.StandDistance
    return type(v) == "number" and v or 1.85
end

local function paintStandAside()
    local v = paintCfg and paintCfg.StandAside
    return type(v) == "number" and v or 0.45
end

local function paintIsRealEasel(inst)
    if not inst or not inst:IsA("Model") then return false end
    local itemId = attr(inst, "ItemId", nil)
    if itemId == "TT_Easel" then return false end
    if type(itemId) == "string" and string.sub(itemId, 1, 10) == "SkillEasel" then
        return true
    end
    if paintMenu and type(paintMenu.Is) == "function" then
        local ok, res = pcall(paintMenu.Is, inst)
        if ok and res == true then return true end
    end
    return false
end

local function paintFindAllEasels()
    paintResolve()
    local folder = Workspace:FindFirstChild("PlayerBuilds")
    local mine = folder and folder:FindFirstChild("Player_" .. tostring(LP.UserId))
    if not mine then return {} end
    local easels = {}
    for _, inst in ipairs(mine:GetChildren()) do
        if paintIsRealEasel(inst) then easels[#easels + 1] = inst end
    end
    if #easels == 0 then
        local ok, tagged = pcall(function() return CollectionService:GetTagged("PaintingEasel") end)
        if ok and tagged then
            for _, inst in ipairs(tagged) do
                if inst:IsDescendantOf(mine) and paintIsRealEasel(inst) then
                    easels[#easels + 1] = inst
                end
            end
        end
    end
    return easels
end

local function paintProgress(easel)
    local p = attr(easel, "EaselProgress", nil)
    return type(p) == "number" and p or nil
end

local function paintCounts(easels)
    local filled, partial, readyValue = 0, 0, 0
    for _, easel in ipairs(easels) do
        local p = paintProgress(easel)
        if p and p >= 1 then
            filled = filled + 1
            readyValue = readyValue + math.floor(tonumber(attr(easel, "EaselValue", 0)) or 0)
        elseif p and p > 0 then
            partial = partial + 1
        end
    end
    return filled, partial, readyValue
end

local function paintEaselDist(easel)
    local r = root()
    if not r then return math.huge end
    local ok, pivot = pcall(function() return easel:GetPivot() end)
    if not ok or not pivot then return math.huge end
    return (pivot.Position - r.Position).Magnitude
end

local function paintPickTarget(easels)
    -- a. sedang kita lukis
    for _, easel in ipairs(easels) do
        local p = paintProgress(easel)
        if attr(easel, "EaselPainter", nil) == LP.UserId and (not p or p < 1) then
            return easel
        end
    end
    -- b. bukan FillAll + AutoSell + ada selesai -> selesai terdekat
    if not S.paintFillAll and S.autoSellPaint then
        local best, bestDist = nil, math.huge
        for _, easel in ipairs(easels) do
            local p = paintProgress(easel)
            if p and p >= 1 then
                local d = paintEaselDist(easel)
                if d < bestDist then best, bestDist = easel, d end
            end
        end
        if best then return best end
    end
    -- c. sebagian: progress tertinggi, seri terdekat
    local bestPartial, bestProg, bestPartialDist = nil, -1, math.huge
    for _, easel in ipairs(easels) do
        local p = paintProgress(easel)
        if p and p > 0 and p < 1 then
            local d = paintEaselDist(easel)
            if p > bestProg or (p == bestProg and d < bestPartialDist) then
                bestPartial, bestProg, bestPartialDist = easel, p, d
            end
        end
    end
    if bestPartial then return bestPartial end
    -- d. kosong terdekat
    local bestEmpty, bestEmptyDist = nil, math.huge
    for _, easel in ipairs(easels) do
        local p = paintProgress(easel)
        if not p or p <= 0 then
            local d = paintEaselDist(easel)
            if d < bestEmptyDist then bestEmpty, bestEmptyDist = easel, d end
        end
    end
    if bestEmpty then return bestEmpty end
    -- e. semua selesai
    if S.paintFillAll then return nil end
    for _, easel in ipairs(easels) do
        local p = paintProgress(easel)
        if p and p >= 1 then return easel end
    end
    return nil
end

-- Titik berdiri + arah depan easel. Return CFrame, forwardUnit, standPos.
local function paintStandCF(easel)
    local ok, pivot = pcall(function() return easel:GetPivot() end)
    if not ok or not pivot then return nil end
    local forward = Vector3.new(pivot.LookVector.X, 0, pivot.LookVector.Z)
    if forward.Magnitude < 0.1 then forward = Vector3.new(0, 0, -1) else forward = forward.Unit end
    local right = Vector3.new(pivot.RightVector.X, 0, pivot.RightVector.Z)
    if right.Magnitude < 0.1 then right = Vector3.new(1, 0, 0) else right = right.Unit end
    local standPos = pivot.Position + forward * paintStandDistance()
        + right * paintStandAside() + Vector3.new(0, 2.5, 0)
    local cf = CFrame.lookAt(standPos, Vector3.new(pivot.Position.X, standPos.Y, pivot.Position.Z))
    return cf, forward, standPos
end

local function paintSnapToEasel(easel)
    local cf = paintStandCF(easel)
    if not cf then return false end
    teleportCF(cf)
    local r = root()
    if r then
        pcall(function() r.AssemblyLinearVelocity = Vector3.new(0, 0, 0) end)
    end
    return true
end

local function paintClearAction()
    if not paintLifeRemotes then paintResolve() end
    if not paintLifeRemotes then return end
    local clear = paintLifeRemotes:FindFirstChild("ClearQueue")
    local cancel = paintLifeRemotes:FindFirstChild("CancelAction")
    if clear then pcall(function() clear:FireServer() end) end
    if cancel then pcall(function() cancel:FireServer() end) end
end

local function paintReturnHome()
    paintResolve()
    if not paintReturnRemote then return false end
    logHist("PAINT", "intent ReturnToClaimedLot")
    local done = false
    task.spawn(function()
        pcall(function() paintReturnRemote:InvokeServer() end)
        done = true
    end)
    local deadline = mktNow() + 8
    while not done and mktNow() < deadline do
        task.wait(0.1)
    end
    local easels = {}
    local scanDeadline = mktNow() + 8
    while mktNow() < scanDeadline do
        easels = paintFindAllEasels()
        if #easels > 0 then break end
        task.wait(0.25)
    end
    if #easels > 0 then
        task.wait(1.2)
        logHist("PAINT", "PASS pulang, easel terdeteksi=" .. #easels)
        return true
    end
    logHist("PAINT", "FAIL pulang, easel tetap 0")
    return false
end

local function paintUnstuck(easel, reason)
    paintUnstuckTotal = paintUnstuckTotal + 1
    paintState.unstuckCount = paintState.unstuckCount + 1
    logHist("PAINT", "WARN unstuck #" .. paintState.unstuckCount .. " reason=" .. tostring(reason)
        .. " total=" .. paintUnstuckTotal)
    paintClearAction()
    local ch, r, h = char(), root(), hum()
    if ch and r then
        pcall(function()
            r.Anchored = false
            r.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        end)
        if h then
            pcall(function()
                h.Sit = false
                h.PlatformStand = false
                h:MoveTo(r.Position)
                h.Jump = true
            end)
        end
    end
    local cf, forward, standPos = paintStandCF(easel)
    if cf and forward and standPos then
        local jumpPos = standPos + forward * 1.8 + Vector3.new(0, 1.5, 0)
        teleportCF(CFrame.lookAt(jumpPos, standPos))
        task.wait(0.35)
    end
    paintState.lastProg = nil
    paintState.lastProgAt = mktNow()
    if paintState.unstuckCount >= 3 then
        paintState.unstuckCount = 0
        paintResolve()
        if paintReturnHome then
            paintReturnHome()
            return
        end
    end
    if cf then
        teleportCF(cf)
        task.wait(0.25)
    end
end

local function paintFireSell(easel)
    if not paintRequest then return false end
    local ok = pcall(function() paintRequest:FireServer(easel, "Sell") end)
    return ok
end

-- Jual satu easel selesai. Return true bila easel memang selesai.
local function paintSellIfDone(easel)
    local p = paintProgress(easel)
    if not p or p < 1 then return false end
    if not S.autoSellPaint then
        setStage("Painting done (Auto Sell off)")
        setLast("Painting", "Selesai, Auto Sell off")
        task.wait(0.8)
        return true
    end
    local balBefore = balance()
    local value = math.floor(tonumber(attr(easel, "EaselValue", 0)) or 0)
    logHist("PAINT", "intent Sell easel value=" .. value .. " bal=" .. tostring(balBefore))
    paintFireSell(easel)
    local deadline = mktNow() + 3.0
    local sold = false
    while mktNow() < deadline do
        if paintProgress(easel) == nil or balance() > balBefore then
            sold = true
            break
        end
        task.wait(0.05)
    end
    if sold then
        paintSoldCount = paintSoldCount + 1
        paintState = { lastProg = nil, lastProgAt = mktNow(), unstuckCount = 0 }
        logHist("PAINT", string.format("PASS sold=%d bal=%s->%s", paintSoldCount,
            tostring(balBefore), tostring(balance())))
        setLast("Painting", "Terjual total " .. tostring(paintSoldCount))
        task.wait(0.05)
    else
        logHist("PAINT", "WARN sell timeout, unstuck")
        paintUnstuck(easel, "sell-stalled")
    end
    return true
end

-- Batch sell: burst dulu, sisa proximity. Return soldCount, earned.
local function paintSellAllFinished(easels, checkFn)
    local finished = {}
    for _, easel in ipairs(easels) do
        local p = paintProgress(easel)
        if p and p >= 1 then finished[#finished + 1] = easel end
    end
    if #finished == 0 then return 0, 0 end
    local balBefore = balance()
    local total = #finished
    logHist("PAINT", "intent batch sell finished=" .. total)
    -- Burst: tembak semua tanpa bergerak
    for _, easel in ipairs(finished) do
        if checkFn and not checkFn() then break end
        paintFireSell(easel)
    end
    local deadline = mktNow() + 1.1
    while mktNow() < deadline do
        local anyLeft = false
        for _, easel in ipairs(finished) do
            local p = paintProgress(easel)
            if p and p >= 1 and easel.Parent then anyLeft = true break end
        end
        if not anyLeft then break end
        task.wait(0.05)
    end
    local function countSold()
        local sold = 0
        for _, easel in ipairs(finished) do
            if paintProgress(easel) == nil or not easel.Parent then
                sold = sold + 1
            end
        end
        return sold
    end
    local soldAfterBurst = countSold()
    local mode = "burst"
    -- Proximity: sisa satu per satu
    if soldAfterBurst < total then
        mode = "proximity"
        for _, easel in ipairs(finished) do
            if checkFn and not checkFn() then break end
            local p = paintProgress(easel)
            if p and p >= 1 and easel.Parent then
                paintSnapToEasel(easel)
                task.wait(0.08)
                paintFireSell(easel)
                local sellDeadline = mktNow() + 2.2
                while mktNow() < sellDeadline do
                    if paintProgress(easel) == nil or not easel.Parent then break end
                    task.wait(0.05)
                end
            end
        end
    end
    local sold = countSold()
    if sold > 0 and balance() <= balBefore then
        task.wait(0.5)
    end
    local earned = balance() - balBefore
    if earned < 0 then earned = 0 end
    if sold > 0 then
        paintSoldCount = paintSoldCount + sold
        logHist("PAINT", string.format("PASS sold=%d/%d earned=%d bal=%d mode=%s",
            sold, total, earned, balance(), mode))
        webhookEmit("paintBatch", "Paintings Batch Sold",
            string.format("Sold %d/%d painting(s) for +$%d", sold, total, earned),
            nil, 0x10B981, "paintBatch:sold", 4)
        setLast("Painting", string.format("Batch terjual %d (+$%d)", sold, earned))
    else
        logHist("PAINT", "FAIL batch sell 0/" .. total .. " mode=" .. mode)
    end
    return sold, earned
end

Session.paintManualSellAll = function()
    paintResolve()
    if not paintRequest then
        notify("Auto Paint", "Painting system is still loading - retry in a moment.")
        logHist("PAINT", "WARN manual sell: painting system belum siap")
        return
    end
    if featureEnabled("autoPaint") then
        paintRequestSellAll = true
        logHist("PAINT", "intent manual Sell All diantrekan ke runCycle")
        notify("Auto Paint", "Sell All Finished diantrekan")
        return
    end
    if paintManualSelling then return end
    paintManualSelling = true
    task.spawn(function()
        local easels = paintFindAllEasels()
        local filled = paintCounts(easels)
        if filled == 0 then
            notify("Auto Paint", "No completed (100%) paintings ready to sell yet.")
            logHist("PAINT", "INFO manual sell: 0 finished")
        else
            local sold, earned = paintSellAllFinished(easels, function() return Session.alive end)
            if sold > 0 then
                notify("Auto Paint", string.format("Sold %d painting(s) for $%d", sold, earned))
            else
                notify("Auto Paint", "Could not sell finished paintings - make sure you are on your home lot.")
            end
        end
        paintManualSelling = false
    end)
end

-- Cek recover/self-care dari fragment D (bila tersedia).
-- Return "blocked" / "rested" / "selfcare" / nil.
local function paintRecoverCheck()
    if type(Session.needsSelfCare) == "function" then
        local ok, res = pcall(Session.needsSelfCare)
        if ok and res == true then return "selfcare" end
    end
    if type(Session.recoverStep) == "function" then
        local ok, res = pcall(Session.recoverStep)
        if ok and res == true then return "blocked" end
        if ok and type(res) == "string" and res ~= "" then return res end
    end
    return nil
end

local function paintSyncToggleResets()
    if paintPrevAutoSell ~= nil and S.autoSellPaint == true and paintPrevAutoSell == false then
        paintAllFilledNotified = false
    end
    if paintPrevFillAll ~= nil and S.paintFillAll ~= paintPrevFillAll then
        paintAllFilledNotified = false
    end
    paintPrevAutoSell = S.autoSellPaint
    paintPrevFillAll = S.paintFillAll
end

local function paintRunCycle()
    paintResolve()
    paintSyncToggleResets()
    if not paintRequest then
        return false, "Painting system is unavailable."
    end
    if not featureEnabled("autoPaint") then return false, "cancelled" end

    -- Clock out bila sedang shift
    if jobShift() ~= nil then
        setStage("Clocking out")
        logHist("PAINT", "intent ClockOut shift=" .. tostring(jobShift()))
        invokeJobRequest("ClockOut")
        waitUntil(function() return jobShift() == nil end, 4, 0.1)
        local wakeDeadline = mktNow() + 1.5
        while mktNow() < wakeDeadline do
            local ch, h = char(), hum()
            local sitting = h and (h.Sit or h.SeatPart ~= nil)
            local biking = ch and attr(ch, "BikeRiding", nil) == true
            if not sitting and not biking then break end
            if h then
                pcall(function()
                    h.Sit = false
                    h:ChangeState(Enum.HumanoidStateType.GettingUp)
                end)
            end
            task.wait(0.08)
        end
    end

    local easels = paintFindAllEasels()
    if #easels == 0 then
        setStage("Returning home")
        local wentHome = paintReturnHome()
        easels = paintFindAllEasels()
        if #easels == 0 then
            if wentHome then
                return false, "No paintable easel found on your home lot."
            end
            return false, "No paintable easel found on your home lot. Place a painting easel first."
        end
    end

    local ch, r, h = char(), root(), hum()
    if not ch or not r or not h or h.Health <= 0 then
        task.wait(0.5)
        return true
    end

    local filled, partial, readyValue = paintCounts(easels)
    setLast("Painting", string.format("Easels %d/%d filled, %d partial, $%d ready",
        filled, #easels, partial, readyValue))

    -- Recover / self-care menginterupsi
    local recoverState = paintRecoverCheck()
    if recoverState == "selfcare" then
        setStage("Self-care")
        paintState.lastProg = nil
        paintState.lastProgAt = mktNow()
        return true
    elseif recoverState then
        setStage("Recovering")
        paintState.lastProg = nil
        paintState.lastProgAt = mktNow()
        task.wait(0.25)
        return true
    end

    -- Antrean manual sell
    if paintRequestSellAll then
        paintRequestSellAll = false
        logHist("PAINT", "intent queued manual Sell All inside Auto Paint")
        local sold, earned = paintSellAllFinished(easels, aliveCheck("autoPaint"))
        if sold > 0 then
            notify("Auto Paint", string.format("Sold %d painting(s) for $%d", sold, earned))
        else
            notify("Auto Paint", "No completed (100%) paintings ready to sell yet.")
        end
        return true
    end

    local target = paintPickTarget(easels)
    if not target then
        -- Semua selesai + FillAll
        if S.autoSellPaint then
            paintSellAllFinished(easels, aliveCheck("autoPaint"))
            task.wait(0.08)
            return true
        end
        setStage(string.format("All easels filled (%d/%d)", filled, #easels))
        if not paintAllFilledNotified then
            paintAllFilledNotified = true
            logHist("PAINT", string.format("PASS all %d/%d easels filled (Auto Sell off); idling",
                filled, #easels))
            notify("Auto Paint", string.format(
                "All %d/%d easels are at 100%%! Enable Auto Sell or click Sell All Finished to cash out.",
                filled, #easels))
            webhookEmit("paintBatch", "All Easels Filled",
                string.format("%d/%d easels at 100%% ($%d ready)", filled, #easels, readyValue),
                nil, 0x3B82F6, "paintBatch:allFilled", 10)
        end
        task.wait(0.8)
        return true
    end

    local targetProg = paintProgress(target)
    if not S.paintFillAll and targetProg and targetProg >= 1 then
        paintSellIfDone(target)
        return true
    end

    -- Sudah melukis easel ini: monitor
    if attr(target, "EaselPainter", nil) == LP.UserId then
        setStage(string.format("Painting %d/%d (%d%%)", filled + 1, #easels,
            math.floor((targetProg or 0) * 100)))
        if paintState.lastProg == nil then
            paintState.lastProg = targetProg or 0
            paintState.lastProgAt = mktNow()
        end
        local deadline = mktNow() + 10
        while mktNow() < deadline do
            if not Session.alive or not featureEnabled("autoPaint") then
                return false, "cancelled"
            end
            if paintRequestSellAll then return true end
            local p = paintProgress(target)
            if p and p >= 1 then
                if S.paintFillAll then
                    logHist("PAINT", "PASS easel 100% (FillAll, lanjut easel lain)")
                    paintState.lastProg = nil
                    return true
                end
                paintSellIfDone(target)
                return true
            end
            if p and paintState.lastProg ~= nil and p > paintState.lastProg then
                paintState.lastProg = p
                paintState.lastProgAt = mktNow()
                paintState.unstuckCount = 0
                setStage(string.format("Painting %d/%d (%d%%)", filled + 1, #easels,
                    math.floor(p * 100)))
            end
            local chNow, hNow = char(), hum()
            if not chNow or not hNow or hNow.Health <= 0 then return true end
            if attr(chNow, "SleepActive", nil) == true then
                task.wait(0.25)
                return true
            end
            local recoverNow = paintRecoverCheck()
            if recoverNow then
                setStage(recoverNow == "selfcare" and "Self-care" or "Recovering")
                paintState.lastProg = nil
                paintState.lastProgAt = mktNow()
                return true
            end
            local rNow = root()
            if hNow.Sit or hNow.PlatformStand or (rNow and rNow.Anchored) then
                paintUnstuck(target, "char-frozen")
                return true
            end
            local phase = lpAttr("SimActionPhase", nil)
            if phase ~= "Painting" and attr(target, "EaselPainter", nil) ~= LP.UserId then
                break -- jatuh ke start ulang
            end
            if mktNow() - paintState.lastProgAt > 8.5 then
                paintUnstuck(target, "progress-frozen")
                return true
            end
            task.wait(0.05)
        end
        return true
    end

    -- Start melukis
    local phase = lpAttr("SimActionPhase", nil)
    if phase ~= nil and phase ~= "" and phase ~= "Painting" then
        paintClearAction()
        task.wait(0.12)
    end
    local chNow, rNow, hNow = char(), root(), hum()
    if rNow then pcall(function() rNow.Anchored = false end) end
    if hNow then
        pcall(function()
            hNow.Sit = false
            hNow.PlatformStand = false
        end)
    end
    if not paintSnapToEasel(target) then
        logHist("PAINT", "WARN gagal snap ke easel")
        task.wait(0.3)
        return true
    end
    local feedbackSerial = lpAttr("SimFeedbackSerial", nil)
    logHist("PAINT", string.format("intent Paint easel progress=%s filled=%d/%d",
        tostring(targetProg), filled, #easels))
    setStage("Starting painting")
    pcall(function() paintRequest:FireServer(target, "Paint") end)
    local deadline = mktNow() + 5.0
    local confirmed = false
    while mktNow() < deadline do
        if not Session.alive or not featureEnabled("autoPaint") then
            return false, "cancelled"
        end
        local p = paintProgress(target)
        if p and p >= 1 then
            if not S.paintFillAll then paintSellIfDone(target) end
            return true
        end
        if attr(target, "EaselPainter", nil) == LP.UserId then
            confirmed = true
            break
        end
        if lpAttr("SimActionPhase", nil) == "Walking" then
            paintSnapToEasel(target)
        end
        local serial = lpAttr("SimFeedbackSerial", nil)
        if serial ~= feedbackSerial then
            local feedback = tostring(lpAttr("SimFeedback", "") or "")
            if string.find(string.lower(feedback), "could not reach", 1, true) then
                logHist("PAINT", "WARN feedback could not reach")
                break
            end
            feedbackSerial = serial
        end
        task.wait(0.05)
    end
    if confirmed then
        paintState.lastProg = paintProgress(target) or 0
        paintState.lastProgAt = mktNow()
        logHist("PAINT", "PASS painting started")
        return true
    end
    paintUnstuck(target, "start-stalled")
    return true
end

registerFeature("autoPaint", {
    label = "Auto Paint",
    tab = "Painting",
    priority = 70,
    watchdog = 90,
    runCycle = paintRunCycle,
    onEnable = function()
        paintAllFilledNotified = false
        paintRequestSellAll = false
        paintState = { lastProg = nil, lastProgAt = mktNow(), unstuckCount = 0 }
        logHist("PAINT", "intent enabled=true autoSell=" .. tostring(S.autoSellPaint)
            .. " fillAll=" .. tostring(S.paintFillAll))
    end,
    stop = function(reason)
        paintRequestSellAll = false
        logHist("PAINT", "stop reason=" .. tostring(reason))
    end,
})

]===])

runFragment("d_recover_skills", [===[
-- ============================================================
-- Fragment D: Recover / Anti-Faint / Self-Care + Skills
-- Ditulis sendiri dari spec perilaku; kontrak remote/attribute
-- mengikuti game Roburbia. Lihat IMPL_API.md untuk API core.
-- ============================================================

local rcvNeedOrder = { "Bladder", "Energy", "Hunger", "Hygiene", "Comfort", "Fun" }
local rcvCareKey = {
    Hunger = "careHunger", Energy = "careEnergy", Hygiene = "careHygiene",
    Bladder = "careBladder", Fun = "careFun", Comfort = "careComfort",
}
local rcvState = {
    pendingWake = false, pendingUnfreeze = false,
    lastWakeFire = 0, lastUnfreezeFire = 0,
    wakes = 0, unfreezes = 0, rests = 0, selfCareCount = 0,
    resting = false, antiFaintWarned = false,
    needCooldownUntil = {}, homeEmpty = {},
    fridgeCache = nil,
}
local rcvRemoteCache = {}
local rcvCatalogCache = nil
local rcvRecipesCache = nil

local function rcvNum(v, d)
    local n = tonumber(v)
    if n == nil then return d or 0 end
    return n
end

local function rcvClamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function rcvLowPct()
    return rcvClamp(math.floor(rcvNum(S.careLowPct, 25) + 0.5), 5, 70)
end

local function rcvTargetPct()
    local t = rcvClamp(math.floor(rcvNum(S.careTargetPct, 100) + 0.5), 40, 100)
    return math.max(rcvLowPct() + 10, t)
end

local function rcvNeed(name, default)
    local v = needPct(name)
    if v == nil then return default end
    return rcvNum(v, default)
end

local function rcvPhase()
    local p = lpAttr("SimActionPhase", "")
    if type(p) ~= "string" then return "" end
    return p
end

-- ---------- remote resolution (lazy, re-resolve bila hilang) ----------
local function rcvFind(parent, name)
    if not parent then return nil end
    local ok, inst = pcall(function() return parent:FindFirstChild(name) end)
    if ok then return inst end
    return nil
end

local function rcvRemote(key, path)
    local cached = rcvRemoteCache[key]
    if cached and cached.Parent then return cached end
    local node = RS
    for _, part in ipairs(path) do
        node = rcvFind(node, part)
        if not node then
            rcvRemoteCache[key] = nil
            return nil
        end
    end
    rcvRemoteCache[key] = node
    return node
end

local function rcvSimSelf()
    return rcvRemote("simSelf", { "LifeSystem", "Remotes", "SimSelfCommand" })
end
local function rcvLifeRemote(name)
    return rcvRemote("life_" .. name, { "LifeSystem", "Remotes", name })
end
local function rcvBodyTempReq()
    return rcvRemote("bodyTemp", { "BodyTemp", "Request" })
end
local function rcvCookReq()
    return rcvRemote("cookReq", { "CookingSystem", "Request" })
end
local function rcvCookMinigame()
    return rcvRemote("cookMini", { "CookingSystem", "Minigame" })
end

local function rcvFire(remote, ...)
    if not remote then return false end
    local args = { ... }
    local ok = pcall(function() remote:FireServer(unpack(args)) end)
    return ok
end

local function rcvInvoke(remote, ...)
    if not remote then return false, "remote missing" end
    local args = { ... }
    local ok, a, b = pcall(function() return remote:InvokeServer(unpack(args)) end)
    if not ok then return false, tostring(a) end
    return a, b
end

local function rcvWake()
    return rcvFire(rcvSimSelf(), "WakeUp")
end

local function rcvUnfreeze()
    return rcvFire(rcvBodyTempReq(), "Unfreeze")
end

-- ---------- status ----------
local function rcvIsFainted()
    if lpAttr("SimFainted", false) == true then return true end
    local c = char()
    if c and attr(c, "FaintActive", false) == true then return true end
    return false
end

local function rcvIsFrozen()
    return lpAttr("BodyFrozen", false) == true
end

local function rcvIsBlocked()
    return rcvIsFainted() or rcvIsFrozen()
end

-- Fire WakeUp/Unfreeze (throttle 1,2 dtk) sampai tidak blocked / timeout.
local function rcvUnblock(timeout)
    local deadline = os.clock() + (timeout or 6)
    while rcvIsBlocked() do
        if not Session.alive then return false end
        local now = os.clock()
        if rcvIsFainted() and now - rcvState.lastWakeFire >= 1.2 then
            rcvState.lastWakeFire = now
            rcvWake()
        end
        if rcvIsFrozen() and now - rcvState.lastUnfreezeFire >= 1.2 then
            rcvState.lastUnfreezeFire = now
            rcvUnfreeze()
        end
        if os.clock() >= deadline then break end
        task.wait(0.2)
    end
    return not rcvIsBlocked()
end

local function rcvUnseat(timeout)
    local deadline = os.clock() + (timeout or 1.5)
    while true do
        local c, h = char(), hum()
        local seated = false
        if h and (h.Sit or h.SeatPart) then seated = true end
        if c and attr(c, "BikeRiding", false) == true then seated = true end
        if not seated then return true end
        if h then
            pcall(function()
                h.Sit = false
                h.Jump = true
                h:ChangeState(Enum.HumanoidStateType.GettingUp)
            end)
        end
        if os.clock() >= deadline then return false end
        task.wait(0.15)
    end
end

-- Bersihkan antrean aksi server + bangun + lepas duduk.
local function rcvClearActions()
    rcvWake()
    rcvFire(rcvLifeRemote("ClearQueue"))
    rcvFire(rcvLifeRemote("CancelAction"))
    local r, h = root(), hum()
    if r then pcall(function() r.Anchored = false end) end
    if h then
        pcall(function()
            local wasSit = h.Sit
            h.Sit = false
            h.PlatformStand = false
            if wasSit then h.Jump = true end
        end)
    end
    waitUntil(function()
        local hh = hum()
        return rcvPhase() == "" and not (hh and hh.Sit)
    end, 1.5, 0.15)
end

-- ---------- katalog & lot ----------
local function rcvCatalogItems()
    if rcvCatalogCache then return rcvCatalogCache end
    local mod = rcvRemote("catalog", { "BuildSystem", "Catalog" })
    if not mod then return nil end
    local ok, catalog = pcall(require, mod)
    if ok and type(catalog) == "table" and type(catalog.Items) == "table" then
        rcvCatalogCache = catalog.Items
        return rcvCatalogCache
    end
    return nil
end

local function rcvOwnLot()
    local builds = rcvFind(Workspace, "PlayerBuilds")
    if not builds then return nil end
    return rcvFind(builds, "Player_" .. tostring(LP.UserId))
end

local function rcvModelPos(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then return inst.Position end
    local ok, pivot = pcall(function() return inst:GetPivot() end)
    if ok and pivot then return pivot.Position end
    local part = inst:FindFirstChildWhichIsA("BasePart", true)
    if part then return part.Position end
    return nil
end

local function rcvAnchorPos(model)
    if not model then return nil end
    local anchor = model:FindFirstChild("InteractionAnchor", true)
    if anchor and anchor:IsA("BasePart") then return anchor.Position end
    if model:IsA("Model") and model.PrimaryPart then return model.PrimaryPart.Position end
    return rcvModelPos(model)
end

local function rcvDistTo(pos)
    local r = root()
    if not r or not pos then return math.huge end
    return (r.Position - pos).Magnitude
end

-- Semua fixture lot: Model dengan attribute BuildId + ItemId.
local function rcvLotFixtures()
    local lot = rcvOwnLot()
    if not lot then return {}, nil end
    local out = {}
    local descendants = lot:GetDescendants()
    for i, inst in ipairs(descendants) do
        if inst:IsA("Model") then
            local buildId = attr(inst, "BuildId", nil)
            local itemId = attr(inst, "ItemId", nil)
            if buildId ~= nil and itemId ~= nil then
                out[#out + 1] = { model = inst, buildId = tostring(buildId), itemId = tostring(itemId) }
            end
        end
        if i % 500 == 0 then task.wait() end
    end
    return out, lot
end

local function rcvInteractionsFor(itemId)
    local items = rcvCatalogItems()
    if not items then return nil end
    local def = items[tostring(itemId)]
    if type(def) ~= "table" then return nil end
    if type(def.SimInteractions) ~= "table" then return nil end
    return def.SimInteractions
end

-- Kandidat fixture rumah untuk satu need, score menurun.
local function rcvHomeSpots(need)
    local fixtures = rcvLotFixtures()
    local spots = {}
    for _, fx in ipairs(fixtures) do
        local ixs = rcvInteractionsFor(fx.itemId)
        if ixs then
            local bestId, bestValue = nil, 0
            for _, ix in ipairs(ixs) do
                if type(ix) == "table" and ix.Id then
                    local cont = type(ix.ContinuousNeeds) == "table" and rcvNum(ix.ContinuousNeeds[need], 0) or 0
                    local flat = type(ix.Needs) == "table" and rcvNum(ix.Needs[need], 0) or 0
                    local value = cont > 0 and cont * 10 or flat
                    if value > bestValue then
                        bestValue = value
                        bestId = ix.Id
                    end
                end
            end
            if bestId then
                local pos = rcvAnchorPos(fx.model)
                if pos then
                    local lname = string.lower(fx.model.Name)
                    local bonus = 0
                    if need == "Energy" and string.find(lname, "bed", 1, true) then bonus = 10 end
                    if need == "Comfort" and (string.find(lname, "sofa", 1, true)
                        or string.find(lname, "couch", 1, true)
                        or string.find(lname, "bed", 1, true)) then
                        bonus = 120
                    end
                    spots[#spots + 1] = {
                        model = fx.model, buildId = fx.buildId, ixId = bestId,
                        pos = pos, isPublic = false,
                        score = bestValue + bonus - rcvDistTo(pos) * 0.01,
                    }
                end
            end
        end
    end
    table.sort(spots, function(a, b) return a.score > b.score end)
    return spots
end

-- Kandidat tempat tidur (interaksi Sleep) + path-test 3 teratas.
local function rcvSleepSpots()
    local fixtures = rcvLotFixtures()
    local spots = {}
    for _, fx in ipairs(fixtures) do
        local ixs = rcvInteractionsFor(fx.itemId)
        if ixs then
            for _, ix in ipairs(ixs) do
                if type(ix) == "table" and ix.Id == "Sleep" then
                    local rate = 1.0
                    if type(ix.ContinuousNeeds) == "table" then
                        rate = rcvNum(ix.ContinuousNeeds.Energy, 1.0)
                    end
                    local pos = rcvAnchorPos(fx.model)
                    if pos then
                        local bonus = string.find(string.lower(fx.model.Name), "bed", 1, true) and 10 or 0
                        spots[#spots + 1] = {
                            model = fx.model, buildId = fx.buildId, ixId = "Sleep",
                            pos = pos, isPublic = false, okPath = false,
                            score = rate + bonus - rcvDistTo(pos) * 0.001,
                        }
                    end
                end
            end
        end
    end
    table.sort(spots, function(a, b) return a.score > b.score end)
    local r = root()
    if r then
        for i = 1, math.min(3, #spots) do
            local spot = spots[i]
            local ok, path = pcall(function()
                return PathfindingService:CreatePath({
                    AgentRadius = 2, AgentHeight = 5, AgentCanJump = true,
                })
            end)
            if ok and path then
                local okCompute = pcall(function() path:ComputeAsync(r.Position, spot.pos) end)
                if okCompute and path.Status == Enum.PathStatus.Success then
                    local okWp, waypoints = pcall(function() return path:GetWaypoints() end)
                    if okWp and waypoints and #waypoints > 0 then
                        spot.okPath = true
                        spot.score = spot.score + 1000
                    end
                end
            end
        end
        table.sort(spots, function(a, b) return a.score > b.score end)
    end
    return spots
end

-- Kandidat spot publik per need (tag CollectionService).
local function rcvPublicSpots(need)
    local spots = {}
    local function addSpot(inst, ixId, baseScore, radii)
        local buildId = attr(inst, "BuildId", nil)
        local model = inst
        if buildId == nil and inst.Parent then
            buildId = attr(inst.Parent, "BuildId", nil)
            model = inst.Parent
        end
        if buildId == nil then return end
        local pos = rcvAnchorPos(model) or rcvModelPos(inst)
        if not pos then return end
        spots[#spots + 1] = {
            model = model, buildId = tostring(buildId), ixId = ixId,
            pos = pos, isPublic = true, radii = radii,
            score = baseScore - rcvDistTo(pos) * 0.02,
        }
    end
    local function itemIdOf(inst)
        local id = attr(inst, "ItemId", nil)
        if id == nil and inst.Parent then id = attr(inst.Parent, "ItemId", nil) end
        return id and tostring(id) or ""
    end
    if need == "Comfort" or need == "Energy" or need == "Fun" then
        for _, inst in ipairs(CollectionService:GetTagged("PublicSeat")) do
            local itemId = itemIdOf(inst)
            if need == "Comfort" and itemId ~= "SimPuddle" then
                local base = 50
                if itemId == "DT_ParkBench" or itemId == "DT_BoothSide" or itemId == "PK_Bench" then
                    base = base + 20
                end
                addSpot(inst, "Sit", base)
            elseif need == "Energy" and itemId == "BS_Daybed" then
                addSpot(inst, "LoungerNap", 80)
            elseif need == "Fun" then
                if itemId == "PK_Rider" then addSpot(inst, "Sit", 60)
                elseif itemId == "PK_Swing" then addSpot(inst, "Sit", 55)
                elseif itemId == "PK_Seesaw" then addSpot(inst, "Sit", 50) end
            end
        end
    end
    if need == "Fun" or need == "Bladder" then
        local seen = {}
        for _, inst in ipairs(CollectionService:GetTagged("PublicBuild")) do
            local itemId = itemIdOf(inst)
            local buildId = attr(inst, "BuildId", nil)
            if buildId == nil and inst.Parent then buildId = attr(inst.Parent, "BuildId", nil) end
            local key = tostring(buildId)
            if not seen[key] then
                seen[key] = true
                if need == "Fun" and itemId == "PK_SandPlay" then
                    addSpot(inst, "BuildCastle", 80)
                elseif need == "Fun" and itemId == "SN_IceRink" then
                    addSpot(inst, "IceSkate", 70)
                elseif need == "Bladder" and itemId == "PublicRestroom" then
                    addSpot(inst, "UseRestroom", 90, { 11, 13, 15 })
                end
            end
        end
    end
    table.sort(spots, function(a, b) return a.score > b.score end)
    return spots
end

-- ---------- raycast helpers ----------
local function rcvRaycast(origin, direction, exclude)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = exclude or {}
    local ok, result = pcall(function() return Workspace:Raycast(origin, direction, params) end)
    if ok then return result end
    return nil
end

local function rcvExcludeList(extra)
    local list = {}
    local c = char()
    if c then list[#list + 1] = c end
    if extra then list[#list + 1] = extra end
    return list
end

-- Titik mendarat dekat fixture: ada lantai + garis pandang bebas.
local function rcvLandingPoint(spot)
    local radii = spot.radii or { 4.5, 6.5, 8.5 }
    local exclude = rcvExcludeList(spot.model)
    for _, radius in ipairs(radii) do
        for step = 0, 7 do
            local angle = math.rad(step * 45)
            local candidate = spot.pos + Vector3.new(math.cos(angle) * radius, 4, math.sin(angle) * radius)
            local floorHit = rcvRaycast(candidate, Vector3.new(0, -14, 0), exclude)
            if floorHit then
                local landPos = floorHit.Position + Vector3.new(0, 3, 0)
                local toFixture = spot.pos - landPos
                local losHit = rcvRaycast(landPos, toFixture, exclude)
                if not losHit then
                    return landPos
                end
            end
        end
    end
    return spot.pos + Vector3.new(radii[1] * 0.7, 3.5, radii[1] * 0.7)
end

local function rcvTeleportNear(spot)
    local c = char()
    if not c then return false end
    local landPos = rcvLandingPoint(spot)
    local ok = pcall(function()
        c:PivotTo(CFrame.new(landPos, Vector3.new(spot.pos.X, landPos.Y, spot.pos.Z)))
    end)
    return ok
end

-- ---------- interaksi fixture (rumah & publik) ----------
-- Return: true | false, reason ("blocked"/"cancelled"/pesan)
local function rcvInteractFixture(spot, need, target, checkFn)
    if rcvIsBlocked() then
        if not rcvUnblock(6) then return false, "blocked" end
    end
    local before = rcvNeed(need, 0)
    rcvClearActions()
    pcall(function() LP:RequestStreamAroundAsync(spot.pos) end)

    local dist = rcvDistTo(spot.pos)
    local needTeleport = false
    if spot.isPublic and dist > 45 then needTeleport = true end
    if spot.radii and dist < spot.radii[1] - 2 then needTeleport = true end
    if needTeleport then rcvTeleportNear(spot) end

    local queue = rcvLifeRemote("QueueInteraction")
    if not queue then return false, "QueueInteraction missing" end
    logHist("RECOVER", string.format("intent %s via %s (%s) need=%.1f target=%.1f dist=%.1f",
        need, spot.ixId, spot.buildId, before, target, rcvDistTo(spot.pos)))
    rcvFire(queue, { BuildId = spot.buildId, InteractionId = spot.ixId })

    -- Tunggu engaged: phase jalan / SleepActive / need naik.
    local engageTimeout = rcvClamp(math.floor(rcvDistTo(spot.pos) / 7 + 20), 25, 70)
    local startedAt = os.clock()
    local lastMovePos = root() and root().Position or spot.pos
    local lastMoveAt = os.clock()
    local phaseEmptySince = nil
    local repositioned = false
    local engaged = false
    while os.clock() - startedAt < engageTimeout do
        if not checkFn() then return false, "cancelled" end
        if rcvIsBlocked() then return false, "blocked" end
        local h = hum()
        if h and h.Health <= 0 then return false, "dead" end
        local c = char()
        local phase = rcvPhase()
        if (phase ~= "" and not string.find(phase, "Walking", 1, true))
            or (c and attr(c, "SleepActive", false) == true)
            or rcvNeed(need, 0) > before + 0.5 then
            engaged = true
            break
        end
        local r = root()
        if r and (r.Position - lastMovePos).Magnitude > 1 then
            lastMovePos = r.Position
            lastMoveAt = os.clock()
        end
        if phase == "" then
            if not phaseEmptySince then phaseEmptySince = os.clock() end
        else
            phaseEmptySince = nil
        end
        local stallFor = os.clock() - lastMoveAt
        local emptyFor = phaseEmptySince and (os.clock() - phaseEmptySince) or 0
        if not repositioned and (emptyFor > 2.5 or (os.clock() - startedAt > 6 and stallFor > 2.5)) then
            repositioned = true
            logHist("RECOVER", "WARN walk stall, repositioning near fixture " .. spot.buildId)
            rcvClearActions()
            rcvTeleportNear(spot)
            rcvFire(queue, { BuildId = spot.buildId, InteractionId = spot.ixId })
            lastMoveAt = os.clock()
            phaseEmptySince = nil
        elseif repositioned then
            if emptyFor > 5 then break end
            if stallFor > 9 then
                local hh = hum()
                if hh then pcall(function() hh.Jump = true end) end
                if stallFor > 12 then break end
            end
        end
        task.wait(0.3)
    end
    if not engaged then
        rcvClearActions()
        return false, "not engaged"
    end

    -- Engaged: tunggu need mencapai target / aksi selesai.
    local waitTimeout = (need == "Energy" or need == "Hygiene" or need == "Comfort") and 120 or 90
    local goal = math.min(99.8, target)
    local deadline = os.clock() + waitTimeout
    while os.clock() < deadline do
        if not checkFn() then return false, "cancelled" end
        if rcvNeed(need, 0) >= goal then break end
        if rcvIsBlocked() then return false, "blocked" end
        local h = hum()
        if h and h.Health <= 0 then return false, "dead" end
        local c = char()
        local sleeping = c and attr(c, "SleepActive", false) == true
        if rcvPhase() == "" and not sleeping then break end
        setStage(string.format("SelfCare: %s (%.0f%%)", need, rcvNeed(need, 0)))
        task.wait(0.4)
    end
    if need == "Energy" then rcvWake() end
    rcvClearActions()
    task.wait(0.4)
    local after = rcvNeed(need, 0)
    if after > before + 0.3 then
        rcvState.selfCareCount = rcvState.selfCareCount + 1
        logHist("RECOVER", string.format("PASS %s %.1f->%.1f via %s", need, before, after, spot.ixId))
        setLast("Player", string.format("%s %.0f%% (self-care #%d)", need, after, rcvState.selfCareCount))
        return true
    end
    logHist("RECOVER", string.format("FAIL %s %.1f->%.1f via %s", need, before, after, spot.ixId))
    return false, "no gain"
end

-- Coba maks N kandidat; sukses tapi belum target -> ulangi fixture sama maks 2x.
local function rcvTrySpots(spots, need, target, maxTry, checkFn)
    local goal = math.min(99.8, target)
    local tried = 0
    for _, spot in ipairs(spots) do
        if tried >= maxTry then break end
        if not checkFn() then return false, "cancelled" end
        tried = tried + 1
        local ok, reason = rcvInteractFixture(spot, need, target, checkFn)
        if ok then
            local repeats = 0
            while rcvNeed(need, 0) < goal and repeats < 2 and checkFn() do
                repeats = repeats + 1
                local okAgain, reasonAgain = rcvInteractFixture(spot, need, target, checkFn)
                if not okAgain then
                    if reasonAgain == "blocked" or reasonAgain == "cancelled" then
                        return false, reasonAgain
                    end
                    break
                end
            end
            return true
        end
        if reason == "blocked" or reason == "cancelled" then
            return false, reason
        end
    end
    return false, "all spots failed"
end

-- ---------- pulang ----------
local function rcvLotPoint(lot)
    if not lot then return nil end
    local fallback = nil
    for _, child in ipairs(lot:GetChildren()) do
        local lname = string.lower(child.Name)
        local itemId = string.lower(tostring(attr(child, "ItemId", "")))
        local isVehicle = string.find(lname, "bike", 1, true) or string.find(lname, "scooter", 1, true)
            or string.find(lname, "vehicle", 1, true) or string.find(lname, "stroller", 1, true)
            or itemId == "bike" or itemId == "vehicle"
            or CollectionService:HasTag(child, "RoburbiaBike")
        if not isVehicle then
            if lname == "floor" or lname == "wall" or lname == "foundation" then
                local pos = rcvModelPos(child)
                if pos then return pos end
            end
            if not fallback then fallback = rcvModelPos(child) end
        end
    end
    return fallback
end

local function rcvWaitLotStream(timeout)
    local lot = rcvOwnLot()
    if not lot then return 0 end
    local deadline = os.clock() + timeout
    local lastCount, stableSince = -1, os.clock()
    while os.clock() < deadline do
        local count = #lot:GetDescendants()
        if count ~= lastCount then
            lastCount = count
            stableSince = os.clock()
        elseif count >= 80 and os.clock() - stableSince >= 0.6 then
            break
        end
        task.wait(0.2)
    end
    return #lot:GetDescendants()
end

local function rcvNearHome()
    if lpAttr("OnOwnLot", false) == true then return true end
    local lot = rcvOwnLot()
    local point = rcvLotPoint(lot)
    if point and rcvDistTo(point) <= 160 then return true end
    return false
end

local function rcvInvokeOk(a)
    if a == true then return true end
    if type(a) == "table" and a.Ok == true then return true end
    return false
end

local function rcvInvokeMessage(a, b)
    if type(a) == "table" then return tostring(a.Message or a.message or "") end
    if type(b) == "string" then return b end
    if type(a) == "string" then return a end
    return ""
end

local function rcvGoHome()
    if rcvNearHome() then
        rcvWaitLotStream(1.5)
        return true
    end
    local returnRemote = rcvRemote("returnLot", { "LifeSystem", "ReturnToClaimedLot" })
    if not returnRemote then
        logHist("RECOVER", "FAIL ReturnToClaimedLot missing")
        return false
    end
    rcvUnblock(5)
    rcvUnseat(1.2)
    rcvClearActions()
    task.wait(0.5)
    logHist("RECOVER", "intent invoking ReturnToClaimedLot")
    local a, b = rcvInvoke(returnRemote)
    local ok = rcvInvokeOk(a)
    if not ok then
        local message = string.lower(rcvInvokeMessage(a, b))
        if string.find(message, "wait", 1, true) then
            task.wait(1.5)
            a, b = rcvInvoke(returnRemote)
            ok = rcvInvokeOk(a)
        else
            local resetRemote = rcvRemote("resetAvatar", { "LifeSystem", "ResetAvatar" })
            if resetRemote then
                rcvInvoke(resetRemote)
                task.wait(2.5)
                a, b = rcvInvoke(returnRemote)
                ok = rcvInvokeOk(a)
            end
        end
    end
    local descendants = rcvWaitLotStream(2.8)
    local verified = ok or rcvNearHome()
    logHist("RECOVER", string.format("%s goHome descendants=%d", verified and "PASS" or "FAIL", descendants))
    return verified
end

-- ---------- makanan / kulkas ----------
local function rcvFindFridges()
    local lot = rcvOwnLot()
    if rcvState.fridgeCache and rcvState.fridgeCache.lot == lot
        and rcvState.fridgeCache.model and rcvState.fridgeCache.model.Parent then
        return { rcvState.fridgeCache }
    end
    local fixtures = rcvLotFixtures()
    local functional, plain = {}, {}
    for _, fx in ipairs(fixtures) do
        local isFunc = attr(fx.model, "FunctionalRefrigerator", false) == true
        if isFunc or string.find(string.lower(fx.model.Name), "fridge", 1, true) then
            local entry = { lot = lot, model = fx.model, id = fx.buildId, func = isFunc }
            if isFunc then functional[#functional + 1] = entry
            else plain[#plain + 1] = entry end
        end
    end
    local out = {}
    for _, e in ipairs(functional) do out[#out + 1] = e end
    for _, e in ipairs(plain) do out[#out + 1] = e end
    if out[1] then rcvState.fridgeCache = out[1] end
    return out
end

local function rcvScanReadyFood(includeLot)
    local held = lpAttr("CookingHeldFoodId", nil)
    if held ~= nil and tostring(held) ~= "" then return tostring(held) end
    local roots = {}
    local runtime = rcvFind(Workspace, "CookingRuntime")
    if runtime then roots[#roots + 1] = runtime end
    local c = char()
    if c then roots[#roots + 1] = c end
    if includeLot then
        local lot = rcvOwnLot()
        if lot then roots[#roots + 1] = lot end
    end
    for _, scanRoot in ipairs(roots) do
        local descendants = scanRoot:GetDescendants()
        for i, inst in ipairs(descendants) do
            local foodId = attr(inst, "CookingFoodId", nil)
            if foodId ~= nil and tostring(foodId) ~= ""
                and attr(inst, "CookingKind", nil) == "Meal"
                and attr(inst, "RecipeStage", nil) == "Ready" then
                local owner = attr(inst, "CookingOwnerUserId", nil)
                if owner == nil or rcvNum(owner, -1) == LP.UserId then
                    return tostring(foodId)
                end
            end
            if i % 500 == 0 then task.wait() end
        end
    end
    return nil
end

local function rcvRecipeHungerValue(recipeId)
    if not rcvRecipesCache then
        local mod = rcvRemote("recipes", { "CookingSystem", "Recipes" })
        if mod then
            local ok, recipes = pcall(require, mod)
            if ok and type(recipes) == "table" then rcvRecipesCache = recipes end
        end
    end
    local recipes = rcvRecipesCache
    if type(recipes) == "table" then
        local def = nil
        if type(recipes[recipeId]) == "table" then def = recipes[recipeId] end
        if not def and type(recipes.Recipes) == "table" then def = recipes.Recipes[recipeId] end
        if not def and type(recipes.List) == "table" then
            for _, entry in ipairs(recipes.List) do
                if type(entry) == "table" and tostring(entry.Id) == tostring(recipeId) then
                    def = entry
                    break
                end
            end
        end
        if type(def) == "table" then
            if type(def.Needs) == "table" and def.Needs.Hunger then
                return rcvNum(def.Needs.Hunger, 30)
            end
            return rcvNum(def.Hunger or def.HungerValue, 30)
        end
    end
    return 30
end

local function rcvCloseRecipeMenu()
    local mod = rcvRemote("recipeMenu", { "CookingSystem", "RecipeMenu" })
    if mod then
        local ok, menu = pcall(require, mod)
        if ok and type(menu) == "table" and type(menu.Close) == "function" then
            pcall(menu.Close)
        end
    end
end

-- OpenRecipes -> tunggu event Recipes -> pilih resep Hunger tertinggi yang Available.
local function rcvPickRecipe(fridgeId)
    local request = rcvCookReq()
    if not request then return nil end
    local options = nil
    local conn = nil
    local okConn = pcall(function()
        conn = request.OnClientEvent:Connect(function(data)
            if type(data) == "table" and data.Event == "Recipes" and type(data.Options) == "table" then
                options = data.Options
            end
        end)
    end)
    if not okConn then return nil end
    rcvFire(request, { Action = "OpenRecipes", FridgeId = fridgeId })
    waitUntil(function() return options ~= nil end, 2.2, 0.1)
    if conn then pcall(function() conn:Disconnect() end) end
    rcvCloseRecipeMenu()
    if not options then return nil end
    local bestId, bestValue = nil, -1
    for _, option in ipairs(options) do
        if type(option) == "table" and option.Available and option.Id ~= nil then
            local value = rcvRecipeHungerValue(tostring(option.Id))
            if value > bestValue then
                bestValue = value
                bestId = tostring(option.Id)
            end
        end
    end
    return bestId
end

local function rcvWaitEatDone(before, timeout, checkFn)
    local deadline = os.clock() + timeout
    while os.clock() < deadline do
        if not checkFn() then return false end
        local busy = lpAttr("CookingBusy", false) == true
        if rcvNeed("Hunger", 0) > before + 5 and not busy and rcvPhase() == "" then
            return true
        end
        if not busy and rcvPhase() == "" and rcvNeed("Hunger", 0) > before + 0.5 then
            return true
        end
        task.wait(0.3)
    end
    return rcvNeed("Hunger", 0) > before + 0.5
end

-- Hunger jalur masak kulkas rumah, maks 3x makan.
local function rcvEatAtHome(target, checkFn)
    local fridges = rcvFindFridges()
    if #fridges == 0 then
        logHist("RECOVER", "FAIL no fridge on lot")
        return false
    end
    local request = rcvCookReq()
    if not request then return false end
    local goal = math.min(99.5, target)
    local totalBefore = rcvNeed("Hunger", 0)
    for round = 1, 3 do
        if rcvNeed("Hunger", 0) >= goal then break end
        if not checkFn() or rcvIsBlocked() then return false end
        rcvClearActions()
        task.wait(0.25)
        local before = rcvNeed("Hunger", 0)
        local foodId = rcvScanReadyFood(true)
        if not foodId then
            local cooked = false
            for _, fridge in ipairs(fridges) do
                if not checkFn() then return false end
                local recipeId = rcvPickRecipe(fridge.id)
                if recipeId then
                    logHist("RECOVER", string.format("intent cook %s fridge=%s round=%d", recipeId, fridge.id, round))
                    rcvFire(request, { Action = "ChooseRecipe", RecipeId = recipeId, FridgeId = fridge.id })
                    local deadline = os.clock() + 45
                    local lastMini, lastScan = 0, 0
                    local busySeen, busyOffAt = false, nil
                    while os.clock() < deadline do
                        if not checkFn() then return false end
                        local c = char()
                        local kitchenAct = c and attr(c, "KitchenAct", nil) or nil
                        if kitchenAct ~= nil and tostring(kitchenAct) ~= "" and tostring(kitchenAct) ~= "Fridge"
                            and os.clock() - lastMini >= 1.0 then
                            lastMini = os.clock()
                            rcvFire(rcvCookMinigame(), "Auto")
                        end
                        local busy = lpAttr("CookingBusy", false) == true
                        if busy then
                            busySeen = true
                            busyOffAt = nil
                        elseif busySeen and not busyOffAt then
                            busyOffAt = os.clock()
                        end
                        local scanEvery = busyOffAt and 0.4 or 2.5
                        if os.clock() - lastScan >= scanEvery then
                            lastScan = os.clock()
                            foodId = rcvScanReadyFood(true)
                            if foodId then break end
                        end
                        if busyOffAt and os.clock() - busyOffAt >= 2.5 then break end
                        setStage(string.format("SelfCare: Cooking Hunger (%.0f%%)", rcvNeed("Hunger", 0)))
                        task.wait(0.2)
                    end
                    if not foodId then foodId = rcvScanReadyFood(true) end
                    if foodId then
                        cooked = true
                        break
                    end
                end
            end
            if not cooked or not foodId then
                logHist("RECOVER", "FAIL cooking produced no ready food")
                break
            end
        end
        logHist("RECOVER", "intent Eat food=" .. tostring(foodId))
        rcvFire(request, { Action = "Eat", FoodId = foodId })
        rcvWaitEatDone(before, 35, checkFn)
        rcvClearActions()
        local after = rcvNeed("Hunger", 0)
        logHist("RECOVER", string.format("%s eat round=%d Hunger %.1f->%.1f",
            after > before + 0.5 and "PASS" or "FAIL", round, before, after))
        if after <= before + 0.5 then break end
        rcvState.selfCareCount = rcvState.selfCareCount + 1
    end
    return rcvNeed("Hunger", 0) > totalBefore + 0.5
end

-- Hunger jalur bakery (publik + allowSpend), maks 3x order.
local function rcvEatAtBakery(target, checkFn)
    local orderRemote = rcvRemote("bakeryOrder", { "BakeryCounter", "Remotes", "Order" })
    if not orderRemote then
        logHist("RECOVER", "FAIL BakeryCounter Order remote missing")
        return false
    end
    local clerkPos = Vector3.new(1224, 350, 3043)
    local shopNpcs = rcvFind(Workspace, "ShopNPCs")
    local clerk = shopNpcs and rcvFind(shopNpcs, "BakeryClerk_Register") or nil
    if clerk then
        local pos = rcvModelPos(clerk)
        if pos then clerkPos = pos end
    end
    local goal = math.min(99.5, target)
    local totalBefore = rcvNeed("Hunger", 0)
    for round = 1, 3 do
        if rcvNeed("Hunger", 0) >= goal then break end
        if not checkFn() or rcvIsBlocked() then return false end
        if rcvDistTo(clerkPos) > 220 then
            setStage("SelfCare: Going to Bakery")
            invokeJobRequest("TeleportToWork", "Market")
            task.wait(1.5)
        end
        if rcvDistTo(clerkPos) > 20 then
            -- Minta server jalan ke kursi publik terdekat dari clerk.
            local bestSeat, bestDist = nil, math.huge
            for _, inst in ipairs(CollectionService:GetTagged("PublicSeat")) do
                local pos = rcvModelPos(inst)
                if pos then
                    local d = (pos - clerkPos).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestSeat = inst
                    end
                end
            end
            if bestSeat then
                local buildId = attr(bestSeat, "BuildId", nil)
                if buildId == nil and bestSeat.Parent then
                    buildId = attr(bestSeat.Parent, "BuildId", nil)
                end
                if buildId ~= nil then
                    rcvFire(rcvLifeRemote("QueueInteraction"),
                        { BuildId = tostring(buildId), InteractionId = "Sit" })
                    waitUntil(function()
                        return rcvDistTo(clerkPos) <= 20
                            or not string.find(rcvPhase(), "Walking", 1, true)
                    end, 38, 0.4)
                    rcvClearActions()
                end
            end
        end
        local before = rcvNeed("Hunger", 0)
        local foodId = rcvScanReadyFood(false)
        if not foodId then
            setStage("SelfCare: Ordering Bakery")
            local a = rcvInvoke(orderRemote, "Order", "BakeryCakeSlice")
            if not rcvInvokeOk(a) and a ~= nil then
                a = rcvInvoke(orderRemote, "Order", "BakeryCroissant")
            end
            logHist("RECOVER", "intent bakery order round=" .. tostring(round))
            local deadline = os.clock() + 22
            while os.clock() < deadline and not foodId do
                if not checkFn() then return false end
                foodId = rcvScanReadyFood(false)
                if not foodId then task.wait(0.4) end
            end
            if not foodId then
                rcvInvoke(orderRemote, "Cancel")
                logHist("RECOVER", "FAIL bakery food never appeared, order cancelled")
                break
            end
        end
        rcvFire(rcvCookReq(), { Action = "EatStanding", FoodId = foodId })
        rcvWaitEatDone(before, 25, checkFn)
        rcvClearActions()
        local after = rcvNeed("Hunger", 0)
        logHist("RECOVER", string.format("%s bakery eat round=%d Hunger %.1f->%.1f",
            after > before + 0.5 and "PASS" or "FAIL", round, before, after))
        if after <= before + 0.5 then break end
        rcvState.selfCareCount = rcvState.selfCareCount + 1
    end
    return rcvNeed("Hunger", 0) > totalBefore + 0.5
end

-- ---------- self-care ----------
local function rcvNeedEnabled(need)
    return S[rcvCareKey[need]] == true
end

local function rcvNeedsSelfCare()
    if not featureEnabled("autoSelfCare") then return false, nil end
    if rcvIsBlocked() then
        if featureEnabled("autoRecover") then return false, nil end
        return true, "blocked"
    end
    local low = rcvLowPct()
    local now = os.clock()
    for _, need in ipairs(rcvNeedOrder) do
        if rcvNeedEnabled(need) and rcvNeed(need, 100) <= low then
            local until_ = rcvState.needCooldownUntil[need] or 0
            if now >= until_ then
                return true, need
            end
        end
    end
    return false, nil
end
Session.needsSelfCare = rcvNeedsSelfCare

local function rcvHomeEmptyCached(need)
    local entry = rcvState.homeEmpty[need]
    if not entry then return false end
    if os.clock() >= entry.until_ then
        rcvState.homeEmpty[need] = nil
        return false
    end
    local lot = rcvOwnLot()
    local count = lot and #lot:GetDescendants() or 0
    if count ~= entry.descendants then
        rcvState.homeEmpty[need] = nil
        return false
    end
    return true
end

local function rcvMarkHomeEmpty(need)
    local lot = rcvOwnLot()
    local count = lot and #lot:GetDescendants() or 0
    rcvState.homeEmpty[need] = {
        descendants = count,
        until_ = os.clock() + (count < 80 and 30 or 120),
    }
end

local function rcvRunSelfCare()
    local checkFn = aliveCheck("autoSelfCare")
    if not checkFn() then return false, "cancelled" end
    local low = rcvLowPct()
    local target = rcvTargetPct()

    if rcvIsBlocked() then
        setStage("SelfCare: Recovering")
        if not rcvUnblock(6) then
            logHist("RECOVER", "FAIL self-care blocked, unblock timeout")
            return true, "blocked"
        end
    end
    rcvUnseat(1.5)

    local shift = jobShift()
    if shift ~= nil and tostring(shift) ~= "" then
        setStage("SelfCare: Clocking out")
        logHist("RECOVER", "intent clock out for self-care shift=" .. tostring(shift))
        invokeJobRequest("ClockOut")
        waitUntil(function()
            local s = jobShift()
            return s == nil or tostring(s) == ""
        end, 4, 0.25)
        rcvUnseat(1.2)
    end

    local wentHome = false
    for _, need in ipairs(rcvNeedOrder) do
        if not checkFn() then return false, "cancelled" end
        local value = rcvNeed(need, 100)
        local cooldownUntil = rcvState.needCooldownUntil[need] or 0
        if rcvNeedEnabled(need) and value <= low and os.clock() >= cooldownUntil then
            logHist("RECOVER", string.format("intent self-care %s=%.1f low=%d target=%.1f",
                need, value, low, target))
            setStage(string.format("SelfCare: %s (%.0f%%)", need, value))
            local done, reason = false, nil

            -- Rumah dulu.
            if not rcvHomeEmptyCached(need) then
                if not wentHome then
                    wentHome = true
                    rcvGoHome()
                end
                local spots = rcvHomeSpots(need)
                if #spots > 0 then
                    done, reason = rcvTrySpots(spots, need, target, 2, checkFn)
                end
                if not done and reason ~= "blocked" and reason ~= "cancelled" and need == "Hunger" then
                    done = rcvEatAtHome(target, checkFn)
                end
                if reason == "blocked" then
                    rcvState.needCooldownUntil[need] = os.clock() + 3
                    return true, "blocked"
                end
                if reason == "cancelled" then return false, "cancelled" end
                if not done then rcvMarkHomeEmpty(need) end
            end

            -- Fallback publik.
            if not done and S.careUsePublic == true then
                if need == "Hunger" then
                    if S.careAllowSpend == true then
                        done = rcvEatAtBakery(target, checkFn)
                    end
                elseif need ~= "Hygiene" then
                    local spots = rcvPublicSpots(need)
                    local nearest = spots[1] and rcvDistTo(spots[1].pos) or math.huge
                    if #spots == 0 or nearest > 260 then
                        invokeJobRequest("TeleportToWork", "Market")
                        task.wait(1.2)
                        local c = char()
                        if need == "Energy" and c then
                            pcall(function() LP:RequestStreamAroundAsync(Vector3.new(885, 353, 3038)) end)
                            pcall(function() c:PivotTo(CFrame.new(885, 353, 3038)) end)
                            task.wait(0.9)
                        elseif need == "Bladder" and c then
                            pcall(function() LP:RequestStreamAroundAsync(Vector3.new(1124, 353, 3205)) end)
                            pcall(function() c:PivotTo(CFrame.new(1124, 353, 3205)) end)
                            task.wait(0.6)
                        end
                        spots = rcvPublicSpots(need)
                    end
                    if #spots > 0 then
                        done, reason = rcvTrySpots(spots, need, target, 3, checkFn)
                        if reason == "blocked" then
                            rcvState.needCooldownUntil[need] = os.clock() + 3
                            return true, "blocked"
                        end
                        if reason == "cancelled" then return false, "cancelled" end
                    end
                end
            end

            if done then
                setLast("Player", string.format("%s restored to %.0f%%", need, rcvNeed(need, 0)))
                return true
            end
            rcvState.needCooldownUntil[need] = os.clock() + 60
            logHist("RECOVER", "FAIL self-care " .. need .. " no spot worked, cooldown 60s")
            setLast("Player", "Self-Care Blocked: " .. need)
            webhookEmit("selfCareAlert", "Self-Care Blocked",
                "No home or public spot found to restore " .. need,
                { { name = "Need", value = need, inline = true } },
                0xF59E0B, "selfCareAlert:noSpot:" .. need, 60)
        end
    end
    return true
end

-- ---------- anti-faint ----------
local function rcvNeedsRest()
    if not featureEnabled("autoAntiFaint") then return false end
    if rcvIsBlocked() then return false end
    return rcvNeed("Energy", 100) <= 22
end

local function rcvRestIfNeeded()
    if rcvState.resting then return false end
    if not rcvNeedsRest() then return false end
    rcvState.resting = true
    local energyBefore = rcvNeed("Energy", 0)
    local ok, result = pcall(function()
        local checkFn = aliveCheck("autoAntiFaint")
        local spots = rcvSleepSpots()
        if (#spots == 0 or not spots[1].okPath) and not rcvNearHome() then
            rcvGoHome()
            spots = rcvSleepSpots()
        end
        if #spots == 0 then
            if not rcvState.antiFaintWarned then
                rcvState.antiFaintWarned = true
                logHist("RECOVER", "WARN anti-faint: no sleep spot on lot")
            end
            return false
        end
        local queue = rcvLifeRemote("QueueInteraction")
        if not queue then return false end
        setStage(string.format("Anti-Faint: Resting (%.0f%%)", energyBefore))
        logHist("RECOVER", string.format("intent anti-faint rest Energy=%.1f spots=%d", energyBefore, #spots))
        rcvFire(rcvLifeRemote("ClearQueue"))
        rcvFire(rcvLifeRemote("CancelAction"))
        waitUntil(function() return rcvPhase() == "" end, 2.5, 0.15)

        local sleeping = false
        for i = 1, math.min(3, #spots) do
            if not checkFn() then return false end
            if rcvIsBlocked() then break end
            local spot = spots[i]
            walkNear(spot.pos, 3, 20, checkFn)
            task.wait(0.3)
            rcvFire(queue, { BuildId = spot.buildId, InteractionId = "Sleep" })
            local deadline = os.clock() + 8.5
            while os.clock() < deadline do
                if not checkFn() then return false end
                local c = char()
                if c and attr(c, "SleepActive", false) == true then
                    sleeping = true
                    break
                end
                if rcvIsBlocked() then break end
                task.wait(0.25)
            end
            if sleeping or rcvIsBlocked() then break end
            logHist("RECOVER", "WARN sleep spot " .. spot.buildId .. " did not engage")
        end
        if not sleeping then
            logHist("RECOVER", "FAIL anti-faint could not start sleeping")
            return false
        end

        local deadline = os.clock() + 75
        while os.clock() < deadline do
            if not checkFn() then break end
            if rcvNeed("Energy", 0) >= 85 then break end
            local c = char()
            if not (c and attr(c, "SleepActive", false) == true) then break end
            if rcvIsBlocked() then break end
            setStage(string.format("Anti-Faint: Sleeping (%.0f%%)", rcvNeed("Energy", 0)))
            task.wait(0.4)
        end

        rcvWake()
        local wakeDeadline = os.clock() + 10
        local retried = false
        while os.clock() < wakeDeadline do
            local c = char()
            if not (c and attr(c, "SleepActive", false) == true) then break end
            if not retried and wakeDeadline - os.clock() < 5.5 then
                retried = true
                rcvFire(rcvLifeRemote("CancelAction"))
                rcvWake()
            end
            task.wait(0.25)
        end
        local energyAfter = rcvNeed("Energy", 0)
        if energyAfter > energyBefore then
            rcvState.rests = rcvState.rests + 1
            logHist("RECOVER", string.format("PASS anti-faint rest Energy %.1f->%.1f rests=%d",
                energyBefore, energyAfter, rcvState.rests))
            setLast("Player", string.format("Anti-Faint rested to %.0f%%", energyAfter))
            return true
        end
        logHist("RECOVER", string.format("FAIL anti-faint Energy %.1f->%.1f", energyBefore, energyAfter))
        return false
    end)
    rcvState.resting = false
    if not ok then
        logHist("RECOVER", "FAIL anti-faint error: " .. tostring(result))
        return false
    end
    return result == true
end

-- ---------- tick recover (dipanggil driver ~0,5 dtk) ----------
local function rcvRecoverStep()
    if not Session.alive then return end
    local now = os.clock()
    local c = char()

    if featureEnabled("autoRecover") then
        -- Faint -> WakeUp
        if rcvIsFainted() then
            local phase = c and attr(c, "FaintPhase", nil) or nil
            if phase == "Waking" then
                rcvState.pendingWake = true
            elseif now - rcvState.lastWakeFire >= 1.2 then
                rcvState.lastWakeFire = now
                rcvState.pendingWake = true
                rcvWake()
                logHist("RECOVER", "intent WakeUp (fainted)")
                setLast("Player", "Fainted, waking up...")
            end
        elseif rcvState.pendingWake then
            rcvState.pendingWake = false
            rcvState.wakes = rcvState.wakes + 1
            logHist("RECOVER", string.format("PASS woke up Energy=%.1f wakes=%d",
                rcvNeed("Energy", 0), rcvState.wakes))
            setLast("Player", "Recovered from faint")
        end
        -- Frozen -> Unfreeze
        if rcvIsFrozen() then
            local thawAt = c and attr(c, "ColdThawAt", nil) or nil
            if thawAt ~= nil then
                rcvState.pendingUnfreeze = true
            elseif now - rcvState.lastUnfreezeFire >= 1.2 then
                rcvState.lastUnfreezeFire = now
                rcvState.pendingUnfreeze = true
                rcvUnfreeze()
                logHist("RECOVER", "intent Unfreeze (frozen)")
                setLast("Player", "Frozen, unfreezing...")
            end
        elseif rcvState.pendingUnfreeze then
            rcvState.pendingUnfreeze = false
            rcvState.unfreezes = rcvState.unfreezes + 1
            logHist("RECOVER", string.format("PASS unfrozen unfreezes=%d", rcvState.unfreezes))
            setLast("Player", "Recovered from freeze")
        end
    end

    -- Anti-Faint: tidur di thread sendiri supaya driver tidak terblokir.
    if featureEnabled("autoAntiFaint") and not rcvState.resting and rcvNeedsRest() then
        task.spawn(rcvRestIfNeeded)
    end
end
Session.recoverStep = rcvRecoverStep

registerFeature("autoRecover", {
    label = "Auto Recover",
    tab = "Player",
    exclusive = false,
    onEnable = function()
        logHist("RECOVER", "Auto Recover ON")
    end,
    stop = function(reason)
        rcvState.pendingWake = false
        rcvState.pendingUnfreeze = false
        logHist("RECOVER", "Auto Recover OFF" .. (reason and (" (" .. tostring(reason) .. ")") or ""))
    end,
})

registerFeature("autoAntiFaint", {
    label = "Anti-Faint",
    tab = "Player",
    exclusive = false,
    onEnable = function()
        rcvState.antiFaintWarned = false
        logHist("RECOVER", "Anti-Faint ON (sleep <=22, wake >=85)")
    end,
    stop = function(reason)
        logHist("RECOVER", "Anti-Faint OFF" .. (reason and (" (" .. tostring(reason) .. ")") or ""))
    end,
})

registerFeature("autoSelfCare", {
    label = "Take Care of Myself",
    tab = "Player",
    exclusive = false,
    priority = 10,
    watchdog = 240,
    runCycle = rcvRunSelfCare,
    onEnable = function()
        local anyOn = false
        for _, need in ipairs(rcvNeedOrder) do
            if rcvNeedEnabled(need) then anyOn = true break end
        end
        if not anyOn then
            for _, need in ipairs(rcvNeedOrder) do
                S[rcvCareKey[need]] = true
                syncToggle(rcvCareKey[need], true)
            end
            notify("Take Care of Myself", "Enabled all 6 needs automatically — uncheck any you want to skip.")
            logHist("RECOVER", "self-care: all 6 needs auto-enabled")
        end
        logHist("RECOVER", string.format("Take Care of Myself ON low=%d target=%.1f public=%s spend=%s",
            rcvLowPct(), rcvTargetPct(), tostring(S.careUsePublic == true),
            tostring(S.careAllowSpend == true)))
    end,
    stop = function(reason)
        rcvState.needCooldownUntil = {}
        rcvState.homeEmpty = {}
        logHist("RECOVER", "Take Care of Myself OFF" .. (reason and (" (" .. tostring(reason) .. ")") or ""))
    end,
})

-- ============================================================
-- SKILLS (Auto Skill Up)
-- ============================================================
local sklNames = { "Cooking", "Charisma", "Fitness", "Logic", "Music", "Painting" }
local sklState = {
    cooldowns = {},        -- key -> os.clock() kapan boleh lagi
    talkCooldowns = {},    -- npc/topic key -> kapan boleh lagi
    gained = {},           -- skill -> perkiraan XP sesi ini
    lotCatalog = nil,      -- hasil scan equipment lot
    lotCatalogAt = 0,
    lotSummary = nil,      -- ringkasan boolean per kategori
    lotSummaryUntil = 0,
    recipeCache = nil,     -- {fridgeId, level, recipeId}
    lowWarnAt = 0,
    skillConfig = nil,
}

local function sklTargetLevel()
    return rcvClamp(math.floor(rcvNum(S.skillsTargetLevel, 10) + 0.5), 1, 10)
end

local function sklLevel(name)
    return math.max(1, math.floor(rcvNum(skillLevel(name), 1)))
end

local function sklXP(name)
    return rcvNum(skillXP(name), 0)
end

local function sklXPToNext(level)
    if not sklState.skillConfig then
        local mod = rcvRemote("skillConfig", { "SkillSystem", "SkillConfig" })
        if mod then
            local ok, config = pcall(require, mod)
            if ok and type(config) == "table" then sklState.skillConfig = config end
        end
    end
    local config = sklState.skillConfig
    if config and type(config.XPToNext) == "function" then
        local ok, value = pcall(config.XPToNext, level)
        if ok and tonumber(value) and tonumber(value) > 0 then return tonumber(value) end
    end
    return 100
end

local function sklCooldownLeft(key)
    local until_ = sklState.cooldowns[key]
    if not until_ then return 0 end
    return until_ - os.clock()
end

local function sklSetCooldown(key, seconds)
    sklState.cooldowns[key] = os.clock() + seconds
end

local function sklCleanCooldowns()
    local now = os.clock()
    for key, until_ in pairs(sklState.cooldowns) do
        if until_ <= now then sklState.cooldowns[key] = nil end
    end
    for key, until_ in pairs(sklState.talkCooldowns) do
        if until_ <= now then sklState.talkCooldowns[key] = nil end
    end
end

local function sklSummaryLine()
    local parts = {}
    for _, name in ipairs(sklNames) do
        local level = sklLevel(name)
        local gained = sklState.gained[name] or 0
        local text = string.format("%s %d (%.0f/%.0f", string.sub(name, 1, 4), level,
            sklXP(name), sklXPToNext(level))
        if gained > 0 then text = text .. string.format(" +%.0f", gained) end
        parts[#parts + 1] = text .. ")"
    end
    return table.concat(parts, " | ")
end

-- Alasan pause: "blocked" / "selfcare" / "low-energy" / nil.
local function sklPauseReason()
    if rcvIsBlocked() then return "blocked" end
    if S.skillsPauseLowNeeds ~= false then
        local needed = rcvNeedsSelfCare()
        if needed then return "selfcare" end
        if rcvNeed("Energy", 100) < 12 then return "low-energy" end
    end
    return nil
end

local function sklClearActions()
    rcvFire(rcvLifeRemote("ClearQueue"))
    rcvFire(rcvLifeRemote("CancelAction"))
    rcvWake()
    local h, r = hum(), root()
    if h and h.Sit then pcall(function() h.Jump = true end) end
    if h and r then pcall(function() h:MoveTo(r.Position) end) end
end

local function sklLowEnergyHandler(reason)
    local energy = rcvNeed("Energy", 0)
    setStage(string.format("Skills: paused (%s, Energy %.0f%%)", tostring(reason), energy))
    if os.clock() - sklState.lowWarnAt >= 30 then
        sklState.lowWarnAt = os.clock()
        notify("Auto Skill Up", string.format(
            "Energy %.0f%% too low (%s) — enable Auto Self-Care or rest!", energy, tostring(reason)))
        logHist("SKILL", string.format("WARN low energy pause reason=%s Energy=%.1f", tostring(reason), energy))
    end
    local needed = rcvNeedsSelfCare()
    if needed and featureEnabled("autoSelfCare") then
        return -- biarkan driver menjalankan self-care (priority lebih kecil)
    end
    task.wait(2.5)
end

-- ---------- scan equipment lot ----------
local function sklLotCenter(lot)
    if not lot then return nil end
    local ok, cf = pcall(function() return lot:GetBoundingBox() end)
    if ok and cf then return cf.Position end
    local children = lot:GetChildren()
    for i = 1, math.min(25, #children) do
        local pos = rcvModelPos(children[i])
        if pos then return pos end
    end
    return nil
end

local function sklScanLot(force)
    local now = os.clock()
    if not force and sklState.lotCatalog and now - sklState.lotCatalogAt < 90 then
        return sklState.lotCatalog
    end
    local lot = rcvOwnLot()
    if not lot then return nil end
    local center = sklLotCenter(lot)
    if center and not force and rcvDistTo(center) > 160 then return nil end
    if #lot:GetChildren() <= 2 then return nil end
    local descendants = lot:GetDescendants()
    if #descendants < 10 then return nil end

    local catalog = {
        cook = {}, gym = {}, music = {}, paint = {}, comp = {}, book = {},
        chairs = {}, fridge = nil,
    }
    local compCandidates = {}
    for i, inst in ipairs(descendants) do
        if inst:IsA("Model") then
            local itemId = attr(inst, "ItemId", nil)
            local label = string.lower(tostring(itemId or inst.Name))
            local pos = rcvModelPos(inst)
            local entry = {
                model = inst,
                id = tostring(attr(inst, "Id", nil) or inst.Name),
                buildId = attr(inst, "BuildId", nil) and tostring(attr(inst, "BuildId", nil)) or nil,
                pos = pos,
            }
            if string.find(label, "chair", 1, true) or string.find(label, "stool", 1, true)
                or string.find(label, "seat", 1, true) then
                if pos then catalog.chairs[#catalog.chairs + 1] = pos end
            end
            if entry.buildId and (attr(inst, "FunctionalRefrigerator", false) == true
                or string.find(label, "fridge", 1, true)) then
                if not catalog.fridge then catalog.fridge = entry end
            end
            if string.find(label, "fridge", 1, true) or string.find(label, "range", 1, true)
                or string.find(label, "stove", 1, true) or string.find(label, "oven", 1, true) then
                catalog.cook[#catalog.cook + 1] = entry
            elseif string.find(label, "gym", 1, true)
                and not string.find(label, "hexdumbbell", 1, true)
                and not string.find(label, "rounddumbbell", 1, true)
                and not string.find(label, "minidumbbells", 1, true)
                and not string.find(label, "daycare", 1, true)
                and not string.find(label, "baby", 1, true)
                and not string.find(label, "toddler", 1, true)
                and not string.find(label, "soft", 1, true)
                and not string.find(label, "playmat", 1, true) then
                catalog.gym[#catalog.gym + 1] = entry
            elseif string.find(label, "guitar", 1, true) or string.find(label, "piano", 1, true)
                or string.find(label, "music", 1, true) or string.find(label, "drum", 1, true)
                or string.find(label, "violin", 1, true) or string.find(label, "keyboard", 1, true)
                or attr(inst, "MusicProp", false) == true
                or attr(inst, "MusicKind", nil) ~= nil then
                catalog.music[#catalog.music + 1] = entry
            elseif string.find(label, "easel", 1, true) then
                catalog.paint[#catalog.paint + 1] = entry
            elseif string.find(label, "computer", 1, true) then
                compCandidates[#compCandidates + 1] = entry
            elseif string.find(label, "bookcase", 1, true) or string.find(label, "bookshelf", 1, true) then
                catalog.book[#catalog.book + 1] = entry
            end
        end
        if i % 1500 == 0 then task.wait() end
    end
    -- Komputer hanya valid kalau ada kursi dalam 8 stud.
    for _, entry in ipairs(compCandidates) do
        if entry.pos then
            for _, chairPos in ipairs(catalog.chairs) do
                if (entry.pos - chairPos).Magnitude <= 8 then
                    catalog.comp[#catalog.comp + 1] = entry
                    break
                end
            end
        end
    end
    local function byDistance(a, b)
        return rcvDistTo(a.pos) < rcvDistTo(b.pos)
    end
    for _, key in ipairs({ "cook", "gym", "music", "paint", "comp", "book" }) do
        table.sort(catalog[key], byDistance)
    end
    sklState.lotCatalog = catalog
    sklState.lotCatalogAt = now
    local summary = {}
    local any = false
    for _, key in ipairs({ "cook", "gym", "music", "paint", "comp", "book" }) do
        summary[key] = #catalog[key] > 0
        if summary[key] then any = true end
    end
    sklState.lotSummary = summary
    sklState.lotSummaryUntil = now + (any and 180 or 15)
    logHist("SKILL", string.format("lot scan cook=%d gym=%d music=%d paint=%d comp=%d book=%d fridge=%s",
        #catalog.cook, #catalog.gym, #catalog.music, #catalog.paint,
        #catalog.comp, #catalog.book, tostring(catalog.fridge ~= nil)))
    return catalog
end

local function sklLotSummary()
    if sklState.lotSummary and os.clock() < sklState.lotSummaryUntil then
        return sklState.lotSummary
    end
    return nil
end

-- ---------- sumber training per skill ----------
local function sklBookId(skill)
    local level = sklLevel(skill)
    local tier = 1
    if level >= 7 then tier = 3 elseif level >= 4 then tier = 2 end
    return skill .. "_" .. tostring(tier)
end

-- Daftar tier berurutan; tiap tier: {kind, where, model, id, activity, bookId,
-- energyMin, cdKey}. kind: gym/music/paint/computer/read/talk/cook/pubgym.
local function sklSources(skill)
    local sources = {}
    local catalog = sklState.lotCatalog
    local summary = sklLotSummary()
    local function homeTier(kind, category, extra)
        local entry = catalog and catalog[category] and catalog[category][1] or nil
        if entry then
            local tier = { kind = kind, where = "home", model = entry.model, id = entry.id,
                buildId = entry.buildId, pos = entry.pos }
            if extra then for k, v in pairs(extra) do tier[k] = v end end
            sources[#sources + 1] = tier
        elseif summary and summary[category] then
            -- Katalog belum ter-scan tapi ringkasan bilang ada: resolve setelah pulang.
            local tier = { kind = kind, where = "home", model = nil, id = "home", unresolved = true }
            if extra then for k, v in pairs(extra) do tier[k] = v end end
            sources[#sources + 1] = tier
        end
    end
    local function computerTier(activity)
        homeTier("computer", "comp", { activity = activity })
    end
    local function bookTier()
        homeTier("read", "book", { bookId = sklBookId(skill) })
    end

    if skill == "Fitness" then
        homeTier("gym", "gym", { energyMin = 8 })
        -- gym/yogamat publik
        local pubBest, pubBestDist = nil, math.huge
        for _, inst in ipairs(CollectionService:GetTagged("PublicBuild")) do
            local itemId = attr(inst, "ItemId", nil)
            if itemId == nil and inst.Parent then itemId = attr(inst.Parent, "ItemId", nil) end
            local label = string.lower(tostring(itemId or inst.Name))
            if string.find(label, "yogamat", 1, true) or string.find(label, "gym", 1, true) then
                local pos = rcvModelPos(inst)
                local d = rcvDistTo(pos)
                if pos and d < pubBestDist then
                    pubBestDist = d
                    pubBest = { kind = "pubgym", where = "town", model = inst,
                        id = inst.Name, pos = pos, energyMin = 8 }
                end
            end
        end
        if pubBest then
            sources[#sources + 1] = pubBest
        else
            sources[#sources + 1] = { kind = "pubgym", where = "town", model = nil,
                id = "plaza", pos = Vector3.new(897, 351, 2942), energyMin = 8 }
        end
        computerTier("ResearchFitness")
        bookTier()
    elseif skill == "Charisma" then
        sources[#sources + 1] = { kind = "talk", where = "town", id = "town" }
        computerTier("Chat")
        bookTier()
    elseif skill == "Logic" then
        computerTier("Program")
        bookTier()
    elseif skill == "Music" then
        homeTier("music", "music", { energyMin = 8 })
        computerTier("ResearchMusic")
        bookTier()
    elseif skill == "Painting" then
        homeTier("paint", "paint")
        computerTier("ResearchPainting")
        bookTier()
    elseif skill == "Cooking" then
        homeTier("cook", "cook")
        computerTier("ResearchCooking")
        bookTier()
    end

    for _, tier in ipairs(sources) do
        if tier.kind == "computer" then
            tier.cdKey = "src:comp:" .. skill .. ":" .. tostring(tier.id)
        elseif tier.kind == "read" then
            tier.cdKey = "src:read:" .. skill .. ":" .. tostring(tier.id)
        elseif tier.kind == "pubgym" then
            tier.cdKey = "src:pubgym:" .. tostring(tier.id)
        elseif tier.kind == "talk" then
            tier.cdKey = "src:talk:town"
        elseif tier.unresolved then
            tier.cdKey = "src:" .. tier.kind .. ":home"
        else
            tier.cdKey = "src:" .. tier.kind .. ":" .. tostring(tier.id)
        end
    end
    return sources
end

-- Pilih tier pertama yang tidak cooldown & energy cukup.
-- Return tier | nil, reason ("low-energy" / "no-source")
local function sklPickSource(skill)
    local energy = rcvNeed("Energy", 100)
    local blockedByEnergy = false
    for _, tier in ipairs(sklSources(skill)) do
        if sklCooldownLeft(tier.cdKey) <= 0 then
            if tier.energyMin and energy < tier.energyMin then
                blockedByEnergy = true
            else
                return tier, nil
            end
        end
    end
    if blockedByEnergy then return nil, "low-energy" end
    return nil, "no-source"
end

-- ---------- pergi ke lokasi ----------
local function sklGoHome()
    local lot = rcvOwnLot()
    local center = sklLotCenter(lot)
    if center and rcvDistTo(center) <= 160 then return true end
    sklClearActions()
    local ok = rcvGoHome()
    task.wait(0.45)
    center = sklLotCenter(rcvOwnLot())
    if center and rcvDistTo(center) <= 160 then return true end
    return ok and rcvNearHome()
end

local function sklGoTown()
    local center = sklLotCenter(rcvOwnLot())
    if center and rcvDistTo(center) > 160 then return true end
    if not center and not rcvNearHome() then return true end
    sklClearActions()
    invokeJobRequest("TeleportToWork", "Market")
    task.wait(1.0)
    return true
end

local function sklHasLOS(targetPos, targetModel)
    local r = root()
    if not r then return false end
    local origin = r.Position + Vector3.new(0, 1.5, 0)
    local direction = (targetPos + Vector3.new(0, 1.5, 0)) - origin
    local hit = rcvRaycast(origin, direction, rcvExcludeList(nil))
    if not hit then return true end
    if targetModel and hit.Instance:IsDescendantOf(targetModel) then return true end
    if targetModel and hit.Instance == targetModel then return true end
    return false
end

-- Dekati target: PivotTo offset bila perlu, fallback MoveTo.
local function sklApproach(targetPos, targetModel, reach)
    if not targetPos then return false end
    pcall(function() LP:RequestStreamAroundAsync(targetPos) end)
    if rcvDistTo(targetPos) <= reach and sklHasLOS(targetPos, targetModel) then
        return true
    end
    local h = hum()
    if h and h.Sit then pcall(function() h.Jump = true end) end
    local offsets = {
        Vector3.new(3.2, 0, 0), Vector3.new(-3.2, 0, 0),
        Vector3.new(0, 0, 3.2), Vector3.new(0, 0, -3.2),
        Vector3.new(2.5, 0, 2.5), Vector3.new(-2.5, 0, -2.5),
        Vector3.new(0, 0, 0),
    }
    local exclude = rcvExcludeList(targetModel)
    local attempts = 0
    for _, offset in ipairs(offsets) do
        if attempts >= 2 then break end
        local candidate = targetPos + offset + Vector3.new(0, 4, 0)
        local floorHit = rcvRaycast(candidate, Vector3.new(0, -10, 0), exclude)
        if floorHit then
            local landPos = floorHit.Position + Vector3.new(0, 3, 0)
            local losHit = rcvRaycast(landPos, targetPos - landPos, exclude)
            if not losHit then
                attempts = attempts + 1
                local c = char()
                if c then
                    pcall(function()
                        local r = root()
                        if r then r.AssemblyLinearVelocity = Vector3.new(0, 0, 0) end
                        c:PivotTo(CFrame.new(landPos,
                            Vector3.new(targetPos.X, landPos.Y, targetPos.Z)))
                    end)
                end
                task.wait(0.2)
                if rcvDistTo(targetPos) <= reach + 4 and sklHasLOS(targetPos, targetModel) then
                    return true
                end
            end
        end
    end
    if h then
        pcall(function() h:MoveTo(targetPos) end)
        task.wait(0.35)
    end
    return rcvDistTo(targetPos) <= reach + 6
end

-- ---------- aksi skill ----------
local function sklActionRemote(tier)
    if tier.kind == "gym" or tier.kind == "pubgym" then
        return rcvRemote("gymReq", { "GymSystem", "Remotes", "Request" }), "Use"
    elseif tier.kind == "music" then
        return rcvRemote("musicReq", { "MusicSystem", "Remotes", "Request" }), "Play"
    elseif tier.kind == "paint" then
        return rcvRemote("paintReq", { "PaintingSystem", "Remotes", "Request" }), "Paint"
    elseif tier.kind == "computer" then
        return rcvRemote("compReq", { "ComputerSystem", "Remotes", "Request" }), "Use"
    elseif tier.kind == "read" then
        return rcvRemote("readReq", { "ReadingSystem", "Remotes", "Request" }), "Read"
    end
    return nil, nil
end

local function sklFireAction(tier)
    local remote, verb = sklActionRemote(tier)
    if not remote or not tier.model then return false end
    if tier.kind == "computer" then
        return rcvFire(remote, tier.model, verb, tier.activity)
    elseif tier.kind == "read" then
        return rcvFire(remote, tier.model, verb, tier.bookId)
    end
    return rcvFire(remote, tier.model, verb)
end

local function sklModeSkill()
    local mode = S.skillsMode
    if type(mode) == "string" then
        for _, name in ipairs(sklNames) do
            if mode == name then return name end
        end
    end
    return nil -- All (Lowest First)
end

local function sklRecordGain(skill, levelBefore, xpBefore, perLevelBonus)
    local levelAfter, xpAfter = sklLevel(skill), sklXP(skill)
    local gained = 0
    if levelAfter > levelBefore then
        gained = xpAfter + (perLevelBonus or 10)
    elseif xpAfter > xpBefore + 0.05 then
        gained = xpAfter - xpBefore
    end
    if gained > 0 then
        sklState.gained[skill] = (sklState.gained[skill] or 0) + gained
        logHist("SKILL", string.format("PASS %s Lv%d %.1f->Lv%d %.1f (+%.1f)",
            skill, levelBefore, xpBefore, levelAfter, xpAfter, gained))
        setLast("Skills", sklSummaryLine())
    end
    return gained, levelAfter, xpAfter
end

-- Aksi generik gym/music/paint/computer/read. Return reason string.
local function sklRunGeneric(skill, tier)
    local checkFn = aliveCheck("autoSkills")
    setStage("Skills: " .. skill)
    local levelBefore, xpBefore = sklLevel(skill), sklXP(skill)
    logHist("SKILL", string.format("intent %s via %s (%s) Lv%d xp=%.1f",
        skill, tier.kind, tostring(tier.id), levelBefore, xpBefore))
    if not sklFireAction(tier) then
        sklSetCooldown(tier.cdKey, 45)
        logHist("SKILL", "FAIL " .. skill .. " missing-remote kind=" .. tier.kind)
        return "missing-remote"
    end
    local startedAt = os.clock()
    local lastGainAt = startedAt
    local gainedTotal = 0
    local actionSeen = false
    local lastStuckCheck = startedAt
    local lastPos = root() and root().Position or tier.pos
    local stuckCount, recoveries = 0, 0
    local target = sklTargetLevel()
    local focusSkill = sklModeSkill()

    while os.clock() - startedAt < 75 do
        if not checkFn() then return "cancelled" end
        if focusSkill and sklModeSkill() ~= focusSkill then
            sklClearActions()
            return "mode-changed"
        end
        local pause = sklPauseReason()
        if pause then
            sklClearActions()
            return pause
        end
        local levelNow, xpNow = sklLevel(skill), sklXP(skill)
        if levelNow > levelBefore or xpNow > xpBefore + 0.05 then
            local gained = sklRecordGain(skill, levelBefore, xpBefore, 10)
            gainedTotal = gainedTotal + gained
            levelBefore, xpBefore = levelNow, xpNow
            lastGainAt = os.clock()
            if levelNow >= target or levelNow >= 10 then
                sklClearActions()
                return "gained"
            end
            if not focusSkill then
                -- All mode: naik level -> pilih ulang skill terendah.
                sklClearActions()
                return "gained"
            end
        end
        local phase = rcvPhase()
        if phase ~= "" then actionSeen = true end
        if actionSeen and phase == "" then
            task.wait(0.18)
            local gained = sklRecordGain(skill, levelBefore, xpBefore, 10)
            gainedTotal = gainedTotal + gained
            break
        end
        -- Deteksi stuck.
        if gainedTotal <= 0 and os.clock() - lastStuckCheck >= 1.2 then
            lastStuckCheck = os.clock()
            local r, h = root(), hum()
            if r and tier.pos then
                local moved = (r.Position - lastPos).Magnitude
                local dist = rcvDistTo(tier.pos)
                local moving = h and h.MoveDirection.Magnitude > 0.1
                local stuck = (dist > 9 and moved < 1.2)
                    or (moving and moved < 0.7 and dist > 5.5)
                    or (dist <= 9 and not sklHasLOS(tier.pos, tier.model))
                if stuck then
                    stuckCount = stuckCount + 1
                else
                    stuckCount = 0
                end
                lastPos = r.Position
                if stuckCount >= 2 then
                    stuckCount = 0
                    recoveries = recoveries + 1
                    if recoveries > 2 then
                        logHist("SKILL", "WARN " .. skill .. " stuck after 2 recoveries")
                        break
                    end
                    logHist("SKILL", string.format("WARN %s stuck, recovery #%d", skill, recoveries))
                    sklClearActions()
                    local hh = hum()
                    if hh then pcall(function() hh.Jump = true end) end
                    sklApproach(tier.pos, tier.model, 5.5)
                    sklFireAction(tier)
                end
            end
        end
        local idleLimit = gainedTotal > 0 and 4.5 or 7.5
        if os.clock() - lastGainAt >= idleLimit then break end
        task.wait(0.25)
    end
    if rcvPhase() ~= "" then sklClearActions() end
    if gainedTotal <= 0 then
        sklSetCooldown(tier.cdKey, 45)
        logHist("SKILL", "WARN " .. skill .. " 0 XP from " .. tier.kind .. " (" .. tostring(tier.id) .. ")")
        return "no-gain"
    end
    return "gained"
end

-- Charisma: bicara ke NPC resident kota.
local function sklRunTalk(skill, tier)
    local checkFn = aliveCheck("autoSkills")
    if not sklGoTown() then
        sklSetCooldown(tier.cdKey, 30)
        return "go-town-failed"
    end
    local talkRemote = rcvLifeRemote("ResidentTalk")
    if not talkRemote then
        sklSetCooldown(tier.cdKey, 45)
        logHist("SKILL", "FAIL ResidentTalk missing")
        return "missing-ResidentTalk"
    end
    local topics = { "Chat", "Joke", "Compliment", "Hobbies", "HowAreYou", "Hello" }
    local target = sklTargetLevel()
    local totalGained = 0
    setStage("Skills: Charisma")
    for attempt = 1, 6 do
        if not checkFn() then return "cancelled" end
        if sklLevel(skill) >= target or sklLevel(skill) >= 10 then break end
        local pause = sklPauseReason()
        if pause then return pause end
        local npcs = {}
        for _, inst in ipairs(CollectionService:GetTagged("RoburbiaResident")) do
            if inst:IsA("Model") then
                local name = inst.Name
                if string.match(name, "^Resident_") or string.match(name, "^CityHall")
                    or name == "BambooSpaClerk" then
                    local pos = rcvModelPos(inst)
                    if pos then
                        npcs[#npcs + 1] = { model = inst, pos = pos, dist = rcvDistTo(pos) }
                    end
                end
            end
        end
        table.sort(npcs, function(a, b) return a.dist < b.dist end)
        local chosenNpc, chosenTopic = nil, nil
        local now = os.clock()
        for _, npc in ipairs(npcs) do
            if (sklState.talkCooldowns["npc:" .. npc.model.Name] or 0) <= now then
                for _, topic in ipairs(topics) do
                    if (sklState.talkCooldowns["npc:" .. npc.model.Name .. ":" .. topic] or 0) <= now then
                        chosenNpc, chosenTopic = npc, topic
                        break
                    end
                end
            end
            if chosenNpc then break end
        end
        if not chosenNpc then
            logHist("SKILL", "WARN no talk candidate (all on cooldown)")
            break
        end
        if chosenNpc.dist > 18 then
            sklApproach(chosenNpc.pos, chosenNpc.model, 12)
        end
        local levelBefore, xpBefore = sklLevel(skill), sklXP(skill)
        logHist("SKILL", string.format("intent talk %s topic=%s attempt=%d",
            chosenNpc.model.Name, chosenTopic, attempt))
        rcvFire(talkRemote, chosenNpc.model, chosenTopic)
        sklState.talkCooldowns["npc:" .. chosenNpc.model.Name] = os.clock() + 12
        sklState.talkCooldowns["npc:" .. chosenNpc.model.Name .. ":" .. chosenTopic] = os.clock() + 46
        local deadline = os.clock() + 1.05
        local gained = 0
        while os.clock() < deadline do
            gained = sklRecordGain(skill, levelBefore, xpBefore, 100)
            if gained > 0 then break end
            task.wait(0.12)
        end
        if gained > 0 then
            totalGained = totalGained + gained
        else
            sklState.talkCooldowns["npc:" .. chosenNpc.model.Name] = os.clock() + 120
            logHist("SKILL", "WARN 0 XP from talk " .. chosenNpc.model.Name .. " " .. chosenTopic)
        end
    end
    if totalGained <= 0 then
        sklSetCooldown(tier.cdKey, 20)
        return "no-gain"
    end
    return "gained"
end

-- Cooking: masak dari kulkas rumah.
local function sklRunCooking(skill, tier)
    local checkFn = aliveCheck("autoSkills")
    if not sklGoHome() then
        sklSetCooldown(tier.cdKey, 30)
        return "go-home-failed"
    end
    local catalog = sklScanLot(true)
    local fridge = catalog and catalog.fridge or nil
    if not fridge then
        sklSetCooldown(tier.cdKey, 60)
        logHist("SKILL", "FAIL no fridge for cooking skill")
        return "no-fridge"
    end
    local request, minigame = rcvCookReq(), rcvCookMinigame()
    if not request or not minigame then
        sklSetCooldown(tier.cdKey, 60)
        return "missing-cooking-remotes"
    end
    if fridge.pos then sklApproach(fridge.pos, fridge.model, 7) end
    setStage("Skills: Cooking")
    local levelBefore, xpBefore = sklLevel(skill), sklXP(skill)

    -- Resep: cache bila fridge+level sama; selain itu OpenRecipes pilih Available pertama.
    local function pickRecipe()
        local cache = sklState.recipeCache
        if cache and cache.fridgeId == fridge.buildId and cache.level == levelBefore then
            return cache.recipeId, true
        end
        local options = nil
        local conn = nil
        local okConn = pcall(function()
            conn = request.OnClientEvent:Connect(function(data)
                if type(data) == "table" and data.Event == "Recipes"
                    and type(data.Options) == "table" then
                    options = data.Options
                end
            end)
        end)
        if not okConn then return nil, false end
        rcvFire(request, { Action = "OpenRecipes", FridgeId = fridge.buildId })
        waitUntil(function() return options ~= nil end, 2.2, 0.1)
        if conn then pcall(function() conn:Disconnect() end) end
        rcvCloseRecipeMenu()
        if options then
            for _, option in ipairs(options) do
                if type(option) == "table" and option.Available and option.Id ~= nil then
                    local recipeId = tostring(option.Id)
                    sklState.recipeCache = {
                        fridgeId = fridge.buildId, level = levelBefore, recipeId = recipeId,
                    }
                    return recipeId, false
                end
            end
        end
        return nil, false
    end

    local recipeId, fromCache = pickRecipe()
    if recipeId then
        logHist("SKILL", string.format("intent cook %s fridge=%s cached=%s",
            recipeId, tostring(fridge.buildId), tostring(fromCache)))
        rcvFire(request, { Action = "ChooseRecipe", RecipeId = recipeId, FridgeId = fridge.buildId })
        local startedAt = os.clock()
        local lastMini = 0
        local busySeen = false
        local retried = false
        local feedbackSerial = lpAttr("SimFeedbackSerial", nil)
        while os.clock() - startedAt < 35 do
            if not checkFn() then return "cancelled" end
            local pause = sklPauseReason()
            if pause then
                sklClearActions()
                return pause
            end
            local busy = lpAttr("CookingBusy", false) == true
            if busy then busySeen = true end
            local feedback = lpAttr("SimFeedback", nil)
            local newFeedback = lpAttr("SimFeedbackSerial", nil) ~= feedbackSerial
            local missingIngredients = newFeedback and type(feedback) == "string"
                and string.find(string.lower(feedback), "ingredients are missing", 1, true) ~= nil
            if not retried and ((missingIngredients and not busySeen)
                or (fromCache and not busySeen and os.clock() - startedAt >= 1.6)) then
                retried = true
                sklState.recipeCache = nil
                local newRecipe = pickRecipe()
                if newRecipe then
                    recipeId = newRecipe
                    fromCache = false
                    startedAt = os.clock()
                    logHist("SKILL", "WARN retry cook with recipe " .. recipeId)
                    rcvFire(request, { Action = "ChooseRecipe", RecipeId = recipeId, FridgeId = fridge.buildId })
                end
            end
            local c = char()
            local kitchenAct = c and attr(c, "KitchenAct", nil) or nil
            if kitchenAct ~= nil and tostring(kitchenAct) ~= "" and tostring(kitchenAct) ~= "Fridge"
                and os.clock() - lastMini >= 0.45 then
                lastMini = os.clock()
                rcvFire(minigame, "Auto")
            end
            if busySeen and not busy then break end
            task.wait(0.15)
        end
    end
    -- Tunggu XP naik sebentar setelah masak selesai.
    local deadline = os.clock() + 0.65
    local gained = 0
    while os.clock() < deadline do
        gained = sklRecordGain(skill, levelBefore, xpBefore, 10)
        if gained > 0 then break end
        task.wait(0.1)
    end
    if lpAttr("CookingBusy", false) == true or rcvPhase() ~= "" then
        sklClearActions()
    end
    if gained <= 0 then
        sklState.recipeCache = nil
        sklSetCooldown(tier.cdKey, 45)
        logHist("SKILL", "WARN 0 XP from cooking")
        return "no-gain"
    end
    return "gained"
end

-- ---------- runCycle skills ----------
local function sklRunCycle()
    if not featureEnabled("autoSkills") then return false, "cancelled" end
    sklCleanCooldowns()
    local target = sklTargetLevel()

    local pause = sklPauseReason()
    if pause == "blocked" then
        setStage("Skills: paused (blocked)")
        task.wait(1.0)
        return true, "blocked"
    elseif pause then
        sklLowEnergyHandler(pause)
        return true, pause
    end

    local catalog = sklScanLot(false)
    if not catalog then
        -- Mungkin belum di rumah / lot belum stream: pulang lalu scan ulang.
        if sklGoHome() then
            waitUntil(function()
                local lot = rcvOwnLot()
                return lot ~= nil and #lot:GetChildren() >= 3
            end, 2.5, 0.25)
            catalog = sklScanLot(true)
        end
    end

    local focusSkill = sklModeSkill()
    local chosenSkill, chosenTier, chosenReason = nil, nil, nil
    if focusSkill then
        if sklLevel(focusSkill) >= target or sklLevel(focusSkill) >= 10 then
            chosenReason = "target-reached"
        else
            chosenSkill = focusSkill
            chosenTier, chosenReason = sklPickSource(focusSkill)
            if not chosenTier then
                chosenReason = chosenReason .. ":" .. focusSkill
            end
        end
    else
        local candidates = {}
        local anyBelowTarget = false
        for _, skill in ipairs(sklNames) do
            local level = sklLevel(skill)
            if level < target and level < 10 then
                anyBelowTarget = true
                if sklCooldownLeft("nosrc:" .. skill) <= 0 then
                    local tier, reason = sklPickSource(skill)
                    if tier then
                        candidates[#candidates + 1] = {
                            skill = skill, tier = tier, level = level,
                            ratio = sklXP(skill) / sklXPToNext(level),
                        }
                    elseif reason == "no-source" then
                        sklSetCooldown("nosrc:" .. skill, 45)
                    end
                end
            end
        end
        if not anyBelowTarget then
            chosenReason = "target-reached"
        elseif #candidates == 0 then
            -- Cek apakah semua terhalang energy.
            local energyBlocked = false
            for _, skill in ipairs(sklNames) do
                if sklLevel(skill) < target then
                    local _, reason = sklPickSource(skill)
                    if reason == "low-energy" then energyBlocked = true end
                end
            end
            chosenReason = energyBlocked and "low-energy:all" or "no-source-all"
        else
            table.sort(candidates, function(a, b)
                if a.level ~= b.level then return a.level < b.level end
                return a.ratio < b.ratio
            end)
            chosenSkill = candidates[1].skill
            chosenTier = candidates[1].tier
        end
    end

    if chosenReason == "target-reached" then
        logHist("SKILL", string.format("PASS all selected skills reached target level %d | %s",
            target, sklSummaryLine()))
        setLast("Skills", "Target Lv" .. tostring(target) .. " reached")
        notify("Auto Skill Up", "Target skill level reached (Lv." .. tostring(target) .. ")")
        enableFeature("autoSkills", false)
        return true, "target-reached"
    end
    if not chosenTier then
        if chosenReason and string.sub(chosenReason, 1, 10) == "low-energy" then
            sklLowEnergyHandler(chosenReason)
            return true, chosenReason
        end
        logHist("SKILL", "WARN no available source (" .. tostring(chosenReason) .. ")")
        setLast("Skills", "No source: " .. tostring(chosenReason))
        task.wait(5)
        return true, chosenReason or "no-source"
    end

    -- Pergi ke lokasi tier.
    if chosenTier.where == "home" then
        if not sklGoHome() then
            sklSetCooldown(chosenTier.cdKey, 30)
            logHist("SKILL", "FAIL go-home-failed for " .. chosenSkill)
            return true, "go-home-failed"
        end
        if chosenTier.unresolved then
            sklScanLot(true)
            local resolved = nil
            for _, tier in ipairs(sklSources(chosenSkill)) do
                if tier.kind == chosenTier.kind and tier.model then
                    resolved = tier
                    break
                end
            end
            if not resolved then
                sklSetCooldown(chosenTier.cdKey, 45)
                logHist("SKILL", "FAIL no-home-model for " .. chosenSkill .. " " .. chosenTier.kind)
                return true, "no-home-model"
            end
            chosenTier = resolved
        end
    elseif chosenTier.kind ~= "talk" then
        if not sklGoTown() then
            sklSetCooldown(chosenTier.cdKey, 30)
            return true, "go-town-failed"
        end
    end

    local reason
    if chosenTier.kind == "talk" then
        reason = sklRunTalk(chosenSkill, chosenTier)
    elseif chosenTier.kind == "cook" then
        reason = sklRunCooking(chosenSkill, chosenTier)
    else
        if chosenTier.pos then
            sklApproach(chosenTier.pos, chosenTier.model, 6.5)
        end
        reason = sklRunGeneric(chosenSkill, chosenTier)
    end
    if reason == "cancelled" then return false, "cancelled" end
    setLast("Skills", sklSummaryLine())
    return true, reason
end

registerFeature("autoSkills", {
    label = "Auto Skill Up",
    tab = "Skills",
    priority = 80,
    watchdog = 150,
    runCycle = sklRunCycle,
    onEnable = function()
        sklState.cooldowns = {}
        sklState.talkCooldowns = {}
        logHist("SKILL", string.format("Auto Skill Up ON mode=%s target=%d pauseLowNeeds=%s | %s",
            tostring(S.skillsMode or "All (Lowest First)"), sklTargetLevel(),
            tostring(S.skillsPauseLowNeeds ~= false), sklSummaryLine()))
        setLast("Skills", sklSummaryLine())
    end,
    stop = function(reason)
        sklClearActions()
        logHist("SKILL", "Auto Skill Up OFF" .. (reason and (" (" .. tostring(reason) .. ")") or ""))
    end,
})

]===])

runFragment("e_childcare_esp_webhook", [===[
-- ============================================================
-- Fragment E: ChildCare + ESP + Webhook (L2Roburbia)
-- Ditulis sendiri mengikuti spec fungsional JUSTIPLAY Roburbia
-- dan kontrak core di IMPL_API.md.
-- ============================================================

-- ============================================================
-- CHILDCARE
-- ============================================================

local childcareInFlight = {}
local childcareCooldownUntil = {}
local childcareNotifyAt = {}
local childcareMarkedInCare = false
local childcareCounters = { sent = 0, pickedUp = 0, hired = 0, extended = 0, dismissed = 0 }
local childcareOfferWaiter = false
local childcareOfferData = nil
local childcareOfferAt = 0

local CHILDCARE_DAYCARE_POINT = Vector2.new(1095, 2875)
local CHILDCARE_NANNY_PRICES = { [10] = 100, [20] = 150, [30] = 200 }

local function childcareNow()
    return os.clock()
end

local function childcareCooldownLeft(action)
    local until_ = childcareCooldownUntil[action] or 0
    return until_ - childcareNow()
end

local function childcareSetCooldown(action, seconds)
    childcareCooldownUntil[action] = childcareNow() + (seconds or 0)
end

local function childcareRemote(systemName)
    local system = RS:FindFirstChild(systemName)
    if not system then return nil, nil end
    return system:FindFirstChild("Remote"), system
end

local function childcareFireSignalFn()
    if type(Env.firesignal) == "function" then return Env.firesignal end
    local ok, fn = pcall(function() return rawget(_G, "firesignal") end)
    if ok and type(fn) == "function" then return fn end
    return nil
end

-- Klik tombol UI game bernama persis `buttonName` di ScreenGui yang
-- namanya mengandung salah satu pola di `guiPatterns`. Return true bila
-- tombol ketemu dan firesignal berhasil dipanggil.
local function childcareClickButton(buttonName, guiPatterns, timeout)
    local fireSignal = childcareFireSignalFn()
    if not fireSignal then return false end
    local playerGui = LP:FindFirstChildOfClass("PlayerGui")
    if not playerGui then return false end
    local deadline = childcareNow() + (timeout or 0.5)
    repeat
        for _, gui in ipairs(playerGui:GetChildren()) do
            if gui:IsA("ScreenGui") then
                local guiMatch = false
                for _, pattern in ipairs(guiPatterns) do
                    if string.find(gui.Name, pattern, 1, true) then guiMatch = true break end
                end
                if guiMatch then
                    for _, desc in ipairs(gui:GetDescendants()) do
                        if desc:IsA("TextButton") and desc.Name == buttonName and desc.Visible then
                            local ok = pcall(fireSignal, desc.MouseButton1Click)
                            if ok then return true end
                        end
                    end
                end
            end
        end
        if childcareNow() >= deadline then break end
        task.wait(0.05)
    until not Session.alive
    return false
end

-- Data anak dari attribute BabyState (JSON map id -> data).
-- Return array { id, name, minNeed, minNeedName }.
local function childcareBabies()
    local result = {}
    local raw = lpAttr("BabyState", nil)
    if type(raw) ~= "string" or raw == "" then return result end
    local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok or type(decoded) ~= "table" then return result end
    for id, data in pairs(decoded) do
        if type(data) == "table" then
            local babyId = data.Id or data.BabyId or id
            if type(babyId) == "string" and babyId ~= "" then
                local minNeed, minNeedName = 100, nil
                if type(data.Needs) == "table" then
                    for needName, value in pairs(data.Needs) do
                        if type(value) == "number" then
                            local rounded = math.floor(value + 0.5)
                            if rounded < minNeed then
                                minNeed = rounded
                                minNeedName = needName
                            end
                        end
                    end
                end
                result[#result + 1] = {
                    id = babyId,
                    name = data.Name or data.BabyName or "Baby",
                    minNeed = minNeed,
                    minNeedName = minNeedName,
                }
            end
        end
    end
    return result
end

-- Anak kita di workspace.BabyWorld, dipisah InCare / tidak.
local function childcareWorldBabies(babies)
    local inCare, notInCare = {}, {}
    local world = Workspace:FindFirstChild("BabyWorld")
    if not world then return inCare, notInCare, false end
    local knownIds = {}
    for _, baby in ipairs(babies or childcareBabies()) do knownIds[baby.id] = true end
    local foundAny = false
    for _, model in ipairs(world:GetChildren()) do
        local owner = model:GetAttribute("Owner")
        local babyId = model:GetAttribute("BabyId")
        if owner == LP.UserId or (type(babyId) == "string" and knownIds[babyId]) then
            foundAny = true
            local entry = {
                id = babyId,
                name = model:GetAttribute("BabyName") or model:GetAttribute("DisplayName") or model.Name,
                model = model,
            }
            if model:GetAttribute("InCare") == true then
                inCare[#inCare + 1] = entry
            else
                notInCare[#notInCare + 1] = entry
            end
        end
    end
    return inCare, notInCare, foundAny
end

-- Inferensi semua anak sudah di daycare (BabyWorld bisa tidak ter-stream).
local function childcareAllInCare(babies)
    babies = babies or childcareBabies()
    if #babies == 0 then return false end
    local inCare, notInCare, foundAny = childcareWorldBabies(babies)
    if #notInCare > 0 then
        childcareMarkedInCare = false
        return false
    end
    if #inCare >= #babies then
        childcareMarkedInCare = true
        return true
    end
    if not foundAny then
        local mapBabies = lpAttr("MapBabies", nil)
        if type(mapBabies) == "string" and mapBabies ~= "" then
            local atDaycare, total = 0, 0
            for x, y in string.gmatch(mapBabies, "(-?%d+%.?%d*),(-?%d+%.?%d*)") do
                total = total + 1
                local point = Vector2.new(tonumber(x) or 0, tonumber(y) or 0)
                if (point - CHILDCARE_DAYCARE_POINT).Magnitude <= 65 then
                    atDaycare = atDaycare + 1
                end
            end
            if total > 0 and atDaycare >= #babies and childcareMarkedInCare then
                return true
            end
            if atDaycare < #babies then
                childcareMarkedInCare = false
            end
        end
    end
    return childcareMarkedInCare and #inCare > 0
end

local function childcareBalance()
    return math.floor(tonumber(balance()) or 0)
end

local function childcareCanAfford(cost)
    if not cost or cost <= 0 then return true end
    return (childcareBalance() - cost) >= (tonumber(S.childcareMinBalance) or 0)
end

local function childcareDaycareFeePerKid(offerFee)
    if lpAttr("EconPass_RoburbiaPlus", false) == true then return 0 end
    if type(offerFee) == "number" then return offerFee end
    local _, system = childcareRemote("DaycareSystem")
    local fee = system and system:GetAttribute("Fee")
    if type(fee) == "number" then return fee end
    return 30
end

local function childcareNannyName()
    local raw = tostring(S.childcareNanny or "Mabel (Warm)")
    local first = string.match(raw, "^(%a+)")
    if first == "Mabel" or first == "Joy" or first == "Iris" then return first end
    return "Mabel"
end

local function childcareNannyMinutes()
    local minutes = tonumber(string.match(tostring(S.childcareMinutes or ""), "(%d+)"))
    if minutes == 10 or minutes == 20 or minutes == 30 then return minutes end
    return 20
end

local function childcareNannyPrice(minutes, babyCount)
    local base = CHILDCARE_NANNY_PRICES[minutes] or 150
    local count = math.max(1, babyCount or 1)
    return math.floor(base * (1 + 0.5 * (count - 1)) + 0.5)
end

local function childcareNannyState()
    local key = lpAttr("NannyKey", "")
    local phase = lpAttr("NannyPhase", "")
    if type(key) ~= "string" then key = "" end
    if type(phase) ~= "string" then phase = "" end
    local remaining = 0
    if key ~= "" and phase ~= "" and phase ~= "Leaving" then
        local endsAt = tonumber(lpAttr("NannyEndsAt", 0)) or 0
        if endsAt > 0 then
            remaining = math.max(0, endsAt - Workspace:GetServerTimeNow())
        end
    end
    return key, phase, remaining
end

local function childcareAlert(reasonKey, message, urgent)
    local now = childcareNow()
    if (childcareNotifyAt[reasonKey] or 0) > now then return end
    childcareNotifyAt[reasonKey] = now + 25
    notify("ChildCare", message)
    logHist("CHILD", "WARN " .. reasonKey .. ": " .. message)
    webhookEmit("childcareAlert", "ChildCare Notice", message,
        { { name = "Balance", value = "$" .. tostring(childcareBalance()), inline = true } },
        0xF59E0B, "childcareAlert:" .. reasonKey, 25)
end

local function childcareDismissNotes()
    if not S.childcareDismissNotes then return end
    task.spawn(function()
        task.wait(0.35)
        if not Session.alive then return end
        if childcareClickButton("Thanks", { "DaycareOfferUI", "Nanny", "Creche" }, 1.5) then
            logHist("CHILD", "PASS dismissed care note card")
        end
    end)
end

local function childcareNearestCaregiver()
    local staff = Workspace:FindFirstChild("DaycareStaff")
    local rootPart = root()
    if not staff or not rootPart then return nil, math.huge end
    local best, bestDist = nil, math.huge
    for _, name in ipairs({ "DaycareCaregiver", "SpaKidsNanny" }) do
        local npc = staff:FindFirstChild(name)
        if npc then
            local ok, pivot = pcall(function() return npc:GetPivot() end)
            if ok and pivot then
                local dist = (pivot.Position - rootPart.Position).Magnitude
                if dist < bestDist then
                    best, bestDist = npc, dist
                end
            end
        end
    end
    return best, bestDist
end

-- ---------- Trigger ----------
local function childcareIsWorking()
    local shift = jobShift()
    if type(shift) == "string" and shift ~= "" then return true end
    for _, key in ipairs({ "autoDelivery", "autoFish", "autoCook", "autoFlorist", "autoToymaker", "autoMarket" }) do
        if featureEnabled(key) then return true end
    end
    return false
end

local function childcareIsFarming()
    if childcareIsWorking() then return true end
    return featureEnabled("autoPaint") or featureEnabled("autoSkills")
end

local function childcareTriggerMet(trigger, babies)
    local text = string.lower(tostring(trigger or ""))
    if string.find(text, "need", 1, true) or string.find(text, "low", 1, true) then
        local threshold = tonumber(S.childcareLowNeedPct) or 40
        for _, baby in ipairs(babies or childcareBabies()) do
            if baby.minNeed <= threshold then return true, "kid needs low" end
        end
        return false, "kid needs ok"
    elseif string.find(text, "farm", 1, true) or string.find(text, "auto", 1, true) then
        return childcareIsFarming(), "farming"
    elseif string.find(text, "work", 1, true) or string.find(text, "job", 1, true) then
        return childcareIsWorking(), "working"
    end
    return true, "always"
end

local function childcareOfferAction()
    local text = string.lower(tostring(S.childcareDaycareAction or ""))
    if string.find(text, "send", 1, true) or string.find(text, "daycare", 1, true) then
        return "send"
    elseif string.find(text, "decline", 1, true) then
        return "decline"
    end
    return "off"
end

local function childcareDaycareTriggerActive(babies)
    if not S.autoSendDaycare then return false, "off" end
    return childcareTriggerMet(S.childcareDaycareTrigger, babies)
end

local function childcareNannyTriggerActive(babies)
    if S.autoHireNanny then
        local met, reason = childcareTriggerMet(S.childcareTrigger, babies)
        if met then return true, reason end
    end
    if S.childcareFallbackNanny and childcareOfferAction() == "send" and not childcareIsWorking() then
        return true, "DaycareFallback"
    end
    return false, "off"
end

-- ---------- Aksi ----------
local childcareSendNow, childcarePickup, childcareHire, childcareExtend, childcareDismiss

local function childcareAcceptOffer(data, source)
    local babies = childcareBabies()
    local count = babies and #babies or 0
    if type(data) == "table" and type(data.Babies) == "table" and #data.Babies > 0 then
        count = #data.Babies
    end
    if count <= 0 then return false, "no babies in offer" end
    local feePerKid = childcareDaycareFeePerKid(type(data) == "table" and data.Fee or nil)
    local cost = math.floor(feePerKid * count + 0.5)
    if not childcareCanAfford(cost) then
        childcareAlert("daycare_funds", string.format(
            "Daycare skipped: need $%d above reserve $%d (have $%d).",
            cost, tonumber(S.childcareMinBalance) or 0, childcareBalance()))
        childcareClickButton("Decline", { "DaycareOfferUI" }, 0.8)
        return false, "insufficient funds"
    end
    local inCareBefore = #(childcareWorldBabies(babies))
    local balanceBefore = childcareBalance()
    local clicked = childcareClickButton("Send", { "DaycareOfferUI" }, 1)
    if not clicked then
        local remote = childcareRemote("DaycareSystem")
        if remote then
            pcall(function() remote:FireServer("Send") end)
            logHist("CHILD", "intent accept offer via FireServer Send (" .. tostring(source) .. ")")
        else
            return false, "DaycareSystem.Remote missing"
        end
    end
    local verified = waitUntil(function()
        if childcareBalance() < balanceBefore then return true end
        if #(childcareWorldBabies(babies)) > inCareBefore then return true end
        return false
    end, 2.5, 0.08)
    if verified or (cost <= 0 and clicked) then
        childcareCounters.sent = childcareCounters.sent + 1
        childcareMarkedInCare = true
        logHist("CHILD", string.format("PASS daycare sent kids=%d cost=$%d bal=%d->%d",
            count, cost, balanceBefore, childcareBalance()))
        setLast("ChildCare", "Daycare: " .. tostring(count) .. " kid(s) sent")
        return true, "sent"
    end
    logHist("CHILD", "FAIL daycare send not confirmed")
    return false, "send not confirmed"
end

local function childcareDeclineOffer(source)
    local clicked = childcareClickButton("Decline", { "DaycareOfferUI" }, 0.8)
    if not clicked then
        local remote = childcareRemote("DaycareSystem")
        if remote then
            pcall(function() remote:FireServer("Decline") end)
        end
    end
    logHist("CHILD", "PASS offer declined (" .. tostring(source) .. ")")
    return true, "declined"
end

childcareSendNow = function(triggerTag, isManual)
    if childcareInFlight.daycareSend then return false, "busy" end
    if not isManual and childcareCooldownLeft("daycareSend") > 0 then
        return false, "cooldown"
    end
    local babies = childcareBabies()
    if #babies == 0 then
        if isManual then notify("ChildCare", "No babies found.") end
        return false, "no babies"
    end
    if childcareAllInCare(babies) then
        if isManual then notify("ChildCare", "All kids are already at Happy Tots Daycare.") end
        return true, "already in care"
    end
    childcareInFlight.daycareSend = true
    local ok, result, reason = pcall(function()
        local inCare, notInCare = childcareWorldBabies(babies)
        local sendCount = math.max(1, #babies - #inCare)
        local cost = math.floor(childcareDaycareFeePerKid(nil) * sendCount + 0.5)
        if not childcareCanAfford(cost) then
            childcareSetCooldown("daycareSend", 25)
            childcareAlert("daycare_funds", string.format(
                "Send to Daycare skipped: need $%d above reserve $%d (have $%d).",
                cost, tonumber(S.childcareMinBalance) or 0, childcareBalance()))
            return false, "insufficient funds"
        end

        -- Jalur proximity: dekat caregiver, Leave per anak.
        local caregiver, caregiverDist = childcareNearestCaregiver()
        if caregiver and caregiverDist <= 15 and #notInCare > 0 then
            local shop = RS:FindFirstChild("ShopSystem")
            local shopEvent = shop and shop:FindFirstChild("Event")
            if shopEvent then
                local inCareBefore = #inCare
                for _, baby in ipairs(notInCare) do
                    if baby.id then
                        pcall(function() shopEvent:FireServer("Leave:" .. baby.id, caregiver) end)
                        task.wait(0.2)
                    end
                end
                local arrived = waitUntil(function()
                    return #(childcareWorldBabies(babies)) > inCareBefore
                end, 3, 0.15)
                if arrived then
                    childcareCounters.sent = childcareCounters.sent + 1
                    childcareMarkedInCare = true
                    childcareSetCooldown("daycareSend", 10)
                    logHist("CHILD", "PASS daycare leave via caregiver dist=" .. string.format("%.1f", caregiverDist))
                    setLast("ChildCare", "Daycare: kids left with caregiver")
                    return true, "sent via caregiver"
                end
                logHist("CHILD", "WARN Leave tidak terkonfirmasi, lanjut roundtrip")
            end
        end

        -- Roundtrip instant lewat clock-in Market.
        local shift = jobShift()
        if type(shift) == "string" and shift ~= "" then
            childcareSetCooldown("daycareSend", 15)
            return false, "in job shift"
        end
        local busyFree = waitUntil(function()
            return Session.busy == nil or Session.busy == "childcare"
        end, 10, 0.2)
        if not busyFree then
            logHist("CHILD", "FAIL driver busy, daycare send ditunda")
            if isManual then notify("ChildCare", "Driver busy — pause active farm briefly or wait a moment.") end
            return false, "driver busy"
        end
        Session.busy = "childcare"
        local balanceBefore = childcareBalance()
        local sentOk, sentReason = false, "no offer"
        local flowOk, flowErr = pcall(function()
            childcareOfferData = nil
            childcareOfferWaiter = true
            local tpOk, tpMsg = invokeJobRequest("TeleportToWork", "Market")
            if not tpOk then
                childcareSetCooldown("daycareSend", 15)
                sentReason = "TeleportToWork failed: " .. tostring(tpMsg)
                return
            end
            task.wait(0.35)
            invokeJobRequest("ClockIn", "Market")
            local gotOffer = waitUntil(function()
                return childcareOfferData ~= nil
            end, 2.6, 0.05)
            childcareOfferWaiter = false
            if gotOffer then
                local data = childcareOfferData
                childcareOfferData = nil
                local offerCount = sendCount
                if type(data) == "table" and type(data.Babies) == "table" and #data.Babies > 0 then
                    offerCount = #data.Babies
                end
                local offerCost = math.floor(childcareDaycareFeePerKid(
                    type(data) == "table" and data.Fee or nil) * offerCount + 0.5)
                if not childcareCanAfford(offerCost) then
                    childcareClickButton("Decline", { "DaycareOfferUI" }, 0.8)
                    local remote = childcareRemote("DaycareSystem")
                    if remote then pcall(function() remote:FireServer("Decline") end) end
                    childcareSetCooldown("daycareSend", 25)
                    childcareAlert("daycare_funds", string.format(
                        "Daycare skipped: need $%d above reserve $%d (have $%d).",
                        offerCost, tonumber(S.childcareMinBalance) or 0, childcareBalance()))
                    sentReason = "insufficient funds"
                    return
                end
                local clicked = childcareClickButton("Send", { "DaycareOfferUI" }, 1)
                if not clicked then
                    local remote = childcareRemote("DaycareSystem")
                    if remote then pcall(function() remote:FireServer("Send") end) end
                end
                local verified = waitUntil(function()
                    return childcareBalance() < balanceBefore
                end, 2.5, 0.08)
                if verified or (offerCost <= 0 and clicked) then
                    sentOk, sentReason = true, "sent"
                    childcareCounters.sent = childcareCounters.sent + 1
                    childcareMarkedInCare = true
                    childcareSetCooldown("daycareSend", 10)
                    logHist("CHILD", string.format(
                        "PASS daycare roundtrip tag=%s babies=%d bal=%d->%d",
                        tostring(triggerTag), offerCount, balanceBefore, childcareBalance()))
                    setLast("ChildCare", "Daycare: " .. tostring(offerCount) .. " kid(s) sent")
                else
                    sentReason = "send not confirmed"
                    childcareSetCooldown("daycareSend", 20)
                    logHist("CHILD", "FAIL daycare roundtrip tidak terkonfirmasi")
                end
            else
                childcareSetCooldown("daycareSend", 25)
                sentReason = "no offer (kids may already be in daycare)"
                logHist("CHILD", "SKIP no Offer pushed (kids likely already in Daycare)")
                if isManual then notify("ChildCare", "No Daycare offer — kids may already be in Daycare.") end
            end
        end)
        childcareOfferWaiter = false
        if not flowOk then
            childcareSetCooldown("daycareSend", 20)
            logHist("CHILD", "FAIL daycare roundtrip error: " .. tostring(flowErr))
            sentOk, sentReason = false, tostring(flowErr)
        end
        -- Selalu clock-out + pulang ke plot.
        pcall(clockOutJob)
        task.wait(0.6)
        if lpAttr("OwnsBuildPlot", false) == true then
            local life = RS:FindFirstChild("LifeSystem")
            local returnRemote = life and life:FindFirstChild("ReturnToClaimedLot")
            if returnRemote then
                local deadline = childcareNow() + 12
                while Session.alive and childcareNow() < deadline do
                    local callOk, ret = pcall(function() return returnRemote:InvokeServer() end)
                    if callOk and (ret == true or (type(ret) == "table" and ret.Ok == true)) then
                        break
                    end
                    local waitSec = 1.5
                    if type(ret) == "table" and type(ret.Message) == "string" then
                        waitSec = tonumber(string.match(ret.Message, "(%d+%.?%d*)")) or 1.5
                    end
                    task.wait(math.clamp(waitSec, 0.8, 3.5))
                end
            end
        end
        if Session.busy == "childcare" then Session.busy = nil end
        return sentOk, sentReason
    end)
    childcareInFlight.daycareSend = false
    if not ok then
        childcareSetCooldown("daycareSend", 20)
        logHist("CHILD", "FAIL send daycare error: " .. tostring(result))
        return false, tostring(result)
    end
    return result, reason
end

childcarePickup = function()
    if childcareInFlight.pickup then return false, "busy" end
    if not root() then return false, "character unavailable" end
    local babies = childcareBabies()
    local inCare = childcareWorldBabies(babies)
    if #inCare == 0 then
        notify("ChildCare", "No babies are currently in Daycare.")
        return false, "none in care"
    end
    local caregiver, caregiverDist = childcareNearestCaregiver()
    if not caregiver or caregiverDist > 15 then
        notify("ChildCare", "Stand near Happy Tots Caregiver, then click Pick Up Daycare Kids (server requires proximity).")
        logHist("CHILD", string.format("FAIL pickup terlalu jauh dist=%.1f", caregiverDist))
        return false, "too far"
    end
    local shop = RS:FindFirstChild("ShopSystem")
    local shopEvent = shop and shop:FindFirstChild("Event")
    if not shopEvent then
        logHist("CHILD", "FAIL ShopSystem.Event missing")
        return false, "ShopSystem.Event missing"
    end
    childcareInFlight.pickup = true
    local before = #inCare
    for _, baby in ipairs(inCare) do
        if baby.id then
            pcall(function() shopEvent:FireServer("Pickup:" .. baby.id, caregiver) end)
            task.wait(0.25)
        end
    end
    local dropped = waitUntil(function()
        return #(childcareWorldBabies(babies)) < before
    end, 4, 0.15)
    childcareInFlight.pickup = false
    if dropped then
        local after = #(childcareWorldBabies(babies))
        childcareCounters.pickedUp = childcareCounters.pickedUp + math.max(1, before - after)
        childcareMarkedInCare = after > 0
        logHist("CHILD", string.format("PASS pickup kids %d->%d", before, after))
        setLast("ChildCare", "Daycare: kids picked up")
        task.delay(0.4, childcareDismissNotes)
        return true, "picked up"
    end
    notify("ChildCare", "Daycare pickup failed — move right next to Happy Tots Caregiver and retry.")
    logHist("CHILD", "FAIL pickup tidak terkonfirmasi")
    return false, "pickup not confirmed"
end

childcareHire = function(triggerTag, isManual)
    if childcareInFlight.hire then return false, "busy" end
    if not isManual and childcareCooldownLeft("hire") > 0 then return false, "cooldown" end
    local key, phase = childcareNannyState()
    if key ~= "" and (phase == "Coming" or phase == "Working") then
        return true, "already active"
    end
    local babies = childcareBabies()
    if #babies == 0 then
        if isManual then notify("ChildCare", "No babies found.") end
        return false, "no babies"
    end
    if lpAttr("OwnsBuildPlot", false) ~= true then
        childcareSetCooldown("hire", 20)
        childcareAlert("nanny_no_plot", "Hire Nanny skipped: claim a home plot first.")
        return false, "no plot"
    end
    local remote, system = childcareRemote("NannySystem")
    if not remote or not system or system:GetAttribute("Launched") ~= true then
        childcareSetCooldown("hire", 15)
        if isManual then notify("ChildCare", "Nanny service is not available yet.") end
        logHist("CHILD", "FAIL NannySystem belum launched / remote missing")
        return false, "nanny not available"
    end
    if childcareAllInCare(babies) or #(childcareWorldBabies(babies)) > 0 then
        childcareSetCooldown("hire", 20)
        childcareAlert("nanny_kids_daycare", "Cannot hire Nanny while kids are in Daycare — pick them up at Happy Tots first.")
        return false, "kids in daycare"
    end
    local name = childcareNannyName()
    local minutes = childcareNannyMinutes()
    local price = childcareNannyPrice(minutes, #babies)
    if not childcareCanAfford(price) then
        childcareSetCooldown("hire", 25)
        childcareAlert("nanny_funds", string.format(
            "Hire Nanny skipped: need $%d above reserve $%d (have $%d).",
            price, tonumber(S.childcareMinBalance) or 0, childcareBalance()))
        return false, "insufficient funds"
    end
    childcareInFlight.hire = true
    local balanceBefore = childcareBalance()
    logHist("CHILD", string.format("intent hire tag=%s nanny=%s min=%d price=$%d bal=%d",
        tostring(triggerTag), name, minutes, price, balanceBefore))
    pcall(function() remote:FireServer("Hire", name, minutes) end)
    local verified = waitUntil(function()
        local k, p = childcareNannyState()
        if k ~= name then return false end
        if p == "Coming" or p == "Working" then return true end
        return (balanceBefore - childcareBalance()) >= price
    end, 4, 0.1)
    childcareInFlight.hire = false
    if verified then
        childcareCounters.hired = childcareCounters.hired + 1
        logHist("CHILD", string.format("PASS hired nanny=%s min=%d bal=%d->%d",
            name, minutes, balanceBefore, childcareBalance()))
        setLast("ChildCare", "Nanny: " .. name .. " hired (" .. minutes .. " min)")
        notify("ChildCare", "Hired Nanny " .. name .. " (" .. minutes .. " min)")
        return true, "hired"
    end
    childcareSetCooldown("hire", 20)
    logHist("CHILD", "FAIL hire tidak terkonfirmasi")
    if isManual then notify("ChildCare", "Hire Nanny did not confirm — check if kids are in Daycare.") end
    return false, "hire not confirmed"
end

childcareExtend = function(isManual)
    if childcareInFlight.extend then return false, "busy" end
    if not isManual and childcareCooldownLeft("extend") > 0 then return false, "cooldown" end
    local key, phase = childcareNannyState()
    if key == "" or phase == "" then
        if isManual then notify("ChildCare", "No active Nanny to extend.") end
        return false, "no nanny"
    end
    if phase ~= "Working" then
        if isManual then notify("ChildCare", "Wait until Nanny arrives (Working) before extending.") end
        return false, "not working yet"
    end
    local babies = childcareBabies()
    local price = childcareNannyPrice(10, math.max(1, #babies))
    if not childcareCanAfford(price) then
        childcareSetCooldown("extend", 25)
        childcareAlert("extend_funds", string.format(
            "Extend Nanny skipped: need $%d above reserve $%d (have $%d).",
            price, tonumber(S.childcareMinBalance) or 0, childcareBalance()))
        return false, "insufficient funds"
    end
    local remote = childcareRemote("NannySystem")
    if not remote then return false, "NannySystem.Remote missing" end
    childcareInFlight.extend = true
    local endsBefore = tonumber(lpAttr("NannyEndsAt", 0)) or 0
    local totalBefore = tonumber(lpAttr("NannyTotal", 0)) or 0
    pcall(function() remote:FireServer("Extend") end)
    local verified = waitUntil(function()
        local endsNow = tonumber(lpAttr("NannyEndsAt", 0)) or 0
        if endsNow - endsBefore > 60 then return true end
        local totalNow = tonumber(lpAttr("NannyTotal", 0)) or 0
        return totalNow > totalBefore
    end, 4, 0.1)
    childcareInFlight.extend = false
    if verified then
        childcareCounters.extended = childcareCounters.extended + 1
        childcareSetCooldown("extend", 15)
        logHist("CHILD", "PASS nanny extended +10 min")
        setLast("ChildCare", "Nanny: extended +10 min")
        return true, "extended"
    end
    childcareSetCooldown("extend", 20)
    logHist("CHILD", "FAIL extend tidak terkonfirmasi")
    return false, "extend not confirmed"
end

childcareDismiss = function(isManual)
    if childcareInFlight.dismiss then return false, "busy" end
    if not isManual and childcareCooldownLeft("dismiss") > 0 then return false, "cooldown" end
    local key, phase = childcareNannyState()
    if key == "" then
        if isManual then notify("ChildCare", "No active Working Nanny to dismiss.") end
        return false, "no nanny"
    end
    if phase ~= "Working" then
        if isManual then notify("ChildCare", "Wait until Nanny arrives (Working) before dismissing.") end
        return false, "not working yet"
    end
    local remote = childcareRemote("NannySystem")
    if not remote then return false, "NannySystem.Remote missing" end
    childcareInFlight.dismiss = true
    pcall(function() remote:FireServer("Dismiss") end)
    local verified = waitUntil(function()
        local k, p = childcareNannyState()
        return k == "" or p == "Leaving" or p == ""
    end, 4, 0.1)
    childcareInFlight.dismiss = false
    if verified then
        childcareCounters.dismissed = childcareCounters.dismissed + 1
        childcareSetCooldown("dismiss", 10)
        logHist("CHILD", "PASS dismissed Nanny " .. key)
        setLast("ChildCare", "Nanny: dismissed")
        return true, "dismissed"
    end
    childcareSetCooldown("dismiss", 15)
    logHist("CHILD", "FAIL dismiss tidak terkonfirmasi")
    return false, "dismiss not confirmed"
end

Session.childcareActions = {
    sendNow = function() return childcareSendNow("ManualButton", true) end,
    pickup = function() return childcarePickup() end,
    hireNow = function() return childcareHire("ManualButton", true) end,
    extendNow = function() return childcareExtend(true) end,
    dismissNow = function() return childcareDismiss(true) end,
}

local function childcareSummaryLine()
    local babies = childcareBabies()
    local mode
    if S.autoSendDaycare then
        mode = "Auto Daycare: " .. tostring(S.childcareDaycareTrigger)
    elseif S.autoHireNanny then
        mode = "Auto Nanny: " .. tostring(S.childcareTrigger)
    elseif S.childcareFallbackNanny and childcareOfferAction() == "send" then
        mode = "Daycare Shift + Nanny Fallback"
    elseif childcareOfferAction() ~= "off" then
        mode = "Daycare (Shift)"
    else
        mode = "Manual / Off"
    end
    local key, phase, remaining = childcareNannyState()
    local nannyText = "None"
    if key ~= "" then
        nannyText = string.format("%s [%s %dm%02ds]", key, phase,
            math.floor(remaining / 60), math.floor(remaining % 60))
    end
    local inCare = childcareWorldBabies(babies)
    local daycareText = tostring(#inCare)
    if #inCare == 0 and childcareAllInCare(babies) then
        daycareText = tostring(#babies) .. " (Daycare)"
    end
    local kidParts = {}
    for _, baby in ipairs(babies) do
        kidParts[#kidParts + 1] = string.format("%s (%s %d%%)",
            tostring(baby.name), tostring(baby.minNeedName or "Need"), baby.minNeed)
    end
    return string.format("%s | Nanny: %s | Daycare: %s Kids: %s",
        mode, nannyText, daycareText,
        #kidParts > 0 and table.concat(kidParts, ", ") or "None")
end

-- ---------- Event handler ----------
local function childcareOnOffer(data)
    if not Session.alive then return end
    if childcareOfferWaiter then
        childcareOfferData = data
        childcareOfferAt = childcareNow()
        return
    end
    if childcareInFlight.daycareSend then return end
    task.spawn(function()
        local babies = childcareBabies()
        local key, phase = childcareNannyState()
        local nannyActive = key ~= "" and (phase == "Coming" or phase == "Working")
        local daycareActive = childcareDaycareTriggerActive(babies)
        local nannyTrigger = childcareNannyTriggerActive(babies)
        if (daycareActive or childcareOfferAction() == "send") and not nannyActive then
            childcareAcceptOffer(data, "offer")
        elseif childcareOfferAction() == "decline" or nannyActive or nannyTrigger then
            childcareDeclineOffer("offer")
            if nannyTrigger and not nannyActive then
                childcareHire("OfferDeclined", false)
            end
        end
        -- selain itu Offer dibiarkan untuk pemain
    end)
end

local childcareEventsConnected = {}
local function childcareConnectEvents()
    local daycareRemote = childcareRemote("DaycareSystem")
    if daycareRemote and not childcareEventsConnected.daycare then
        childcareEventsConnected.daycare = true
        daycareRemote.OnClientEvent:Connect(function(action, data)
            if not Session.alive then return end
            if action == "Offer" then
                childcareOnOffer(data)
            elseif action == "Note" then
                childcareDismissNotes()
            end
        end)
    end
    local nannyRemote = childcareRemote("NannySystem")
    if nannyRemote and not childcareEventsConnected.nanny then
        childcareEventsConnected.nanny = true
        nannyRemote.OnClientEvent:Connect(function(action, message)
            if not Session.alive then return end
            if action == "Note" then
                childcareDismissNotes()
            elseif action == "Refused" then
                childcareSetCooldown("hire", 20)
                local text = tostring(message or "")
                if string.find(string.lower(text), "daycare", 1, true) then
                    childcareMarkedInCare = true
                end
                childcareAlert("nanny_refused", "Nanny refused: " .. text, true)
            elseif action == "Warn" then
                if S.childcareAutoExtend and childcareNannyTriggerActive(childcareBabies()) then
                    task.spawn(function() childcareExtend(false) end)
                end
            end
        end)
    end
    if childcareEventsConnected.jobShift then return end
    childcareEventsConnected.jobShift = true
    LP:GetAttributeChangedSignal("JobShift"):Connect(function()
        if not Session.alive then return end
        local shift = jobShift()
        if type(shift) ~= "string" or shift == "" then return end
        local babies = childcareBabies()
        local daycarePath = childcareDaycareTriggerActive(babies)
            or childcareOfferAction() == "send"
        if not daycarePath and childcareNannyTriggerActive(babies) then
            task.spawn(function() childcareHire("BeforeShift", false) end)
        end
    end)
end

-- ---------- Polling loop ----------
local function childcareTick()
    local babies = childcareBabies()
    if #babies == 0 then return end
    local daycareActive, daycareReason = childcareDaycareTriggerActive(babies)
    if daycareActive and not childcareAllInCare(babies) then
        local shift = jobShift()
        if type(shift) ~= "string" or shift == "" then
            task.spawn(function() childcareSendNow("Auto:" .. tostring(daycareReason), false) end)
        end
        return -- cabang nanny tidak dievaluasi tick ini
    end
    local nannyActive, nannyReason = childcareNannyTriggerActive(babies)
    if nannyActive then
        local key, phase, remaining = childcareNannyState()
        if key == "" or phase == "" then
            task.spawn(function() childcareHire("Auto:" .. tostring(nannyReason), false) end)
        elseif phase == "Working" and S.childcareAutoExtend and remaining > 0 and remaining <= 120 then
            task.spawn(function() childcareExtend(false) end)
        end
        return
    end
    if S.childcareAutoDismissFull and S.autoHireNanny then
        local triggerText = string.lower(tostring(S.childcareTrigger or ""))
        if string.find(triggerText, "need", 1, true) or string.find(triggerText, "low", 1, true) then
            local key, phase = childcareNannyState()
            if key ~= "" and phase == "Working" then
                local allFull = true
                for _, baby in ipairs(babies) do
                    if baby.minNeed < 85 then allFull = false break end
                end
                if allFull then
                    task.spawn(function() childcareDismiss(false) end)
                end
            end
        end
    end
end

task.spawn(function()
    childcareConnectEvents()
    local tickCount = 0
    while Session.alive do
        task.wait(1)
        if not Session.alive then break end
        tickCount = tickCount + 1
        if not (childcareEventsConnected.daycare and childcareEventsConnected.nanny) then
            pcall(childcareConnectEvents)
        end
        local ok, err = pcall(childcareTick)
        if not ok then
            logHist("CHILD", "FAIL tick error: " .. tostring(err))
        end
        if tickCount % 3 == 0 then
            setLast("ChildCare", childcareSummaryLine())
        end
    end
end)

registerFeature("autoSendDaycare", {
    label = "Auto Send to Daycare",
    tab = "ChildCare",
    priority = 40,
    exclusive = false,
    runCycle = function() return true end, -- kerja via polling loop childcare
    onEnable = function()
        childcareSetCooldown("daycareSend", 0)
        if S.autoHireNanny then
            S.autoHireNanny = false
            syncToggle("autoHireNanny", false)
            enableFeature("autoHireNanny", false, true)
            logHist("CHILD", "Auto Hire Nanny dimatikan (eksklusif dengan Auto Daycare)")
        end
        local babies = childcareBabies()
        local met, reason = childcareDaycareTriggerActive(babies)
        if met and not childcareAllInCare(babies) then
            local shift = jobShift()
            if type(shift) ~= "string" or shift == "" then
                task.spawn(function() childcareSendNow("ToggleOn:" .. tostring(reason), false) end)
            end
        end
    end,
    stop = function(reason)
        logHist("CHILD", "Auto Send to Daycare OFF " .. tostring(reason or ""))
    end,
})

registerFeature("autoHireNanny", {
    label = "Auto Hire Nanny",
    tab = "ChildCare",
    priority = 41,
    exclusive = false,
    runCycle = function() return true end, -- kerja via polling loop childcare
    onEnable = function()
        childcareSetCooldown("hire", 0)
        if S.autoSendDaycare then
            S.autoSendDaycare = false
            syncToggle("autoSendDaycare", false)
            enableFeature("autoSendDaycare", false, true)
            logHist("CHILD", "Auto Send to Daycare dimatikan (eksklusif dengan Auto Nanny)")
        end
        local babies = childcareBabies()
        local met, reason = childcareNannyTriggerActive(babies)
        if met then
            local key, phase = childcareNannyState()
            if key == "" or phase == "" then
                task.spawn(function() childcareHire("ToggleOn:" .. tostring(reason), false) end)
            end
        end
    end,
    stop = function(reason)
        logHist("CHILD", "Auto Hire Nanny OFF " .. tostring(reason or ""))
    end,
})


-- ============================================================
-- ESP
-- ============================================================

local espEnabled = { friends = false, npcs = false, players = false, babies = false }
local espColors = {
    friends = Color3.fromRGB(255, 215, 0),
    players = Color3.fromRGB(90, 255, 130),
    babies = Color3.fromRGB(255, 140, 210),
    npcs = Color3.fromRGB(0, 220, 255),
}
local espPriority = { friends = 30, players = 20, babies = 15, npcs = 10 }
local espGui = nil
local espPool = {}
local espTargets = {}
local espRigCache = {}
local espRenderConn = nil
local espLastRefresh = 0
local espLastDraw = 0
local espFriendsRaw = nil
local espFriendsSet = {}

local function espAnyEnabled()
    return espEnabled.friends or espEnabled.npcs or espEnabled.players or espEnabled.babies
end

local function espEnsureGui()
    if espGui and espGui.Parent then
        espGui.Enabled = true
        return espGui
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "L2Roburbia_ESP"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = false
    gui.DisplayOrder = 2147483640
    local parented = false
    local coreGui = game:GetService("CoreGui")
    parented = pcall(function() gui.Parent = coreGui end)
    if not parented or not gui.Parent then
        if type(Env.gethui) == "function" then
            pcall(function() gui.Parent = Env.gethui() end)
        end
    end
    if not gui.Parent then
        local playerGui = LP:FindFirstChildOfClass("PlayerGui")
        if playerGui then gui.Parent = playerGui end
    end
    espGui = gui
    return gui
end

local function espNewPoolEntry()
    local gui = espEnsureGui()
    local entry = { lines = {} }
    for i = 1, 14 do
        local line = Instance.new("Frame")
        line.Name = "Bone"
        line.AnchorPoint = Vector2.new(0.5, 0.5)
        line.BorderSizePixel = 0
        line.ZIndex = 5
        line.Visible = false
        line.Parent = gui
        entry.lines[i] = line
    end
    local dot = Instance.new("Frame")
    dot.Name = "HeadDot"
    dot.AnchorPoint = Vector2.new(0.5, 0.5)
    dot.Size = UDim2.new(0, 6, 0, 6)
    dot.BorderSizePixel = 0
    dot.ZIndex = 6
    dot.Visible = false
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = dot
    dot.Parent = gui
    entry.dot = dot
    local label = Instance.new("TextLabel")
    label.Name = "Label"
    label.Size = UDim2.new(0, 280, 0, 18)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 13
    label.TextStrokeColor3 = Color3.new(0, 0, 0)
    label.TextStrokeTransparency = 0.35
    label.TextXAlignment = Enum.TextXAlignment.Center
    label.ZIndex = 7
    label.Visible = false
    label.Parent = gui
    entry.label = label
    entry.lastText = nil
    entry.lastColor = nil
    return entry
end

local function espHideEntry(entry)
    for _, line in ipairs(entry.lines) do line.Visible = false end
    if entry.dot then entry.dot.Visible = false end
    if entry.label then entry.label.Visible = false end
end

local function espCleanup()
    if espRenderConn then
        pcall(function() espRenderConn:Disconnect() end)
        espRenderConn = nil
    end
    for _, entry in ipairs(espPool) do
        for _, line in ipairs(entry.lines) do pcall(function() line:Destroy() end) end
        if entry.dot then pcall(function() entry.dot:Destroy() end) end
        if entry.label then pcall(function() entry.label:Destroy() end) end
    end
    espPool = {}
    espTargets = {}
    espRigCache = {}
    if espGui then
        pcall(function() espGui:Destroy() end)
        espGui = nil
    end
end

local function espFindPart(model, name)
    local direct = model:FindFirstChild(name)
    if direct and direct:IsA("BasePart") then return direct end
    local recursive = model:FindFirstChild(name, true)
    if recursive and recursive:IsA("BasePart") then return recursive end
    return nil
end

-- Rig: daftar segmen {partA, partB} atau fallback {rootPart, height}.
local function espGetRig(model, isBaby)
    local cached = espRigCache[model]
    if cached and os.clock() - cached.at < 4
        and cached.rootPart and cached.rootPart.Parent then
        return cached
    end
    local parts = {}
    local function part(name)
        if parts[name] == nil then
            parts[name] = espFindPart(model, name) or false
        end
        return parts[name] or nil
    end
    local segments = {}
    local function seg(a, b)
        local pa, pb = part(a), part(b)
        if pa and pb then segments[#segments + 1] = { pa, pb } end
    end
    if part("UpperTorso") and part("LowerTorso") then
        seg("Head", "UpperTorso")
        seg("UpperTorso", "LowerTorso")
        for _, side in ipairs({ "Left", "Right" }) do
            seg("UpperTorso", side .. "UpperArm")
            seg(side .. "UpperArm", side .. "LowerArm")
            seg(side .. "LowerArm", side .. "Hand")
            seg("LowerTorso", side .. "UpperLeg")
            seg(side .. "UpperLeg", side .. "LowerLeg")
            seg(side .. "LowerLeg", side .. "Foot")
        end
    elseif part("Torso") then
        seg("Head", "Torso")
        seg("Torso", "Left Arm")
        seg("Torso", "Right Arm")
        seg("Torso", "Left Leg")
        seg("Torso", "Right Leg")
    end
    local rootPart = part("HumanoidRootPart") or part("UpperTorso")
        or part("Torso") or part("Head") or part("RootPart")
    if not rootPart then
        if model.PrimaryPart then
            rootPart = model.PrimaryPart
        else
            for _, desc in ipairs(model:GetDescendants()) do
                if desc:IsA("BasePart") then rootPart = desc break end
            end
        end
    end
    local height = isBaby and 2.4 or 3.2
    local okSize, size = pcall(function() return model:GetExtentsSize() end)
    if okSize and size then height = math.max(size.Y, height) end
    local rig = {
        at = os.clock(),
        segments = segments,
        rootPart = rootPart,
        headPart = part("Head"),
        height = height,
    }
    espRigCache[model] = rig
    return rig
end

local function espFriends()
    local raw = lpAttr("ResidentFriends", nil)
    if raw == espFriendsRaw then return espFriendsSet end
    espFriendsRaw = raw
    espFriendsSet = {}
    if type(raw) == "string" and raw ~= "" then
        local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
        if ok and type(decoded) == "table" then
            for k, v in pairs(decoded) do
                if type(k) == "string" then espFriendsSet[string.lower(k)] = true end
                if type(v) == "string" then espFriendsSet[string.lower(v)] = true end
            end
        end
    end
    return espFriendsSet
end

local function espIsFriend(candidates)
    local set = espFriends()
    for _, name in ipairs(candidates) do
        if type(name) == "string" and name ~= "" then
            if set[string.lower(name)] then return true end
            local stripped = string.gsub(name, "^Resident_", "")
            if set[string.lower(stripped)] then return true end
        end
    end
    return false
end

local function espRefreshTargets()
    local byModel = {}
    local function addTarget(model, kind, label, isBaby)
        if not model or not model:IsA("Model") then return end
        if not model:IsDescendantOf(Workspace) then return end
        local existing = byModel[model]
        if existing and espPriority[existing.kind] >= espPriority[kind] then return end
        byModel[model] = { model = model, kind = kind, label = label, isBaby = isBaby or false }
    end

    if espEnabled.friends or espEnabled.npcs then
        local seen = {}
        for _, tag in ipairs({ "LifeNPC", "RoburbiaResident" }) do
            local ok, tagged = pcall(function() return CollectionService:GetTagged(tag) end)
            if ok and type(tagged) == "table" then
                for _, inst in ipairs(tagged) do
                    if not seen[inst] then
                        seen[inst] = true
                        local model = inst
                        if not model:IsA("Model") then
                            model = inst:FindFirstAncestorOfClass("Model")
                        end
                        if model then
                            local displayName = inst:GetAttribute("DisplayName")
                                or inst:GetAttribute("NpcName")
                                or model:GetAttribute("DisplayName")
                                or model:GetAttribute("NpcName")
                            local name = displayName or model.Name
                            local friend = espIsFriend({
                                displayName, inst:GetAttribute("NpcName"),
                                model:GetAttribute("NpcName"), inst.Name, model.Name,
                            })
                            if friend and espEnabled.friends then
                                addTarget(model, "friends", "★ " .. tostring(name), false)
                            elseif espEnabled.npcs then
                                addTarget(model, "npcs", tostring(name), false)
                            end
                        end
                    end
                end
            end
        end
    end

    if espEnabled.players then
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LP and player.Character then
                local label = player.Name
                if player.DisplayName and player.DisplayName ~= player.Name then
                    label = player.DisplayName .. " (@" .. player.Name .. ")"
                end
                addTarget(player.Character, "players", label, false)
            end
        end
    end

    if espEnabled.babies then
        local seenBaby = {}
        for _, folderName in ipairs({ "BabyWorld", "BabyVisuals" }) do
            local folder = Workspace:FindFirstChild(folderName)
            if folder then
                for _, model in ipairs(folder:GetChildren()) do
                    if model:IsA("Model") then
                        local babyId = model:GetAttribute("BabyId") or model.Name
                        if not seenBaby[babyId] then
                            local hasPart = model:FindFirstChild("RootPart")
                                or model.PrimaryPart
                                or model:FindFirstChildWhichIsA("BasePart", true)
                            if hasPart then
                                seenBaby[babyId] = true
                                local name = model:GetAttribute("BabyName")
                                    or model:GetAttribute("DisplayName") or model.Name
                                addTarget(model, "babies", "Baby " .. tostring(name), true)
                            end
                        end
                    end
                end
            end
        end
    end

    espTargets = {}
    for _, target in pairs(byModel) do
        espTargets[#espTargets + 1] = target
    end
    -- Bersihkan cache rig model yang sudah tidak jadi target.
    for model in pairs(espRigCache) do
        if not byModel[model] or not model.Parent then
            espRigCache[model] = nil
        end
    end
end

local function espFallbackSegments(rig)
    local rootPart = rig.rootPart
    if not rootPart then return {} end
    local cf = rootPart.CFrame
    local center = cf.Position
    local right = cf.RightVector
    local h = rig.height
    local function point(x, y)
        return center + right * x + Vector3.new(0, y, 0)
    end
    local head = point(0, h * 0.5)
    local chest = point(0, h * 0.28)
    local hip = point(0, -h * 0.05)
    local shoulderL = point(-h * 0.20, h * 0.24)
    local shoulderR = point(h * 0.20, h * 0.24)
    local handL = point(-h * 0.24, h * 0.24 - h * 0.35)
    local handR = point(h * 0.24, h * 0.24 - h * 0.35)
    local footL = point(-h * 0.15, -h * 0.5)
    local footR = point(h * 0.15, -h * 0.5)
    return {
        { head, chest }, { chest, hip },
        { chest, shoulderL }, { shoulderL, handL },
        { chest, shoulderR }, { shoulderR, handR },
        { hip, footL }, { hip, footR },
    }
end

local function espDraw()
    if not Session.alive or not espAnyEnabled() then
        espCleanup()
        return
    end
    local now = os.clock()
    local isTouch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
    if isTouch and now - espLastDraw < 1 / 30 then return end
    espLastDraw = now
    if now - espLastRefresh >= 0.5 then
        espLastRefresh = now
        local ok, err = pcall(espRefreshTargets)
        if not ok then
            logHist("ESP", "FAIL refresh error: " .. tostring(err))
            return
        end
    end
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local gui = espEnsureGui()
    if gui.DisplayOrder ~= 2147483640 then gui.DisplayOrder = 2147483640 end
    local viewport = camera.ViewportSize
    local guiOffset = gui.AbsolutePosition
    local poolIndex = 0

    for _, target in ipairs(espTargets) do
        local model = target.model
        if model and model.Parent then
            local rig = espGetRig(model, target.isBaby)
            if rig.rootPart and rig.rootPart.Parent then
                local rootScreen, _ = camera:WorldToViewportPoint(rig.rootPart.Position)
                local inRange = rootScreen.Z > -6
                    and rootScreen.X >= -260 and rootScreen.X <= viewport.X + 260
                    and rootScreen.Y >= -260 and rootScreen.Y <= viewport.Y + 260
                if inRange then
                    -- Kumpulkan segmen dunia -> layar.
                    local screenSegments = {}
                    if #rig.segments > 0 then
                        for _, seg in ipairs(rig.segments) do
                            if seg[1].Parent and seg[2].Parent then
                                screenSegments[#screenSegments + 1] = { seg[1].Position, seg[2].Position }
                            end
                        end
                    else
                        screenSegments = espFallbackSegments(rig)
                    end
                    local drawn = {}
                    for _, seg in ipairs(screenSegments) do
                        local a = camera:WorldToViewportPoint(seg[1])
                        local b = camera:WorldToViewportPoint(seg[2])
                        if a.Z > 0 and b.Z > 0 then
                            local dx, dy = b.X - a.X, b.Y - a.Y
                            local length = math.sqrt(dx * dx + dy * dy)
                            local minX = math.min(a.X, b.X)
                            local maxX = math.max(a.X, b.X)
                            local minY = math.min(a.Y, b.Y)
                            local maxY = math.max(a.Y, b.Y)
                            if length >= 1 and maxX >= 0 and minX <= viewport.X
                                and maxY >= 0 and minY <= viewport.Y then
                                drawn[#drawn + 1] = {
                                    x = (a.X + b.X) / 2 - guiOffset.X,
                                    y = (a.Y + b.Y) / 2 - guiOffset.Y,
                                    length = length,
                                    rotation = math.deg(math.atan2(dy, dx)),
                                }
                            end
                        end
                    end
                    if #drawn > 0 then
                        poolIndex = poolIndex + 1
                        local entry = espPool[poolIndex]
                        if not entry then
                            entry = espNewPoolEntry()
                            espPool[poolIndex] = entry
                        end
                        local color = espColors[target.kind]
                        for i, line in ipairs(entry.lines) do
                            local seg = drawn[i]
                            if seg then
                                line.Position = UDim2.new(0, seg.x, 0, seg.y)
                                line.Size = UDim2.new(0, seg.length, 0, 2)
                                line.Rotation = seg.rotation
                                line.BackgroundColor3 = color
                                line.Visible = true
                            else
                                line.Visible = false
                            end
                        end
                        local headPos
                        if rig.headPart and rig.headPart.Parent then
                            headPos = rig.headPart.Position
                        else
                            headPos = rig.rootPart.Position + Vector3.new(0, rig.height / 2, 0)
                        end
                        local headScreen = camera:WorldToViewportPoint(headPos)
                        local headX = headScreen.X - guiOffset.X
                        local headY = headScreen.Y - guiOffset.Y
                        entry.dot.Position = UDim2.new(0, headX, 0, headY)
                        entry.dot.BackgroundColor3 = color
                        entry.dot.Visible = headScreen.Z > 0
                        local distance = math.floor((camera.CFrame.Position - rig.rootPart.Position).Magnitude + 0.5)
                        local text = target.label .. "  •  " .. tostring(distance) .. " studs"
                        if entry.lastText ~= text then
                            entry.label.Text = text
                            entry.lastText = text
                        end
                        if entry.lastColor ~= color then
                            entry.label.TextColor3 = color
                            entry.lastColor = color
                        end
                        local labelX = math.clamp(headX - 140, -140, math.max(-140, viewport.X - 140))
                        local labelY = math.clamp(headY - 22, 0, math.max(0, viewport.Y - 18))
                        entry.label.Position = UDim2.new(0, labelX, 0, labelY)
                        entry.label.Visible = headScreen.Z > 0
                    end
                end
            end
        end
    end
    for i = poolIndex + 1, #espPool do
        espHideEntry(espPool[i])
    end
end

Session.espSetEnabled = function(category, value)
    if espEnabled[category] == nil then return end
    espEnabled[category] = value == true
    logHist("ESP", category .. " " .. (espEnabled[category] and "ON" or "OFF"))
    setLast("ESP", string.format("Friends %s | NPCs %s | Players %s | Babies %s",
        espEnabled.friends and "ON" or "OFF", espEnabled.npcs and "ON" or "OFF",
        espEnabled.players and "ON" or "OFF", espEnabled.babies and "ON" or "OFF"))
    if espAnyEnabled() and Session.alive then
        espEnsureGui()
        espLastRefresh = 0
        if not espRenderConn then
            espRenderConn = RunService.RenderStepped:Connect(function()
                local ok, err = pcall(espDraw)
                if not ok then
                    logHist("ESP", "FAIL draw error: " .. tostring(err))
                    espCleanup()
                end
            end)
        end
    else
        espCleanup()
    end
end

-- Terapkan state awal dari config (bila autoload menyalakan ESP).
if S.espFriends or S.espNpcs or S.espPlayers or S.espBabies then
    espEnabled.friends = S.espFriends == true
    espEnabled.npcs = S.espNpcs == true
    espEnabled.players = S.espPlayers == true
    espEnabled.babies = S.espBabies == true
    Session.espSetEnabled("friends", espEnabled.friends)
end


-- ============================================================
-- WEBHOOK
-- URL dibaca dari file executor "L2Roburbia_Webhook.txt".
-- Aktif hanya bila S.webhookEnabled dan URL tidak kosong.
-- ============================================================

local WEBHOOK_URL_FILE = "L2Roburbia_Webhook.txt"
local webhookQueue = {}
local webhookProcessing = false
local webhookLastSentAt = {}
local webhookStartBalance = nil
local webhookStartedAt = os.clock()
local webhookMilestone = 0
local webhookWarnedNoUrl = false
local webhookSkillBaseline = {}
local webhookWasFainted = false
local webhookWasFrozen = false

local WEBHOOK_TOGGLE_LABELS = {
    autoDelivery = "Auto Delivery",
    autoFish = "Auto Fish",
    autoCook = "Auto Cook",
    autoFlorist = "Auto Florist",
    autoToymaker = "Auto Toymaker",
    autoMarket = "Auto Market",
    marketInstantClean = "Instant Clean",
    autoPaint = "Auto Paint",
    autoSkills = "Auto Skill Up",
    autoRecover = "Auto Recover",
    autoAntiFaint = "Anti-Faint",
    autoSelfCare = "Take Care of Myself",
    autoSendDaycare = "Auto Send to Daycare",
    autoHireNanny = "Auto Hire Nanny",
}
local WEBHOOK_SKILLS = { "Cooking", "Charisma", "Fitness", "Logic", "Music", "Painting" }
local WEBHOOK_NEEDS = {
    { "Hunger", "H" }, { "Energy", "E" }, { "Hygiene", "Hy" },
    { "Bladder", "B" }, { "Fun", "Fu" }, { "Comfort", "Co" },
}

local function webhookFormatNumber(value)
    local number = math.floor(tonumber(value) or 0)
    local sign = number < 0 and "-" or ""
    local text = tostring(math.abs(number))
    local formatted = string.gsub(text, "(%d)(%d%d%d)$", "%1,%2")
    while formatted ~= text do
        text = formatted
        formatted = string.gsub(text, "(%d)(%d%d%d)$", "%1,%2")
    end
    return sign .. formatted
end

local function webhookReadUrl()
    if type(readfile) ~= "function" then return nil end
    if type(isfile) == "function" then
        local ok, exists = pcall(isfile, WEBHOOK_URL_FILE)
        if not ok or not exists then return nil end
    end
    local ok, content = pcall(readfile, WEBHOOK_URL_FILE)
    if not ok or type(content) ~= "string" then return nil end
    local url = string.match(content, "^%s*(%S+)%s*$")
        or string.match(content, "(https?://%S+)")
    if not url or url == "" then return nil end
    return url
end

local function webhookRequestFn()
    if type(Env.syn) == "table" and type(Env.syn.request) == "function" then
        return Env.syn.request
    end
    if type(Env.http_request) == "function" then return Env.http_request end
    if type(Env.request) == "function" then return Env.request end
    local ok, fn = pcall(function() return rawget(_G, "http_request") end)
    if ok and type(fn) == "function" then return fn end
    local ok2, fn2 = pcall(function() return rawget(_G, "request") end)
    if ok2 and type(fn2) == "function" then return fn2 end
    return nil
end

local function webhookSnapshotFields()
    local fields = {}
    local currentBalance = math.floor(tonumber(balance()) or 0)
    if webhookStartBalance == nil then webhookStartBalance = currentBalance end
    local profit = currentBalance - webhookStartBalance
    local elapsedHours = math.max((os.clock() - webhookStartedAt) / 3600, 1 / 60)
    local perHour = math.floor(profit / elapsedHours)
    fields[#fields + 1] = {
        name = "Balance",
        value = string.format("$%s (+$%s | $%s/hr)",
            webhookFormatNumber(currentBalance),
            webhookFormatNumber(profit),
            webhookFormatNumber(perHour)),
        inline = true,
    }
    local shift = jobShift()
    if type(shift) ~= "string" or shift == "" then shift = "None" end
    fields[#fields + 1] = {
        name = "Active Job / Shift",
        value = string.format("%s ($%s)", shift,
            webhookFormatNumber(tonumber(jobEarnings()) or 0)),
        inline = true,
    }
    fields[#fields + 1] = {
        name = "Stage",
        value = string.sub(tostring(Session.stage or "Idle"), 1, 120),
        inline = true,
    }
    local needParts = {}
    for _, need in ipairs(WEBHOOK_NEEDS) do
        local pct = needPct(need[1])
        if type(pct) ~= "number" then pct = 100 end
        needParts[#needParts + 1] = string.format("%s: %d%%", need[2], math.floor(pct + 0.5))
    end
    fields[#fields + 1] = {
        name = "Needs (%)",
        value = table.concat(needParts, " | "),
        inline = false,
    }
    local skillParts = {}
    for _, skill in ipairs(WEBHOOK_SKILLS) do
        skillParts[#skillParts + 1] = string.format("%s Lv.%s",
            skill, tostring(skillLevel(skill) or 1))
    end
    fields[#fields + 1] = {
        name = "Skills",
        value = string.sub(table.concat(skillParts, " | "), 1, 1000),
        inline = false,
    }
    local okSummary, summary = pcall(childcareSummaryLine)
    if okSummary and type(summary) == "string" and summary ~= "" then
        fields[#fields + 1] = {
            name = "Childcare",
            value = string.sub(summary, 1, 1000),
            inline = false,
        }
    end
    return fields
end

local function webhookNormalizeFields(fields)
    local result = {}
    if type(fields) ~= "table" then return result end
    for _, field in ipairs(fields) do
        if type(field) == "table" then
            local name = field.name or field.Name
            local value = field.value or field.Value
            if name ~= nil and value ~= nil then
                result[#result + 1] = {
                    name = string.sub(tostring(name), 1, 256),
                    value = string.sub(tostring(value), 1, 1024),
                    inline = field.inline == true or field.Inline == true,
                }
            end
        end
    end
    return result
end

local function webhookSendNow(item)
    local requestFn = webhookRequestFn()
    if not requestFn then
        logHist("WEBHOOK", "FAIL tidak ada fungsi request executor (syn.request/http_request/request)")
        return false
    end
    local fields = webhookNormalizeFields(item.fields)
    for _, field in ipairs(webhookSnapshotFields()) do
        if #fields < 25 then fields[#fields + 1] = field end
    end
    local payload = {
        username = "L2 Roburbia",
        embeds = { {
            title = string.sub(tostring(item.title or "L2 Roburbia"), 1, 256),
            description = string.sub(tostring(item.description or ""), 1, 4096),
            color = tonumber(item.color) or 0x3B82F6,
            fields = fields,
            footer = { text = "Roburbia" },
            timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        } },
    }
    local encodeOk, body = pcall(function() return HttpService:JSONEncode(payload) end)
    if not encodeOk then
        logHist("WEBHOOK", "FAIL JSONEncode: " .. tostring(body))
        return false
    end
    for attempt = 1, 2 do
        local ok, response = pcall(requestFn, {
            Url = item.url,
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = body,
        })
        if not ok then
            logHist("WEBHOOK", "FAIL request error: " .. tostring(response))
            return false
        end
        local status = type(response) == "table"
            and (response.StatusCode or response.Status or response.statusCode) or nil
        if status == nil or (status >= 200 and status < 300) then
            logHist("WEBHOOK", "PASS terkirim event=" .. tostring(item.event)
                .. " title=" .. tostring(item.title))
            return true
        end
        if status == 429 and attempt == 1 then
            local retryAfter = 2
            local responseBody = type(response) == "table" and response.Body or nil
            if type(responseBody) == "string" then
                local decodeOk, decoded = pcall(function()
                    return HttpService:JSONDecode(responseBody)
                end)
                if decodeOk and type(decoded) == "table"
                    and type(decoded.retry_after) == "number" then
                    retryAfter = math.clamp(decoded.retry_after, 0.5, 30)
                end
            end
            logHist("WEBHOOK", "WARN rate limit 429, retry setelah " .. tostring(retryAfter) .. " dtk")
            task.wait(retryAfter)
        else
            logHist("WEBHOOK", "FAIL HTTP " .. tostring(status) .. " event=" .. tostring(item.event))
            return false
        end
    end
    return false
end

local function webhookProcessQueue()
    if webhookProcessing then return end
    webhookProcessing = true
    task.spawn(function()
        while Session.alive and #webhookQueue > 0 do
            local item = table.remove(webhookQueue, 1)
            local ok, err = pcall(webhookSendNow, item)
            if not ok then
                logHist("WEBHOOK", "FAIL kirim error: " .. tostring(err))
            end
            if #webhookQueue > 0 then task.wait(1) end
        end
        webhookProcessing = false
    end)
end

local function webhookEnqueue(event, title, description, fields, color, dedupeKey, cooldown, force)
    if not Session.alive then return false end
    if not force and not S.webhookEnabled then return false end
    local url = webhookReadUrl()
    if not url then
        if not webhookWarnedNoUrl then
            webhookWarnedNoUrl = true
            logHist("WEBHOOK", "WARN URL kosong, isi file " .. WEBHOOK_URL_FILE .. " di folder executor")
        end
        return false
    end
    webhookWarnedNoUrl = false
    local urgent = event == "selfCareAlert"
        and (string.find(tostring(title), "Fainted", 1, true) ~= nil
            or string.find(tostring(title), "Frozen", 1, true) ~= nil)
    local key = dedupeKey or event or title
    local cooldownSec = tonumber(cooldown) or 0
    if not force and not urgent and cooldownSec > 0 and key then
        local last = webhookLastSentAt[key] or 0
        if os.clock() - last < cooldownSec then
            return false
        end
    end
    if key then webhookLastSentAt[key] = os.clock() end
    local item = {
        event = event, title = title, description = description,
        fields = fields, color = color, url = url,
    }
    if urgent then
        table.insert(webhookQueue, 1, item)
    else
        webhookQueue[#webhookQueue + 1] = item
    end
    webhookProcessQueue()
    return true
end

-- Assign ke local core (JANGAN pakai local lagi).
WebhookEmit = function(event, title, description, fields, color, dedupeKey, cooldown)
    return webhookEnqueue(event, title, description, fields, color, dedupeKey, cooldown, false)
end

WebhookToggle = function(key, label, isOn, reason)
    local knownLabel = WEBHOOK_TOGGLE_LABELS[key]
    if not knownLabel then return false end
    local displayLabel = label or knownLabel
    local title = displayLabel .. (isOn and " ON" or " OFF")
    local description = reason and tostring(reason) or ""
    return webhookEnqueue(key, title, description, nil,
        isOn and 0x22C55E or 0x6B7280,
        tostring(key) .. ":toggle:" .. tostring(isOn == true), 3, false)
end

Session.webhookTest = function()
    local url = webhookReadUrl()
    if not url then
        notify("Webhook", "URL belum diisi. Buat file " .. WEBHOOK_URL_FILE .. " di folder executor.")
        logHist("WEBHOOK", "FAIL test: URL kosong di " .. WEBHOOK_URL_FILE)
        setLast("Settings", "Webhook: URL belum diisi")
        return false
    end
    local queued = webhookEnqueue("webhookTest", "Webhook Test",
        "Test dari L2 Roburbia. Kalau pesan ini masuk, webhook berfungsi.",
        nil, 0x3B82F6, nil, 0, true)
    if queued then
        notify("Webhook", "Test terkirim, cek Discord kamu")
        setLast("Settings", "Webhook: test terkirim")
    end
    return queued
end

-- ---------- Listener internal ----------
for _, skill in ipairs(WEBHOOK_SKILLS) do
    webhookSkillBaseline[skill] = tonumber(skillLevel(skill)) or 1
    LP:GetAttributeChangedSignal("SkillLevel_" .. skill):Connect(function()
        if not Session.alive then return end
        local level = tonumber(skillLevel(skill)) or 1
        local before = webhookSkillBaseline[skill] or level
        webhookSkillBaseline[skill] = level
        if level > before then
            WebhookEmit("skillLevelUp", "Skill Level Up",
                string.format("%s reached Level %d (+%d)", skill, level, level - before),
                {
                    { name = "Skill", value = skill, inline = true },
                    { name = "Level", value = string.format("%d -> %d", before, level), inline = true },
                },
                0xA855F7, nil, 2)
        end
    end)
end

webhookWasFainted = lpAttr("SimFainted", false) == true
LP:GetAttributeChangedSignal("SimFainted"):Connect(function()
    if not Session.alive then return end
    local fainted = lpAttr("SimFainted", false) == true
    if fainted and not webhookWasFainted then
        local energy = needPct("Energy")
        WebhookEmit("selfCareAlert", "Character Fainted!",
            string.format("Character fainted (Energy: %d%%).",
                math.floor((type(energy) == "number" and energy or 0) + 0.5)),
            {
                { name = "State", value = "Fainted", inline = true },
                { name = "Auto Recover", value = featureEnabled("autoRecover") and "ON" or "OFF", inline = true },
            },
            0xEF4444, "selfCareAlert:faint", 10)
    end
    webhookWasFainted = fainted
end)

webhookWasFrozen = lpAttr("BodyFrozen", false) == true
LP:GetAttributeChangedSignal("BodyFrozen"):Connect(function()
    if not Session.alive then return end
    local frozen = lpAttr("BodyFrozen", false) == true
    if frozen and not webhookWasFrozen then
        WebhookEmit("selfCareAlert", "Character Frozen!",
            "Character froze and requires unfreezing.",
            {
                { name = "State", value = "Frozen", inline = true },
                { name = "Auto Recover", value = featureEnabled("autoRecover") and "ON" or "OFF", inline = true },
            },
            0xEF4444, "selfCareAlert:frozen", 10)
    end
    webhookWasFrozen = frozen
end)

if webhookStartBalance == nil then
    webhookStartBalance = math.floor(tonumber(balance()) or 0)
end
LP:GetAttributeChangedSignal("EconomyBalance"):Connect(function()
    if not Session.alive then return end
    local current = math.floor(tonumber(balance()) or 0)
    if webhookStartBalance == nil then
        webhookStartBalance = current
        return
    end
    local profit = current - webhookStartBalance
    local milestone = math.floor(profit / 1000)
    if milestone > webhookMilestone then
        webhookMilestone = milestone
        WebhookEmit("earningsMilestone", "Earnings Milestone",
            string.format("+$%s,000 earned this session", webhookFormatNumber(milestone)),
            {
                { name = "Session Profit", value = "+$" .. webhookFormatNumber(profit), inline = true },
                { name = "Balance", value = "$" .. webhookFormatNumber(current), inline = true },
            },
            0x10B981, nil, 10)
    end
end)

logHist("CHILD", "ChildCare loop aktif (polling 1 dtk)")
logHist("ESP", "ESP siap (friends/npcs/players/babies)")
logHist("WEBHOOK", "Webhook siap, enabled=" .. tostring(S.webhookEnabled == true)
    .. " urlFile=" .. WEBHOOK_URL_FILE)

]===])


-- ============================ UI BUILDER ============================
local UiBuiltAt = os.clock()
local function FirstValue(selected)
    if type(selected) == "table" then
        for _, v in pairs(selected) do return v end
        return nil
    end
    return selected
end

local function addStatus(subtab, tabKey, title)
    subtab:AddStatusList({
        Name = title,
        UpdateRate = 1,
        ShowColon = true,
        Rows = {},
        Update = function()
            return {
                { Text = "Stage", Value = Session.stage, Tone = "Accent" },
                { Text = "Game", Value = IsRoburbia and "Roburbia" or "Bukan Roburbia (fitur ditolak)", Tone = IsRoburbia and "Success" or "Accent" },
                { Text = "Balance", Value = "$" .. tostring(balance()) .. " | Shift: " .. tostring(jobShift() or "-"), Tone = "Muted" },
                { Text = "Last Result", Value = LastResult[tabKey] or "Nothing yet", Tone = "Muted" },
            }
        end,
    })
end

local function addControls(group, tabKey, controls)
    for _, c in ipairs(controls) do
        if c.Type == "Toggle" then
            local key = c.Key
            ToggleObjs[key] = group:AddToggle({
                Name = c.Name,
                Flag = "RB_" .. key,
                Default = S[key],
                Callback = function(v)
                    if SyncingToggle[key] then return end
                    v = v == true
                    if c.Feature then
                        if v and os.clock() - UiBuiltAt < 2.5 then
                            -- Abaikan ON dari config autoload saat startup
                            -- (seperti forgetState di aslinya); user menyalakan manual.
                            logHist("SYSTEM", "Abaikan autoload ON " .. c.Name .. " (nyalakan manual)")
                            S[key] = false
                            task.defer(function() syncToggle(key, false) end)
                            return
                        end
                        enableFeature(key, v)
                    else
                        if v and key == "marketInstantClean" and os.clock() - UiBuiltAt < 2.5 then
                            logHist("SYSTEM", "Abaikan autoload ON Instant Clean (nyalakan manual)")
                            S[key] = false
                            task.defer(function() syncToggle(key, false) end)
                            return
                        end
                        S[key] = v
                        logHist("SYSTEM", c.Name .. " " .. (v and "ON" or "OFF"))
                        if c.OnChange then c.OnChange(v) end
                    end
                end,
            })
        elseif c.Type == "Slider" then
            local key = c.Key
            group:AddSlider({
                Name = c.Name,
                Flag = "RB_" .. key,
                Min = c.Min,
                Max = c.Max,
                Default = S[key],
                Rounding = c.Rounding or 0,
                Callback = function(v)
                    S[key] = v
                    logHist("SYSTEM", c.Name .. " = " .. tostring(v))
                end,
            })
        elseif c.Type == "Dropdown" then
            local key = c.Key
            group:AddDropdown({
                Name = c.Name,
                Flag = "RB_" .. key,
                Values = c.Values,
                Default = S[key],
                Multi = false,
                Callback = function(v)
                    S[key] = FirstValue(v)
                    logHist("SYSTEM", c.Name .. " = " .. tostring(S[key]))
                end,
            })
        elseif c.Type == "Button" then
            group:AddButton({
                Name = c.Name,
                Callback = function()
                    logHist("SYSTEM", "Tombol: " .. c.Name)
                    if c.Action then
                        local ok, err = pcall(c.Action)
                        if not ok then
                            logHist("SYSTEM", "FAIL tombol " .. c.Name .. ": " .. tostring(err))
                            notify(c.Name, tostring(err))
                        end
                    end
                end,
            })
        end
    end
end

local function addGroup(subtab, tabKey, name, icon, controls)
    local group = subtab:AddDependencyGroupbox({
        Name = name, Icon = icon, Collapsible = true, Collapsed = false,
    })
    addControls(group, tabKey, controls)
    return group
end

local function makeTab(name, icon)
    local tab = Window:AddTab({ Name = name, Icon = icon, Type = "Single" })
    return tab:AddCenterTabbox(name)
end

local function makeSubTab(tabbox, tabKey, name, icon)
    local subtab = tabbox:AddTab({ Name = name, Icon = icon })
    addStatus(subtab, tabKey, name .. " Status")
    return subtab
end

local function childcareAction(name)
    return function()
        if not IsRoburbia then
            notify("ChildCare", "Hanya jalan di Roburbia")
            return
        end
        local actions = Session.childcareActions
        if actions and type(actions[name]) == "function" then
            task.spawn(actions[name])
        else
            notify("ChildCare", "Aksi belum siap")
        end
    end
end

local function BuildUI()
    Window:CreateHomeTab({
        Name = "Dashboard",
        Title = "Dashboard",
        Icon = "lucide:layout-dashboard",
        AutoSetup = true,
        SupportedExecutors = { "Delta", "Arceus X", "Codex", "Hydrogen", "Krampus", "Fluxus", "Real" },
        UnsupportedExecutors = { "Xeno", "Solara" },
    })

    -- JOBS ----------------------------------------------------
    local JobsBox = makeTab("Jobs", "lucide:store")

    local DeliveryTab = makeSubTab(JobsBox, "Delivery", "Delivery", "lucide:truck")
    addGroup(DeliveryTab, "Delivery", "Auto Delivery", "lucide:truck", {
        { Type = "Toggle", Name = "Auto Delivery", Key = "autoDelivery", Feature = true },
    })

    local FishingTab = makeSubTab(JobsBox, "Fishing", "Fishing", "lucide:fish")
    addGroup(FishingTab, "Fishing", "Auto Fish", "lucide:fish", {
        { Type = "Toggle", Name = "Auto Fish", Key = "autoFish", Feature = true },
    })

    local DinerTab = makeSubTab(JobsBox, "Diner", "Diner Cook", "lucide:chef-hat")
    addGroup(DinerTab, "Diner", "Auto Cook", "lucide:chef-hat", {
        { Type = "Toggle", Name = "Auto Cook", Key = "autoCook", Feature = true },
    })

    local FloristTab = makeSubTab(JobsBox, "Florist", "Florist", "lucide:flower-2")
    addGroup(FloristTab, "Florist", "Auto Florist", "lucide:flower-2", {
        { Type = "Toggle", Name = "Auto Florist", Key = "autoFlorist", Feature = true },
    })

    local ToymakerTab = makeSubTab(JobsBox, "Toymaker", "Toymaker", "lucide:package")
    addGroup(ToymakerTab, "Toymaker", "Auto Toymaker", "lucide:package", {
        { Type = "Toggle", Name = "Auto Toymaker", Key = "autoToymaker", Feature = true },
    })

    local MarketTab = makeSubTab(JobsBox, "Market", "Market", "lucide:shopping-cart")
    addGroup(MarketTab, "Market", "Auto Market", "lucide:shopping-cart", {
        { Type = "Toggle", Name = "Auto Market", Key = "autoMarket", Feature = true },
        { Type = "Dropdown", Name = "Cart Train Size", Key = "marketCartTrain",
          Values = { "Auto (Smart Batch)", "Single (1 Cart)", "2 Carts", "3 Carts", "4 Carts", "5 Carts", "6 Carts (Max)" } },
        { Type = "Toggle", Name = "Instant Clean", Key = "marketInstantClean",
          OnChange = function(v) webhookToggle("marketInstantClean", "Instant Clean", v) end },
        { Type = "Toggle", Name = "Pause Instant Clean When Player In Store", Key = "marketPauseInstantWhenOccupied" },
        { Type = "Toggle", Name = "Only Clean When Market Is Empty", Key = "marketOnlyWhenEmpty" },
    })

    -- PAINTING ------------------------------------------------
    local PaintBox = makeTab("Painting", "lucide:palette")
    local PaintTab = makeSubTab(PaintBox, "Painting", "Painting", "lucide:palette")
    addGroup(PaintTab, "Painting", "Auto Paint", "lucide:palette", {
        { Type = "Toggle", Name = "Auto Paint", Key = "autoPaint", Feature = true },
        { Type = "Toggle", Name = "Auto Sell", Key = "autoSellPaint" },
        { Type = "Toggle", Name = "Fill All Easels First", Key = "paintFillAll" },
        { Type = "Button", Name = "Sell All Finished", Action = function()
            if type(Session.paintManualSellAll) == "function" then
                task.spawn(Session.paintManualSellAll)
            end
        end },
    })

    -- SKILLS --------------------------------------------------
    local SkillsBox = makeTab("Skills", "lucide:sparkles")
    local SkillsTab = makeSubTab(SkillsBox, "Skills", "Skills", "lucide:sparkles")
    addGroup(SkillsTab, "Skills", "Auto Skill Up", "lucide:sparkles", {
        { Type = "Dropdown", Name = "Skill Focus", Key = "skillsMode",
          Values = { "All (Lowest First)", "Cooking", "Charisma", "Fitness", "Logic", "Music", "Painting" } },
        { Type = "Slider", Name = "Target Level", Key = "skillsTargetLevel", Min = 1, Max = 10 },
        { Type = "Toggle", Name = "Pause for Low Needs", Key = "skillsPauseLowNeeds" },
        { Type = "Toggle", Name = "Auto Skill Up", Key = "autoSkills", Feature = true },
    })

    -- PLAYER --------------------------------------------------
    local PlayerBox = makeTab("Player", "lucide:heart")
    local PlayerTab = makeSubTab(PlayerBox, "Player", "Player", "lucide:heart")
    addGroup(PlayerTab, "Player", "Recovery", "lucide:heart", {
        { Type = "Toggle", Name = "Auto Recover", Key = "autoRecover", Feature = true },
        { Type = "Toggle", Name = "Anti-Faint", Key = "autoAntiFaint", Feature = true },
    })
    addGroup(PlayerTab, "Player", "Take Care of Myself", "lucide:sparkles", {
        { Type = "Toggle", Name = "Take Care of Myself", Key = "autoSelfCare", Feature = true },
        { Type = "Toggle", Name = "Care: Hunger", Key = "careHunger" },
        { Type = "Toggle", Name = "Care: Energy", Key = "careEnergy" },
        { Type = "Toggle", Name = "Care: Hygiene", Key = "careHygiene" },
        { Type = "Toggle", Name = "Care: Bladder", Key = "careBladder" },
        { Type = "Toggle", Name = "Care: Fun", Key = "careFun" },
        { Type = "Toggle", Name = "Care: Comfort", Key = "careComfort" },
        { Type = "Toggle", Name = "Use Public Town Spots", Key = "careUsePublic" },
        { Type = "Toggle", Name = "Allow Cash Food ($6-$15)", Key = "careAllowSpend" },
        { Type = "Slider", Name = "Low Need Threshold (%)", Key = "careLowPct", Min = 5, Max = 60 },
        { Type = "Slider", Name = "Target Need Level (%)", Key = "careTargetPct", Min = 50, Max = 100 },
    })

    -- CHILDCARE -----------------------------------------------
    local ChildBox = makeTab("ChildCare", "lucide:baby")
    local ChildTab = makeSubTab(ChildBox, "ChildCare", "ChildCare", "lucide:baby")
    addGroup(ChildTab, "ChildCare", "Auto Daycare", "lucide:baby", {
        { Type = "Toggle", Name = "Auto Send to Daycare", Key = "autoSendDaycare", Feature = true },
        { Type = "Dropdown", Name = "When to Send to Daycare", Key = "childcareDaycareTrigger",
          Values = { "Always (Anytime)", "When Kid Needs Low", "When Farming (Any Auto)", "When Working (Jobs Only)" } },
        { Type = "Dropdown", Name = "Daycare Shift Offer", Key = "childcareDaycareAction",
          Values = { "Off (Ask Me)", "Auto Send ($30/kid)", "Auto Decline" } },
        { Type = "Toggle", Name = "Use Nanny When Not Working", Key = "childcareFallbackNanny" },
        { Type = "Button", Name = "Send Kids to Daycare Now ($30/kid)", Action = childcareAction("sendNow") },
        { Type = "Button", Name = "Pick Up Daycare Kids (At Happy Tots)", Action = childcareAction("pickup") },
    })
    addGroup(ChildTab, "ChildCare", "Auto Nanny", "lucide:heart", {
        { Type = "Toggle", Name = "Auto Hire Nanny", Key = "autoHireNanny", Feature = true },
        { Type = "Dropdown", Name = "When to Hire Nanny", Key = "childcareTrigger",
          Values = { "Always (Anytime)", "When Kid Needs Low", "When Farming (Any Auto)", "When Working (Jobs Only)" } },
        { Type = "Dropdown", Name = "Nanny Choice", Key = "childcareNanny",
          Values = { "Mabel (Warm)", "Joy (Friendly)", "Iris (Calm)" } },
        { Type = "Dropdown", Name = "Nanny Shift Length", Key = "childcareMinutes",
          Values = { "10 min ($100+)", "20 min ($150+)", "30 min ($200+)" } },
        { Type = "Toggle", Name = "Auto Extend Nanny (<2 min)", Key = "childcareAutoExtend" },
        { Type = "Toggle", Name = "Auto Dismiss When Kids Full (85%+)", Key = "childcareAutoDismissFull" },
        { Type = "Button", Name = "Hire Nanny Now", Action = childcareAction("hireNow") },
        { Type = "Button", Name = "Extend Nanny Now (+10 min)", Action = childcareAction("extendNow") },
        { Type = "Button", Name = "Dismiss Nanny Now", Action = childcareAction("dismissNow") },
    })
    addGroup(ChildTab, "ChildCare", "Shared Settings & Budget", "lucide:settings", {
        { Type = "Slider", Name = "Kid Low Need Threshold (%)", Key = "childcareLowNeedPct", Min = 10, Max = 80 },
        { Type = "Slider", Name = "Min Coin Reserve ($)", Key = "childcareMinBalance", Min = 0, Max = 5000 },
        { Type = "Toggle", Name = "Auto Dismiss Care Notes", Key = "childcareDismissNotes" },
    })

    -- ESP -----------------------------------------------------
    local EspBox = makeTab("ESP", "lucide:eye")
    local EspTab = makeSubTab(EspBox, "ESP", "ESP", "lucide:eye")
    local function espToggle(category)
        return function(v)
            if type(Session.espSetEnabled) == "function" then
                Session.espSetEnabled(category, v)
            end
        end
    end
    addGroup(EspTab, "ESP", "ESP", "lucide:eye", {
        { Type = "Toggle", Name = "My NPC Friends", Key = "espFriends", OnChange = espToggle("friends") },
        { Type = "Toggle", Name = "All NPCs", Key = "espNpcs", OnChange = espToggle("npcs") },
        { Type = "Toggle", Name = "Players", Key = "espPlayers", OnChange = espToggle("players") },
        { Type = "Toggle", Name = "Babies", Key = "espBabies", OnChange = espToggle("babies") },
    })

    -- SETTINGS ------------------------------------------------
    local SettingsBox = makeTab("Settings", "lucide:settings")
    local SettingsTab = makeSubTab(SettingsBox, "Settings", "Settings", "lucide:settings")
    addGroup(SettingsTab, "Settings", "Misc", "lucide:settings", {
        { Type = "Toggle", Name = "Anti-AFK", Key = "antiAfk" },
        { Type = "Toggle", Name = "Notifications", Key = "notify" },
        { Type = "Toggle", Name = "Log History File", Key = "logHistory" },
    })
    addGroup(SettingsTab, "Settings", "Webhook", "lucide:repeat", {
        { Type = "Toggle", Name = "Enable Webhook", Key = "webhookEnabled" },
        { Type = "Button", Name = "Test Webhook", Action = function()
            if type(Session.webhookTest) == "function" then
                task.spawn(Session.webhookTest)
            else
                notify("Webhook", "Belum siap")
            end
        end },
    })
    addGroup(SettingsTab, "Settings", "Session", "lucide:play", {
        { Type = "Button", Name = "Copy Log History", Action = function()
            if setclipboard then pcall(setclipboard, logText()) end
            notify("Log History", tostring(#LogLines) .. " baris, tersimpan di " .. LogFile)
        end },
        { Type = "Button", Name = "Unload Script", Action = function()
            notify("L2 Roburbia", "Unload...")
            task.defer(unloadAll)
        end },
    })
end

-- ============================ START ============================
local okUI, errUI = pcall(BuildUI)
if not okUI then
    warn("[L2Roburbia] UI error: " .. tostring(errUI))
    logHist("SYSTEM", "UI error: " .. tostring(errUI))
    return
end
UiBuiltAt = os.clock()

Session.startBalance = balance()
startAntiAfk()
startDriver()
setStage("Ready")
logHist("SYSTEM", "Loaded versi " .. VERSION .. " | Roburbia=" .. tostring(IsRoburbia)
    .. " PlaceId=" .. tostring(game.PlaceId) .. " GameId=" .. tostring(game.GameId)
    .. " Balance=$" .. tostring(balance()) .. " Shift=" .. tostring(jobShift() or "-"))
if not IsRoburbia then
    logHist("SYSTEM", "WARN bukan Roburbia, fitur akan ditolak")
end
notify("L2 HUB Roburbia", "v1.2 loaded. Semua fitur siap dites")
