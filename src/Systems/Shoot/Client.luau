--!strict
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))
local BallsConfig = require(ReplicatedStorage:WaitForChild("BallsConfig"))
local BallPath = require(ReplicatedStorage:WaitForChild("BallPath"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local ShootRejectedEvent = RemoteManager.GetEvent("ShootRejectedEvent")
local player = Players.LocalPlayer

-- Procurados no Start: se faltarem no mapa, os outros controllers carregam mesmo assim
local ball: BasePart
local visuals: any = nil
local ready = false

local Local = {}
local Public = {}

local cooldown = ShotConfig.COOLDOWN
local nextShotAt = 0
local VISUALS_TIMEOUT = 10
local AUTO_SHOOT_INTERVAL = 0.05 -- só a frequência da checagem; quem limita o ritmo é o cooldown

function Public.Init()
  ShootEvent.OnClientEvent:Connect(Local.Shoot)
  ShootRejectedEvent.OnClientEvent:Connect(Local.onRejected)
end

function Public.Start()
  ball = Workspace:WaitForChild("Ball") :: BasePart
  Workspace:WaitForChild("Basket")
  visuals = ReplicatedStorage:WaitForChild("BallVisuals", VISUALS_TIMEOUT)
  if not visuals then warn("Shoot: falta ReplicatedStorage.BallVisuals; as bolas saem sem cor e sem efeito") end
  ready = true

  UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
    if gameProcessedEvent then return end

    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
      Local.tryShoot()
    end
  end)

  -- Auto Shoot: o servidor escreve AutoShootUnlocked quando o nó da UpgradeTree é comprado; o jogador pode
  -- desligar em Settings
  while true do
    if player:GetAttribute("AutoShootUnlocked") == true and player:GetAttribute("AutoShootEnabled") ~= false then
      Local.tryShoot()
    end
    task.wait(AUTO_SHOOT_INTERVAL)
  end
end

function Local.tryShoot()
  if os.clock() < nextShotAt or not Local.onZone(player) then return end
  nextShotAt = os.clock() + cooldown
  ShootEvent:FireServer()
end

function Local.onZone(player: Player): boolean
  local character = player.Character
  if not character then return false end
  
  local HumanoidRootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart
  if not HumanoidRootPart then return false end

  local playerPos = HumanoidRootPart.Position

  return ShotConfig.GetLayer(playerPos) ~= nil
end

-- O servidor recusou o arremesso por estar cedo: alinha o cooldown local com o dele
function Local.onRejected(retryAfter: number)
  if type(retryAfter) ~= "number" then return end
  nextShotAt = os.clock() + retryAfter
end

function Local.Shoot(
  playerPos: Vector3, balls: number, serverCooldown: number, effects: { [string]: number }, amount: number, ballName: string
)
  cooldown = serverCooldown
  if not ready then return end
  local basket = ShotConfig.GetBasket(ShotConfig.GetLayer(playerPos) or 1)
  if not basket then return end
  local basketPos = basket.Position

  local _, flightTime = ShotConfig.GetFlightTimes(playerPos.Y, basketPos.Y)
  Effects.Play(effects, amount, flightTime, basket)

  local toBasket = Vector3.new(basketPos.X - playerPos.X, 0, basketPos.Z - playerPos.Z)
  local forward = if toBasket.Magnitude > 0 then toBasket.Unit else Vector3.zAxis
  local side = forward:Cross(Vector3.yAxis)

  -- "Fewer balls" em Settings, para celulares mais fracos
  local perShot = if player:GetAttribute("FewerBalls") == true then 2 else BallPath.MAX_VISIBLE_PER_SHOT
  local visible = math.min(balls, perShot)
  local shown = Local.pickVisible(effects, visible)
  for i = 1, visible do
    local path = BallPath.Plan(i, visible)
    task.delay(path.delay, Local.launchBall, playerPos, basketPos, side, path, flightTime, ballName, shown[i])
  end
end

-- Efeitos das bolas desenhadas, os mais raros primeiro: uma de cada e depois as repetidas. O resto sai normal
function Local.pickVisible(effects: { [string]: number }, visible: number): { string }
  local shown = {}
  for _, effect in ShotConfig.EFFECTS do
    if effects[effect.name] and #shown < visible then table.insert(shown, effect.name) end
  end
  for _, effect in ShotConfig.EFFECTS do
    for _ = 2, math.min(effects[effect.name] or 0, visible) do
      if #shown >= visible then return shown end
      table.insert(shown, effect.name)
    end
  end
  return shown
end

-- Bola só de efeito, sem pagamento: usada pelas máquinas de arremesso
function Public.LaunchBall(startPos: Vector3, basket: BasePart)
  if not ready then return end
  local basketPos = basket.Position
  local _, flightTime = ShotConfig.GetFlightTimes(startPos.Y, basketPos.Y)
  local side = (basketPos - startPos).Unit:Cross(Vector3.yAxis).Unit
  Local.launchBall(startPos, basketPos, side, BallPath.Plan(1, 1), flightTime,
    (player:GetAttribute("Ball") or BallsConfig.DEFAULT) :: string)
end

local SPIN = 9 -- radianos por segundo, para trás
local DROP_TIME = 0.2 -- queda pela rede depois de passar no aro
local ballsInAir = 0

-- Modelo de cada bola, em ReplicatedStorage.BallVisuals.Balls (feito no Studio). A Classic é a do Workspace
function Local.getTemplate(ballName: string): BasePart
  local template = visuals and visuals:FindFirstChild("Balls") and visuals.Balls:FindFirstChild(ballName)
  return if template and template:IsA("BasePart") then template else ball
end

-- Copia para a bola tudo o que está em BallVisuals.Effects.<efeito> (partículas, luz...). O rastro só
-- aparece com efeito, na cor do atributo TrailColor (ColorSequence) da pasta
function Local.applyEffect(b: BasePart, effectName: string?)
  local effect = effectName and visuals and visuals:FindFirstChild("Effects")
    and visuals.Effects:FindFirstChild(effectName)
  local color = effect and effect:GetAttribute("TrailColor")
  for _, trail in b:GetDescendants() do
    if not trail:IsA("Trail") then continue end
    if not color then
      trail:Destroy()
      continue
    end
    trail.Lifetime = 0.18
    trail.Color = color
    trail.Transparency = NumberSequence.new(0.35, 1)
    trail.WidthScale = NumberSequence.new(0.6, 0)
    trail.LightEmission = 0.6
  end
  if not effect then return end
  for _, piece in effect:GetChildren() do
    piece:Clone().Parent = b
  end
end

function Local.launchBall(
  startPos: Vector3, basketPos: Vector3, side: Vector3, path: BallPath.Ball, flightTime: number,
  ballName: string, effectName: string?
)
  -- Bolas com efeito têm uma folga no limite, para não sumirem atrás das normais
  local limit = BallPath.MAX_VISIBLE + if effectName then BallPath.EFFECT_EXTRA else 0
  if ballsInAir >= limit then return end
  ballsInAir += 1

  local template = Local.getTemplate(ballName)
  local b = template:Clone()
  -- Bola só de efeito: sem sombra e sem toque, que custam desempenho
  b.CastShadow = false
  b.CanTouch = false
  Local.applyEffect(b, effectName)
  b.Destroying:Once(function()
    ballsInAir -= 1
  end)
  b.Anchored = true
  b.CanCollide = false
  b.CanQuery = false
  b.Position = startPos + side * BallPath.Side(0, path, template.Size.X)
  b.Parent = Workspace
  Debris:AddItem(b, flightTime + DROP_TIME + 0.5)

  local peakY = math.max(basketPos.Y + ShotConfig.ARC_HEIGHT + path.extraArc, startPos.Y)
  local elapsed = 0

  task.spawn(function()
    while elapsed < flightTime do
      elapsed += task.wait()
      local u = math.min(elapsed / flightTime, 1)

      local flat = startPos:Lerp(basketPos, u) + side * BallPath.Side(u, path, template.Size.X)
      local y = BallPath.Height(u, startPos.Y, basketPos.Y, peakY)
      b.CFrame = CFrame.new(flat.X, y, flat.Z) * CFrame.fromAxisAngle(side, elapsed * SPIN) * template.CFrame.Rotation
    end

    local dropped = 0
    while dropped < DROP_TIME do
      dropped += task.wait()
      b.Position = basketPos - Vector3.new(0, 20 * dropped * dropped + 8 * dropped, 0)
    end
    b:Destroy()
  end)
end

return Public