local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

while not Players.LocalPlayer do task.wait() end
local LP = Players.LocalPlayer

local LIBRARY_URL = "https://raw.githubusercontent.com/euloxa/luau/refs/heads/main/lifeorlose.lua"

local raw = game:HttpGet(LIBRARY_URL)

if not raw or raw == "" or string.find(raw, "404: Not Found", 1, true) then
    warn("Failed to download library from: " .. LIBRARY_URL)
    return
end

local chunk, err = loadstring(raw)

if not chunk then
    warn("Failed open: " .. tostring(err))
    return
end

local L2Hub = chunk()

local Window = L2Hub:CreateWindow({
    Title = "L2 HUB",
    Size = UDim2.new(0, 520, 0, 320),
    Uitransparent = 0.05,
    ConfigFolder = "L2Hub_Configs/Pentolan",
    Config = {
        AutoSaveFile = "Default",
        AutoSave = true,
        AutoLoad = true
    }
})

local S = {
    AutoServe = false,
    ServeMode = "Finish (Tip)",
    Score = 92,
    ServeDelay = 5.2,
    AutoRestock = true,
    RestockAt = 5,
    AntiAFK = false,
    Notify = true,
    AutoCook = false,
    CookRecipe = "Pentol Original",
    CookBatches = 1,
    CookRepeat = false, -- Batches = total to cook, then stop (Andre 2026-12-28)
    CookTarget = 0,
    CookScore = 92,
    CookTeleport = true,
    CookStagePercent = 55,
    CookStopBagFull = true,
    CookAutoBuy = false,
    AutoSauce = false,
    SauceRecipe = "Saus Sambal",
    SauceBatches = 1,
    SauceTarget = 0,
    AutoEscape = true,
    EscapeTo = "Home",
    EscapeBringCart = true,
    TeleportBringCart = false,
    AutoBuy = false,
    BuyRecipe = "Pentol Original",
    BuyBatches = 10,
    BuyReturnHome = true,
    BuyStoreFridge = true,
    AutoFish = false,
    FishTarget = 0,
    FishFightTime = 10,
    FishAutoSell = false,
    FishSpot = "Kolam Pancing",
    AutoLoop = false,
    LoopPlace = "", -- UI picks the first legal street when unset
    LoopMode = "Rotasi 2 Menu", -- or "1 Menu" (Andre 2026-12-28)
    LoopRecipe = "Pentol Original",
    LoopBatches = 3,
    LoopRecipe2 = "Bakso Kuah",
    LoopBatches2 = 2,
    StreamMode = false,
}


local H = {conns = {}, alive = true}

