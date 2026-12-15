export type UpgradesType = {
  BaseCost: number,
  GrowthFactor: number,
  MaxLevel: number,
  BaseValue: number,
  Increment: number 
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
  }
}

return Public