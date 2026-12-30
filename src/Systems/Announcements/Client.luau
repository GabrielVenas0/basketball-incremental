--!strict
-- Avisos de efeitos raros no chat. Desligáveis em Settings (atributo AnnouncementsEnabled)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local AnnouncementsEvent = RemoteManager.GetEvent("AnnouncementsEvent")
local player = Players.LocalPlayer

local CHANNEL_TIMEOUT = 10

local Local = {}
local Public = {}

function Public.Init()
  AnnouncementsEvent.OnClientEvent:Connect(Local.show)
end

function Local.show(name: string, effectName: string, isGlobal: boolean)
  if player:GetAttribute("AnnouncementsEnabled") == false then return end
  local color = Effects.GetColor(effectName)
  if not color then return end

  local channels = TextChatService:WaitForChild("TextChannels", CHANNEL_TIMEOUT)
  local channel = channels and channels:WaitForChild("RBXGeneral", CHANNEL_TIMEOUT)
  if not channel or not channel:IsA("TextChannel") then
    warn("Announcements: falta o canal RBXGeneral no TextChatService")
    return
  end
  local prefix = if isGlobal then "[Global] " else ""
  channel:DisplaySystemMessage(
    `<font color="#{color:ToHex()}"><b>{prefix}{Local.escape(name)} scored a {string.upper(effectName)} ball!</b></font>`
  )
end

-- O chat usa rich text: o nome não pode abrir uma marcação
function Local.escape(text: string): string
  local escaped = string.gsub(text, "[&<>\"']", {
    ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;",
  })
  return escaped
end

return Public
