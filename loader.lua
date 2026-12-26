-- ============================================================
-- 双脚本手动切换器（杀手 HITM / 白落通缉）
-- 点哪个按钮跑哪个；切换前先清理上一个，互不干扰
-- ============================================================
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer

local SRC_HITM = [==[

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

]==]

local SRC_WANTED = [==[
print("[ESP] LOADING v-car")







local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local cam = workspace.CurrentCamera
local lp = Players.LocalPlayer


local function hardCleanup()
    local old = shared["ESPInstance"] or getgenv().ESPActive
    if old and type(old) == "table" then
        pcall(function()

            if old.conn then old.conn:Disconnect() end
            if old.addConn then old.addConn:Disconnect() end
            if old.remConn then old.remConn:Disconnect() end
            if old.hbConn then old.hbConn:Disconnect() end
            if old.hbCharConn then old.hbCharConn:Disconnect() end
            if old.hbSpawnConn then old.hbSpawnConn:Disconnect() end
            if old.radarConn then old.radarConn:Disconnect() end
            if old.worldConn then old.worldConn:Disconnect() end

            if old.world then
                if old.world.drawings then
                    for _, e in pairs(old.world.drawings) do
                        for _, k in ipairs({"box", "outline", "name", "dist"}) do
                            if e[k] then pcall(function() e[k]:Remove() end) end
                        end
                    end
                end
                if old.world.codeDrawings then
                    for _, e in pairs(old.world.codeDrawings) do
                        for _, k in ipairs({"box", "outline", "name", "dist"}) do
                            if e[k] then pcall(function() e[k]:Remove() end) end
                        end
                    end
                end
            end

            if old.ballConns then
                for _, c in ipairs(old.ballConns) do pcall(function() c:Disconnect() end) end
            end
            if old.radarDragConns then
                for _, c in ipairs(old.radarDragConns) do pcall(function() c:Disconnect() end) end
            end

            if old.drawings then
                for _, e in pairs(old.drawings) do
                    for _, k in ipairs({"box", "outline", "name", "dist", "healthBg", "healthBar"}) do
                        if e[k] then pcall(function() e[k]:Remove() end) end
                    end
                end
            end

            if old.ex then
                if old.ex.codePool then
                    for _, e in ipairs(old.ex.codePool) do
                        if e.main then pcall(function() e.main:Remove() end) end
                        if e.sub then pcall(function() e.sub:Remove() end) end
                    end
                end
                if old.ex.powerPool then
                    for _, e in pairs(old.ex.powerPool) do
                        if e.label then pcall(function() e.label:Destroy() end) end
                        if e.sub then pcall(function() e.sub:Destroy() end) end
                    end
                end
                if old.ex.liftPool then
                    for _, e in pairs(old.ex.liftPool) do
                        if e.label then pcall(function() e.label:Destroy() end) end
                        if e.sub then pcall(function() e.sub:Destroy() end) end
                    end
                end
                if old.ex.gui then pcall(function() old.ex.gui:Destroy() end) end
                if old.exScanTask then pcall(function() task.cancel(old.ex) end) end
            end

            if old.noclipEnabled then
                pcall(function()
                    if old.noclipOriginals then
                        for part, o in pairs(old.noclipOriginals) do
                            pcall(function() part.CanCollide = o end)
                        end
                    end
                end)
            end
            if old.noclipConn then pcall(function() old.noclipConn:Disconnect() end) end
            if old.noclipCharConn then pcall(function() old.noclipCharConn:Disconnect() end) end


            if old.hbOriginals then
                for part, orig in pairs(old.hbOriginals) do
                    pcall(function() part.Size = orig end)
                    pcall(function() part.Transparency = 1 end)
                end
            end

            if old.gui then pcall(function() old.gui:Destroy() end) end
            if old.radarGui then pcall(function() old.radarGui:Destroy() end) end
        end)
    end

    for _, parent in ipairs({CoreGui, lp:FindFirstChild("PlayerGui")}) do
        if parent then
            for _, n in ipairs({"ESPPanel", "ESPRadar", "ESPBall", "ESPExpanded", "ExtractLabels", "ESPNoclipBall"}) do
                local g = parent:FindFirstChild(n)
                if g then pcall(function() g:Destroy() end) end
            end
        end
    end
    shared["ESPInstance"] = nil
    getgenv().ESPActive = nil
end
hardCleanup()


local ESP = {
    enabled = true,
    showBox = true,
    showName = true,
    showDist = true,
    showHealth = true,
    maxDist = 800,
    drawings = {},
    conn = nil,
    gui = nil,

    hbEnabled = true,
    hbScale = 2.5,
    hbShow = true,
    hbIncludeSelf = false,
    hbHead = true,
    hbTorso = true,
    hbOnlyOne = false,
    hbOriginals = {},
    hbConn = nil,
    whitelist = {},

    ex = false,
    noclipEnabled = false,

}
shared["ESPInstance"] = ESP
getgenv().ESPActive = ESP


ESP.ex = {
    showCode = true,
    showPower = true,
    showLift = true,
    maxDist = 300,
    cache = { codes = {}, powers = {}, lifts = {} },
    codePool = {},
    powerPool = {},
    liftPool = {},
}


local exGui = Instance.new("ScreenGui")
exGui.Name = "ExtractLabels"
exGui.ResetOnSpawn = false
exGui.DisplayOrder = 997
exGui.IgnoreGuiInset = true
pcall(function() exGui.Parent = game:GetService("CoreGui") end)
if not exGui.Parent then
    exGui.Parent = lp:FindFirstChild("PlayerGui") or lp:WaitForChild("PlayerGui")
end
ESP.ex.gui = exGui

local BOX_COLOR = Color3.fromRGB(0, 255, 130)
local NAME_COLOR = Color3.fromRGB(255, 255, 255)
local DIST_COLOR = Color3.fromRGB(190, 190, 210)
local ALERT_COLOR = Color3.fromRGB(255, 70, 70)


local CONFIG_FILE = "operit_esp_config.json"

local function serialize(v, indent)
    indent = indent or ""
    local t = type(v)
    if t == "number" then
        return tostring(v)
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "table" then
        local parts = {}
        local ni = indent .. "  "
        for k, val in pairs(v) do
            local key
            if type(k) == "string" and k:match("^[%a_][%w_]*$") then
                key = k
            else
                key = "[" .. serialize(k, ni) .. "]"
            end
            table.insert(parts, ni .. key .. " = " .. serialize(val, ni))
        end
        if #parts == 0 then return "{}" end
        return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
    end
    return "nil"
end

local function saveConfig()
    local data = {
        showBox = ESP.showBox,
        showName = ESP.showName,
        showDist = ESP.showDist,
        showHealth = ESP.showHealth,
        maxDist = ESP.maxDist,
        hbEnabled = ESP.hbEnabled,
        hbScale = ESP.hbScale,
        hbShow = ESP.hbShow,
        hbIncludeSelf = ESP.hbIncludeSelf,
        hbHead = ESP.hbHead,
        hbTorso = ESP.hbTorso,
        noclipEnabled = ESP.noclipEnabled or false,
        minimized = ESP.minimized or false,
        whitelist = ESP.whitelist,
        currentPage = ESP.currentPage or "visual",
        ballPosX = ESP.ballPosX,
        ballPosY = ESP.ballPosY,
        noclipBallX = ESP.noclipBallX,
        noclipBallY = ESP.noclipBallY,
        wShowWeapon = ESP.world and ESP.world.showWeapon,
        wShowTankBoss = ESP.world and ESP.world.showTankBoss,
        wShowCode = ESP.world and ESP.world.showCode,
        wShowATM = ESP.world and ESP.world.showATM,
        wMaxDist = ESP.world and ESP.world.maxDist,
    }
    local ok = pcall(function()
        if writefile then
            writefile(CONFIG_FILE, serialize(data, ""))
            return true
        end
        return false
    end)
    return ok
end

local function loadConfig()
    local ok, content = pcall(function()
        if isfile and isfile(CONFIG_FILE) and readfile then
            return readfile(CONFIG_FILE)
        end
        return nil
    end)
    if not ok or not content or #content < 5 then return false end

    local fn = loadstring or load
    local chunk = fn and fn("return " .. content)
    if not chunk then return false end
    local sok, data = pcall(chunk)
    if not sok or type(data) ~= "table" then return false end


    local function num(k, min, max)
        if type(data[k]) == "number" then
            ESP[k] = math.clamp(data[k], min, max)
        end
    end
    local function bool(k)
        if type(data[k]) == "boolean" then ESP[k] = data[k] end
    end

    bool("showBox") bool("showName") bool("showDist") bool("showHealth")
    num("maxDist", 50, 5000)
    bool("hbEnabled") num("hbScale", 1, 20)
    bool("hbShow") bool("hbIncludeSelf")
    bool("hbHead") bool("hbTorso")
    bool("minimized")
    bool("noclipEnabled")
    if type(data.whitelist) == "table" then
        ESP.whitelist = {}
        for name, v in pairs(data.whitelist) do
            if type(name) == "string" and v == true then
                ESP.whitelist[name] = true
            end
        end
        print("[ESP] 已恢复白名单 " .. tostring(#(function() local t={} for _ in pairs(ESP.whitelist) do t[#t+1]=1 end return t end)()) .. " 人")
    end

    if type(data.currentPage) == "string" then ESP.currentPage = data.currentPage end
    if type(data.ballPosX) == "number" then ESP.ballPosX = data.ballPosX end
    if type(data.ballPosY) == "number" then ESP.ballPosY = data.ballPosY end
    if type(data.noclipBallX) == "number" then ESP.noclipBallX = data.noclipBallX end
    if type(data.noclipBallY) == "number" then ESP.noclipBallY = data.noclipBallY end

    if ESP.world then
        if type(data.wShowWeapon) == "boolean" then ESP.world.showWeapon = data.wShowWeapon end
        if type(data.wShowTankBoss) == "boolean" then ESP.world.showTankBoss = data.wShowTankBoss end
        if type(data.wShowCode) == "boolean" then ESP.world.showCode = data.wShowCode end
        if type(data.wShowATM) == "boolean" then ESP.world.showATM = data.wShowATM end
        if type(data.wMaxDist) == "number" then ESP.world.maxDist = math.clamp(data.wMaxDist, 50, 2000) end
    else
        ESP._pendingWorld = {
            showWeapon = data.wShowWeapon,
            showTankBoss = data.wShowTankBoss,
            showCode = data.wShowCode,
            showATM = data.wShowATM,
            maxDist = data.wMaxDist,
        }
    end

    print("[ESP] 已读取保存的配置")
    return true
end

local hasSavedConfig = loadConfig()

local FIELDS = {"box", "outline", "name", "dist", "healthBg", "healthBar"}



local function readWantedData(player)
    local data = {}


    local ok, team = pcall(function()
        return player:GetAttribute("currentTeam")
    end)
    if ok and type(team) == "string" then
        data.team = team:lower()
        data.isPolice = (data.team == "police" or data.team == "cop" or data.team == "law")
        data.isSyndicate = (data.team == "syndicate" or data.team == "synthicate" or data.team == "gang" or data.team == "criminal")
        data.faction = data.isPolice and "POLICE" or (data.isSyndicate and "SYNDICATE" or "CIV")
        data.fromAttr = true
    end


    local okW, wantedLv = pcall(function()
        return player:GetAttribute("wantedLevel")
    end)
    if okW and type(wantedLv) == "number" and wantedLv > 0 then
        data.isWanted = true
        data.wantedLevel = wantedLv
    end


    local okB, bounty = pcall(function()
        return player:GetAttribute("bounty")
    end)
    if okB and type(bounty) == "number" and bounty > 0 then
        data.bounty = bounty
    end


    local ch = player.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum then
        data.hp = hum.Health
        data.maxHp = hum.MaxHealth
        data.hpRatio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
    end


    if not data.fromAttr and ch then
        local head = ch:FindFirstChild("Head")
        local np = head and head:FindFirstChildOfClass("BillboardGui")
        if np then
            local function visible(lbl)
                if not lbl then return false end
                local okv, v = pcall(function() return lbl.Visible end)
                return okv and v == true
            end
            data.isPolice = visible(np:FindFirstChild("PoliceLabel"))
            data.isSyndicate = visible(np:FindFirstChild("SyndicateLabel"))
            data.isWanted = data.isWanted or visible(np:FindFirstChild("WantedLabel"))
            if data.isPolice then data.faction = "POLICE"
            elseif data.isSyndicate then data.faction = "SYNDICATE"
            elseif data.isWanted then data.faction = "WANTED"
            else data.faction = "CIV" end


            if not data.hpRatio then
                local hb = np:FindFirstChild("HealthBar")
                local green = hb and hb:FindFirstChild("Green")
                if green then
                    local oksc, sc = pcall(function() return green.Size.X.Scale end)
                    if oksc and type(sc) == "number" then
                        data.hpRatio = math.clamp(sc, 0, 1)
                    end
                end
            end
        end
    end

    if not data.faction then data.faction = "CIV" end
    return data
end

local function newObj(class)
    local ok, obj = pcall(function() return Drawing.new(class) end)
    if ok then return obj end
    return nil
end

local function createESP(player)
    if player == lp then return nil end
    local e = {}

    e.box = newObj("Square")
    if e.box then
        e.box.Thickness = 1.5
        e.box.Color = BOX_COLOR
        e.box.Filled = false
        e.box.Visible = false
    end

    e.outline = newObj("Square")
    if e.outline then
        e.outline.Thickness = 3
        e.outline.Color = Color3.fromRGB(0, 0, 0)
        e.outline.Filled = false
        e.outline.Visible = false
    end

    e.name = newObj("Text")
    if e.name then
        e.name.Size = 15
        e.name.Center = true
        e.name.Outline = true
        e.name.OutlineColor = Color3.fromRGB(0, 0, 0)
        e.name.Color = NAME_COLOR
        e.name.Font = 2
        e.name.Visible = false
    end

    e.dist = newObj("Text")
    if e.dist then
        e.dist.Size = 13
        e.dist.Center = true
        e.dist.Outline = true
        e.dist.OutlineColor = Color3.fromRGB(0, 0, 0)
        e.dist.Color = DIST_COLOR
        e.dist.Font = 2
        e.dist.Visible = false
    end

    e.healthBg = newObj("Square")
    if e.healthBg then
        e.healthBg.Thickness = 1
        e.healthBg.Color = Color3.fromRGB(25, 25, 25)
        e.healthBg.Filled = true
        e.healthBg.Visible = false
    end

    e.healthBar = newObj("Square")
    if e.healthBar then
        e.healthBar.Thickness = 1
        e.healthBar.Color = Color3.fromRGB(0, 220, 90)
        e.healthBar.Filled = true
        e.healthBar.Visible = false
    end

    return e
end

local function hideAll(e)
    for _, k in ipairs(FIELDS) do
        if e[k] then e[k].Visible = false end
    end
end

local function removeESP(player)
    local e = ESP.drawings[player]
    if not e then return end
    for _, k in ipairs(FIELDS) do
        if e[k] then pcall(function() e[k]:Remove() end) end
    end
    ESP.drawings[player] = nil
end

local function renderPlayer(player)
    if not ESP.enabled or player == lp then
        if ESP.drawings[player] then hideAll(ESP.drawings[player]) end
        return
    end

    local e = ESP.drawings[player]
    if not e then
        e = createESP(player)
        if not e then return end
        ESP.drawings[player] = e
    end

    local char = player.Character
    if not char then hideAll(e) return end

    local hrp = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not head or not hum or hum.Health <= 0 then
        hideAll(e)
        return
    end

    local myChar = lp.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local dist = myHrp and (hrp.Position - myHrp.Position).Magnitude or 0
    if dist > ESP.maxDist then hideAll(e) return end

    local rootPos, rootOn = cam:WorldToViewportPoint(hrp.Position)
    if not rootOn then hideAll(e) return end

    local headPos, headOn = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.6, 0))
    local footPos, footOn = cam:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))
    if not headOn or not footOn then hideAll(e) return end

    local height = math.abs(footPos.Y - headPos.Y)
    local width = height * 0.55
    if height < 3 then hideAll(e) return end

    local x = headPos.X - width / 2
    local y = headPos.Y


    local wanted = readWantedData(player)


    local hpRatio
    if wanted and wanted.hpRatio then
        hpRatio = wanted.hpRatio
    else
        hpRatio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
    end


    local factionColor = BOX_COLOR
    local factionTxt = ""
    if wanted then
        if wanted.isPolice then
            factionColor = Color3.fromRGB(70, 150, 255)
            factionTxt = "警察"
        elseif wanted.isSyndicate then
            factionColor = Color3.fromRGB(255, 150, 40)
            factionTxt = "罪犯"
        elseif wanted.isWanted then
            factionColor = Color3.fromRGB(255, 60, 60)
            factionTxt = "通缉"
        else
            factionColor = Color3.fromRGB(140, 220, 120)
            factionTxt = "平民"
        end
    end


    local flt = ESP.factionFilter
    if flt and flt ~= "all" and wanted then
        local pass = false
        if flt == "police" and wanted.isPolice then pass = true
        elseif flt == "syndicate" and wanted.isSyndicate then pass = true
        elseif flt == "wanted" and wanted.isWanted then pass = true
        elseif flt == "civ" and (not wanted.isPolice and not wanted.isSyndicate and not wanted.isWanted) then pass = true
        end
        if not pass then
            hideAll(e)
            return
        end
    end

    local barColor = Color3.fromRGB(0, 220, 90)
    if hpRatio < 0.3 then
        barColor = ALERT_COLOR
    elseif hpRatio < 0.6 then
        barColor = Color3.fromRGB(255, 190, 60)
    end

    if ESP.showBox then
        if e.outline then
            e.outline.Position = Vector2.new(x - 1, y - 1)
            e.outline.Size = Vector2.new(width + 2, height + 2)
            e.outline.Visible = true
        end
        if e.box then
            e.box.Position = Vector2.new(x, y)
            e.box.Size = Vector2.new(width, height)
            e.box.Color = factionColor
            e.box.Visible = true
        end
    else
        if e.box then e.box.Visible = false end
        if e.outline then e.outline.Visible = false end
    end

    if ESP.showName and e.name then
        e.name.Text = player.Name .. (factionTxt ~= "" and (" [" .. factionTxt .. "]") or "")
        e.name.Position = Vector2.new(rootPos.X, y - 18)
        e.name.Color = factionColor
        e.name.Visible = true
    elseif e.name then
        e.name.Visible = false
    end

    if ESP.showDist and e.dist then
        local hpTxt = ""
        if wanted and wanted.hp and wanted.maxHp then
            hpTxt = string.format("  %d/%d", math.floor(wanted.hp), math.floor(wanted.maxHp))
        elseif wanted and wanted.hpRatio then
            hpTxt = string.format("  %d%%", math.floor(wanted.hpRatio * 100))
        end
        e.dist.Text = string.format("%d m%s", math.floor(dist), hpTxt)
        e.dist.Position = Vector2.new(rootPos.X, y + height + 3)
        e.dist.Color = barColor
        e.dist.Visible = true
    elseif e.dist then
        e.dist.Visible = false
    end

    if ESP.showHealth and e.healthBg and e.healthBar then
        local barW = 3
        local barX = x - barW - 4
        e.healthBg.Position = Vector2.new(barX, y)
        e.healthBg.Size = Vector2.new(barW, height)
        e.healthBg.Visible = true
        local hH = math.max(height * hpRatio, 1)
        e.healthBar.Position = Vector2.new(barX, y + (height - hH))
        e.healthBar.Size = Vector2.new(barW, hH)
        e.healthBar.Color = barColor
        e.healthBar.Visible = true
    else
        if e.healthBg then e.healthBg.Visible = false end
        if e.healthBar then e.healthBar.Visible = false end
    end
