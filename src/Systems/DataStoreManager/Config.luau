--!strict
local Public = {}

Public.DEFAULT_PLAYER_DATA = {
  leaderstats = {
    Shoot = 0
  },

  Upgrades = {
    ShootValue = {
      Level = 0,
      Maxed = false
    },
    ShootRate = {
      Level = 0,
      Maxed = false
    },
    ShootLuck = {
      Level = 0,
      Maxed = false 
    },
    BasketAmount = {
      Level = 0,
      Maxed = false
    }
  },

  ShotCount = 0,
  WelcomeGiftGiven = false,

  Stats = {
    ShootValue = 1,
    ShootRate = 1,
    ShootLuck = 1,
    BasketAmount = 1
  }
}

export type PlayerData = typeof(Public.DEFAULT_PLAYER_DATA)

return Public
