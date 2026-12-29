-- ============================================================
-- L2 ROBURBIA - BASE v0.1 (2026-12-29)
-- Base UI memakai pola L2Pentolan (library lifeorlose yang sama),
-- TANPA logic Pentolan. Fitur Roburbia belum diimplementasikan:
-- toggle fitur akan memberi notifikasi lalu kembali OFF.
-- Yang sudah berfungsi di base ini: UI, config autosave/autoload,
-- log history file, Anti-AFK, notifikasi, unload, guard game.
-- ============================================================

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

while not Players.LocalPlayer do task.wait() end
local LP = Players.LocalPlayer

local VERSION = "2026-12-29 Base v0.1"
print("[L2Roburbia] versi " .. VERSION)

-- Unload instance sebelumnya kalau script di-execute ulang
local Env = (type(getgenv) == "function" and getgenv()) or _G
if type(Env.__L2RoburbiaUnload) == "function" then
    pcall(Env.__L2RoburbiaUnload)
end

local IsRoburbia = (game.PlaceId == 88188124447968) or (game.GameId == 10323282681)

-- ============================ STATE ============================
local S = {
    -- Jobs
    AutoDelivery = false,
    AutoFish = false,
    AutoCook = false,
    AutoFlorist = false,
    AutoToymaker = false,
    AutoMarket = false,
    MarketInstantClean = false,
    MarketPauseInstantWhenOccupied = true,
    MarketOnlyWhenEmpty = false,
    MarketCartTrain = "Auto (Smart Batch)",
    -- Painting
    AutoPaint = false,
    PaintAutoSell = false,
    PaintFillAllFirst = false,
    -- Skills
    AutoSkills = false,
    SkillsPauseLowNeeds = true,
    SkillFocus = "All (Lowest First)",
    SkillTargetLevel = 5,
    -- ChildCare
    AutoSendDaycare = false,
    DaycareTrigger = "When Working (Jobs Only)",
    DaycareOffer = "Manual / Off",
    UseNannyWhenNotWorking = false,
    AutoHireNanny = false,
    NannyTrigger = "When Working (Jobs Only)",
    NannyChoice = "Mabel (Warm)",
    NannyShiftLength = "60 min",
    AutoExtendNanny = false,
    AutoDismissNannyFull = false,
    AutoDismissCareNotes = false,
    ChildcareLowNeedPct = 40,
    ChildcareMinBalance = 0,
    -- Player / Recover
    AutoRecover = false,
    AntiFaint = false,
    SelfCare = false,
    CareHunger = true,
    CareEnergy = true,
    CareHygiene = true,
    CareBladder = true,
    CareFun = true,
    CareComfort = true,
    SelfCarePublicSpots = false,
    SelfCareCashFood = false,
    SelfCareLowPct = 30,
    SelfCareTargetPct = 85,
    -- ESP
    EspFriends = false,
    EspNpcs = false,
    EspPlayers = false,
    EspBabies = false,
    -- Settings (berfungsi di base)
    AntiAFK = true,
    Notify = true,
    LogHistory = true,
    WebhookEnabled = false,
}

local H = { alive = true, conns = {} }
local LastResult = {} -- per tab key -> teks status terakhir

