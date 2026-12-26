--!strict
-- Preenche os boards de ranking. O visual fica no Studio, em StarterGui.SurfaceGuis.<Key>.Frame:
--   List (ScrollingFrame) com Row (modelo de linha: Rank, Avatar, PlayerName, Value)
--   You (a linha do próprio jogador, com as mesmas peças)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("LeaderboardConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local LeaderboardEvent = RemoteManager.GetEvent("LeaderboardEvent")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local GUI_TIMEOUT = 15
-- Ouro, prata e bronze
local TOP_COLORS = { Color3.fromRGB(255, 205, 60), Color3.fromRGB(214, 224, 240), Color3.fromRGB(236, 150, 88) }
local TOP_BACKGROUNDS = { Color3.fromRGB(116, 84, 14), Color3.fromRGB(88, 98, 122), Color3.fromRGB(104, 56, 28) }

type View = { list: Instance, template: any, you: any, rows: { any } }

local views: { [string]: View } = {}
local rankings: { [string]: { LeaderboardConfig.Entry } } = {}

local Local = {}
local Public = {}

function Public.Init()
  LeaderboardEvent.OnClientEvent:Connect(function(received)
    rankings = received
    for _, board in LeaderboardConfig.Boards do
      Local.render(board)
    end
  end)
end

function Public.Start()
  local surfaceGuis = PlayerGui:WaitForChild("SurfaceGuis")
  for _, board in LeaderboardConfig.Boards do
    task.spawn(Local.bind, board, surfaceGuis)
  end
  LeaderboardEvent:FireServer()
end

function Local.bind(board: LeaderboardConfig.Board, surfaceGuis: Instance)
  local gui = surfaceGuis:WaitForChild(board.Key, GUI_TIMEOUT)
  if not gui then
    warn(`Leaderboard: falta o SurfaceGui "{board.Key}" em SurfaceGuis`)
    return
  end

  local frame = gui:WaitForChild("Frame")
  local list = frame:WaitForChild("List")
  local template = list:WaitForChild("Row") :: any
  template.Visible = false
  views[board.Key] = { list = list, template = template, you = frame:WaitForChild("You"), rows = {} }

  player:GetAttributeChangedSignal(board.Field):Connect(function()
    Local.renderYou(board)
  end)
  Local.render(board)
end

local function formatValue(value: number, format: string): string
  if format == "Time" then
    local minutes = value // 60
    if minutes < 60 then return `{minutes}m` end
    return `{FormatNumber(minutes // 60)}h {minutes % 60}m`
  elseif format == "Robux" then
    return "R$ " .. FormatNumber(value)
  end
  return FormatNumber(value)
end

local function fill(row: any, rank: number?, userId: number, name: string, value: string)
  row.Rank.Text = if not rank then "-" elseif rank <= 3 then "#" .. rank else tostring(rank)
  row.Rank.TextColor3 = (rank and TOP_COLORS[rank]) or Color3.new(1, 1, 1)
  row.Avatar.Image = `rbxthumb://type=AvatarHeadShot&id={userId}&w=48&h=48`
  row.PlayerName.Text = name
  row.Value.Text = value
end

function Local.render(board: LeaderboardConfig.Board)
  local view = views[board.Key]
  if not view then return end

  local entries = rankings[board.Key] or {}
  for index, entry in entries do
    local row = view.rows[index]
    if not row then
      row = view.template:Clone()
      row.Name = "Entry" .. index
      row.LayoutOrder = index
      if TOP_BACKGROUNDS[index] then row.BackgroundColor3 = TOP_BACKGROUNDS[index] end
      row.Parent = view.list
      view.rows[index] = row
    end
    fill(row, index, entry.UserId, entry.Name, formatValue(entry.Value, board.Format))
    row.Visible = true
  end
  for index = #entries + 1, #view.rows do
    view.rows[index].Visible = false
  end

  Local.renderYou(board)
end

-- O valor é o do momento; a posição é a do último ranking recebido
function Local.renderYou(board: LeaderboardConfig.Board)
  local view = views[board.Key]
  if not view then return end

  local rank: number? = nil
  for index, entry in rankings[board.Key] or {} do
    if entry.UserId == player.UserId then
      rank = index
      break
    end
  end
  local value = (player:GetAttribute(board.Field) or 0) :: number
  fill(view.you, rank, player.UserId, "You", formatValue(value, board.Format))
end

return Public
