--[[
    Bridger: WESTERN - Steel Ball Trajectory Predictor
    Platform: Matcha LuaVM (External, no Instance.new)
    Author: Fox (for Jack)
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- ==========================================
-- CONFIG
-- ==========================================
local Config = {
    Enabled = true,
    CurveMode = "Right",
    SimulationSteps = 80,
    TimeStep = 1 / 60,
    Gravity = Vector3.new(0, -196.2, 0),
    BallSpeed = 150,
    MagnusCoeff = 0.0025,
    MaxDistance = 1000,
    AutoFetchBall = false,
    BallName = "SteelBall"
}

local Colors = {
    RightCurve = Color3.fromRGB(0, 200, 255),
    LeftCurve = Color3.fromRGB(50, 255, 100),
    Background = Color3.fromRGB(15, 15, 15),
    Outline = Color3.fromRGB(50, 50, 50),
    Text = Color3.fromRGB(255, 255, 255),
    TextDim = Color3.fromRGB(150, 150, 150)
}

-- ==========================================
-- DRAWING CHECK
-- ==========================================
if not pcall(function() return Drawing.new("Square") end) then
    return warn("[Fox] Drawing API not available.")
end

-- Trajectory pool
local TrajectoryLines = {}
for i = 1, Config.SimulationSteps do
    local line = Drawing.new("Line")
    line.Visible = false
    line.Thickness = 2
    line.Transparency = 0.8
    table.insert(TrajectoryLines, line)
end

-- ==========================================
-- UI BUILD (Drawing only, no Instance.new)
-- ==========================================
local UI = {
    Objects = {},
    Dragging = false,
    DragStart = Vector2.new(0, 0),
    WindowPos = Vector2.new(100, 100),
    WindowSize = Vector2.new(220, 260)
}

local function CreateUIObject(class, props)
    local obj = Drawing.new(class)
    for k, v in pairs(props) do obj[k] = v end
    table.insert(UI.Objects, obj)
    return obj
end

local UI_Bg = CreateUIObject("Square", {
    Size = UI.WindowSize, Position = UI.WindowPos,
    Color = Colors.Background, Filled = true, Visible = true, ZIndex = 1
})
local UI_Outline = CreateUIObject("Square", {
    Size = UI.WindowSize, Position = UI.WindowPos,
    Color = Colors.Outline, Filled = false, Thickness = 1, Visible = true, ZIndex = 2
})
local UI_Title = CreateUIObject("Text", {
    Text = "STEEL BALL PREDICTOR", Position = UI.WindowPos + Vector2.new(10, 8),
    Size = 14, Color = Colors.Text, Visible = true, ZIndex = 3
})

local UI_ToggleEnable = CreateUIObject("Square", {
    Size = Vector2.new(14, 14), Position = UI.WindowPos + Vector2.new(10, 35),
    Color = Colors.RightCurve, Filled = true, Visible = true, ZIndex = 3
})
local UI_TextEnable = CreateUIObject("Text", {
    Text = "Enabled", Position = UI.WindowPos + Vector2.new(30, 33),
    Size = 14, Color = Colors.Text, Visible = true, ZIndex = 3
})

local UI_ToggleCurve = CreateUIObject("Square", {
    Size = Vector2.new(14, 14), Position = UI.WindowPos + Vector2.new(10, 60),
    Color = Colors.RightCurve, Filled = true, Visible = true, ZIndex = 3
})
local UI_TextCurve = CreateUIObject("Text", {
    Text = "Right Curve", Position = UI.WindowPos + Vector2.new(30, 58),
    Size = 14, Color = Colors.Text, Visible = true, ZIndex = 3
})

local UI_ToggleAuto = CreateUIObject("Square", {
    Size = Vector2.new(14, 14), Position = UI.WindowPos + Vector2.new(10, 85),
    Color = Colors.Outline, Filled = true, Visible = true, ZIndex = 3
})
local UI_TextAuto = CreateUIObject("Text", {
    Text = "Auto-Fetch Ball", Position = UI.WindowPos + Vector2.new(30, 83),
    Size = 14, Color = Colors.Text, Visible = true, ZIndex = 3
})

local UI_TextMag = CreateUIObject("Text", {
    Text = "Curve: 0.0025", Position = UI.WindowPos + Vector2.new(10, 115),
    Size = 13, Color = Colors.TextDim, Visible = true, ZIndex = 3
})
local UI_TextSpeed = CreateUIObject("Text", {
    Text = "Speed: 150", Position = UI.WindowPos + Vector2.new(10, 155),
    Size = 13, Color = Colors.TextDim, Visible = true, ZIndex = 3
})

local function UpdateUIPositions()
    UI_Bg.Position = UI.WindowPos
    UI_Outline.Position = UI.WindowPos
    UI_Title.Position = UI.WindowPos + Vector2.new(10, 8)
    UI_ToggleEnable.Position = UI.WindowPos + Vector2.new(10, 35)
    UI_TextEnable.Position = UI.WindowPos + Vector2.new(30, 33)
    UI_ToggleCurve.Position = UI.WindowPos + Vector2.new(10, 60)
    UI_TextCurve.Position = UI.WindowPos + Vector2.new(30, 58)
    UI_ToggleAuto.Position = UI.WindowPos + Vector2.new(10, 85)
    UI_TextAuto.Position = UI.WindowPos + Vector2.new(30, 83)
    UI_TextMag.Position = UI.WindowPos + Vector2.new(10, 115)
    UI_TextSpeed.Position = UI.WindowPos + Vector2.new(10, 155)
end

-- ==========================================
-- INPUT (pcall wrapped for Matcha)
-- ==========================================
local function IsInside(pos, objPos, objSize)
    return pos.X >= objPos.X and pos.X <= objPos.X + objSize.X and
           pos.Y >= objPos.Y and pos.Y <= objPos.Y + objSize.Y
end

local inputOk = pcall(function()
    UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        local mp = UserInputService:GetMouseLocation()

        if IsInside(mp, UI.WindowPos, Vector2.new(UI.WindowSize.X, 25)) then
            UI.Dragging = true
            UI.DragStart = mp - UI.WindowPos
        elseif IsInside(mp, UI_ToggleEnable.Position, Vector2.new(100, 15)) then
            Config.Enabled = not Config.Enabled
            UI_ToggleEnable.Color = Config.Enabled and Colors.RightCurve or Colors.Outline
        elseif IsInside(mp, UI_ToggleCurve.Position, Vector2.new(100, 15)) then
            Config.CurveMode = (Config.CurveMode == "Right") and "Left" or "Right"
            UI_TextCurve.Text = Config.CurveMode .. " Curve"
            local nc = (Config.CurveMode == "Left") and Colors.LeftCurve or Colors.RightCurve
            UI_ToggleCurve.Color = nc
            for _, l in ipairs(TrajectoryLines) do l.Color = nc end
        elseif IsInside(mp, UI_ToggleAuto.Position, Vector2.new(120, 15)) then
            Config.AutoFetchBall = not Config.AutoFetchBall
            UI_ToggleAuto.Color = Config.AutoFetchBall and Colors.LeftCurve or Colors.Outline
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            UI.Dragging = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement and UI.Dragging then
            UI.WindowPos = UserInputService:GetMouseLocation() - UI.DragStart
            UpdateUIPositions()
        end
    end)
end)

if not inputOk then
    warn("[Fox] Input events unavailable in this Matcha build. UI will be static.")
end

-- ==========================================
-- PHYSICS
-- ==========================================
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.FilterDescendantsInstances = {LocalPlayer.Character}

local function Simulate(origin, vel, spin)
    local pts = {origin}
    local pos, v = origin, vel
    for _ = 1, Config.SimulationSteps do
        local mf = v:Cross(spin) * Config.MagnusCoeff
        local acc = Config.Gravity + mf
        v = v + acc * Config.TimeStep
        local nxt = pos + v * Config.TimeStep
        local hit = Workspace:Raycast(pos, nxt - pos, rayParams)
        if hit then table.insert(pts, hit.Position) break end
        table.insert(pts, nxt)
        pos = nxt
        if (origin - pos).Magnitude > Config.MaxDistance then break end
    end
    return pts
end

local function Render(pts)
    if #pts < 2 then
        for _, l in ipairs(TrajectoryLines) do l.Visible = false end
        return
    end
    local drawn = 0
    for i = 1, #pts - 1 do
        local a = Camera:WorldToViewportPoint(pts[i])
        local b = Camera:WorldToViewportPoint(pts[i + 1])
        if a.Z > 0 and b.Z > 0 then
            drawn = drawn + 1
            local line = TrajectoryLines[drawn]
            if line then
                line.From = Vector2.new(a.X, a.Y)
                line.To = Vector2.new(b.X, b.Y)
                line.Visible = true
            end
        end
    end
    for i = drawn + 1, #TrajectoryLines do
        TrajectoryLines[i].Visible = false
    end
end

-- ==========================================
-- MAIN LOOP
-- ==========================================
RunService.RenderStepped:Connect(function()
    UI_TextMag.Text = string.format("Curve: %.4f", Config.MagnusCoeff)
    UI_TextSpeed.Text = string.format("Speed: %d", Config.BallSpeed)

    if not Config.Enabled then
        for _, l in ipairs(TrajectoryLines) do l.Visible = false end
        return
    end

    local origin, vel, spin

    if Config.AutoFetchBall then
        -- Fuzzy search: look for BasePart with "Ball" or "Steel" in name
        local ball = nil
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("BasePart") and (obj.Name:lower():find("steel") or obj.Name:lower():find("ball")) then
                ball = obj
                break
            end
        end
        if ball then
            origin = ball.Position
            vel = ball.AssemblyLinearVelocity
            spin = ball.AssemblyAngularVelocity * 10
            if vel.Magnitude < 1 then
                for _, l in ipairs(TrajectoryLines) do l.Visible = false end
                return
            end
        end
    end

    if not origin then
        -- Manual aim mode: from camera forward
        origin = Camera.CFrame.Position + Camera.CFrame.LookVector * 2
        vel = Camera.CFrame.LookVector * Config.BallSpeed
        spin = Camera.CFrame.RightVector * (Config.CurveMode == "Right" and 100 or -100)
    end

    Render(Simulate(origin, vel, spin))
end)