end


local function exNewObj(class)
    local ok, o = pcall(function() return Drawing.new(class) end)
    if ok then return o end
    return nil
end

local function exColorName(c)
    local r, g, b = math.floor(c.R*255), math.floor(c.G*255), math.floor(c.B*255)

    local mx = math.max(r, g, b)
    local mn = math.min(r, g, b)
    local sat = mx - mn

    if mx > 190 and sat < 40 then return "白色闸门", Color3.fromRGB(255,255,255) end

    if mx < 80 then return "黑色闸门", Color3.fromRGB(160,160,160) end

    if r >= mx and r > 130 and g < 110 and b < 110 then return "红色闸门", Color3.fromRGB(255,70,70) end

    if g >= mx and g > 120 and r < 130 and b < 160 then return "绿色闸门", Color3.fromRGB(70,230,120) end

    if b >= mx and b > 130 and r < 130 and g < 150 then return "蓝色闸门", Color3.fromRGB(80,160,255) end

    if r > 160 and g > 140 and b < 110 then return "黄色闸门", Color3.fromRGB(255,225,60) end

    if r > 130 and b > 130 and g < 120 then return "紫色闸门", Color3.fromRGB(190,110,255) end

    if r > 180 and g > 80 and g < 160 and b < 90 then return "橙色闸门", Color3.fromRGB(255,160,50) end

    if g > 130 and b > 130 and r < 110 then return "青色闸门", Color3.fromRGB(70,220,220) end

    return string.format("RGB %d,%d,%d", r, g, b), Color3.fromRGB(r, g, b)
end

local function exNearest(className, targetName, fromPos, maxD)
    local bestD, bestPos
    for _, d in ipairs(workspace:GetDescendants()) do
        if d.ClassName == className and d.Name == targetName then
            local ok, p = pcall(function()
                if d:IsA("BasePart") then return d.Position end
                local r = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart")
                return r and r.Position
            end)
            if ok and p then
                local dist = (p - fromPos).Magnitude
                if dist <= maxD and (not bestD or dist < bestD) then
                    bestD, bestPos = dist, p
                end
            end
        end
    end
    return bestD, bestPos
end


local scanExCache = function()
    local ex = ESP.ex
    if not ex then return end
    local ch = lp.Character
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    local origin = hrp and hrp.Position or Vector3.zero

    local codes, powers, lifts = {}, {}, {}


    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Model") then
            local n = d.Name
            if n == "Code" then
                local root = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart")
                if root then
                    local dist = (root.Position - origin).Magnitude
                    if dist <= ex.maxDist then
                        local txt = nil
                        for _, t in ipairs(d:GetDescendants()) do
                            if t:IsA("TextLabel") and t.Text and #t.Text > 3 then
                                txt = t.Text; break
                            end
                        end
                        if txt then
                            table.insert(codes, { pos = root.Position, txt = txt, dist = dist })
                        end
                    end
                end
            elseif n == "PowerSwitch" then
                local root = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart")
                if root then
                    local dist = (root.Position - origin).Magnitude
                    if dist <= ex.maxDist then
                        local wc = nil
                        for _, w in ipairs(d:GetDescendants()) do
                            if w:IsA("BasePart") and w.Name == "WireColor" then
                                wc = w.Color; break
                            end
                        end
                        local cname, ccol = "?", Color3.fromRGB(180,180,180)
                        if wc then cname, ccol = exColorName(wc) end
                        table.insert(powers, { pos = root.Position, cname = cname, color = ccol, dist = dist, id = d })
                    end
                end
            elseif n == "LiftDoor" then
                local root = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart")
                if root then
                    local dist = (root.Position - origin).Magnitude
                    if dist <= ex.maxDist then
                        table.insert(lifts, { pos = root.Position, dist = dist, id = d })
                    end
                end
            end
        end
    end


    table.sort(codes, function(a,b) return a.dist < b.dist end)
    table.sort(powers, function(a,b) return a.dist < b.dist end)
    table.sort(lifts, function(a,b) return a.dist < b.dist end)

    while #codes > 8 do table.remove(codes) end
    while #powers > 8 do table.remove(powers) end
    while #lifts > 8 do table.remove(lifts) end

    ex.cache = { codes = codes, powers = powers, lifts = lifts }
end


ESP.exScanTask = task.spawn(function()
    task.wait(2)
    while ESP.gui and ESP.gui.Parent do
        pcall(scanExCache)
        task.wait(2)
    end
end)

local exD = nil


