local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local TimeString = os.date("%H%M%S")
local LogFileName = "UniversalDump_" .. tostring(game.PlaceId) .. "_" .. TimeString .. ".txt"

if not writefile then
    warn("Eksekutor lu nggak support writefile!")
    return
end

local CONFIG = {
    MaxDepthReplicatedStorage = 8,
    MaxDepthWorkspace = 3,
    MaxDepthPlayer = 3,
    MaxDepthCharacter = 2,
    MaxDepthPlayerGui = 4,
    MaxDepthBackpack = 2,
    MaxChildrenPerNode = 80,
    GroupThreshold = 3,
    DescendantScanBudget = 500,
    DescendantScanDepth = 6,
}

local STATS = { Dumped = 0, Skipped = 0, Grouped = 0, Truncated = 0 }

local DECOR_CLASSES = {
    Part=true, MeshPart=true, UnionOperation=true, NegateOperation=true,
    WedgePart=true, CornerWedgePart=true, TrussPart=true,
    SpawnLocation=true, Seat=true, VehicleSeat=true,
    Decal=true, Texture=true, SurfaceAppearance=true,
    Beam=true, Trail=true, ParticleEmitter=true,
    Fire=true, Smoke=true, Sparkles=true,
    PointLight=true, SpotLight=true, SurfaceLight=true,
    Highlight=true, SelectionBox=true, BoxHandleAdornment=true,
    Sound=true, Attachment=true, Bone=true,
    Motor6D=true, Weld=true, WeldConstraint=true, Snap=true, ManualWeld=true,
    SpecialMesh=true, BlockMesh=true, CylinderMesh=true, FileMesh=true,
    Accessory=true, Hat=true, CharacterMesh=true, BodyColors=true,
    Shirt=true, Pants=true, ShirtGraphic=true,
    UICorner=true, UIStroke=true, UIGradient=true, UIPadding=true,
    UIListLayout=true, UIGridLayout=true, UIPageLayout=true, UITableLayout=true,
    UIScale=true, UIAspectRatioConstraint=true, UISizeConstraint=true,
    Camera=true,
    Humanoid=true, HumanoidDescription=true, Animator=true,
    BodyPartDescription=true,
    NumberValue=true, StringValue=true, BoolValue=true,
    ObjectValue=true, CFrameValue=true, Vector3Value=true, Color3Value=true,
    IntValue=true, IntConstrainedValue=true, RayValue=true,
    Pose=true, Keyframe=true, KeyframeMarker=true,
    Animation=true, AnimationController=true,
    BallSocketConstraint=true, HingeConstraint=true, RopeConstraint=true,
    SpringConstraint=true, RodConstraint=true, UniversalConstraint=true,
    NoCollisionConstraint=true, RigidConstraint=true, AnimationConstraint=true,
    WrapTarget=true, WrapLayer=true, FaceControls=true,
    ProximityPrompt=true, TouchTransmitter=true,
    CurveAnimation=true, KeyframeSequence=true,
    Configuration=true, ArcHandles=true, Handles=true, SelectionSphere=true,
    Sky=true, Atmosphere=true, Clouds=true, BloomEffect=true,
    BlurEffect=true, ColorCorrectionEffect=true, SunRaysEffect=true,
    DepthOfFieldEffect=true, TerrainDetail=true, TerrainRegion=true,
    Motor=true, Rotate=true, RocketPropulsion=true, BodyAngularVelocity=true,
    BodyForce=true, BodyGyro=true, BodyPosition=true, BodyThrust=true,
    BodyVelocity=true, VectorForce=true, LinearVelocity=true,
    AlignOrientation=true, AlignPosition=true,
    Explosion=true, Smoke=true,
}

local INTERESTING_CLASSES = {
    Script=true, LocalScript=true, ModuleScript=true,
    RemoteEvent=true, RemoteFunction=true,
    BindableEvent=true, BindableFunction=true,
    UnreliableRemoteEvent=true,
}

local SKIP_ATTR_KEYS = {
    EmitCount=true, EmitDelay=true, EmitDuration=true,
    OriginalRate=true, Delay=true,
}

local function SafeInfo(id)
    local ok, res = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(id)
    end)
    if ok and type(res) == "table" then
        return tostring(res.Name or "Unknown")
    end
    return "Unknown"
end

local function WriteLog(text)
    pcall(appendfile, LogFileName, text .. "\n")
end

