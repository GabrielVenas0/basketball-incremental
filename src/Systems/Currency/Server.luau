--!strict
local ServerScriptService = game:GetService("ServerScriptService")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)

local Local = {}
local Public = {}

function Public.Init()

end

-- Shoot fica em data.leaderstats e é espelhado no leaderstats do jogador.
-- Rebirths fica em data.Rebirths e é espelhado no atributo "Rebirths" (a UI lê dele).
function Local.read(data: any, currency: string): number
  if currency == "Rebirths" then return data.Rebirths end
  return data.leaderstats[currency]
end

function Local.write(player: Player, data: any, currency: string, value: number)
  if currency == "Rebirths" then
    data.Rebirths = value
    player:SetAttribute("Rebirths", value)
    return
  end

  data.leaderstats[currency] = value
  local leaderstats = player:FindFirstChild("leaderstats")
  if leaderstats then
    local lsCurrency = leaderstats:FindFirstChild(currency) :: NumberValue
    if lsCurrency then
      lsCurrency.Value = value
    end
  end
end

function Public.Get(player: Player, currency: string): number
  local data = DataStoreManager.GetData(player)
  if not data then return 0 end

  return Local.read(data, currency)
end

function Public.Add(player: Player, currency: string, amount: number)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  Local.write(player, data, currency, Local.read(data, currency) + amount)
  if currency == "Shoot" then
    DataStoreManager.AddLifetime(player, "TotalShoot", amount)
  end
end

function Public.Remove(player: Player, currency: string, amount: number)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  Local.write(player, data, currency, Local.read(data, currency) - amount)
end

return Public