-- Log history: every important step with elapsed time, kept in memory
-- (last 2000 lines, all features), printed to console, and saved straight to the
-- executor workspace file below so it can be sent back for analysis.
local LogStart = os.clock()
local LogLines = {}
local LogFile = "Pentolan_LogHistory.txt"
local function logHist(category, message)
    local line = string.format("[%8.2fs] %-8s %s", os.clock() - LogStart, category, tostring(message))
    LogLines[#LogLines + 1] = line
    if #LogLines > 2000 then table.remove(LogLines, 1) end
    print("[L2Pentolan] " .. line)
    if writefile then
        pcall(writefile, LogFile, table.concat(LogLines, "\n") .. "\n")
    end
end
local function logText()
    return table.concat(LogLines, "\n")
end
if getgenv then
    getgenv().L2PentolanLog = logText
end
local Stats = {served = 0, quick = 0, earned = 0, last = "Nothing yet", status = "Idle"}
local Orders = {}
local BeganInfo = {}
local ServingId = nil
local ForceOnce = false
local ClientState = nil
local RecipeDefs = nil
local CookingDefs = nil
local RecipeStatus = nil
local BusinessDefs = nil
local ItemDefs = nil
local SauceDefs = nil
local RecipeNames = {"Pentol Original"}
local RecipeByName = {}
local BuyRecipeNames = {"Pentol Original"}
local SauceNames = {"Saus Sambal"}
local SauceByName = {}
local BuyRecipeByName = {}
local ItemVendor = {}
local BuyStats = {status = "Idle", last = "Nothing yet", routeIndex = 0, route = {}, running = false, bought = 0, spent = 0}
local CookStats = {cooked = 0, batches = 0, runBatches = 0, pendingBatches = 0, status = "Idle", last = "Nothing yet"}
local SauceStats = {cooked = 0, batches = 0, runBatches = 0, pendingBatches = 0, status = "Idle", last = "Nothing yet"}
local FishStats = {caught = 0, status = "Idle", last = "Nothing yet"}
local LoopStats = {phase = "Idle", status = "Idle", last = "Nothing yet", cycles = 0, active = 1}
local FishEvent = nil
local CookingActive = false
local StageEvent = nil
local Patrol = nil
local Escaping = false
local EscapeStats = {escaped = 0, caught = 0, status = "Idle", last = "Nothing yet"}
pcall(function()
    local shared = RS:WaitForChild("MafiaPentol", 10):WaitForChild("Shared", 10)
    RecipeDefs = require(shared:WaitForChild("RecipeDefinitions", 10))
    CookingDefs = require(shared:WaitForChild("CookingDefinitions", 10))
    RecipeStatus = require(shared:WaitForChild("RecipeStatus", 10))
    RecipeNames = {}
    for _, recipe in ipairs(RecipeDefs.GetOrdered()) do
        RecipeNames[#RecipeNames + 1] = recipe.DisplayName
        RecipeByName[recipe.DisplayName] = recipe
    end
    BusinessDefs = require(shared:WaitForChild("BusinessDefinitions", 10))
    ItemDefs = require(shared:WaitForChild("ItemDefinitions", 10))
    SauceDefs = require(shared:WaitForChild("SauceDefinitions", 10))
    for vendorId, vendor in pairs(BusinessDefs.Vendors) do
        for _, item in ipairs(vendor.Items or {}) do
            ItemVendor[item] = {Id = vendorId, Name = vendor.Name, Order = vendor.Order or 99}
        end
    end
    BuyRecipeNames = {}
    for _, recipe in ipairs(RecipeDefs.GetOrdered()) do
        BuyRecipeNames[#BuyRecipeNames + 1] = recipe.DisplayName
        BuyRecipeByName[recipe.DisplayName] = recipe
    end
    SauceNames = {}
    for _, sauce in ipairs(SauceDefs.GetOrdered()) do
        SauceNames[#SauceNames + 1] = sauce.DisplayName
        SauceByName[sauce.DisplayName] = sauce
        local label = sauce.DisplayName
        if BuyRecipeByName[label] then label = label .. " (Saus)" end
        BuyRecipeNames[#BuyRecipeNames + 1] = label
        BuyRecipeByName[label] = sauce
    end
end)
local StageEngine = nil

local function notify(title, text)
    if not S.Notify then return end
    pcall(function() Window:Notify({ Title = title, Content = text, Duration = 4 }) end)
end

local function FirstValue(selected)
    if type(selected) == "table" then
        return selected[1]
    end
    return selected
end

local function rupiah(n)
    n = math.floor(tonumber(n) or 0)
    local s = tostring(math.abs(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")
    return (n < 0 and "-Rp" or "Rp") .. out
end

local function cartData()
    if ClientState and ClientState.Data and ClientState.Data.Cart then
        return ClientState.Data.Cart
    end
    return nil
end

local function quickLeft()
    local data = ClientState and ClientState.Data
    local q = data and data.QuickServe
    if not q or not q.ResetAt or q.ResetAt <= 0 or q.ResetAt <= Workspace:GetServerTimeNow() then
        return 30
    end
    return q.Left or 0
end

-- Cart contents live in two tables: Stock for menus, Sauces for sauces.
-- Checking only Stock made sauce orders look permanently out of stock,
-- so those customers were never picked (Andre, 2026-12-27).
local function cartCount(cart, item)
    if not cart or not item then return 0 end
    return ((cart.Stock or {})[item] or 0) + ((cart.Sauces or {})[item] or 0)
end

-- Diagnostic only (WAIT log): the game itself filters customers by
-- available stock (Andre, 2026-12-27), so pickOrder does not gate on
-- this anymore. Check Cart Stock toggle removed.
local function stockOk(order)
    local cart = cartData()
    if not cart or not cart.Stock then return true end
    if cartCount(cart, order.Item) < (order.Amount or 1) then return false end
    for _, extra in ipairs(order.Extras or {}) do
        if cartCount(cart, extra.Item) < (extra.Amount or 1) then return false end
    end
    -- A requested sauce must actually be in the cart. Only enforce this
    -- when the value is a real sauce item id; a category word such as
    -- "Cocol" is left for the server to resolve in Finish.
    local sauce = order.Sauce
    if type(sauce) == "string" and sauce ~= "" and ItemDefs and ItemDefs.IsSauce and ItemDefs.IsSauce(sauce) then
        if ((cart.Sauces or {})[sauce] or 0) < 1 then return false end
    end
    return true
end

local function orderCount()
    local n = 0
    for _ in pairs(Orders) do n += 1 end
    return n
end

local function pickOrder()
    local best = nil
    for _, order in pairs(Orders) do
        local usable = not (order.Recovered or S.ServeMode == "Quick (No Tip)") or quickLeft() > 0
        if usable and (not order.CooldownUntil or order.CooldownUntil <= os.clock()) then
            if not best or (order.ExpiresAt or math.huge) < (best.ExpiresAt or math.huge) then
                best = order
            end
        end
    end
    return best
end

local ClosedIds = {} -- id -> os.clock() when OrderClosed arrived
local function scanRecovered()
    local world = Workspace:FindFirstChild("World")
    local npcs = world and world:FindFirstChild("NPCs")
    if not npcs then return end
    local seen = {}
    for _, npc in ipairs(npcs:GetChildren()) do
        local id = npc:GetAttribute("OrderId")
        if npc:GetAttribute("SellerUserId") == LP.UserId and id and id ~= 0 then
            seen[id] = true
            local closedAt = ClosedIds[id]
            if closedAt and os.clock() - closedAt < 120 then
                -- Already served and closed; NPC attributes are just stale.
            elseif not Orders[id] then
                local extras = {}
                for item, amount in tostring(npc:GetAttribute("OrderExtra") or ""):gmatch("([%w_]+):(%d+)") do
                    table.insert(extras, {Item = item, Amount = tonumber(amount)})
                end
                Orders[id] = {
                    Id = id,
                    Item = npc:GetAttribute("OrderItem"),
                    Amount = npc:GetAttribute("OrderAmount") or 1,
                    Sauce = npc:GetAttribute("OrderSauce"),
                    Extras = extras,
                    Recovered = true,
                }
            end
        end
    end
    for id, order in pairs(Orders) do
        if order.Recovered and not seen[id] and ServingId ~= id then
            Orders[id] = nil
        end
    end
end

local function serveOne(order)
    ServingId = order.Id
    BeganInfo[order.Id] = nil
    Stats.status = "Begin order #" .. tostring(order.Id)
    local serveStart = os.clock()
    logHist("SERVE", string.format("Begin #%s item=%s amount=%s sauce=%s extras=%d payment=%s recovered=%s",
        tostring(order.Id), tostring(order.Item), tostring(order.Amount), tostring(order.Sauce),
        #(order.Extras or {}), tostring(order.Payment), tostring(order.Recovered == true)))
    ClientState.Send("SellingRemote", "Begin", {Id = order.Id})

    local deadline = os.clock() + 4
    while H.alive and not BeganInfo[order.Id] and Orders[order.Id] and os.clock() < deadline do
        task.wait(0.1)
    end

    local began = BeganInfo[order.Id]
    if not began then
        logHist("SERVE", string.format("Begin #%s TIDAK dijawab dalam %.2fs, order masih ada=%s",
            tostring(order.Id), os.clock() - serveStart, tostring(Orders[order.Id] ~= nil)))
        if Orders[order.Id] and order.Recovered then
            logHist("SERVE", "Order recovered #" .. tostring(order.Id) .. " dianggap hantu, dibuang")
            ClosedIds[order.Id] = os.clock()
            Orders[order.Id] = nil
        elseif Orders[order.Id] then
            Orders[order.Id].CooldownUntil = os.clock() + 10
            Stats.last = "Begin rejected for order #" .. tostring(order.Id) .. ", retry in 10s"
        end
        ServingId = nil
        Stats.status = "Idle"
        return
    end

    task.spawn(function()
        for _ = 1, 15 do
            local current = StageEngine and StageEngine.Current
            if current and current.Width == 8.6 and current.Depth == 4.6 then
                pcall(function() StageEngine.Close() end)
            end
            task.wait(0.1)
        end
    end)

    local quick = S.ServeMode == "Quick (No Tip)" or order.Recovered
    local waitTime = math.max(quick and 4.2 or 5.2, S.ServeDelay)
    logHist("SERVE", string.format("ServeBegan #%s setelah %.2fs, mode=%s tunggu=%.1fs",
        tostring(order.Id), os.clock() - serveStart, quick and "Quick" or "Finish", waitTime))
    Stats.status = (quick and "Quick serving order #" or "Serving order #") .. tostring(order.Id)

    while H.alive and Orders[order.Id] and os.clock() - began.At < waitTime do
        task.wait(0.1)
    end

    if not Orders[order.Id] then
        Stats.last = "Order #" .. tostring(order.Id) .. " closed before finish"
        ServingId = nil
        Stats.status = "Idle"
        return
    end

    if quick then
        logHist("SERVE", string.format("Kirim Quick #%s di %.2fs dari Begin", tostring(order.Id), os.clock() - serveStart))
        ClientState.Send("SellingRemote", "Quick", {Id = order.Id})
        Stats.quick += 1
    else
        local paid
        if order.Method == "KRIS" then
            paid = order.Payment or 0
        else
            paid = (began.Cash or order.Cash or order.Payment or 0) - (order.Payment or 0)
        end
        logHist("SERVE", string.format("Kirim Finish #%s di %.2fs dari Begin sauce=%s paid=%s score=%.2f",
            tostring(order.Id), os.clock() - serveStart, tostring(order.Sauce), tostring(paid), S.Score / 100))
        ClientState.Send("SellingRemote", "Finish", {
            Id = order.Id,
            Container = order.Container,
            Amount = order.Amount,
            Sauce = order.Sauce or "",
            Paid = paid,
            Score = S.Score / 100,
        })
    end

    Stats.served += 1
    Stats.earned += order.Payment or 0
    Stats.last = "Served " .. tostring(order.Amount or 1) .. "x " .. tostring(order.Item) .. " for " .. rupiah(order.Payment or 0)
    notify("Auto Serve", Stats.last)

    local closeDeadline = os.clock() + 1.5
    while H.alive and Orders[order.Id] and os.clock() < closeDeadline do
        task.wait(0.1)
    end
    if Orders[order.Id] then
        logHist("SERVE", string.format("Order #%s TIDAK tertutup 1.5s setelah Finish/Quick, cooldown 10s (total %.2fs)",
            tostring(order.Id), os.clock() - serveStart))
        Orders[order.Id].CooldownUntil = os.clock() + 10
    else
        logHist("SERVE", string.format("Order #%s tertutup, total %.2fs dari Begin",
            tostring(order.Id), os.clock() - serveStart))
    end
    BeganInfo[order.Id] = nil
    ServingId = nil
    Stats.status = "Idle"
end

local function productionJobs()
    local data = ClientState and ClientState.Data
    local prod = data and data.Production
    if not prod then return {} end
    return {
        {Lane = "Main", Job = prod.Job},
        {Lane = "Main2", Job = prod.Job2},
        {Lane = "Sauce", Job = prod.SauceJob},
    }
end

local function findJob(recipeId, lanes)
    for _, entry in ipairs(productionJobs()) do
        if entry.Job and (not recipeId or entry.Job.RecipeId == recipeId)
            and (not lanes or lanes[entry.Lane]) then
            return entry
        end
    end
    return nil
end

local function ownPlot()
    local world = Workspace:FindFirstChild("World")
    local plots = world and world:FindFirstChild("HousePlots")
    if not plots then return nil end
    for _, plot in ipairs(plots:GetChildren()) do
        if plot:GetAttribute("OwnerUserId") == LP.UserId then
            return plot
        end
    end
    return nil
end

local function rootPart()
    local character = LP.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function cartModel()
    local world = Workspace:FindFirstChild("World")
    local carts = world and world:FindFirstChild("Carts")
    return carts and carts:FindFirstChild("Cart_" .. tostring(LP.UserId))
end

local function instancePosition(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then
        return inst.Position + Vector3.new(0, 3, 0)
    end
    if inst:IsA("Model") then
        local ok, pivot = pcall(function() return inst:GetPivot() end)
        if ok and pivot then
            return pivot.Position + Vector3.new(0, 3, 0)
        end
    end
    return nil
end

-- Center of everything under a Folder (Folders have no GetPivot, so the
-- bounding box of their BaseParts is the Lapak-pad equivalent for an area).
local function boundsPosition(inst)
    if not inst then return nil end
    local direct = instancePosition(inst)
    if direct then return direct end
    local minX, minY, minZ = math.huge, math.huge, math.huge
    local maxX, maxZ = -math.huge, -math.huge
    local found = false
    for _, desc in ipairs(inst:GetDescendants()) do
        if desc:IsA("BasePart") then
            found = true
            local p, s = desc.Position, desc.Size
            minX = math.min(minX, p.X - s.X / 2)
            maxX = math.max(maxX, p.X + s.X / 2)
            minY = math.min(minY, p.Y - s.Y / 2)
            minZ = math.min(minZ, p.Z - s.Z / 2)
            maxZ = math.max(maxZ, p.Z + s.Z / 2)
        end
    end
    if not found then return nil end
    return Vector3.new((minX + maxX) / 2, minY + 4, (minZ + maxZ) / 2)
end

local function homePosition()
    local plot = ownPlot()
    if not plot then return nil end
    for _, name in ipairs({"Garage", "Garasi", "HomeSpawn", "Spawn", "Porch"}) do
        local part = plot:FindFirstChild(name, true)
        if part and part:IsA("BasePart") then
            return part.Position + Vector3.new(0, 3, 0)
        end
    end
    return boundsPosition(plot)
end

local function markerPosition(name)
    return instancePosition(Workspace:FindFirstChild(name, true))
end

-- The *Position names are TownRemote place keys, not Workspace markers, so
-- they are usually not found. Fall back to a known anchor inside the area
-- folder (vendor stalls / shopkeeper NPC / building), then to the area's
-- bounding-box center.
local function areaPosition(folderName, anchorNames)
    local world = Workspace:FindFirstChild("World")
    local area = world and world:FindFirstChild(folderName)
    if not area then return nil end
    for _, name in ipairs(anchorNames or {}) do
        local anchor = area:FindFirstChild(name, true)
        local position = boundsPosition(anchor)
        if position then return position end
    end
    return boundsPosition(area)
end

local function grabCart()
    local cart = cartModel()
    local root = rootPart()
    if not cart or not root then return false end
    local data = cartData()
    if data and data.State == "Pushing" then return true end
    local pivot = cart:GetPivot()
    if (pivot.Position - root.Position).Magnitude > 12 then
        root.CFrame = CFrame.new(pivot.Position + Vector3.new(0, 3, 4), pivot.Position)
        task.wait(0.25)
    end
    for _, inst in ipairs(cart:GetDescendants()) do
        if inst:IsA("ProximityPrompt") and inst:GetAttribute("Kind") == "CartPush" then
            if fireproximityprompt then
                pcall(fireproximityprompt, inst)
            end
            break
        end
    end
    local deadline = os.clock() + 2
    while os.clock() < deadline do
        local current = cartData()
        if current and current.State == "Pushing" then return true end
        task.wait(0.1)
    end
    return false
end

-- Direct CFrame teleport, exactly like the Lapak/Streets buttons.
-- Returns (teleported, cartBrought); cartBrought is nil when bringCart is off.
local function teleportTo(position, bringCart, look)
    local root = rootPart()
    if not root or not position then return false, nil end
    local cartBrought = nil
    if bringCart then
        cartBrought = grabCart()
        root = rootPart()
        if not root then return false, cartBrought end
    end
    root.CFrame = CFrame.new(position, position + (look or root.CFrame.LookVector))
    task.wait(0.2)
    return true, cartBrought
end

local function runEscape()
    if Escaping or not S.AutoEscape or not Patrol then return end
    Escaping = true
    local patrol = Patrol
    EscapeStats.status = "Petugas datang, merapikan lapak"
    logHist("ESCAPE", "Petugas datang, mulai bereskan meja/lapak")
    notify("Auto Escape", "Petugas datang, lapak dirapikan otomatis")
    local stepGaps = {0.2, 1.3, 1.1}
    for step = 1, 3 do
        task.wait(stepGaps[step])
        if Patrol ~= patrol then break end
        if (patrol.Steps or 0) < step then
            ClientState.Send("PatrolRemote", "Step", {Step = step})
            logHist("ESCAPE", "Kirim Step " .. tostring(step) .. "/3 bereskan meja")
            EscapeStats.status = "Merapikan lapak " .. tostring(step) .. "/3"
        end
    end
    local deadline = os.clock() + 12
    while Patrol == patrol and not patrol.Packed and os.clock() < deadline do
        local steps = patrol.Steps or 0
        if steps < 3 then
            ClientState.Send("PatrolRemote", "Step", {Step = steps + 1})
        end
        task.wait(1.2)
    end
    if Patrol == patrol then
        EscapeStats.status = patrol.Packed and "Lapak rapi, kabur" or "Belum rapi, kabur juga"
        logHist("ESCAPE", EscapeStats.status .. " ke " .. tostring(S.EscapeTo))
        local target = nil
        if S.EscapeTo == "Home" then
            target = homePosition()
        end
        if not target and patrol.Center then
            local root = rootPart()
            local from = root and root.Position or patrol.Center
            local dir = (from - patrol.Center) * Vector3.new(1, 0, 1)
            if dir.Magnitude < 1 then dir = Vector3.new(1, 0, 0) end
            target = patrol.Center + dir.Unit * ((patrol.Radius or 24) + 35) + Vector3.new(0, 3, 0)
        end
        if target then
            teleportTo(target, S.EscapeBringCart)
            EscapeStats.last = "Kabur ke " .. tostring(S.EscapeTo) .. ", nunggu hasil petugas"
        else
            EscapeStats.last = "Target kabur tidak ketemu"
        end
    end
    local waitDeadline = os.clock() + 30
    while Patrol == patrol and os.clock() < waitDeadline do
        task.wait(0.25)
    end
    Escaping = false
    EscapeStats.status = "Idle"
end

local function teleportPlaces()
    local main = {
        {Name = "Home", Position = homePosition},
        {Name = "Pasar", Position = function() return markerPosition("MarketPosition") or areaPosition("Market", {"Vendors", "Meat"}) end},
        {Name = "Bengkel", Position = function() return markerPosition("BengkelPosition") or areaPosition("Bengkel", {"PakDarto", "Building", "Bays"}) end},
        {Name = "Toko Perabot", Position = function() return markerPosition("TokoPosition") or areaPosition("Toko", {"MasJoko", "Building", "Prompts"}) end},
    }
    local streets = {}
    local seen = {}
    local world = Workspace:FindFirstChild("World")
    local zones = world and world:FindFirstChild("StreetZones")
    if zones then
        for _, zone in ipairs(zones:GetChildren()) do
            local street = zone:GetAttribute("Street")
            if street and not seen[street] and zone:IsA("BasePart") then
                seen[street] = true
                local position = zone.Position + Vector3.new(0, 3, 0)
                streets[#streets + 1] = {Name = tostring(street), Position = function() return position end}
            end
        end
    end
    table.sort(streets, function(a, b) return a.Name < b.Name end)
    local lapak = {}
    local area = world and world:FindFirstChild("SellingArea")
    local slots = area and area:FindFirstChild("Slots")
    if slots then
        for _, slot in ipairs(slots:GetChildren()) do
            local pad = slot:FindFirstChild("Pad")
            if pad and pad:IsA("BasePart") then
                local position = pad.Position + Vector3.new(0, 3, 0)
                local number = slot.Name:match("%d+")
                lapak[#lapak + 1] = {Name = "Lapak " .. tostring(number or slot.Name), Position = function() return position end}
            end
        end
    end
    table.sort(lapak, function(a, b) return a.Name < b.Name end)
    return main, streets, lapak
end

-- Vendor NPC list (from the 2026-12-26 NPC scan). Market vendors live at
-- World.Market.Vendors.<VendorId> with a PromptPart ("Belanja", MaxDist 12)
-- and a VendorNPC standing behind it; the stand point is 4 studs in front
-- of the PromptPart, away from the NPC. Positions are resolved live so a
-- moved stall still works, with the scanned coordinates as fallback.
local function standPoint(promptPos, npcPos)
    local dir = (promptPos - npcPos) * Vector3.new(1, 0, 1)
    if dir.Magnitude < 0.1 then
        return promptPos
    end
    local stand = promptPos + dir.Unit * 4
    return Vector3.new(stand.X, promptPos.Y, stand.Z)
end

-- Scanned stand points (2026-12-26 NPC scan), shared by Teleport Vendor
-- and Auto Buy. The market may not be streamed to the client yet when a
-- buy run starts far away, so the live PromptPart lookup can miss even
-- though the NPC exists; the fallback gets the character there so the
-- area can render.
local MARKET_VENDOR_FALLBACKS = {
    Meat = Vector3.new(-252.60, 4.90, 136.00),
    Flour = Vector3.new(-252.60, 4.90, 178.00),
    Packaging = Vector3.new(-147.40, 4.90, 136.00),
    Sauce = Vector3.new(-147.40, 4.90, 178.00),
    Seafood = Vector3.new(-236.00, 4.90, 203.60),
    Spice = Vector3.new(-200.00, 4.90, 203.60),
}

-- Returns (position, source) where source is "live" when the streamed
-- PromptPart was found and "fallback" when the scanned coordinate was
-- used. Callers that only need the position can ignore the second value.
local function marketVendorPosition(vendorId, fallback)
    return function()
        local world = Workspace:FindFirstChild("World")
        local market = world and world:FindFirstChild("Market")
        local vendors = market and market:FindFirstChild("Vendors")
        local vendor = vendors and vendors:FindFirstChild(vendorId)
        local promptPart = vendor and vendor:FindFirstChild("PromptPart")
        local npc = vendor and vendor:FindFirstChild("VendorNPC")
        if promptPart and promptPart:IsA("BasePart") and npc and npc:IsA("Model") then
            local ok, pivot = pcall(function() return npc:GetPivot() end)
            if ok and pivot then
                return standPoint(promptPart.Position, pivot.Position), "live"
            end
        end
        if promptPart and promptPart:IsA("BasePart") then
            return promptPart.Position, "live"
        end
        if fallback then
            return fallback, "fallback"
        end
        return nil, nil
    end
end

local function counterVendorPosition(areaName, npcName, fallback)
    return function()
        local world = Workspace:FindFirstChild("World")
        local area = world and world:FindFirstChild(areaName)
        local prompts = area and area:FindFirstChild("Prompts")
        local counter = prompts and prompts:FindFirstChild("Counter")
        local npc = area and area:FindFirstChild(npcName)
        if counter and counter:IsA("BasePart") and npc and npc:IsA("Model") then
            local ok, pivot = pcall(function() return npc:GetPivot() end)
            if ok and pivot then
                return standPoint(counter.Position, pivot.Position)
            end
        end
        if counter and counter:IsA("BasePart") then
            return counter.Position
        end
        return fallback
    end
end

-- Generic NPC + prompt pair anywhere under Workspace.World (paths are
-- arrays of child names below World), stand point in front of the prompt.
local function npcPromptPosition(npcPath, promptPath, fallback)
    return function()
        local world = Workspace:FindFirstChild("World")
        local npc, promptPart = world, world
        for _, name in ipairs(npcPath) do
            npc = npc and npc:FindFirstChild(name)
        end
        for _, name in ipairs(promptPath) do
            promptPart = promptPart and promptPart:FindFirstChild(name)
        end
        if promptPart and promptPart:IsA("BasePart") and npc and npc:IsA("Model") then
            local ok, pivot = pcall(function() return npc:GetPivot() end)
            if ok and pivot then
                return standPoint(promptPart.Position, pivot.Position)
            end
        end
        if promptPart and promptPart:IsA("BasePart") then
            return promptPart.Position
        end
        if npc and npc:IsA("Model") then
            local ok, pivot = pcall(function() return npc:GetPivot() end)
            if ok and pivot then
                return pivot.Position + Vector3.new(0, 0, -4)
            end
        end
        return fallback
    end
end

local function vendorPlaces()
    local pasar = {
        {Name = "Pak Slamet - Meat", Position = marketVendorPosition("Meat", MARKET_VENDOR_FALLBACKS.Meat)},
        {Name = "Bu Tini - Flour", Position = marketVendorPosition("Flour", MARKET_VENDOR_FALLBACKS.Flour)},
        {Name = "Koh Aliong - Packaging", Position = marketVendorPosition("Packaging", MARKET_VENDOR_FALLBACKS.Packaging)},
        {Name = "Mbak Yuni - Sauce", Position = marketVendorPosition("Sauce", MARKET_VENDOR_FALLBACKS.Sauce)},
        {Name = "Cak Udin - Seafood", Position = marketVendorPosition("Seafood", MARKET_VENDOR_FALLBACKS.Seafood)},
        {Name = "Mbah Karto - Spice", Position = marketVendorPosition("Spice", MARKET_VENDOR_FALLBACKS.Spice)},
    }
    local lainnya = {
        {Name = "PakMakmur - Sembako", Position = counterVendorPosition("Sembako", "PakMakmur", Vector3.new(-108.05, 3.70, 28.95))},
        {Name = "MasJoko - Toko", Position = counterVendorPosition("Toko", "MasJoko", Vector3.new(171.18, 3.70, 21.31))},
        {Name = "Pak Rohim - Kios Ayam", Position = npcPromptPosition({"NPCs", "PakRohim"}, {"Ayam", "KiosAyam", "PromptPart"}, Vector3.new(-70.00, 3.00, 105.00))},
        {Name = "Bu Ijah - Pengumpul Bahan", Position = npcPromptPosition({"Neighborhood", "PublicPlaces", "PengepulBahan", "BuIjah"}, {"Neighborhood", "PublicPlaces", "PengepulBahan", "PromptPart"}, Vector3.new(-82.29, 4.20, 120.08))},
        {Name = "Pak Kardi - Pengumpul Ikan", Position = npcPromptPosition({"Neighborhood", "PublicPlaces", "Pengepul", "PakKardi"}, {"Neighborhood", "PublicPlaces", "Pengepul", "PromptPart"}, Vector3.new(-96.29, 4.20, 120.08))},
        {Name = "Mbah Sastro - Juru Resep", Position = npcPromptPosition({"Neighborhood", "PublicPlaces", "BalaiWarga", "MbahSastro"}, {"Neighborhood", "PublicPlaces", "BalaiWarga", "ScrollCorner", "PromptPart"}, Vector3.new(95.00, 5.60, -41.80))},
    }
    return pasar, lainnya
end

-- Auto Buy (mode Resep): plan = Need x batches - Inventory, grouped by
-- vendor. Buy contract from Andre's manual-buy log 2026-12-26 21:06:
--   Send("MarketRemote", "Buy", {Item = itemId, Vendor = vendorId, Amount = n})
--   -> MarketRemote "Purchased" {Item, Amount, Total}, then a StateRemote
--      Snapshot updates Inventory (capacity 60) and Cash.
local LastPurchased = nil
local BuyToggleObj = nil

local function setAutoBuyToggle(value)
    S.AutoBuy = value
    if BuyToggleObj then
        if type(BuyToggleObj.SetValue) == "function" then
            pcall(function() BuyToggleObj:SetValue(value) end)
        elseif type(BuyToggleObj.Set) == "function" then
            pcall(function() BuyToggleObj:Set(value) end)
        end
    end
end

local function buyPlan(recipe, batches)
    recipe = recipe or BuyRecipeByName[S.BuyRecipe]
    batches = batches or S.BuyBatches
    if not recipe or not recipe.RequiredIngredients then
        return nil, {}, 0
    end
    local data = ClientState and ClientState.Data
    local inventory = (data and data.Inventory) or {}
    local storage = (data and data.Storage) or {}
    local stockFolder = RS:FindFirstChild("MafiaPentol")
    stockFolder = stockFolder and stockFolder:FindFirstChild("MarketStock")
    local rows, total = {}, 0
    for item, perBatch in pairs(recipe.RequiredIngredients) do
        local need = perBatch * batches
        local have = (inventory[item] or 0) + (storage[item] or 0) -- tas + kulkas, sama seperti RecipeStatus
        local buy = math.max(0, need - have)
        local vendor = ItemVendor[item]
        local def = ItemDefs and ItemDefs.Get(item)
        local price = (def and def.BuyPrice) or 0
        total += buy * price
        rows[#rows + 1] = {
            Item = item, Need = need, Have = have, Buy = buy,
            VendorId = vendor and vendor.Id or nil,
            VendorName = vendor and vendor.Name or "Tidak dijual di pasar",
            VendorOrder = vendor and vendor.Order or 99,
            Price = price, Cost = buy * price,
            Stock = stockFolder and stockFolder:GetAttribute(item) or nil,
        }
    end
    table.sort(rows, function(a, b)
        if a.VendorOrder ~= b.VendorOrder then return a.VendorOrder < b.VendorOrder end
        return a.Item < b.Item
    end)
    return recipe, rows, total
end

local function inventoryCount(item)
    local data = ClientState and ClientState.Data
    return (data and data.Inventory and data.Inventory[item]) or 0
end

-- One purchase, chunked at the game's MaxPerPurchase 50. Success is only
-- counted when the server answers "Purchased" for this item or the
-- inventory actually grows; one retry, then it reports failure.
local function buyOne(row, shouldContinue)
    local remaining = row.Buy
    while remaining > 0 do
        if shouldContinue and not shouldContinue() then return false, "dihentikan" end
        local amount = math.min(remaining, 50)
        local ok = false
        for _ = 1, 2 do
            local before = inventoryCount(row.Item)
            LastPurchased = nil
            ClientState.Send("MarketRemote", "Buy", {Item = row.Item, Vendor = row.VendorId, Amount = amount})
            local deadline = os.clock() + 3
            while os.clock() < deadline do
                if LastPurchased and LastPurchased.Item == row.Item then
                    ok = true
                    break
                end
                if inventoryCount(row.Item) >= before + amount then
                    ok = true
                    break
                end
                task.wait(0.1)
            end
            if ok then break end
            task.wait(0.5)
        end
        if not ok then
            logHist("BUY", "Beli " .. row.Item .. " x" .. tostring(amount) .. " GAGAL, server tidak menjawab Purchased")
            return false, "server tidak menjawab Purchased"
        end
        BuyStats.bought += amount
        BuyStats.spent += amount * row.Price
        logHist("BUY", "Beli " .. row.Item .. " x" .. tostring(amount) .. " di " .. tostring(row.VendorName) .. " (" .. rupiah(amount * row.Price) .. ")")
        remaining -= amount
        task.wait(0.25)
    end
    return true
end


-- Fridge of the player's own plot (plot number changes per session, so
-- resolve via OwnerUserId, never hardcode). Store contract from Andre's
-- manual log 2026-12-26 21:17: Send("InventoryRemote", "DepositGroceries")
-- with no payload moves all grocery ingredients Inventory -> Storage.
local function fridgePosition()
    local plot = ownPlot()
    local stations = plot and plot:FindFirstChild("Stations")
    local rack = stations and stations:FindFirstChild("StorageRack")
    if not rack then return nil end
    local promptPart = rack:FindFirstChild("PromptPart")
    if promptPart and promptPart:IsA("BasePart") then
        return promptPart.Position
    end
    local ok, pivot = pcall(function() return rack:GetPivot() end)
    return ok and pivot and pivot.Position or nil
end

local function storageTotal()
    local data = ClientState and ClientState.Data
    local total = 0
    for _, count in pairs((data and data.Storage) or {}) do total += count end
    return total
end

local function storeToFridge(force)
    if (not force and not S.BuyStoreFridge) or BuyStats.bought <= 0 then return nil end
    local position = fridgePosition()
    if not position then
        return "kulkas tidak ketemu, bahan tetap di tas"
    end
    BuyStats.status = "Simpan ke kulkas"
    teleportTo(position + Vector3.new(0, 2, 0), S.TeleportBringCart)
    task.wait(0.5)
    local before = storageTotal()
    ClientState.Send("InventoryRemote", "DepositGroceries")
    local deadline = os.clock() + 3
    while os.clock() < deadline do
        if storageTotal() > before then
            logHist("BUY", "Simpan kulkas +" .. tostring(storageTotal() - before) .. " bahan")
            return "tersimpan di kulkas (+" .. tostring(storageTotal() - before) .. ")"
        end
        task.wait(0.1)
    end
    return "simpan kulkas tidak terkonfirmasi, cek tas/kulkas"
end

-- opts: {label, shouldContinue, storeFridge, returnHome}
-- Returns true when ingredients are ready (bought or already enough).
local function buyRunInner(recipe, batches, opts)
    opts = opts or {}
    local label = opts.label or "Auto Buy"
    local shouldContinue = opts.shouldContinue or function() return S.AutoBuy end
    if BuyStats.running then return false, "belanja lain sedang berjalan" end
    if not ClientState then
        BuyStats.status = "Data game belum termuat"
        return false, BuyStats.status
    end
    local _, rows, total = buyPlan(recipe, batches)
    local toBuy, buyUnits = {}, 0
    for _, row in ipairs(rows) do
        if row.Buy > 0 then
            if not row.VendorId then
                BuyStats.status = row.Item .. " tidak dijual di pasar"
                BuyStats.last = "Belanja dibatalkan, cari bahan itu dari sumber lain"
                notify(label, BuyStats.status)
                return false, BuyStats.status
            end
            toBuy[#toBuy + 1] = row
            buyUnits += row.Buy
        end
    end
    if #toBuy == 0 then
        BuyStats.status = "Bahan sudah cukup"
        BuyStats.last = "Tidak ada yang perlu dibeli"
        if not opts.quietEnough then notify(label, "Bahan sudah cukup, tidak perlu belanja") end
        return true, "Bahan sudah cukup"
    end
    local data = ClientState.Data or {}
    local cash = data.Cash or 0
    if cash < total then
        BuyStats.status = "Uang kurang"
        BuyStats.last = "Butuh " .. rupiah(total) .. ", punya " .. rupiah(cash)
        notify(label, BuyStats.last)
        return false, "Uang kurang: " .. BuyStats.last
    end
    local invUsed = 0
    for _, count in pairs(data.Inventory or {}) do invUsed += count end
    local invCap = data.InventoryCapacity or 60
    if invUsed + buyUnits > invCap then
        BuyStats.status = "Inventory tidak muat"
        BuyStats.last = "Isi " .. tostring(invUsed) .. "/" .. tostring(invCap) .. ", mau beli " .. tostring(buyUnits) .. " item"
        notify(label, BuyStats.last)
        return false, "Inventory tidak muat: " .. BuyStats.last
    end

    logHist("BUY", label .. " mulai belanja " .. tostring(buyUnits) .. " item, total " .. rupiah(total))
    BuyStats.running = true
    BuyStats.bought = 0
    BuyStats.spent = 0
    local vendors, seen = {}, {}
    for _, row in ipairs(toBuy) do
        if not seen[row.VendorId] then
            seen[row.VendorId] = true
            vendors[#vendors + 1] = row
        end
    end
    BuyStats.route = vendors
    local failed = nil
    for index, firstRow in ipairs(vendors) do
        if not shouldContinue() then failed = "dihentikan" break end
        BuyStats.routeIndex = index
        local resolveVendor = marketVendorPosition(firstRow.VendorId, MARKET_VENDOR_FALLBACKS[firstRow.VendorId])
        local position, positionSource = resolveVendor()
        if not position then
            failed = "posisi " .. firstRow.VendorName .. " tidak ketemu (VendorId " .. tostring(firstRow.VendorId) .. " tidak ada di koordinat cadangan)"
            logHist("BUY", label .. " " .. failed)
            break
        end
        BuyStats.status = "Ke " .. firstRow.VendorName .. " (" .. tostring(index) .. "/" .. tostring(#vendors) .. ")"
        if positionSource == "fallback" then
            logHist("BUY", "Posisi live " .. firstRow.VendorName .. " belum ter-render, pakai koordinat cadangan " .. tostring(position))
        end
        teleportTo(position, S.TeleportBringCart)
        task.wait(0.5)
        if positionSource == "fallback" then
            -- Give the market time to stream in, then snap to the live
            -- stand point if it appears. Buying proceeds from the
            -- fallback point either way; the server reply decides.
            local deadline = os.clock() + 3
            while os.clock() < deadline and shouldContinue() do
                local livePosition, liveSource = resolveVendor()
                if liveSource == "live" and livePosition then
                    logHist("BUY", "Area " .. firstRow.VendorName .. " sudah ter-render, posisi live ketemu")
                    if (livePosition - position).Magnitude > 1 then
                        teleportTo(livePosition, S.TeleportBringCart)
                    end
                    break
                end
                task.wait(0.25)
            end
        end
        for _, row in ipairs(toBuy) do
            if row.VendorId == firstRow.VendorId then
                BuyStats.status = "Beli " .. row.Item .. " x" .. tostring(row.Buy) .. " di " .. row.VendorName
                local ok, why = buyOne(row, shouldContinue)
                if not ok then
                    failed = row.Item .. ": " .. tostring(why)
                    break
                end
                BuyStats.last = "Terbeli " .. row.Item .. " x" .. tostring(row.Buy)
            end
        end
        if failed then break end
    end
    local stored = nil
    if shouldContinue() then
        stored = storeToFridge(opts.storeFridge)
    end
    BuyStats.running = false
    if failed then
        BuyStats.status = "Belanja berhenti"
        BuyStats.last = failed .. " (sudah terbeli " .. tostring(BuyStats.bought) .. " item, " .. rupiah(BuyStats.spent) .. ")"
        if stored then BuyStats.last ..= ", " .. stored end
        notify(label, BuyStats.last)
        logHist("BUY", label .. " berhenti: " .. BuyStats.last)
        return false, failed
    end
    BuyStats.status = "Belanja selesai"
    BuyStats.last = "Terbeli " .. tostring(BuyStats.bought) .. " item, total " .. rupiah(BuyStats.spent)
    if stored then BuyStats.last ..= ", " .. stored end
    notify(label, BuyStats.last)
    logHist("BUY", label .. " selesai: " .. BuyStats.last)
    if (opts.returnHome == nil and S.BuyReturnHome or opts.returnHome) and not stored then
        local home = homePosition()
        if home then teleportTo(home, S.TeleportBringCart) end
    end
    return true, BuyStats.last
end

local function buyRun()
    if BuyStats.running then return end
    buyRunInner()
    setAutoBuyToggle(false)
end

local function stationPrompt(stationName)
    local plot = ownPlot()
    local stations = plot and plot:FindFirstChild("Stations")
    local station = stations and stations:FindFirstChild(stationName)
    if not station then return nil, nil end
    for _, inst in ipairs(station:GetDescendants()) do
        if inst:IsA("ProximityPrompt") and inst:GetAttribute("Kind") == "Station" then
            return inst, station
        end
    end
    return nil, station
end

local function triggerStation(stationName)
    local prompt, station = stationPrompt(stationName)
    if S.CookTeleport and station then
        local character = LP.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if root then
            local pivot = station:GetPivot()
            root.CFrame = CFrame.new(pivot.Position + Vector3.new(0, 3, 0), pivot.Position)
            task.wait(0.1)
        end
    end
    if prompt then
        if fireproximityprompt then
            pcall(fireproximityprompt, prompt)
            return true
        end
        local vim = game:GetService("VirtualInputManager")
        pcall(function()
            vim:SendKeyEvent(true, Enum.KeyCode.E, false, game)
            task.wait(prompt.HoldDuration + 0.15)
            vim:SendKeyEvent(false, Enum.KeyCode.E, false, game)
        end)
        return true
    end
    return false
end

local function jobAdvanced(lane, step, recipeId)
    local entry = findJob(recipeId)
    if not entry then return true end
    if entry.Lane ~= lane then return true end
    return entry.Job.Step ~= step or entry.Job.Phase == "Ready" or entry.Job.Phase == "Cooking"
end

local function cookStage(entry, recipe, stats, enabledKey)
    local job = entry.Job
    local stage = recipe.Stages[job.Step]
    if not stage then return false end
    local stageDef = CookingDefs and CookingDefs.Stages[stage.Id]
    local stageTime = (stageDef and stageDef.Time) or stage.Time or 4
    stats.status = recipe.DisplayName .. " stage " .. tostring(job.Step) .. "/" .. tostring(#recipe.Stages) .. " " .. tostring(stage.Id)
    StageEvent = nil
    local triggeredAt = os.clock()
    if not triggerStation(stage.Station) then
        stats.last = "Station prompt not found: " .. tostring(stage.Station)
        task.wait(1)
        return false
    end
    local stageDeadline = os.clock() + 3
    while H.alive and S[enabledKey] and not StageEvent and os.clock() < stageDeadline and not jobAdvanced(entry.Lane, job.Step, recipe.RecipeId) do
        task.wait(0.05)
    end
    if jobAdvanced(entry.Lane, job.Step, recipe.RecipeId) then
        return true
    end
    local openedAt = StageEvent and StageEvent.At or triggeredAt
    local firstTry = openedAt + stageTime * math.clamp(S.CookStagePercent, 30, 100) / 100
    while H.alive and S[enabledKey] and os.clock() < firstTry do
        task.wait(0.05)
    end
    if not S[enabledKey] then return false end
    ClientState.Send("ProductionRemote", "Finish", {Step = job.Step, Score = S.CookScore / 100, Lane = entry.Lane})
    local deadline = os.clock() + 1
    while H.alive and os.clock() < deadline and not jobAdvanced(entry.Lane, job.Step, recipe.RecipeId) do
        task.wait(0.05)
    end
    if jobAdvanced(entry.Lane, job.Step, recipe.RecipeId) then
        return true
    end
    while H.alive and S[enabledKey] and os.clock() - openedAt < stageTime + 0.1 do
        task.wait(0.05)
    end
    if not S[enabledKey] then return false end
    ClientState.Send("ProductionRemote", "Finish", {Step = job.Step, Score = S.CookScore / 100, Lane = entry.Lane})
    deadline = os.clock() + 3
    while H.alive and os.clock() < deadline and not jobAdvanced(entry.Lane, job.Step, recipe.RecipeId) do
        task.wait(0.05)
    end
    if not jobAdvanced(entry.Lane, job.Step, recipe.RecipeId) then
        stats.last = "Stage " .. tostring(stage.Id) .. " did not advance, check station and plot"
        task.wait(1)
        return false
    end
    return true
end


local CookToggleObj = nil
local CookAutoBuyToggleObj = nil
local SauceAutoBuyToggleObj = nil
local CookAutoBuySyncing = false
local function setCookAutoBuy(v)
    S.CookAutoBuy = v
    if CookAutoBuySyncing then return end
    CookAutoBuySyncing = true
    if CookAutoBuyToggleObj then pcall(function() CookAutoBuyToggleObj:SetValue(v) end) end
    if SauceAutoBuyToggleObj then pcall(function() SauceAutoBuyToggleObj:SetValue(v) end) end
    CookAutoBuySyncing = false
end
local SauceToggleObj = nil

local function setToggleObj(obj, value)
    if obj then
        if type(obj.SetValue) == "function" then
            pcall(function() obj:SetValue(value) end)
        elseif type(obj.Set) == "function" then
            pcall(function() obj:Set(value) end)
        end
    end
end

-- Food and Saus are manual and mutually exclusive (different stations):
-- turning one ON turns the other OFF, visibly in the UI.
local ToggleSyncing = false
local function setAutoCookToggle(value)
    if ToggleSyncing then S.AutoCook = value return end
    ToggleSyncing = true
    S.AutoCook = value
    setToggleObj(CookToggleObj, value)
    ToggleSyncing = false
    if value then CookStats.runBatches = 0 end
    if value and S.AutoSauce then
        S.AutoSauce = false
        setToggleObj(SauceToggleObj, false)
        SauceStats.status = "Idle"
    end
end

local function setAutoSauceToggle(value)
    if ToggleSyncing then S.AutoSauce = value return end
    ToggleSyncing = true
    S.AutoSauce = value
    setToggleObj(SauceToggleObj, value)
    ToggleSyncing = false
    if value then SauceStats.runBatches = 0 end
    if value and S.AutoCook then
        S.AutoCook = false
        setToggleObj(CookToggleObj, false)
        CookStats.status = "Idle"
    end
end

local function bagUsed()
    local data = ClientState and ClientState.Data
    local used = 0
    for _, count in pairs((data and data.Inventory) or {}) do used += count end
    return used, (data and data.InventoryCapacity) or 60
end

-- Returns true (and switches Auto Cook OFF) when the bag cannot take
-- `incoming` more items, so a full bag stops the collect loop instead of
-- retrying forever against the game's "Tas penuh" warning.
local function stopIfBagFull(incoming, stats, setToggle, label)
    if not S.CookStopBagFull then return false end
    local used, capacity = bagUsed()
    if used + (incoming or 0) <= capacity then return false end
    stats.status = "Tas penuh (" .. tostring(used) .. "/" .. tostring(capacity) .. "), " .. label .. " berhenti"
    stats.last = "Simpan ke kulkas atau muat ke gerobak, lalu nyalakan lagi"
    notify(label, stats.status)
    setToggle(false)
    return true
end

-- One cook engine, two manual modes. Food owns the Main/Main2 lanes,
-- Saus owns the Sauce lane (contract from Andre's sauce log 2026-12-26
-- 22:44: Start {Recipe="SausSambal", Batches=1} -> Started Lane="Sauce",
-- stages Crush/Stir/Racik at SauceStation, Finish {Step, Score,
-- Lane="Sauce"}; after the last Finish the sauce lands straight in
-- Inventory, no Ready/collect phase). Only the enabled mode runs.
local function cookCycleMode(mode)
    local isSauce = mode == "Saus"
    local stats = isSauce and SauceStats or CookStats
    local label = isSauce and "Auto Saus" or "Auto Cook"
    local lanes = isSauce and {Sauce = true} or {Main = true, Main2 = true}
    local setToggle = isSauce and setAutoSauceToggle or setAutoCookToggle
    local data = ClientState and ClientState.Data
    if not data or not data.Production then
        stats.status = "Waiting for game data"
        task.wait(1)
        return
    end
    local entry = findJob(nil, lanes)
    if not entry then
        local recipeName = isSauce and S.SauceRecipe or S.CookRecipe
        local recipe = isSauce and SauceByName[recipeName] or RecipeByName[recipeName]
        if not recipe then
            stats.status = "Recipe not found: " .. tostring(recipeName)
            task.wait(2)
            return
        end
        local target = isSauce and S.SauceTarget or S.CookTarget
        if target > 0 then
            local inCart = isSauce
                and ((data.Cart and data.Cart.Sauces and data.Cart.Sauces[recipe.RecipeId]) or 0)
                or ((data.Cart and data.Cart.Stock and data.Cart.Stock[recipe.RecipeId]) or 0)
            local have = inCart + ((data.Inventory and data.Inventory[recipe.RecipeId]) or 0)
            if have >= target then
                stats.status = "Target reached: " .. tostring(have) .. " " .. recipe.DisplayName
                if stats.lastTargetLog ~= stats.status then
                    stats.lastTargetLog = stats.status
                    logHist("COOK", label .. " " .. stats.status)
                end
                task.wait(2)
                return
            end
        end
        local sliderBatches = isSauce and S.SauceBatches or S.CookBatches
        -- Batches = total batches to cook this run, then stop. Only the
        -- explicit Repeat toggle cooks past that total. Auto Loop sets
        -- Repeat + Stop At Stock itself, so it is unaffected.
        if not S.CookRepeat and stats.runBatches >= sliderBatches then
            stats.status = "Selesai " .. tostring(stats.runBatches) .. " batch " .. recipe.DisplayName
            logHist("COOK", label .. " " .. stats.status .. ", berhenti")
            notify(label, stats.status)
            setToggle(false)
            task.wait(1)
            return
        end
        local batches = math.clamp(sliderBatches, 1, data.Production.MaxBatches or 1)
        if not S.CookRepeat then
            batches = math.min(batches, sliderBatches - stats.runBatches)
        end
        if RecipeStatus then
            local state, missing = RecipeStatus.Get(data, recipe, batches)
            if state ~= "Ready" then
                -- Auto Buy Bahan: purchase the shortage for the full
                -- Batches Per Cook setting first, then cook next cycle.
                if S.CookAutoBuy and not BuyStats.running then
                    local _, rows, totalCost = buyPlan(recipe, sliderBatches)
                    local shortage, signature = {}, {}
                    for _, row in ipairs(rows) do
                        if row.Buy > 0 then
                            shortage[#shortage + 1] = row.Item .. " x" .. tostring(row.Buy)
                            signature[#signature + 1] = row.Item .. "=" .. tostring(row.Buy)
                        end
                    end
                    if #shortage > 0 then
                        local sig = recipe.RecipeId .. "|" .. tostring(sliderBatches) .. "|" .. table.concat(signature, ",")
                        if stats.lastBuySignature == sig then
                            stats.last = "Bahan masih kurang setelah belanja: " .. table.concat(shortage, ", ")
                            stats.status = stats.last
                            logHist("COOK", label .. " berhenti, " .. stats.last)
                            notify(label, stats.last)
                            setToggle(false)
                            task.wait(1)
                            return
                        end
                        stats.lastBuySignature = sig
                        stats.status = "Belanja bahan " .. recipe.DisplayName .. " x" .. tostring(sliderBatches) .. " batch: " .. table.concat(shortage, ", ")
                        logHist("COOK", stats.status .. " (" .. rupiah(totalCost) .. ")")
                        local okBuy, whyBuy = buyRunInner(recipe, sliderBatches, {
                            label = label,
                            shouldContinue = function() return isSauce and S.AutoSauce or S.AutoCook end,
                            storeFridge = true,
                            returnHome = false,
                            quietEnough = true,
                        })
                        if not okBuy then
                            stats.last = "Auto Buy Bahan gagal: " .. tostring(whyBuy)
                            stats.status = stats.last
                            logHist("COOK", stats.last)
                            setToggle(false)
                            task.wait(1)
                            return
                        end
                        stats.status = "Bahan cukup, mulai masak " .. recipe.DisplayName
                        logHist("COOK", stats.status)
                        task.wait(0.5)
                        return
                    end
                end
                stats.status = recipe.DisplayName .. ": " .. tostring(state) .. (missing and (" " .. tostring(missing)) or "")
                task.wait(2)
                return
            end
        end
        stats.lastBuySignature = nil
        if stopIfBagFull((recipe.OutputQuantity or 0) * batches, stats, setToggle, label) then
            task.wait(1)
            return
        end
        local firstStation = recipe.Stages and recipe.Stages[1] and recipe.Stages[1].Station
        stats.status = "Starting " .. recipe.DisplayName .. " x" .. tostring(batches) .. " batch"
        logHist("COOK", label .. " mulai " .. recipe.DisplayName .. " x" .. tostring(batches) .. " batch (progres " .. tostring(stats.runBatches) .. "/" .. tostring(sliderBatches) .. ", MaxBatches dapur=" .. tostring(data.Production.MaxBatches) .. ")")
        if S.CookTeleport and firstStation then
            triggerStation(firstStation)
            task.wait(0.4)
        end
        ClientState.Send("ProductionRemote", "Start", {Recipe = recipe.RecipeId, Batches = batches})
        local deadline = os.clock() + 4
        while H.alive and os.clock() < deadline and not findJob(recipe.RecipeId, lanes) do
            task.wait(0.15)
        end
        entry = findJob(recipe.RecipeId, lanes)
        if not entry then
            stats.last = "Start rejected for " .. recipe.DisplayName .. ", stand at your kitchen plot"
            logHist("COOK", label .. " Start DITOLAK " .. recipe.DisplayName)
            stats.status = stats.last
            task.wait(3)
            return
        end
        stats.batches += batches
        stats.pendingBatches = batches
    end
    local recipe = isSauce and (SauceDefs and SauceDefs.Get(entry.Job.RecipeId))
        or (RecipeDefs and RecipeDefs.Get(entry.Job.RecipeId))
    if not recipe then
        stats.status = "Unknown recipe in production"
        task.wait(2)
        return
    end
    if entry.Job.Phase == "Ready" then
        if stopIfBagFull(entry.Job.Remaining or recipe.OutputQuantity or 0, stats, setToggle, label) then
            task.wait(1)
            return
        end
        local stage = recipe.Stages and recipe.Stages[entry.Job.Step]
        stats.status = "Collecting " .. recipe.DisplayName
        if stage and triggerStation(stage.Station) then
            local deadline = os.clock() + 4
            while H.alive and os.clock() < deadline and findJob(recipe.RecipeId, lanes) do
                task.wait(0.15)
            end
        end
        if not findJob(recipe.RecipeId, lanes) then
            stats.cooked += 1
            stats.last = "Cooked " .. recipe.DisplayName
            logHist("COOK", label .. " selesai+ambil " .. recipe.DisplayName .. " (total sesi " .. tostring(stats.cooked) .. ")")
            notify(label, stats.last)
            stats.status = "Idle"
            stats.runBatches += stats.pendingBatches
            stats.pendingBatches = 0
            if not S.CookRepeat and stats.runBatches >= (isSauce and S.SauceBatches or S.CookBatches) then
                stats.status = "Selesai " .. tostring(stats.runBatches) .. " batch"
                logHist("COOK", label .. " " .. stats.status .. ", berhenti")
                setToggle(false)
            end
        else
            stats.last = "Collect did not clear " .. recipe.DisplayName
            logHist("COOK", label .. " ambil hasil GAGAL " .. recipe.DisplayName)
            task.wait(2)
        end
        return
    end
    if entry.Job.Phase == "Cooking" then
        stats.status = recipe.DisplayName .. " is cooking, waiting"
        task.wait(1)
        return
    end
    local wasLastStep = recipe.Stages and entry.Job.Step >= #recipe.Stages
    cookStage(entry, recipe, stats, isSauce and "AutoSauce" or "AutoCook")
    -- Sauce has no Ready phase: the last Finish puts it in the bag.
    if wasLastStep and not findJob(recipe.RecipeId, lanes) then
        stats.cooked += 1
        stats.last = "Cooked " .. recipe.DisplayName
        logHist("COOK", label .. " selesai " .. recipe.DisplayName .. " (total sesi " .. tostring(stats.cooked) .. ")")
        notify(label, stats.last)
        stats.status = "Idle"
        stats.runBatches += stats.pendingBatches
        stats.pendingBatches = 0
        if not S.CookRepeat and stats.runBatches >= (isSauce and S.SauceBatches or S.CookBatches) then
            stats.status = "Selesai " .. tostring(stats.runBatches) .. " batch"
            logHist("COOK", label .. " " .. stats.status .. ", berhenti")
            setToggle(false)
        end
    end
end


-- Auto Fishing. Spot marked by Andre 2026-12-26 23:13 (TitikPosisi P):
-- pos (309.26, 4.55, -190.89), facing (0.90, 0, -0.43) toward the water.
-- Contract from Andre's manual log 2026-12-26 23:14:
--   Send FishingRemote "Cast" {Target = Vector3 water point ~18 studs ahead}
--   <- "Cast" {Spot = "KolamPancing", Bite = seconds until bite}
--   Send "Hook" (no payload) after the bite
--   <- "Hooked" {Id, Length, Rarity, Speed}
--   Send "Catch" {Success = true} after the fight (~10s manual)
--   <- "Caught" {Spot, Amount, Id, Length, Best, New}; fish lands in Inventory.
-- Spots marked by Andre with TitikPosisi (pos + facing toward water).
-- Teleport is separate from Auto Memancing (Andre, 2026-12-27):
-- Auto Memancing fishes where you stand, the Spot menu only teleports.
-- 6 official spots from FishDefinitions (data baru Andre, 2026-12-28).
-- Marked Pos/Look (Andre's TitikPosisi) win where we have them; the
-- rest resolve live from World.Mancing.Zones parts named by spot Id.
local FishSpots = {
    {Id = "KolamPancing", Name = "Kolam Pancing", Pos = Vector3.new(309.26, 4.55, -190.89), Look = Vector3.new(0.90, 0, -0.43)},
    {Id = "LembahKali", Name = "Kali Lembah"},
    {Id = "KaliSawah", Name = "Kali Sawah"},
    {Id = "TelagaBiru", Name = "Telaga Biru (Puncak Sari)", Pos = Vector3.new(984.33, 16.05, 1000.57), Look = Vector3.new(0.99, 0, 0.13)},
    {Id = "PantaiSelatan", Name = "Pantai Selatan", Pos = Vector3.new(-63.79, 4.50, 1602.09), Look = Vector3.new(-0.05, 0, 1.00)},
    {Id = "KarangSelatan", Name = "Karang Selatan"},
}

-- Stand at the zone edge nearest the character, facing the zone
-- centre (the water), so Cast 18 studs ahead lands inside the zone.
local function fishZoneStand(spot, root)
    local world = Workspace:FindFirstChild("World")
    local mancing = world and world:FindFirstChild("Mancing")
    local zones = mancing and mancing:FindFirstChild("Zones")
    local zone = zones and zones:FindFirstChild(spot.Id)
    if not zone or not zone:IsA("BasePart") then return nil, nil end
    local localPos = zone.CFrame:PointToObjectSpace(root.Position)
    local edgeLocal = Vector3.new(
        math.clamp(localPos.X, -zone.Size.X / 2, zone.Size.X / 2),
        0,
        math.clamp(localPos.Z, -zone.Size.Z / 2, zone.Size.Z / 2))
    local edge = zone.CFrame:PointToWorldSpace(edgeLocal)
    local center = zone.Position
    local toCenter = Vector3.new(center.X - edge.X, 0, center.Z - edge.Z)
    local look = toCenter.Magnitude > 0.1 and toCenter.Unit or Vector3.new(0, 0, -1)
    local waterY = zone:GetAttribute("WaterY") or center.Y
    local stand = Vector3.new(edge.X, waterY, edge.Z) + look * 2
    return stand, look
end
local FishSpotNames = {}
for _, spot in ipairs(FishSpots) do FishSpotNames[#FishSpotNames + 1] = spot.Name end
local FishToggleObj = nil
local SellToggleObj = nil
local SellingFish = false

local function teleportToFishSpot()
    local character = LP.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        notify("Fishing", "Karakter tidak ketemu")
        return
    end
    for _, spot in ipairs(FishSpots) do
        if spot.Name == S.FishSpot then
            local pos, look = spot.Pos, spot.Look
            if not pos then
                pos, look = fishZoneStand(spot, root)
            end
            if not pos then
                FishStats.last = "Zona spot " .. spot.Name .. " tidak ketemu di World.Mancing.Zones"
                logHist("FISH", FishStats.last)
                notify("Fishing", FishStats.last)
                return
            end
            root.CFrame = CFrame.new(pos + Vector3.new(0, 2, 0), pos + look)
            FishStats.status = "Teleport ke " .. spot.Name
            FishStats.last = "Di spot " .. spot.Name .. ", nyalakan Auto Memancing"
            logHist("FISH", string.format("Teleport ke spot %s (%.1f, %.1f, %.1f)", spot.Name, pos.X, pos.Y, pos.Z))
            notify("Fishing", FishStats.last)
            return
        end
    end
end

local function setAutoFishToggle(value)
    S.AutoFish = value
    if FishToggleObj then
        if type(FishToggleObj.SetValue) == "function" then
            pcall(function() FishToggleObj:SetValue(value) end)
        elseif type(FishToggleObj.Set) == "function" then
            pcall(function() FishToggleObj:Set(value) end)
        end
    end
end

local function fishWaitEvent(action, timeout)
    local deadline = os.clock() + timeout
    while H.alive and S.AutoFish and os.clock() < deadline do
        if FishEvent and FishEvent.Action == action then
            local payload = FishEvent.Payload
            FishEvent = nil
            return payload
        end
        task.wait(0.1)
    end
    return nil
end

local function setAutoSellToggle(value)
    S.FishAutoSell = value
    if SellToggleObj then
        if type(SellToggleObj.SetValue) == "function" then
            pcall(function() SellToggleObj:SetValue(value) end)
        end
        if type(SellToggleObj.Set) == "function" then
            pcall(function() SellToggleObj:Set(value) end)
        end
        pcall(function() SellToggleObj.Value = value end)
    end
    logHist("FISH", "Toggle Auto Sell -> " .. tostring(value))
end

-- Auto Sell (Andre, 2026-12-27): toggle ON immediately teleports to
-- Pak Kardi and sells all fish, no waiting for a full bag. Toggle
-- turns itself OFF when done. Contract: Sell {All=true} -> Sold.
local function sellAllFish()
    if SellingFish then return end
    SellingFish = true
    local character = LP.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root or not ClientState then
        FishStats.last = "Karakter/data tidak ketemu, jual dibatalkan"
        notify("Auto Sell", FishStats.last)
        SellingFish = false
        setAutoSellToggle(false)
        return
    end
    if S.AutoFish then setAutoFishToggle(false) end
    FishStats.status = "Teleport ke Pak Kardi buat jual ikan"
    -- npcPromptPosition returns a resolver function (for teleport
    -- buttons); call it to get the actual Vector3.
    local kardiPos = npcPromptPosition(
        {"Neighborhood", "PublicPlaces", "Pengepul", "PakKardi"},
        {"Neighborhood", "PublicPlaces", "Pengepul", "PromptPart"},
        Vector3.new(-96.29, 4.20, 120.08))()
    if typeof(kardiPos) ~= "Vector3" then
        kardiPos = Vector3.new(-96.29, 4.20, 120.08)
    end
    root.CFrame = CFrame.new(kardiPos + Vector3.new(0, 2, 0))
    task.wait(0.6)
    FishEvent = nil
    FishStats.status = "Menjual semua ikan ke Pak Kardi"
    logHist("FISH", "Auto Sell: kirim Sell All ke Pak Kardi")
    ClientState.Send("FishingRemote", "Sell", {All = true})
    local deadline = os.clock() + 5
    local sold = nil
    while H.alive and os.clock() < deadline do
        if FishEvent and FishEvent.Action == "Sold" then
            sold = FishEvent.Payload
            FishEvent = nil
            break
        end
        task.wait(0.1)
    end
    if sold then
        FishStats.last = "Terjual " .. tostring(sold.Pieces) .. " ikan (+" .. rupiah(sold.Total or 0) .. ")"
        logHist("FISH", "Auto Sell: " .. FishStats.last)
    else
        FishStats.last = "Jual ikan tidak terkonfirmasi, cek tas (kuota harian habis?)"
        logHist("FISH", "Auto Sell: " .. FishStats.last)
    end
    FishStats.status = FishStats.last
    notify("Auto Sell", FishStats.last)
    SellingFish = false
    setAutoSellToggle(false)
end

-- Rod bonus (FishingRods) raises reel ease + rare-fish chance; fish
-- max length (FishDefinitions) tells how big this catch is for its
-- species. Both feed the adaptive fight time below: Andre's log
-- 2026-12-27 showed max-length IkanMas (40cm/34cm, speed 1.5) failing
-- at the fixed 10s pull while a 35cm Gurame landed.
local RodBonus = {
    Sederhana = 0.05, Bambu = 0.075, Kristal = 0.1,
    Angin = 0.125, LautDalam = 0.15,
}
local FishMaxLength = {
    IkanNila = 32, IkanMujair = 28, IkanLele = 45, IkanMas = 40,
    IkanBandeng = 45, IkanPatin = 60, IkanBawal = 35, Ikan = 90,
    UdangGalah = 28, IkanGurame = 55, IkanGabus = 70, Belut = 80,
    Lobster = 34, Sidat = 100, IkanDewa = 80,
}

local function currentRod()
    local data = ClientState and ClientState.Data
    local rodId = data and data.Fishing and data.Fishing.Rod
    if type(rodId) ~= "string" or not RodBonus[rodId] then
        return "Sederhana?", 0.05
    end
    return rodId, RodBonus[rodId]
end

-- Adaptive fight time: never shorter than Andre's slider, extended
-- for faster / bigger-for-species fish, shortened by rod bonus.
-- Static formula, not yet proven in game; the FISH log records every
-- input so the next failure shows exactly what was sent.
local function adaptiveFightTime(hooked, rodBonus)
    local speed = tonumber(hooked.Speed) or 1
    local length = tonumber(hooked.Length) or 0
    local maxLength = FishMaxLength[hooked.Id] or math.max(length, 1)
    local ratio = math.clamp(length / maxLength, 0, 1)
    local computed = (6 + speed * 2.2 + ratio * 4) / (1 + rodBonus)
    local slider = math.clamp(S.FishFightTime, 3, 30)
    return math.clamp(math.max(slider, computed), 3, 30), ratio
end

local function bagFishCount(fishId)
    local data = ClientState and ClientState.Data
    local inventory = data and data.Inventory or {}
    return tonumber(inventory[fishId]) or 0
end

local function fishCycle()
    local data = ClientState and ClientState.Data
    if not data then
        FishStats.status = "Waiting for game data"
        task.wait(1)
        return
    end
    if S.FishTarget > 0 and FishStats.caught >= S.FishTarget then
        FishStats.status = "Target reached: " .. tostring(FishStats.caught) .. " ikan"
        logHist("FISH", FishStats.status)
        FishStats.last = FishStats.status
        notify("Auto Fishing", FishStats.status)
        setAutoFishToggle(false)
        return
    end
    local used, capacity = bagUsed()
    if used + 1 > capacity then
        logHist("FISH", "Tas penuh " .. tostring(used) .. "/" .. tostring(capacity) .. ", Auto Memancing berhenti")
        FishStats.status = "Tas penuh (" .. tostring(used) .. "/" .. tostring(capacity) .. "), Auto Memancing berhenti"
        FishStats.last = "Nyalakan Auto Sell buat jual semua, atau simpan ke kulkas"
        notify("Auto Fishing", FishStats.status)
        setAutoFishToggle(false)
        return
    end
    local character = LP.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        FishStats.status = "Karakter tidak ketemu"
        task.wait(1)
        return
    end
    -- Fish where you stand: no teleport. Cast follows current facing,
    -- so face the water before turning Auto Memancing on.
    -- Equip the rod first: manual cast had the Pancingan tool in hand,
    -- and the server may ignore Cast without it equipped.
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local function isRod(inst)
        if not inst:IsA("Tool") then return false end
        local name = string.lower(inst.Name)
        return string.find(name, "pancing", 1, true) ~= nil
            or string.find(name, "joran", 1, true) ~= nil
            or string.find(name, "fish", 1, true) ~= nil
    end
    local rodEquipped = false
    for _, inst in ipairs(character:GetChildren()) do
        if isRod(inst) then rodEquipped = true end
    end
    if not rodEquipped and humanoid then
        local backpack = LP:FindFirstChildOfClass("Backpack")
        if backpack then
            for _, inst in ipairs(backpack:GetChildren()) do
                if isRod(inst) then
                    pcall(function() humanoid:EquipTool(inst) end)
                    task.wait(0.5)
                    break
                end
            end
        end
    end
    local look = root.CFrame.LookVector
    look = Vector3.new(look.X, 0, look.Z)
    if look.Magnitude < 0.01 then look = Vector3.new(0, 0, -1) end
    look = look.Unit
    local target = root.Position + look * 18
    target = Vector3.new(target.X, root.Position.Y - 4, target.Z)
    FishEvent = nil
    FishStats.status = "Melempar kail"
    logHist("FISH", string.format("Cast dari (%.1f, %.1f, %.1f) target (%.1f, %.1f, %.1f)", root.Position.X, root.Position.Y, root.Position.Z, target.X, target.Y, target.Z))
    ClientState.Send("FishingRemote", "Cast", {Target = target})
    local cast = fishWaitEvent("Cast", 5)
    if not S.AutoFish then return end
    if not cast then
        FishStats.last = "Cast tidak dijawab server, cek joran/posisi"
        logHist("FISH", FishStats.last)
        FishStats.status = FishStats.last
        task.wait(3)
        return
    end
    local bite = tonumber(cast.Bite) or 4
    FishStats.status = "Menunggu ikan nyangkut (" .. string.format("%.1f", bite) .. "s) di " .. tostring(cast.Spot)
    logHist("FISH", "Cast dijawab spot=" .. tostring(cast.Spot) .. " bite=" .. string.format("%.2f", bite))
    local biteDeadline = os.clock() + bite + 0.3
    while H.alive and S.AutoFish and os.clock() < biteDeadline do
        task.wait(0.1)
    end
    if not S.AutoFish then return end
    FishEvent = nil
    ClientState.Send("FishingRemote", "Hook")
    local hooked = fishWaitEvent("Hooked", 5)
    if not S.AutoFish then return end
    if not hooked then
        FishStats.last = "Hook tidak kena, lempar ulang"
        logHist("FISH", FishStats.last)
        FishStats.status = FishStats.last
        task.wait(1)
        return
    end
    local rodId, rodBonus = currentRod()
    local fightTime, sizeRatio = adaptiveFightTime(hooked, rodBonus)
    local bagBefore = bagFishCount(hooked.Id)
    logHist("FISH", string.format("Hook kena %s %scm %s speed=%s ukuran=%.0f%% maks joran=%s bonus=%.1f%% tarik=%.1fs (slider %ds) tas %s=%d",
        tostring(hooked.Id), tostring(hooked.Length), tostring(hooked.Rarity), tostring(hooked.Speed),
        sizeRatio * 100, rodId, rodBonus * 100, fightTime, math.clamp(S.FishFightTime, 3, 30),
        tostring(hooked.Id), bagBefore))
    FishStats.status = "Ikan kena: " .. tostring(hooked.Id) .. " " .. tostring(hooked.Length) .. "cm (" .. tostring(hooked.Rarity) .. "), menarik " .. string.format("%.1f", fightTime) .. "s"
    local hookAt = os.clock()
    local fightDeadline = hookAt + fightTime
    while H.alive and S.AutoFish and os.clock() < fightDeadline do
        task.wait(0.1)
    end
    if not S.AutoFish then return end
    -- Send Catch; if the server stays silent and the fish is not in
    -- the bag either, retry once a few seconds later in case the
    -- first Catch landed before the server's reel window opened.
    local caught = nil
    for attempt = 1, 2 do
        FishEvent = nil
        logHist("FISH", string.format("Catch kirim #%d t+%.1fs dari hook", attempt, os.clock() - hookAt))
        ClientState.Send("FishingRemote", "Catch", {Success = true})
        caught = fishWaitEvent("Caught", attempt == 1 and 2.5 or 3)
        if caught then break end
        local bagNow = bagFishCount(hooked.Id)
        if bagNow > bagBefore then
            logHist("FISH", string.format("Catch terkonfirmasi via tas: %s %d->%d (event Caught tidak datang)", tostring(hooked.Id), bagBefore, bagNow))
            caught = {Id = hooked.Id, Length = hooked.Length, Amount = bagNow - bagBefore}
            break
        end
        if attempt == 1 and S.AutoFish then
            logHist("FISH", "Catch #1 tidak dijawab, tas belum bertambah, coba lagi")
            task.wait(1.5)
        end
    end
    if caught then
        FishStats.caught += tonumber(caught.Amount) or 1
        FishStats.last = "Dapat " .. tostring(caught.Id) .. " " .. tostring(caught.Length) .. "cm"
        logHist("FISH", FishStats.last .. " total sesi=" .. tostring(FishStats.caught) .. " tas " .. tostring(hooked.Id) .. "=" .. tostring(bagFishCount(hooked.Id)))
        FishStats.status = FishStats.last
        notify("Auto Fishing", FishStats.last)
    else
        FishStats.last = "Catch gagal: " .. tostring(hooked.Id) .. " " .. tostring(hooked.Length) .. "cm lepas"
        logHist("FISH", string.format("Catch GAGAL %s %scm speed=%s ukuran=%.0f%% joran=%s bonus=%.1f%% tarik=%.1fs tas %d->%d",
            tostring(hooked.Id), tostring(hooked.Length), tostring(hooked.Speed), sizeRatio * 100,
            rodId, rodBonus * 100, fightTime, bagBefore, bagFishCount(hooked.Id)))
        FishStats.status = FishStats.last
        task.wait(2)
    end
    task.wait(0.5)
end


-- Auto Restok Gerobak: when cart stock drops to S.RestockAt, load finished
-- products (and sauces) from the bag until the cart is full, repeating as
-- it sells down until the bag is empty. Contract from Andre's manual log
-- 2026-12-26 21:31: Send("CartRemote", "Load", {Item = id, Amount = 1000});
-- Amount 1000 means fill as much as possible, the server clamps it by bag
-- contents and cart capacity. Verified via Snapshot Cart.Stock/Sauces.
local RestockCooldown = {}

local function cartTotals()
    local cart = cartData()
    if not cart then return 0, 0 end
    local stock, sauces = 0, 0
    for _, count in pairs(cart.Stock or {}) do stock += count end
    for _, count in pairs(cart.Sauces or {}) do sauces += count end
    return stock, sauces
end

local function restockCart()
    if not S.AutoServe or not S.AutoRestock or Escaping or not ClientState then return end
    local cart = cartData()
    if not cart or cart.State == "Stored" or cart.State == "Pushing" then return end
    local data = ClientState.Data or {}
    local inventory = data.Inventory or {}
    -- Priority: sauces waiting customers requested, if still in the bag.
    for _, order in pairs(Orders) do
        local sauce = order.Sauce
        if type(sauce) == "string" and sauce ~= "" and (inventory[sauce] or 0) > 0
            and ((cart.Sauces or {})[sauce] or 0) < 1
            and (os.clock() - (RestockCooldown[sauce] or 0)) >= 3 then
            RestockCooldown[sauce] = os.clock()
            logHist("RESTOK", "Muat saus pesanan " .. sauce .. " dari tas (di tas=" .. tostring(inventory[sauce]) .. ")")
            ClientState.Send("CartRemote", "Load", {Item = sauce, Amount = 1000})
            Stats.last = "Muat saus pesanan: " .. sauce
            task.wait(0.5)
            local cartAfter = cartData()
            if ((cartAfter and cartAfter.Sauces or {})[sauce] or 0) < 1 then
                RestockCooldown[sauce] = os.clock() + 27
                logHist("RESTOK", "Load " .. sauce .. " tidak mengubah stok, jeda 30s (jauh dari gerobak?)")
            end
            break
        end
    end
    local stockTotal, sauceTotal = cartTotals()
    local capacity = cart.Capacity or 20
    local sauceCapacity = cart.SauceCapacity or 40
    for item, count in pairs(inventory) do
        if count > 0 and ItemDefs and (os.clock() - (RestockCooldown[item] or 0)) >= 3 then
            local isProduct = ItemDefs.IsProduct and ItemDefs.IsProduct(item)
            local isSauce = ItemDefs.IsSauce and ItemDefs.IsSauce(item)
            -- Per item, not per total: a menu that runs out in the cart
            -- restocks even while other menus still fill the cart.
            local inCart = isProduct and ((cart.Stock or {})[item] or 0)
                or isSauce and ((cart.Sauces or {})[item] or 0) or 0
            local wanted = (isProduct and inCart <= S.RestockAt and stockTotal < capacity)
                or (isSauce and inCart <= S.RestockAt and sauceTotal < sauceCapacity)
            if wanted then
                RestockCooldown[item] = os.clock()
                logHist("RESTOK", string.format("Load %s dari tas=%d, di gerobak=%d, total stok=%d saus=%d",
                    item, count, inCart, stockTotal, sauceTotal))
                ClientState.Send("CartRemote", "Load", {Item = item, Amount = 1000})
                Stats.last = "Restok gerobak: " .. item
                task.wait(0.5)
                if cartCount(cartData(), item) <= inCart then
                    RestockCooldown[item] = os.clock() + 27
                    logHist("RESTOK", "Load " .. item .. " tidak mengubah stok, jeda 30s (jauh dari gerobak?)")
                end
                stockTotal, sauceTotal = cartTotals()
            end
        end
    end
end

-- Auto Loop (Andre, 2026-12-27): one toggle orchestrating the proven
-- engines instead of duplicating them. Phase JUALAN runs Auto Serve +
-- Auto Restock at the chosen place until the chosen recipe is gone from
-- bag AND cart; phase PRODUKSI then runs Auto Cook + Auto Buy Bahan for
-- exactly LoopBatches, returns to the selling place, and repeats until
-- the toggle is turned OFF. Any buy/cook failure stops the loop with
-- the reason in the LOOP log instead of retrying purchases.
local LoopToggleObj = nil
local ServeToggleObj = nil
local RestockToggleObj = nil
local BringCartToggleObj = nil
local LoopGeneration = 0
local LoopActiveGen = nil
local LoopCartExpected = false -- cart was parked at the selling place
local LoopCartPlace = nil
local LoopSyncing = false
local LoopPlaceCache = {} -- place name -> Vector3, filled when streamed
local LoopSavedPos = nil -- Andre's own selling spot (Save Posisi)
local function loadSavedLoopPos()
    if LoopSavedPos then return LoopSavedPos end
    if readfile and isfile and isfile("L2Pentolan_PosisiJualan.txt") then
        local ok, text = pcall(readfile, "L2Pentolan_PosisiJualan.txt")
        if ok and text then
            local x, y, z = text:match("([%-%.%d]+),([%-%.%d]+),([%-%.%d]+)")
            if x then LoopSavedPos = Vector3.new(tonumber(x), tonumber(y), tonumber(z)) end
        end
    end
    return LoopSavedPos
end

local function setServeToggle(value)
    S.AutoServe = value
    setToggleObj(ServeToggleObj, value)
end

-- Menu rotation (Andre, 2026-12-27): two recipes alternate per cycle
-- so demand (boredom per taste category: -0.025/portion, +0.08/min
-- recovery in Config.Demand) recovers while the other menu sells.
local function loopEntry(index)
    if index == 2 then
        return RecipeByName[S.LoopRecipe2], S.LoopBatches2, S.LoopRecipe2
    end
    return RecipeByName[S.LoopRecipe], S.LoopBatches, S.LoopRecipe
end

local function loopRecipe()
    local recipe = loopEntry(LoopStats.active)
    return recipe
end

local function loopTags(recipe)
    if not recipe or type(recipe.Tags) ~= "table" or #recipe.Tags == 0 then
        return "-"
    end
    return table.concat(recipe.Tags, "+")
end

local function loopSameTags(a, b)
    if not a or not b or type(a.Tags) ~= "table" or type(b.Tags) ~= "table" then
        return false
    end
    if #a.Tags ~= #b.Tags then return false end
    local set = {}
    for _, tag in ipairs(a.Tags) do set[tag] = true end
    for _, tag in ipairs(b.Tags) do
        if not set[tag] then return false end
    end
    return true
end

local function loopStock(recipe)
    local data = ClientState and ClientState.Data
    if not data or not recipe then return 0, 0 end
    local inBag = (data.Inventory and data.Inventory[recipe.RecipeId]) or 0
    local inCart = (data.Cart and data.Cart.Stock and data.Cart.Stock[recipe.RecipeId]) or 0
    return inBag + inCart, inCart
end

-- Dropdown values: legal streets first (free, no rent expiry), Jalan
-- Raya marked (Patroli), then Lapak slots. Positions seen while the
-- area is streamed are cached as fallback, like the vendor coords.
local function loopPlaceNames()
    local _, streetPlaces, lapakPlaces = teleportPlaces()
    local legal, patroli, lapak = {}, {}, {}
    for _, place in ipairs(streetPlaces) do
        local position = place.Position()
        if position then LoopPlaceCache[place.Name] = position end
        if place.Name == "Jalan Raya" then
            patroli[#patroli + 1] = place.Name .. " (Patroli)"
        else
            legal[#legal + 1] = place.Name
        end
    end
    for _, place in ipairs(lapakPlaces) do
        local position = place.Position()
        if position then LoopPlaceCache[place.Name] = position end
        lapak[#lapak + 1] = place.Name
    end
    table.sort(lapak, function(a, b)
        return (tonumber(a:match("%d+")) or 0) < (tonumber(b:match("%d+")) or 0)
    end)
    if #lapak == 0 then
        for i = 1, 12 do lapak[#lapak + 1] = "Lapak " .. tostring(i) end
    end
    local names = {"Posisi Saya (Save)"}
    for _, name in ipairs(legal) do names[#names + 1] = name end
    for _, name in ipairs(patroli) do names[#names + 1] = name end
    for _, name in ipairs(lapak) do names[#names + 1] = name end
    return names
end

local function resolveLoopPlace()
    local name = tostring(S.LoopPlace or ""):gsub(" %(Patroli%)$", "")
    if name == "Posisi Saya (Save)" then
        local saved = loadSavedLoopPos()
        return saved, saved and "Posisi Saya" or nil
    end
    local world = Workspace:FindFirstChild("World")
    local lapakNumber = name:match("^Lapak (%d+)$")
    if lapakNumber then
        local area = world and world:FindFirstChild("SellingArea")
        local slots = area and area:FindFirstChild("Slots")
        if slots then
            for _, slot in ipairs(slots:GetChildren()) do
                if slot.Name:match("%d+") == lapakNumber then
                    local pad = slot:FindFirstChild("Pad")
                    if pad and pad:IsA("BasePart") then
                        local position = pad.Position + Vector3.new(0, 3, 0)
                        LoopPlaceCache[name] = position
                        return position, "Lapak"
                    end
                end
            end
        end
        local cached = LoopPlaceCache[name]
        return cached, cached and "Lapak" or nil
    end
    local zones = world and world:FindFirstChild("StreetZones")
    if zones then
        for _, zone in ipairs(zones:GetChildren()) do
            if zone:IsA("BasePart") and zone:GetAttribute("Street") == name then
                local position = zone.Position + Vector3.new(0, 3, 0)
                LoopPlaceCache[name] = position
                return position, "Jalan"
            end
        end
    end
    local cached = LoopPlaceCache[name]
    return cached, cached and "Jalan" or nil
end

local function cartPosition()
    local cart = cartModel()
    if not cart then return nil end
    local ok, pivot = pcall(function() return cart:GetPivot() end)
    return ok and pivot and pivot.Position or nil
end

local function horizontalDistance(a, b)
    if not a or not b then return math.huge end
    local dx, dz = a.X - b.X, a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function loopAlive(gen)
    return H.alive and S.AutoLoop and gen == LoopGeneration
end

local function loopWait(gen, seconds)
    local deadline = os.clock() + seconds
    while os.clock() < deadline do
        if not loopAlive(gen) then return false end
        task.wait(math.max(0.01, math.min(0.25, deadline - os.clock())))
    end
    return loopAlive(gen)
end

local function stopLoop(reason, isFailure)
    LoopGeneration += 1
    S.AutoLoop = false
    LoopStats.phase = "Idle"
    LoopStats.status = isFailure and ("Loop berhenti: " .. tostring(reason)) or "Idle"
    if isFailure then
        LoopStats.last = tostring(reason)
        logHist("LOOP", "BERHENTI: " .. tostring(reason))
        notify("Auto Loop", tostring(reason))
    else
        logHist("LOOP", "Dimatikan manual")
    end
    setServeToggle(false)
    setAutoCookToggle(false)
    if not LoopSyncing then
        LoopSyncing = true
        setToggleObj(LoopToggleObj, false)
        LoopSyncing = false
    end
end

-- The cart push prompt is the only cart interaction contract we have
-- (grabCart uses it to start pushing). When the cart is still Pushing
-- after arriving at the selling place, firing it once is the park
-- attempt; the resulting Cart.State is logged either way so Andre's
-- log shows what the game actually did.
local function tryParkCart(gen)
    local cart = cartData()
    if not cart or cart.State ~= "Pushing" then return true end
    local model = cartModel()
    local prompt = nil
    if model then
        for _, inst in ipairs(model:GetDescendants()) do
            if inst:IsA("ProximityPrompt") and inst:GetAttribute("Kind") == "CartPush" then
                prompt = inst
                break
            end
        end
    end
    if prompt and fireproximityprompt then
        logHist("LOOP", "Gerobak masih Pushing di tempat jualan, coba parkir lewat prompt CartPush")
        pcall(fireproximityprompt, prompt)
        local deadline = os.clock() + 3
        while os.clock() < deadline and loopAlive(gen) do
            local current = cartData()
            if current and current.State ~= "Pushing" then break end
            task.wait(0.2)
        end
    end
    local after = cartData()
    logHist("LOOP", "State gerobak setelah parkir: " .. tostring(after and after.State))
    return after ~= nil and after.State ~= "Pushing" and after.State ~= "Stored"
end

local function goToSellingPlace(gen, forceBring)
    local position, kind = resolveLoopPlace()
    if not position then
        stopLoop(S.LoopPlace == "Posisi Saya (Save)" and "Posisi jualan belum di-save: berdiri di tempat jualanmu, tekan Save Posisi Sekarang, lalu nyalakan loop lagi" or ("Tempat jualan " .. tostring(S.LoopPlace) .. " tidak ketemu (area belum ter-render, buka Teleport sekali di dekat sana lalu nyalakan lagi)"), true)
        return false
    end
    local cart = cartData()
    local state = cart and cart.State
    local cartNear = horizontalDistance(cartPosition(), position) <= 14
    local expectedHere = LoopCartExpected and LoopCartPlace == S.LoopPlace
    if expectedHere and not forceBring and state == "Stored" then
        stopLoop("Gerobak tidak lagi di " .. tostring(S.LoopPlace) .. " (state=Stored, sewa lapak habis / gerobak dikirim pulang), loop berhenti supaya tidak sewa ulang tanpa izin", true)
        return false
    end
    local parkedState = state ~= nil and state ~= "Stored" and state ~= "Pushing"
    if parkedState and not cartNear and not forceBring then
        -- Cart is parked somewhere; it may already be at the selling
        -- place but not streamed yet. Go there first and re-check
        -- before dragging it away from wherever it is parked.
        LoopStats.status = "Ke tempat jualan " .. tostring(S.LoopPlace) .. " (cek gerobak)"
        logHist("LOOP", LoopStats.status .. " stateGerobak=" .. tostring(state))
        local okFirst = teleportTo(position, false)
        if not okFirst or not loopAlive(gen) then
            if loopAlive(gen) then stopLoop("Teleport ke tempat jualan gagal", true) end
            return false
        end
        if not loopWait(gen, 1) then return false end
        cartNear = horizontalDistance(cartPosition(), position) <= 14
        if cartNear then
            LoopCartExpected = true
            LoopCartPlace = S.LoopPlace
            logHist("LOOP", "Gerobak sudah terparkir di " .. tostring(S.LoopPlace) .. ", state=" .. tostring(state))
            return true
        end
        if expectedHere then
            stopLoop("Gerobak tidak lagi di " .. tostring(S.LoopPlace) .. " (state=" .. tostring(state) .. "), loop berhenti supaya tidak memindahkan gerobak tanpa izin", true)
            return false
        end
    end
    local bringCart = forceBring or state == "Stored" or state == "Pushing" or not cartNear
    LoopStats.status = "Ke tempat jualan " .. tostring(S.LoopPlace) .. (bringCart and " bawa gerobak" or " (gerobak sudah di sana)")
    logHist("LOOP", LoopStats.status .. " stateGerobak=" .. tostring(state))
    local ok, cartBrought = teleportTo(position, bringCart)
    if not ok or not loopAlive(gen) then
        if loopAlive(gen) then stopLoop("Teleport ke tempat jualan gagal", true) end
        return false
    end
    if bringCart and not cartBrought then
        stopLoop("Gerobak tertinggal, tidak bisa diambil untuk dibawa ke " .. tostring(S.LoopPlace), true)
        return false
    end
    if not loopWait(gen, 1) then return false end
    if not tryParkCart(gen) then
        if loopAlive(gen) then
            local current = cartData()
            stopLoop("Gerobak belum terparkir untuk jualan di " .. tostring(S.LoopPlace) .. " (state=" .. tostring(current and current.State) .. "), parkir manual sekali lalu kirim log LOOP ini", true)
        end
        return false
    end
    LoopCartExpected = true
    LoopCartPlace = S.LoopPlace
    local current = cartData()
    logHist("LOOP", "Siap jualan di " .. tostring(S.LoopPlace) .. " (" .. tostring(kind) .. "), state gerobak=" .. tostring(current and current.State))
    return true
end

local function loopSellingPhase(gen, recipe)
    LoopStats.phase = "Jualan"
    if not goToSellingPlace(gen, false) then return false end
    setAutoCookToggle(false)
    setServeToggle(true)
    local cartBadSince = nil
    while loopAlive(gen) do
        if Escaping then
            LoopStats.status = "Petugas datang, Auto Escape jalan, loop menunggu"
            logHist("LOOP", LoopStats.status)
            setServeToggle(false)
            while loopAlive(gen) and (Escaping or Patrol) do
                if not loopWait(gen, 0.5) then return false end
            end
            if not loopAlive(gen) then return false end
            logHist("LOOP", "Petugas pergi, kembali ke tempat jualan")
            if not goToSellingPlace(gen, true) then return false end
            setServeToggle(true)
            cartBadSince = nil
        end
        local stock, inCart = loopStock(recipe)
        local cart = cartData()
        LoopStats.status = string.format("Jualan %s di %s: stok tas+gerobak=%d (gerobak=%d), order=%d",
            recipe.DisplayName, tostring(S.LoopPlace), stock, inCart, orderCount())
        if stock <= 0 and not ServingId then
            local nextRecipe, nextBatches = loopEntry(LoopStats.active == 1 and 2 or 1)
            logHist("LOOP", string.format("%s habis di tas dan gerobak, ganti cycle ke %s (%s) produksi %d batch",
                recipe.DisplayName, tostring(nextRecipe and nextRecipe.DisplayName),
                loopTags(nextRecipe), nextBatches))
            setServeToggle(false)
            return true
        end
        local cartBad = cart and (cart.State == "Stored" or cart.State == "Pushing")
        if cartBad then
            cartBadSince = cartBadSince or os.clock()
            if os.clock() - cartBadSince > 10 then
                stopLoop("Gerobak tidak siap jualan selama 10 detik (state=" .. tostring(cart.State) .. ", sewa lapak habis?), loop berhenti", true)
                return false
            end
        else
            cartBadSince = nil
        end
        if not loopWait(gen, 1) then return false end
    end
    return false
end

local function loopProductionPhase(gen, recipe, batches)
    LoopStats.phase = "Produksi"
    setServeToggle(false)
    local desired = (recipe.OutputQuantity or 0) * batches
    if desired <= 0 then
        stopLoop("Output resep " .. recipe.DisplayName .. " tidak diketahui", true)
        return false
    end
    local data = ClientState and ClientState.Data
    local bagCapacity = (data and data.InventoryCapacity) or 60
    if desired > bagCapacity then
        stopLoop("Hasil " .. tostring(batches) .. " batch = " .. tostring(desired) .. " melebihi kapasitas tas " .. tostring(bagCapacity) .. ", kecilkan batch resep ini", true)
        return false
    end
    -- Sync the Cook engine to the loop settings; manual Cook settings
    -- are overwritten while the loop owns production.
    S.CookRecipe = recipe.DisplayName
    S.CookBatches = batches
    S.CookTarget = desired
    S.CookRepeat = true
    S.TeleportBringCart = false
    setToggleObj(BringCartToggleObj, false)
    setCookAutoBuy(true)
    logHist("LOOP", string.format("Produksi %s x%d batch (target %d), belanja bahan otomatis kalau kurang",
        recipe.DisplayName, batches, desired))
    setAutoCookToggle(true)
    local lastLog = 0
    while loopAlive(gen) do
        local stock = loopStock(recipe)
        local job = findJob(nil, {Main = true, Main2 = true})
        LoopStats.status = string.format("Produksi %s: stok=%d/%d, %s",
            recipe.DisplayName, stock, desired, CookStats.status)
        if stock >= desired and not job and not BuyStats.running then
            setAutoCookToggle(false)
            LoopStats.cycles += 1
            LoopStats.last = "Produksi selesai: " .. tostring(stock) .. " " .. recipe.DisplayName
            logHist("LOOP", LoopStats.last .. ", kembali jualan (siklus " .. tostring(LoopStats.cycles) .. ")")
            return true
        end
        -- Re-assert loop production settings: Andre's 2026-12-27 log
        -- had production stuck on Pentol Original while the Cook
        -- target said Pentol Mozarella. Manual Cook changes during
        -- loop production are overwritten and cooking restarted.
        if S.CookRecipe ~= recipe.DisplayName or S.CookTarget ~= desired or S.CookBatches ~= batches then
            logHist("LOOP", string.format("Setting Cook berubah (resep=%s target=%s), loop menegaskan ulang %s target %d",
                tostring(S.CookRecipe), tostring(S.CookTarget), recipe.DisplayName, desired))
            S.CookRecipe = recipe.DisplayName
            S.CookBatches = batches
            S.CookTarget = desired
            S.CookRepeat = true
            if not S.AutoCook and not job and not BuyStats.running then
                setAutoCookToggle(true)
            end
        elseif not S.AutoCook and not job and not BuyStats.running and stock < desired then
            stopLoop("Produksi berhenti sebelum target: " .. tostring(CookStats.last) .. " / " .. tostring(CookStats.status), true)
            return false
        end
        if os.clock() - lastLog >= 30 then
            lastLog = os.clock()
            logHist("LOOP", LoopStats.status .. " job=" .. tostring(job and job.Job.RecipeId) .. " belanja=" .. tostring(BuyStats.running))
        end
        if not loopWait(gen, 1) then return false end
    end
    return false
end

local function loopController(gen)
    LoopActiveGen = gen
    while loopAlive(gen) and not (ClientState and ClientState.Data) do
        LoopStats.status = "Menunggu data game"
        task.wait(0.5)
    end
    if not loopAlive(gen) then return end
    -- Take over the engines so nothing else teleports the character or
    -- drags the cart away mid-loop.
    setAutoFishToggle(false)
    setAutoSauceToggle(false)
    setAutoBuyToggle(false)
    S.AutoRestock = true
    setToggleObj(RestockToggleObj, true)
    S.TeleportBringCart = false
    setToggleObj(BringCartToggleObj, false)
    setCookAutoBuy(true)
    LoopStats.cycles = 0
    local singleMenu = S.LoopMode == "1 Menu"
    local recipe1 = loopEntry(1)
    local recipe2 = loopEntry(2)
    if not recipe1 or (not singleMenu and not recipe2) then
        stopLoop("Resep loop tidak ketemu: " .. tostring(S.LoopRecipe) .. " / " .. tostring(S.LoopRecipe2), true)
        return
    end
    -- Start with whichever menu still has stock so nothing is wasted.
    -- 1 Menu mode always stays on Resep 1.
    if singleMenu or loopStock(recipe1) > 0 then
        LoopStats.active = 1
    elseif loopStock(recipe2) > 0 then
        LoopStats.active = 2
    else
        LoopStats.active = 1
    end
    if singleMenu then
        logHist("LOOP", string.format("Mulai 1 menu: tempat=%s | %s (%s) x%d batch (Bring Cart dimatikan selama loop)",
            tostring(S.LoopPlace), recipe1.DisplayName, loopTags(recipe1), S.LoopBatches))
    else
        logHist("LOOP", string.format("Mulai rotasi: tempat=%s | 1) %s (%s) x%d batch | 2) %s (%s) x%d batch | aktif=%d (Bring Cart dimatikan selama loop)",
            tostring(S.LoopPlace), recipe1.DisplayName, loopTags(recipe1), S.LoopBatches,
            recipe2.DisplayName, loopTags(recipe2), S.LoopBatches2, LoopStats.active))
    end
    if not singleMenu and loopSameTags(recipe1, recipe2) then
        logHist("LOOP", "PERINGATAN: kedua resep kategorinya sama (" .. loopTags(recipe1) .. "), rotasi kurang efektif melawan bosan")
        notify("Auto Loop", "Kedua resep kategorinya sama (" .. loopTags(recipe1) .. "), rotasi kurang efektif")
    end
    notify("Auto Loop", singleMenu and ("Mulai 1 menu " .. recipe1.DisplayName .. " di " .. tostring(S.LoopPlace)) or ("Mulai rotasi " .. recipe1.DisplayName .. " <-> " .. recipe2.DisplayName .. " di " .. tostring(S.LoopPlace)))
    while loopAlive(gen) do
        local recipe, batches = loopEntry(LoopStats.active)
        if not recipe then
            stopLoop("Resep loop tidak ketemu", true)
            return
        end
        while loopAlive(gen) and ServingId do
            if not loopWait(gen, 0.5) then return end
        end
        if not loopAlive(gen) then return end
        local stock = loopStock(recipe)
        if stock > 0 then
            -- Selling phase returns true only when this menu is gone;
            -- then the other menu takes the next cycle.
            if not loopSellingPhase(gen, recipe) then return end
            if not singleMenu then LoopStats.active = LoopStats.active == 1 and 2 or 1 end
        else
            if not loopProductionPhase(gen, recipe, batches) then return end
        end
    end
end

local function setAutoLoop(value)
    if value then
        S.AutoLoop = true
        LoopGeneration += 1
        local gen = LoopGeneration
        LoopStats.phase = "Mulai"
        LoopStats.status = "Mulai loop"
        task.spawn(loopController, gen)
    else
        stopLoop(nil, false)
    end
end

local function startLogic()
    local playerScripts = LP:WaitForChild("PlayerScripts", 15)
    local client = playerScripts and playerScripts:WaitForChild("MafiaPentolClient", 15)
    local stateModule = client and client:WaitForChild("ClientState", 15)
    if not stateModule then
        error("ClientState module not found")
    end
    ClientState = require(stateModule)

    pcall(function()
        local stageFolder = client:WaitForChild("Stage", 15)
        local engineModule = stageFolder and stageFolder:WaitForChild("Engine", 15)
        if engineModule then
            StageEngine = require(engineModule)
            local originalOpen = StageEngine.Open
            StageEngine.Open = function(options)
                if ServingId and options and options.Title == "Melayani pelanggan" then
                    return nil
                end
                if CookingActive and options and type(options.Title) == "string" and options.Title:find(", tahap ", 1, true) then
                    return nil
                end
                if S.AutoEscape and options and options.Title == "Petugas pengamanan datang!" then
                    return nil
                end
                return originalOpen(options)
            end
        end
    end)

    local cookConn = ClientState.Listen("ProductionRemote", function(action, payload)
        if action == "Stage" and type(payload) == "table" then
            StageEvent = {Payload = payload, At = os.clock()}
        end
    end)
    H.conns[#H.conns + 1] = cookConn

    local conn = ClientState.Listen("SellingRemote", function(action, payload)
        if type(payload) ~= "table" or not payload.Id then return end
        if action == "OrderOpened" then
            Orders[payload.Id] = table.clone(payload)
            local extrasText = {}
            for _, extra in ipairs(payload.Extras or {}) do
                extrasText[#extrasText + 1] = tostring(extra.Item) .. "x" .. tostring(extra.Amount)
            end
            logHist("ORDER", string.format("Opened #%s item=%s amount=%s sauce=%s extras=[%s] payment=%s method=%s container=%s",
                tostring(payload.Id), tostring(payload.Item), tostring(payload.Amount), tostring(payload.Sauce),
                table.concat(extrasText, ","), tostring(payload.Payment), tostring(payload.Method), tostring(payload.Container)))
        elseif action == "OrderTime" then
            if Orders[payload.Id] then
                Orders[payload.Id].ExpiresAt = payload.ExpiresAt
                Orders[payload.Id].Patience = payload.Patience
            end
        elseif action == "OrderClosed" then
            ClosedIds[payload.Id] = os.clock()
            if Orders[payload.Id] then
                logHist("ORDER", "Closed #" .. tostring(payload.Id))
            end
            Orders[payload.Id] = nil
            BeganInfo[payload.Id] = nil
        elseif action == "ServeBegan" then
            BeganInfo[payload.Id] = {Cash = payload.Cash, At = os.clock()}
        end
    end)
    H.conns[#H.conns + 1] = conn


    local patrolConn = ClientState.Listen("PatrolRemote", function(action, payload)
        if type(payload) ~= "table" then return end
        if action == "Arrive" then
            if payload.Target == LP.UserId then
                Patrol = {Id = payload.Id, Phase = "Arrive", Steps = 0, Packed = false, Center = payload.Center, Radius = payload.Radius}
                EscapeStats.status = "Petugas dalam perjalanan"
                logHist("ESCAPE", "Petugas Arrive id=" .. tostring(payload.Id) .. " radius=" .. tostring(payload.Radius))
            end
        elseif Patrol and payload.Id == Patrol.Id then
            if action == "Warn" then
                Patrol.Phase = "Warn"
                task.spawn(runEscape)
            elseif action == "Count" then
                Patrol.Phase = "Count"
                logHist("ESCAPE", "Petugas mulai hitung, deadline=" .. tostring(payload.Deadline) .. " steps=" .. tostring(payload.Steps))
                Patrol.Deadline = payload.Deadline
                Patrol.Steps = payload.Steps or Patrol.Steps
                if not Escaping then task.spawn(runEscape) end
            elseif action == "Stepped" then
                Patrol.Steps = payload.Steps or Patrol.Steps
            elseif action == "Packed" then
                Patrol.Steps = 3
                Patrol.Packed = true
                logHist("ESCAPE", "Server konfirmasi lapak rapi (Packed)")
            elseif action == "Result" then
                if payload.Safe then
                    EscapeStats.escaped += 1
                    EscapeStats.last = "Lolos, stok aman"
                else
                    EscapeStats.caught += 1
                    EscapeStats.last = "Ketangkap, sebagian stok disita"
                end
                notify("Auto Escape", EscapeStats.last)
                logHist("ESCAPE", "Hasil petugas: " .. EscapeStats.last)
                Patrol = nil
            elseif action == "Leave" then
                Patrol = nil
            end
        elseif action == "Leave" and Patrol and payload.Id == Patrol.Id then
            Patrol = nil
        end
    end)
    H.conns[#H.conns + 1] = patrolConn

    local marketConn = ClientState.Listen("MarketRemote", function(action, payload)
        if action == "Purchased" and type(payload) == "table" then
            LastPurchased = payload
        end
    end)
    H.conns[#H.conns + 1] = marketConn

    local fishConn = ClientState.Listen("FishingRemote", function(action, payload)
        FishEvent = {Action = action, Payload = payload, At = os.clock()}
    end)
    if fishConn then H.conns[#H.conns + 1] = fishConn end

    task.spawn(function()
        while H.alive do
            if S.AutoFish then
                local okFish, errFish = pcall(fishCycle)
                if not okFish then
                    FishStats.status = "Idle"
                    FishStats.last = "Fishing error: " .. tostring(errFish)
                    warn("[L2 HUB Pentolan] " .. tostring(errFish))
                    task.wait(2)
                end
            else
                FishStats.status = "Idle"
                task.wait(0.5)
            end
        end
    end)

    scanRecovered()
    Stats.status = "Idle"
    logHist("SYSTEM", "L2Pentolan loaded, log history aktif -> " .. LogFile)
    notify("L2 HUB", "Pentolan loaded, Auto Serve is in the Main tab")
    if S.AutoLoop and LoopActiveGen ~= LoopGeneration then
        setAutoLoop(true)
    end

    task.spawn(function()
        local lastScan = 0
        while H.alive do
            if os.clock() - lastScan >= 5 then
                lastScan = os.clock()
                pcall(scanRecovered)
            end
            pcall(restockCart)
            if (S.AutoServe or ForceOnce) and not ServingId and not Escaping then
                local cart = cartData()
                if cart and (cart.State == "Stored" or cart.State == "Pushing") then
                    Stats.status = "Cart is " .. tostring(cart.State) .. ", park it in the selling area first"
                    task.wait(1)
                else
                    local order = pickOrder()
                    if order then
                        ForceOnce = false
                        local ok, errServe = pcall(serveOne, order)
                        if not ok then
                            ServingId = nil
                            Stats.status = "Idle"
                            Stats.last = "Serve error: " .. tostring(errServe)
                            warn("[L2 HUB Pentolan] " .. tostring(errServe))
                        end
                    else
                        if ForceOnce then
                            ForceOnce = false
                            notify("Auto Serve", "No usable order right now, check stock or wait for a buyer")
                        end
                        if orderCount() > 0 and os.clock() - (H.lastWaitLog or 0) >= 10 then
                            H.lastWaitLog = os.clock()
                            for _, waiting in pairs(Orders) do
                                local cart = cartData()
                                logHist("WAIT", string.format("Order #%s belum dilayani item=%s diGerobak=%d sauce=%s sausDiGerobak=%d stokOk=%s cooldown=%s recovered=%s quickLeft=%d",
                                    tostring(waiting.Id), tostring(waiting.Item), cartCount(cart, waiting.Item),
                                    tostring(waiting.Sauce), ((cart and cart.Sauces or {})[waiting.Sauce] or 0),
                                    tostring(stockOk(waiting)),
                                    tostring(waiting.CooldownUntil ~= nil and waiting.CooldownUntil > os.clock()),
                                    tostring(waiting.Recovered == true), quickLeft()))
                            end
                        end
                        Stats.status = orderCount() > 0 and "Waiting, check stock or Quick Serve limit" or "Waiting for buyer"
                        task.wait(0.5)
                    end
                end
            else
                if not ServingId then Stats.status = "Idle" end
                task.wait(0.5)
            end
        end
    end)

    task.spawn(function()
        while H.alive do
            if S.AutoCook or S.AutoSauce then
                CookingActive = true
                local mode = S.AutoSauce and "Saus" or "Food"
                local okCook, errCook = pcall(cookCycleMode, mode)
                CookingActive = S.AutoCook or S.AutoSauce
                if not okCook then
                    local stats = mode == "Saus" and SauceStats or CookStats
                    stats.status = "Idle"
                    stats.last = "Cook error: " .. tostring(errCook)
                    warn("[L2 HUB Pentolan] " .. tostring(errCook))
                    task.wait(2)
                end
            else
                CookingActive = false
                CookStats.status = "Idle"
                SauceStats.status = "Idle"
                task.wait(0.5)
            end
        end
    end)

    task.spawn(function()
        while H.alive do
            task.wait(120)
            if H.alive and S.AntiAFK then
                pcall(function()
                    local virtualUser = game:GetService("VirtualUser")
                    virtualUser:CaptureController()
                    local camera = Workspace.CurrentCamera
                    if camera then
                        game:GetService("VirtualInputManager"):SendMouseMoveEvent(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2, game)
                    end
                    local character = LP.Character
                    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                    if humanoid then humanoid.Jump = true end
                end)
            end
        end
    end)
end

-- Streamer / Stream Mode (Andre, 2026-12-31): client-side only. Replaces
-- every player's Name/DisplayName with "L2 Hub" in PlayerGui text, swaps
-- avatar images containing a UserId for the L2 logo, and hides avatar
-- ViewportFrames under the logo (shop/menu GUIs exempt for images and
-- viewports). Originals are restored on disable. It does not hide
-- overhead nametags, Roblox CoreGui leaderboard/chat, or names on other
-- players' screens. Kept in one table so it adds a single top-level
-- local against Luau's 200 active-local limit.
local Streamer = {Enabled = false, Conns = {}, Logo = "rbxassetid://100520548186306"}

function Streamer.IsShopOrMenuGui(obj)
    local curr = obj
    while curr and curr ~= LP:FindFirstChild("PlayerGui") do
        local n = string.lower(curr.Name)
        if string.find(n, "shop") or string.find(n, "store") or string.find(n, "inventory") or string.find(n, "crate") or string.find(n, "skin") or string.find(n, "killer") or string.find(n, "emote") or string.find(n, "perk") or string.find(n, "menu") or string.find(n, "customization") or string.find(n, "catalog") then
            return true
        end
        curr = curr.Parent
    end
    return false
end

function Streamer.IsPlayerAvatarViewport(vp)
    if Streamer.IsShopOrMenuGui(vp) then return false end
    local absPos = vp.AbsolutePosition
    if absPos.X <= 400 and absPos.Y <= 350 then
        return true
    end
    for _, desc in ipairs(vp:GetDescendants()) do
        if desc:IsA("Model") or desc:IsA("Humanoid") then
            for _, plr in ipairs(Players:GetPlayers()) do
                if desc.Name == plr.Name or desc.Name == plr.DisplayName then
                    return true
                end
            end
        end
    end
    local parent = vp.Parent
    if parent then
        for _, sib in ipairs(parent:GetDescendants()) do
            if sib:IsA("TextLabel") then
                local orig = sib:GetAttribute("OriginalText") or sib.Text
                for _, plr in ipairs(Players:GetPlayers()) do
                    if string.find(orig, plr.Name, 1, true) or string.find(orig, plr.DisplayName, 1, true) then
                        return true
                    end
                end
            end
        end
    end
    return false
end


-- Pentolan's overhead nametag writes the name in UPPERCASE
-- (KIRIKIRIKIRI99) on a BillboardGui in Workspace, so replacement must
-- be case-insensitive and must scan Workspace, not only PlayerGui
-- (Andre's screenshot + ScanNama log, 2026-12-31).
function Streamer.ReplaceNames(text)
    local out = text
    for _, plr in ipairs(Players:GetPlayers()) do
        for _, variant in ipairs({plr.Name, plr.DisplayName}) do
            if variant and variant ~= "" then
                local lowerOut = string.lower(out)
                local lowerVar = string.lower(variant)
                local start = 1
                while true do
                    local a, b = string.find(lowerOut, lowerVar, start, true)
                    if not a then break end
                    out = string.sub(out, 1, a - 1) .. "L2 Hub" .. string.sub(out, b + 1)
                    lowerOut = string.lower(out)
                    start = a + 6
                end
            end
        end
    end
    return out
end

function Streamer.InBillboardOrSurface(obj)
    local curr = obj
    while curr and curr ~= Workspace do
        if curr:IsA("BillboardGui") or curr:IsA("SurfaceGui") then
            return true
        end
        curr = curr.Parent
    end
    return false
end

function Streamer.Enable()
    if Streamer.Enabled and #Streamer.Conns > 0 then return end
    local PlayerGui = LP:FindFirstChild("PlayerGui")
    if not PlayerGui then return end
    Streamer.Enabled = true

    local function applySpooferToObj(obj)
        if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
            local function updateText()
                if not Streamer.Enabled then return end
                local currentText = obj.Text
                if not obj:GetAttribute("OriginalText") then
                    obj:SetAttribute("OriginalText", currentText)
                end
                local replaced = Streamer.ReplaceNames(currentText)
                if replaced ~= currentText and obj.Text ~= replaced then
                    obj.Text = replaced
                end
            end
            updateText()
            table.insert(Streamer.Conns, obj:GetPropertyChangedSignal("Text"):Connect(updateText))
        elseif (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and obj.Name ~= "L2SpoofLogo" then
            local function updateImage()
                if not Streamer.Enabled then return end
                if Streamer.IsShopOrMenuGui(obj) then return end
                local currentImg = obj.Image
                local changed = false
                if currentImg and currentImg ~= "" and currentImg ~= Streamer.Logo then
                    for _, plr in ipairs(Players:GetPlayers()) do
                        if string.find(currentImg, tostring(plr.UserId), 1, true) then
                            if not obj:GetAttribute("OriginalImage") then
                                obj:SetAttribute("OriginalImage", currentImg)
                                obj:SetAttribute("OriginalImageTransparency", obj.ImageTransparency)
                            end
                            changed = true
                            break
                        end
                    end
                end
                if changed then
                    obj.Image = Streamer.Logo
                    obj.ImageTransparency = 0
                end
            end
            updateImage()
            table.insert(Streamer.Conns, obj:GetPropertyChangedSignal("Image"):Connect(updateImage))
        elseif obj:IsA("ViewportFrame") then
            task.defer(function()
                if not Streamer.Enabled then return end
                if Streamer.IsPlayerAvatarViewport(obj) then
                    if obj:GetAttribute("OriginalVisible") == nil then
                        obj:SetAttribute("OriginalVisible", obj.Visible)
                    end
                    obj.Visible = false
                    local parent = obj.Parent
                    if parent and not parent:FindFirstChild("L2SpoofLogo") then
                        local logo = Instance.new("ImageLabel")
                        logo.Name = "L2SpoofLogo"
                        logo.Size = obj.Size
                        logo.Position = obj.Position
                        logo.AnchorPoint = obj.AnchorPoint
                        logo.BackgroundTransparency = 1
                        logo.Image = Streamer.Logo
                        logo.ImageTransparency = 0
                        logo.ScaleType = Enum.ScaleType.Fit
                        logo.ZIndex = obj.ZIndex + 1
                        local corner = obj:FindFirstChildOfClass("UICorner")
                        if corner then corner:Clone().Parent = logo end
                        logo.Parent = parent
                    end
                end
            end)
        end
    end

    for _, obj in ipairs(PlayerGui:GetDescendants()) do applySpooferToObj(obj) end
    table.insert(Streamer.Conns, PlayerGui.DescendantAdded:Connect(function(obj)
        task.defer(function() applySpooferToObj(obj) end)
    end))
    -- Overhead nametags / plot boards live in Workspace as
    -- BillboardGui/SurfaceGui; only touch text inside those.
    local function applyWorkspaceObj(obj)
        if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox"))
            and Streamer.InBillboardOrSurface(obj) then
            applySpooferToObj(obj)
        end
    end
    for _, obj in ipairs(Workspace:GetDescendants()) do applyWorkspaceObj(obj) end
    table.insert(Streamer.Conns, Workspace.DescendantAdded:Connect(function(obj)
        task.defer(function() applyWorkspaceObj(obj) end)
    end))
    logHist("SYSTEM", "Stream Mode ON (nama player di GUI + nametag diganti L2 Hub)")
end

function Streamer.Disable()
    if not Streamer.Enabled and #Streamer.Conns == 0 then return end
    Streamer.Enabled = false
    for _, conn in ipairs(Streamer.Conns) do
        if conn.Connected then conn:Disconnect() end
    end
    table.clear(Streamer.Conns)
    local PlayerGui = LP:FindFirstChild("PlayerGui")
    local roots = {}
    if PlayerGui then table.insert(roots, PlayerGui) end
    table.insert(roots, Workspace)
    for _, root in ipairs(roots) do
        for _, obj in ipairs(root:GetDescendants()) do
            if obj.Name == "L2SpoofLogo" then
                obj:Destroy()
            elseif obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                local oriText = obj:GetAttribute("OriginalText")
                if oriText then
                    obj.Text = oriText
                    obj:SetAttribute("OriginalText", nil)
                end
            elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                local oriImage = obj:GetAttribute("OriginalImage")
                local oriTrans = obj:GetAttribute("OriginalImageTransparency")
                if oriImage then
                    obj.Image = oriImage
                    obj:SetAttribute("OriginalImage", nil)
                end
                if oriTrans then
                    obj.ImageTransparency = oriTrans
                    obj:SetAttribute("OriginalImageTransparency", nil)
                end
            elseif obj:IsA("ViewportFrame") then
                local oriVisible = obj:GetAttribute("OriginalVisible")
                if oriVisible ~= nil then
                    obj.Visible = oriVisible
                    obj:SetAttribute("OriginalVisible", nil)
                end
            end
        end
    end
    logHist("SYSTEM", "Stream Mode OFF (tampilan asli dikembalikan)")
end

function Streamer.Set(v)
    if v then Streamer.Enable() else Streamer.Disable() end
end

local function BuildHubUI()
print("[L2Pentolan] versi 2026-12-31 Streamer nametag + Settings di bawah")
    local DashboardTab = Window:CreateHomeTab({
        Name = "Dashboard",
        Title = "Dashboard",
        Icon = "lucide:layout-dashboard",
        AutoSetup = true,
        SupportedExecutors = {"Delta", "Arceus X", "Codex", "Hydrogen", "Krampus", "Fluxus", "Real"},
        UnsupportedExecutors = {"Xeno", "Solara"},
        DiscordInvite = "https://discord.gg/rvsgBsnUxA",
    })

    if S.AutoCook and S.AutoSauce then S.AutoSauce = false end
    local MainTab = Window:AddTab({ Name = "Main", Icon = "lucide:store", Type = "Single" })
    local MainTabbox = MainTab:AddCenterTabbox("Pentolan")
    local CookTab = Window:AddTab({ Name = "Cook", Icon = "lucide:chef-hat", Type = "Single" })
    local CookTabbox = CookTab:AddCenterTabbox("Cook")
    local BuyTab = Window:AddTab({ Name = "Shop", Icon = "lucide:shopping-cart", Type = "Single" })
    local BuyTabbox = BuyTab:AddCenterTabbox("Shop")
    local FishTab = Window:AddTab({ Name = "Fishing", Icon = "lucide:fish", Type = "Single" })
    local FishTabbox = FishTab:AddCenterTabbox("Fishing")
    local TeleportTab = Window:AddTab({ Name = "Teleport", Icon = "lucide:map-pin", Type = "Single" })
    local TeleportTabbox = TeleportTab:AddCenterTabbox("Teleport")
    local StreamerTab = Window:AddTab({ Name = "Streamer", Icon = "lucide:video", Type = "Single" })
    local StreamerTabbox = StreamerTab:AddCenterTabbox("Streamer")
    local SettingsTab = Window:AddTab({ Name = "Settings", Icon = "lucide:settings", Type = "Single" })
    local SettingsTabbox = SettingsTab:AddCenterTabbox("Settings")
    local SubTabServe = MainTabbox:AddTab({ Name = "Auto Serve", Icon = "lucide:utensils" })

    SubTabServe:AddStatusList({
        Name       = "Serve Status",
        UpdateRate = 1,
        ShowColon  = true,
        Rows       = {},
        Update     = function()
            local cart = cartData()
            local rows = {}
            table.insert(rows, { Text = "Status", Value = Stats.status, Tone = S.AutoServe and "Success" or "Muted" })
            table.insert(rows, { Text = "Cart", Value = cart and tostring(cart.State) or "Loading data", Tone = "Muted" })
            local stockTotal, sauceTotal = cartTotals()
            local bagProducts = 0
            local inv = ClientState and ClientState.Data and ClientState.Data.Inventory or {}
            for item, count in pairs(inv) do
                if ItemDefs and ItemDefs.IsProduct and ItemDefs.IsProduct(item) then bagProducts += count end
            end
            table.insert(rows, { Text = "Muatan Gerobak", Value = tostring(stockTotal) .. "/" .. tostring(cart and cart.Capacity or 20) .. " pentol, " .. tostring(sauceTotal) .. "/" .. tostring(cart and cart.SauceCapacity or 40) .. " saus, tas " .. tostring(bagProducts), Tone = stockTotal <= S.RestockAt and "Accent" or "Success" })
            table.insert(rows, { Text = "Orders Waiting", Value = tostring(orderCount()), Tone = "Accent" })
            table.insert(rows, { Text = "Served This Session", Value = tostring(Stats.served), Tone = "Success" })
            table.insert(rows, { Text = "Earned This Session", Value = rupiah(Stats.earned), Tone = "Success" })
            table.insert(rows, { Text = "Quick Serve Left", Value = tostring(quickLeft()) .. " / 30", Tone = "Muted" })
            table.insert(rows, { Text = "Last Result", Value = Stats.last, Tone = "Muted" })
            return rows
        end,
    })

    local ServeGroup = SubTabServe:AddDependencyGroupbox({
        Name        = "Auto Serve / Sell",
        Icon        = "lucide:utensils",
        Collapsible = true,
        Collapsed   = false,
    })

    ServeToggleObj = ServeGroup:AddToggle({
        Name     = "Enable Auto Serve",
        Flag     = "PT_AutoServe",
        Default  = S.AutoServe,
        Callback = function(v) S.AutoServe = v end,
    })

    ServeGroup:AddDropdown({
        Name     = "Serve Mode",
        Flag     = "PT_ServeMode",
        Values   = {"Finish (Tip)", "Quick (No Tip)"},
        Default  = S.ServeMode,
        Multi    = false,
        Callback = function(v) S.ServeMode = FirstValue(v) end,
    })

    ServeGroup:AddSlider({
        Name     = "Serve Score (%)",
        Flag     = "PT_Score",
        Min      = 50,
        Max      = 100,
        Default  = S.Score,
        Rounding = 0,
        Callback = function(v) S.Score = v end,
    })

    ServeGroup:AddSlider({
        Name     = "Serve Delay (s)",
        Flag     = "PT_ServeDelay",
        Min      = 2,
        Max      = 15,
        Default  = S.ServeDelay,
        Rounding = 1,
        Callback = function(v) S.ServeDelay = v end,
    })


    RestockToggleObj = ServeGroup:AddToggle({
        Name     = "Auto Restok Gerobak dari Tas",
        Flag     = "PT_AutoRestock",
        Default  = S.AutoRestock,
        Callback = function(v) S.AutoRestock = v end,
    })

    ServeGroup:AddSlider({
        Name     = "Restok Saat Muatan Sisa",
        Flag     = "PT_RestockAt",
        Min      = 0,
        Max      = 19,
        Default  = S.RestockAt,
        Rounding = 0,
        Callback = function(v) S.RestockAt = v end,
    })


    local SessionGroup = SubTabServe:AddDependencyGroupbox({
        Name        = "Session",
        Icon        = "lucide:play",
        Collapsible = true,
        Collapsed   = false,
    })

    SessionGroup:AddButton({
        Name     = "Serve Next Order Now",
        Callback = function() ForceOnce = true end,
    })

    SessionGroup:AddButton({
        Name     = "Copy Log History",
        Callback = function()
            if setclipboard then pcall(setclipboard, logText()) end
            notify("Log History", tostring(#LogLines) .. " baris, tersimpan di " .. LogFile)
        end,
    })

    SessionGroup:AddButton({
        Name     = "Refresh Orders",
        Callback = function()
            pcall(scanRecovered)
            notify("Auto Serve", tostring(orderCount()) .. " order(s) tracked")
        end,
    })

    local SubTabLoop = MainTabbox:AddTab({ Name = "Auto Loop", Icon = "lucide:repeat" })

    SubTabLoop:AddStatusList({
        Name       = "Loop Status",
        UpdateRate = 1,
        ShowColon  = true,
        Rows       = {},
        Update     = function()
            local recipe = loopRecipe()
            local stock, inCart = loopStock(recipe)
            local rows = {}
            table.insert(rows, { Text = "Fase", Value = LoopStats.phase, Tone = S.AutoLoop and "Success" or "Muted" })
            table.insert(rows, { Text = "Status", Value = LoopStats.status, Tone = "Muted" })
            local savedPos = loadSavedLoopPos()
            table.insert(rows, { Text = "Tempat Jualan", Value = S.LoopPlace .. (S.LoopPlace == "Posisi Saya (Save)" and (savedPos and string.format(" (%.0f, %.0f, %.0f)", savedPos.X, savedPos.Y, savedPos.Z) or " (belum di-save)") or ""), Tone = "Accent" })
            local recipe1 = loopEntry(1)
            local recipe2 = loopEntry(2)
            table.insert(rows, { Text = "Rotasi 1", Value = S.LoopRecipe .. " (" .. loopTags(recipe1) .. ") x" .. tostring(S.LoopBatches) .. " batch (hasil " .. tostring((recipe1 and recipe1.OutputQuantity or 0) * S.LoopBatches) .. ")", Tone = LoopStats.active == 1 and "Success" or "Muted" })
            table.insert(rows, { Text = "Mode Menu", Value = S.LoopMode, Tone = "Accent" })
            if S.LoopMode ~= "1 Menu" then table.insert(rows, { Text = "Rotasi 2", Value = S.LoopRecipe2 .. " (" .. loopTags(recipe2) .. ") x" .. tostring(S.LoopBatches2) .. " batch (hasil " .. tostring((recipe2 and recipe2.OutputQuantity or 0) * S.LoopBatches2) .. ")", Tone = LoopStats.active == 2 and "Success" or "Muted" }) end
            table.insert(rows, { Text = "Stok Tas+Gerobak", Value = tostring(stock) .. " (gerobak " .. tostring(inCart) .. ")", Tone = stock > 0 and "Success" or "Accent" })
            table.insert(rows, { Text = "Siklus Produksi", Value = tostring(LoopStats.cycles), Tone = "Muted" })
            table.insert(rows, { Text = "Last Result", Value = LoopStats.last, Tone = "Muted" })
            return rows
        end,
    })

    local LoopGroup = SubTabLoop:AddDependencyGroupbox({
        Name        = "Auto Loop Jualan + Cook + Beli",
        Icon        = "lucide:repeat",
        Collapsible = true,
        Collapsed   = false,
    })

    local loopPlaces = loopPlaceNames()
    local loopPlaceKnown = false
    for _, name in ipairs(loopPlaces) do
        if name == S.LoopPlace then loopPlaceKnown = true break end
    end
    if not loopPlaceKnown then
        S.LoopPlace = loopPlaces[1]
    end

    LoopGroup:AddDropdown({
        Name     = "Tempat Jualan",
        Flag     = "PT_LoopPlace",
        Values   = loopPlaces,
        Default  = S.LoopPlace,
        Multi    = false,
        Callback = function(v) S.LoopPlace = FirstValue(v) end,
    })

    LoopGroup:AddButton({
        Name = "Save Posisi Sekarang (Tempat Jualan Saya)",
        Callback = function()
            local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if not root then notify("Auto Loop", "Karakter tidak ketemu") return end
            LoopSavedPos = root.Position
            if writefile then
                pcall(writefile, "L2Pentolan_PosisiJualan.txt",
                    string.format("%.2f,%.2f,%.2f", root.Position.X, root.Position.Y, root.Position.Z))
            end
            S.LoopPlace = "Posisi Saya (Save)"
            logHist("LOOP", string.format("Posisi jualan di-save: (%.1f, %.1f, %.1f)", root.Position.X, root.Position.Y, root.Position.Z))
            notify("Auto Loop", string.format("Posisi jualan tersimpan (%.0f, %.0f, %.0f). Tempat Jualan = Posisi Saya (Save)", root.Position.X, root.Position.Y, root.Position.Z))
        end,
    })

    LoopGroup:AddDropdown({
        Name     = "Mode Menu",
        Flag     = "PT_LoopMode",
        Values   = {"1 Menu", "Rotasi 2 Menu"},
        Default  = S.LoopMode,
        Multi    = false,
        Callback = function(v) S.LoopMode = FirstValue(v) end,
    })

    LoopGroup:AddDropdown({
        Name     = "Resep 1 (Menu Aktif)",
        Flag     = "PT_LoopRecipe",
        Values   = RecipeNames,
        Default  = S.LoopRecipe,
        Multi    = false,
        Callback = function(v) S.LoopRecipe = FirstValue(v) end,
    })

    LoopGroup:AddSlider({
        Name     = "Batch Menu 1",
        Flag     = "PT_LoopBatches",
        Min      = 1,
        Max      = 10,
        Default  = S.LoopBatches,
        Rounding = 0,
        Callback = function(v) S.LoopBatches = v end,
    })

    LoopGroup:AddDropdown({
        Name     = "Resep 2 (Rotasi Saja)",
        Flag     = "PT_LoopRecipe2",
        Values   = RecipeNames,
        Default  = S.LoopRecipe2,
        Multi    = false,
        Callback = function(v) S.LoopRecipe2 = FirstValue(v) end,
    })

    LoopGroup:AddSlider({
        Name     = "Batch Menu 2 (Rotasi Saja)",
        Flag     = "PT_LoopBatches2",
        Min      = 1,
        Max      = 10,
        Default  = S.LoopBatches2,
        Rounding = 0,
        Callback = function(v) S.LoopBatches2 = v end,
    })

    LoopToggleObj = LoopGroup:AddToggle({
        Name     = "Enable Auto Loop",
        Flag     = "PT_AutoLoop",
        Default  = S.AutoLoop,
        Callback = function(v) setAutoLoop(v) end,
    })

    local SubTabCook = CookTabbox:AddTab({ Name = "Food", Icon = "lucide:chef-hat" })

    SubTabCook:AddStatusList({
        Name       = "Food Status",
        UpdateRate = 1,
        ShowColon  = true,
        Rows       = {},
        Update     = function()
            local entry = findJob(nil, {Main = true, Main2 = true})
            local rows = {}
            table.insert(rows, { Text = "Status", Value = CookStats.status, Tone = S.AutoCook and "Success" or "Muted" })
            table.insert(rows, { Text = "Recipe", Value = S.CookRecipe, Tone = "Accent" })
            table.insert(rows, { Text = "Production", Value = entry and (tostring(entry.Job.RecipeId) .. " step " .. tostring(entry.Job.Step) .. " " .. tostring(entry.Job.Phase)) or "Empty", Tone = "Muted" })
            table.insert(rows, { Text = "Cooked This Session", Value = tostring(CookStats.cooked), Tone = "Success" })
            table.insert(rows, { Text = "Batches Started", Value = tostring(CookStats.batches), Tone = "Muted" })
            local used, capacity = bagUsed()
            table.insert(rows, { Text = "Tas", Value = tostring(used) .. "/" .. tostring(capacity), Tone = used >= capacity and "Accent" or "Muted" })
            table.insert(rows, { Text = "Last Result", Value = CookStats.last, Tone = "Muted" })
            return rows
        end,
    })

    local CookGroup = SubTabCook:AddDependencyGroupbox({
        Name        = "Food",
        Icon        = "lucide:chef-hat",
        Collapsible = true,
        Collapsed   = false,
    })

    CookToggleObj = CookGroup:AddToggle({
        Name     = "Enable Food",
        Flag     = "PT_AutoCook",
        Default  = S.AutoCook,
        Callback = function(v)
            if v then setAutoCookToggle(true) else S.AutoCook = false end
        end,
    })

    CookAutoBuyToggleObj = CookGroup:AddToggle({
        Name     = "Auto Buy Bahan (belanja dulu kalau kurang)",
        Flag     = "PT_CookAutoBuy",
        Default  = S.CookAutoBuy,
        Callback = function(v) setCookAutoBuy(v) end,
    })

    CookGroup:AddToggle({
        Name     = "Berhenti Saat Tas Penuh",
        Flag     = "PT_CookStopBagFull",
        Default  = S.CookStopBagFull,
        Callback = function(v) S.CookStopBagFull = v end,
    })

    CookGroup:AddDropdown({
        Name     = "Recipe",
        Flag     = "PT_CookRecipe",
        Values   = RecipeNames,
        Default  = S.CookRecipe,
        Multi    = false,
        Callback = function(v) S.CookRecipe = FirstValue(v) end,
    })

    CookGroup:AddSlider({
        Name     = "Jumlah Batch (total dimasak)",
        Flag     = "PT_CookBatches",
        Min      = 1,
        Max      = 10,
        Default  = S.CookBatches,
        Rounding = 0,
        Callback = function(v) S.CookBatches = v end,
    })

    CookGroup:AddToggle({
        Name     = "Ulangi Terus Sampai Bahan Habis",
        Flag     = "PT_CookRepeatTerus",
        Default  = S.CookRepeat,
        Callback = function(v) S.CookRepeat = v end,
    })

    CookGroup:AddSlider({
        Name     = "Stop At Stock (0 = Off)",
        Flag     = "PT_CookTarget",
        Min      = 0,
        Max      = 500,
        Default  = S.CookTarget,
        Rounding = 0,
        Callback = function(v) S.CookTarget = v end,
    })

    CookGroup:AddSlider({
        Name     = "Cook Score (%)",
        Flag     = "PT_CookScore",
        Min      = 50,
        Max      = 100,
        Default  = S.CookScore,
        Rounding = 0,
        Callback = function(v) S.CookScore = v end,
    })


    CookGroup:AddSlider({
        Name     = "Stage Time (%)",
        Flag     = "PT_CookStagePercent",
        Min      = 30,
        Max      = 100,
        Default  = S.CookStagePercent,
        Rounding = 0,
        Callback = function(v) S.CookStagePercent = v end,
    })

    CookGroup:AddToggle({
        Name     = "Teleport To Station",
        Flag     = "PT_CookTeleport",
        Default  = S.CookTeleport,
        Callback = function(v) S.CookTeleport = v end,
    })


    local SubTabSauce = CookTabbox:AddTab({ Name = "Saus", Icon = "lucide:flask-conical" })

    SubTabSauce:AddStatusList({
        Name       = "Saus Status",
        UpdateRate = 1,
        ShowColon  = true,
        Rows       = {},
        Update     = function()
            local entry = findJob(nil, {Sauce = true})
            local rows = {}
            table.insert(rows, { Text = "Status", Value = SauceStats.status, Tone = S.AutoSauce and "Success" or "Muted" })
            table.insert(rows, { Text = "Saus", Value = S.SauceRecipe, Tone = "Accent" })
            table.insert(rows, { Text = "Production", Value = entry and (tostring(entry.Job.RecipeId) .. " step " .. tostring(entry.Job.Step) .. " " .. tostring(entry.Job.Phase)) or "Empty", Tone = "Muted" })
            table.insert(rows, { Text = "Cooked This Session", Value = tostring(SauceStats.cooked), Tone = "Success" })
            table.insert(rows, { Text = "Batches Started", Value = tostring(SauceStats.batches), Tone = "Muted" })
            local used, capacity = bagUsed()
            table.insert(rows, { Text = "Tas", Value = tostring(used) .. "/" .. tostring(capacity), Tone = used >= capacity and "Accent" or "Muted" })
            table.insert(rows, { Text = "Last Result", Value = SauceStats.last, Tone = "Muted" })
            return rows
        end,
    })

    local SauceGroup = SubTabSauce:AddDependencyGroupbox({
        Name        = "Saus",
        Icon        = "lucide:flask-conical",
        Collapsible = true,
        Collapsed   = false,
    })

    SauceToggleObj = SauceGroup:AddToggle({
        Name     = "Enable Saus",
        Flag     = "PT_AutoSauce",
        Default  = S.AutoSauce,
        Callback = function(v)
            if v then setAutoSauceToggle(true) else S.AutoSauce = false end
        end,
    })

    SauceAutoBuyToggleObj = SauceGroup:AddToggle({
        Name     = "Auto Buy Bahan (belanja dulu kalau kurang)",
        Flag     = "PT_CookAutoBuySaus",
        Default  = S.CookAutoBuy,
        Callback = function(v) setCookAutoBuy(v) end,
    })

    SauceGroup:AddDropdown({
        Name     = "Saus",
        Flag     = "PT_SauceRecipe",
        Values   = SauceNames,
        Default  = S.SauceRecipe,
        Multi    = false,
        Callback = function(v) S.SauceRecipe = FirstValue(v) end,
    })

    SauceGroup:AddSlider({
        Name     = "Jumlah Batch Saus (total dimasak)",
        Flag     = "PT_SauceBatches",
        Min      = 1,
        Max      = 10,
        Default  = S.SauceBatches,
        Rounding = 0,
        Callback = function(v) S.SauceBatches = v end,
    })

    SauceGroup:AddSlider({
        Name     = "Stop At Stock (0 = Off)",
        Flag     = "PT_SauceTarget",
        Min      = 0,
        Max      = 500,
        Default  = S.SauceTarget,
        Rounding = 0,
        Callback = function(v) S.SauceTarget = v end,
    })


    local SubTabBuy = BuyTabbox:AddTab({ Name = "Mode Resep", Icon = "lucide:shopping-cart" })
    local SubTabBuyInfo = BuyTabbox:AddTab({ Name = "Kebutuhan", Icon = "lucide:list" })

    SubTabBuyInfo:AddStatusList({
        Name       = "Kebutuhan Bahan",
        UpdateRate = 1,
        ShowColon  = true,
        Rows       = {},
        Update     = function()
            local recipe, rows, total = buyPlan()
            local out = {}
            table.insert(out, { Text = "Status", Value = BuyStats.status, Tone = S.AutoBuy and "Success" or "Muted" })
            if not recipe then
                table.insert(out, { Text = "Resep", Value = S.BuyRecipe .. " (data belum termuat)", Tone = "Muted" })
                return out
            end
            table.insert(out, { Text = "Resep", Value = S.BuyRecipe, Tone = "Accent" })
            table.insert(out, { Text = "Batch", Value = tostring(S.BuyBatches) .. " (hasil " .. tostring((recipe.OutputQuantity or 0) * S.BuyBatches) .. ")", Tone = "Muted" })
            for _, row in ipairs(rows) do
                local value
                if row.Buy > 0 then
                    value = "beli " .. tostring(row.Buy) .. " / butuh " .. tostring(row.Need) .. " / punya " .. tostring(row.Have)
                    if row.Stock ~= nil then value ..= " / stok pasar " .. tostring(row.Stock) end
                else
                    value = "cukup (punya " .. tostring(row.Have) .. " / butuh " .. tostring(row.Need) .. ")"
                end
                table.insert(out, {
                    Text = row.Item .. " - " .. row.VendorName,
                    Value = value,
                    Tone = row.Buy > 0 and "Accent" or "Success",
                })
            end
            table.insert(out, { Text = "Total Biaya", Value = rupiah(total), Tone = "Accent" })
            local cash = ClientState and ClientState.Data and ClientState.Data.Cash
            table.insert(out, { Text = "Uang", Value = cash and rupiah(cash) or "-", Tone = cash and cash >= total and "Success" or "Muted" })
            table.insert(out, { Text = "Rute", Value = #BuyStats.route > 0 and (tostring(BuyStats.routeIndex) .. "/" .. tostring(#BuyStats.route) .. " vendor") or "-", Tone = "Muted" })
            table.insert(out, { Text = "Last Result", Value = BuyStats.last, Tone = "Muted" })
            return out
        end,
    })

    local BuyGroup = SubTabBuy:AddDependencyGroupbox({
        Name        = "Auto Buy - Mode Resep",
        Icon        = "lucide:shopping-cart",
        Collapsible = true,
        Collapsed   = false,
    })

    BuyGroup:AddDropdown({
        Name     = "Resep",
        Flag     = "PT_BuyRecipe",
        Values   = BuyRecipeNames,
        Default  = S.BuyRecipe,
        Multi    = false,
        Callback = function(v) S.BuyRecipe = FirstValue(v) end,
    })

    BuyGroup:AddSlider({
        Name     = "Jumlah Batch",
        Flag     = "PT_BuyBatches",
        Min      = 1,
        Max      = 50,
        Default  = S.BuyBatches,
        Rounding = 0,
        Callback = function(v) S.BuyBatches = v end,
    })

    BuyToggleObj = BuyGroup:AddToggle({
        Name     = "Enable Auto Buy",
        Flag     = "PT_AutoBuy",
        Default  = S.AutoBuy,
        Callback = function(v)
            S.AutoBuy = v
            if v then
                task.spawn(buyRun)
            elseif not BuyStats.running then
                BuyStats.status = "Idle"
            end
        end,
    })

    BuyGroup:AddToggle({
        Name     = "Simpan ke Kulkas Setelah Belanja",
        Flag     = "PT_BuyStoreFridge",
        Default  = S.BuyStoreFridge,
        Callback = function(v) S.BuyStoreFridge = v end,
    })

    BuyGroup:AddToggle({
        Name     = "Pulang Setelah Belanja Selesai",
        Flag     = "PT_BuyReturnHome",
        Default  = S.BuyReturnHome,
        Callback = function(v) S.BuyReturnHome = v end,
    })

    local SubTabEscape = MainTabbox:AddTab({ Name = "Auto Escape", Icon = "lucide:siren" })

    SubTabEscape:AddStatusList({
        Name       = "Escape Status",
        UpdateRate = 1,
        ShowColon  = true,
        Rows       = {},
        Update     = function()
            local rows = {}
            table.insert(rows, { Text = "Status", Value = EscapeStats.status, Tone = S.AutoEscape and "Success" or "Muted" })
            table.insert(rows, { Text = "Patrol", Value = Patrol and (tostring(Patrol.Phase) .. " steps " .. tostring(Patrol.Steps) .. "/3") or "None", Tone = Patrol and "Accent" or "Muted" })
            table.insert(rows, { Text = "Escaped This Session", Value = tostring(EscapeStats.escaped), Tone = "Success" })
            table.insert(rows, { Text = "Caught This Session", Value = tostring(EscapeStats.caught), Tone = "Muted" })
            table.insert(rows, { Text = "Last Result", Value = EscapeStats.last, Tone = "Muted" })
            return rows
        end,
    })

    local EscapeGroup = SubTabEscape:AddDependencyGroupbox({
        Name        = "Auto Escape",
        Icon        = "lucide:siren",
        Collapsible = true,
        Collapsed   = false,
    })

    EscapeGroup:AddToggle({
        Name     = "Enable Auto Escape",
        Flag     = "PT_AutoEscape",
        Default  = S.AutoEscape,
        Callback = function(v) S.AutoEscape = v end,
    })

    EscapeGroup:AddDropdown({
        Name     = "Escape To",
        Flag     = "PT_EscapeTo",
        Values   = {"Home", "Outside Ring"},
        Default  = S.EscapeTo,
        Multi    = false,
        Callback = function(v) S.EscapeTo = FirstValue(v) end,
    })

    EscapeGroup:AddToggle({
        Name     = "Bring Cart",
        Flag     = "PT_EscapeBringCart",
        Default  = S.EscapeBringCart,
        Callback = function(v) S.EscapeBringCart = v end,
    })

    local SubTabSettings = SettingsTabbox:AddTab({ Name = "Settings", Icon = "lucide:settings" })

    local MiscGroup = SubTabSettings:AddDependencyGroupbox({
        Name        = "Misc",
        Icon        = "lucide:settings",
        Collapsible = true,
        Collapsed   = false,
    })

    MiscGroup:AddToggle({
        Name     = "Anti AFK",
        Flag     = "PT_AntiAFK",
        Default  = S.AntiAFK,
        Callback = function(v) S.AntiAFK = v end,
    })


    local SubTabFish = FishTabbox:AddTab({ Name = "Auto Fishing", Icon = "lucide:fish" })

    SubTabFish:AddStatusList({
        Name       = "Fishing Status",
        UpdateRate = 1,
        ShowColon  = true,
        Rows       = {},
        Update     = function()
            local rows = {}
            table.insert(rows, { Text = "Status", Value = FishStats.status, Tone = S.AutoFish and "Success" or "Muted" })
            table.insert(rows, { Text = "Spot Terpilih", Value = S.FishSpot, Tone = "Accent" })
            table.insert(rows, { Text = "Ikan Didapat", Value = tostring(FishStats.caught), Tone = "Success" })
            local used, capacity = bagUsed()
            table.insert(rows, { Text = "Tas", Value = tostring(used) .. "/" .. tostring(capacity), Tone = used >= capacity and "Accent" or "Muted" })
            table.insert(rows, { Text = "Last Result", Value = FishStats.last, Tone = "Muted" })
            return rows
        end,
    })

    local FishGroup = SubTabFish:AddDependencyGroupbox({
        Name        = "Auto Fishing",
        Icon        = "lucide:fish",
        Collapsible = true,
        Collapsed   = false,
    })

    FishGroup:AddDropdown({
        Name     = "Spot Memancing",
        Flag     = "PT_FishSpot",
        Values   = FishSpotNames,
        Default  = S.FishSpot,
        Multi    = false,
        Callback = function(v) S.FishSpot = FirstValue(v) end,
    })

    FishGroup:AddButton({
        Name     = "Teleport ke Spot",
        Callback = function() teleportToFishSpot() end,
    })

    FishToggleObj = FishGroup:AddToggle({
        Name     = "Auto Memancing (di tempat)",
        Flag     = "PT_AutoFish",
        Default  = S.AutoFish,
        Callback = function(v)
            S.AutoFish = v
            -- Fishing and Auto Loop both teleport the character;
            -- never let them run together (Andre's 2026-12-27 log
            -- had LOOP production interleaved with FISH lines).
            if v and S.AutoLoop then
                logHist("FISH", "Auto Memancing dinyalakan, Auto Loop dimatikan")
                notify("Auto Fishing", "Auto Loop dimatikan supaya tidak teleport di tengah mancing")
                setAutoLoop(false)
            end
        end,
    })

    SellToggleObj = FishGroup:AddToggle({
        Name     = "Auto Sell (jual semua sekarang)",
        Flag     = "PT_AutoSellNow",
        Default  = false,
        Callback = function(v)
            S.FishAutoSell = v
            if v then
                task.spawn(function()
                    local okSell, errSell = pcall(sellAllFish)
                    if not okSell then
                        logHist("FISH", "Auto Sell error: " .. tostring(errSell))
                        SellingFish = false
                        setAutoSellToggle(false)
                    end
                end)
            end
        end,
    })

    setAutoSellToggle(false)

    FishGroup:AddSlider({
        Name     = "Target Ikan (0 = Off)",
        Flag     = "PT_FishTarget",
        Min      = 0,
        Max      = 200,
        Default  = S.FishTarget,
        Rounding = 0,
        Callback = function(v) S.FishTarget = v end,
    })

    FishGroup:AddSlider({
        Name     = "Waktu Tarik Minimum (detik)",
        Flag     = "PT_FishFightTime",
        Min      = 3,
        Max      = 30,
        Default  = S.FishFightTime,
        Rounding = 0,
        Callback = function(v) S.FishFightTime = v end,
    })

    local SubTabPlaces = TeleportTabbox:AddTab({ Name = "Places", Icon = "lucide:map-pin" })

    local TeleportGroup = SubTabPlaces:AddDependencyGroupbox({
        Name        = "Teleport",
        Icon        = "lucide:map-pin",
        Collapsible = true,
        Collapsed   = false,
    })

    BringCartToggleObj = TeleportGroup:AddToggle({
        Name     = "Bring Cart",
        Flag     = "PT_TeleportBringCart",
        Default  = S.TeleportBringCart,
        Callback = function(v) S.TeleportBringCart = v end,
    })

    local mainPlaces, streetPlaces, lapakPlaces = teleportPlaces()

    -- All teleport buttons use the direct CFrame path (like Lapak), never
    -- TownRemote: the official TownRemote teleport is gated at level 10.
    -- The Bring Cart toggle only decides whether the cart comes along.
    local function teleportButton(place)
        local position = place.Position()
        if not position then
            logHist("TELEPORT", "Posisi " .. place.Name .. " tidak ketemu")
            notify("Teleport", place.Name .. " position not found yet")
            warn("[L2 HUB Pentolan] Teleport position not found: " .. place.Name)
            return
        end
        logHist("TELEPORT", string.format("Ke %s (%.1f, %.1f, %.1f) bawaGerobak=%s", place.Name, position.X, position.Y, position.Z, tostring(S.TeleportBringCart)))
        local ok, cartBrought = teleportTo(position, S.TeleportBringCart, place.Look)
        if not ok then
            notify("Teleport", "Teleport to " .. place.Name .. " failed")
        elseif S.TeleportBringCart and not cartBrought then
            notify("Teleport", "Teleported to " .. place.Name .. " (cart left behind)")
        else
            notify("Teleport", "Teleported to " .. place.Name)
        end
    end

    for _, place in ipairs(mainPlaces) do
        TeleportGroup:AddButton({
            Name     = place.Name,
            Callback = function() teleportButton(place) end,
        })
    end

    local StreetGroup = SubTabPlaces:AddDependencyGroupbox({
        Name        = "Streets",
        Icon        = "lucide:route",
        Collapsible = true,
        Collapsed   = true,
    })

    for _, place in ipairs(streetPlaces) do
        StreetGroup:AddButton({
            Name     = place.Name,
            Callback = function() teleportButton(place) end,
        })
    end

    local LapakGroup = SubTabPlaces:AddDependencyGroupbox({
        Name        = "Lapak",
        Icon        = "lucide:store",
        Collapsible = true,
        Collapsed   = true,
    })

    for _, place in ipairs(lapakPlaces) do
        LapakGroup:AddButton({
            Name     = place.Name,
            Callback = function() teleportButton(place) end,
        })
    end

    -- Area Jualan (2026-12-28, from BusinessDefinitions Areas/AreaBonus +
    -- Config Patrol): only Jalan Raya is Restricted (patrolled); every
    -- other street is legal. Groups show the price bonus per kawasan.
    -- Positions resolve live from StreetZones like the Streets buttons;
    -- Bring Cart toggle in Places applies here too.
    local SubTabArea = TeleportTabbox:AddTab({ Name = "Area Jualan", Icon = "lucide:map-pin" })
    local areaOfStreet = {
        ["Jalan Raya"] = "Rawan", ["Gang Pasar"] = "Kota", ["Gang Jajan"] = "Kota",
        ["Gang Mawar"] = "Perumahan", ["Gang Melati"] = "Perumahan",
        ["Gang Kenanga"] = "Perumahan", ["Gang Dahlia"] = "Perumahan",
        ["Gang Kebun"] = "Perumahan",
        ["Lingkar Utara"] = "Lingkar", ["Lingkar Timur"] = "Lingkar",
        ["Lingkar Selatan"] = "Lingkar", ["Lingkar Barat"] = "Lingkar",
        ["Kampung Atas"] = "Kampung", ["Kampung Timur"] = "Kampung",
        ["Kampung Sawah"] = "Kampung", ["Kampung Duku"] = "Kampung",
        ["Dusun Utara"] = "Kampung", ["Dusun Selatan"] = "Kampung",
        ["Gang Sawah"] = "Kampung", ["Jalan Kali"] = "Kampung",
        ["Jalan Bukit"] = "Kampung",
        ["Puncak Sari"] = "Wisata", ["Kebun Teh Puncak"] = "Wisata",
        ["Kawah Biru"] = "Wisata", ["Ngarai Merah"] = "Wisata",
        ["Bukit Karst"] = "Wisata", ["Bukit Savana"] = "Wisata",
        ["Pantai Selatan"] = "Wisata", ["Terasering Selatan"] = "Wisata",
        ["Hutan Pinus"] = "Wisata", ["Padang Merah"] = "Wisata",
        ["Dataran Bunga"] = "Wisata", ["Dataran Sayur"] = "Wisata",
    }
    local areaGroups = {
        {Key = "Kampung",   Name = "Kampung Aman +12%"},
        {Key = "Lingkar",   Name = "Lingkar Aman +8%"},
        {Key = "Perumahan", Name = "Perumahan Aman +5%"},
        {Key = "Kota",      Name = "Kota Aman"},
        {Key = "Lainnya",   Name = "Lainnya Aman"},
        {Key = "Rawan",     Name = "Rawan Petugas"},
    }
    local streetsByArea = {}
    for _, place in ipairs(streetPlaces) do
        local key = areaOfStreet[place.Name] or "Lainnya"
        streetsByArea[key] = streetsByArea[key] or {}
        table.insert(streetsByArea[key], place)
    end
    -- Wisata areas are not StreetZones (that is why they were missing).
    -- Exact stand points + facing recorded by Andre in game
    -- (Pentolan_TitikTeleport_Log.txt, 2026-12-29), replacing the old
    -- WilayahMap region-centre guesses. Note: Andre's log labelled
    -- point 12 "Dataran Bunga" twice; its coordinates sit on the
    -- Dataran Sayur centre, so it is stored as Dataran Sayur.
    local wisataPlaces = {
        {Name = "Puncak Sari", Pos = Vector3.new(1208.73, 63.35, 1090.48), Look = Vector3.new(1.00, 0, -0.02)},
        {Name = "Pantai Selatan", Pos = Vector3.new(-68.82, 3.50, 1454.96), Look = Vector3.new(-0.02, 0, 1.00)},
        {Name = "Kebun Teh Puncak", Pos = Vector3.new(-351.60, 95.32, -1563.41), Look = Vector3.new(-0.10, 0, -1.00)},
        {Name = "Kawah Biru", Pos = Vector3.new(1169.19, 133.30, -1548.62), Look = Vector3.new(-0.12, 0, 0.99)},
        {Name = "Ngarai Merah", Pos = Vector3.new(-1736.23, 33.30, -468.53), Look = Vector3.new(0.93, 0, -0.37)},
        {Name = "Bukit Karst", Pos = Vector3.new(-1581.72, 65.32, -1434.81), Look = Vector3.new(-0.98, 0, -0.19)},
        {Name = "Bukit Savana", Pos = Vector3.new(1835.68, 67.32, -515.40), Look = Vector3.new(-0.99, 0, -0.14)},
        {Name = "Terasering Selatan", Pos = Vector3.new(-1208.71, 39.30, 1462.93), Look = Vector3.new(0.02, 0, 1.00)},
        {Name = "Hutan Pinus", Pos = Vector3.new(-691.92, 23.30, -1080.54), Look = Vector3.new(-0.02, 0, 1.00)},
        {Name = "Padang Merah", Pos = Vector3.new(-1129.74, 19.32, -721.26), Look = Vector3.new(0.91, 0, 0.41)},
        {Name = "Dataran Bunga", Pos = Vector3.new(1036.76, 33.30, -516.95), Look = Vector3.new(-0.91, 0, -0.42)},
        {Name = "Dataran Sayur", Pos = Vector3.new(-1199.65, 15.32, 437.47), Look = Vector3.new(0.98, 0, -0.22)},
    }
    local wisataBox = SubTabArea:AddDependencyGroupbox({
        Name        = "Wisata Aman +30%",
        Icon        = "lucide:map-pin",
        Collapsible = true,
        Collapsed   = false,
    })
    for _, spot in ipairs(wisataPlaces) do
        wisataBox:AddButton({
            Name = spot.Name,
            Callback = function()
                teleportButton({Name = spot.Name, Look = spot.Look,
                    Position = function() return spot.Pos end})
            end,
        })
    end

    for _, group in ipairs(areaGroups) do
        local list = streetsByArea[group.Key]
        if list and #list > 0 then
            local box = SubTabArea:AddDependencyGroupbox({
                Name        = group.Name,
                Icon        = "lucide:route",
                Collapsible = true,
                Collapsed   = group.Key ~= "Kampung",
            })
            for _, place in ipairs(list) do
                box:AddButton({
                    Name     = group.Key == "Rawan" and (place.Name .. " (Patroli)") or place.Name,
                    Callback = function() teleportButton(place) end,
                })
            end
        end
    end
    if #lapakPlaces > 0 then
        local lapakBox = SubTabArea:AddDependencyGroupbox({
            Name        = "Lapak Aman +10% (Sewa)",
            Icon        = "lucide:store",
            Collapsible = true,
            Collapsed   = true,
        })
        for _, place in ipairs(lapakPlaces) do
            lapakBox:AddButton({
                Name     = place.Name,
                Callback = function() teleportButton(place) end,
            })
        end
    end

    -- Vendor NPC list: each button teleports to the stand point in front of
    -- that vendor's "Belanja" prompt. Uses the same Bring Cart toggle above.
    local SubTabVendor = TeleportTabbox:AddTab({ Name = "Vendor", Icon = "lucide:store" })
    local pasarVendors, otherVendors = vendorPlaces()

    local VendorPasarGroup = SubTabVendor:AddDependencyGroupbox({
        Name        = "Vendor Pasar",
        Icon        = "lucide:store",
        Collapsible = true,
        Collapsed   = false,
    })

    for _, place in ipairs(pasarVendors) do
        VendorPasarGroup:AddButton({
            Name     = place.Name,
            Callback = function() teleportButton(place) end,
        })
    end

    local VendorLainGroup = SubTabVendor:AddDependencyGroupbox({
        Name        = "Vendor Lainnya",
        Icon        = "lucide:shopping-basket",
        Collapsible = true,
        Collapsed   = false,
    })

    for _, place in ipairs(otherVendors) do
        VendorLainGroup:AddButton({
            Name     = place.Name,
            Callback = function() teleportButton(place) end,
        })
    end

    local SubTabStreamer = StreamerTabbox:AddTab({ Name = "Streamer", Icon = "lucide:video" })

    local StreamerGroup = SubTabStreamer:AddDependencyGroupbox({
        Name        = "Streamer Options",
        Icon        = "lucide:video",
        Collapsible = true,
        Collapsed   = false,
    })

    StreamerGroup:AddToggle({
        Name     = "Stream Mode (Hide Nama)",
        Flag     = "PT_StreamMode",
        Default  = S.StreamMode,
        Callback = function(v)
            S.StreamMode = v
            Streamer.Set(v)
        end,
    })

    MiscGroup:AddToggle({
        Name     = "Notifications",
        Flag     = "PT_Notify",
        Default  = S.Notify,
        Callback = function(v) S.Notify = v end,
    })
end

BuildHubUI()

local okLogic, errLogic = pcall(startLogic)
if not okLogic then
    warn("[L2 HUB Pentolan] Logic error: " .. tostring(errLogic))
    pcall(function() Window:Notify({ Title = "L2 HUB", Content = "Logic error: " .. tostring(errLogic), Duration = 6 }) end)
end
