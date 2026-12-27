--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Currency = require(ServerScriptService.Services.Currency)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)
local Drinks = require(ServerScriptService.Services.Drinks)
local MonetizationConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("MonetizationConfig"))
local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Bidirecional, como o UpgradeSyncEvent: o cliente pede o estado, o servidor responde (e reenvia a cada mudança)
local SyncEvent = RemoteManager.GetEvent("MonetizationSyncEvent")
local PromptEvent = RemoteManager.GetEvent("MonetizationPromptEvent")

local PROMPT_COOLDOWN = 1
local SYNC_COOLDOWN = 1
local MAX_RECEIPTS = 100 -- últimos PurchaseId guardados no perfil
local RECEIPT_DATA_TIMEOUT = 10
local LOOKUP_ATTEMPTS = 3
local CONFIRM_ATTEMPTS = 15 -- com a espera abaixo, cerca de 11 minutos
local CONFIRM_MAX_DELAY = 60
local SAVE_CONFIRM_TIMEOUT = 10
local RETRY_FIRST_DELAY = 15
local RETRY_MAX_DELAY = 300
local VALID_REWARDS = { Shoot = true, Rebirths = true }

local passNameById: { [number]: string } = {}
local productNameById: { [number]: string } = {}

local owned: { [Player]: { [string]: boolean } } = {}
local paidRandomRestricted: { [Player]: boolean } = {}
-- true quando a política respondeu de verdade (sem resposta, a conta só é tratada como restrita)
local policyKnown: { [Player]: boolean } = {}
-- true quando a posse dos passes e a política já foram consultadas
local ready: { [Player]: boolean } = {}
local nextPromptAt: { [Player]: number } = {}
local pendingSync: { [Player]: boolean } = {}
-- Compras de passe sendo conferidas, por nome
local verifying: { [Player]: { [string]: boolean } } = {}
local stateCallbacks: { (Player) -> () } = {}

local Local = {}
local Public = {}

function Public.Init()
  Local.indexCatalog()

  Players.PlayerAdded:Connect(Local.onPlayerAdded)
  Players.PlayerRemoving:Connect(Local.onPlayerRemoving)
  SyncEvent.OnServerEvent:Connect(Local.onSyncRequest)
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

-- true enquanto a política não respondeu: é o lado seguro para itens aleatórios pagos
function Public.IsPaidRandomRestricted(player: Player): boolean
  return paidRandomRestricted[player] ~= false
end

-- Sorte efetiva do arremesso. Onde itens aleatórios pagos são restritos, o upgrade ShootLuck (comprável
-- com Shoot vindo de Robux) e o passe não têm efeito. Os drinks de sorte valem: nessas contas eles não
-- são vendidos, só ganhos de graça (Playtime e Daily), o que a política permite
function Public.GetLuck(player: Player, upgradeLuck: number): number
  local drink = Drinks.GetMultiplier(player, "Luck")
  if Public.IsPaidRandomRestricted(player) then return drink end
  return upgradeLuck * Public.GetMultiplier(player, "LuckMultiplier") * drink
end

-- Chamado quando a política ou a posse dos passes de um jogador muda
function Public.OnStateChanged(callback: (Player) -> ())
  table.insert(stateCallbacks, callback)
end

-- Produto dos efeitos de todos os passes possuídos (1 se não houver nenhum).
-- Efeitos aceitos: ver MonetizationConfig
function Public.GetMultiplier(player: Player, effect: string): number
  if effect == "LuckMultiplier" and Public.IsPaidRandomRestricted(player) then return 1 end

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
    if not (VALID_REWARDS[currency] or DrinksConfig.Drinks[currency]) or amount <= 0 then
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

-- Sem resposta, assume restrito. O segundo valor diz se a consulta funcionou
function Local.fetchPaidRandomRestricted(player: Player): (boolean, boolean)
  local ok, info = attempt(function()
    return PolicyService:GetPolicyInfoForPlayerAsync(player)
  end)
  if not ok then
    warn(`Monetization: política de {player.Name} indisponível: {tostring(info)}`)
    return true, false
  end
  return info.ArePaidRandomItemsRestricted == true, true
end

