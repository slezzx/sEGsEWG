--[[
    Bridger: WESTERN - Steel Ball Trajectory Predictor
    UI: Real Roblox Instances (Rounded, Animated, Premium Look)
    Platform: Matcha (uses gethui for CoreGui injection)
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
local TweenService = game:GetService("TweenService")

-- ==========================================
-- CONFIG
-- ==========================================
local Config = {
    Enabled = true,
    CurveMode = "Right",
    SimulationSteps = 100,
    TimeStep = 1 / 60,
    Gravity = Vector3.new(0, -196.2, 0),
    BallSpeed = 150,
    MagnusCoeff = 0.0035,
    AutoFetchBall = false,
    
    -- Theme
    Accent = Color3.fromRGB(0, 200, 255),
    AccentLeft = Color3.fromRGB(50, 255, 100),
    BgDark = Color3.fromRGB(15, 15, 18),
    BgLight = Color3.fromRGB(24, 24, 28),
    Text = Color3.fromRGB(255, 255, 255),
    TextDim = Color3.fromRGB(160, 160, 170)
}

-- ==========================================
-- DRAWING TRAJECTORY POOL
-- ==========================================
if not pcall(function() return Drawing.new("Line") end) then return warn("No Drawing API") end

local TrajectoryLines = {}
for i = 1, Config.SimulationSteps do
    local line = Drawing.new("Line")
    line.Visible = false
    line.Thickness = 2
    line.Transparency = 0.8
    line.Color = Config.Accent
    table.insert(TrajectoryLines, line)
end

-- ==========================================
-- GUI INSTANCE BUILDER
-- ==========================================
local function GetParent()
    local ok, hui = pcall(gethui)
    if ok and hui then return hui end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then return cg end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SteelBallUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = GetParent()

-- Main Window
local MainFrame = Instance.new("Frame")
MainFrame.Name = "Main"
MainFrame.Size = UDim2.new(0, 280, 0, 380)
MainFrame.Position = UDim2.new(0.5, -140, 0.5, -190)
MainFrame.BackgroundColor3 = Config.BgDark
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 8)
UICorner.Parent = MainFrame

local UIStroke = Instance.new("UIStroke")
UIStroke.Color = Color3.fromRGB(50, 50, 60)
UIStroke.Thickness = 1
UIStroke.Parent = MainFrame

-- Header
local Header = Instance.new("Frame")
Header.Name = "Header"
Header.Size = UDim2.new(1, 0, 0, 40)
Header.BackgroundColor3 = Config.BgLight
Header.BorderSizePixel = 0
Header.Parent = MainFrame

local HeaderCorner = Instance.new("UICorner")
HeaderCorner.CornerRadius = UDim.new(0, 8)
HeaderCorner.Parent = Header

-- Fix bottom corners of header to be flat
local HeaderFix = Instance.new("Frame")
HeaderFix.Size = UDim2.new(1, 0, 0, 10)
HeaderFix.Position = UDim2.new(0, 0, 1, -10)
HeaderFix.BackgroundColor3 = Config.BgLight
HeaderFix.BorderSizePixel = 0
HeaderFix.Parent = Header

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -20, 1, 0)
Title.Position = UDim2.new(0, 15, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "STEEL BALL PREDICTOR"
Title.TextColor3 = Config.Text
Title.Font = Enum.Font.GothamBold
Title.TextSize = 13
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

-- Close Button
local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 20, 0, 20)
CloseBtn.Position = UDim2.new(1, -30, 0, 10)
CloseBtn.BackgroundTransparency = 1
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Color3.fromRGB(255, 80, 80)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 14
CloseBtn.Parent = Header
CloseBtn.MouseButton1Click:Connect(function() ScreenGui:Destroy() end)

-- Container for content
local Content = Instance.new("Frame")
Content.Size = UDim2.new(1, -20, 1, -50)
Content.Position = UDim2.new(0, 10, 0, 50)
Content.BackgroundTransparency = 1
Content.Parent = MainFrame

local Layout = Instance.new("UIListLayout")
Layout.Padding = UDim.new(0, 10)
Layout.SortOrder = Enum.SortOrder.LayoutOrder
Layout.Parent = Content

