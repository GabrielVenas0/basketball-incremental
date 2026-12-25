--!strict
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))
local BallPath = require(ReplicatedStorage:WaitForChild("BallPath"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local ShootRejectedEvent = RemoteManager.GetEvent("ShootRejectedEvent")
local player = Players.LocalPlayer

local ball = Workspace:WaitForChild("Ball") :: BasePart
local basket = Workspace:WaitForChild("Basket") :: BasePart

local basketPos = basket.Position

local Local = {}
local Public = {}

local cooldown = ShotConfig.COOLDOWN
local nextShotAt = 0

function Public.Init()
  ShootEvent.OnClientEvent:Connect(Local.Shoot)
  ShootRejectedEvent.OnClientEvent:Connect(Local.onRejected)
end

function Public.Start()
  UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
    if gameProcessedEvent then return end

    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
      if os.clock() >= nextShotAt and Local.onZone(player) then
        nextShotAt = os.clock() + cooldown
        ShootEvent:FireServer()
      end
    end
  end)
end 

function Local.onZone(player: Player): boolean
  local character = player.Character
  if not character then return false end
  
  local HumanoidRootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart
  if not HumanoidRootPart then return false end

  local playerPos = HumanoidRootPart.Position

  return ShotConfig.IsInShootZone(playerPos)
end

-- O servidor recusou o arremesso por estar cedo: alinha o cooldown local com o dele
function Local.onRejected(retryAfter: number)
  if type(retryAfter) ~= "number" then return end
  nextShotAt = os.clock() + retryAfter
end

function Local.Shoot(playerPos: Vector3, balls: number, serverCooldown: number, rarity: string?, amount: number, isGift: boolean)
  cooldown = serverCooldown

  local _, flightTime = ShotConfig.GetFlightTimes(playerPos.Y, basketPos.Y)
  Effects.Play(rarity, FormatNumber(amount), isGift, flightTime)

  local toBasket = Vector3.new(basketPos.X - playerPos.X, 0, basketPos.Z - playerPos.Z)
  local forward = if toBasket.Magnitude > 0 then toBasket.Unit else Vector3.zAxis
  local side = forward:Cross(Vector3.yAxis)

  for i = 1, balls do
    local path = BallPath.Plan(i, balls)
    task.delay(path.delay, Local.launchBall, playerPos, side, path, flightTime)
  end
end

local SPIN = 9 -- radianos por segundo, para trás
local DROP_TIME = 0.2 -- queda pela rede depois de passar no aro

function Local.launchBall(startPos: Vector3, side: Vector3, path: BallPath.Ball, flightTime: number)
  local b = ball:Clone()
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