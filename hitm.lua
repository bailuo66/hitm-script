
print("[HITM] LOADING v2 esp + loot + head lock")

-- 代数标记：新脚本加载后，旧版残留在 UIS 上的拖拽监听全部自动失效
shared["HITM_UIGen"] = (shared["HITM_UIGen"] or 0) + 1
local UI_GEN = shared["HITM_UIGen"]
local function uiAlive()
    return UI_GEN == shared["HITM_UIGen"]
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer

local CONFIG_FILE = "hitm_assist_config.json"
local SAVED_KEYS = {
    "espEnabled", "showTarget", "showGuard", "showStaff", "showNormal", "showTag",
    "lootEnabled", "lootHeavy", "lootGlow", "lootMinPrice", "lootKeywordMode", "lootKeywords", "lootMaxDist",
    "lockScope", "lockPick", "lockMaxDist", "lockMaxAngle", "coverCheck", "instantHit", "leadTime",
    "lockEnabled", "bhopEnabled", "noclipEnabled", "ncBallX", "ncBallY",
}

local function serialize(v, indent)
    indent = indent or ""
    local t = type(v)
    if t == "number" or t == "boolean" then
        return tostring(v)
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "table" then
        local parts = {}
        local ni = indent .. "  "
        for k, val in pairs(v) do
            local key = k:match("^[%a_][%w_]*$") and k or ("[" .. serialize(k) .. "]")
            table.insert(parts, ni .. key .. " = " .. serialize(val, ni))
        end
        if #parts == 0 then return "{}" end
        return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
    end
    return "nil"
end

local function saveConfigToFile(HITM)
    if type(writefile) ~= "function" then return false end
    local ok, res = pcall(function()
        local data = {}
        for _, k in ipairs(SAVED_KEYS) do data[k] = HITM[k] end
        writefile(CONFIG_FILE, serialize(data, ""))
        return true
    end)
    return ok and res == true
end

local function loadConfigFromFile(HITM)
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return false end
    local ok, content = pcall(function()
        if isfile(CONFIG_FILE) then return readfile(CONFIG_FILE) end
        return nil
    end)
    if not ok or type(content) ~= "string" or content == "" then return false end
    local okExec, data = pcall(function() return loadstring("return " .. content)() end)
    if (not okExec or type(data) ~= "table") and type(HttpService.JSONDecode) == "function" then
        pcall(function()
            local j = HttpService:JSONDecode(content)
            if type(j) == "table" then data = j end
        end)
    end
    if type(data) ~= "table" then return false end
    for _, k in ipairs(SAVED_KEYS) do
        if data[k] ~= nil and type(data[k]) == type(HITM[k]) then
            HITM[k] = data[k]
        end
    end
    return true
end

local function hardCleanup()
    local old = shared["HITMInstance"] or getgenv().HITMActive
    if old and type(old) == "table" and type(old.cleanup) == "function" then
        pcall(old.cleanup)
    end
    for _, parent in ipairs({CoreGui, lp:FindFirstChild("PlayerGui")}) do
        if parent then
            local g = parent:FindFirstChild("HITMPanelGui")
            if g then pcall(function() g:Destroy() end) end
        end
    end
    local rt = workspace:FindFirstChild("HITM_Runtime")
    if rt then
        for _, d in ipairs(rt:GetDescendants()) do
            if d.Name == "HITM_LOOT_TAG" or d.Name == "HITM_LOOT_HL" or d.Name == "HITM_ESP_HL" or d.Name == "HITM_ESP_TAG" then
                pcall(function() d:Destroy() end)
            end
        end
    end
end
hardCleanup()

local HITM = {
    espEnabled = true,
    showTarget = true,
    showGuard = true,
    showStaff = true,
    showNormal = true,
    showTag = false,
    espConns = {},

    lootEnabled = true,
    lootHeavy = true,
    lootGlow = false,
    lootMinPrice = 0,
    lootKeywordMode = "include",
    lootKeywords = "",
    lootMaxDist = 500,
    lootTags = {},

    lockEnabled = false,
    lockScope = "target",
    lockPick = "crosshair",
    lockMaxDist = 400,
    lockMaxAngle = 35,
    coverCheck = true,
    instantHit = true,
    leadTime = 0.12,

    bhopEnabled = false,
    noclipEnabled = false,
    ncBallX = nil,
    ncBallY = nil,
}

loadConfigFromFile(HITM)
shared["HITMInstance"] = HITM
getgenv().HITMActive = HITM
HITM.saveConfig = function() return saveConfigToFile(HITM) end

local COLORS = {
    target = { fill = Color3.fromRGB(255, 40, 40),  outline = Color3.fromRGB(255, 170, 0) },
    guard  = { fill = Color3.fromRGB(40, 140, 255), outline = Color3.fromRGB(120, 220, 255) },
    staff  = { fill = Color3.fromRGB(255, 200, 30), outline = Color3.fromRGB(255, 245, 140) },
    normal = { fill = Color3.fromRGB(40, 220, 90),  outline = Color3.fromRGB(150, 255, 180) },
}

local function category(model)
    local kind = model:GetAttribute("Kind")
    local n = model.Name:lower()
    if kind == "target" then return "target" end
    if kind == "guard" or kind == "security" or n:find("guard") or n:find("security") then return "guard" end
    if kind == "staff" then return "staff" end
    return "normal"
end

local function categoryVisible(cat)
    if cat == "target" then return HITM.showTarget end
    if cat == "guard" then return HITM.showGuard end
    if cat == "staff" then return HITM.showStaff end
    return HITM.showNormal
end

local function getHeadPart(model)
    local hh = model:FindFirstChild("HeadHitbox")
    if hh and hh:IsA("BasePart") then return hh end
    local head = model:FindFirstChild("Head")
    if head and head:IsA("BasePart") then return head end
    return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.IgnoreWater = true

local function hasLOS(model, headPart)
    local cam = workspace.CurrentCamera
    if not cam or not headPart then return false end
    local origin = cam.CFrame.Position
    local targetPos = headPart.Position
    local ignore = { cam, headPart }
    if lp.Character then table.insert(ignore, lp.Character) end
    local fx = workspace:FindFirstChild("HITM_FX")
    if fx then table.insert(ignore, fx) end
    local fx2 = workspace:FindFirstChild("HITM_Runtime") and workspace.HITM_Runtime:FindFirstChild("FX")
    if fx2 then table.insert(ignore, fx2) end
    losParams.FilterDescendantsInstances = ignore

    -- 与游戏原生逻辑一致：射线多打 1 stud 保证穿透目标碰撞箱命中模型本体
    local dir = targetPos - origin
    local mag = dir.Magnitude
    if mag < 0.1 then return true end
    local unit = dir.Unit
    -- 头部中心 + 周围微调 2 次（防止部分大墙挡住头边沿小区域）
    local offsets = { Vector3.new(0, 0, 0), Vector3.new(0, -0.4, 0) }
    for _, off in ipairs(offsets) do
        local p = targetPos + off
        local d = p - origin
        local result = workspace:Raycast(origin, unit * (mag + 1.5), losParams)
        if result and result.Instance and result.Instance:IsDescendantOf(model) then
            return true
        end
    end
    return false
