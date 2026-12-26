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

  Rebirths = 0,

  -- Não são zerados pelo Rebirth
  RebirthUpgrades = {
    ShootMultiplier = {
      Level = 0,
      Maxed = false
    },
    RebirthMultiplier = {
      Level = 0,
      Maxed = false
    },
    ShootDiscount = {
      Level = 0,
      Maxed = false
    },
    RareValue = {
      Level = 0,
      Maxed = false
    }
  },

  -- Opções do menu Settings (ver ReplicatedStorage.SettingsConfig)
  Settings = {
    CutscenesEnabled = true,
    ScreenShakeEnabled = true,
    AnnouncementsEnabled = true,
    FewerBalls = false,
    SfxVolume = 1
  },

  ShotCount = 0,
  WelcomeGiftGiven = false,

  Monetization = {
    -- Passes cuja recompensa única já foi entregue, por Id (ex.: StarterPack)
    GrantedPasses = {} :: { [string]: boolean },
    -- Últimos PurchaseId de developer products já pagos (impede pagar duas vezes)
    ProcessedReceipts = {} :: { string }
  }
}

-- Campos que já existiram no perfil e foram removidos; apagados dos perfis antigos ao carregar
Public.REMOVED_FIELDS = {
  "Stats"
}
Public.REMOVED_UPGRADE_FIELDS = {
  "Cost"
}

export type PlayerData = typeof(Public.DEFAULT_PLAYER_DATA)

return Public
