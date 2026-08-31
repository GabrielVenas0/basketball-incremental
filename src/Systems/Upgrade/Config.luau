export type UpgradesType = {
  BaseCost: number,
  GrowthFactor: number,
  MaxLevel: number,
  Increment: number 
}

local Public: { [string]: UpgradesType } = {
  ShootValue = {
    BaseCost = 5,
    GrowthFactor = 50,
    MaxLevel = 100,
    Increment = 1
  },
  ShootRate = {
    BaseCost = 50,
    GrowthFactor = 35,
    MaxLevel = 6,
    Increment = 1
  },
  ShootLuck = {
    BaseCost = 1000,
    GrowthFactor = 20,
    MaxLevel = 20,
    Increment = 1
  },
  BasketAmount = {
    BaseCost = 10000,
    GrowthFactor = 10,
    MaxLevel = 6,
    Increment = 1
  }
}

return Public