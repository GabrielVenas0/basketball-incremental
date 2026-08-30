--!strict
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local BasketEvent = RemoteManager.GetEvent("BasketEvent")
local player = Players.LocalPlayer

local ShootZone = Workspace:WaitForChild("ShootZone") :: BasePart
local ball = Workspace:WaitForChild("Ball") :: BasePart
local basket = Workspace:WaitForChild("Basket") :: BasePart

local zonePos = ShootZone.Position
local zoneSize = ShootZone.Size
local basketPos = basket.Position

local Local = {}
local Public = {}

local debounce = false
local g = 15

function Public.Init()
  ShootEvent.OnClientEvent:Connect(Local.Shoot)
end

function Public.Start()
  UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
    if gameProcessedEvent then return end

    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
      if not debounce then
        debounce = true

        if Local.onZone(player) then
          ShootEvent:FireServer(player)
        end
        debounce = false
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

function Local.Shoot(playerPos: Vector3)
  local b = ball:Clone()
  b.Position = playerPos
  b.Anchored = true
  b.CanCollide = false
  b.Parent = Workspace
  
  local initalPos = b.Position
  local max_height = basketPos.Y + 15
  
  local riseTime = math.sqrt((2 * (max_height - b.Position.Y)) / g)
  local descentTime = math.sqrt((2 * (max_height - basketPos.Y)) / g)
  local maxTime = riseTime + descentTime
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
        BasketEvent:FireServer(player)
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