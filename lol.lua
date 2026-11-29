--[[
    Bridger: WESTERN - Steel Ball Trajectory Predictor
    UI: Custom Drawing-based (Clean, Dark Theme, No Overlap)
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

local Config = {
    Enabled = true,
    CurveMode = "Right",
    SimulationSteps = 100,
    TimeStep = 1 / 60,
    Gravity = Vector3.new(0, -196.2, 0),
    BallSpeed = 150,
    MagnusCoeff = 0.0035,
    AutoFetchBall = false,
    ColorRight = Color3.fromRGB(0, 200, 255),
    ColorLeft = Color3.fromRGB(50, 255, 100)
}

-- ==========================================
-- DRAWING & UI SETUP
-- ==========================================
if not pcall(function() return Drawing.new("Square") end) then return warn("No Drawing API") end

local TrajectoryLines = {}
for i = 1, Config.SimulationSteps do
    local line = Drawing.new("Line")
    line.Visible = false
    line.Thickness = 2
    line.Transparency = 0.8
    line.Color = Config.ColorRight
    table.insert(TrajectoryLines, line)
end

local UI = {
    Pos = Vector2.new(200, 200),
    Size = Vector2.new(240, 280),
    Dragging = false,
    DragStart = Vector2.new(0, 0),
    Objects = {}
}

local function New(class, props)
    local obj = Drawing.new(class)
    for k, v in pairs(props) do obj[k] = v end
    table.insert(UI.Objects, obj)
    return obj
end

-- Main UI Elements
local Bg = New("Square", {
    Size = UI.Size, Position = UI.Pos, 
    Color = Color3.fromRGB(20, 20, 20), Filled = true, Visible = true, ZIndex = 1
})
local Outline = New("Square", {
    Size = UI.Size, Position = UI.Pos, 
    Color = Color3.fromRGB(60, 60, 60), Thickness = 1, Filled = false, Visible = true, ZIndex = 2
})
local HeaderLine = New("Line", {
    From = UI.Pos + Vector2.new(0, 30), To = UI.Pos + Vector2.new(UI.Size.X, 30),
    Color = Color3.fromRGB(60, 60, 60), Thickness = 1, Visible = true, ZIndex = 2
})
local Title = New("Text", {
    Text = "STEEL BALL PREDICTOR", Position = UI.Pos + Vector2.new(12, 8),
    Size = 14, Color = Color3.fromRGB(255, 255, 255), Visible = true, ZIndex = 3
})
local StatusText = New("Text", {
    Text = "STATUS: ACTIVE", Position = UI.Pos + Vector2.new(12, 40),
    Size = 12, Color = Config.ColorRight, Visible = true, ZIndex = 3
})

-- Toggle Buttons (using Square for checkbox)
local function CreateToggle(name, yOffset, defaultState)
    local box = New("Square", {
        Size = Vector2.new(14, 14), Position = UI.Pos + Vector2.new(12, yOffset),
        Color = defaultState and Config.ColorRight or Color3.fromRGB(60, 60, 60),
        Filled = true, Visible = true, ZIndex = 3
    })
    local text = New("Text", {
        Text = name, Position = UI.Pos + Vector2.new(34, yOffset - 2),
        Size = 14, Color = Color3.fromRGB(200, 200, 200), Visible = true, ZIndex = 3
    })
    return box, text
end

local BoxEnable, TxtEnable = CreateToggle("Enabled", 65, Config.Enabled)
local BoxCurve, TxtCurve = CreateToggle("Right Curve", 90, true)
local BoxAuto, TxtAuto = CreateToggle("Auto-Fetch", 115, false)

-- Sliders (Visual representation only, clicking updates via logic)
local TxtMag = New("Text", {
    Text = "Magnus: 0.0035", Position = UI.Pos + Vector2.new(12, 145),
    Size = 13, Color = Color3.fromRGB(180, 180, 180), Visible = true, ZIndex = 3
})
local BgMag = New("Square", {
    Size = Vector2.new(216, 4), Position = UI.Pos + Vector2.new(12, 165),
    Color = Color3.fromRGB(50, 50, 50), Filled = true, Visible = true, ZIndex = 2
})
local FillMag = New("Square", {
    Size = Vector2.new(108, 4), Position = UI.Pos + Vector2.new(12, 165),
    Color = Config.ColorRight, Filled = true, Visible = true, ZIndex = 3
})

local TxtSpeed = New("Text", {
    Text = "Speed: 150", Position = UI.Pos + Vector2.new(12, 185),
    Size = 13, Color = Color3.fromRGB(180, 180, 180), Visible = true, ZIndex = 3
})
local BgSpeed = New("Square", {
    Size = Vector2.new(216, 4), Position = UI.Pos + Vector2.new(12, 205),
    Color = Color3.fromRGB(50, 50, 50), Filled = true, Visible = true, ZIndex = 2
})
local FillSpeed = New("Square", {
    Size = Vector2.new(108, 4), Position = UI.Pos + Vector2.new(12, 205),
    Color = Config.ColorRight, Filled = true, Visible = true, ZIndex = 3
})

-- Helper function to update all element positions
local function UpdateUI()
    Bg.Position = UI.Pos
    Outline.Position = UI.Pos
    HeaderLine.From = UI.Pos + Vector2.new(0, 30)
    HeaderLine.To = UI.Pos + Vector2.new(UI.Size.X, 30)
    Title.Position = UI.Pos + Vector2.new(12, 8)
    StatusText.Position = UI.Pos + Vector2.new(12, 40)
    
    BoxEnable.Position = UI.Pos + Vector2.new(12, 65)
    TxtEnable.Position = UI.Pos + Vector2.new(34, 63)
    BoxCurve.Position = UI.Pos + Vector2.new(12, 90)
    TxtCurve.Position = UI.Pos + Vector2.new(34, 88)
    BoxAuto.Position = UI.Pos + Vector2.new(12, 115)
    TxtAuto.Position = UI.Pos + Vector2.new(34, 113)
    
    TxtMag.Position = UI.Pos + Vector2.new(12, 145)
    BgMag.Position = UI.Pos + Vector2.new(12, 165)
    FillMag.Position = UI.Pos + Vector2.new(12, 165)
    
    TxtSpeed.Position = UI.Pos + Vector2.new(12, 185)
    BgSpeed.Position = UI.Pos + Vector2.new(12, 205)
    FillSpeed.Position = UI.Pos + Vector2.new(12, 205)
end

-- ==========================================
-- INPUT LOGIC
-- ==========================================
local function PointInRect(p, rectPos, rectSize)
    return p.X >= rectPos.X and p.X <= rectPos.X + rectSize.X and
           p.Y >= rectPos.Y and p.Y <= rectPos.Y + rectSize.Y
end

pcall(function()
    UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe or input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        local mp = UserInputService:GetMouseLocation()
        
        if PointInRect(mp, UI.Pos, Vector2.new(UI.Size.X, 30)) then
            UI.Dragging = true
            UI.DragStart = mp - UI.Pos
            return
        end
        
        if PointInRect(mp, BoxEnable.Position, Vector2.new(20, 20)) then
            Config.Enabled = not Config.Enabled
            BoxEnable.Color = Config.Enabled and Config.ColorRight or Color3.fromRGB(60, 60, 60)
            StatusText.Text = Config.Enabled and "STATUS: ACTIVE" or "STATUS: DISABLED"
            StatusText.Color = Config.Enabled and Config.ColorRight or Color3.fromRGB(255, 50, 50)
        elseif PointInRect(mp, BoxCurve.Position, Vector2.new(20, 20)) then
            Config.CurveMode = Config.CurveMode == "Right" and "Left" or "Right"
            TxtCurve.Text = Config.CurveMode .. " Curve"
            local c = Config.CurveMode == "Right" and Config.ColorRight or Config.ColorLeft
            BoxCurve.Color = c
            FillMag.Color = c
            FillSpeed.Color = c
            for _, l in ipairs(TrajectoryLines) do l.Color = c end
        elseif PointInRect(mp, BoxAuto.Position, Vector2.new(20, 20)) then
            Config.AutoFetchBall = not Config.AutoFetchBall
            BoxAuto.Color = Config.AutoFetchBall and Config.ColorLeft or Color3.fromRGB(60, 60, 60)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            UI.Dragging = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement and UI.Dragging then
            UI.Pos = UserInputService:GetMouseLocation() - UI.DragStart
            UpdateUI()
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
    TxtMag.Text = string.format("Magnus: %.4f", Config.MagnusCoeff)
    TxtSpeed.Text = string.format("Speed: %d", Config.BallSpeed)
    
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