-- ============================ LOG ============================
local LogStart = os.clock()
local LogLines = {}
local LogFile = "Roburbia_LogHistory.txt"
local function logHist(category, message)
    local line = string.format("[%8.2fs] %-8s %s", os.clock() - LogStart, category, tostring(message))
    LogLines[#LogLines + 1] = line
    if #LogLines > 2000 then table.remove(LogLines, 1) end
    print("[L2Roburbia] " .. line)
    if S.LogHistory and writefile then
        pcall(writefile, LogFile, table.concat(LogLines, "\n") .. "\n")
    end
end
local function logText()
    return table.concat(LogLines, "\n")
end
Env.L2RoburbiaLog = logText

-- ============================ UI LIBRARY ============================
local LIBRARY_URL = "https://raw.githubusercontent.com/euloxa/luau/refs/heads/main/lifeorlose.lua"
local raw = game:HttpGet(LIBRARY_URL)
if not raw or raw == "" or string.find(raw, "404: Not Found", 1, true) then
    warn("[L2Roburbia] Failed to download UI library")
    return
end
local chunk, err = loadstring(raw)
if not chunk then
    warn("[L2Roburbia] Failed open UI library: " .. tostring(err))
    return
end
local L2Hub = chunk()

local Window = L2Hub:CreateWindow({
    Title = "L2 HUB",
    Size = UDim2.new(0, 520, 0, 320),
    Uitransparent = 0.05,
    ConfigFolder = "L2Hub_Configs/Roburbia",
    Config = {
        AutoSaveFile = "Default",
        AutoSave = true,
        AutoLoad = true,
    },
})

local function notify(title, text)
    if not S.Notify then return end
    pcall(function() Window:Notify({ Title = title, Content = text, Duration = 4 }) end)
end

local function FirstValue(selected)
    if type(selected) == "table" then
        for _, v in pairs(selected) do return v end
        return nil
    end
    return selected
end

-- ============================ CORE ============================
local ToggleObjs = {}

local function setToggleObj(key, value)
    local obj = ToggleObjs[key]
    if not obj then return end
    if type(obj.SetValue) == "function" then
        pcall(function() obj:SetValue(value) end)
    elseif type(obj.Set) == "function" then
        pcall(function() obj:Set(value) end)
    end
end

-- Stub fitur: logic Roburbia masuk di fase berikutnya.
-- Toggle ON -> log + notifikasi -> kembali OFF (disengaja di base).
local function featureStub(tabKey, label)
    LastResult[tabKey] = label .. " belum diimplementasikan (base)"
    logHist("BASE", label .. " ON -> belum ada logic, toggle dikembalikan OFF")
    notify("L2 Roburbia", label .. " belum diimplementasikan di base ini")
end

local function buttonStub(tabKey, label)
    LastResult[tabKey] = label .. " belum diimplementasikan (base)"
    logHist("BASE", "Tombol " .. label .. " ditekan -> belum ada logic")
    notify("L2 Roburbia", label .. " belum diimplementasikan di base ini")
end

-- Anti-AFK (berfungsi)
local function startAntiAfk()
    local conn = LP.Idled:Connect(function()
        if not (H.alive and S.AntiAFK) then return end
        pcall(function()
            local virtualUser = game:GetService("VirtualUser")
            virtualUser:CaptureController()
            virtualUser:Button2Down(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
            task.wait(0.1)
            virtualUser:Button2Up(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
        end)
        logHist("SYSTEM", "Anti-AFK keepalive (Idled)")
    end)
    H.conns[#H.conns + 1] = conn
    task.spawn(function()
        while H.alive do
            task.wait(90)
            if H.alive and S.AntiAFK then
                pcall(function()
                    local virtualUser = game:GetService("VirtualUser")
                    virtualUser:CaptureController()
                    local camera = Workspace.CurrentCamera
                    if camera then
                        game:GetService("VirtualInputManager"):SendMouseMoveEvent(
                            camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2, game)
                    end
                end)
            end
        end
    end)
end

local function unload()
    if not H.alive then return end
    H.alive = false
    for _, conn in ipairs(H.conns) do
        pcall(function() conn:Disconnect() end)
    end
    H.conns = {}
    logHist("SYSTEM", "Unload L2 Roburbia base")
    pcall(function() Window:Destroy() end)
    pcall(function() Window:Unload() end)
    pcall(function() Window:Close() end)
end
Env.__L2RoburbiaUnload = unload

-- ============================ UI BUILDER ============================
local function addStatus(subtab, tabKey, title)
    subtab:AddStatusList({
        Name = title,
        UpdateRate = 1,
        ShowColon = true,
        Rows = {},
        Update = function()
            return {
                { Text = "Status", Value = "Base v0.1 (fitur belum aktif)", Tone = "Accent" },
                { Text = "Game", Value = IsRoburbia and "Roburbia" or "Bukan Roburbia (UI saja)", Tone = IsRoburbia and "Success" or "Accent" },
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
                    S[key] = v
                    if c.OnChange then c.OnChange(v) end
                    if v and c.Feature then
                        featureStub(tabKey, c.Name)
                        S[key] = false
                        task.defer(function() setToggleObj(key, false) end)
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
                Callback = function(v) S[key] = v end,
            })
        elseif c.Type == "Dropdown" then
            local key = c.Key
            group:AddDropdown({
                Name = c.Name,
                Flag = "RB_" .. key,
                Values = c.Values,
                Default = S[key],
                Multi = false,
                Callback = function(v) S[key] = FirstValue(v) end,
            })
        elseif c.Type == "Button" then
            group:AddButton({
                Name = c.Name,
                Callback = function()
                    if c.Action then c.Action() else buttonStub(tabKey, c.Name) end
                end,
            })
        end
    end
end

local function addGroup(subtab, tabKey, name, icon, controls)
    local group = subtab:AddDependencyGroupbox({
        Name = name,
        Icon = icon,
        Collapsible = true,
        Collapsed = false,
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

-- ============================ TABS ============================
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
        { Type = "Toggle", Name = "Enable Auto Delivery", Key = "AutoDelivery", Feature = true },
    })

    local FishingTab = makeSubTab(JobsBox, "Fishing", "Fishing", "lucide:fish")
    addGroup(FishingTab, "Fishing", "Auto Fish", "lucide:fish", {
        { Type = "Toggle", Name = "Enable Auto Fish", Key = "AutoFish", Feature = true },
    })

    local DinerTab = makeSubTab(JobsBox, "Diner", "Diner Cook", "lucide:chef-hat")
    addGroup(DinerTab, "Diner", "Auto Cook", "lucide:chef-hat", {
        { Type = "Toggle", Name = "Enable Auto Cook", Key = "AutoCook", Feature = true },
    })

    local FloristTab = makeSubTab(JobsBox, "Florist", "Florist", "lucide:flower-2")
    addGroup(FloristTab, "Florist", "Auto Florist", "lucide:flower-2", {
        { Type = "Toggle", Name = "Enable Auto Florist", Key = "AutoFlorist", Feature = true },
    })

    local ToymakerTab = makeSubTab(JobsBox, "Toymaker", "Toymaker", "lucide:package")
    addGroup(ToymakerTab, "Toymaker", "Auto Toymaker", "lucide:package", {
        { Type = "Toggle", Name = "Enable Auto Toymaker", Key = "AutoToymaker", Feature = true },
    })

    local MarketTab = makeSubTab(JobsBox, "Market", "Market", "lucide:shopping-cart")
    addGroup(MarketTab, "Market", "Auto Market", "lucide:shopping-cart", {
        { Type = "Toggle", Name = "Enable Auto Market", Key = "AutoMarket", Feature = true },
        { Type = "Toggle", Name = "Instant Clean", Key = "MarketInstantClean", Feature = true },
        { Type = "Toggle", Name = "Pause Instant Clean When Player In Store", Key = "MarketPauseInstantWhenOccupied" },
        { Type = "Toggle", Name = "Only Clean When Market Is Empty", Key = "MarketOnlyWhenEmpty" },
        { Type = "Dropdown", Name = "Cart Train Size", Key = "MarketCartTrain",
          Values = { "Auto (Smart Batch)", "Single (1 Cart)", "2 Carts", "3 Carts", "4 Carts" } },
    })

    -- PAINTING ------------------------------------------------
    local PaintBox = makeTab("Painting", "lucide:palette")
    local PaintTab = makeSubTab(PaintBox, "Painting", "Painting", "lucide:palette")
    addGroup(PaintTab, "Painting", "Auto Paint", "lucide:palette", {
        { Type = "Toggle", Name = "Enable Auto Paint", Key = "AutoPaint", Feature = true },
        { Type = "Toggle", Name = "Auto Sell", Key = "PaintAutoSell" },
        { Type = "Toggle", Name = "Fill All Easels First", Key = "PaintFillAllFirst" },
        { Type = "Button", Name = "Sell All Finished" },
    })

    -- SKILLS --------------------------------------------------
    local SkillsBox = makeTab("Skills", "lucide:sparkles")
    local SkillsTab = makeSubTab(SkillsBox, "Skills", "Skills", "lucide:sparkles")
    addGroup(SkillsTab, "Skills", "Auto Skill Up", "lucide:sparkles", {
        { Type = "Toggle", Name = "Enable Auto Skill Up", Key = "AutoSkills", Feature = true },
        { Type = "Toggle", Name = "Pause for Low Needs", Key = "SkillsPauseLowNeeds" },
        { Type = "Dropdown", Name = "Skill Focus", Key = "SkillFocus",
          Values = { "All (Lowest First)", "Cooking", "Charisma", "Fitness", "Logic", "Music", "Painting" } },
        { Type = "Slider", Name = "Target Level", Key = "SkillTargetLevel", Min = 1, Max = 20 },
    })

    -- CHILDCARE -----------------------------------------------
    local ChildBox = makeTab("ChildCare", "lucide:baby")
    local ChildTab = makeSubTab(ChildBox, "ChildCare", "ChildCare", "lucide:baby")
    addGroup(ChildTab, "ChildCare", "Auto Daycare", "lucide:baby", {
        { Type = "Toggle", Name = "Auto Send to Daycare", Key = "AutoSendDaycare", Feature = true },
        { Type = "Dropdown", Name = "When to Send to Daycare", Key = "DaycareTrigger",
          Values = { "When Working (Jobs Only)", "When Kid Needs Low", "Always (Anytime)" } },
        { Type = "Dropdown", Name = "Daycare Shift Offer", Key = "DaycareOffer",
          Values = { "Auto Send", "Auto Decline", "Manual / Off" } },
        { Type = "Button", Name = "Send Kids to Daycare Now ($30/kid)" },
        { Type = "Button", Name = "Pick Up Daycare Kids (At Happy Tots)" },
    })
    addGroup(ChildTab, "ChildCare", "Auto Nanny", "lucide:heart", {
        { Type = "Toggle", Name = "Use Nanny When Not Working", Key = "UseNannyWhenNotWorking" },
        { Type = "Toggle", Name = "Auto Hire Nanny", Key = "AutoHireNanny", Feature = true },
        { Type = "Dropdown", Name = "When to Hire Nanny", Key = "NannyTrigger",
          Values = { "When Working (Jobs Only)", "When Kid Needs Low", "Always (Anytime)" } },
        { Type = "Dropdown", Name = "Nanny Choice", Key = "NannyChoice",
          Values = { "Iris (Calm)", "Joy (Friendly)", "Mabel (Warm)" } },
        { Type = "Dropdown", Name = "Nanny Shift Length", Key = "NannyShiftLength",
          Values = { "30 min", "60 min", "120 min" } },
        { Type = "Toggle", Name = "Auto Extend Nanny (<2 min)", Key = "AutoExtendNanny" },
        { Type = "Toggle", Name = "Auto Dismiss When Kids Full (85%+)", Key = "AutoDismissNannyFull" },
        { Type = "Toggle", Name = "Auto Dismiss Care Notes", Key = "AutoDismissCareNotes" },
        { Type = "Button", Name = "Hire Nanny Now" },
        { Type = "Button", Name = "Extend Nanny Now (+10 min)" },
        { Type = "Button", Name = "Dismiss Nanny Now" },
    })
    addGroup(ChildTab, "ChildCare", "Shared Settings & Budget", "lucide:settings", {
        { Type = "Slider", Name = "Kid Low Need Threshold (%)", Key = "ChildcareLowNeedPct", Min = 10, Max = 80 },
        { Type = "Slider", Name = "Min Coin Reserve ($)", Key = "ChildcareMinBalance", Min = 0, Max = 1000 },
    })

    -- PLAYER --------------------------------------------------
    local PlayerBox = makeTab("Player", "lucide:heart")
    local PlayerTab = makeSubTab(PlayerBox, "Player", "Player", "lucide:heart")
    addGroup(PlayerTab, "Player", "Recovery", "lucide:heart", {
        { Type = "Toggle", Name = "Enable Auto Recover", Key = "AutoRecover", Feature = true },
        { Type = "Toggle", Name = "Anti-Faint", Key = "AntiFaint", Feature = true },
    })
    addGroup(PlayerTab, "Player", "Take Care of Myself", "lucide:sparkles", {
        { Type = "Toggle", Name = "Enable Take Care of Myself", Key = "SelfCare", Feature = true },
        { Type = "Toggle", Name = "Care: Hunger", Key = "CareHunger" },
        { Type = "Toggle", Name = "Care: Energy", Key = "CareEnergy" },
        { Type = "Toggle", Name = "Care: Hygiene", Key = "CareHygiene" },
        { Type = "Toggle", Name = "Care: Bladder", Key = "CareBladder" },
        { Type = "Toggle", Name = "Care: Fun", Key = "CareFun" },
        { Type = "Toggle", Name = "Care: Comfort", Key = "CareComfort" },
        { Type = "Toggle", Name = "Use Public Town Spots", Key = "SelfCarePublicSpots" },
        { Type = "Toggle", Name = "Allow Cash Food ($6-$15)", Key = "SelfCareCashFood" },
        { Type = "Slider", Name = "Low Need Threshold (%)", Key = "SelfCareLowPct", Min = 5, Max = 80 },
        { Type = "Slider", Name = "Target Need Level (%)", Key = "SelfCareTargetPct", Min = 50, Max = 100 },
    })

    -- ESP -----------------------------------------------------
    local EspBox = makeTab("ESP", "lucide:eye")
    local EspTab = makeSubTab(EspBox, "ESP", "ESP", "lucide:eye")
    addGroup(EspTab, "ESP", "ESP", "lucide:eye", {
        { Type = "Toggle", Name = "My NPC Friends", Key = "EspFriends", Feature = true },
        { Type = "Toggle", Name = "All NPCs", Key = "EspNpcs", Feature = true },
        { Type = "Toggle", Name = "Players", Key = "EspPlayers", Feature = true },
        { Type = "Toggle", Name = "Babies", Key = "EspBabies", Feature = true },
    })

    -- SETTINGS ------------------------------------------------
    local SettingsBox = makeTab("Settings", "lucide:settings")
    local SettingsTab = makeSubTab(SettingsBox, "Settings", "Settings", "lucide:settings")
    addGroup(SettingsTab, "Settings", "Misc", "lucide:settings", {
        { Type = "Toggle", Name = "Anti AFK", Key = "AntiAFK",
          OnChange = function(v) logHist("SYSTEM", "Anti-AFK " .. (v and "ON" or "OFF")) end },
        { Type = "Toggle", Name = "Notifications", Key = "Notify" },
        { Type = "Toggle", Name = "Log History File", Key = "LogHistory" },
    })
    addGroup(SettingsTab, "Settings", "Webhook", "lucide:repeat", {
        { Type = "Toggle", Name = "Enable Webhook", Key = "WebhookEnabled", Feature = true },
        { Type = "Button", Name = "Test Webhook" },
    })
    addGroup(SettingsTab, "Settings", "Session", "lucide:play", {
        { Type = "Button", Name = "Copy Log History", Action = function()
            if setclipboard then pcall(setclipboard, logText()) end
            notify("Log History", tostring(#LogLines) .. " baris, tersimpan di " .. LogFile)
        end },
        { Type = "Button", Name = "Unload Script", Action = function()
            notify("L2 Roburbia", "Unload...")
            task.defer(unload)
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

startAntiAfk()
logHist("SYSTEM", "Base loaded versi " .. VERSION .. " | Roburbia=" .. tostring(IsRoburbia)
    .. " PlaceId=" .. tostring(game.PlaceId) .. " GameId=" .. tostring(game.GameId))
if not IsRoburbia then
    logHist("SYSTEM", "WARN bukan Roburbia, UI tetap dibuka untuk pemeriksaan base")
end
notify("L2 HUB Roburbia", "Base v0.1 loaded. Fitur belum aktif, periksa UI dulu ya")
