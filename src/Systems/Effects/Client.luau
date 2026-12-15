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

local STYLES = {
  Perfeita = { label = "PERFEITA!", color = Color3.fromRGB(90, 220, 255), pitch = 1 },
  Epica = { label = "ÉPICA!", color = Color3.fromRGB(190, 110, 255), pitch = 1.2, zoom = true },
  Lendaria = { label = "LENDÁRIA!", color = Color3.fromRGB(255, 190, 40), pitch = 1.4, cutscene = true },
  Mitica = { label = "MÍTICA!", color = Color3.fromRGB(255, 70, 90), pitch = 1.6, cutscene = true },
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

  skipButton = Local.createButton("Pular", UDim2.new(0.5, -60, 0.82, 0))
  skipButton.Visible = false
  skipButton.Activated:Connect(function()
    if stopCutscene then stopCutscene() end
  end)

  local toggle = Local.createButton("Cutscenes: on", UDim2.new(1, -132, 0.5, 0))
  toggle.Activated:Connect(function()
    cutscenesEnabled = not cutscenesEnabled
    toggle.Text = if cutscenesEnabled then "Cutscenes: on" else "Cutscenes: off"
    if not cutscenesEnabled and stopCutscene then stopCutscene() end
  end)

  RareAnnounceEvent.OnClientEvent:Connect(function(name: string)
    Local.showText(`{name} fez uma cesta MÍTICA!`, STYLES.Mitica.color, 0.12)
  end)
end

-- Chamado no lançamento da bola; `flightTime` é quando ela chega na cesta
function Public.Play(rarity: string, amountText: string, isGift: boolean, flightTime: number)
  local style = STYLES[rarity]
  if not style then return end

  if style.cutscene and cutscenesEnabled then
    Local.playCutscene(math.clamp(flightTime + 0.5, 2, 4))
  end

  task.delay(flightTime, function()
    local prefix = if isGift then "Presente de boas-vindas! " else ""
    Local.showText(`{prefix}{style.label} +{amountText}`, style.color, 0.25)
    Local.glow(style.color, style.pitch)
    if style.zoom then Local.zoom() end
  end)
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

function Local.glow(color: Color3, pitch: number)
  local light = Instance.new("PointLight")
  light.Color = color
  light.Brightness = 5
  light.Range = 20
  light.Parent = basket

  local sparkles = Instance.new("Sparkles")
  sparkles.SparkleColor = color
  sparkles.Parent = basket

  Debris:AddItem(light, 1.5)
  Debris:AddItem(sparkles, 1.5)

  local sound = Instance.new("Sound")
  sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
  sound.PlaybackSpeed = pitch
  sound.Parent = SoundService
  sound:Play()
  Debris:AddItem(sound, 2)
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
