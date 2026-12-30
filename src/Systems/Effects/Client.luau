--!strict
-- Apresentação das cestas: texto, som, brilho e zoom nos efeitos mais raros. O visual da bola é do controller Shoot
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local AnnouncementsConfig = require(ReplicatedStorage:WaitForChild("AnnouncementsConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))

local player = Players.LocalPlayer
local basket: BasePart? = nil -- a cesta do último arremesso

-- `size` é o tamanho do número; `particles`, `ring` e `shake` definem a força do impacto no aro
local NORMAL_STYLE = { color = Color3.new(1, 1, 1), size = 30, particles = 8, ring = 0, shake = 0 }
local STYLES: { [string]: any } = {
  -- Comum com muitas bolas ou sorte alta: entra no total, sem anel nem tremida
  Shiny = { label = "SHINY!", color = Color3.fromRGB(255, 244, 170), pitch = 1, inTotal = true,
    size = 30, particles = 16, ring = 0, shake = 0 },
  Flaming = { label = "FLAMING!", color = Color3.fromRGB(255, 120, 30), pitch = 1.1,
    size = 46, particles = 40, ring = 200, shake = 0.15 },
  Toxic = { label = "TOXIC!", color = Color3.fromRGB(130, 255, 60), pitch = 1.2,
    size = 54, particles = 60, ring = 260, shake = 0.3 },
  Galaxy = { label = "GALAXY!", color = Color3.fromRGB(170, 110, 255), pitch = 1.35,
    size = 64, particles = 90, ring = 320, shake = 0.45 },
  Rainbow = { label = "RAINBOW!", color = Color3.fromRGB(255, 110, 200), pitch = 1.5,
    size = 76, particles = 130, ring = 400, shake = 0.65 },
  Cosmic = { label = "COSMIC!", color = Color3.fromRGB(90, 230, 255), pitch = 1.7,
    size = 88, particles = 180, ring = 480, shake = 0.9 },
}

-- Com muitas bolas, o mesmo efeito sai em quase todo arremesso: dentro deste intervalo ele só entra no total
local REPEAT_INTERVAL = 1.5
local lastPopupAt: { [string]: number } = {}

local Local = {}
local Public = {}

local TOTAL_IDLE = 1.2 -- segundos sem cesta normal até o total sumir

function Public.GetColor(effectName: string): Color3?
  local style = STYLES[effectName]
  return if style then style.color else nil
end

-- Chamado em todo arremesso, no lançamento. `effects` diz quantas bolas saíram com cada efeito; a
-- apresentação é a do mais raro. `flightTime` é quando a bola chega no aro de `target`
function Public.Play(effects: { [string]: number }, amount: number, flightTime: number, target: BasePart)
  basket = target
  local rarest: ShotConfig.Effect? = nil
  for _, effect in ShotConfig.EFFECTS do
    if effects[effect.name] then
      rarest = effect
      break
    end
  end
  local style = if rarest then STYLES[rarest.name] else NORMAL_STYLE
  if not style then return end

  task.delay(flightTime, function()
    local cutscene = rarest ~= nil and rarest.chance <= AnnouncementsConfig.CUTSCENE_CHANCE
    local now = os.clock()
    local repeated = rarest ~= nil and not cutscene
      and now - (lastPopupAt[rarest.name] or -REPEAT_INTERVAL) < REPEAT_INTERVAL
    if not rarest or style.inTotal or repeated then
      Local.addToTotal(amount, style)
      Local.burst(style.color, math.min(style.particles, 16))
      if style.pitch and not repeated then Local.ping(style.pitch) end
      if rarest and not repeated then lastPopupAt[rarest.name] = now end
      return
    end

    lastPopupAt[rarest.name] = now
    Local.popup(style, FormatNumber(amount))
    Local.burst(style.color, style.particles)
    Local.ring(style.color, style.ring)
    Local.shake(style.shake)
    Local.ping(style.pitch)
    if cutscene then Local.zoom() end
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
function Local.popup(style: any, amountText: string)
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
    addLine(style.label, size * 0.6, 0, 0.35)
  end
  addLine(`+{amountText} Shoot`, size, 0.35, 0.65)

  TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
  TweenService:Create(billboard, TweenInfo.new(1.2, Enum.EasingStyle.Quad), {
    StudsOffsetWorldSpace = start + Vector3.new(0, 4, 0),
  }):Play()
  Debris:AddItem(billboard, 1.3)
end

local total = 0
local totalId = 0
local totalBillboard: BillboardGui? = nil
local totalLabel: TextLabel
local totalScale: UIScale

-- Cestas normais, Shiny e efeitos repetidos somam num único número, em vez de um texto por arremesso
function Local.addToTotal(amount: number, style: any)
  local size = NORMAL_STYLE.size * Local.screenScale()
  if not totalBillboard then
    total = 0
    local billboard = createBillboard(size * 12, size * 2)
    billboard.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)

    totalLabel = Instance.new("TextLabel")
    totalLabel.BackgroundTransparency = 1
    totalLabel.Size = UDim2.fromScale(1, 1)
    totalLabel.Font = Enum.Font.FredokaOne
    totalLabel.TextSize = size
    totalLabel.TextColor3 = NORMAL_STYLE.color
    totalLabel.Parent = billboard

    local stroke = Instance.new("UIStroke")
    stroke.Thickness = math.max(2, size / 12)
    stroke.Parent = totalLabel

    totalScale = Instance.new("UIScale")
    totalScale.Parent = totalLabel
    totalBillboard = billboard
  end

  total += amount
  local prefix = if style.label then style.label .. " " else ""
  totalLabel.Text = `{prefix}+{FormatNumber(total)} Shoot`
  totalLabel.TextColor3 = style.color
  totalScale.Scale = 1.25
  TweenService:Create(totalScale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()

  totalId += 1
  local id = totalId
  task.delay(TOTAL_IDLE, function()
    local billboard = totalBillboard
    if id ~= totalId or not billboard then return end
    billboard:Destroy()
    totalBillboard = nil
  end)
end

-- Explosão de faíscas na cor do efeito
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
  if player:GetAttribute("ScreenShakeEnabled") == false then return end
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
  -- Volume ajustável em Settings (o grupo "SFX" fica no SoundService do place)
  sound.SoundGroup = SoundService:FindFirstChild("SFX") :: SoundGroup?
  sound.Parent = SoundService
  sound:Play()
  Debris:AddItem(sound, 2)
end

-- Zoom curto (cerca de 1 s) sem tirar o controle da câmera. Desligável em Settings
function Local.zoom()
  if player:GetAttribute("CutscenesEnabled") == false then return end

  local camera = Workspace.CurrentCamera
  -- Não repete enquanto outro zoom está ativo, para não acumular o FOV
  if camera:GetAttribute("Zooming") then return end
  camera:SetAttribute("Zooming", true)

  local original = camera.FieldOfView
  TweenService:Create(camera, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { FieldOfView = original - 20 }):Play()
  task.delay(0.65, function()
    local back = TweenService:Create(camera, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { FieldOfView = original })
    back.Completed:Once(function()
      camera:SetAttribute("Zooming", false)
    end)
    back:Play()
  end)
end

return Public