ESP.conn = RunService.RenderStepped:Connect(function()
    for _, p in ipairs(Players:GetPlayers()) do
        local ok = pcall(renderPlayer, p)
        if not ok then end
    end


    local okEx = pcall(function()
        local ex = ESP.ex
        if not ex or not ex.cache then return end
        local ch = lp.Character
        local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local origin = hrp.Position
        local c = ex.cache


        if ex.showCode and c.codes then
            for i, item in ipairs(c.codes) do
                local e = ex.codePool[i]
                if not e then
                    e = {}
                    e.main = exNewObj("Text")
                    e.sub = exNewObj("Text")
                    if e.main then
                        e.main.Size = 18; e.main.Center = true; e.main.Outline = true
                        e.main.OutlineColor = Color3.fromRGB(0,0,0)
                        e.main.Color = Color3.fromRGB(255, 230, 60)
                        e.main.Font = 2; e.main.Visible = false
                    end
                    if e.sub then
                        e.sub.Size = 12; e.sub.Center = true; e.sub.Outline = true
                        e.sub.OutlineColor = Color3.fromRGB(0,0,0)
                        e.sub.Color = Color3.fromRGB(200,200,200)
                        e.sub.Font = 2; e.sub.Visible = false
                    end
                    ex.codePool[i] = e
                end
                local dist = (item.pos - origin).Magnitude
                local sp, on = cam:WorldToViewportPoint(item.pos + Vector3.new(0, 8, 0))
                if on and dist <= ex.maxDist and e.main then
                    e.main.Text = "CODE: " .. item.txt
                    e.main.Position = Vector2.new(sp.X, sp.Y)
                    e.main.Visible = true
                    e.sub.Text = string.format("%.0fm", dist)
                    e.sub.Position = Vector2.new(sp.X, sp.Y + 20)
                    e.sub.Visible = true
                else
                    if e.main then e.main.Visible = false end
                    if e.sub then e.sub.Visible = false end
                end
            end

            for i = #c.codes + 1, #ex.codePool do
                local e = ex.codePool[i]
                if e.main then e.main.Visible = false end
                if e.sub then e.sub.Visible = false end
            end
        else
            for _, e in ipairs(ex.codePool) do
                if e.main then e.main.Visible = false end
                if e.sub then e.sub.Visible = false end
            end
        end


        if ex.showPower and c.powers then
            local usedP = {}
            for i, item in ipairs(c.powers) do
                local key = item.id or i
                usedP[key] = true
                local e = ex.powerPool[key]
                if not e then
                    e = {}
                    e.label = Instance.new("TextLabel")
                    e.label.BackgroundTransparency = 1
                    e.label.Size = UDim2.new(0, 200, 0, 18)
                    e.label.AnchorPoint = Vector2.new(0.5, 1)
                    e.label.Font = Enum.Font.GothamBold
                    e.label.TextSize = 14
                    e.label.TextColor3 = Color3.fromRGB(255,255,255)
                    e.label.TextStrokeTransparency = 0
                    e.label.TextStrokeColor3 = Color3.fromRGB(0,0,0)
                    e.label.Text = ""
                    e.label.Visible = false
                    e.label.Parent = ESP.ex.gui
                    e.sub = Instance.new("TextLabel")
                    e.sub.BackgroundTransparency = 1
                    e.sub.Size = UDim2.new(0, 200, 0, 14)
                    e.sub.AnchorPoint = Vector2.new(0.5, 0)
                    e.sub.Font = Enum.Font.GothamMedium
                    e.sub.TextSize = 12
                    e.sub.TextColor3 = Color3.fromRGB(200,200,200)
                    e.sub.TextStrokeTransparency = 0
                    e.sub.TextStrokeColor3 = Color3.fromRGB(0,0,0)
                    e.sub.Text = ""
                    e.sub.Visible = false
                    e.sub.Parent = ESP.ex.gui
                    ex.powerPool[key] = e
                end
                local dist = (item.pos - origin).Magnitude
                local sp, on = cam:WorldToViewportPoint(item.pos + Vector3.new(0, 8, 0))
                if on and dist <= ex.maxDist then
                    e.label.Text = item.cname
                    e.label.TextColor3 = item.color

                    local lx, ly = e.lastX or -9999, e.lastY or -9999
                    if math.abs(sp.X - lx) > 1.5 or math.abs(sp.Y - ly) > 1.5 then
                        e.lastX, e.lastY = sp.X, sp.Y
                        e.label.Position = UDim2.new(0, sp.X, 0, sp.Y)
                        e.sub.Position = UDim2.new(0, sp.X, 0, sp.Y + 1)
                    end
                    e.label.Visible = true
                    e.sub.Text = string.format("%.0fm", dist)
                    e.sub.Visible = true
                else
                    e.label.Visible = false
                    e.sub.Visible = false
                end
            end
            for key, e in pairs(ex.powerPool) do
                if not usedP[key] then
                    if e.label then e.label.Visible = false end
                    if e.sub then e.sub.Visible = false end
                end
            end
        else
            for _, e in ipairs(ex.powerPool) do
                if e.label then e.label.Visible = false end
                if e.sub then e.sub.Visible = false end
            end
        end


        if ex.showLift and c.lifts then
            local usedL = {}
            for i, item in ipairs(c.lifts) do
                local key = item.id or i
                usedL[key] = true
                local e = ex.liftPool[key]
                if not e then
                    e = {}
                    e.label = Instance.new("TextLabel")
                    e.label.BackgroundTransparency = 1
                    e.label.Size = UDim2.new(0, 200, 0, 18)
                    e.label.AnchorPoint = Vector2.new(0.5, 1)
                    e.label.Font = Enum.Font.GothamBold
                    e.label.TextSize = 14
                    e.label.TextColor3 = Color3.fromRGB(100, 230, 255)
                    e.label.TextStrokeTransparency = 0
                    e.label.TextStrokeColor3 = Color3.fromRGB(0,0,0)
                    e.label.Text = ""
                    e.label.Visible = false
                    e.label.Parent = ESP.ex.gui
                    e.sub = Instance.new("TextLabel")
                    e.sub.BackgroundTransparency = 1
                    e.sub.Size = UDim2.new(0, 200, 0, 14)
                    e.sub.AnchorPoint = Vector2.new(0.5, 0)
                    e.sub.Font = Enum.Font.GothamMedium
                    e.sub.TextSize = 12
                    e.sub.TextColor3 = Color3.fromRGB(180, 220, 255)
                    e.sub.TextStrokeTransparency = 0
                    e.sub.TextStrokeColor3 = Color3.fromRGB(0,0,0)
                    e.sub.Text = ""
                    e.sub.Visible = false
                    e.sub.Parent = ESP.ex.gui
                    ex.liftPool[key] = e
                end
                local dist = (item.pos - origin).Magnitude
                local sp, on = cam:WorldToViewportPoint(item.pos + Vector3.new(0, 10, 0))
                if on and dist <= ex.maxDist then
                    e.label.Text = "撤离电梯"
                    local lx, ly = e.lastX or -9999, e.lastY or -9999
                    if math.abs(sp.X - lx) > 1.5 or math.abs(sp.Y - ly) > 1.5 then
                        e.lastX, e.lastY = sp.X, sp.Y
                        e.label.Position = UDim2.new(0, sp.X, 0, sp.Y)
                        e.sub.Position = UDim2.new(0, sp.X, 0, sp.Y + 1)
                    end
                    e.label.Visible = true
                    e.sub.Text = string.format("%.0fm", dist)
                    e.sub.Visible = true
                else
                    e.label.Visible = false
                    e.sub.Visible = false
                end
            end
            for key, e in pairs(ex.liftPool) do
                if not usedL[key] then
                    if e.label then e.label.Visible = false end
                    if e.sub then e.sub.Visible = false end
                end
            end
        else
            for _, e in ipairs(ex.liftPool) do
                if e.label then e.label.Visible = false end
                if e.sub then e.sub.Visible = false end
            end
        end
    end)
end)

ESP.addConn = Players.PlayerAdded:Connect(function(p)
    if p ~= lp then ESP.drawings[p] = createESP(p) end
end)
ESP.remConn = Players.PlayerRemoving:Connect(function(p)
    removeESP(p)
end)


local function isHitboxPart(part)
    local n = part.Name:lower()

    if n:find("hitbox") or n:find("hitbox") or n:find("hurtbox")
        or n:find("hurt") or n:find("damagebox") or n:find("collider")
        or n:find("hit_") or n:find("_hit") then
        return true
    end


    local stock = {
        humanoidrootpart = true, head = true, torso = true,
        upperTorso = true, lowertorso = true,
        leftarm = true, rightarm = true, leftleg = true, rightleg = true,
        leftupperarm = true, rightupperarm = true,
        leftlowerarm = true, rightlowerarm = true,
        leftupperleg = true, rightupperleg = true,
        leftlowerleg = true, rightlowerleg = true,
        lefthand = true, righthand = true, leftfoot = true, rightfoot = true,
    }
    if stock[n] then return false end
    if part.Transparency >= 0.9 and part.CanCollide == false and not part.Massless then

        return true
    end
    return false
end


local function shouldScalePart(part)
    local n = part.Name:lower()
    if n:find("head") then
        return ESP.hbHead
    elseif n:find("root") or n:find("torso") or n:find("body") then
        return ESP.hbTorso
    end
    return true
end

local function hbRemember(part)
    if not ESP.hbOriginals[part] then
        ESP.hbOriginals[part] = part.Size
    end
end

local function hbScaleChar(char)
    if not char then return end
    local hitCount = 0
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then


            local isHit = isHitboxPart(part)
            local named = shouldScalePart(part)
            if isHit or named then hbRemember(part) end
            if isHit then
            hitCount = hitCount + 1
            if not shouldScalePart(part) then

                local o = ESP.hbOriginals[part]
                if o then
                    pcall(function() part.Size = o end)
                end
                pcall(function()
                    part.Transparency = 1
                    part.Material = Enum.Material.SmoothPlastic
                end)
            else
                local o = ESP.hbOriginals[part]
                local s = ESP.hbScale
                pcall(function()
                    part.Size = Vector3.new(o.X * s, o.Y * s, o.Z * s)
                    part.CanCollide = false
                    part.Massless = true
                    if ESP.hbShow then
                        part.Transparency = 0.72
                        part.Color = Color3.fromRGB(255, 60, 60)
                        part.Material = Enum.Material.Neon
                    else
                        part.Transparency = 1
                        part.Material = Enum.Material.SmoothPlastic
                    end
                end)
            end
            end
        end
    end
end

local function hbRestoreChar(char)
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") and isHitboxPart(part) then
            local o = ESP.hbOriginals[part]
            if o then
                pcall(function() part.Size = o end)
                ESP.hbOriginals[part] = nil
            end
            pcall(function() part.Transparency = 1 end)
        end
    end
end


function ESP.isWhitelisted(player)
    if not ESP.whitelist then return false end
    return ESP.whitelist[player.Name] == true
end


function ESP.shouldScalePlayer(p)
    if not ESP.hbEnabled then return false end
    if p == lp and not ESP.hbIncludeSelf then return false end
    if ESP.isWhitelisted(p) then return false end
    return true
end








ESP.noclipEnabled = false
ESP.noclipOriginals = nil
ESP.noclipConn = nil
ESP.noclipIgnore = {
    hitbox = true, hurtbox = true, damagebox = true, collider = true,
}
ESP.noclipModified = 0

local function ncSkip(part)
    local n = string.lower(part.Name)
    if ESP.noclipIgnore[n] then return true end
    if string.find(n, "hitbox", 1, true) or string.find(n, "hurtbox", 1, true)
        or string.find(n, "damagebox", 1, true) or string.find(n, "collider", 1, true)
        or string.find(n, "hit_", 1, true) or string.find(n, "_hit", 1, true) then
        return true
    end
    return false
end

local function ncApply(char)
    if not char then return end
    if ESP.noclipOriginals == nil then ESP.noclipOriginals = {} end
    local hit = 0
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if not ncSkip(part) then
                if ESP.noclipOriginals[part] == nil then
                    ESP.noclipOriginals[part] = part.CanCollide
                end
                if part.CanCollide then
                    pcall(function() part.CanCollide = false end)
                end
                if ESP.noclipOriginals[part] == true then
                    hit = hit + 1
                end
            end
        end
    end
    ESP.noclipModified = hit
end

local function ncRestore(char)
    if not char or not ESP.noclipOriginals then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            local o = ESP.noclipOriginals[part]
            if o ~= nil then
                pcall(function() part.CanCollide = o end)
            end
        end
    end
    ESP.noclipOriginals = nil
    ESP.noclipModified = 0
end


function ESP.setNoclip(on)
    ESP.noclipEnabled = (on == true)
    if not ESP.noclipEnabled then
        local ch = lp.Character
        if ESP.noclipOriginals then
            if ch then
                for _, part in ipairs(ch:GetDescendants()) do
                    if part:IsA("BasePart") then
                        local o = ESP.noclipOriginals[part]
                        if o ~= nil then pcall(function() part.CanCollide = o end) end
                    end
                end
            end
        end
        ESP.noclipOriginals = nil
        ESP.noclipModified = 0
        print("[ESP] 穿墙 = false（已还原）")
        return false
    end
    if not ESP.noclipConn then
        ESP.noclipConn = RunService.Heartbeat:Connect(function()
            if not ESP.noclipEnabled then return end
            local ch = lp.Character
            if not ch then return end
            ncApply(ch)
        end)
    end
    print("[ESP] 穿墙 = true")
    return true
end


local ncCharConn = nil
pcall(function()
    ncCharConn = lp.CharacterAdded:Connect(function(char)
        ESP.noclipOriginals = nil
        if ESP.noclipEnabled then
            task.wait(0.3)
            if ESP.noclipEnabled then ncApply(char) end
        end
    end)
end)
ESP.noclipCharConn = ncCharConn

function ESP.hbRefreshAll()
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then

            local shouldScale = ESP.shouldScalePlayer(p)
            if shouldScale then
                hbScaleChar(p.Character)
            else

                hbRestoreChar(p.Character)
            end
        end
    end
end


ESP.hbCharConn = Players.PlayerAdded:Connect(function(p)
    p.CharacterAdded:Connect(function(char)
        task.wait(0.4)
        if ESP.shouldScalePlayer(p) then hbScaleChar(char) end
    end)
end)
for _, p in ipairs(Players:GetPlayers()) do
    p.CharacterAdded:Connect(function(char)
        task.wait(0.4)
        if ESP.shouldScalePlayer(p) then hbScaleChar(char) end
    end)
end



ESP.hbSpawnConn = Players.PlayerAdded:Connect(function(p)
    p.CharacterAdded:Connect(function(char)
        for _, t in ipairs({0.4, 1.2, 2.5}) do
            task.wait(t)
            if char and char.Parent and ESP.shouldScalePlayer(p) then
                hbScaleChar(char)
            end
        end
    end)
end)
for _, p in ipairs(Players:GetPlayers()) do
    p.CharacterAdded:Connect(function(char)
        for _, t in ipairs({0.4, 1.2, 2.5}) do
            task.wait(t)
            if char and char.Parent and ESP.shouldScalePlayer(p) then
                hbScaleChar(char)
            end
        end
    end)
end


local hbAccum = 0
ESP.hbConn = RunService.Heartbeat:Connect(function(dt)
    if not ESP.hbEnabled then return end
    hbAccum = hbAccum + dt
    if hbAccum < 0.5 then return end
    hbAccum = 0
    for _, p in ipairs(Players:GetPlayers()) do

        local shouldScale = ESP.shouldScalePlayer(p)
        if p.Character then
            if shouldScale then
                for _, part in ipairs(p.Character:GetDescendants()) do
                    if part:IsA("BasePart") and isHitboxPart(part) then
                        if not shouldScalePart(part) then

                            local o = ESP.hbOriginals[part]
                            if o and (part.Size - o).Magnitude > 0.05 then
                                pcall(function() part.Size = o end)
                            end
                            if part.Transparency ~= 1 or part.Material == Enum.Material.Neon then
                                pcall(function()
                                    part.Transparency = 1
                                    part.Material = Enum.Material.SmoothPlastic
                                end)
                            end
                        else
                            local o = ESP.hbOriginals[part]
                            if o then
                                local s = ESP.hbScale
                                local want = Vector3.new(o.X * s, o.Y * s, o.Z * s)
                                if (part.Size - want).Magnitude > 0.05 then
                                    pcall(function() part.Size = want end)
                                end
                                if ESP.hbShow then
                                    if part.Transparency ~= 0.72 or part.Material ~= Enum.Material.Neon then
                                        pcall(function()
                                            part.Transparency = 0.72
                                            part.Material = Enum.Material.Neon
                                            part.Color = Color3.fromRGB(255, 60, 60)
                                        end)
                                    end
                                else
                                    if part.Transparency ~= 1 or part.Material == Enum.Material.Neon then
                                        pcall(function()
                                            part.Transparency = 1
                                            part.Material = Enum.Material.SmoothPlastic
                                        end)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end)


ESP.hbRefreshAll()




