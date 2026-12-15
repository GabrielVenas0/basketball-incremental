--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))

local UpgradeEvent = RemoteManager.GetEvent("UpgradeEvent")
local UpgradeSyncEvent = RemoteManager.GetEvent("UpgradeSyncEvent")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local Frame = PlayerGui:WaitForChild("SurfaceGuis"):WaitForChild("ShootUpgrades"):WaitForChild("Frame")

local Local = {}
local Public = {}

local UPGRADE_BUTTON_TAG = "Upgrade_Button"
local UpgradeButtons = CollectionService:GetTagged(UPGRADE_BUTTON_TAG)
local cooldownButtons = {}

function Public.Init()
  for _, button in ipairs(UpgradeButtons) do
    local UpgradeName = button.Parent.Name

    button.MouseButton1Click:Connect(function()
      if cooldownButtons[button] then return end
      cooldownButtons[button] = true

      if button.Name == "Buy" then
        UpgradeEvent:FireServer(UpgradeName, false)
      else
        UpgradeEvent:FireServer(UpgradeName, true)
      end

      cooldownButtons[button] = false
    end)
  end

  UpgradeEvent.OnClientEvent:Connect(Local.updateUpgradeUI)
  UpgradeSyncEvent:FireServer()
end

function Local.updateUpgradeUI(Upgrade: {Name: string, Level: number, MaxLevel: number, Buff: number, Cost: number, Maxed: boolean})
  for _, frame in ipairs(Frame:GetChildren()) do
    if frame.Name == Upgrade.Name then
      local LevelLabel = frame:FindFirstChild("Level")
      local CostLabel = frame:FindFirstChild("Cost")

      if Upgrade.Maxed then
        LevelLabel.Text = "MAXED"
        CostLabel.Text = "MAXED"
        frame:FindFirstChild("CurrentBuff").Text = tostring(Upgrade.Buff)
        for _, button in ipairs(UpgradeButtons) do
          if button.Parent == frame then
            button.Active = false
            button.Visible = false
          end
        end

        return
      end

      -- Depois de um Rebirth o upgrade deixa de estar no máximo: os botões voltam
      for _, button in ipairs(UpgradeButtons) do
        if button.Parent == frame then
          button.Active = true
          button.Visible = true
        end
      end

      LevelLabel.Text = "Level: " .. tostring(Upgrade.Level) .. "/" .. tostring(Upgrade.MaxLevel)
      CostLabel.Text = "Cost: " .. FormatNumber(Upgrade.Cost)
      frame:FindFirstChild("CurrentBuff").Text = tostring(Upgrade.Buff)
    end
  end
end

return Public