-- Só marca como possuído: nunca remove, para não desfazer uma compra feita durante a consulta.
-- Retorna false se alguma consulta falhou
function Local.loadOwnership(player: Player): boolean
  local complete = true
  for name, pass in MonetizationConfig.GamePasses do
    local current = owned[player]
    if pass.Id ~= 0 and current and not current[name] then
      local ok, result = attempt(function()
        return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
      end)

      local playerOwned = owned[player]
      if not playerOwned then return true end -- o jogador saiu durante a consulta
      if ok and result then
        playerOwned[name] = true
      elseif not ok then
        complete = false
        warn(`Monetization: posse de "{name}" para {player.Name} indisponível: {tostring(result)}`)
      end
    end
  end
  return complete
end

function Local.notifyStateChanged(player: Player)
  for _, callback in stateCallbacks do
    task.spawn(callback, player)
  end
end

-- Repete as consultas que falharam, com espera crescente, até conseguir ou o jogador sair
function Local.retryLookups(player: Player, needsPolicy: boolean, needsOwnership: boolean)
  local delay = RETRY_FIRST_DELAY
  while needsPolicy or needsOwnership do
    task.wait(delay)
    if not owned[player] then return end
    delay = math.min(delay * 2, RETRY_MAX_DELAY)

    if needsPolicy then
      local restricted, ok = Local.fetchPaidRandomRestricted(player)
      if not owned[player] then return end
      if ok then
        paidRandomRestricted[player] = restricted
        policyKnown[player] = true
        needsPolicy = false
      end
    end
    if needsOwnership then
      needsOwnership = not Local.loadOwnership(player)
      if not owned[player] then return end
    end

    Local.sendSnapshot(player)
    Local.notifyStateChanged(player)
    task.spawn(Local.grantRewards, player)
  end
end

function Local.onPlayerAdded(player: Player)
  if owned[player] then return end -- Start e PlayerAdded podem pegar o mesmo jogador
  owned[player] = {}

  local restricted, policyOk = Local.fetchPaidRandomRestricted(player)
  if not owned[player] then return end
  paidRandomRestricted[player] = restricted
  policyKnown[player] = policyOk

  local ownershipOk = Local.loadOwnership(player)
  if not owned[player] then return end

  ready[player] = true
  Local.sendSnapshot(player)
  Local.notifyStateChanged(player)

  if not (policyOk and ownershipOk) then
    task.spawn(Local.retryLookups, player, not policyOk, not ownershipOk)
  end
  Local.grantRewards(player)
end

function Local.onPlayerRemoving(player: Player)
  owned[player] = nil
  paidRandomRestricted[player] = nil
  policyKnown[player] = nil
  ready[player] = nil
  nextPromptAt[player] = nil
  verifying[player] = nil
end

-- Responde na hora e junta os pedidos do próximo segundo numa resposta só
function Local.onSyncRequest(player: Player)
  if pendingSync[player] ~= nil then
    pendingSync[player] = true
    return
  end

  pendingSync[player] = false
  Local.sendSnapshot(player)
  task.delay(SYNC_COOLDOWN, function()
    local again = pendingSync[player]
    pendingSync[player] = nil
    if again then Local.onSyncRequest(player) end
  end)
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

  if MonetizationConfig.GetLuckBoost(itemName) and Public.IsPaidRandomRestricted(player) then return end

  local pass = MonetizationConfig.GamePasses[itemName]
  if pass then
    if pass.Disabled or pass.Id == 0 or playerOwned[itemName] then return end
    MarketplaceService:PromptGamePassPurchase(player, pass.Id)
    return
  end

  local product = MonetizationConfig.DevProducts[itemName]
  if product and not product.Disabled and product.Id ~= 0 then
    MarketplaceService:PromptProductPurchase(player, product.Id)
  end
end

-- O evento não é prova de compra (há relatos de exploiters que o disparam):
-- só libera o passe depois de o Roblox confirmar a posse
function Local.onPassPurchaseFinished(player: Player, passId: number, wasPurchased: boolean)
  if not wasPurchased then return end

  local name = passNameById[passId]
  local playerOwned = owned[player]
  if not name or not playerOwned or playerOwned[name] then return end

  verifying[player] = verifying[player] or {}
  if verifying[player][name] then return end
  verifying[player][name] = true

  local confirmed = Local.confirmOwnership(player, passId)
  if verifying[player] then
    verifying[player][name] = nil
  end

  playerOwned = owned[player]
  if not playerOwned then return end
  if not confirmed then
    warn(`Monetization: compra de "{name}" por {player.Name} não confirmada`)
    return
  end

  playerOwned[name] = true
  Local.sendSnapshot(player)
  Local.notifyStateChanged(player)
  Local.grantRewards(player)