local WorldESP = {
    enabled = true,
    codeDrawings = {},
    showNPC = true,
    showDialogueNPC = false,
    showNormalNPC = false,
    showVehicle = false,
    showWeapon = false,
    showATM = true,
    showTankBoss = true,
    showCode = true,
    maxDist = 500,
    drawings = {},
    conn = nil,
}
ESP.world = WorldESP


if ESP._pendingWorld then
    local pw = ESP._pendingWorld
    if type(pw.showWeapon) == "boolean" then WorldESP.showWeapon = pw.showWeapon end
    if type(pw.showTankBoss) == "boolean" then WorldESP.showTankBoss = pw.showTankBoss end
    if type(pw.showCode) == "boolean" then WorldESP.showCode = pw.showCode end
    if type(pw.maxDist) == "number" then WorldESP.maxDist = math.clamp(pw.maxDist, 50, 2000) end
    ESP._pendingWorld = nil
    print("[ESP] 已应用世界实体配置")
end

local function wNewObj(class)
    local ok, obj = pcall(function() return Drawing.new(class) end)
    if ok then return obj end
    return nil
end

local function wCreate()
    local e = {}

    e.name = wNewObj("Text")
    if e.name then
        e.name.Size = 13
        e.name.Center = true
        e.name.Outline = true
        e.name.OutlineColor = Color3.fromRGB(0, 0, 0)
        e.name.Font = 2
        e.name.Visible = false
    end
    e.dist = wNewObj("Text")
    if e.dist then
        e.dist.Size = 11
        e.dist.Center = true
        e.dist.Outline = true
        e.dist.OutlineColor = Color3.fromRGB(0, 0, 0)
        e.dist.Font = 2
        e.dist.Visible = false
    end
    return e
end

local function wHide(e)
    if e.name then e.name.Visible = false end
    if e.dist then e.dist.Visible = false end
end

local function wRemove(model)
    local e = WorldESP.drawings[model]
    if not e then return end
    for _, k in ipairs({"name", "dist"}) do
        if e[k] then pcall(function() e[k]:Remove() end) end
    end
    WorldESP.drawings[model] = nil
end


local function classifyModel(model)

    if model:IsA("Model") then
        local n = model.Name:lower()

        local excluded = n:find("lift") or n:find("wrench") or n:find("pad")
            or n:find("zone") or n:find("spawn") or n:find("shell") or n:find("ammo")
        if not excluded and (n:find("tank") or n:find("boss")) then

            local hum = model:FindFirstChildOfClass("Humanoid")
            if hum then
                return "tankboss", Color3.fromRGB(255, 60, 60)
            end
        end
    end


    if model:IsA("Model") then
        local n = model.Name:lower()
        if n:find("atm") and not n:find("door") then
            return "atm", Color3.fromRGB(0, 220, 255)
        end
    end

    return nil, nil
end


local function scanCodeLabels()
    local results = {}
    local pg = WorldESP._playerGui
    if not pg or not pg.Parent then
        pg = lp:FindFirstChild("PlayerGui")
        WorldESP._playerGui = pg
    end
    if not pg then return results end

    local function checkObj(c)
        if c:IsA("TextLabel") then
            local txt = c.Text
            if txt and #txt >= 3 and #txt <= 8 and txt:match("^%d+$") then
                local n = c.Name:lower()
                local pn = c.Parent and c.Parent.Name:lower() or ""
                if n:find("code") or n:find("pin") or n:find("password") or n:find("digit")
                    or pn:find("code") or pn:find("pin") or pn:find("keypad") then
                    table.insert(results, {label = c, text = txt})
                end
            end
        end
    end

    for _, top in ipairs(pg:GetChildren()) do
        checkObj(top)
        for _, c2 in ipairs(top:GetChildren()) do
            checkObj(c2)
            for _, c3 in ipairs(c2:GetChildren()) do
                checkObj(c3)
            end
        end
    end
    return results
end


local function getModelPos(model)
    local ok, cf = pcall(function() return model:GetBoundingBox() end)
    if ok and cf then return cf.Position end
    local prim = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
    if prim then return prim.Position end
    return nil
end


local function renderWorldEntity(model, kind, color)
    local e = WorldESP.drawings[model]
    if not e then
        e = wCreate()
        WorldESP.drawings[model] = e
    end

    local pos = getModelPos(model)
    if not pos then wHide(e) return end

    local myChar = lp.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if not myHrp then wHide(e) return end

    local dist = (pos - myHrp.Position).Magnitude
    if dist > WorldESP.maxDist then wHide(e) return end

    local screenPos, onScreen = cam:WorldToViewportPoint(pos)
    if not onScreen then wHide(e) return end


    local label = model.Name
    local hpTxt = ""
    local hpRatio = nil

    if kind == "tankboss" then
        label = "[坦克Boss] " .. label

        local okH, hp = pcall(function() return model:GetAttribute("health") end)
        local okM, maxHp = pcall(function() return model:GetAttribute("maxHealth") end)
        if okH and okM and type(hp) == "number" and type(maxHp) == "number" and maxHp > 0 then
            hpRatio = math.clamp(hp / maxHp, 0, 1)
            hpTxt = string.format("  %d/%d", math.floor(hp), math.floor(maxHp))
        end
    elseif kind == "atm" then
        label = "[ATM] " .. label
    end

    if e.name then
        e.name.Text = label
        e.name.Position = Vector2.new(screenPos.X, screenPos.Y - 20)

        if hpRatio and hpRatio < 0.3 then
            e.name.Color = Color3.fromRGB(255, 50, 50)
        elseif hpRatio and hpRatio < 0.6 then
            e.name.Color = Color3.fromRGB(255, 180, 60)
        else
            e.name.Color = color
        end
        e.name.Visible = true
    end

    if e.dist then
        e.dist.Text = string.format("%d m%s", math.floor(dist), hpTxt)
        e.dist.Position = Vector2.new(screenPos.X, screenPos.Y + 4)
        e.dist.Color = hpRatio and (hpRatio < 0.3 and Color3.fromRGB(255, 50, 50) or color) or color
        e.dist.Visible = true
    end
end


WorldESP.tracked = {}
local scanAccum = 0


ESP.worldScanConn = RunService.Heartbeat:Connect(function(dt)
    if not WorldESP.enabled then
        if next(WorldESP.tracked) then WorldESP.tracked = {} end
        return
    end

    scanAccum = scanAccum + dt
    if scanAccum < 1.0 then return end
    scanAccum = 0

    local found = {}

    if not WorldESP._localFolder or not WorldESP._localFolder.Parent then
        WorldESP._localFolder = workspace:FindFirstChild("Local")
    end
    if not WorldESP._gizmos or not WorldESP._gizmos.Parent then
        WorldESP._gizmos = WorldESP._localFolder and WorldESP._localFolder:FindFirstChild("Gizmos")
    end


    if WorldESP.showTankBoss then
        if not WorldESP._mobs or not WorldESP._mobs.Parent then
            WorldESP._mobs = workspace:FindFirstChild("Mobs")
        end
        local mobs = WorldESP._mobs
        if mobs then
            for _, item in ipairs(mobs:GetChildren()) do
                local nl = item.Name:lower()
                if nl:find("tank") or nl:find("boss") or item.Name == "Tank" then
                    found[item] = {kind = "tankboss", color = Color3.fromRGB(255, 60, 60)}
                end
            end
        end
    end

    local gizmos = WorldESP._gizmos
    if gizmos then
        for _, item in ipairs(gizmos:GetChildren()) do
            local nl = item.Name:lower()
            if WorldESP.showATM and nl:find("atm") and not nl:find("door") then

                local okH, ht = pcall(function() return item:GetAttribute("highlightType") end)
                local isRobbed = false
                if okH and ht then
                    local hts = tostring(ht):lower()
                    if hts ~= "white" and hts ~= "" then
                        isRobbed = true
                    end
                end
                if not isRobbed then
                    found[item] = {kind = "atm", color = Color3.fromRGB(0, 220, 255)}
                end
            elseif WorldESP.showTankBoss and (nl:find("tank") or nl:find("boss")) then
                if not (nl:find("lift") or nl:find("pad") or nl:find("zone")) then
                    found[item] = {kind = "tankboss", color = Color3.fromRGB(255, 60, 60)}
                end
            end
        end
    end

    WorldESP.tracked = found


    for model, _ in pairs(WorldESP.drawings) do
        if not found[model] then
            wRemove(model)
        end
    end
end)


ESP.worldRenderConn = RunService.RenderStepped:Connect(function()
    if not WorldESP.enabled then return end
    for model, info in pairs(WorldESP.tracked) do
        pcall(renderWorldEntity, model, info.kind, info.color)
    end
end)



local codeScanAccum = 0
local cachedCodes = {}
ESP.codeRenderConn = RunService.RenderStepped:Connect(function(dt)

    if WorldESP.showCode then

        codeScanAccum = codeScanAccum + (dt or 0.016)
        if codeScanAccum >= 1.0 then
            codeScanAccum = 0
            local ok, result = pcall(scanCodeLabels)
            if ok then cachedCodes = result end
        end
        local codes = cachedCodes
        local myChar2 = lp.Character
        local myHrp2 = myChar2 and myChar2:FindFirstChild("HumanoidRootPart")
        local idx = 0
        if myHrp2 then
            for _, c in ipairs(codes) do
                if #c.text >= 3 and #c.text <= 8 then

                    local absPos
                    local target = c.label
                    local okPos = pcall(function()
                        if target:IsA("GuiObject") then
                            local p = target.AbsolutePosition
                            local sp, on = cam:WorldToViewportPoint(myHrp2.Position)
                            absPos = Vector2.new(p.X, p.Y)
                        end
                    end)

                    local worldPos = nil
                    pcall(function()
                        local adornee = target:FindFirstAncestorWhichIsA("Model") or target:FindFirstAncestorWhichIsA("BasePart")
                        if adornee then
                            if adornee:IsA("Model") then
                                local cf = adornee:GetBoundingBox()
                                worldPos = cf.Position
                            else
                                worldPos = adornee.Position
                            end
                        end
                    end)

                    if worldPos then
                        local dist = (worldPos - myHrp2.Position).Magnitude
                        if dist <= WorldESP.maxDist then
                            local screenPos, onScreen = cam:WorldToViewportPoint(worldPos)
                            if onScreen then
                                idx = idx + 1
                                local key = c.label
                                local e = WorldESP.codeDrawings[key]
                                if not e then
                                    e = wCreate()
                                    WorldESP.codeDrawings[key] = e
                                end
                                if e.name then
                                    e.name.Text = "CODE: " .. c.text
                                    e.name.Position = Vector2.new(screenPos.X, screenPos.Y - 20)
                                    e.name.Color = Color3.fromRGB(255, 255, 80)
                                    e.name.Size = 16
                                    e.name.Visible = true
                                end
                                if e.dist then
                                    e.dist.Text = string.format("%d m", math.floor(dist))
                                    e.dist.Position = Vector2.new(screenPos.X, screenPos.Y + 2)
                                    e.dist.Color = Color3.fromRGB(255, 255, 80)
                                    e.dist.Visible = true
                                end
                            end
                        end
                    end
                end
            end
        end
    else

        for key, e in pairs(WorldESP.codeDrawings) do
            wHide(e)
        end
    end
end)


function WorldESP.destroy()
    if ESP.worldConn then
        pcall(function() ESP.worldConn:Disconnect() end)
        ESP.worldConn = nil
    end
    for m, _ in pairs(WorldESP.drawings) do
        wRemove(m)
    end
    WorldESP.drawings = {}

    for k, e in pairs(WorldESP.codeDrawings or {}) do
        for _, f in ipairs({"box", "outline", "name", "dist"}) do
            if e[f] then pcall(function() e[f]:Remove() end) end
        end
    end
    WorldESP.codeDrawings = {}
end


local pg = lp:FindFirstChild("PlayerGui") or lp:WaitForChild("PlayerGui")
local sg = Instance.new("ScreenGui")
sg.Name = "ESPPanel"
sg.ResetOnSpawn = false
sg.DisplayOrder = 999
sg.IgnoreGuiInset = true
local okParent = pcall(function() sg.Parent = CoreGui end)
if not okParent or not sg.Parent then
    sg.Parent = pg
end
ESP.gui = sg


if ESP.radarGui then
    pcall(function() ESP.radarGui:Destroy() end)
    ESP.radarGui = nil
end
if ESP.radarConn then
    pcall(function() ESP.radarConn:Disconnect() end)
    ESP.radarConn = nil
end
ESP.radarEnabled = false


local BALL_SIZE = 52
local VIEW = workspace.CurrentCamera.ViewportSize


local initBallX = ESP.ballPosX or 20
local initBallY = ESP.ballPosY or (VIEW.Y / 2 - BALL_SIZE / 2)

initBallX = math.clamp(initBallX, 0, math.max(0, VIEW.X - BALL_SIZE))
initBallY = math.clamp(initBallY, 0, math.max(0, VIEW.Y - BALL_SIZE))

local ball = Instance.new("TextButton")
ball.Name = "ESPBall"
ball.Size = UDim2.new(0, BALL_SIZE, 0, BALL_SIZE)
ball.Position = UDim2.new(0, initBallX, 0, initBallY)
ball.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
ball.BackgroundTransparency = 0.1
ball.BorderSizePixel = 0
ball.Text = "◈"
ball.Font = Enum.Font.GothamBold
ball.TextSize = 22
ball.TextColor3 = Color3.fromRGB(0, 255, 140)
ball.AutoButtonColor = false
ball.Active = true
ball.Parent = sg

local ballCorner = Instance.new("UICorner")
ballCorner.CornerRadius = UDim.new(1, 0)
ballCorner.Parent = ball

