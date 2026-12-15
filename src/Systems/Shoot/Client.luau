--!strict
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local ShootRejectedEvent = RemoteManager.GetEvent("ShootRejectedEvent")
local player = Players.LocalPlayer

local ShootZone = Workspace:WaitForChild("ShootZone") :: BasePart
local ball = Workspace:WaitForChild("Ball") :: BasePart
local basket = Workspace:WaitForChild("Basket") :: BasePart

local zonePos = ShootZone.Position
local zoneSize = ShootZone.Size
local basketPos = basket.Position

local Local = {}
local Public = {}

local cooldown = ShotConfig.COOLDOWN
local nextShotAt = 0
local g = ShotConfig.GRAVITY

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

  local insideX = math.abs(playerPos.X - zonePos.X) <= (zoneSize.X / 2)
  local insideY = math.abs(playerPos.Y - zonePos.Y) <= (zoneSize.Y / 2)
  local insideZ = math.abs(playerPos.Z - zonePos.Z) <= (zoneSize.Z / 2)
  
  return insideX and insideY and insideZ
end

-- O servidor recusou o arremesso por estar cedo: alinha o cooldown local com o dele
function Local.onRejected(retryAfter: number)
  if type(retryAfter) ~= "number" then return end
  nextShotAt = os.clock() + retryAfter
end

function Local.Shoot(playerPos: Vector3, balls: number, serverCooldown: number, rarity: string?, amount: number, isGift: boolean)
  cooldown = serverCooldown

  if rarity then
    local _, flightTime = ShotConfig.GetFlightTimes(playerPos.Y, basketPos.Y)
    Effects.Play(rarity, FormatNumber(amount), isGift, flightTime)
  end

  -- Espalha as bolas lado a lado; todas chegam juntas na cesta
  for i = 1, balls do
    local offset = (i - (balls + 1) / 2) * ball.Size.X
    local toBasket = Vector3.new(basketPos.X - playerPos.X, 0, basketPos.Z - playerPos.Z)
    local side = if toBasket.Magnitude > 0 then toBasket.Unit:Cross(Vector3.yAxis) else Vector3.xAxis

    Local.launchBall(playerPos + side * offset)
  end
end

function Local.launchBall(startPos: Vector3)
  local b = ball:Clone()
  b.Position = startPos
  b.Anchored = true
  b.CanCollide = false
  b.Parent = Workspace
  
  local initalPos = b.Position
  local riseTime, maxTime = ShotConfig.GetFlightTimes(initalPos.Y, basketPos.Y)
  Debris:AddItem(b, (maxTime + 0.5))
  
  local vx = (basketPos.X - b.Position.X) / maxTime
  local vz = (basketPos.Z - b.Position.Z) / maxTime
  local vy0 = g * riseTime
  
  local t = 0
  local flying = true
  
  task.spawn(function()
    while flying do
      local dt = task.wait()
      
      t = t + dt
      if t >= maxTime then
        t = maxTime
        flying = false
      end
      
      local x = initalPos.X + (vx * t)
      local z = initalPos.Z + (vz * t)
      local y = initalPos.Y + (vy0 * t) - (0.5 * g * (t^2))
      
      b.Position = Vector3.new(x, y, z)
    end  
  end)
end

return Public