end

-- A posse pode demorar para aparecer: tenta com espera crescente, enquanto o jogador estiver no servidor
function Local.confirmOwnership(player: Player, passId: number): boolean
  for try = 1, CONFIRM_ATTEMPTS do
    local ok, result = pcall(function()
      return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
    end)
    if ok and result then return true end
    if try < CONFIRM_ATTEMPTS then task.wait(math.min(2 ^ try, CONFIRM_MAX_DELAY)) end
    if not owned[player] then return false end
  end
  return false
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

-- Drinks de sorte comprados só são entregues depois de a política responder
function Local.needsPolicy(player: Player, itemName: string): boolean
  return MonetizationConfig.GetLuckBoost(itemName) ~= nil and not policyKnown[player]
end

function Local.giveRewards(player: Player, rewards: MonetizationConfig.Rewards)
  for reward, amount in rewards do
    local drink = DrinksConfig.Drinks[reward]
    if drink then
      -- O jogo não vende sorte a contas restritas, mas a compra pode vir de fora dele:
      -- entrega o drink de Shoot do mesmo tier
      if drink.Buff == "Luck" and Public.IsPaidRandomRestricted(player) then
        reward = "ShootDrink" .. drink.Tier
      end
      Drinks.Give(player, reward, amount)
    else
      Currency.Add(player, reward, amount)
    end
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
    Local.countPassPrice(player, data, pass, playerOwned[name] == true)
    if pass.Rewards and pass.Id ~= 0 and playerOwned[name] and not data.Monetization.GrantedPasses[key]
      and not Local.needsPolicy(player, name) then
      -- Marca e paga sem yield no meio: duas chamadas ao mesmo tempo não pagam duas vezes
      data.Monetization.GrantedPasses[key] = true
      Local.giveRewards(player, pass.Rewards)
    end
  end
end

-- Soma o preço de cada passe no Top Robux uma única vez. É o preço padrão: o que o jogador pagou
-- pode ser menor (preço regional), e o Roblox não informa esse valor para passes
function Local.countPassPrice(player: Player, data: any, pass: MonetizationConfig.GamePassDef, isOwned: boolean)
  local key = tostring(pass.Id)
  if not isOwned or pass.Id == 0 or data.Monetization.CountedPasses[key] then return end
  -- O dono do jogo possui os passes sem ter comprado
  if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then return end

  data.Monetization.CountedPasses[key] = true
  DataStoreManager.AddLifetime(player, "RobuxSpent", pass.Price)
end

-- Developer products. Idempotente: o PurchaseId vai para o perfil junto com a recompensa, e a
-- compra só é confirmada ao Roblox depois que esse perfil foi salvo no DataStore. Sem a confirmação,
-- o Roblox reenvia o recibo, e o PurchaseId impede pagar duas vezes
function Local.processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
  local player = Players:GetPlayerByUserId(receipt.PlayerId)
  if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end

  -- Um recibo pendente pode chegar antes de a política responder
  local productName = productNameById[receipt.ProductId]
  local deadline = os.clock() + RECEIPT_DATA_TIMEOUT
  while productName and Local.needsPolicy(player, productName) do
    if os.clock() >= deadline or player.Parent ~= Players then
      return Enum.ProductPurchaseDecision.NotProcessedYet
    end
    task.wait(0.2)
  end

  local data = Local.waitForData(player, RECEIPT_DATA_TIMEOUT)
  if not data then return Enum.ProductPurchaseDecision.NotProcessedYet end

  local receipts = data.Monetization.ProcessedReceipts
  local purchaseId = tostring(receipt.PurchaseId)

  if not table.find(receipts, purchaseId) then
    local product = if productName then MonetizationConfig.DevProducts[productName] else nil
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
    DataStoreManager.AddLifetime(player, "RobuxSpent", receipt.CurrencySpent or 0)
  end

  local saved = DataStoreManager.ConfirmSaved(player, function(savedData: any)
    local monetization = savedData.Monetization
    return monetization ~= nil and table.find(monetization.ProcessedReceipts, purchaseId) ~= nil
  end, SAVE_CONFIRM_TIMEOUT)

  if not saved then
    return Enum.ProductPurchaseDecision.NotProcessedYet
  end
  return Enum.ProductPurchaseDecision.PurchaseGranted
end

return Public