local ballStroke = Instance.new("UIStroke")
ballStroke.Color = Color3.fromRGB(0, 220, 130)
ballStroke.Thickness = 2
ballStroke.Transparency = 0.25
ballStroke.Parent = ball


local dot = Instance.new("Frame")
dot.Size = UDim2.new(0, 8, 0, 8)
dot.Position = UDim2.new(1, -13, 0, 5)
dot.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
dot.BorderSizePixel = 0
dot.Visible = false
dot.Parent = ball
local dotC = Instance.new("UICorner")
dotC.CornerRadius = UDim.new(1, 0)
dotC.Parent = dot


local PANEL_W = 200
local panel = Instance.new("Frame")
panel.Name = "ESPExpanded"
panel.Size = UDim2.new(0, PANEL_W, 0, 340)
panel.Position = UDim2.new(0, 20, 0, 60)
panel.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
panel.BackgroundTransparency = 0.06
panel.BorderSizePixel = 0
panel.Visible = false
panel.Active = true
panel.Parent = sg
local pc = Instance.new("UICorner")
pc.CornerRadius = UDim.new(0, 12)
pc.Parent = panel
local pStroke = Instance.new("UIStroke")
pStroke.Color = Color3.fromRGB(0, 200, 130)
pStroke.Thickness = 1.5
pStroke.Transparency = 0.55
pStroke.Parent = panel


local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 28)
titleBar.BackgroundTransparency = 1
titleBar.Active = true
titleBar.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -60, 0, 28)
title.Position = UDim2.new(0, 12, 0, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 11
title.TextColor3 = Color3.fromRGB(0, 255, 140)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "白落自用通缉脚本"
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
collapseBtn.Parent = titleBar
local cbC = Instance.new("UICorner")
cbC.CornerRadius = UDim.new(0, 5)
cbC.Parent = collapseBtn


local TAB_Y = 30
local TAB_H = 26
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, TAB_H)
tabBar.Position = UDim2.new(0, 8, 0, TAB_Y)
tabBar.BackgroundTransparency = 1
tabBar.Parent = panel

local CONTENT_H = 360
local content = Instance.new("Frame")
content.Size = UDim2.new(1, -16, 0, CONTENT_H)
content.Position = UDim2.new(0, 8, 0, TAB_Y + TAB_H + 4)
content.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
content.BackgroundTransparency = 0.2
content.BorderSizePixel = 0
content.ClipsDescendants = true
content.Parent = panel
local cC = Instance.new("UICorner")
cC.CornerRadius = UDim.new(0, 8)
cC.Parent = content


local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(1, -16, 0, 26)
closeBtn.Position = UDim2.new(0, 8, 0, TAB_Y + TAB_H + 4 + CONTENT_H + 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(90, 35, 45)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.GothamMedium
closeBtn.TextSize = 11
closeBtn.TextColor3 = Color3.fromRGB(255, 200, 200)
closeBtn.Text = "还原并关闭"
closeBtn.AutoButtonColor = false
closeBtn.Parent = panel
local closeC = Instance.new("UICorner")
closeC.CornerRadius = UDim.new(0, 6)
closeC.Parent = closeBtn

local PANEL_H = TAB_Y + TAB_H + 4 + CONTENT_H + 4 + 26 + 8
panel.Size = UDim2.new(0, PANEL_W, 0, PANEL_H)
panel.Position = UDim2.new(0, 20, 0, 60)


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
    l.Font = Enum.Font.Code
    l.TextSize = size or 11
    l.TextColor3 = color
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Text = text
    l.Parent = parent
    return l
end


local pageVisual = Instance.new("Frame")
pageVisual.Size = UDim2.new(1, 0, 1, 0)
pageVisual.BackgroundTransparency = 1
pageVisual.Parent = content

local pageHitbox = Instance.new("Frame")
pageHitbox.Size = UDim2.new(1, 0, 1, 0)
pageHitbox.BackgroundTransparency = 1
pageHitbox.Visible = false
pageHitbox.Parent = content

local pageExtract = Instance.new("Frame")
pageExtract.Size = UDim2.new(1, 0, 1, 0)
pageExtract.BackgroundTransparency = 1
pageExtract.Visible = false
pageExtract.Parent = content

local pageFunc = Instance.new("Frame")
pageFunc.Size = UDim2.new(1, 0, 1, 0)
pageFunc.BackgroundTransparency = 1
pageFunc.Visible = false
pageFunc.Parent = content

local tabVisual = mkBtn(tabBar, "透视", 0, 0, 44, TAB_H, Color3.fromRGB(30, 110, 75), function() end)
local tabHitbox = mkBtn(tabBar, "范围", 46, 0, 44, TAB_H, Color3.fromRGB(46, 40, 44), function() end)
local tabExtract = mkBtn(tabBar, "撤离", 92, 0, 44, TAB_H, Color3.fromRGB(46, 40, 44), function() end)
local tabFunc = mkBtn(tabBar, "功能", 138, 0, 44, TAB_H, Color3.fromRGB(46, 40, 44), function() end)

local function switchPage(name)
    ESP.currentPage = name
    pageVisual.Visible = (name == "visual")
    pageHitbox.Visible = (name == "hitbox")
    pageExtract.Visible = (name == "extract")
    pageFunc.Visible = (name == "func")
    tabVisual.BackgroundColor3 = (name == "visual") and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
    tabHitbox.BackgroundColor3 = (name == "hitbox") and Color3.fromRGB(150, 50, 55) or Color3.fromRGB(46, 40, 44)
    tabExtract.BackgroundColor3 = (name == "extract") and Color3.fromRGB(30, 130, 170) or Color3.fromRGB(46, 40, 44)
    tabFunc.BackgroundColor3 = (name == "func") and Color3.fromRGB(60, 90, 170) or Color3.fromRGB(46, 40, 44)
end
ESP.switchPage = switchPage
tabVisual.MouseButton1Click:Connect(function() switchPage("visual") end)
tabHitbox.MouseButton1Click:Connect(function() switchPage("hitbox") end)
tabExtract.MouseButton1Click:Connect(function() switchPage("extract") end)
tabFunc.MouseButton1Click:Connect(function() switchPage("func") end)


local VY = 8

local _espToggleBtns = {}

local function _refreshToggleBtn(key)
    local b = _espToggleBtns[key]
    if not b then return end
    local on = ESP[key] == true
    b.Text = (on and "✓ " or "○ ") .. b:GetAttribute("label")
    b.BackgroundColor3 = on and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52)
end


local function refreshAllToggleBtns()
    for k in pairs(_espToggleBtns) do _refreshToggleBtn(k) end
end
ESP.refreshAllToggleBtns = refreshAllToggleBtns

local function mkESPToggle(text, x, y, w, key)
    local b = mkBtn(pageVisual, text, x, y, w, 28, Color3.fromRGB(40, 40, 52), function()
        ESP[key] = not ESP[key]
        _refreshToggleBtn(key)
        print("[ESP] " .. text .. " = " .. tostring(ESP[key]))
    end)
    b:SetAttribute("label", text)
    _espToggleBtns[key] = b
    _refreshToggleBtn(key)
    return b
end

mkESPToggle("方块框", 8, VY, 88, "showBox")
mkESPToggle("名字", 100, VY, 88, "showName")
mkESPToggle("距离", 8, VY + 34, 88, "showDist")
mkESPToggle("血量条", 100, VY + 34, 88, "showHealth")


local factionFilter = mkBtn(pageVisual, "阵营: 全部", 8, VY + 66, 180, 24, Color3.fromRGB(45, 45, 58), function() end)
local factionModes = {"all", "police", "syndicate", "wanted", "civ"}
local factionNames = {all = "全部", police = "警察", syndicate = "罪犯", wanted = "通缉", civ = "平民"}
local factionIdx = 1
factionFilter.MouseButton1Click:Connect(function()
    factionIdx = factionIdx % #factionModes + 1
    ESP.factionFilter = factionModes[factionIdx]
    factionFilter.Text = "阵营: " .. factionNames[ESP.factionFilter]
    print("[ESP] 阵营过滤 = " .. ESP.factionFilter)
end)
ESP.factionFilter = "all"


local wY = VY + 92
local wTitle = mkLbl(pageVisual, "世界实体", 8, wY, 180, 16, Color3.fromRGB(255, 200, 90), 11)
wTitle.Font = Enum.Font.GothamBold

local wtoggle1
wtoggle1 = mkBtn(pageVisual, ESP.world.showATM and "✓ ATM" or "○ ATM", 8, wY + 18, 88, 24,
    ESP.world.showATM and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52), function()
    ESP.world.showATM = not ESP.world.showATM
    wtoggle1.Text = (ESP.world.showATM and "✓ " or "○ ") .. "ATM"
    wtoggle1.BackgroundColor3 = ESP.world.showATM and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52)
    print("[ESP] ATM绘制 = " .. tostring(ESP.world.showATM))
end)

local wtoggle2
wtoggle2 = mkBtn(pageVisual, ESP.world.showTankBoss and "✓ 坦克Boss" or "○ 坦克Boss", 100, wY + 18, 88, 24,
    ESP.world.showTankBoss and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52), function()
    ESP.world.showTankBoss = not ESP.world.showTankBoss
    wtoggle2.Text = (ESP.world.showTankBoss and "✓ " or "○ ") .. "坦克Boss"
    wtoggle2.BackgroundColor3 = ESP.world.showTankBoss and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52)
    print("[ESP] 坦克Boss绘制 = " .. tostring(ESP.world.showTankBoss))
end)

local wtoggle3
wtoggle3 = mkBtn(pageVisual, ESP.world.showCode and "✓ 密码条" or "○ 密码条", 8, wY + 46, 180, 24,
    ESP.world.showCode and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52), function()
    ESP.world.showCode = not ESP.world.showCode
    wtoggle3.Text = (ESP.world.showCode and "✓ " or "○ ") .. "密码条"
    wtoggle3.BackgroundColor3 = ESP.world.showCode and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52)
    print("[ESP] 密码条绘制 = " .. tostring(ESP.world.showCode))
end)

local espRangeLbl = mkLbl(pageVisual, "范围 " .. ESP.maxDist .. " m", 8, VY + 182, 180, 18, Color3.fromRGB(255, 220, 100), 12)
mkBtn(pageVisual, "−200", 8, VY + 204, 88, 26, Color3.fromRGB(45, 45, 58), function()
    ESP.maxDist = math.clamp(ESP.maxDist - 200, 50, 5000)
    espRangeLbl.Text = "范围 " .. ESP.maxDist .. " m"
end)
mkBtn(pageVisual, "+200", 100, VY + 204, 88, 26, Color3.fromRGB(45, 45, 58), function()
    ESP.maxDist = math.clamp(ESP.maxDist + 200, 50, 5000)
    espRangeLbl.Text = "范围 " .. ESP.maxDist .. " m"
end)

local espCountLbl = mkLbl(pageVisual, "追踪 0 人", 8, VY + 238, 180, 18, Color3.fromRGB(150, 150, 170), 11)
espCountLbl.TextXAlignment = Enum.TextXAlignment.Center

mkBtn(pageVisual, "保存设置", 8, VY + 260, 88, 26, Color3.fromRGB(35, 90, 130), function()
    local ok = saveConfig()
    print("[ESP] " .. (ok and "配置已保存" or "保存失败"))
end)
local resetBtn1
resetBtn1 = mkBtn(pageVisual, "重置默认", 100, VY + 260, 88, 26, Color3.fromRGB(70, 55, 45), function()
    ESP.showBox = true ESP.showName = true ESP.showDist = true ESP.showHealth = true
    ESP.maxDist = 800
    ESP.hbEnabled = true ESP.hbScale = 2.0 ESP.hbShow = true ESP.hbIncludeSelf = false
    ESP.hbHead = true ESP.hbTorso = true
    ESP.hbRefreshAll()
    refreshAllToggleBtns()
    resetBtn1.Text = "已重置"
    task.delay(1.5, function()
        if resetBtn1 and resetBtn1.Parent then resetBtn1.Text = "重置默认" end
    end)
end)


local HY = 8

local hbToggle
hbToggle = mkBtn(pageHitbox, "■ 放大中 2.0x", 8, HY, 180, 30, Color3.fromRGB(150, 50, 55), function()
    ESP.hbEnabled = not ESP.hbEnabled
    ESP.hbRefreshAll()
    if not ESP.hbEnabled then
        for _, p in ipairs(Players:GetPlayers()) do
            if p.Character then
                for _, part in ipairs(p.Character:GetDescendants()) do
                    if part:IsA("BasePart") and isHitboxPart(part) then
                        pcall(function()
                            part.Transparency = 1
                            part.Material = Enum.Material.SmoothPlastic
                        end)
                    end
                end
            end
        end
    end
    print("[ESP] 人物范围 = " .. tostring(ESP.hbEnabled))
end)

local hbScaleLbl = mkLbl(pageHitbox, string.format("%.1fx", ESP.hbScale), 8, HY + 36, 60, 26, Color3.fromRGB(255, 200, 90), 13)
mkBtn(pageHitbox, "−", 72, HY + 36, 52, 26, Color3.fromRGB(50, 42, 46), function()
    ESP.hbScale = math.max(ESP.hbScale - 0.5, 1)
    hbScaleLbl.Text = string.format("%.1fx", ESP.hbScale)
    ESP.hbRefreshAll()
end)
mkBtn(pageHitbox, "＋", 128, HY + 36, 60, 26, Color3.fromRGB(50, 42, 46), function()
    ESP.hbScale = math.min(ESP.hbScale + 0.5, 20)
    hbScaleLbl.Text = string.format("%.1fx", ESP.hbScale)
    ESP.hbRefreshAll()
end)

