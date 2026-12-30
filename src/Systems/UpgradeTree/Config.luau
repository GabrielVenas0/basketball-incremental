--!strict
-- Placas encadeadas da UpgradeTree. O nome do nó é salvo no perfil: não renomear.
-- No mapa, cada nó é uma BasePart com a tag PLATE_TAG e o atributo "Node" (nome em Nodes)
export type Node = {
  DisplayName: string,
  Effect: string, -- o que o nó faz, mostrado na placa
  -- Texto para contas em que a sorte paga não vale (atributo PaidRandomRestricted)
  RestrictedEffect: string?,
  Currency: "Shoot" | "Rebirths",
  Cost: number,
  Requires: { string }?, -- nós que precisam ser comprados antes
  Bonus: { Shoot: number?, Rate: number?, Rebirth: number? }?, -- multiplicadores (1.25 = +25%)
  Unlocks: "AutoShoot"?,
}

-- Estado enviado ao cliente
export type State = { Owned: { [string]: boolean } }

local Public = {}

Public.PLATE_TAG = "UpgradeTree_Plate"
Public.PLATE_RANGE = 16 -- distância máxima para comprar; o prompt aparece antes disso

-- Custos conferidos com tools/simulate_economy.py; validar com jogadores
Public.Nodes = {
  ShootBoost1 = {
    DisplayName = "Hot Hands", Effect = "+25% Shoot",
    Currency = "Shoot", Cost = 5_000,
    Bonus = { Shoot = 1.25 },
  },
  AutoShoot = {
    DisplayName = "Auto Shoot", Effect = "Shoots for you!",
    Currency = "Shoot", Cost = 50_000, Requires = { "ShootBoost1" },
    Unlocks = "AutoShoot",
  },
  RateBoost1 = {
    DisplayName = "Quick Release", Effect = "+10% Shoot Speed",
    Currency = "Shoot", Cost = 1_000_000, Requires = { "AutoShoot" },
    Bonus = { Rate = 1.1 },
  },
  RebirthBoost1 = {
    DisplayName = "Fresh Start", Effect = "+25% Rebirths",
    Currency = "Rebirths", Cost = 1_000, Requires = { "RateBoost1" },
    Bonus = { Rebirth = 1.25 },
  },
  ShootBoost2 = {
    DisplayName = "On Fire", Effect = "+50% Shoot",
    Currency = "Rebirths", Cost = 10_000, Requires = { "RebirthBoost1" },
    Bonus = { Shoot = 1.5 },
  },
  -- Dá a bola Diamond (ver BallsConfig). Para mover na árvore, troque Requires aqui e a placa no mapa
  DiamondBall = {
    DisplayName = "Diamond Ball", Effect = "4x Shoot, 1.5x Luck", RestrictedEffect = "4x Shoot",
    Currency = "Rebirths", Cost = 2_500_000, Requires = { "ShootBoost2" },
  },
} :: { [string]: Node }

-- Todos os nós anteriores já foram comprados?
function Public.IsAvailable(owned: { [string]: boolean }, nodeName: string): boolean
  for _, required in Public.Nodes[nodeName].Requires or {} do
    if not owned[required] then return false end
  end
  return true
end

return Public
