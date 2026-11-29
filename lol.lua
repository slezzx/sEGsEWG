--[[
    Bridge: WESTERN - Steel Ball Trajectory Predictor
    Platform: Matcha / Any Executor with Drawing API
    Author: Fox (for Jack)
    
    Features:
    - Custom Draggable Drawing UI (No external UI libs required)
    - Left / Right Curve toggles
    - Real-time Magnus physics simulation
    - Raycast obstacle detection
    - Smooth Polyline rendering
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
    AutoFetchBall = false, -- Set true if you want to predict live thrown balls
    BallName = "SteelBall"
}

local Colors = {
    RightCurve = Color3.fromRGB(0, 200, 255),
    LeftCurve = Color3.fromRGB(50, 255, 100),
    Background = Color3.fromRGB(15, 15, 15),
    Outline = Color3.fromRGB(50, 50, 50),
    Text = Color3.fromRGB(255, 255, 255),
    TextDim = Color3.fromRGB(150, 150, 150),
    Hover = Color3.fromRGB(40, 40, 40)
}

-- ==========================================
-- DRAWING API CHECK & POOLS
-- ==========================================
if not pcall(function() return Drawing.new("Square") end) then
    return warn("[Fox] Executor lacks Drawing API.")
end

-- Trajectory Pool
local TrajectoryLines = {}
for i = 1, Config.SimulationSteps do
    local line = Drawing.new("Line")
    line.Visible = false
    line.Thickness = 2
    line.Transparency = 0.8
    table.insert(TrajectoryLines, line)
end

-- UI Element Pool
local UI = {
    Objects = {},
    Dragging = false,
    DragStart = Vector2.new(0,0),
    WindowPos = Vector2.new(100, 100),
    WindowSize = Vector2.new(220, 260)
}

local function CreateUIObject(class, properties)
    local obj = Drawing.new(class)
    for k, v in pairs(properties) do
        obj[k] = v
    end
    table.insert(UI.Objects, obj)
    return obj
end

-- Build UI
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

-- Toggle: Enabled
local UI_ToggleEnable = CreateUIObject("Square", {
    Size = Vector2.new(14, 14), Position = UI.WindowPos + Vector2.new(10, 35),
    Color = Colors.RightCurve, Filled = true, Visible = true, ZIndex = 3
})
local UI_TextEnable = CreateUIObject("Text", {
    Text = "Enabled", Position = UI.WindowPos + Vector2.new(30, 33),
    Size = 14, Color = Colors.Text, Visible = true, ZIndex = 3
})

-- Toggle: Left/Right Curve
local UI_ToggleCurve = CreateUIObject("Square", {
    Size = Vector2.new(14, 14), Position = UI.WindowPos + Vector2.new(10, 60),
    Color = Colors.RightCurve, Filled = true, Visible = true, ZIndex = 3
})
local UI_TextCurve = CreateUIObject("Text", {
    Text = "Right Curve", Position = UI.WindowPos + Vector2.new(30, 58),
    Size = 14, Color = Colors.Text, Visible = true, ZIndex = 3
})

-- Toggle: Auto-Fetch
local UI_ToggleAuto = CreateUIObject("Square", {
    Size = Vector2.new(14, 14), Position = UI.WindowPos + Vector2.new(10, 85),
    Color = Colors.Outline, Filled = true, Visible = true, ZIndex = 3
})
local UI_TextAuto = CreateUIObject("Text", {
    Text = "Auto-Fetch Ball", Position = UI.WindowPos + Vector2.new(30, 83),
    Size = 14, Color = Colors.Text, Visible = true, ZIndex = 3
})

-- Slider Label (Magnus)
local UI_TextMag = CreateUIObject("Text", {
    Text = "Curve Strength: 0.0025", Position = UI.WindowPos + Vector2.new(10, 115),
    Size = 13, Color = Colors.TextDim, Visible = true, ZIndex = 3
})
local UI_TextSpeed = CreateUIObject("Text", {
    Text = "Ball Speed: 150", Position = UI.WindowPos + Vector2.new(10, 155),
    Size = 13, Color = Colors.TextDim, Visible = true, ZIndex = 3
})

-- Update UI positions function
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
-- INPUT HANDLING (UI DRAG & CLICKS)
-- ==========================================
local function IsInside(pos, objPos, objSize)
    return pos.X >= objPos.X and pos.X <= objPos.X + objSize.X and
           pos.Y >= objPos.Y and pos.Y <= objPos.Y + objSize.Y
end

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    local mousePos = UserInputService:GetMouseLocation()
    
    -- Drag Window
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        if IsInside(mousePos, UI.WindowPos, Vector2.new(UI.WindowSize.X, 25)) then
            UI.Dragging = true
            UI.DragStart = mousePos - UI.WindowPos
        elseif IsInside(mousePos, UI_ToggleEnable.Position, Vector2.new(100, 15)) then
            Config.Enabled = not Config.Enabled
            UI_ToggleEnable.Color = Config.Enabled and Colors.RightCurve or Colors.Outline
        elseif IsInside(mousePos, UI_ToggleCurve.Position, Vector2.new(100, 15)) then
            Config.CurveMode = (Config.CurveMode == "Right") and "Left" or "Right"
            UI_TextCurve.Text = Config.CurveMode .. " Curve"
            local newColor = (Config.CurveMode == "Left") and Colors.LeftCurve or Colors.RightCurve
            UI_ToggleCurve.Color = newColor
            for _, l in ipairs(TrajectoryLines) do l.Color = newColor end
        elseif IsInside(mousePos, UI_ToggleAuto.Position, Vector2.new(120, 15)) then
            Config.AutoFetchBall = not Config.AutoFetchBall
            UI_ToggleAuto.Color = Config.AutoFetchBall and Colors.LeftCurve or Colors.Outline
        end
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

-- ==========================================
-- PHYSICS SIMULATION
-- ==========================================
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.FilterDescendantsInstances = {LocalPlayer.Character}

local function SimulateTrajectory(origin, initialVelocity, spinVector)
    local points = {origin}
    local currentPos = origin
    local currentVel = initialVelocity
    
    for step = 1, Config.SimulationSteps do
        local magnusForce = currentVel:Cross(spinVector) * Config.MagnusCoeff
        local acceleration = Config.Gravity + magnusForce
        
        currentVel = currentVel + acceleration * Config.TimeStep
        local nextPos = currentPos + currentVel * Config.TimeStep
        
        local rayResult = Workspace:Raycast(currentPos, nextPos - currentPos, raycastParams)
        if rayResult then
            table.insert(points, rayResult.Position)
            break 
        end
        
        table.insert(points, nextPos)
        currentPos = nextPos
        
        if (origin - currentPos).Magnitude > Config.MaxDistance then break end
    end
    return points
end

local function RenderTrajectory(points)
    if #points < 2 then
        for _, l in ipairs(TrajectoryLines) do l.Visible = false end
        return
    end

    local linesDrawn = 0
    for i = 1, #points - 1 do
        local p1 = Camera:WorldToViewportPoint(points[i])
        local p2 = Camera:WorldToViewportPoint(points[i + 1])
        
        if p1.Z > 0 and p2.Z > 0 then
            linesDrawn = linesDrawn + 1
            local line = TrajectoryLines[linesDrawn]
            if line then
                line.From = Vector2.new(p1.X, p1.Y)
                line.To = Vector2.new(p2.X, p2.Y)
                line.Visible = true
            end
        end
    end
    
    for i = linesDrawn + 1, #TrajectoryLines do
        TrajectoryLines[i].Visible = false
    end
end

-- ==========================================
-- MAIN LOOP
-- ==========================================
RunService.RenderStepped:Connect(function()
    -- Update Slider text dynamically
    UI_TextMag.Text = string.format("Curve Strength: %.4f", Config.MagnusCoeff)
    UI_TextSpeed.Text = string.format("Ball Speed: %d", Config.BallSpeed)

    if not Config.Enabled then
        for _, l in ipairs(TrajectoryLines) do l.Visible = false end
        return
    end
    
    local origin, velocity, spinVector
    
    if Config.AutoFetchBall then
        local ball = Workspace:FindFirstChild(Config.BallName, true)
        if ball and ball:IsA("BasePart") then
            origin = ball.Position
            velocity = ball.AssemblyLinearVelocity
            
            -- Normalize and scale angular velocity to act as a spin vector
            spinVector = ball.AssemblyAngularVelocity * 10 
            
            if velocity.Magnitude < 1 then
                for _, l in ipairs(TrajectoryLines) do l.Visible = false end
                return
            end
        else
            -- Fallback to Camera Aiming if ball isn't found
            origin = Camera.CFrame.Position + Camera.CFrame.LookVector * 2
            velocity = Camera.CFrame.LookVector * Config.BallSpeed
            spinVector = Camera.CFrame.RightVector * (Config.CurveMode == "Right" and 100 or -100)
        end
    else
        -- Manual Aiming
        origin = Camera.CFrame.Position + Camera.CFrame.LookVector * 2
        velocity = Camera.CFrame.LookVector * Config.BallSpeed
        spinVector = Camera.CFrame.RightVector * (Config.CurveMode == "Right" and 100 or -100)
    end
    
    local trajectory = SimulateTrajectory(origin, velocity, spinVector)
    RenderTrajectory(trajectory)
end)