end

local function getNpcRoot()
    local rt = workspace:FindFirstChild("HITM_Runtime")
    if not rt then return nil end
    return rt:FindFirstChild("NPCs"), rt
end

local function collectModels()
    local out, seen = {}, {}
    local function push(m)
        if m:IsA("Model") and not seen[m] and m ~= lp.Character and not game:GetService("Players"):GetPlayerFromCharacter(m) then
            if m:FindFirstChildOfClass("Humanoid") then
                seen[m] = true
                table.insert(out, m)
            end
        end
    end
    local _, rt = getNpcRoot()
    if rt then
        for _, d in ipairs(rt:GetDescendants()) do
            if d:IsA("Model") then
                local npcFlag = d:GetAttribute("NPC") == true or d:FindFirstChildOfClass("Humanoid") ~= nil
                if npcFlag then push(d) end
            end
        end
    end
    for _, child in ipairs(workspace:GetChildren()) do
        if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") and child ~= lp.Character then
            push(child)
        end
    end
    return out
end

local function clearNpcESP()
    for _, m in ipairs(collectModels()) do
        for _, ch in ipairs(m:GetChildren()) do
            if ch.Name == "HITM_ESP_HL" or ch.Name == "HITM_ESP_TAG" then
                pcall(function() ch:Destroy() end)
            end
        end
    end
end

local function ensureTagGui(model, adornee, catColor)
    local tagGui = model:FindFirstChild("HITM_ESP_TAG")
    if not tagGui then
        tagGui = Instance.new("BillboardGui")
        tagGui.Name = "HITM_ESP_TAG"
        tagGui.AlwaysOnTop = true
        tagGui.Size = UDim2.new(0, 26, 0, 26)
        tagGui.StudsOffset = Vector3.new(0, 1.6, 0)
        tagGui.LightInfluence = 0
        -- 色块圆角背景作为“高亮徽章”
        local bg = Instance.new("Frame")
        bg.Name = "Badge"
        bg.Size = UDim2.new(0, 18, 0, 18)
        bg.Position = UDim2.new(0.5, -9, 0.5, -9)
        bg.BackgroundTransparency = 0.15
        bg.BorderSizePixel = 0
        bg.ZIndex = 10
        bg.Parent = tagGui
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = bg
        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(255, 255, 255)
        stroke.Thickness = 1.5
        stroke.Transparency = 0.2
        stroke.Parent = bg
        tagGui.Parent = adornee
    end
    tagGui.Adornee = adornee
    local badge = tagGui:FindFirstChild("Badge")
    if badge then badge.BackgroundColor3 = catColor end
    return tagGui
end

local function applyNpcTag(model, catColor)
    local tagGui = model:FindFirstChild("HITM_ESP_TAG")
    if tagGui then pcall(function() tagGui:Destroy() end) end
end

local function refreshNpcESP()
    -- 按与玩家距离排序：最近的人优先拿 Highlight（避开 Roblox 同屏约 31 个 Highlight 上限）
    local models = collectModels()
    local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    local myPos = myRoot and myRoot.Position or (workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position) or Vector3.new(0, 0, 0)
    local distMap = {}
    for _, model in ipairs(models) do
        local hp = model:FindFirstChild("HumanoidRootPart") or getHeadPart(model)
        local d = hp and (hp.Position - myPos).Magnitude or 99999
        local hum = model:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health <= 0 then d = 99998 end
        distMap[model] = d
    end
    table.sort(models, function(a, b) return distMap[a] < distMap[b] end)

    local hlBudget = 18  -- 只给最近18人开 Highlight，绝不超限
    for idx, model in ipairs(models) do
        local cat = category(model)
        local c = COLORS[cat]
        local hl = model:FindFirstChild("HITM_ESP_HL")
        local vis = HITM.espEnabled and categoryVisible(cat)
        local wantHl = vis and (idx <= hlBudget)

        if wantHl then
            if not hl then
                hl = Instance.new("Highlight")
                hl.Name = "HITM_ESP_HL"
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.Parent = model
            end
            hl.Adornee = model
            hl.Enabled = true
            hl.FillColor = c.fill
            hl.OutlineColor = c.outline
            hl.FillTransparency = 0.45
            hl.OutlineTransparency = 0
        elseif hl then
            hl.Enabled = false
        end
        pcall(applyNpcTag, model, c.fill)
    end
end
HITM.refreshESP = refreshNpcESP

local function getLootPos(item)
    if item:IsA("BasePart") then return item end
    if item.PrimaryPart and item.PrimaryPart.Parent then return item.PrimaryPart end
    return item:FindFirstChildWhichIsA("BasePart", true)
end

local function lootPassesFilter(item)
    local price = tonumber(item:GetAttribute("Value")) or 0
    if price < (HITM.lootMinPrice or 0) then return false end
    local kw = HITM.lootKeywords or ""
    kw = kw:gsub("^%s+", ""):gsub("%s+$", "")
    if kw ~= "" then
        local name = string.lower(tostring(item:GetAttribute("Loot") or item:GetAttribute("Heavy") or item.Name))
        local hit = false
        for token in kw:gmatch("[^,%s，]+") do
            if name:find(string.lower(token), 1, true) then
                hit = true
                break
            end
        end
        if HITM.lootKeywordMode == "include" and not hit then return false end
        if HITM.lootKeywordMode == "exclude" and hit then return false end
    end
    return true
end

local function removeLootTag(item)
    local g = HITM.lootTags[item]
    if g then
        pcall(function() g:Destroy() end)
        HITM.lootTags[item] = nil
    end
end

local function clearLootESP()
    for item, _ in pairs(HITM.lootTags) do
        removeLootTag(item)
    end
    local rt = workspace:FindFirstChild("HITM_Runtime")
    if rt then
        for _, fName in ipairs({"Loot", "Heavy"}) do
            local f = rt:FindFirstChild(fName)
            if f then
                for _, item in ipairs(f:GetChildren()) do
                    for _, ch in ipairs(item:GetChildren()) do
                        if ch.Name == "HITM_LOOT_TAG" or ch.Name == "HITM_LOOT_HL" then
                            pcall(function() ch:Destroy() end)
                        end
                    end
                end
            end
        end
    end
end

