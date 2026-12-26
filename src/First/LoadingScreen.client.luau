--!strict
-- Tela de carregamento: cobre o jogo até o mapa, as imagens e o perfil do jogador estarem prontos
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local BALL_IMAGE = "rbxassetid://129145941132925"
local MIN_TIME = 1.5
local MAX_TIME = 20 -- depois disso entra assim mesmo
local ORANGE = Color3.fromRGB(255, 140, 45)
local TIPS = {
  "Rebirth resets your Shoot, but Rebirth Upgrades stay forever!",
  "Come back every day for Daily Rewards!",
  "Stay in the game to unlock Playtime Rewards!",
  "Energy Drinks stack time. Drink up before a big Rebirth!",
}

local player = Players.LocalPlayer
local startedAt = os.clock()

local function create(className: string, props: { [string]: any }, parent: Instance?): any
  local instance = Instance.new(className)
  for key, value in props do
    (instance :: any)[key] = value
  end
  instance.Parent = parent
  return instance
end

local gui = create("ScreenGui", {
  Name = "LoadingScreen",
  DisplayOrder = 1000,
  IgnoreGuiInset = true,
  ResetOnSpawn = false,
})
-- CanvasGroup: a saída apaga tudo junto. Active segura os cliques, para não arremessar por trás
local root = create("CanvasGroup", {
  Size = UDim2.fromScale(1, 1),
  BackgroundColor3 = Color3.fromRGB(13, 19, 44),
  BorderSizePixel = 0,
  Active = true,
}, gui)

local function addText(text: string, y: number, height: number, color: Color3): TextLabel
  return create("TextLabel", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, y),
    Size = UDim2.fromScale(0.86, height),
    BackgroundTransparency = 1,
    Font = Enum.Font.FredokaOne,
    Text = text,
    TextColor3 = color,
    TextScaled = true,
  }, root)
end

local ball = create("ImageLabel", {
  AnchorPoint = Vector2.new(0.5, 0.5),
  Position = UDim2.fromScale(0.5, 0.3),
  Size = UDim2.fromScale(0.24, 0.24),
  SizeConstraint = Enum.SizeConstraint.RelativeYY,
  BackgroundTransparency = 1,
  Image = BALL_IMAGE,
}, root)
addText("BASKETBALL INCREMENTAL", 0.54, 0.1, ORANGE)
local status = addText("Loading...", 0.7, 0.04, Color3.new(1, 1, 1))
addText(TIPS[math.random(#TIPS)], 0.88, 0.04, Color3.fromRGB(172, 186, 230))

local bar = create("Frame", {
  AnchorPoint = Vector2.new(0.5, 0.5),
  Position = UDim2.fromScale(0.5, 0.64),
  Size = UDim2.fromScale(0.4, 0.03),
  BackgroundColor3 = Color3.fromRGB(31, 41, 82),
}, root)
create("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = ORANGE }, bar)
create("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local spin = RunService.RenderStepped:Connect(function()
  local t = os.clock() - startedAt
  ball.Rotation = t * 140 % 360
  ball.Position = UDim2.fromScale(0.5, 0.33 - math.abs(math.sin(t * 3.2)) * 0.09)
end)

local function setProgress(value: number)
  TweenService:Create(fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(value, 1) }):Play()
end

-- Espera a condição, sem passar do tempo máximo total
local function waitFor(condition: () -> boolean)
  while not condition() and os.clock() - startedAt < MAX_TIME do
    task.wait(0.1)
  end
end

setProgress(0.1)
waitFor(function()
  return game:IsLoaded()
end)
setProgress(0.35)

local images = {}
for _, instance in StarterGui:GetDescendants() do
  if (instance:IsA("ImageLabel") or instance:IsA("ImageButton")) and instance.Image ~= "" then
    table.insert(images, instance)
  end
end
local loaded = 0
local preloaded = #images == 0
task.spawn(function()
  if not preloaded then
    ContentProvider:PreloadAsync(images, function()
      loaded += 1
      setProgress(0.35 + 0.45 * math.min(loaded / #images, 1))
    end)
  end
  preloaded = true
end)
waitFor(function()
  return preloaded
end)

-- ShotCount é publicado quando o servidor termina de carregar o perfil
status.Text = "Loading your stats..."
setProgress(0.85)
waitFor(function()
  return player:GetAttribute("ShotCount") ~= nil and player.Character ~= nil
end)
setProgress(1)
task.wait(math.max(0.3, MIN_TIME - (os.clock() - startedAt)))

local fade = TweenService:Create(root, TweenInfo.new(0.4), { GroupTransparency = 1 })
fade:Play()
fade.Completed:Wait()
spin:Disconnect()
gui:Destroy()
