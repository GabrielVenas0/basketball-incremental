--!strict
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))
local BallPath = require(ReplicatedStorage:WaitForChild("BallPath"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local ShootRejectedEvent = RemoteManager.GetEvent("ShootRejectedEvent")
local player = Players.LocalPlayer

-- Procurados no Start: se faltarem no mapa, os outros controllers carregam mesmo assim
local ball: BasePart
local ready = false

local Local = {}
local Public = {}

local cooldown = ShotConfig.COOLDOWN
local nextShotAt = 0
local AUTO_SHOOT_INTERVAL = 0.05 -- só a frequência da checagem; quem limita o ritmo é o cooldown

function Public.Init()
  ShootEvent.OnClientEvent:Connect(Local.Shoot)
  ShootRejectedEvent.OnClientEvent:Connect(Local.onRejected)
end

function Public.Start()
  ball = Workspace:WaitForChild("Ball") :: BasePart
  Workspace:WaitForChild("Basket")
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

function Local.Shoot(playerPos: Vector3, balls: number, serverCooldown: number, rarity: string?, amount: number)
  cooldown = serverCooldown
  if not ready then return end
  local basket = ShotConfig.GetBasket(ShotConfig.GetLayer(playerPos) or 1)
  if not basket then return end
  local basketPos = basket.Position

  local _, flightTime = ShotConfig.GetFlightTimes(playerPos.Y, basketPos.Y)
  Effects.Play(rarity, amount, flightTime, basket)

  local toBasket = Vector3.new(basketPos.X - playerPos.X, 0, basketPos.Z - playerPos.Z)
  local forward = if toBasket.Magnitude > 0 then toBasket.Unit else Vector3.zAxis
  local side = forward:Cross(Vector3.yAxis)

  -- "Fewer balls" em Settings, para celulares mais fracos
  local perShot = if player:GetAttribute("FewerBalls") == true then 2 else BallPath.MAX_VISIBLE_PER_SHOT
  local visible = math.min(balls, perShot)
  for i = 1, visible do
    local path = BallPath.Plan(i, visible)
    task.delay(path.delay, Local.launchBall, playerPos, basketPos, side, path, flightTime, rarity ~= nil and rarity ~= "Perfeita")
  end
end

-- Bola só de efeito, sem pagamento: usada pelas máquinas de arremesso
function Public.LaunchBall(startPos: Vector3, basket: BasePart)
  if not ready then return end
  local basketPos = basket.Position
  local _, flightTime = ShotConfig.GetFlightTimes(startPos.Y, basketPos.Y)
  local side = (basketPos - startPos).Unit:Cross(Vector3.yAxis).Unit
  Local.launchBall(startPos, basketPos, side, BallPath.Plan(1, 1), flightTime, false)
end

local SPIN = 9 -- radianos por segundo, para trás
local DROP_TIME = 0.2 -- queda pela rede depois de passar no aro
local TRAIL_COLOR = Color3.fromRGB(255, 140, 40)

local ballsInAir = 0

-- O rastro só aparece nas cestas raras: curto e fino
function Local.styleTrail(b: BasePart, rare: boolean)
  for _, trail in b:GetDescendants() do
    if not trail:IsA("Trail") then continue end
    if not rare then
      trail:Destroy()
      continue
    end
    trail.Lifetime = 0.18
    trail.Color = ColorSequence.new(TRAIL_COLOR)
    trail.Transparency = NumberSequence.new(0.35, 1)
    trail.WidthScale = NumberSequence.new(0.6, 0)
    trail.LightEmission = 0.6
  end
end

function Local.launchBall(
  startPos: Vector3, basketPos: Vector3, side: Vector3, path: BallPath.Ball, flightTime: number, rare: boolean
)
  if ballsInAir >= BallPath.MAX_VISIBLE then return end
  ballsInAir += 1

  local b = ball:Clone()
  -- Bola só de efeito: sem sombra e sem toque, que custam desempenho
  b.CastShadow = false
  b.CanTouch = false
  Local.styleTrail(b, rare)
  b.Destroying:Once(function()
    ballsInAir -= 1
  end)
  b.Anchored = true
  b.CanCollide = false
  b.CanQuery = false
  b.Position = startPos + side * BallPath.Side(0, path, ball.Size.X)
  b.Parent = Workspace
  Debris:AddItem(b, flightTime + DROP_TIME + 0.5)

  local peakY = math.max(basketPos.Y + ShotConfig.ARC_HEIGHT + path.extraArc, startPos.Y)
  local elapsed = 0

  task.spawn(function()
    while elapsed < flightTime do
      elapsed += task.wait()
      local u = math.min(elapsed / flightTime, 1)

      local flat = startPos:Lerp(basketPos, u) + side * BallPath.Side(u, path, ball.Size.X)
      local y = BallPath.Height(u, startPos.Y, basketPos.Y, peakY)
      b.CFrame = CFrame.new(flat.X, y, flat.Z) * CFrame.fromAxisAngle(side, elapsed * SPIN) * ball.CFrame.Rotation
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