local function scanLootItems()
    local rt = workspace:FindFirstChild("HITM_Runtime")
    if not rt then return {} end
    local items, seen = {}, {}
    for _, folderName in ipairs({"Loot", "Heavy"}) do
        if folderName ~= "Heavy" or HITM.lootHeavy then
            local folder = rt:FindFirstChild(folderName)
            if folder then
                for _, item in ipairs(folder:GetChildren()) do
                    if item:IsA("Model") or item:IsA("BasePart") then
                        local heldByChar = false
                        for _, pl in ipairs(Players:GetPlayers()) do
                            if pl.Character and item:IsDescendantOf(pl.Character) then heldByChar = true break end
                        end
                        if not heldByChar and not seen[item] then
                            seen[item] = true
                            table.insert(items, { inst = item, heavy = folderName == "Heavy" })
                        end
                    end
                end
            end
        end
    end
    return items
end

local function refreshLootESP()
    if not HITM.lootEnabled then
        clearLootESP()
        return
    end
    local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    local myPos = myRoot and myRoot.Position or (workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position) or Vector3.new(0, 0, 0)
    local alive = {}

    for _, entry in ipairs(scanLootItems()) do
        local item = entry.inst
        local part = getLootPos(item)
        local price = tonumber(item:GetAttribute("Value")) or 0
        if part and lootPassesFilter(item) then
            local dist = math.floor((part.Position - myPos).Magnitude)
            if dist <= (HITM.lootMaxDist or 500) then
                alive[item] = true
                local g = HITM.lootTags[item]
                if not g or not g.Parent then
                    g = Instance.new("BillboardGui")
                    g.Name = "HITM_LOOT_TAG"
                    g.AlwaysOnTop = true
                    g.Size = UDim2.new(0, 190, 0, 36)
                    g.StudsOffset = Vector3.new(0, 1.4, 0)
                    local lbl = Instance.new("TextLabel")
                    lbl.Name = "Text"
                    lbl.Size = UDim2.new(1, 0, 1, 0)
                    lbl.BackgroundTransparency = 1
                    lbl.Font = Enum.Font.GothamBold
                    lbl.TextSize = 12
                    lbl.TextStrokeTransparency = 0.35
                    lbl.Parent = g
                    HITM.lootTags[item] = g
                end
                g.Parent = part
                g.Adornee = part
                g.MaxDistance = math.max(HITM.lootMaxDist or 500, 50)
                local name = tostring(item:GetAttribute("Loot") or item:GetAttribute("Heavy") or item.Name)
                local tagPrefix = entry.heavy and "[重物] " or ""
                g.Text.Text = string.format("%s%s\n$%d · %dm", tagPrefix, name, price, dist)
                if price >= 200 then
                    g.Text.TextColor3 = Color3.fromRGB(120, 255, 140)
                elseif entry.heavy then
                    g.Text.TextColor3 = Color3.fromRGB(255, 160, 60)
                else
                    g.Text.TextColor3 = Color3.fromRGB(255, 215, 70)
                end

                local hl = item:FindFirstChild("HITM_LOOT_HL")
                if HITM.lootGlow then
                    if not hl then
                        hl = Instance.new("Highlight")
                        hl.Name = "HITM_LOOT_HL"
                        hl.FillColor = Color3.fromRGB(255, 215, 70)
                        hl.OutlineColor = Color3.fromRGB(255, 255, 160)
                        hl.FillTransparency = 0.55
                        hl.OutlineTransparency = 0
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.Adornee = item
                        hl.Parent = item
                    end
                    hl.Enabled = true
                elseif hl then
                    hl.Enabled = false
                end
            end
        end
    end

    for item, _ in pairs(HITM.lootTags) do
        if not alive[item] then
            removeLootTag(item)
        end
    end
end
HITM.refreshLoot = refreshLootESP

local tickAcc = 0
table.insert(HITM.espConns, RunService.Heartbeat:Connect(function(dt)
    tickAcc = tickAcc + dt
    if tickAcc < 0.4 then return end
    tickAcc = 0
    pcall(refreshNpcESP)
    pcall(refreshLootESP)
end))

local npcRoot = getNpcRoot()
if npcRoot then
    table.insert(HITM.espConns, npcRoot.DescendantAdded:Connect(function()
        task.delay(0.3, function() pcall(refreshNpcESP) end)
    end))
end
pcall(refreshNpcESP)
pcall(refreshLootESP)

local aimModule = ReplicatedStorage:WaitForChild("HITM"):WaitForChild("AimAssist")
local aimTable = require(aimModule)
local origShot = aimTable.shot
HITM.hookInstalled = false
HITM.restoreShot = nil

local function pickTarget(origin)
    local cam = workspace.CurrentCamera
    local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
    local camPos = cam and cam.CFrame.Position or origin
    local best, bestScore = nil, math.huge
    for _, m in ipairs(collectModels()) do
        local hum = m:FindFirstChildOfClass("Humanoid")
        local kind = m:GetAttribute("Kind")
        local okHum = hum ~= nil and hum.Health > 0 and not m:GetAttribute("Dead") and not m:GetAttribute("NoHit")
        local okPick = (HITM.lockScope == "all") or (kind == "target")
        if okHum and okPick then
            local head = m:FindFirstChild("HeadHitbox") or m:FindFirstChild("Head")
            local visibleOk = true
            if HITM.coverCheck and head and head:IsA("BasePart") then
                visibleOk = hasLOS(m, head)
            end
            if head and head:IsA("BasePart") and visibleOk then
                local dist = (head.Position - origin).Magnitude
                if dist <= HITM.lockMaxDist then
                    local score
                    if HITM.instantHit then
                        -- 瞬击模式：不做角度限制，优先屏幕朝向范围内最近的敌人；完全背对的目标往后排
                        local dir = (head.Position - camPos).Unit
                        local dot = look.Unit:Dot(dir)
                        local angle = math.deg(math.acos(math.clamp(dot, -1, 1)))
                        -- 视角前方 90° 内的按角度+距离综合排最前，其余也能打到但优先级低
                        if dot > 0.3 then
                            score = angle * 3 + dist * 0.05
                        else
                            score = 5000 + dist
                        end
                    else
                        local dir = (head.Position - camPos).Unit
                        local angle = math.deg(math.acos(math.clamp(look.Unit:Dot(dir), -1, 1)))
                        if HITM.lockPick == "crosshair" then
                            if angle <= HITM.lockMaxAngle then score = angle * 2 + dist * 0.02 end
                        else
                            score = dist
                        end
                    end
                    if score and score < bestScore then
                        bestScore = score
                        local vel = Vector3.new(0, 0, 0)
                        local rootPart = m:FindFirstChild("HumanoidRootPart")
                        if rootPart and rootPart:IsA("BasePart") then vel = rootPart.AssemblyLinearVelocity end
                        local predPos = head.Position + Vector3.new(vel.X, 0, vel.Z) * (HITM.leadTime or 0.12)
                        best = { head = head, predPos = predPos, hitbox = m:FindFirstChild("HeadHitbox") or head }
                    end
                end
            end
        end
    end
    return best
end

