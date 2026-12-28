-- DexFolderExport | read-only explorer for authorized Roblox client QA
-- Executor workspace APIs are nonstandard. No remote requests or game edits.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local player = Players.LocalPlayer
if not player then return end
local parent = player:WaitForChild("PlayerGui")
local old = parent:FindFirstChild("DexFolderExport")
if old then old:Destroy() end

local FS = {write = writefile, mkdir = makefolder, isdir = isfolder}
local decode = decompile
local function new(class, p, props)
    local o = Instance.new(class)
    for k,v in pairs(props or {}) do o[k] = v end
    o.Parent = p
    return o
end
local C = {bg=Color3.fromRGB(24,26,31), panel=Color3.fromRGB(33,36,42), row=Color3.fromRGB(42,46,54), text=Color3.fromRGB(232,236,241), muted=Color3.fromRGB(166,175,188), green=Color3.fromRGB(31,121,88), blue=Color3.fromRGB(48,83,130)}
local function button(p, txt, pos, size, color)
    return new("TextButton",p,{Text=txt,Position=pos,Size=size,BackgroundColor3=color or C.row,BorderSizePixel=0,TextColor3=C.text,Font=Enum.Font.GothamMedium,TextSize=13,AutoButtonColor=true})
end
local function label(p, txt, pos, size)
    return new("TextLabel",p,{Text=txt,Position=pos,Size=size,BackgroundTransparency=1,TextColor3=C.muted,Font=Enum.Font.Gotham,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd})
end
local gui = new("ScreenGui",parent,{Name="DexFolderExport",ResetOnSpawn=false,DisplayOrder=100,IgnoreGuiInset=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
local frame = new("Frame",gui,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.94,.84),BackgroundColor3=C.bg,BorderSizePixel=0,ClipsDescendants=true})
local limit = new("UISizeConstraint",frame,{MaxSize=Vector2.new(650,620)})
new("UICorner",frame,{CornerRadius=UDim.new(0,9)})
local bar = new("Frame",frame,{Size=UDim2.new(1,0,0,38),BackgroundColor3=C.panel,BorderSizePixel=0,Active=true})
local title = label(bar,"DEX / Folder Export",UDim2.fromOffset(12,0),UDim2.new(1,-95,1,0))
title.TextColor3=C.text; title.TextSize=15; title.Font=Enum.Font.GothamBold
local mini=button(bar,"–",UDim2.new(1,-76,0,4),UDim2.fromOffset(32,30))
local close=button(bar,"×",UDim2.new(1,-38,0,4),UDim2.fromOffset(32,30))
local body=new("Frame",frame,{Position=UDim2.fromOffset(8,43),Size=UDim2.new(1,-16,1,-49),BackgroundTransparency=1})
local search=new("TextBox",body,{Position=UDim2.fromOffset(0,0),Size=UDim2.new(1,-155,0,34),BackgroundColor3=C.panel,BorderSizePixel=0,TextColor3=C.text,PlaceholderColor3=C.muted,PlaceholderText="Search name / class",Text="",ClearTextOnFocus=false,Font=Enum.Font.Gotham,TextSize=13})
local find=button(body,"Search",UDim2.new(1,-150,0,0),UDim2.fromOffset(72,34))
local refresh=button(body,"Tree",UDim2.new(1,-73,0,0),UDim2.fromOffset(73,34))
local chosen=label(body,"Selected: none",UDim2.fromOffset(2,38),UDim2.new(1,-4,0,24))
local list=new("ScrollingFrame",body,{Position=UDim2.fromOffset(0,65),Size=UDim2.new(1,0,1,-150),BackgroundColor3=C.panel,BorderSizePixel=0,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=5,ScrollingDirection=Enum.ScrollingDirection.Y})
new("UIListLayout",list,{SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,1)})
local export=button(body,"Export selected",UDim2.new(0,0,1,-79),UDim2.new(.72,-3,0,34),C.green)
local cancel=button(body,"Cancel",UDim2.new(.72,3,1,-79),UDim2.new(.28,-3,0,34))
local status=label(body,"Select an item, then export.",UDim2.new(0,2,1,-41),UDim2.new(1,-4,0,20))
local location=label(body,"Output: executor workspace/DexExports",UDim2.new(0,2,1,-21),UDim2.new(1,-4,0,20))