-- Helper: Toggle Builder
local function CreateToggle(name, defaultOn)
    local Holder = Instance.new("Frame")
    Holder.Size = UDim2.new(1, 0, 0, 30)
    Holder.BackgroundTransparency = 1
    Holder.LayoutOrder = #Content:GetChildren()
    
    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.new(0.7, 0, 1, 0)
    Label.BackgroundTransparency = 1
    Label.Text = name
    Label.TextColor3 = Config.Text
    Label.Font = Enum.Font.GothamMedium
    Label.TextSize = 13
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Holder
    
    local Btn = Instance.new("TextButton")
    Btn.Size = UDim2.new(0, 36, 0, 18)
    Btn.Position = UDim2.new(1, -36, 0.5, -9)
    Btn.BackgroundColor3 = defaultOn and Config.Accent or Color3.fromRGB(60, 60, 70)
    Btn.Text = ""
    Btn.AutoButtonColor = false
    Btn.Parent = Holder
    
    local BtnCorner = Instance.new("UICorner")
    BtnCorner.CornerRadius = UDim.new(1, 0)
    BtnCorner.Parent = Btn
    
    local Knob = Instance.new("Frame")
    Knob.Size = UDim2.new(0, 14, 0, 14)
    Knob.Position = defaultOn and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
    Knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    Knob.Parent = Btn
    
    local KnobCorner = Instance.new("UICorner")
    KnobCorner.CornerRadius = UDim.new(1, 0)
    KnobCorner.Parent = Knob
    
    Holder.Parent = Content
    
    return Btn, Knob, Label
end

-- Helper: Slider Builder
local function CreateSlider(name, min, max, default, layoutOrder)
    local Holder = Instance.new("Frame")
    Holder.Size = UDim2.new(1, 0, 0, 40)
    Holder.BackgroundTransparency = 1
    Holder.LayoutOrder = layoutOrder
    
    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.new(1, 0, 0, 20)
    Label.BackgroundTransparency = 1
    Label.Text = name .. ": " .. tostring(default)
    Label.TextColor3 = Config.TextDim
    Label.Font = Enum.Font.GothamMedium
    Label.TextSize = 12
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Holder
    
    local Track = Instance.new("Frame")
    Track.Size = UDim2.new(1, 0, 0, 6)
    Track.Position = UDim2.new(0, 0, 0, 25)
    Track.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    Track.Parent = Holder
    
    local TrackCorner = Instance.new("UICorner")
    TrackCorner.CornerRadius = UDim.new(1, 0)
    TrackCorner.Parent = Track
    
    local Fill = Instance.new("Frame")
    Fill.Size = UDim2.new((default - min) / (max - min), 0, 1, 0)
    Fill.BackgroundColor3 = Config.Accent
    Fill.Parent = Track
    
    local FillCorner = Instance.new("UICorner")
    FillCorner.CornerRadius = UDim.new(1, 0)
    FillCorner.Parent = Fill
    
    local DragBtn = Instance.new("TextButton")
    DragBtn.Size = UDim2.new(1, 0, 1, 0)
    DragBtn.BackgroundTransparency = 1
    DragBtn.Text = ""
    DragBtn.Parent = Track
    
    Holder.Parent = Content
    
    return DragBtn, Fill, Label, Track, min, max
end

-- Build Elements
local ToggleEnabled_Btn, ToggleEnabled_Knob, _ = CreateToggle("Enabled", Config.Enabled)
local ToggleCurve_Btn, ToggleCurve_Knob, ToggleCurve_Label = CreateToggle("Right Curve", true)
local ToggleAuto_Btn, ToggleAuto_Knob, _ = CreateToggle("Auto-Fetch Ball", false)

local Sep = Instance.new("Frame")
Sep.Size = UDim2.new(1, 0, 0, 1)
Sep.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
Sep.LayoutOrder = 4
Sep.Parent = Content

local DragMag, FillMag, LabelMag, TrackMag, MinMag, MaxMag = CreateSlider("Curve Strength", 0.001, 0.01, Config.MagnusCoeff, 5)
local DragSpeed, FillSpeed, LabelSpeed, TrackSpeed, MinSpeed, MaxSpeed = CreateSlider("Ball Speed", 50, 500, Config.BallSpeed, 6)