local function installHook()
    if HITM.hookInstalled then return true end
    local ok, err = pcall(function()
        -- 模块表被 table.freeze 冻结，先解冻再替换 aim.shot（已实测 hookfunction 对该环境无效）
        if type(setreadonly) == "function" then
            pcall(setreadonly, aimTable, false)
        end
        aimTable.shot = function(pPos, pPart)
            if not HITM.lockEnabled then return origShot(pPos, pPart) end
            local okRun, pos, part = pcall(function()
                local origin = typeof(pPos) == "Vector3" and pPos or workspace.CurrentCamera.CFrame.Position
                local t = pickTarget(origin)
                if t then
                    local targetPos = t.predPos or t.head.Position
                    local dir = targetPos - origin
                    local mag = dir.Magnitude
                    if mag > 1 then targetPos = targetPos - dir.Unit * 0.3 end
                    return targetPos, t.hitbox
                end
                return pPos, pPart
            end)
            if okRun and pos then return pos, part end
            return origShot(pPos, pPart)
        end
        HITM.restoreShot = function()
            pcall(function()
                if type(setreadonly) == "function" then pcall(setreadonly, aimTable, false) end
                aimTable.shot = origShot
                if type(setreadonly) == "function" then pcall(setreadonly, aimTable, true) end
            end)
        end
        if type(setreadonly) == "function" then pcall(setreadonly, aimTable, true) end
        HITM.hookInstalled = true
    end)
    if not ok then
        warn("[HITM] 安装 hook 失败: " .. tostring(err))
        HITM.hookInstalled = false
    end
    return HITM.hookInstalled
end

local function removeHook()
    if HITM.restoreShot then pcall(HITM.restoreShot) end
    HITM.restoreShot = nil
    HITM.hookInstalled = false
end

-- ======================= 连跳 & 穿墙 =======================
local function getLocalHum()
    local ch = lp.Character
    return ch, ch and ch:FindFirstChildOfClass("Humanoid")
end

-- 空中无限跳：只要按跳跃（键盘空格 / 手机跳跃按钮），即使悬空也再给一次起跳速度
local bhopConns = {}
local lastAirJump = 0
local function doAirJump()
    local now = os.clock()
    if now - lastAirJump < 0.08 then return end
    lastAirJump = now
    if not HITM.bhopEnabled then return end
    local ch = lp.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 then return end
    local jumpPower = (hum.UseJumpPower and hum.JumpPower) or 50
    if jumpPower < 10 then jumpPower = 50 end
    pcall(function()
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
        local v = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(v.X, jumpPower, v.Z)
    end)
end
table.insert(HITM.espConns, UIS.JumpRequest:Connect(doAirJump))
table.insert(HITM.espConns, UIS.InputBegan:Connect(function(i)
    if i.KeyCode == Enum.KeyCode.Space then doAirJump() end
end))
-- 手机/模拟器跳跃按钮：挂钩 PlayerGui / CoreGui 里名字含 Jump 的按钮
local hookedBtns = {}
local function hookJumpButtons(container)
    if not container then return end
    for _, d in ipairs(container:GetDescendants()) do
        if (d:IsA("ImageButton") or d:IsA("TextButton")) and string.lower(d.Name):find("jump") and not hookedBtns[d] then
            hookedBtns[d] = true
            table.insert(bhopConns, d.MouseButton1Click:Connect(doAirJump))
            table.insert(bhopConns, d.Activated:Connect(doAirJump))
        end
    end
end
task.defer(function()
    local pg = lp:FindFirstChild("PlayerGui")
    hookJumpButtons(pg)
    hookJumpButtons(game:GetService("CoreGui"))
    if pg then
        table.insert(HITM.espConns, pg.DescendantAdded:Connect(function(d)
            task.delay(0.3, function()
                if d.Parent then hookJumpButtons(d.Parent) end
            end)
        end))
    end
end)
table.insert(HITM.espConns, {
    Disconnect = function()
        for _, c in ipairs(bhopConns) do pcall(function() c:Disconnect() end) end
        table.clear(bhopConns)
    end,
})

-- 穿墙：Stepped 中把角色所有部件 CanCollide 关掉；关闭/清理时恢复
local noclipRestoreList = {}
table.insert(HITM.espConns, RunService.Stepped:Connect(function()
    if not HITM.noclipEnabled then return end
    local ch = lp.Character
    if not ch then return end
    for _, p in ipairs(ch:GetDescendants()) do
        if p:IsA("BasePart") and p.CanCollide then
            p.CanCollide = false
            table.insert(noclipRestoreList, p)
        end
    end
end))

local function restoreNoclip()
    local seen = {}
    for _, p in ipairs(noclipRestoreList) do
        if not seen[p] then
            seen[p] = true
            pcall(function()
                if p.Parent and not p:FindFirstAncestorWhichIsA("Tool") then
                    p.CanCollide = true
                end
            end)
        end
    end
    table.clear(noclipRestoreList)
end
HITM.cleanup = function()
    HITM.lockEnabled = false
    HITM.noclipEnabled = false
    HITM.bhopEnabled = false
    pcall(restoreNoclip)
    removeHook()
    for _, c in ipairs(HITM.espConns) do pcall(function() c:Disconnect() end) end
    table.clear(HITM.espConns)
    clearNpcESP()
    clearLootESP()
end

local VIEW = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
local BALL_SIZE = 44

local sg = Instance.new("ScreenGui")
sg.Name = "HITMPanelGui"
sg.ResetOnSpawn = false
sg.DisplayOrder = 999
sg.IgnoreGuiInset = true
local okParent = pcall(function() sg.Parent = CoreGui end)
if not okParent or not sg.Parent then
    sg.Parent = lp:FindFirstChild("PlayerGui") or lp:WaitForChild("PlayerGui")
end
HITM.gui = sg

local ball = Instance.new("TextButton")
ball.Name = "HITMBall"
ball.Size = UDim2.new(0, BALL_SIZE, 0, BALL_SIZE)
ball.Position = UDim2.fromOffset(30, math.max(60, VIEW.Y / 2 - BALL_SIZE / 2))
ball.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
ball.BackgroundTransparency = 0.1
ball.BorderSizePixel = 0
ball.Text = "◈"
ball.Font = Enum.Font.GothamBold
ball.TextSize = 22
ball.TextColor3 = Color3.fromRGB(0, 255, 140)
ball.AutoButtonColor = false
ball.Active = true
ball.ZIndex = 5
ball.Parent = sg
local bc = Instance.new("UICorner")
bc.CornerRadius = UDim.new(1, 0)
bc.Parent = ball
local bs = Instance.new("UIStroke")
bs.Color = Color3.fromRGB(0, 220, 130)
bs.Thickness = 2
bs.Transparency = 0.25
bs.Parent = ball

local dot = Instance.new("Frame")
dot.Size = UDim2.new(0, 8, 0, 8)
dot.Position = UDim2.new(1, -13, 0, 5)
dot.BackgroundColor3 = Color3.fromRGB(0, 255, 130)
dot.BorderSizePixel = 0
dot.Visible = false
dot.ZIndex = 6
dot.Parent = ball

