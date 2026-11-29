--[[
    Bridger: WESTERN - Steel Ball Trajectory Predictor
    UI: Pure Drawing API (No Instance.new, Clean Layout, Animated Sliders)
    Platform: Matcha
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
    
    -- Theme
    Accent = Color3.fromRGB(0, 200, 255),
    AccentLeft = Color3.fromRGB(50, 255, 100),
    Bg = Color3.fromRGB(15, 15, 18),
    BgHeader = Color3.fromRGB(25, 25, 30),
    Text = Color3.fromRGB(240, 240, 240),
    TextDim = Color3.fromRGB(150, 150, 160),
    LineOff = Color3.fromRGB(60, 60, 70)
}

-- ==========================================
-- TRAJECTORY POOL (with glow)
-- ==========================================
if not pcall(function() return Drawing.new("Line") end) then return warn("No Drawing API") end

local TrajectoryLines = {}
local GlowLines = {}

for i = 1, Config.SimulationSteps do
    -- Core line
    local line = Drawing.new("Line")
    line.Visible = false
    line.Thickness = 2
    line.Transparency = 1
    line.Color = Config.Accent
    table.insert(TrajectoryLines, line)
    
    -- Glow line
    local glow = Drawing.new("Line")
    glow.Visible = false
    glow.Thickness = 6
    glow.Transparency = 0.2
    glow.Color = Config.Accent
    table.insert(GlowLines, glow)
end

-- ==========================================
-- UI STATE
-- ==========================================
local UI = {
    Pos = Vector2.new(150, 150),
    Size = Vector2.new(240, 300),
    Dragging = false,
    DragStart = Vector2.new(0, 0),
    SliderDrag = nil, -- "Mag" or "Speed"
    SliderAnimMag = 0.5, -- 0-1
    SliderAnimSpeed = 0.5
}

local function New(class, props)
    local obj = Drawing.new(class)
    for k, v in pairs(props) do obj[k] = v end
    return obj
end

-- ==========================================
-- UI ELEMENTS
-- ==========================================
local Bg = New("Square", { Size = UI.Size, Position = UI.Pos, Color = Config.Bg, Filled = true, Visible = true, ZIndex = 1 })
local Outline = New("Square", { Size = UI.Size, Position = UI.Pos, Color = Color3.fromRGB(50, 50, 60), Thickness = 1, Filled = false, Visible = true, ZIndex = 2 })
local Header = New("Square", { Size = Vector2.new(UI.Size.X, 32), Position = UI.Pos, Color = Config.BgHeader, Filled = true, Visible = true, ZIndex = 2 })
local HeaderAccent = New("Square", { Size = Vector2.new(UI.Size.X, 2), Position = UI.Pos + Vector2.new(0, 32), Color = Config.Accent, Filled = true, Visible = true, ZIndex = 3 })

local Title = New("Text", { Text = "STEEL BALL PREDICTOR", Position = UI.Pos + Vector2.new(12, 9), Size = 13, Color = Config.Text, Visible = true, ZIndex = 4 })

-- Toggles (text + indicator dot on the right)
local function CreateToggleRow(text, yOffset)
    local label = New("Text", { Text = text, Position = UI.Pos + Vector2.new(15, yOffset), Size = 14, Color = Config.Text, Visible = true, ZIndex = 4 })
    local dot = New("Circle", { Position = UI.Pos + Vector2.new(UI.Size.X - 20, yOffset + 8), Radius = 5, Color = Config.Accent, Filled = true, Visible = true, ZIndex = 4 })
    return label, dot
end

local LblEnable, DotEnable = CreateToggleRow("Enabled", 45)
local LblCurve, DotCurve = CreateToggleRow("Right Curve", 75)
local LblAuto, DotAuto = CreateToggleRow("Auto-Fetch Ball", 105)

-- Separator
local Sep = New("Line", { From = UI.Pos + Vector2.new(15, 130), To = UI.Pos + Vector2.new(UI.Size.X - 15, 130), Color = Color3.fromRGB(50, 50, 60), Thickness = 1, Visible = true, ZIndex = 3 })

-- Sliders (label + track + fill)
local LblMag = New("Text", { Text = "Curve Strength", Position = UI.Pos + Vector2.new(15, 145), Size = 12, Color = Config.TextDim, Visible = true, ZIndex = 4 })
local ValMag = New("Text", { Text = "0.0035", Position = UI.Pos + Vector2.new(UI.Size.X - 55, 145), Size = 12, Color = Config.Accent, Visible = true, ZIndex = 4 })
local TrackMag = New("Square", { Size = Vector2.new(210, 4), Position = UI.Pos + Vector2.new(15, 165), Color = Config.LineOff, Filled = true, Visible = true, ZIndex = 3 })
local FillMag = New("Square", { Size = Vector2.new(105, 4), Position = UI.Pos + Vector2.new(15, 165), Color = Config.Accent, Filled = true, Visible = true, ZIndex = 4 })
local KnobMag = New("Circle", { Position = UI.Pos + Vector2.new(120, 167), Radius = 5, Color = Color3.fromRGB(255, 255, 255), Filled = true, Visible = true, ZIndex = 5 })

local LblSpeed = New("Text", { Text = "Ball Speed", Position = UI.Pos + Vector2.new(15, 185), Size = 12, Color = Config.TextDim, Visible = true, ZIndex = 4 })
local ValSpeed = New("Text", { Text = "150", Position = UI.Pos + Vector2.new(UI.Size.X - 35, 185), Size = 12, Color = Config.Accent, Visible = true, ZIndex = 4 })
local TrackSpeed = New("Square", { Size = Vector2.new(210, 4), Position = UI.Pos + Vector2.new(15, 205), Color = Config.LineOff, Filled = true, Visible = true, ZIndex = 3 })
local FillSpeed = New("Square", { Size = Vector2.new(105, 4), Position = UI.Pos + Vector2.new(15, 205), Color = Config.Accent, Filled = true, Visible = true, ZIndex = 4 })
local KnobSpeed = New("Circle", { Position = UI.Pos + Vector2.new(120, 207), Radius = 5, Color = Color3.fromRGB(255, 255, 255), Filled = true, Visible = true, ZIndex = 5 })

-- Info
local Info = New("Text", { Text = "Aim & throw. Line updates in real-time.", Position = UI.Pos + Vector2.new(15, 235), Size = 11, Color = Config.TextDim, Visible = true, ZIndex = 4 })

-- ==========================================
-- UI UPDATE FUNCTION
-- ==========================================
local function UpdateUIPositions()
    Bg.Position = UI.Pos
    Outline.Position = UI.Pos
    Header.Position = UI.Pos
    HeaderAccent.Position = UI.Pos + Vector2.new(0, 32)
    Title.Position = UI.Pos + Vector2.new(12, 9)
    
    LblEnable.Position = UI.Pos + Vector2.new(15, 45)
    DotEnable.Position = UI.Pos + Vector2.new(UI.Size.X - 20, 53)
    LblCurve.Position = UI.Pos + Vector2.new(15, 75)
    DotCurve.Position = UI.Pos + Vector2.new(UI.Size.X - 20, 83)
    LblAuto.Position = UI.Pos + Vector2.new(15, 105)
    DotAuto.Position = UI.Pos + Vector2.new(UI.Size.X - 20, 113)
    
    Sep.From = UI.Pos + Vector2.new(15, 130)
    Sep.To = UI.Pos + Vector2.new(UI.Size.X - 15, 130)
    
    LblMag.Position = UI.Pos + Vector2.new(15, 145)
    ValMag.Position = UI.Pos + Vector2.new(UI.Size.X - 55, 145)
    TrackMag.Position = UI.Pos + Vector2.new(15, 165)
    FillMag.Position = UI.Pos + Vector2.new(15, 165)
    KnobMag.Position = UI.Pos + Vector2.new(15 + (UI.SliderAnimMag * 210), 167)
    
    LblSpeed.Position = UI.Pos + Vector2.new(15, 185)
    ValSpeed.Position = UI.Pos + Vector2.new(UI.Size.X - 35, 185)
    TrackSpeed.Position = UI.Pos + Vector2.new(15, 205)
    FillSpeed.Position = UI.Pos + Vector2.new(15, 205)
    KnobSpeed.Position = UI.Pos + Vector2.new(15 + (UI.SliderAnimSpeed * 210), 207)
    
    Info.Position = UI.Pos + Vector2.new(15, 235)
end

-- ==========================================
-- INPUT HANDLING
-- ==========================================
local function PointInRect(p, rPos, rSize)
    return p.X >= rPos.X and p.X <= rPos.X + rSize.X and p.Y >= rPos.Y and p.Y <= rPos.Y + rSize.Y
end

local function PointInCircle(p, cPos, r)
    return (p - cPos).Magnitude <= r
end

local function HandleSlider(xPos, trackPos, trackSize, min, max)
    local relX = math.clamp(xPos - trackPos.X, 0, trackSize)
    local percent = relX / trackSize
    return min + (max - min) * percent, percent
end

pcall(function()
    UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe or input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        local mp = UserInputService:GetMouseLocation()
        
        -- Dragging
        if PointInRect(mp, UI.Pos, Vector2.new(UI.Size.X, 32)) then
            UI.Dragging = true
            UI.DragStart = mp - UI.Pos
            return
        end
        
        -- Toggles
        if PointInRect(mp, LblEnable.Position - Vector2.new(0, 8), Vector2.new(UI.Size.X, 20)) then
            Config.Enabled = not Config.Enabled
            DotEnable.Color = Config.Enabled and Config.Accent or Config.LineOff
        elseif PointInRect(mp, LblCurve.Position - Vector2.new(0, 8), Vector2.new(UI.Size.X, 20)) then
            Config.CurveMode = Config.CurveMode == "Right" and "Left" or "Right"
            LblCurve.Text = Config.CurveMode .. " Curve"
            local c = Config.CurveMode == "Right" and Config.Accent or Config.AccentLeft
            DotCurve.Color = c
            HeaderAccent.Color = c
            FillMag.Color = c
            FillSpeed.Color = c
            ValMag.Color = c
            ValSpeed.Color = c
            for _, l in ipairs(TrajectoryLines) do l.Color = c end
            for _, g in ipairs(GlowLines) do g.Color = c end
        elseif PointInRect(mp, LblAuto.Position - Vector2.new(0, 8), Vector2.new(UI.Size.X, 20)) then
            Config.AutoFetchBall = not Config.AutoFetchBall
            DotAuto.Color = Config.AutoFetchBall and Config.Accent or Config.LineOff
        end
        
        -- Sliders (click on track)
        if PointInRect(mp, TrackMag.Position - Vector2.new(0, 6), Vector2.new(210, 16)) then
            UI.SliderDrag = "Mag"
            local val, perc = HandleSlider(mp.X, TrackMag.Position.X, 210, 0.001, 0.01)
            Config.MagnusCoeff = val
            UI.SliderAnimMag = perc
        elseif PointInRect(mp, TrackSpeed.Position - Vector2.new(0, 6), Vector2.new(210, 16)) then
            UI.SliderDrag = "Speed"
            local val, perc = HandleSlider(mp.X, TrackSpeed.Position.X, 210, 50, 500)
            Config.BallSpeed = val
            UI.SliderAnimSpeed = perc
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            UI.Dragging = false
            UI.SliderDrag = nil
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        local mp = UserInputService:GetMouseLocation()
        
        if UI.Dragging then
            UI.Pos = mp - UI.DragStart
            UpdateUIPositions()
        elseif UI.SliderDrag == "Mag" then
            local val, perc = HandleSlider(mp.X, TrackMag.Position.X, 210, 0.001, 0.01)
            Config.MagnusCoeff = val
            UI.SliderAnimMag = perc
        elseif UI.SliderDrag == "Speed" then
            local val, perc = HandleSlider(mp.X, TrackSpeed.Position.X, 210, 50, 500)
            Config.BallSpeed = val
            UI.SliderAnimSpeed = perc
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
        for i = 1, #TrajectoryLines do
            TrajectoryLines[i].Visible = false
            GlowLines[i].Visible = false
        end
        return
    end
    
    local drawn = 0
    for i = 1, #pts - 1 do
        local a = Camera:WorldToViewportPoint(pts[i])
        local b = Camera:WorldToViewportPoint(pts[i+1])
        
        if a.Z > 0 and b.Z > 0 then
            drawn = drawn + 1
            local line = TrajectoryLines[drawn]
            local glow = GlowLines[drawn]
            if line and glow then
                local p1 = Vector2.new(a.X, a.Y)
                local p2 = Vector2.new(b.X, b.Y)
                line.From = p1
                line.To = p2
                line.Visible = true
                glow.From = p1
                glow.To = p2
                glow.Visible = true
            end
        end
    end
    
    for i = drawn + 1, #TrajectoryLines do
        TrajectoryLines[i].Visible = false
        GlowLines[i].Visible = false
    end
end

-- ==========================================
-- MAIN LOOP
-- ==========================================
RunService.RenderStepped:Connect(function()
    -- Smooth slider animation
    UI.SliderAnimMag = UI.SliderAnimMag + ( (Config.MagnusCoeff - 0.001) / 0.009 - UI.SliderAnimMag ) * 0.3
    UI.SliderAnimSpeed = UI.SliderAnimSpeed + ( (Config.BallSpeed - 50) / 450 - UI.SliderAnimSpeed ) * 0.3
    
    -- Update slider visuals
    local magPercent = (Config.MagnusCoeff - 0.001) / 0.009
    local speedPercent = (Config.BallSpeed - 50) / 450
    
    FillMag.Size = Vector2.new(210 * magPercent, 4)
    KnobMag.Position = UI.Pos + Vector2.new(15 + (210 * magPercent), 167)
    ValMag.Text = string.format("%.4f", Config.MagnusCoeff)
    
    FillSpeed.Size = Vector2.new(210 * speedPercent, 4)
    KnobSpeed.Position = UI.Pos + Vector2.new(15 + (210 * speedPercent), 207)
    ValSpeed.Text = string.format("%d", Config.BallSpeed)
    
    -- Physics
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
                for i = 1, #TrajectoryLines do
                    TrajectoryLines[i].Visible = false
                    GlowLines[i].Visible = false
                end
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