-- ==========================================
-- UI LOGIC (Toggles)
-- ==========================================
local function UpdateToggleState(btn, knob, state)
    TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundColor3 = state and Config.Accent or Color3.fromRGB(60, 60, 70)}):Play()
    TweenService:Create(knob, TweenInfo.new(0.2), {Position = state and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)}):Play()
end

ToggleEnabled_Btn.MouseButton1Click:Connect(function()
    Config.Enabled = not Config.Enabled
    UpdateToggleState(ToggleEnabled_Btn, ToggleEnabled_Knob, Config.Enabled)
end)

ToggleCurve_Btn.MouseButton1Click:Connect(function()
    Config.CurveMode = Config.CurveMode == "Right" and "Left" or "Right"
    ToggleCurve_Label.Text = Config.CurveMode .. " Curve"
    local isLeft = Config.CurveMode == "Left"
    local accent = isLeft and Config.AccentLeft or Config.Accent
    
    UpdateToggleState(ToggleCurve_Btn, ToggleCurve_Knob, isLeft)
    TweenService:Create(ToggleCurve_Btn, TweenInfo.new(0.2), {BackgroundColor3 = accent}):Play()
    TweenService:Create(FillMag, TweenInfo.new(0.2), {BackgroundColor3 = accent}):Play()
    TweenService:Create(FillSpeed, TweenInfo.new(0.2), {BackgroundColor3 = accent}):Play()
    
    for _, l in ipairs(TrajectoryLines) do l.Color = accent end
end)

ToggleAuto_Btn.MouseButton1Click:Connect(function()
    Config.AutoFetchBall = not Config.AutoFetchBall
    UpdateToggleState(ToggleAuto_Btn, ToggleAuto_Knob, Config.AutoFetchBall)
end)

-- ==========================================
-- UI LOGIC (Sliders)
-- ==========================================
local function HandleSlider(input, track, fill, label, name, min, max, configKey)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
    local relX = math.clamp(input.Position.X - track.AbsolutePosition.X, 0, track.AbsoluteSize.X)
    local percent = relX / track.AbsoluteSize.X
    local val = min + (max - min) * percent
    
    fill.Size = UDim2.new(percent, 0, 1, 0)
    Config[configKey] = val
    if configKey == "MagnusCoeff" then
        label.Text = string.format("%s: %.4f", name, val)
    else
        label.Text = string.format("%s: %d", name, math.floor(val))
    end
end

DragMag.MouseButton1Down:Connect(function()
    local connection
    connection = UserInputService.InputChanged:Connect(function(input)
        HandleSlider(input, TrackMag, FillMag, LabelMag, "Curve Strength", MinMag, MaxMag, "MagnusCoeff")
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then connection:Disconnect() end
    end)
end)

DragSpeed.MouseButton1Down:Connect(function()
    local connection
    connection = UserInputService.InputChanged:Connect(function(input)
        HandleSlider(input, TrackSpeed, FillSpeed, LabelSpeed, "Ball Speed", MinSpeed, MaxSpeed, "BallSpeed")
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then connection:Disconnect() end
    end)
end)

-- ==========================================
-- WINDOW DRAGGING
-- ==========================================
local dragging, dragStart, startPos
Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = MainFrame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

-- ==========================================
-- PHYSICS & RENDERING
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
    end
    return pts
end

local function Render(pts)
    if not Config.Enabled or #pts < 2 then
        for _, l in ipairs(TrajectoryLines) do l.Visible = false end
        return
    end
    local drawn = 0
    for i = 1, #pts - 1 do
        local a = Camera:WorldToViewportPoint(pts[i])
        local b = Camera:WorldToViewportPoint(pts[i+1])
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
    for i = drawn + 1, #TrajectoryLines do TrajectoryLines[i].Visible = false end
end

RunService.RenderStepped:Connect(function()
    local origin, vel, spin
    if Config.AutoFetchBall then
        local ball = nil
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("BasePart") and (obj.Name:lower():find("ball") or obj.Name:lower():find("steel")) then
                ball = obj break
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
        origin = Camera.CFrame.Position + Camera.CFrame.LookVector * 2
        vel = Camera.CFrame.LookVector * Config.BallSpeed
        spin = Camera.CFrame.RightVector * (Config.CurveMode == "Right" and 100 or -100)
    end

    Render(Simulate(origin, vel, spin))
end)