-- 「穿」字独立悬浮球：点一下直接开关穿墙
local NC_SIZE = 40
local ncBall = Instance.new("TextButton")
ncBall.Name = "HITMNoclipBall"
ncBall.Size = UDim2.new(0, NC_SIZE, 0, NC_SIZE)
local initNcX = HITM.ncBallX or (ball.Position.X.Offset + BALL_SIZE + 8)
local initNcY = HITM.ncBallY or ball.Position.Y.Offset
local vp0 = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or VIEW
ncBall.Position = UDim2.fromOffset(math.clamp(initNcX, 0, math.max(0, vp0.X - NC_SIZE)), math.clamp(initNcY, 0, math.max(0, vp0.Y - NC_SIZE)))
ncBall.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
ncBall.BackgroundTransparency = 0.08
ncBall.BorderSizePixel = 0
ncBall.Font = Enum.Font.GothamBold
ncBall.TextSize = 20
ncBall.Text = "穿"
ncBall.AutoButtonColor = false
ncBall.Active = true
ncBall.ZIndex = 5
ncBall.Parent = sg
local nbc = Instance.new("UICorner")
nbc.CornerRadius = UDim.new(1, 0)
nbc.Parent = ncBall
local nbs = Instance.new("UIStroke")
nbs.Thickness = 2
nbs.Transparency = 0.2
nbs.Color = Color3.fromRGB(150, 150, 170)
nbs.Parent = ncBall

local function refreshNcBall()
    if HITM.noclipEnabled then
        ncBall.BackgroundColor3 = Color3.fromRGB(180, 40, 45)
        ncBall.TextColor3 = Color3.fromRGB(255, 255, 255)
        nbs.Color = Color3.fromRGB(255, 120, 120)
    else
        ncBall.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
        ncBall.TextColor3 = Color3.fromRGB(235, 235, 245)
        nbs.Color = Color3.fromRGB(150, 150, 170)
    end
end
refreshNcBall()
HITM.refreshNcBall = refreshNcBall
local dotC = Instance.new("UICorner")
dotC.CornerRadius = UDim.new(1, 0)
dotC.Parent = dot

local PANEL_W = 224
local TAB_Y, TAB_H, CONTENT_H = 30, 26, 256
local FOOTER_H = 26
local PANEL_H = TAB_Y + TAB_H + 4 + CONTENT_H + 4 + FOOTER_H + 8

local panel = Instance.new("Frame")
panel.Name = "HITMExpanded"
panel.Size = UDim2.new(0, PANEL_W, 0, PANEL_H)
panel.Position = UDim2.new(0, 86, 0, 100)
panel.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
panel.BackgroundTransparency = 0.06
panel.BorderSizePixel = 0
panel.Visible = false
panel.Active = true
panel.AnchorPoint = Vector2.new(0, 0)
panel.ZIndex = 3
panel.Parent = sg
local pc = Instance.new("UICorner")
pc.CornerRadius = UDim.new(0, 12)
pc.Parent = panel
local ps = Instance.new("UIStroke")
ps.Color = Color3.fromRGB(0, 200, 130)
ps.Thickness = 1.5
ps.Transparency = 0.55
ps.Parent = panel

local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 28)
titleBar.BackgroundTransparency = 1
titleBar.Active = true
titleBar.ZIndex = 4
titleBar.Parent = panel
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -60, 0, 28)
title.Position = UDim2.new(0, 12, 0, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 11
title.TextColor3 = Color3.fromRGB(0, 255, 140)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "HITM 辅助面板"
title.ZIndex = 4
title.Parent = titleBar

local collapseBtn = Instance.new("TextButton")
collapseBtn.Size = UDim2.new(0, 24, 0, 20)
collapseBtn.Position = UDim2.new(1, -32, 0, 4)
collapseBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 58)
collapseBtn.BorderSizePixel = 0
collapseBtn.Font = Enum.Font.GothamBold
collapseBtn.TextSize = 14
collapseBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
collapseBtn.Text = "×"
collapseBtn.AutoButtonColor = false
collapseBtn.ZIndex = 4
collapseBtn.Parent = titleBar
local cbC = Instance.new("UICorner")
cbC.CornerRadius = UDim.new(0, 5)
cbC.Parent = collapseBtn

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, TAB_H)
tabBar.Position = UDim2.new(0, 8, 0, TAB_Y)
tabBar.BackgroundTransparency = 1
tabBar.ZIndex = 4
tabBar.Parent = panel

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -16, 0, CONTENT_H)
content.Position = UDim2.new(0, 8, 0, TAB_Y + TAB_H + 4)
content.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
content.BackgroundTransparency = 0.2
content.BorderSizePixel = 0
content.ClipsDescendants = true
content.ZIndex = 4
content.Parent = panel
local cC = Instance.new("UICorner")
cC.CornerRadius = UDim.new(0, 8)
cC.Parent = content

local saveBtn = Instance.new("TextButton")
saveBtn.Size = UDim2.new(0, 96, 0, FOOTER_H)
saveBtn.Position = UDim2.new(0, 8, 0, TAB_Y + TAB_H + 4 + CONTENT_H + 4)
saveBtn.BackgroundColor3 = Color3.fromRGB(35, 90, 130)
saveBtn.BorderSizePixel = 0
saveBtn.Font = Enum.Font.GothamMedium
saveBtn.TextSize = 11
saveBtn.TextColor3 = Color3.fromRGB(220, 240, 255)
saveBtn.Text = "保存设置"
saveBtn.AutoButtonColor = false
saveBtn.ZIndex = 4
saveBtn.Parent = panel
local sbC = Instance.new("UICorner")
sbC.CornerRadius = UDim.new(0, 6)
sbC.Parent = saveBtn

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 104, 0, FOOTER_H)
closeBtn.Position = UDim2.new(1, -112, 0, TAB_Y + TAB_H + 4 + CONTENT_H + 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(90, 35, 45)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.GothamMedium
closeBtn.TextSize = 11
closeBtn.TextColor3 = Color3.fromRGB(255, 200, 200)
closeBtn.Text = "还原并关闭"
closeBtn.AutoButtonColor = false
closeBtn.ZIndex = 4
closeBtn.Parent = panel
local closeC = Instance.new("UICorner")
closeC.CornerRadius = UDim.new(0, 6)
closeC.Parent = closeBtn

local function mkBtn(parent, text, x, y, w, h, color, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, w, 0, h)
    b.Position = UDim2.new(0, x, 0, y)
    b.BackgroundColor3 = color
    b.BorderSizePixel = 0
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 11
    b.TextColor3 = Color3.fromRGB(235, 235, 240)
    b.Text = text
    b.AutoButtonColor = false
    b.ZIndex = 5
    b.Parent = parent
    local cc = Instance.new("UICorner")
    cc.CornerRadius = UDim.new(0, 5)
    cc.Parent = b
    b.MouseButton1Click:Connect(cb)
    return b
end

local function mkLbl(parent, text, x, y, w, h, color, size)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0, w, 0, h)
    l.Position = UDim2.new(0, x, 0, y)
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.GothamMedium
    l.TextSize = size or 11
    l.TextColor3 = color or Color3.fromRGB(200, 200, 215)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Text = text
    l.ZIndex = 5
    l.Parent = parent
    return l