local connections={}
local drag, start, origin
bar.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
        drag=i; start=i.Position; origin=frame.Position
    end
end)
connections[#connections+1]=UIS.InputChanged:Connect(function(i)
    if not drag then return end
    if i==drag or (drag.UserInputType==Enum.UserInputType.MouseButton1 and i.UserInputType==Enum.UserInputType.MouseMovement) then
        local d=i.Position-start
        local cam=workspace.CurrentCamera
        if cam then
            local vp=cam.ViewportSize
            local x=math.clamp(origin.X.Scale*vp.X+origin.X.Offset+d.X,40,math.max(40,vp.X-40))
            local y=math.clamp(origin.Y.Scale*vp.Y+origin.Y.Offset+d.Y,30,math.max(30,vp.Y-30))
            frame.Position=UDim2.fromOffset(x,y)
        end
    end
end)
connections[#connections+1]=UIS.InputEnded:Connect(function(i) if i==drag then drag=nil end end)
local minimized=false
mini.Activated:Connect(function()
    minimized=not minimized; body.Visible=not minimized
    frame.Size=minimized and UDim2.new(.94,0,0,38) or UDim2.fromScale(.94,.84)
    mini.Text=minimized and "+" or "–"
end)

local alive,busy,stop=true,false,false
local selected,selectedButton=nil,nil
local expanded={}
local generation=0
local function children(o)
    local ok,a=pcall(function() return o:GetChildren() end)
    if not ok then return {},tostring(a) end
    local out={}
    for _,v in ipairs(a) do if v~=gui then out[#out+1]=v end end
    return out
end
local function scriptObject(o) return o:IsA("LuaSourceContainer") end
local function full(o)
    local ok,v=pcall(function() return o:GetFullName() end)
    return ok and v or o.Name
end
local function clearRows()
    selectedButton=nil
    for _,o in ipairs(list:GetChildren()) do if o:IsA("GuiObject") then o:Destroy() end end
end
local function selectItem(o,b)
    if selectedButton and selectedButton.Parent then selectedButton.BackgroundColor3=C.row end
    selected=o; selectedButton=b; b.BackgroundColor3=C.blue
    chosen.Text="Selected: "..full(o)
end
local function sorted(o)
    local a=children(o)
    table.sort(a,function(x,y) return x.Name:lower()<y.Name:lower() end)
    return a
end
local renderTree
local function row(o,depth,order,isSearch)
    local r=new("Frame",list,{Size=UDim2.new(1,-5,0,31),BackgroundTransparency=1,LayoutOrder=order})
    local indent=math.min(depth*15,120)
    local kids=children(o)
    local arrow=button(r,#kids>0 and (expanded[o] and "−" or "+") or "·",UDim2.fromOffset(indent,0),UDim2.fromOffset(29,31),C.panel)
    local kind=scriptObject(o) and "[Lua] " or (o:IsA("Folder") and "[Folder] " or "")
    local text=isSearch and full(o) or o.Name
    local b=button(r,kind..text.."  ("..o.ClassName..")",UDim2.fromOffset(indent+31,0),UDim2.new(1,-indent-31,1,0))
    b.TextXAlignment=Enum.TextXAlignment.Left; b.TextTruncate=Enum.TextTruncate.AtEnd
    if selected==o then selectedButton=b; b.BackgroundColor3=C.blue end
    b.Activated:Connect(function() selectItem(o,b) end)
    arrow.Activated:Connect(function()
        selectItem(o,b)
        if #kids>0 then expanded[o]=not expanded[o]; renderTree() end
    end)
end
renderTree=function()
    generation=generation+1; clearRows()
    local oldPos=list.CanvasPosition
    local stack={}; local roots=sorted(game)
    for i=#roots,1,-1 do stack[#stack+1]={roots[i],0} end
    local n=0
    while #stack>0 and n<1500 do
        local item=table.remove(stack); n=n+1; row(item[1],item[2],n,false)
        if expanded[item[1]] then
            local a=sorted(item[1]); for i=#a,1,-1 do stack[#stack+1]={a[i],item[2]+1} end
        end
    end
    list.CanvasPosition=oldPos
    if not busy then status.Text=#stack>0 and "Tree limited to 1500 visible rows. Use Search." or "Tree ready. Tap + to expand." end
end
local function runSearch()
    local q=search.Text:lower():match("^%s*(.-)%s*$")
    if q=="" then renderTree(); return end
    generation=generation+1; local token=generation
    clearRows(); list.CanvasPosition=Vector2.zero
    if not busy then status.Text="Searching..." end
    task.spawn(function()
        local stack=children(game); local n,visited=0,0
        while #stack>0 and n<250 and alive and token==generation do
            local o=table.remove(stack); visited=visited+1
            if o.Name:lower():find(q,1,true) or o.ClassName:lower():find(q,1,true) then n=n+1; row(o,0,n,true) end
            local a=children(o); for _,v in ipairs(a) do stack[#stack+1]=v end
            if visited%150==0 then task.wait() end
        end
        if alive and token==generation and not busy then status.Text=tostring(n).." matches"..(#stack>0 and " (limit 250)" or "") end
    end)
end
find.Activated:Connect(runSearch); refresh.Activated:Connect(renderTree)
search.FocusLost:Connect(function(enter) if enter then runSearch() end end)

-- Export paths are relative to the executor's own workspace, never absolute.
local function safeName(s)
    s=s:gsub('[%c<>:"/\\|?*]','_'):gsub('[%. ]+$','')
    if s=='' or s=='.' or s=='..' then s='unnamed' end
    local stem=s:match('^[^.]+') or s
    stem=stem:upper()
    if stem=='CON' or stem=='PRN' or stem=='AUX' or stem=='NUL' or stem:match('^COM[1-9]$') or stem:match('^LPT[1-9]$') then s='_'..s end
    if #s>100 then
        local cut=100
        while cut>0 and s:byte(cut+1) and s:byte(cut+1)>=128 and s:byte(cut+1)<192 do cut=cut-1 end
        s=s:sub(1,cut)
    end
    return s
end
local function join(a,b) return a..'/'..b end
local function ensure(path)
    if type(FS.isdir)=='function' then local ok,yes=pcall(FS.isdir,path); if ok and yes then return end end
    local ok,err=pcall(FS.mkdir,path)
    if not ok then
        if type(FS.isdir)=='function' then local k,v=pcall(FS.isdir,path); if k and v then return end end
        error('mkdir '..path..': '..tostring(err))
    end
end
local function write(path,data)
    local ok,err=pcall(FS.write,path,data)
    if not ok then error('write '..path..': '..tostring(err)) end
end
local function folderish(o,kids)
    return #kids>0 or o:IsA('Folder') or o:IsA('Model') or o.Parent==game
end
local serial=0
local function exportSelected(root)
    if busy then return end
    if not root then status.Text='Select an item first.'; return end
    if type(FS.write)~='function' or type(FS.mkdir)~='function' then status.Text='Unsupported executor: writefile/makefolder missing.'; return end
    if type(FS.isdir)~='function' then status.Text='Unsupported executor: isfolder missing.'; return end
    busy=true; stop=false; export.Text='Exporting...'; serial=serial+1
    local batch=join('DexExports',tostring(game.PlaceId)..'_'..os.date('!%Y%m%d_%H%M%S')..'_'..Http:GenerateGUID(false):sub(1,8))
    local saved,missing,objects,errors=0,0,0,0
    local report={'DEX folder export','Selected: '..full(root),'PlaceId: '..tostring(game.PlaceId),'Only client-visible data; non-script objects are metadata.'}
    local function log(s) report[#report+1]=s end
    local names={}
    local function nameFor(o)
        if names[o] then return names[o] end
        local p=o.Parent
        local siblings=p and children(p) or {o}
        local used={['_instance.json']=true,['_export_report.txt']=true}
        for _,v in ipairs(siblings) do
            local base=safeName(v.Name); local n=base; local idx=1
            -- Reserve names and their generated file variants to avoid collisions.
            local function keys(s)
                return {s:lower(),(s..'.lua'):lower(),(s..'.unavailable.txt'):lower(),(s..'.'..v.ClassName..'.json'):lower()}
            end
            local function occupied(s) for _,k in ipairs(keys(s)) do if used[k] then return true end end return false end
            while occupied(n) do idx=idx+1; n=base..'__'..idx end
            for _,k in ipairs(keys(n)) do used[k]=true end
            if not names[v] then names[v]=n end
        end
        return names[o] or safeName(o.Name)
    end
    local function metadata(o,kids)
        return Http:JSONEncode({name=o.Name,class=o.ClassName,path=full(o),children=#kids})
    end
    local function source(o)
        local ok,s=pcall(function() return o.Source end)
        if ok and type(s)=='string' and #s>0 then return s,'Source' end
        if type(decode)=='function' then
            local good,result=pcall(decode,o)
            if good and type(result)=='string' and result:find('%S') then return result,'decompiled (not original source)' end
            return nil,good and 'Decompiler returned no usable text' or tostring(result)
        end
        return nil,'Source protected; decompile unavailable'
    end
    task.spawn(function()
        local ok,err=xpcall(function()
            ensure('DexExports'); ensure(batch)
            local ancestors={}; local p=root.Parent
            while p and p~=game do table.insert(ancestors,1,p); p=p.Parent end
            if not p then error('Selected instance is no longer in the DataModel') end
            local dest=batch
            for _,a in ipairs(ancestors) do dest=join(dest,nameFor(a)); ensure(dest) end
            local stack={{root,dest}}
            while #stack>0 and alive and not stop do
                local item=table.remove(stack); local o,base=item[1],item[2]
                objects=objects+1
                local good,why=pcall(function()
                    local kids,readError=children(o); local n=nameFor(o); local path=join(base,n)
                    if readError then errors=errors+1; log('CHILDREN ERROR '..full(o)..' | '..readError) end
                    local isScript=scriptObject(o)
                    if folderish(o,kids) then
                        ensure(path)
                        for i=#kids,1,-1 do stack[#stack+1]={kids[i],path} end
                        write(join(path,'_instance.json'),metadata(o,kids))
                    elseif not isScript then
                        write(path..'.'..o.ClassName..'.json',metadata(o,kids))
                    end
                    if isScript then
                        local s,method=source(o)
                        if s then
                            write(path..'.lua',s); saved=saved+1; log('SAVED '..full(o)..' | '..method)
                        else
                            write(path..'.unavailable.txt','Source unavailable: '..method); missing=missing+1; log('UNAVAILABLE '..full(o)..' | '..method)
                        end
                    end
                end)
                if not good then errors=errors+1; log('ERROR '..full(o)..' | '..tostring(why)) end
                if alive then status.Text=string.format('Objects %d | Lua %d | missing %d | errors %d',objects,saved,missing,errors) end
                if objects%10==0 then task.wait() end
            end
        end,function(e) return tostring(e) end)
        if not ok then errors=errors+1; log('FATAL '..err) end
        local stopped=stop or not alive
        log(string.format('Objects: %d | Lua: %d | unavailable: %d | errors: %d | cancelled: %s',objects,saved,missing,errors,tostring(stopped)))
        local reportOK=pcall(write,join(batch,'_export_report.txt'),table.concat(report,'\n'))
        if alive then
            status.Text=string.format('%s: %d Lua | %d missing | %d errors',stopped and 'Cancelled' or (ok and 'Finished' or 'Failed'),saved,missing,errors)
            if not reportOK then status.Text=status.Text..' | report failed' end
            location.Text='Output: '..batch; export.Text='Export selected'
        end
        busy=false
    end)
end
export.Activated:Connect(function() exportSelected(selected) end)
cancel.Activated:Connect(function() if busy then stop=true; status.Text='Cancelling after current item...' end end)
local function cleanup()
    alive=false; stop=true; generation=generation+1
    for _,c in ipairs(connections) do c:Disconnect() end
end
close.Activated:Connect(function() cleanup(); gui:Destroy() end)
gui.Destroying:Connect(cleanup)
renderTree()
