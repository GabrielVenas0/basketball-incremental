--!strict
-- Start: valor da estatística quando a quest começou
export type SavedQuest = { Id: string, Goal: number, Start: number, Done: boolean, Claimed: boolean }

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
    GoldenBall = {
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
    AutoShootEnabled = true,
    SfxVolume = 1
  },

  -- Totais que nunca são zerados; alimentam os leaderboards (ver LeaderboardConfig)
  Lifetime = {
    TotalShoot = 0, -- todo Shoot recebido: cestas e pacotes comprados
    PlayTime = 0, -- segundos
    RobuxSpent = 0,
    -- Contadores das quests do passe (ver BattlePassConfig)
    BasketShoot = 0, -- Shoot só das cestas, sem pacotes nem recompensas
    RareBaskets = 0, -- bolas com qualquer efeito
    RebirthCount = 0, -- quantas vezes fez Rebirth
    UpgradeLevels = 0, -- níveis de upgrade comprados
    DrinksUsed = 0
  },

  -- Playtime e Daily Rewards (ver RewardsConfig). Os dias são contados em UTC desde 1970
  Rewards = {
    BestIncome = 0, -- maior Shoot por segundo já alcançado
    Playtime = {
      Day = 0, -- dia a que Claimed se refere
      Claimed = {} :: { [string]: boolean }
    },
    Daily = {
      Streak = 0, -- último dia resgatado (1 a 7)
      LastDay = 0
    }
  },

  -- Energy Drinks, por nome (ver DrinksConfig)
  Drinks = {
    Owned = {} :: { [string]: number },
    Active = {} :: { [string]: number } -- segundos restantes
  },

  -- Acessórios (ver AccessoriesConfig)
  Accessories = {
    Owned = {} :: { [string]: number }, -- id -> quantidade
    Equipped = {} :: { [string]: string } -- tipo -> id
  },

  -- Bola escolhida (ver BallsConfig). Vazio: usa a melhor que o jogador tem. A posse vem do upgrade ou do nó
  Balls = {
    Equipped = ""
  },

  -- Árvore, camadas e chefes. Não são zerados pelo Rebirth
  UpgradeTree = {
    Owned = {} :: { [string]: boolean } -- nós comprados, por nome (ver UpgradeTreeConfig)
  },
  Layers = {
    Unlocked = 1, -- camada mais alta liberada (ver LayersConfig)
    Machines = {} :: { [string]: boolean } -- máquinas compradas, por nome
  },
  Bosses = {
    Defeated = {} :: { [string]: boolean } -- por nome (ver BossesConfig)
  },

  -- Passe de batalha (ver BattlePassConfig)
  BattlePass = {
    XP = 0,
    Claimed = { -- níveis resgatados em cada trilha
      Free = {} :: { [string]: boolean },
      Premium = {} :: { [string]: boolean }
    },
    -- Period: dia ou semana (UTC) a que as quests se referem
    Daily = { Period = 0, Quests = {} :: { SavedQuest } },
    Weekly = { Period = 0, Quests = {} :: { SavedQuest } }
  },

  ShotCount = 0,
  Warmup = false,

  Monetization = {
    -- Passes cuja recompensa única já foi entregue, por Id (ex.: StarterPack)
    GrantedPasses = {} :: { [string]: boolean },
    -- Passes cujo preço já entrou em Lifetime.RobuxSpent, por Id
    CountedPasses = {} :: { [string]: boolean },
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
Public.REMOVED_REBIRTH_UPGRADES = {
  "ShootDiscount"
}

export type PlayerData = typeof(Public.DEFAULT_PLAYER_DATA)

return Public