end

local function mkToggle(parent, label, x, y, w, getFn, setFn)
    local b
    local function refresh()
        local on = getFn()
        b.Text = (on and "✓ " or "○ ") .. label
        b.BackgroundColor3 = on and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52)
    end
    b = mkBtn(parent, "", x, y, w, 26, Color3.fromRGB(40, 40, 52), function()
        setFn(not getFn())
        refresh()
        pcall(refreshNpcESP)
        pcall(refreshLootESP)
    end)
    refresh()
    return b
end

local pageEsp = Instance.new("Frame")
pageEsp.Size = UDim2.new(1, 0, 1, 0)
pageEsp.BackgroundTransparency = 1
pageEsp.ZIndex = 5
pageEsp.Parent = content

local pageLock = Instance.new("Frame")
pageLock.Size = UDim2.new(1, 0, 1, 0)
pageLock.BackgroundTransparency = 1
pageLock.Visible = false
pageLock.ZIndex = 5
pageLock.Parent = content

local pageLoot = Instance.new("Frame")
pageLoot.Size = UDim2.new(1, 0, 1, 0)
pageLoot.BackgroundTransparency = 1
pageLoot.Visible = false
pageLoot.ZIndex = 5
pageLoot.Parent = content

local pageFunc = Instance.new("Frame")
pageFunc.Size = UDim2.new(1, 0, 1, 0)
pageFunc.BackgroundTransparency = 1
pageFunc.Visible = false
pageFunc.ZIndex = 5
pageFunc.Parent = content

local tabEsp = mkBtn(tabBar, "透视", 0, 0, 46, TAB_H, Color3.fromRGB(30, 110, 75), function() end)
local tabLock = mkBtn(tabBar, "爆头", 50, 0, 46, TAB_H, Color3.fromRGB(46, 40, 44), function() end)
local tabLoot = mkBtn(tabBar, "变卖物", 100, 0, 58, TAB_H, Color3.fromRGB(46, 40, 44), function() end)
local tabFunc = mkBtn(tabBar, "功能", 162, 0, 46, TAB_H, Color3.fromRGB(46, 40, 44), function() end)

local function switchPage(n)
    pageEsp.Visible = (n == "esp")
    pageLock.Visible = (n == "lock")
    pageLoot.Visible = (n == "loot")
    pageFunc.Visible = (n == "func")
    tabEsp.BackgroundColor3 = (n == "esp") and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
    tabLock.BackgroundColor3 = (n == "lock") and Color3.fromRGB(150, 50, 55) or Color3.fromRGB(46, 40, 44)
    tabLoot.BackgroundColor3 = (n == "loot") and Color3.fromRGB(120, 95, 30) or Color3.fromRGB(46, 40, 44)
    tabFunc.BackgroundColor3 = (n == "func") and Color3.fromRGB(60, 90, 170) or Color3.fromRGB(46, 40, 44)
end
tabEsp.MouseButton1Click:Connect(function() switchPage("esp") end)
tabLock.MouseButton1Click:Connect(function() switchPage("lock") end)
tabLoot.MouseButton1Click:Connect(function() switchPage("loot") end)
tabFunc.MouseButton1Click:Connect(function() switchPage("func") end)

-- 功能页：连跳 + 穿墙
local bhopToggle = mkToggle(pageFunc, "空中无限跳（空中可再跳）", 8, 6, 192, function() return HITM.bhopEnabled end, function(v) HITM.bhopEnabled = v end)
local noclipToggle = mkToggle(pageFunc, "穿墙（关闭自动恢复碰撞）", 8, 40, 192, function() return HITM.noclipEnabled end, function(v)
    HITM.noclipEnabled = v
    if not v then pcall(restoreNoclip) end
    if HITM.refreshNcBall then pcall(HITM.refreshNcBall) end
end)
mkLbl(pageFunc, "空中无限跳：每按一次跳跃就在空中跳一次", 8, 76, 192, 20, Color3.fromRGB(160, 170, 190), 10)
mkLbl(pageFunc, "可用来上屋顶 / 配合穿墙往上飞", 8, 94, 192, 20, Color3.fromRGB(160, 170, 190), 10)
mkLbl(pageFunc, "穿墙：可穿过墙壁和地板", 8, 120, 192, 20, Color3.fromRGB(160, 170, 190), 10)
mkLbl(pageFunc, "穿墙时别关脚本后悬在半空哦", 8, 138, 192, 20, Color3.fromRGB(160, 170, 190), 10)
mkBtn(pageFunc, "立即落地（穿墙后脱困）", 8, 166, 192, 28, Color3.fromRGB(60, 70, 100), function()
    HITM.noclipEnabled = false
    pcall(restoreNoclip)
    local ch, hum = getLocalHum()
    if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
end)

mkToggle(pageEsp, "高亮透视总开关", 8, 6, 192, function() return HITM.espEnabled end, function(v) HITM.espEnabled = v end)
mkToggle(pageEsp, "目标人物（红）", 8, 38, 92, function() return HITM.showTarget end, function(v) HITM.showTarget = v end)
mkToggle(pageEsp, "守卫（蓝）", 108, 38, 92, function() return HITM.showGuard end, function(v) HITM.showGuard = v end)
mkToggle(pageEsp, "员工NPC（黄）", 8, 70, 92, function() return HITM.showStaff end, function(v) HITM.showStaff = v end)
mkToggle(pageEsp, "普通NPC（绿）", 108, 70, 92, function() return HITM.showNormal end, function(v) HITM.showNormal = v end)
mkToggle(pageEsp, "头顶名字距离标签", 8, 102, 192, function() return HITM.showTag end, function(v) HITM.showTag = v end)
mkLbl(pageEsp, "无血量显示 · 全部穿墙高亮", 8, 136, 192, 20, Color3.fromRGB(140, 150, 170), 10)

local lockBtn
local function refreshLockBtn()
    if not lockBtn then return end
    local on = HITM.lockEnabled and HITM.hookInstalled
    lockBtn.Text = (on and "✓ 爆头追踪已开启" or "○ 爆头追踪已关闭")
    lockBtn.BackgroundColor3 = on and Color3.fromRGB(150, 50, 55) or Color3.fromRGB(40, 40, 52)
    dot.Visible = on
end
lockBtn = mkBtn(pageLock, "○ 爆头追踪已关闭", 8, 6, 192, 30, Color3.fromRGB(40, 40, 52), function()
    if not HITM.lockEnabled then
        if installHook() then HITM.lockEnabled = true end
    else
        HITM.lockEnabled = false
    end
    refreshLockBtn()
end)