local function TypeTag(v)
    local t = typeof(v)
    if t == "Instance" then
        return "Instance<" .. v.ClassName .. ":" .. v.Name .. ">"
    elseif t == "Vector3" then
        return string.format("Vector3(%.2f,%.2f,%.2f)", v.X, v.Y, v.Z)
    elseif t == "CFrame" then
        return "CFrame"
    elseif t == "table" then
        return "table[" .. tostring(#v) .. "]"
    elseif t == "EnumItem" then
        return "Enum." .. tostring(v.EnumType) .. "." .. tostring(v.Name)
    elseif t == "NumberRange" then
        return "NumberRange(" .. tostring(v.Min) .. "," .. tostring(v.Max) .. ")"
    end
    return t .. " (" .. tostring(v) .. ")"
end

local function HasInterestingDescendant(inst, depth, budget)
    depth = depth or 0
    if depth > CONFIG.DescendantScanDepth then return false end
    budget = budget or { n = 0 }
    if budget.n > CONFIG.DescendantScanBudget then return false end
    budget.n = budget.n + 1

    local ok, children = pcall(function() return inst:GetChildren() end)
    if not ok or not children then return false end
    for _, c in ipairs(children) do
        if INTERESTING_CLASSES[c.ClassName] then return true end
    end
    for _, c in ipairs(children) do
        if HasInterestingDescendant(c, depth + 1, budget) then return true end
    end
    return false
end

local function DumpAttributes(instance, indent)
    local ok, attrs = pcall(function() return instance:GetAttributes() end)
    if not ok or not attrs then return end
    local keys = {}
    for k, v in pairs(attrs) do
        if not SKIP_ATTR_KEYS[k] then
            if typeof(v) ~= "number" or v ~= 0 then
                table.insert(keys, k)
            end
        end
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        WriteLog(indent .. "[Attr] " .. tostring(k) .. " = " .. TypeTag(attrs[k]))
    end
end

local function DumpRemoteInfo(instance, indent)
    pcall(function()
        local path = "?"
        pcall(function() path = instance:GetFullName() end)
        WriteLog(indent .. "[REMOTE] " .. instance.Name)
        WriteLog(indent .. "  Path  : " .. path)
        WriteLog(indent .. "  Class : " .. instance.ClassName)
        if getconnections then
            local ok1, conns = pcall(getconnections, instance.OnClientEvent)
            if ok1 and type(conns) == "table" then
                WriteLog(indent .. "  [Listeners: " .. tostring(#conns) .. "]")
            end
        end
    end)
end

local function DumpScriptInfo(instance, indent)
    pcall(function()
        local path = "?"
        pcall(function() path = instance:GetFullName() end)
        WriteLog(indent .. "[SCRIPT] " .. instance.Name)
        WriteLog(indent .. "  Path  : " .. path)
        WriteLog(indent .. "  Class : " .. instance.ClassName)
        WriteLog(indent .. "  Parent: " .. (instance.Parent and instance.Parent:GetFullName() or "nil"))

        local okE, enabled = pcall(function() return instance.Enabled end)
        if okE and enabled ~= nil then
            WriteLog(indent .. "  Enabled: " .. tostring(enabled))
        end

        local okR, rc = pcall(function() return instance.RunContext end)
        if okR and rc ~= nil then
            WriteLog(indent .. "  RunContext: " .. tostring(rc))
        end

        local okS, src = pcall(function() return instance.Source end)
        if okS and type(src) == "string" and #src > 0 then
            local preview = src:sub(1, 120):gsub("\n", "\\n")
            WriteLog(indent .. "  Source[" .. #src .. " chars]: " .. preview .. (#src > 120 and "..." or ""))
        end
    end)
end

local function BaseName(name)
    local base = name:gsub("[%._%- ]*%d+$", "")
    if base == "" then base = name end
    return base
end

local function DumpDirectory(instance, maxDepth, currentDepth, inWorkspace)
    currentDepth = currentDepth or 0
    inWorkspace = inWorkspace or false
    local indent = string.rep("  ", currentDepth)
    if not instance then return end

    local okc, children = pcall(function() return instance:GetChildren() end)
    if not okc or not children then return end
    table.sort(children, function(a, b) return a.Name < b.Name end)

    local groups = {}
    local order = {}
    for _, child in ipairs(children) do
        local key = child.ClassName .. "|" .. BaseName(child.Name)
        if not groups[key] then
            groups[key] = {}
            table.insert(order, key)
        end
        table.insert(groups[key], child)
    end

    local counted = 0
    for _, key in ipairs(order) do
        if counted >= CONFIG.MaxChildrenPerNode then
            local remaining = #children - counted
            WriteLog(indent .. "... [truncated, +" .. remaining .. " more children]")
            STATS.Truncated = STATS.Truncated + remaining
            break
        end

        local group = groups[key]
        local rep = group[1]
        local cls = rep.ClassName

        local groupInteresting = false
        for _, g in ipairs(group) do
            if INTERESTING_CLASSES[g.ClassName] then
                groupInteresting = true
                break
            end
        end
        if not groupInteresting and #group >= CONFIG.GroupThreshold then
            local scanBudget = { n = 0 }
            for _, g in ipairs(group) do
                if HasInterestingDescendant(g, 0, scanBudget) then
                    groupInteresting = true
                    break
                end
            end
        end

        local shouldSkip = false
        if inWorkspace and DECOR_CLASSES[cls] and not groupInteresting then
            shouldSkip = true
        end

        if shouldSkip then
            STATS.Skipped = STATS.Skipped + #group
            counted = counted + #group
        elseif #group >= CONFIG.GroupThreshold and not groupInteresting then
            WriteLog(indent .. "- " .. BaseName(rep.Name) .. "# (" .. cls .. ") x" .. #group .. " [bulk-skipped]")
            STATS.Grouped = STATS.Grouped + #group
            counted = counted + #group
        else
            local toDump = group
            if #group >= CONFIG.GroupThreshold and not groupInteresting then
                toDump = { group[1] }
            end

            for _, child in ipairs(toDump) do
                if counted >= CONFIG.MaxChildrenPerNode then break end
                counted = counted + 1
                STATS.Dumped = STATS.Dumped + 1

                local tag = ""
                local c = child.ClassName
                if INTERESTING_CLASSES[c] then
                    tag = " [" .. c .. "]"
                elseif child:IsA("ValueBase") then
                    local okv, val = pcall(function() return child.Value end)
                    tag = " [Value=" .. tostring(okv and val or "?") .. "]"
                end

                local extra = ""
                if #group >= CONFIG.GroupThreshold and not groupInteresting and child == group[1] then
                    extra = " (first of x" .. #group .. ")"
                end

                WriteLog(indent .. "- " .. child.Name .. " (" .. c .. ")" .. tag .. extra)

                if INTERESTING_CLASSES[c] then
                    DumpAttributes(child, indent .. "  ")
                end

                if child:IsA("RemoteEvent") or child:IsA("RemoteFunction")
                    or child:IsA("BindableEvent") or child:IsA("BindableFunction")
                    or child:IsA("UnreliableRemoteEvent") then
                    DumpRemoteInfo(child, indent .. "  ")
                end

                if child:IsA("Script") or child:IsA("ModuleScript") or child:IsA("LocalScript") then
                    DumpScriptInfo(child, indent .. "  ")
                end

                if currentDepth < maxDepth and not DECOR_CLASSES[c] then
                    pcall(DumpDirectory, child, maxDepth, currentDepth + 1, inWorkspace)
                end
            end
        end
    end
end

writefile(LogFileName, "=== UNIVERSAL GAME ARCHITECTURE DUMP (CLEAN) ===\n")
appendfile(LogFileName, "Game ID     : " .. tostring(game.PlaceId) .. "\n")
appendfile(LogFileName, "Game Name   : " .. SafeInfo(game.PlaceId) .. "\n")
appendfile(LogFileName, "JobId       : " .. tostring(game.JobId) .. "\n")
appendfile(LogFileName, "Waktu Scan  : " .. os.date("%Y-%m-%d %H:%M:%S") .. "\n")
appendfile(LogFileName, "Eksekutor   : " .. tostring(identifyexecutor and identifyexecutor() or "Unknown") .. "\n")

print("[UnivDump] Scanning ReplicatedStorage...")
WriteLog("\n\n========== REPLICATED STORAGE ==========")
pcall(DumpDirectory, ReplicatedStorage, CONFIG.MaxDepthReplicatedStorage, 0, false)

print("[UnivDump] Scanning Workspace (filtered)...")
WriteLog("\n\n========== WORKSPACE (filtered) ==========")
pcall(DumpDirectory, Workspace, CONFIG.MaxDepthWorkspace, 0, true)

print("[UnivDump] Scanning LocalPlayer...")
WriteLog("\n\n========== LOCALPLAYER ==========")
pcall(DumpDirectory, LocalPlayer, CONFIG.MaxDepthPlayer, 0, false)

print("[UnivDump] Scanning Character...")
WriteLog("\n\n========== CHARACTER ==========")
if LocalPlayer.Character then
    pcall(DumpDirectory, LocalPlayer.Character, CONFIG.MaxDepthCharacter, 0, false)
else
    WriteLog("  [KARAKTER BELUM SPAWN]")
end

print("[UnivDump] Scanning PlayerGui...")
WriteLog("\n\n========== PLAYERGUI ==========")
local pg = LocalPlayer:FindFirstChild("PlayerGui")
if pg then
    pcall(DumpDirectory, pg, CONFIG.MaxDepthPlayerGui, 0, false)
else
    WriteLog("  [PLAYERGUI NOT FOUND]")
end

print("[UnivDump] Scanning Backpack...")
WriteLog("\n\n========== BACKPACK ==========")
local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
if bp then
    pcall(DumpDirectory, bp, CONFIG.MaxDepthBackpack, 0, false)
else
    WriteLog("  [BACKPACK NOT FOUND]")
end

WriteLog("\n\n========== SUMMARY ==========")
WriteLog("Dumped    : " .. tostring(STATS.Dumped))
WriteLog("Skipped   : " .. tostring(STATS.Skipped))
WriteLog("Grouped   : " .. tostring(STATS.Grouped))
WriteLog("Truncated : " .. tostring(STATS.Truncated))
WriteLog("\n=== DUMP END ===")

print(("[UnivDump] Selesai! File: %s | Dumped:%d Skipped:%d Grouped:%d")
    :format(LogFileName, STATS.Dumped, STATS.Skipped, STATS.Grouped))

pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", {
        Title = "UnivDump Selesai!",
        Text = string.format("Dumped:%d Skipped:%d", STATS.Dumped, STATS.Skipped),
        Duration = 5
    })
end)