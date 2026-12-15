export type UpgradesType = {
  BaseCost: number,
  GrowthFactor: number,
  MaxLevel: number,
  BaseValue: number,
  Increment: number 
}

local Public: { [string]: UpgradesType } = {
  ShootValue = {
    BaseCost = 5,
    GrowthFactor = 50,
    MaxLevel = 100,
    BaseValue = 1,
    Increment = 1
  },
  ShootRate = {
    BaseCost = 50,
    GrowthFactor = 35,
    MaxLevel = 6,
    BaseValue = 1,
    Increment = 0.25 -- velocidade de arremesso: nível 6 = 2.5x
  },
  ShootLuck = {
    BaseCost = 1000,
    GrowthFactor = 20,
    MaxLevel = 20,
    BaseValue = 1,
    Increment = 0.1 -- multiplicador de sorte: nível 20 = 3x
  },
  BasketAmount = {
    BaseCost = 10000,
    GrowthFactor = 10,
    MaxLevel = 6,
    BaseValue = 1,
    Increment = 1
  }
}

return Public