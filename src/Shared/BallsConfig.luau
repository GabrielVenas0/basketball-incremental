--!strict
-- Bolas permanentes, usadas pelo servidor e pelo cliente. O nome da bola é salvo no perfil: não renomear.
-- O visual fica no Studio, em ReplicatedStorage.BallVisuals.Balls.<nome>
export type Stat = "Shoot" | "Luck"
export type Ball = {
  DisplayName: string,
  Shoot: number, -- multiplicador do Shoot ganho
  Luck: number, -- multiplicador de sorte; passa por Monetization.GetLuck
  -- De onde vem a posse; sem nenhum dos dois, todos têm a bola
  Upgrade: string?, -- upgrade de Rebirth (UpgradeConfig) com pelo menos 1 nível
  Node: string?, -- nó comprado da UpgradeTree (UpgradeTreeConfig)
}

local Public = {}

Public.DEFAULT = "Classic"

-- Da pior para a melhor: sem escolha do jogador, vale a última que ele tem
Public.Order = { "Classic", "Golden", "Diamond" }

Public.Balls = {
  Classic = { DisplayName = "Classic", Shoot = 1, Luck = 1 },
  Golden = { DisplayName = "Golden", Shoot = 2, Luck = 1, Upgrade = "GoldenBall" },
  Diamond = { DisplayName = "Diamond", Shoot = 4, Luck = 1.5, Node = "DiamondBall" },
} :: { [string]: Ball }

return Public