-- 若配置里保存了开启状态，自动恢复 hook 并同步按钮文字
if HITM.lockEnabled then
    HITM.lockEnabled = false
    if installHook() then
        HITM.lockEnabled = true
    end
    refreshLockBtn()
end

local scopeBtn = mkBtn(pageLock, "范围: 仅目标人物", 8, 42, 92, 26, Color3.fromRGB(45, 45, 58), function() end)
local function syncScopeBtn()
    scopeBtn.Text = (HITM.lockScope == "target") and "范围: 仅目标人物" or "范围: 所有NPC"
end
syncScopeBtn()
scopeBtn.MouseButton1Click:Connect(function()
    HITM.lockScope = (HITM.lockScope == "target") and "all" or "target"
    syncScopeBtn()
end)

local pickBtn = mkBtn(pageLock, "准星附近优先", 108, 42, 92, 26, Color3.fromRGB(45, 45, 58), function() end)
local function syncPickBtn()
    pickBtn.Text = (HITM.lockPick == "crosshair") and "准星附近优先" or "最近距离优先"
end
syncPickBtn()
pickBtn.MouseButton1Click:Connect(function()
    HITM.lockPick = (HITM.lockPick == "crosshair") and "nearest" or "crosshair"
    syncPickBtn()
end)

local distLbl = mkLbl(pageLock, "最大距离: 400", 8, 74, 110, 22, Color3.fromRGB(200, 200, 215), 11)
local function syncDist()
    distLbl.Text = "最大距离: " .. HITM.lockMaxDist
end
syncDist()
mkBtn(pageLock, "−50", 108, 73, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.lockMaxDist = math.clamp(HITM.lockMaxDist - 50, 50, 2000) syncDist()
end)
mkBtn(pageLock, "+50", 156, 73, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.lockMaxDist = math.clamp(HITM.lockMaxDist + 50, 50, 2000) syncDist()
end)

mkLbl(pageLock, "准星角度:", 8, 106, 62, 22, Color3.fromRGB(200, 200, 215), 11)
local angLbl = mkLbl(pageLock, HITM.lockMaxAngle .. "°", 68, 106, 32, 22, Color3.fromRGB(255, 220, 120), 11)
mkBtn(pageLock, "−5°", 108, 105, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.lockMaxAngle = math.max(5, HITM.lockMaxAngle - 5) angLbl.Text = HITM.lockMaxAngle .. "°"
end)
mkBtn(pageLock, "+5°", 156, 105, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.lockMaxAngle = math.min(180, HITM.lockMaxAngle + 5) angLbl.Text = HITM.lockMaxAngle .. "°"
end)
mkToggle(pageLock, "掩体判断（隔墙不锁）", 8, 136, 92, function() return HITM.coverCheck end, function(v) HITM.coverCheck = v end)
mkToggle(pageLock, "瞬击模式", 108, 136, 92, function() return HITM.instantHit end, function(v) HITM.instantHit = v end)
local leadLbl = mkLbl(pageLock, "移动提前量: " .. tostring(math.floor((HITM.leadTime or 0.12)*100)) .. "%", 8, 170, 96, 22, Color3.fromRGB(200, 200, 215), 11)
local function syncLead() leadLbl.Text = "移动提前量: " .. tostring(math.floor((HITM.leadTime or 0.12)*100)) .. "%" end
mkBtn(pageLock, "-", 108, 169, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.leadTime = math.clamp(math.floor(((HITM.leadTime or 0.12) - 0.03)*100)/100, 0, 0.45) syncLead()
end)
mkBtn(pageLock, "+", 156, 169, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.leadTime = math.clamp(math.floor(((HITM.leadTime or 0.12) + 0.03)*100)/100, 0, 0.45) syncLead()
end)
mkLbl(pageLock, "横向跑打不到就调大提前量", 8, 196, 192, 20, Color3.fromRGB(140, 150, 170), 10)

mkToggle(pageLoot, "变卖物价格显示", 8, 6, 192, function() return HITM.lootEnabled end, function(v) HITM.lootEnabled = v end)
mkToggle(pageLoot, "包含重物(金条等)", 8, 36, 92, function() return HITM.lootHeavy end, function(v) HITM.lootHeavy = v end)
mkToggle(pageLoot, "物品高亮", 108, 36, 92, function() return HITM.lootGlow end, function(v) HITM.lootGlow = v end)

local PRICE_STEPS = { 0, 50, 80, 100, 150, 200, 300, 400 }
local priceBtn = mkBtn(pageLoot, "最低价格", 8, 68, 192, 26, Color3.fromRGB(45, 45, 58), function() end)
local function syncPriceBtn()
    priceBtn.Text = "最低价格: $" .. tostring(HITM.lootMinPrice) .. "（点击切换）"