local hbShowBtn
hbShowBtn = mkBtn(pageHitbox, (ESP.hbShow and "✓ " or "○ ") .. "显示红框", 8, HY + 68, 180, 28,
    ESP.hbShow and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44), function()
    ESP.hbShow = not ESP.hbShow
    hbShowBtn.Text = (ESP.hbShow and "✓ " or "○ ") .. "显示红框"
    hbShowBtn.BackgroundColor3 = ESP.hbShow and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
    for _, p in ipairs(Players:GetPlayers()) do
        if (p ~= lp or ESP.hbIncludeSelf) and p.Character then
            for _, part in ipairs(p.Character:GetDescendants()) do
                if part:IsA("BasePart") and isHitboxPart(part) then
                    pcall(function()
                        if ESP.hbShow then
                            part.Transparency = 0.72
                            part.Material = Enum.Material.Neon
                            part.Color = Color3.fromRGB(255, 60, 60)
                        else
                            part.Transparency = 1
                            part.Material = Enum.Material.SmoothPlastic
                        end
                    end)
                end
            end
        end
    end
    print("[ESP] 红框 = " .. tostring(ESP.hbShow))
end)

local hbSelf
hbSelf = mkBtn(pageHitbox, (ESP.hbIncludeSelf and "✓" or "○") .. "自己", 8, HY + 102, 56, 26,
    ESP.hbIncludeSelf and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44), function()
    ESP.hbIncludeSelf = not ESP.hbIncludeSelf
    hbSelf.Text = (ESP.hbIncludeSelf and "✓" or "○") .. "自己"
    hbSelf.BackgroundColor3 = ESP.hbIncludeSelf and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
    if not ESP.hbIncludeSelf and lp.Character then
        for _, part in ipairs(lp.Character:GetDescendants()) do
            if part:IsA("BasePart") and isHitboxPart(part) then
                local o = ESP.hbOriginals[part]
                if o then
                    pcall(function() part.Size = o end)
                    ESP.hbOriginals[part] = nil
                end
                pcall(function() part.Transparency = 1 end)
                pcall(function() part.Material = Enum.Material.SmoothPlastic end)
            end
        end
    end
    ESP.hbRefreshAll()
end)

local hbHeadBtn
hbHeadBtn = mkBtn(pageHitbox, (ESP.hbHead and "✓" or "○") .. "头", 68, HY + 102, 56, 26,
    ESP.hbHead and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44), function()
    ESP.hbHead = not ESP.hbHead
    hbHeadBtn.Text = (ESP.hbHead and "✓" or "○") .. "头"
    hbHeadBtn.BackgroundColor3 = ESP.hbHead and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
    ESP.hbRefreshAll()
    print("[ESP] 头 = " .. tostring(ESP.hbHead))
end)

local hbTorsoBtn
hbTorsoBtn = mkBtn(pageHitbox, (ESP.hbTorso and "✓" or "○") .. "躯干", 128, HY + 102, 60, 26,
    ESP.hbTorso and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44), function()
    ESP.hbTorso = not ESP.hbTorso
    hbTorsoBtn.Text = (ESP.hbTorso and "✓" or "○") .. "躯干"
    hbTorsoBtn.BackgroundColor3 = ESP.hbTorso and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
    ESP.hbRefreshAll()
    print("[ESP] 躯干 = " .. tostring(ESP.hbTorso))
end)

local ncBtn
ncBtn = mkBtn(pageFunc, (ESP.noclipEnabled and "✓ " or "○ ") .. "穿墙", 8, 8, 88, 30,
    ESP.noclipEnabled and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44), function()
    ESP.setNoclip(not ESP.noclipEnabled)
    ncBtn.Text = (ESP.noclipEnabled and "✓ " or "○ ") .. "穿墙"
    ncBtn.BackgroundColor3 = ESP.noclipEnabled and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
    ncHintLbl.Text = ESP.noclipEnabled and "穿墙：开" or "穿墙：关"
    if ESP.noclipBallRedraw then pcall(ESP.noclipBallRedraw) end
end)

local ncHintLbl = mkLbl(pageFunc, "穿墙：关", 100, 8, 88, 30, Color3.fromRGB(150, 140, 140), 11)

local funcTip = mkLbl(pageFunc, "更多功能陆续加在这页", 8, 44, 180, 16, Color3.fromRGB(130, 140, 160), 10)
funcTip.TextXAlignment = Enum.TextXAlignment.Center

local hbCountLbl = mkLbl(pageHitbox, "已放大 0 个", 8, HY + 136, 180, 18, Color3.fromRGB(150, 140, 140), 11)
hbCountLbl.TextXAlignment = Enum.TextXAlignment.Center

mkBtn(pageHitbox, "保存设置", 8, HY + 162, 88, 26, Color3.fromRGB(35, 90, 130), function()
    local ok = saveConfig()
    print("[ESP] " .. (ok and "配置已保存" or "保存失败"))
end)
local resetBtn2
resetBtn2 = mkBtn(pageHitbox, "重置默认", 100, HY + 162, 88, 26, Color3.fromRGB(70, 55, 45), function()
    ESP.hbScale = 2.0 ESP.hbShow = true ESP.hbEnabled = true
    hbScaleLbl.Text = "2.0x"
    ESP.hbRefreshAll()
    resetBtn2.Text = "已重置"
    task.delay(1.5, function()
        if resetBtn2 and resetBtn2.Parent then resetBtn2.Text = "重置默认" end
    end)
end)


