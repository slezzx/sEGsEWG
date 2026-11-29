--[[
    Bridger: WESTERN - Steel Ball Trajectory Predictor
    UI: Custom Drawn Layered UI (Clean, Dark, iOS-style Toggles)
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
    SimulationSteps = 100,
    TimeStep = 1 / 60,
    Gravity = Vector3.new(0, -196.2, 0),
    BallSpeed = 150,
    MagnusCoeff = 0.0035,
    AutoFetchBall = false,
    
    -- UI Theme
    ColorBg = Color3.fromRGB(18, 18, 20),
    ColorHeader = Color3.fromRGB(25, 25, 28),
    ColorOutline = Color3.fromRGB(45, 45, 50),
    ColorAccent = Color3.fromRGB(0, 200, 255), -- Cyan
    ColorAccentLeft = Color3.fromRGB(50, 255, 100), -- Green
    ColorText = Color3.fromRGB(240, 240, 240),
    ColorTextDim = Color3.fromRGB(150, 150, 155),
    ColorToggleOff = Color3.fromRGB(60, 60, 65)
}

-- ==========================================
-- DRAWING API SETUP
-- ==========================================
if not pcall(function() return Drawing.new("Square") end) then return warn("No Drawing API") end

local TrajectoryLines = {}
for i = 1, Config.SimulationSteps do
    local line = Drawing.new("Line")
    line.Visible = false
    line.Thickness = 2
    line.Transparency = 0.8
    line.Color = Config.ColorAccent
    table.insert(TrajectoryLines, line)
end

local UI = {
    Pos = Vector2.new(150, 150),
    Size = Vector2.new(250, 320),
    Dragging = false,
    DragStart = Vector2.new(0, 0),
    SliderDragging = false,
    Objects = {}
}

local function New(class, props)
    local obj = Drawing.new(class)
    for k, v in pairs(props) do obj[k] = v end
    table.insert(UI.Objects, obj)
    return obj
end

-- ==========================================
-- UI ELEMENTS
-- ==========================================
-- Background & Outline
local Bg = New("Square", { Size = UI.Size, Position = UI.Pos, Color = Config.ColorBg, Filled = true, Visible = true, ZIndex = 1 })
local Outline = New("Square", { Size = UI.Size, Position = UI.Pos, Color = Config.ColorOutline, Thickness = 1, Filled = false, Visible = true, ZIndex = 2 })
local Header = New("Square", { Size = Vector2.new(UI.Size.X, 30), Position = UI.Pos, Color = Config.ColorHeader, Filled = true, Visible = true, ZIndex = 2 })
local HeaderLine = New("Line", { From = UI.Pos + Vector2.new(0, 30), To = UI.Pos + Vector2.new(UI.Size.X, 30), Color = Config.ColorOutline, Thickness = 1, Visible = true, ZIndex = 3 })

-- Title
local Title = New("Text", { Text = "STEEL BALL PREDICTOR", Position = UI.Pos + Vector2.new(12, 8), Size = 14, Color = Config.ColorText, Visible = true, ZIndex = 4 })

-- Helper to create iOS-style toggles
local function CreateToggle(yOffset, defaultOn)
    -- Track
    local track = New("Square", { Size = Vector2.new(30, 16), Position = UI.Pos + Vector2.new(UI.Size.X - 42, yOffset), Color = defaultOn and Config.ColorAccent or Config.ColorToggleOff, Filled = true, Visible = true, ZIndex = 3 })
    -- Knob
    local knob = New("Square", { Size = Vector2.new(12, 12), Position = UI.Pos + Vector2.new(UI.Size.X - 39, yOffset + 2), Color = Color3.fromRGB(255, 255, 255), Filled = true, Visible = true, ZIndex = 4 })
    return track, knob
end

local function CreateLabel(text, yOffset)
    return New("Text", { Text = text, Position = UI.Pos + Vector2.new(12, yOffset), Size = 13, Color = Config.ColorText, Visible = true, ZIndex = 4 })
end

-- Elements
local LblEnable = CreateLabel("Enabled", 45)
local TrackEnable, KnobEnable = CreateToggle(45, Config.Enabled)

local LblCurve = CreateLabel("Right Curve", 75)
local TrackCurve, KnobCurve = CreateToggle(75, true)

local LblAuto = CreateLabel("Auto-Fetch Ball", 105)
local TrackAuto, KnobAuto = CreateToggle(105, false)

-- Separator
local SepLine = New("Line", { From = UI.Pos + Vector2.new(10, 130), To = UI.Pos + Vector2.new(UI.Size.X - 10, 130), Color = Config.ColorOutline, Thickness = 1, Visible = true, ZIndex = 3 })

-- Slider: Magnus
local LblMag = New("Text", { Text = "Curve Strength", Position = UI.Pos + Vector2.new(12, 145), Size = 12, Color = Config.ColorTextDim, Visible = true, ZIndex = 4 })
local ValMag = New("Text", { Text = "0.0035", Position = UI.Pos + Vector2.new(UI.Size.X - 50, 145), Size = 12, Color = Config.ColorAccent, Visible = true, ZIndex = 4 })
local TrackMag = New("Square", { Size = Vector2.new(226, 4), Position = UI.Pos + Vector2.new(12, 165), Color = Config.ColorToggleOff, Filled = true, Visible = true, ZIndex = 3 })
local FillMag = New("Square", { Size = Vector2.new(113, 4), Position = UI.Pos + Vector2.new(12, 165), Color = Config.ColorAccent, Filled = true, Visible = true, ZIndex = 4 })

-- Slider: Speed
local LblSpeed = New("Text", { Text = "Ball Speed", Position = UI.Pos + Vector2.new(12, 185), Size = 12, Color = Config.ColorTextDim, Visible = true, ZIndex = 4 })
local ValSpeed = New("Text", { Text = "150", Position = UI.Pos + Vector2.new(UI.Size.X - 30, 185), Size = 12, Color = Config.ColorAccent, Visible = true, ZIndex = 4 })
local TrackSpeed = New("Square", { Size = Vector2.new(226, 4), Position = UI.Pos + Vector2.new(12, 205), Color = Config.ColorToggleOff, Filled = true, Visible = true, ZIndex = 3 })
local FillSpeed = New("Square", { Size = Vector2.new(113, 4), Position = UI.Pos + Vector2.new(12, 205), Color = Config.ColorAccent, Filled = true, Visible = true, ZIndex = 4 })

local function UpdateUI()
    Bg.Position = UI.Pos
    Outline.Position = UI.Pos
    Header.Position = UI.Pos
    HeaderLine.From = UI.Pos + Vector2.new(0, 30)
    HeaderLine.To = UI.Pos + Vector2.new(UI.Size.X, 30)
    Title.Position = UI.Pos + Vector2.new(12, 8)
    
    LblEnable.Position = UI.Pos + Vector2.new(12, 45)
    TrackEnable.Position = UI.Pos + Vector2.new(UI.Size.X - 42, 45)
    KnobEnable.Position = UI.Pos + Vector2.new(UI.Size.X - (Config.Enabled and 27 or 39), 47)
    
    LblCurve.Position = UI.Pos + Vector2.new(12, 75)
    TrackCurve.Position = UI.Pos + Vector2.new(UI.Size.X - 42, 75)
    KnobCurve.Position = UI.Pos + Vector2.new(UI.Size.X - (Config.CurveMode == "Left" and 27 or 39), 77)
    
    LblAuto.Position = UI.Pos + Vector2.new(12, 105)
    TrackAuto.Position = UI.Pos + Vector2.new(UI.Size.X - 42, 105)
    KnobAuto.Position = UI.Pos + Vector2.new(UI.Size.X - (Config.AutoFetchBall and 27 or 39), 107)
    
    SepLine.From = UI.Pos + Vector2.new(10, 130)
    SepLine.To = UI.Pos + Vector2.new(UI.Size.X - 10, 130)
    
    LblMag.Position = UI.Pos + Vector2.new(12, 145)
    ValMag.Position = UI.Pos + Vector2.new(UI.Size.X - 50, 145)
    TrackMag.Position = UI.Pos + Vector2.new(12, 165)
    FillMag.Position = UI.Pos + Vector2.new(12, 165)
    
    LblSpeed.Position = UI.Pos + Vector2.new(12, 185)
    ValSpeed.Position = UI.Pos + Vector2.new(UI.Size.X - 30, 185)
    TrackSpeed.Position = UI.Pos + Vector2.new(12, 205)
    FillSpeed.Position = UI.Pos + Vector2.new(12, 205)
end

-- ==========================================
-- INPUT HANDLING
-- ==========================================
local function PointInRect(p, rPos, rSize)
    return p.X >= rPos.X and p.X <= rPos.X + rSize.X and p.Y >= rPos.Y and p.Y <= rPos.Y + rSize.Y
end

local function UpdateSlider(mouseX, trackPos, trackSize, min, max, fillObj, valObj)
    local relX = math.clamp(mouseX - trackPos.X, 0, trackSize.X)
    local percent = relX / trackSize.X
    local val = min + (max - min) * percent
    fillObj.Size = Vector2.new(relX, fillObj.Size.Y)
    return val
end

pcall(function()
    UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe or input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        local mp = UserInputService:GetMouseLocation()
        
        -- Dragging
        if PointInRect(mp, UI.Pos, Vector2.new(UI.Size.X, 30)) then
            UI.Dragging = true
            UI.DragStart = mp - UI.Pos
            return
        end
        
        -- Toggles
        if PointInRect(mp, TrackEnable.Position, Vector2.new(30, 16)) then
            Config.Enabled = not Config.Enabled
            TrackEnable.Color = Config.Enabled and Config.ColorAccent or Config.ColorToggleOff
            KnobEnable.Position = UI.Pos + Vector2.new(UI.Size.X - (Config.Enabled and 27 or 39), 47)
        elseif PointInRect(mp, TrackCurve.Position, Vector2.new(30, 16)) then
            Config.CurveMode = Config.CurveMode == "Right" and "Left" or "Right"
            LblCurve.Text = Config.CurveMode .. " Curve"
            local c = Config.CurveMode == "Right" and Config.ColorAccent or Config.ColorAccentLeft
            TrackCurve.Color = c
            FillMag.Color = c
            FillSpeed.Color = c
            ValMag.Color = c
            ValSpeed.Color = c
            for _, l in ipairs(TrajectoryLines) do l.Color = c end
            KnobCurve.Position = UI.Pos + Vector2.new(UI.Size.X - (Config.CurveMode == "Left" and 27 or 39), 77)
        elseif PointInRect(mp, TrackAuto.Position, Vector2.new(30, 16)) then
            Config.AutoFetchBall = not Config.AutoFetchBall
            TrackAuto.Color = Config.AutoFetchBall and Config.ColorAccent or Config.ColorToggleOff
            KnobAuto.Position = UI.Pos + Vector2.new(UI.Size.X - (Config.AutoFetchBall and 27 or 39), 107)
        end
        
        -- Sliders
        if PointInRect(mp, TrackMag.Position, Vector2.new(226, 10)) then
            UI.SliderDragging = "Magnus"
            Config.MagnusCoeff = UpdateSlider(mp.X, TrackMag.Position, Vector2.new(226, 4), 0.001, 0.01, FillMag, ValMag)
        elseif PointInRect(mp, TrackSpeed.Position, Vector2.new(226, 10)) then
            UI.SliderDragging = "Speed"
            Config.BallSpeed = UpdateSlider(mp.X, TrackSpeed.Position, Vector2.new(226, 4), 50, 500, FillSpeed, ValSpeed)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            UI.Dragging = false
            UI.SliderDragging = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        local mp = UserInputService:GetMouseLocation()
        
        if UI.Dragging then
            UI.Pos = mp - UI.DragStart
            UpdateUI()
        elseif UI.SliderDragging == "Magnus" then
            Config.MagnusCoeff = UpdateSlider(mp.X, TrackMag.Position, Vector2.new(226, 4), 0.001, 0.01, FillMag, ValMag)
        elseif UI.SliderDragging == "Speed" then
            Config.BallSpeed = UpdateSlider(mp.X, TrackSpeed.Position, Vector2.new(226, 4), 50, 500, FillSpeed, ValSpeed)
        end
    end)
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
    ValMag.Text = string.format("%.4f", Config.MagnusCoeff)
    ValSpeed.Text = string.format("%d", Config.BallSpeed)
    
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
