--!strict
-- Apresentação das cestas raras: texto, som, brilho e cutscene
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local RareAnnounceEvent = RemoteManager.GetEvent("RareAnnounceEvent")

local player = Players.LocalPlayer
local basket = Workspace:WaitForChild("Basket") :: BasePart

-- `size` é o tamanho do número; `particles`, `ring` e `shake` definem a força do impacto no aro
local NORMAL_STYLE = { color = Color3.new(1, 1, 1), size = 30, particles = 8, ring = 0, shake = 0 }
local STYLES = {
  Perfeita = { label = "PERFECT!", color = Color3.fromRGB(90, 220, 255), pitch = 1,
    size = 46, particles = 35, ring = 180, shake = 0.15 },
  Epica = { label = "EPIC!", color = Color3.fromRGB(190, 110, 255), pitch = 1.2, zoom = true,
    size = 58, particles = 60, ring = 260, shake = 0.3 },
  Lendaria = { label = "LEGENDARY!", color = Color3.fromRGB(255, 190, 40), pitch = 1.4, cutscene = true,
    size = 70, particles = 100, ring = 340, shake = 0.5 },
  Mitica = { label = "MYTHIC!", color = Color3.fromRGB(255, 70, 90), pitch = 1.6, cutscene = true,
    size = 84, particles = 160, ring = 440, shake = 0.8 },
}

local Local = {}
local Public = {}

local gui: ScreenGui
local skipButton: TextButton
local cutscenesEnabled = true
local stopCutscene: (() -> ())? = nil

function Public.Init()
  gui = Instance.new("ScreenGui")
  gui.Name = "RareEffects"
  gui.ResetOnSpawn = false
  gui.Parent = player:WaitForChild("PlayerGui")

  skipButton = Local.createButton("Skip", UDim2.new(0.5, -60, 0.82, 0))
  skipButton.Visible = false
  skipButton.Activated:Connect(function()
    if stopCutscene then stopCutscene() end
  end)

  local toggle = Local.createButton("Cutscenes: on", UDim2.new(1, -132, 0.78, 0))
  toggle.Activated:Connect(function()
    cutscenesEnabled = not cutscenesEnabled
    toggle.Text = if cutscenesEnabled then "Cutscenes: on" else "Cutscenes: off"
    if not cutscenesEnabled and stopCutscene then stopCutscene() end
  end)

  RareAnnounceEvent.OnClientEvent:Connect(function(name: string)
    Local.showText(`{name} hit a MYTHIC basket!`, STYLES.Mitica.color, 0.12)
  end)
end

-- Chamado em todo arremesso, no lançamento; `flightTime` é quando a bola chega no aro
function Public.Play(rarity: string?, amountText: string, isGift: boolean, flightTime: number)
  local style: any = if rarity then STYLES[rarity] else NORMAL_STYLE
  if not style then return end

  if style.cutscene and cutscenesEnabled then
    Local.playCutscene(math.clamp(flightTime + 0.5, 2, 4))
  end

  task.delay(flightTime, function()
    Local.popup(style, amountText, isGift)
    Local.burst(style.color, style.particles)
    if style.ring > 0 then Local.ring(style.color, style.ring) end
    if style.shake > 0 then Local.shake(style.shake) end
    if style.pitch then Local.ping(style.pitch) end
    if style.zoom then Local.zoom() end
  end)
end

-- Encolhe textos e anéis em telas menores (celular)
function Local.screenScale(): number
  return math.clamp(Workspace.CurrentCamera.ViewportSize.Y / 800, 0.55, 1.2)
end

local function createBillboard(width: number, height: number): BillboardGui
  local billboard = Instance.new("BillboardGui")
  billboard.Adornee = basket
  billboard.Size = UDim2.fromOffset(width, height)
  billboard.AlwaysOnTop = true
  billboard.LightInfluence = 0
  billboard.ResetOnSpawn = false
  billboard.Parent = player:WaitForChild("PlayerGui")
  return billboard
end

-- Número de "acerto crítico" saindo do aro
function Local.popup(style: any, amountText: string, isGift: boolean)
  local screen = Local.screenScale()
  local size = style.size * screen
  local billboard = createBillboard(size * 12, size * 3)
  -- Espalha um pouco para arremessos seguidos não ficarem um em cima do outro
  local start = Vector3.new(math.random(-20, 20) / 10, 3, math.random(-20, 20) / 10)
  billboard.StudsOffsetWorldSpace = start

  local holder = Instance.new("Frame")
  holder.Size = UDim2.fromScale(1, 1)
  holder.BackgroundTransparency = 1
  holder.Parent = billboard

  local scale = Instance.new("UIScale")
  scale.Scale = 0.2
  scale.Parent = holder

  local function addLine(text: string, textSize: number, y: number, height: number)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0, y)
    label.Size = UDim2.fromScale(1, height)
    label.Font = Enum.Font.FredokaOne
    label.Text = text
    label.TextSize = textSize
    label.TextColor3 = style.color
    label.Parent = holder

    local stroke = Instance.new("UIStroke")
    stroke.Thickness = math.max(2, textSize / 12)
    stroke.Parent = label

    local fade = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8)
    TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
    TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
  end

  if style.label then
    local title = if isGift then "WELCOME GIFT! " .. style.label else style.label
    addLine(title, size * 0.6, 0, 0.35)
  end
  addLine(`+{amountText} Shoot`, size, 0.35, 0.65)

  TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
  TweenService:Create(billboard, TweenInfo.new(1.2, Enum.EasingStyle.Quad), {
    StudsOffsetWorldSpace = start + Vector3.new(0, 4, 0),
  }):Play()
  Debris:AddItem(billboard, 1.3)