local wlBtn
do

    local wlOpen = false
    local wlPanel = Instance.new("Frame")
    wlPanel.Size = UDim2.new(1, -8, 1, -8)
    wlPanel.Position = UDim2.new(0, 4, 0, 4)
    wlPanel.BackgroundColor3 = Color3.fromRGB(18, 18, 26)
    wlPanel.BackgroundTransparency = 0.02
    wlPanel.BorderSizePixel = 0
    wlPanel.Visible = false
    wlPanel.ZIndex = 50
    wlPanel.Parent = pageHitbox
    local wlC = Instance.new("UICorner")
    wlC.CornerRadius = UDim.new(0, 6)
    wlC.Parent = wlPanel
    local wlSt = Instance.new("UIStroke")
    wlSt.Color = Color3.fromRGB(120, 200, 255)
    wlSt.Thickness = 1
    wlSt.Transparency = 0.5
    wlSt.Parent = wlPanel


    local wlTitle = Instance.new("TextLabel")
    wlTitle.Size = UDim2.new(1, -60, 0, 18)
    wlTitle.Position = UDim2.new(0, 6, 0, 4)
    wlTitle.BackgroundTransparency = 1
    wlTitle.Font = Enum.Font.GothamBold
    wlTitle.TextSize = 11
    wlTitle.TextColor3 = Color3.fromRGB(120, 200, 255)
    wlTitle.TextXAlignment = Enum.TextXAlignment.Left
    wlTitle.Text = "白名单（名单内不做范围放大）"
    wlTitle.Parent = wlPanel


    local wlClose = Instance.new("TextButton")
    wlClose.Size = UDim2.new(0, 48, 0, 16)
    wlClose.Position = UDim2.new(1, -52, 0, 5)
    wlClose.BackgroundColor3 = Color3.fromRGB(90, 35, 45)
    wlClose.BorderSizePixel = 0
    wlClose.Font = Enum.Font.GothamMedium
    wlClose.TextSize = 10
    wlClose.TextColor3 = Color3.fromRGB(255, 200, 200)
    wlClose.Text = "返回"
    wlClose.AutoButtonColor = false
    wlClose.Parent = wlPanel
    local wlCc = Instance.new("UICorner")
    wlCc.CornerRadius = UDim.new(0, 4)
    wlCc.Parent = wlClose


    local wlList = Instance.new("ScrollingFrame")
    wlList.Size = UDim2.new(1, -12, 1, -30)
    wlList.Position = UDim2.new(0, 6, 0, 26)
    wlList.BackgroundTransparency = 1
    wlList.BorderSizePixel = 0
    wlList.ScrollBarThickness = 4
    wlList.CanvasSize = UDim2.new(0, 0, 0, 0)
    wlList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    wlList.ScrollingDirection = Enum.ScrollingDirection.Y
    wlList.ElasticBehavior = Enum.ElasticBehavior.Never
    wlList.Parent = wlPanel

    local wlLayout = Instance.new("UIListLayout")
    wlLayout.SortOrder = Enum.SortOrder.LayoutOrder
    wlLayout.Padding = UDim.new(0, 3)
    wlLayout.Parent = wlList


    local function rebuildWL()
        for _, c in ipairs(wlList:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") or c:IsA("Frame") then
                c:Destroy()
            end
        end

        local plrs = Players:GetPlayers()
        table.sort(plrs, function(a, b)
            return a.Name:lower() < b.Name:lower()
        end)


        wlList.CanvasSize = UDim2.new(0, 0, 0, 0)

        if #plrs == 0 then
            local empty = Instance.new("TextLabel")
            empty.Size = UDim2.new(1, 0, 0, 20)
            empty.BackgroundTransparency = 1
            empty.Font = Enum.Font.Code
            empty.TextSize = 11
            empty.TextColor3 = Color3.fromRGB(130, 130, 150)
            empty.Text = "服务器里没人"
            empty.LayoutOrder = 0
            empty.ZIndex = 51
            empty.Parent = wlList
            wlList.CanvasSize = UDim2.new(0, 0, 0, 23)
            return
        end

        for i, p in ipairs(plrs) do
            local inWL = ESP.whitelist[p.Name] == true
            local row = Instance.new("TextButton")
            row.Size = UDim2.new(1, 0, 0, 20)
            row.BackgroundColor3 = inWL and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(40, 40, 52)
            row.BorderSizePixel = 0
            row.Font = Enum.Font.Code
            row.TextSize = 11
            row.TextColor3 = inWL and Color3.fromRGB(200, 255, 220) or Color3.fromRGB(210, 210, 220)
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.Text = (inWL and "  ✓ " or "  ○ ") .. p.Name
            row.AutoButtonColor = false
            row.LayoutOrder = i
            row.ZIndex = 51
            row.Parent = wlList

            local rc = Instance.new("UICorner")
            rc.CornerRadius = UDim.new(0, 4)
            rc.Parent = row

            row.MouseButton1Click:Connect(function()
                if ESP.whitelist[p.Name] then
                    ESP.whitelist[p.Name] = nil
                    print("[WL] 移除: " .. p.Name)
                else
                    ESP.whitelist[p.Name] = true
                    print("[WL] 加入: " .. p.Name)
                end
                ESP.hbRefreshAll()
                rebuildWL()
            end)
        end


        wlList.CanvasSize = UDim2.new(0, 0, 0, (#plrs) * 23 + 4)
    end


    local function showWL()
        wlOpen = true
        wlPanel.Visible = true
        rebuildWL()
    end
    local function hideWL()
        wlOpen = false
        wlPanel.Visible = false
    end

    wlClose.MouseButton1Click:Connect(hideWL)


    wlBtn = mkBtn(pageHitbox, "白名单管理", 8, HY + 190, 180, 26, Color3.fromRGB(30, 90, 130), function()
        if wlOpen then hideWL() else showWL() end
    end)


    task.spawn(function()
        while wlPanel.Parent do
            if wlOpen then

                local cur = #Players:GetPlayers()
                if wlPanel:GetAttribute("cnt") ~= cur then
                    wlPanel:SetAttribute("cnt", cur)
                    rebuildWL()
                end
            end
            task.wait(1)
        end
    end)

    ESP.rebuildWhitelistUI = rebuildWL
end


local UIS = game:GetService("UserInputService")
local ballDragging = false
local ballDragStart, ballStartPos
local ballTouchId = nil

local function ballBegin(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        if ballDragging then return end
        ballDragging = true
        ballTouchId = input
        ballDragStart = Vector2.new(input.Position.X, input.Position.Y)
        ballStartPos = ball.Position
    end
end

local function ballMove(input)
    if not ballDragging then return end

    if ballTouchId ~= nil and input ~= ballTouchId then return end
    local now = Vector2.new(input.Position.X, input.Position.Y)
    local d = now - ballDragStart

    local vs = workspace.CurrentCamera.ViewportSize
    local nx = math.clamp(ballStartPos.X.Offset + d.X, 0, math.max(0, vs.X - BALL_SIZE))
    local ny = math.clamp(ballStartPos.Y.Offset + d.Y, 0, math.max(0, vs.Y - BALL_SIZE))
    ball.Position = UDim2.new(0, nx, 0, ny)
end

local function ballEnd(input)
    if not ballDragging then return end

    if ballTouchId ~= nil and input ~= ballTouchId then return end
    ballDragging = false
    ballTouchId = nil

    ESP.ballPosX = ball.Position.X.Offset
    ESP.ballPosY = ball.Position.Y.Offset


    local now = Vector2.new(input.Position.X, input.Position.Y)
    local dist = (now - ballDragStart).Magnitude
    if dist < 8 then

        ball.Visible = false
        panel.Visible = true

        local bx = ball.Position.X.Offset
        local by = ball.Position.Y.Offset
        local vs = workspace.CurrentCamera.ViewportSize

        local px = math.clamp(bx, 0, math.max(0, vs.X - PANEL_W))
        local py = math.clamp(by, 0, math.max(0, vs.Y - PANEL_H))
        panel.Position = UDim2.new(0, px, 0, py)
    end
end

ESP.ballConns = {}
table.insert(ESP.ballConns, ball.InputBegan:Connect(ballBegin))
table.insert(ESP.ballConns, UIS.InputChanged:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
        ballMove(i)
    end
end))
table.insert(ESP.ballConns, UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        ballEnd(i)
    end
end))


local panelDragging = false
local panelDragStart, panelStartPos
local panelTouchId = nil
titleBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        if panelDragging then return end
        panelDragging = true
        panelTouchId = i
        panelDragStart = Vector2.new(i.Position.X, i.Position.Y)
        panelStartPos = panel.Position
    end
end)
table.insert(ESP.ballConns, UIS.InputChanged:Connect(function(i)
    if not panelDragging then return end
    if panelTouchId ~= nil and i ~= panelTouchId then return end
    if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
        local now = Vector2.new(i.Position.X, i.Position.Y)
        local d = now - panelDragStart
        panel.Position = UDim2.new(panelStartPos.X.Scale, panelStartPos.X.Offset + d.X,
                                   panelStartPos.Y.Scale, panelStartPos.Y.Offset + d.Y)
    end
end))
table.insert(ESP.ballConns, UIS.InputEnded:Connect(function(i)
    if not panelDragging then return end
    if panelTouchId ~= nil and i ~= panelTouchId then return end
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        panelDragging = false
        panelTouchId = nil
    end
end))


collapseBtn.MouseButton1Click:Connect(function()
    panel.Visible = false
    ball.Visible = true

    local vs = workspace.CurrentCamera.ViewportSize
    local bx = panel.Position.X.Offset + PANEL_W / 2 - BALL_SIZE / 2
    local by = panel.Position.Y.Offset + 14 - BALL_SIZE / 2
    bx = math.clamp(bx, 0, math.max(0, vs.X - BALL_SIZE))
    by = math.clamp(by, 0, math.max(0, vs.Y - BALL_SIZE))
    ball.Position = UDim2.new(0, bx, 0, by)
    ESP.ballPosX = bx
    ESP.ballPosY = by
end)


local XY = 8

local exTitle = mkLbl(pageExtract, "◎ 撤离点辅助", 8, XY, 180, 16, Color3.fromRGB(80, 200, 255), 11)
exTitle.Font = Enum.Font.GothamBold


local exCodeBtn, exPowerBtn, exLiftBtn

exCodeBtn = mkBtn(pageExtract, "✓ 密码", 8, XY + 20, 56, 26,
    Color3.fromRGB(30, 110, 75), function()
    ESP.ex.showCode = not ESP.ex.showCode
    exCodeBtn.Text = (ESP.ex.showCode and "✓ " or "○ ") .. "密码"
    exCodeBtn.BackgroundColor3 = ESP.ex.showCode and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
end)

exPowerBtn = mkBtn(pageExtract, "✓ 电闸", 68, XY + 20, 56, 26,
    Color3.fromRGB(30, 110, 75), function()
    ESP.ex.showPower = not ESP.ex.showPower
    exPowerBtn.Text = (ESP.ex.showPower and "✓ " or "○ ") .. "电闸"
    exPowerBtn.BackgroundColor3 = ESP.ex.showPower and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
end)

exLiftBtn = mkBtn(pageExtract, "✓ 电梯", 128, XY + 20, 56, 26,
    Color3.fromRGB(30, 110, 75), function()
    ESP.ex.showLift = not ESP.ex.showLift
    exLiftBtn.Text = (ESP.ex.showLift and "✓ " or "○ ") .. "电梯"
    exLiftBtn.BackgroundColor3 = ESP.ex.showLift and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
end)


local exCodeLbl = mkLbl(pageExtract, "密码: --", 8, XY + 52, 180, 20, Color3.fromRGB(255, 230, 60), 13)


local exPowerLbl = mkLbl(pageExtract, "电闸: 未找到", 8, XY + 76, 180, 20, Color3.fromRGB(200, 200, 200), 12)


local exLiftLbl = mkLbl(pageExtract, "电梯: --", 8, XY + 100, 180, 20, Color3.fromRGB(100, 230, 255), 12)


local exTip = mkLbl(pageExtract, "自动显示最近的目标", 8, XY + 128, 180, 16, Color3.fromRGB(130, 140, 160), 10)
exTip.TextXAlignment = Enum.TextXAlignment.Center


local exRangeLbl = mkLbl(pageExtract, "范围 " .. ESP.ex.maxDist .. " m", 8, XY + 150, 180, 18, Color3.fromRGB(255, 220, 100), 12)
mkBtn(pageExtract, "−100", 8, XY + 172, 88, 24, Color3.fromRGB(45, 45, 58), function()
    ESP.ex.maxDist = math.clamp(ESP.ex.maxDist - 100, 50, 1000)
    exRangeLbl.Text = "范围 " .. ESP.ex.maxDist .. " m"
end)
mkBtn(pageExtract, "+100", 100, XY + 172, 88, 24, Color3.fromRGB(45, 45, 58), function()
    ESP.ex.maxDist = math.clamp(ESP.ex.maxDist + 100, 50, 1000)
    exRangeLbl.Text = "范围 " .. ESP.ex.maxDist .. " m"
end)


local confirmStage = 0
local confirmTask = nil

ESP.destroy = function()

    pcall(function()
        if ESP.conn then ESP.conn:Disconnect() ESP.conn = nil end
        if ESP.addConn then ESP.addConn:Disconnect() ESP.addConn = nil end
        if ESP.remConn then ESP.remConn:Disconnect() ESP.remConn = nil end
        if ESP.hbConn then ESP.hbConn:Disconnect() ESP.hbConn = nil end
        if ESP.hbCharConn then ESP.hbCharConn:Disconnect() ESP.hbCharConn = nil end
        if ESP.radarConn then ESP.radarConn:Disconnect() ESP.radarConn = nil end
        if ESP.worldScanConn then ESP.worldScanConn:Disconnect() ESP.worldScanConn = nil end
        if ESP.worldRenderConn then ESP.worldRenderConn:Disconnect() ESP.worldRenderConn = nil end
        if ESP.codeRenderConn then ESP.codeRenderConn:Disconnect() ESP.codeRenderConn = nil end
        if ESP.exScanTask then pcall(function() task.cancel(ESP.exScanTask) end) ESP.exScanTask = nil end
        if ESP.noclipConn then ESP.noclipConn:Disconnect() ESP.noclipConn = nil end
        if ESP.noclipCharConn then ESP.noclipCharConn:Disconnect() ESP.noclipCharConn = nil end
    end)


    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then
            for _, part in ipairs(p.Character:GetDescendants()) do
                if part:IsA("BasePart") and isHitboxPart(part) then
                    local o = ESP.hbOriginals[part]
                    if o then pcall(function() part.Size = o end) end
                    pcall(function() part.Transparency = 1 end)
                end
            end
        end
    end
    ESP.hbOriginals = {}


    pcall(function()
        ESP.noclipEnabled = false
        local ch = lp.Character
        if ch and ESP.noclipOriginals then
            for _, part in ipairs(ch:GetDescendants()) do
                if part:IsA("BasePart") then
                    local o = ESP.noclipOriginals[part]
                    if o ~= nil then pcall(function() part.CanCollide = o end) end
                end
            end
        end
        ESP.noclipOriginals = nil
    end)

    pcall(function()
        local ex = ESP.ex
        if ex then

            if ex.codePool then
                for _, e in ipairs(ex.codePool) do
                    if e.main then pcall(function() e.main:Remove() end) end
                    if e.sub then pcall(function() e.sub:Remove() end) end
                end
                ex.codePool = {}
            end

            if ex.powerPool then
                for _, e in pairs(ex.powerPool) do
                    if e.label then pcall(function() e.label:Destroy() end) end
                    if e.sub then pcall(function() e.sub:Destroy() end) end
                end
                ex.powerPool = {}
            end
            if ex.liftPool then
                for _, e in pairs(ex.liftPool) do
                    if e.label then pcall(function() e.label:Destroy() end) end
                    if e.sub then pcall(function() e.sub:Destroy() end) end
                end
                ex.liftPool = {}
            end

            if ex.gui then pcall(function() ex.gui:Destroy() end) ex.gui = nil end
            ex.cache = { codes = {}, powers = {}, lifts = {} }
        end
    end)


    pcall(function()
        if ESP.world and ESP.world.destroy then ESP.world.destroy() end
    end)


    if sg then pcall(function() sg:Destroy() end) end
    if ESP.radarGui then pcall(function() ESP.radarGui:Destroy() end) end


    if ESP.ballConns then
        for _, c in ipairs(ESP.ballConns) do pcall(function() c:Disconnect() end) end
        ESP.ballConns = nil
    end
    if ESP.radarDragConns then
        for _, c in ipairs(ESP.radarDragConns) do pcall(function() c:Disconnect() end) end
        ESP.radarDragConns = nil
    end


    pcall(function()
        for _, parent in ipairs({game:GetService("CoreGui"), lp:FindFirstChild("PlayerGui")}) do
            if parent then
                for _, n in ipairs({"ESPPanel", "ESPRadar", "ExtractLabels", "ESPBall", "ESPNoclipBall"}) do
                    local o = parent:FindFirstChild(n)
                    if o then pcall(function() o:Destroy() end) end
                end
            end
        end
    end)

    if shared["ESPInstance"] == ESP then shared["ESPInstance"] = nil end
    if getgenv().ESPActive == ESP then getgenv().ESPActive = nil end
    print("[ESP] 已还原并关闭")
end

closeBtn.MouseButton1Click:Connect(function()
    confirmStage = confirmStage + 1
    if confirmStage == 1 then
        closeBtn.Text = "再点一次确认"
        closeBtn.BackgroundColor3 = Color3.fromRGB(150, 50, 60)
        if confirmTask then pcall(function() task.cancel(confirmTask) end) end
        confirmTask = task.delay(3, function()
            confirmStage = 0
            if closeBtn and closeBtn.Parent then
                closeBtn.Text = "还原并关闭"
                closeBtn.BackgroundColor3 = Color3.fromRGB(90, 35, 45)
            end
        end)
    else
        if confirmTask then pcall(function() task.cancel(confirmTask) end) end
        ESP.destroy()
    end
end)


task.spawn(function()
    while sg.Parent do
        local n = 0
        for _ in pairs(ESP.drawings) do n = n + 1 end
        espCountLbl.Text = "追踪 " .. n .. " 人"


        if n > 0 then
            dot.Visible = true
            dot.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
        else
            dot.Visible = false
        end

        local hn = 0
        local nearby = 0
        local myHrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
        local myPos = myHrp and myHrp.Position
        for _, p in ipairs(Players:GetPlayers()) do
            if (p ~= lp or ESP.hbIncludeSelf) and p.Character then
                local hrp = p.Character:FindFirstChild("HumanoidRootPart")
                if myPos and hrp and (hrp.Position - myPos).Magnitude <= 100 then
                    nearby = nearby + 1
                end
                for _, part in ipairs(p.Character:GetDescendants()) do
                    if part:IsA("BasePart") and isHitboxPart(part) then hn = hn + 1 end
                end
            end
        end
        hbCountLbl.Text = string.format("附近%d人 / %d个hitbox", nearby, hn)


        local okEx = pcall(function()
            local c = ESP.ex.cache
            if not c then return end

            local cc, cp, cl = c.codes or {}, c.powers or {}, c.lifts or {}

            if #cc > 0 then
                exCodeLbl.Text = string.format("CODE: %s  (%d)", cc[1].txt, #cc)
            else
                exCodeLbl.Text = "CODE: none in range"
            end

            if #cp > 0 then
                local names = {}
                for i = 1, math.min(#cp, 3) do
                    table.insert(names, string.format("%s(%.0fm)", cp[i].cname, cp[i].dist))
                end
                exPowerLbl.Text = table.concat(names, "  ")
                exPowerLbl.TextColor3 = cp[1].color
            else
                exPowerLbl.Text = "GATE: none in range"
            end

            if #cl > 0 then
                exLiftLbl.Text = string.format("ELEVATOR: %.0fm  (%d)", cl[1].dist, #cl)
            else
                exLiftLbl.Text = "ELEVATOR: none in range"
            end
        end)

        if ncBtn then
            ncBtn.Text = (ESP.noclipEnabled and "✓ " or "○ ") .. "穿墙"
            ncBtn.BackgroundColor3 = ESP.noclipEnabled and Color3.fromRGB(30, 110, 75) or Color3.fromRGB(46, 40, 44)
            ncHintLbl.Text = ESP.noclipEnabled and "穿墙：开" or "穿墙：关"
        end


        if ESP.hbEnabled then
            hbToggle.Text = string.format("■ 放大中 %.1fx", ESP.hbScale)
            hbToggle.BackgroundColor3 = Color3.fromRGB(150, 50, 55)
        else
            hbToggle.Text = string.format("▶ 已关闭 %.1fx", ESP.hbScale)
            hbToggle.BackgroundColor3 = Color3.fromRGB(55, 90, 70)
        end

        task.wait(0.5)
    end
end)

if ESP.noclipEnabled then
    task.spawn(function()
        task.wait(0.5)
        if ESP.noclipEnabled then ESP.setNoclip(true) end
    end)
end
local NC_BALL_SIZE = 46
local ncBallGui, ncBall

local function ncBallRedraw()
    if not ncBall then return end
    if ESP.noclipEnabled then
        ncBall.BackgroundColor3 = Color3.fromRGB(26, 120, 70)
        ncBall.TextColor3 = Color3.fromRGB(180, 255, 205)
        ncBall.BackgroundTransparency = 0.05
    else
        ncBall.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
        ncBall.TextColor3 = Color3.fromRGB(150, 160, 175)
        ncBall.BackgroundTransparency = 0.1
    end
end

local function ncBallMakeGui()
    local ok, g = pcall(function()
        local s = Instance.new("ScreenGui")
        s.Name = "ESPNoclipBall"
        s.ResetOnSpawn = false
        s.DisplayOrder = 1000
        s.IgnoreGuiInset = true
        local okp = pcall(function() s.Parent = CoreGui end)
        if not okp or not s.Parent then
            s.Parent = lp:FindFirstChild("PlayerGui") or lp:WaitForChild("PlayerGui")
        end
        return s
    end)
    if ok then return g end
    return nil
end

ncBallGui = ncBallMakeGui()
if ncBallGui then
    local vs = workspace.CurrentCamera.ViewportSize
    local bx = ESP.noclipBallX or 20
    local by = ESP.noclipBallY or math.max(0, vs.Y - NC_BALL_SIZE - 120)

    ncBall = Instance.new("TextButton")
    ncBall.Name = "NoclipBall"
    ncBall.Size = UDim2.new(0, NC_BALL_SIZE, 0, NC_BALL_SIZE)
    ncBall.Position = UDim2.new(0, bx, 0, by)
    ncBall.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
    ncBall.BackgroundTransparency = 0.1
    ncBall.BorderSizePixel = 0
    ncBall.Text = "穿"
    ncBall.Font = Enum.Font.GothamBold
    ncBall.TextSize = 20
    ncBall.TextColor3 = Color3.fromRGB(150, 160, 175)
    ncBall.AutoButtonColor = false
    ncBall.Active = true
    ncBall.Parent = ncBallGui

    local ncCorner = Instance.new("UICorner")
    ncCorner.CornerRadius = UDim.new(1, 0)
    ncCorner.Parent = ncBall

    local ncStroke = Instance.new("UIStroke")
    ncStroke.Color = Color3.fromRGB(80, 150, 220)
    ncStroke.Thickness = 1.2
    ncStroke.Transparency = 0.45
    ncStroke.Parent = ncBall


    local ncDrag = false
    local ncStart, ncOrigin
    local ncTouchId = nil
    local NC_DRAG_THRESHOLD = 8

    ncBall.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1 then
            if ncDrag then return end
            ncDrag = true
            ncTouchId = input
            ncStart = Vector2.new(input.Position.X, input.Position.Y)
            ncOrigin = ncBall.Position
        end
    end)

    if UIS then
        UIS.InputChanged:Connect(function(i)
            if not ncDrag or not ncStart or not ncOrigin then return end

            if ncTouchId ~= nil and i ~= ncTouchId then return end
            if i.UserInputType == Enum.UserInputType.Touch
                or i.UserInputType == Enum.UserInputType.MouseMovement then
                local now = Vector2.new(i.Position.X, i.Position.Y)
                local d = now - ncStart
                local vsc = workspace.CurrentCamera.ViewportSize
                local nx = math.clamp(ncOrigin.X.Offset + d.X, 0, math.max(0, vsc.X - NC_BALL_SIZE))
                local ny = math.clamp(ncOrigin.Y.Offset + d.Y, 0, math.max(0, vsc.Y - NC_BALL_SIZE))
                ncBall.Position = UDim2.new(0, nx, 0, ny)
            end
        end)

        UIS.InputEnded:Connect(function(i)
            if not ncDrag then return end

            if ncTouchId ~= nil and i ~= ncTouchId then return end
            if i.UserInputType == Enum.UserInputType.Touch
                or i.UserInputType == Enum.UserInputType.MouseButton1 then
                ncDrag = false
                ncTouchId = nil
                local now = Vector2.new(i.Position.X, i.Position.Y)
                local moved = (now - (ncStart or now)).Magnitude

                ESP.noclipBallX = ncBall.Position.X.Offset
                ESP.noclipBallY = ncBall.Position.Y.Offset
                if moved < NC_DRAG_THRESHOLD then

                    ESP.setNoclip(not ESP.noclipEnabled)
                    ncBallRedraw()
                end
                ncStart, ncOrigin = nil, nil
            end
        end)
    end

    ncBallRedraw()
end


ESP.noclipBallRedraw = ncBallRedraw


local _oldNoclipDestroy = ESP.destroy
if type(_oldNoclipDestroy) == "function" then

end

switchPage(ESP.currentPage or "visual")

print("═══════════════════════════════")
print("[ESP] 已启动 · 悬浮球模式")
print("[ESP] 点球展开面板 · 标题栏可拖动")
print("═══════════════════════════════")
]==]

-- 旧切换器界面清理
for _, parent in ipairs({CoreGui, lp:FindFirstChild("PlayerGui")}) do
    if parent then
        local old = parent:FindFirstChild("ScriptSwitcherGui")
        if old then pcall(function() old:Destroy() end) end
    end
end

local currentMode = nil

local function cleanupWanted()
    local ok = pcall(function()
        local esp = shared["ESPInstance"] or getgenv().ESPActive
        if type(esp) == "table" then
            esp.enabled = false
            for k, v in pairs(esp) do
                if type(k) == "string" and type(v) == "userdata" or (type(v) == "table" and v.Disconnect) then
                    pcall(function()
                        if type(v.Disconnect) == "function" then v:Disconnect() end
                    end)
                elseif type(k) == "string" and (k:find("Conn") or k:find("conn")) and type(v) == "table" then
                    for _, item in ipairs(v) do
                        pcall(function() if item.Disconnect then item:Disconnect() end end)
                    end
                end
            end
            if type(esp.hbOriginals) == "table" then
                for part, orig in pairs(esp.hbOriginals) do
                    pcall(function() if part and part.Parent then part.Size = orig end end)
                end
            end
            if type(esp.world) == "table" and type(esp.world.drawings) == "table" then
                for _, d in pairs(esp.world.drawings) do
                    for _, key in ipairs({"box", "outline", "name", "dist"}) do
                        pcall(function() if d[key] then d[key]:Remove() end end)
                    end
                end
            end
            if type(esp.drawings) == "table" then
                for _, d in pairs(esp.drawings) do
                    for _, key in ipairs({"box", "outline", "name", "dist", "healthBg", "healthBar"}) do
                        pcall(function() if d[key] then d[key]:Remove() end end)
                    end
                end
            end
        end
    end)
    local guiNames = {"ESPPanel", "ESPRadar", "ESPBall", "ESPExpanded", "ExtractLabels", "ESPNoclipBall", "ESPCarBall"}
    for _, parent in ipairs({CoreGui, lp:FindFirstChild("PlayerGui")}) do
        if parent then
            for _, name in ipairs(guiNames) do
                local g = parent:FindFirstChild(name)
                if g then pcall(function() g:Destroy() end) end
            end
        end
    end
    shared["ESPInstance"] = nil
    getgenv().ESPActive = nil
    return ok
end

local function cleanupHitm()
    shared["HITM_UIGen"] = (shared["HITM_UIGen"] or 0) + 1
    pcall(function()
        local inst = shared["HITMInstance"] or getgenv().HITMActive
        if type(inst) == "table" and type(inst.cleanup) == "function" then
            inst.cleanup()
        end
    end)
    for _, parent in ipairs({CoreGui, lp:FindFirstChild("PlayerGui")}) do
        if parent then
            local g = parent:FindFirstChild("HITMPanelGui")
            if g then pcall(function() g:Destroy() end) end
        end
    end
    shared["HITMInstance"] = nil
    getgenv().HITMActive = nil
end

local function stopCurrent()
    cleanupHitm()
    cleanupWanted()
    currentMode = nil
end

local sg = Instance.new("ScreenGui")
sg.Name = "ScriptSwitcherGui"
sg.ResetOnSpawn = false
sg.DisplayOrder = 2000
sg.IgnoreGuiInset = true
if not pcall(function() sg.Parent = CoreGui end) or not sg.Parent then
    sg.Parent = lp:FindFirstChild("PlayerGui") or lp:WaitForChild("PlayerGui")
end

local BALL_SIZE = 44
local ball = Instance.new("TextButton")
ball.Size = UDim2.new(0, BALL_SIZE, 0, BALL_SIZE)
ball.Position = UDim2.fromOffset(16, 120)
ball.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
ball.Text = "选"
ball.Font = Enum.Font.GothamBold
ball.TextSize = 18
ball.TextColor3 = Color3.fromRGB(255, 215, 80)
ball.AutoButtonColor = false
ball.ZIndex = 10
ball.Parent = sg
local bc = Instance.new("UICorner")
bc.CornerRadius = UDim.new(1, 0)
bc.Parent = ball
local bs = Instance.new("UIStroke")
bs.Color = Color3.fromRGB(255, 215, 80)
bs.Thickness = 2
bs.Parent = ball

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 220, 0, 196)
panel.Position = UDim2.new(0, 70, 0, 100)
panel.BackgroundColor3 = Color3.fromRGB(18, 18, 26)
panel.BorderSizePixel = 0
panel.Visible = false
panel.Active = true
panel.ZIndex = 10
panel.Parent = sg
local pc = Instance.new("UICorner")
pc.CornerRadius = UDim.new(0, 12)
pc.Parent = panel
local ps = Instance.new("UIStroke")
ps.Color = Color3.fromRGB(255, 215, 80)
ps.Thickness = 1.5
ps.Transparency = 0.35
ps.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -40, 0, 28)
title.Position = UDim2.new(0, 10, 0, 2)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextColor3 = Color3.fromRGB(255, 215, 80)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "选择要运行的脚本"
title.ZIndex = 11
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 24, 0, 20)
closeBtn.Position = UDim2.new(1, -30, 0, 6)
closeBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 58)
closeBtn.Text = "×"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 13
closeBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
closeBtn.ZIndex = 11
closeBtn.Parent = panel
local cbc = Instance.new("UICorner")
cbc.CornerRadius = UDim.new(0, 5)
cbc.Parent = closeBtn

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, -20, 0, 20)
statusLbl.Position = UDim2.new(0, 10, 0, 28)
statusLbl.BackgroundTransparency = 1
statusLbl.Font = Enum.Font.GothamMedium
statusLbl.TextSize = 11
statusLbl.TextColor3 = Color3.fromRGB(170, 190, 210)
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Text = "当前: 未运行"
statusLbl.ZIndex = 11
statusLbl.Parent = panel