end
syncPriceBtn()
priceBtn.MouseButton1Click:Connect(function()
    local cur = 1
    for i, v in ipairs(PRICE_STEPS) do
        if v == HITM.lootMinPrice then cur = i break end
    end
    cur = (cur % #PRICE_STEPS) + 1
    HITM.lootMinPrice = PRICE_STEPS[cur]
    syncPriceBtn()
    pcall(refreshLootESP)
end)

local kwModeBtn = mkBtn(pageLoot, "关键词过滤", 8, 100, 192, 24, Color3.fromRGB(45, 45, 58), function() end)
local function syncKwMode()
    kwModeBtn.Text = (HITM.lootKeywordMode == "include") and "关键词过滤: 只显示包含的词" or "关键词过滤: 排除这些词"
end
syncKwMode()
kwModeBtn.MouseButton1Click:Connect(function()
    HITM.lootKeywordMode = (HITM.lootKeywordMode == "include") and "exclude" or "include"
    syncKwMode()
    pcall(refreshLootESP)
end)

local kwBox = Instance.new("TextBox")
kwBox.Size = UDim2.new(0, 192, 0, 28)
kwBox.Position = UDim2.new(0, 8, 0, 128)
kwBox.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
kwBox.BorderSizePixel = 0
kwBox.Font = Enum.Font.GothamMedium
kwBox.TextSize = 11
kwBox.TextColor3 = Color3.fromRGB(255, 255, 255)
kwBox.PlaceholderColor3 = Color3.fromRGB(140, 140, 160)
kwBox.PlaceholderText = "输入名字过滤，如 Gold,Tablet"
kwBox.Text = HITM.lootKeywords or ""
kwBox.ClearTextOnFocus = false
kwBox.ZIndex = 6
kwBox.Parent = pageLoot
local kbC = Instance.new("UICorner")
kbC.CornerRadius = UDim.new(0, 5)
kbC.Parent = kwBox
kwBox.FocusLost:Connect(function()
    HITM.lootKeywords = kwBox.Text
    pcall(refreshLootESP)
end)
mkLbl(pageLoot, "多个词用逗号或空格分隔，留空=全部", 8, 162, 192, 20, Color3.fromRGB(150, 160, 180), 10)

local lootDistLbl = mkLbl(pageLoot, "显示距离: " .. HITM.lootMaxDist, 8, 188, 96, 22, Color3.fromRGB(200, 200, 215), 11)
local function syncLootDist()
    lootDistLbl.Text = "显示距离: " .. HITM.lootMaxDist
end
mkBtn(pageLoot, "−100", 108, 187, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.lootMaxDist = math.clamp(HITM.lootMaxDist - 100, 50, 3000) syncLootDist() pcall(refreshLootESP)
end)
mkBtn(pageLoot, "+100", 156, 187, 44, 24, Color3.fromRGB(45, 45, 58), function()
    HITM.lootMaxDist = math.clamp(HITM.lootMaxDist + 100, 50, 3000) syncLootDist() pcall(refreshLootESP)
end)

saveBtn.MouseButton1Click:Connect(function()
    HITM.lootKeywords = kwBox.Text
    local ok = saveConfigToFile(HITM)
    saveBtn.Text = ok and "已保存 ✓" or "保存失败"
    task.delay(1.5, function()
        if saveBtn and saveBtn.Parent then saveBtn.Text = "保存设置" end
    end)
end)

closeBtn.MouseButton1Click:Connect(function()
    pcall(HITM.cleanup)
    pcall(function() sg:Destroy() end)
    shared["HITMInstance"] = nil
    getgenv().HITMActive = nil
end)

local ballSavedPosition = nil

local function openPanelFromBall()
    -- 直接从球自身的 (absPos - Position.Offset) 求出该坐标系下的固定顶栏偏移，不依赖 panel 当前位置
    local insetX = ball.AbsolutePosition.X - ball.Position.X.Offset
    local insetY = ball.AbsolutePosition.Y - ball.Position.Y.Offset
    local targetAbsX = ball.AbsolutePosition.X
    local targetAbsY = ball.AbsolutePosition.Y
    local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or VIEW

    ballSavedPosition = ball.Position
    local targetX = targetAbsX
    local targetY = targetAbsY - 4
    if targetX + PANEL_W > vp.X then
        targetX = math.max(4, vp.X - PANEL_W - 4)
    end
    if targetX < 4 then targetX = 4 end
    if targetY + PANEL_H > vp.Y then targetY = math.max(4, vp.Y - PANEL_H - 4) end
    if targetY < 4 then targetY = 4 end

    -- 反推 Position.Offset：posOffset = 目标屏幕像素 - inset
    panel.Position = UDim2.fromOffset(math.floor(targetX - insetX), math.floor(targetY - insetY))
    panel.Visible = true
    ball.Visible = false   -- 球消失，面板原地展开
end

local function closePanelToBall()
    panel.Visible = false
    ball.Visible = true
    if ballSavedPosition then
        ball.Position = ballSavedPosition
        ballSavedPosition = nil
    end
end

local function attachDrag(handle, target, onTap, onMoved, widthPx, heightPx)
    widthPx = widthPx or BALL_SIZE
    heightPx = heightPx or 30
    local dragging, moved = false, false
    local activeInput, activeType = nil, nil
    local startInputPos, startTargetPos, lastInputPos, downTime = nil, nil, nil, 0
    local uiConns = {}
    local function cleanupConns()
        for _, c in ipairs(uiConns) do pcall(function() c:Disconnect() end) end
        table.clear(uiConns)
    end
    table.insert(HITM.espConns, { Disconnect = cleanupConns })

    handle.Active = true
    handle.Draggable = false -- 关闭 Roblox 内置拖拽，完全自管

    table.insert(uiConns, handle.InputBegan:Connect(function(i)
        if not uiAlive() then return end
        if i.UserInputType ~= Enum.UserInputType.Touch and i.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        if not dragging then
            dragging, moved = true, false
            activeInput = i
            activeType = i.UserInputType
            local p = Vector2.new(i.Position.X, i.Position.Y)
            startInputPos, lastInputPos = p, p
            startTargetPos = target.Position
            downTime = os.clock()
        end
    end))

    table.insert(uiConns, UIS.InputChanged:Connect(function(i)
        if not uiAlive() or not dragging or not lastInputPos then return end
        local ok = (activeType == Enum.UserInputType.Touch) and (i == activeInput)
            or (activeType == Enum.UserInputType.MouseButton1 and i.UserInputType == Enum.UserInputType.MouseMovement)
        if not ok then return end
        local now = Vector2.new(i.Position.X, i.Position.Y)
        local totalDelta = now - startInputPos
        -- 只有位移超过 14 像素才认定是拖动并移动球
        if totalDelta.Magnitude > 14 then
            moved = true
        end
        if moved then
            target.Position = UDim2.fromOffset(startTargetPos.X.Offset + totalDelta.X, startTargetPos.Y.Offset + totalDelta.Y)
            if onMoved then onMoved() end
        end
        lastInputPos = now
    end))

    table.insert(uiConns, UIS.InputEnded:Connect(function(i)
        if not uiAlive() then return end
        if not dragging then return end
        local isEnd = (activeType == Enum.UserInputType.Touch and i == activeInput)
            or (activeType == Enum.UserInputType.MouseButton1 and i.UserInputType == Enum.UserInputType.MouseButton1)
        if not isEnd then return end
        local pressDur = os.clock() - downTime
        local isClick = (not moved) and (pressDur < 0.6)
        dragging, moved, activeInput = false, false, nil
        if isClick and onTap then
            task.defer(function()
                if uiAlive() then pcall(onTap) end
            end)
        end
    end))
end

-- 「穿」球：单指点击开关穿墙，单指拖动移位并记忆坐标
local function onNoclipBallTap()
    HITM.noclipEnabled = not HITM.noclipEnabled
    if not HITM.noclipEnabled then pcall(restoreNoclip) end
    if noclipToggle and noclipToggle.Parent then
        noclipToggle.Text = (HITM.noclipEnabled and "✓ " or "○ ") .. "穿墙（关闭自动恢复碰撞）"
        noclipToggle.BackgroundColor3 = HITM.noclipEnabled and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52)
    end
    refreshNcBall()
end

local function onNoclipBallMoved()
    HITM.ncBallX = ncBall.Position.X.Offset
    HITM.ncBallY = ncBall.Position.Y.Offset
end

attachDrag(ncBall, ncBall, onNoclipBallTap, onNoclipBallMoved, NC_SIZE, NC_SIZE)

-- 「穿」球的拖拽与点按统一由下方 attachDrag 接管，不再单独注册 UIS 监听

attachDrag(ball, ball, function()
    if panel.Visible then
        closePanelToBall()
    else
        openPanelFromBall()
    end
end, nil)

attachDrag(titleBar, panel, nil, nil)
collapseBtn.MouseButton1Click:Connect(closePanelToBall)

print("[HITM] 加载完成，点击悬浮球 ◈ 展开面板（配置自动读取: " .. tostring(CONFIG_FILE) .. "）")
