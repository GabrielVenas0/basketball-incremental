--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Currency = require(ServerScriptService.Services.Currency)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)
local MonetizationConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("MonetizationConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Bidirecional, como o UpgradeSyncEvent: o cliente pede o estado, o servidor responde (e reenvia a cada mudança)
local SyncEvent = RemoteManager.GetEvent("MonetizationSyncEvent")
local PromptEvent = RemoteManager.GetEvent("MonetizationPromptEvent")

local PROMPT_COOLDOWN = 1
local MAX_RECEIPTS = 100 -- últimos PurchaseId guardados no perfil
local RECEIPT_DATA_TIMEOUT = 10
local LOOKUP_ATTEMPTS = 3
local VALID_REWARDS = { Shoot = true, Rebirths = true }

local passNameById: { [number]: string } = {}
local productNameById: { [number]: string } = {}

local owned: { [Player]: { [string]: boolean } } = {}
local paidRandomRestricted: { [Player]: boolean } = {}
-- true quando a posse dos passes e a política já foram consultadas
local ready: { [Player]: boolean } = {}
local nextPromptAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  Local.indexCatalog()

  Players.PlayerAdded:Connect(Local.onPlayerAdded)
  Players.PlayerRemoving:Connect(Local.onPlayerRemoving)
  SyncEvent.OnServerEvent:Connect(Local.sendSnapshot)
  PromptEvent.OnServerEvent:Connect(Local.onPrompt)
  MarketplaceService.PromptGamePassPurchaseFinished:Connect(Local.onPassPurchaseFinished)
  -- Só pode haver um ProcessReceipt no jogo: este serviço é o dono dele
  MarketplaceService.ProcessReceipt = Local.processReceipt
end

function Public.Start()
  for _, player in Players:GetPlayers() do
    task.spawn(Local.onPlayerAdded, player)
  end
end

-- O jogador possui o passe? Falso enquanto a consulta do Roblox não terminou
function Public.Owns(player: Player, itemName: string): boolean
  local playerOwned = owned[player]
  return playerOwned ~= nil and playerOwned[itemName] == true
end

-- Produto dos efeitos de todos os passes possuídos (1 se não houver nenhum).
-- Efeitos aceitos: ver MonetizationConfig
function Public.GetMultiplier(player: Player, effect: string): number
  local playerOwned = owned[player]
  if not playerOwned then return 1 end

  local total = 1
  for itemName in playerOwned do
    local pass = MonetizationConfig.GamePasses[itemName]
    local value = if pass and pass.Effects then pass.Effects[effect] else nil
    if value then total *= value end
  end
  return total
end

-- Valida o catálogo e cria os índices por Id. Erro de configuração falha alto, no início
function Local.indexCatalog()
  local unconfigured = {}

  for name, pass in MonetizationConfig.GamePasses do
    Local.validateRewards(name, pass.Rewards)
    if pass.Id == 0 then
      table.insert(unconfigured, name)
    else
      passNameById[pass.Id] = name
    end
  end

  for name, product in MonetizationConfig.DevProducts do
    if MonetizationConfig.GamePasses[name] then
      error(`Monetization: o nome "{name}" existe em GamePasses e em DevProducts`)
    end
    Local.validateRewards(name, product.Rewards)
    if product.Id == 0 then
      table.insert(unconfigured, name)
    else
      productNameById[product.Id] = name
    end
  end

  if #unconfigured > 0 then
    table.sort(unconfigured)
    warn(`Monetization: {#unconfigured} item(ns) sem Id no MonetizationConfig, ignorados: {table.concat(unconfigured, ", ")}`)
  end
end

function Local.validateRewards(name: string, rewards: { [string]: number }?)
  if not rewards then return end
  for currency, amount in rewards do
    if not VALID_REWARDS[currency] or amount <= 0 then
      error(`Monetization: recompensa inválida em "{name}": {currency} = {amount}`)
    end
  end
end

-- Tenta algumas vezes: as chamadas de Marketplace e Policy falham de vez em quando
local function attempt(callback: () -> any): (boolean, any)
  local ok, result
  for try = 1, LOOKUP_ATTEMPTS do
    ok, result = pcall(callback)
    if ok then return true, result end
    task.wait(try)
  end
  return false, result
end

-- Sem resposta, assume restrito: é o lado seguro para itens aleatórios pagos
function Local.fetchPaidRandomRestricted(player: Player): boolean
  local ok, info = attempt(function()
    return PolicyService:GetPolicyInfoForPlayerAsync(player)
  end)
  if not ok then
    warn(`Monetization: política de {player.Name} indisponível: {tostring(info)}`)
    return true
  end
  return info.ArePaidRandomItemsRestricted == true
end

-- Só marca como possuído: nunca remove, para não desfazer uma compra feita durante a consulta
function Local.loadOwnership(player: Player)
  for name, pass in MonetizationConfig.GamePasses do
    if pass.Id ~= 0 then
      local ok, result = attempt(function()
        return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
      end)

      local playerOwned = owned[player]
      if not playerOwned then return end -- o jogador saiu durante a consulta
      if ok and result then
        playerOwned[name] = true
      elseif not ok then
        warn(`Monetization: posse de "{name}" para {player.Name} indisponível: {tostring(result)}`)
      end
    end
  end
end

function Local.onPlayerAdded(player: Player)
  if owned[player] then return end -- Start e PlayerAdded podem pegar o mesmo jogador
  owned[player] = {}

  local restricted = Local.fetchPaidRandomRestricted(player)
  if not owned[player] then return end
  paidRandomRestricted[player] = restricted

  Local.loadOwnership(player)
  if not owned[player] then return end

  ready[player] = true
  Local.sendSnapshot(player)
  Local.grantRewards(player)
end

function Local.onPlayerRemoving(player: Player)
  owned[player] = nil
  paidRandomRestricted[player] = nil
  ready[player] = nil
  nextPromptAt[player] = nil
end

function Local.sendSnapshot(player: Player)
  local playerOwned = owned[player]
  if not playerOwned or not ready[player] then return end

  SyncEvent:FireClient(player, {
    Owned = playerOwned,
    PaidRandomRestricted = paidRandomRestricted[player] ~= false,
  })
end

-- O cliente só diz o que quer comprar; tudo é validado aqui
function Local.onPrompt(player: Player, itemName: any)
  if type(itemName) ~= "string" then return end

  local now = os.clock()
  if now < (nextPromptAt[player] or 0) then return end
  nextPromptAt[player] = now + PROMPT_COOLDOWN

  local playerOwned = owned[player]
  if not playerOwned or not ready[player] then return end

  local pass = MonetizationConfig.GamePasses[itemName]
  if pass then
    if pass.Id == 0 or playerOwned[itemName] then return end
    if Local.isPaidRandom(pass) and paidRandomRestricted[player] ~= false then return end
    MarketplaceService:PromptGamePassPurchase(player, pass.Id)
    return
  end

  local product = MonetizationConfig.DevProducts[itemName]
  if product and product.Id ~= 0 then
    MarketplaceService:PromptProductPurchase(player, product.Id)
  end
end

function Local.isPaidRandom(pass: MonetizationConfig.GamePassDef): boolean
  return pass.Effects ~= nil and pass.Effects.LuckMultiplier ~= nil
end

function Local.onPassPurchaseFinished(player: Player, passId: number, wasPurchased: boolean)
  if not wasPurchased then return end

  local name = passNameById[passId]
  local playerOwned = owned[player]
  if not name or not playerOwned then return end

  playerOwned[name] = true
  Local.sendSnapshot(player)
  Local.grantRewards(player)
end

-- Espera o perfil carregar. Sem `timeout`, espera até o jogador sair
function Local.waitForData(player: Player, timeout: number?)
  local deadline = if timeout then os.clock() + timeout else math.huge
  while player.Parent == Players and os.clock() < deadline do
    local data = DataStoreManager.GetData(player)
    if data then return data end
    task.wait(0.2)
  end
  return DataStoreManager.GetData(player)
end

function Local.giveRewards(player: Player, rewards: MonetizationConfig.Rewards)
  for currency, amount in rewards do
    Currency.Add(player, currency, amount)
  end
end

-- Entrega a recompensa única dos passes possuídos. Roda ao entrar e depois de cada compra;
-- GrantedPasses (no perfil) garante que cada passe pague uma vez só
function Local.grantRewards(player: Player)
  local data = Local.waitForData(player)
  if not data then return end

  for name, pass in MonetizationConfig.GamePasses do
    local playerOwned = owned[player]
    if not playerOwned then return end

    local key = tostring(pass.Id)
    if pass.Rewards and pass.Id ~= 0 and playerOwned[name] and not data.Monetization.GrantedPasses[key] then
      -- Marca e paga sem yield no meio: duas chamadas ao mesmo tempo não pagam duas vezes
      data.Monetization.GrantedPasses[key] = true
      Local.giveRewards(player, pass.Rewards)
    end
  end
end

-- Developer products. Idempotente: o PurchaseId vai para o perfil antes de confirmar,
-- então um reenvio do Roblox não paga duas vezes
function Local.processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
  local player = Players:GetPlayerByUserId(receipt.PlayerId)
  if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end

  local data = Local.waitForData(player, RECEIPT_DATA_TIMEOUT)
  if not data then return Enum.ProductPurchaseDecision.NotProcessedYet end

  local receipts = data.Monetization.ProcessedReceipts
  local purchaseId = tostring(receipt.PurchaseId)
  if table.find(receipts, purchaseId) then
    return Enum.ProductPurchaseDecision.PurchaseGranted
  end

  local name = productNameById[receipt.ProductId]
  local product = if name then MonetizationConfig.DevProducts[name] else nil
  if not product then
    -- Não confirma: o Roblox tenta de novo, e nada se perde enquanto o catálogo não for corrigido
    warn(`Monetization: ProductId {tostring(receipt.ProductId)} fora do MonetizationConfig`)
    return Enum.ProductPurchaseDecision.NotProcessedYet
  end

  -- Registra e paga sem yield no meio
  table.insert(receipts, purchaseId)
  if #receipts > MAX_RECEIPTS then
    table.remove(receipts, 1)
  end
  Local.giveRewards(player, product.Rewards)

  DataStoreManager.Save(player)
  return Enum.ProductPurchaseDecision.PurchaseGranted
end

return Public