end

-- Explosão de faíscas na cor da raridade
function Local.burst(color: Color3, count: number)
  local attachment = Instance.new("Attachment")
  attachment.Parent = basket

  local emitter = Instance.new("ParticleEmitter")
  emitter.Enabled = false
  emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
  emitter.Color = ColorSequence.new(color)
  emitter.LightEmission = 0.8
  emitter.Size = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1.4),
    NumberSequenceKeypoint.new(1, 0),
  })
  emitter.Lifetime = NumberRange.new(0.4, 0.9)
  emitter.Speed = NumberRange.new(12, 28)
  emitter.SpreadAngle = Vector2.new(180, 180)
  emitter.Drag = 3
  emitter.Acceleration = Vector3.new(0, -20, 0)
  emitter.Parent = attachment
  emitter:Emit(count)

  Debris:AddItem(attachment, 1.5)
end

-- Onda de choque: um círculo que cresce e some
function Local.ring(color: Color3, diameter: number)
  local size = diameter * Local.screenScale()
  local billboard = createBillboard(size, size)

  local circle = Instance.new("Frame")
  circle.AnchorPoint = Vector2.new(0.5, 0.5)
  circle.Position = UDim2.fromScale(0.5, 0.5)
  circle.Size = UDim2.fromScale(0.1, 0.1)
  circle.BackgroundTransparency = 1
  circle.Parent = billboard

  local corner = Instance.new("UICorner")
  corner.CornerRadius = UDim.new(1, 0)
  corner.Parent = circle

  local stroke = Instance.new("UIStroke")
  stroke.Color = color
  stroke.Thickness = 8
  stroke.Parent = circle

  local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
  TweenService:Create(circle, info, { Size = UDim2.fromScale(0.95, 0.95) }):Play()
  TweenService:Create(stroke, info, { Thickness = 0, Transparency = 1 }):Play()
  Debris:AddItem(billboard, 0.5)
end

local shakeId = 0

function Local.shake(strength: number)
  local character = player.Character
  local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
  if not humanoid then return end

  shakeId += 1
  local id = shakeId
  task.spawn(function()
    local duration = 0.35
    local elapsed = 0
    -- Um impacto mais novo assume a tremida
    while elapsed < duration and id == shakeId do
      local power = strength * (1 - elapsed / duration)
      humanoid.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 2 * power
      elapsed += task.wait()
    end
    if id == shakeId then humanoid.CameraOffset = Vector3.zero end
  end)
end

function Local.ping(pitch: number)
  local sound = Instance.new("Sound")
  sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
  sound.PlaybackSpeed = pitch
  sound.Parent = SoundService
  sound:Play()
  Debris:AddItem(sound, 2)
end

function Local.createButton(text: string, position: UDim2): TextButton
  local button = Instance.new("TextButton")
  button.Text = text
  button.Position = position
  button.Size = UDim2.fromOffset(120, 36)
  button.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
  button.TextColor3 = Color3.new(1, 1, 1)
  button.Font = Enum.Font.GothamBold
  button.TextSize = 14
  button.Parent = gui
  return button
end

function Local.showText(text: string, color: Color3, height: number)
  local label = Instance.new("TextLabel")
  label.Text = text
  label.TextColor3 = color
  label.TextStrokeTransparency = 0
  label.BackgroundTransparency = 1
  label.Font = Enum.Font.GothamBlack
  label.TextScaled = true
  label.Position = UDim2.fromScale(0.1, height)
  label.Size = UDim2.fromScale(0.8, 0.07)
  label.Parent = gui

  local fade = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.5)
  TweenService:Create(label, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
  Debris:AddItem(label, 2.5)
end

function Local.zoom()
  local camera = Workspace.CurrentCamera
  local info = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)
  -- Não repete enquanto outro zoom está ativo, para não acumular o FOV
  if camera:GetAttribute("Zooming") then return end
  camera:SetAttribute("Zooming", true)

  local tween = TweenService:Create(camera, info, { FieldOfView = camera.FieldOfView - 15 })
  tween.Completed:Once(function()
    camera:SetAttribute("Zooming", false)
  end)
  tween:Play()
end

-- Cutscene única, reaproveitada por todas as raridades: a câmera gira em volta da cesta
function Local.playCutscene(duration: number)
  if stopCutscene then return end

  local camera = Workspace.CurrentCamera
  local previousType = camera.CameraType
  local elapsed = 0
  local connection: RBXScriptConnection

  local function stop()
    connection:Disconnect()
    camera.CameraType = previousType
    skipButton.Visible = false
    stopCutscene = nil
  end

  stopCutscene = stop
  camera.CameraType = Enum.CameraType.Scriptable
  skipButton.Visible = true

  connection = RunService.RenderStepped:Connect(function(dt)
    elapsed += dt
    local angle = elapsed * 0.7
    local offset = Vector3.new(math.cos(angle) * 20, 6, math.sin(angle) * 20)
    camera.CFrame = CFrame.lookAt(basket.Position + offset, basket.Position)

    if elapsed >= duration then stop() end
  end)
end

return Public
