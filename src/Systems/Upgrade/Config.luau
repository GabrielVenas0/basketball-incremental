export type UpgradesType = {
  BaseCost: number,
  GrowthFactor: number,
  MaxLevel: number,
  BaseValue: number,
  Increment: number,
  Currency: string? -- moeda usada na compra; sem o campo é Shoot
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
    BaseCost = 500,
    GrowthFactor = 1.35,
    MaxLevel = 20,
    BaseValue = 1,
    Increment = 0.1 -- multiplicador de sorte: nível 20 = 3x
  },
  BasketAmount = {
    BaseCost = 1000,
    GrowthFactor = 6,
    MaxLevel = 6,
    BaseValue = 1,
    Increment = 1
  },

  -- Upgrades de Rebirth: comprados com Rebirths e mantidos depois de um Rebirth.
  -- Custos provisórios, a ajustar na simulação de economia
  ShootMultiplier = {
    Currency = "Rebirths",
    BaseCost = 1,
    GrowthFactor = 1.1,
    MaxLevel = 99,
    BaseValue = 1, -- multiplicador do Shoot ganho: nível 0 = 1x, nível 1 = 2x
    Increment = 1
  },
  RebirthMultiplier = {
    Currency = "Rebirths",
    BaseCost = 5,
    GrowthFactor = 1.15,
    MaxLevel = 99,
    BaseValue = 1, -- multiplicador dos Rebirths ganhos
    Increment = 1
  }
}

return Public