local function mkBtn(text, y, color, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -20, 0, 30)
    b.Position = UDim2.new(0, 10, 0, y)
    b.BackgroundColor3 = color
    b.BorderSizePixel = 0
    b.Font = Enum.Font.GothamBold
    b.TextSize = 12
    b.TextColor3 = Color3.fromRGB(240, 240, 245)
    b.Text = text
    b.AutoButtonColor = false
    b.ZIndex = 11
    b.Parent = panel
    local cc = Instance.new("UICorner")
    cc.CornerRadius = UDim.new(0, 6)
    cc.Parent = b
    b.MouseButton1Click:Connect(cb)
    return b
end

local function runScript(mode)
    stopCurrent()
    statusLbl.Text = "正在加载..."
    task.defer(function()
        local src = (mode == "hitm") and SRC_HITM or SRC_WANTED
        local fn, compileErr = loadstring(src)
        if not fn then
            statusLbl.Text = "语法错误: " .. tostring(compileErr):sub(1, 40)
            return
        end
        local ok, err = pcall(fn)
        if ok then
            currentMode = mode
            statusLbl.Text = "当前: " .. (mode == "hitm" and "杀手 HITM 脚本" or "白落通缉脚本")
            -- 启动后直接销毁切换器界面与悬浮球；想换脚本时重新执行本选择器文件即可
            pcall(function() sg:Destroy() end)
        else
            statusLbl.Text = "运行报错，看控制台"
            warn("[切换器] " .. tostring(err))
        end
    end)
end

local btnHitm = mkBtn("运行：杀手 HITM 脚本", 54, Color3.fromRGB(30, 110, 75), function() runScript("hitm") end)
local btnWant = mkBtn("运行：白落通缉脚本", 90, Color3.fromRGB(120, 75, 30), function() runScript("wanted") end)
local btnStop = mkBtn("停止并清理当前脚本", 128, Color3.fromRGB(95, 35, 45), function()
    stopCurrent()
    statusLbl.Text = "当前: 已停止并清理"
end)

closeBtn.MouseButton1Click:Connect(function() panel.Visible = false end)

-- 拖动悬浮球与面板
local function attachDrag(handle, target, onTap)
    local dragging, moved, multi = false, false, false
    local activeInput, startPos, startInput = nil, nil, nil
    handle.InputBegan:Connect(function(i)
        if i.UserInputType ~= Enum.UserInputType.Touch and i.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        if not dragging then
            dragging, moved, multi = true, false, false
            activeInput = i
            startPos = target.Position
            startInput = Vector2.new(i.Position.X, i.Position.Y)
        else
            multi = true
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if not dragging or not activeInput then return end
        if i ~= activeInput and not (activeInput.UserInputType == Enum.UserInputType.MouseButton1 and i.UserInputType == Enum.UserInputType.MouseMovement) then return end
        local d = Vector2.new(i.Position.X, i.Position.Y) - startInput
        if d.Magnitude > 8 then moved = true end
        if moved then
            target.Position = UDim2.fromOffset(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if not dragging or not activeInput then return end
        if i ~= activeInput and not (activeInput.UserInputType == Enum.UserInputType.MouseButton1 and i.UserInputType == Enum.UserInputType.MouseButton1) then return end
        local tap = (not moved) and (not multi)
        dragging, activeInput = false, nil
        if tap and onTap then onTap() end
    end)
end
attachDrag(ball, ball, function()
    if panel.Visible then
        panel.Visible = false
    else
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
        local px = ball.Position.X.Offset + BALL_SIZE + 10
        local py = ball.Position.Y.Offset
        if px + 220 > vp.X then px = ball.Position.X.Offset - 230 end
        panel.Position = UDim2.fromOffset(math.max(6, px), math.clamp(py, 6, math.max(6, vp.Y - 200)))
        panel.Visible = true
    end
end)
attachDrag(title, panel, nil)

-- RightShift 或菜单键切换呼出切换器
UIS.InputBegan:Connect(function(i, gp)
    if not gp and (i.KeyCode == Enum.KeyCode.RightShift or i.KeyCode == Enum.KeyCode.LeftShift) then
        if i.KeyCode == Enum.KeyCode.RightShift then sg.Enabled = not sg.Enabled end
    end
end)

print("[切换器] 已加载，点击左上角「选」按钮选择脚本；启动后自动隐藏，按右Shift可重新呼出")
