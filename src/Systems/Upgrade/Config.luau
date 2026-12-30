local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BallsConfig = require(ReplicatedStorage:WaitForChild("BallsConfig"))

export type UpgradesType = {
  -- Preço: ou uma lista fechada em Costs (um valor por nível), ou BaseCost * GrowthFactor ^ nível
  Costs: { number }?,
  BaseCost: number?,
  GrowthFactor: number?,
  MaxLevel: number,
  BaseValue: number,
  Increment: number,
  Currency: string?, -- moeda usada na compra; sem o campo é Shoot
  IsPercent: boolean? -- o card mostra o valor como porcentagem
}

local Public: { [string]: UpgradesType } = {
  ShootValue = {
    BaseCost = 10,
    GrowthFactor = 1.12,
    MaxLevel = 100,
    BaseValue = 1,
    Increment = 1
  },
  ShootRate = {
    BaseCost = 100,
    GrowthFactor = 4,
    MaxLevel = 6,
    BaseValue = 1,
    Increment = 0.25 -- velocidade de arremesso: nível 6 = 2.5x
  },
  ShootLuck = {
    Costs = { 10_000, 250_000, 5_000_000, 50_000_000, 500_000_000 },
    MaxLevel = 5,
    BaseValue = 1,
    Increment = 0.2 -- multiplicador de sorte: nível 5 = 2x (Shiny em 4% por bola, ou 8% com o passe 2x Luck)
  },
  BasketAmount = {
    Costs = { 1_000, 100_000, 1_000_000, 100_000_000, 1_000_000_000 },
    MaxLevel = 5, -- nível 5 = 6 bolas
    BaseValue = 1,
    Increment = 1
  },

  -- Upgrades de Rebirth: comprados com Rebirths e mantidos depois de um Rebirth.
  -- Custos ajustados com tools/simulate_economy.py
  ShootMultiplier = {
    Currency = "Rebirths",
    BaseCost = 1,
    GrowthFactor = 1.4,
    MaxLevel = 99,
    BaseValue = 1, -- multiplicador do Shoot ganho: nível 0 = 1x, nível 1 = 2x
    Increment = 1
  },
  RebirthMultiplier = {
    Currency = "Rebirths",
    BaseCost = 10,
    GrowthFactor = 2,
    MaxLevel = 99,
    BaseValue = 1, -- multiplicador dos Rebirths ganhos
    Increment = 1
  },
  -- Dá a bola Golden. O valor aqui é só o texto do card: quem aplica o multiplicador é o serviço Balls
  GoldenBall = {
    Currency = "Rebirths",
    Costs = { 15_000 },
    MaxLevel = 1,
    BaseValue = 1,
    Increment = BallsConfig.Balls.Golden.Shoot - 1
  },
  RareValue = {
    Currency = "Rebirths",
    BaseCost = 25,
    GrowthFactor = 2.2,
    MaxLevel = 20,
    BaseValue = 1, -- multiplica o valor dos efeitos (não a chance): nível 20 = 3x
    Increment = 0.1
  }
}

return Public