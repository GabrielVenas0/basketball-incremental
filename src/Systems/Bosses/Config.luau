--!strict
-- Chefes por nome (salvo no perfil: não renomear). No mapa, cada um tem uma arena: Model com a tag ARENA_TAG,
-- o atributo "Boss" (nome em Bosses) e Prompt com Sign e ProximityPrompt
export type Boss = {
  DisplayName: string,
  Duration: number, -- segundos de duelo
  Score: number, -- Shoot que o chefe faz no duelo inteiro; o jogador precisa ganhar mais que isso
  UnlocksLayer: number, -- camada liberada na vitória (ver LayersConfig)
}

-- Estado enviado ao cliente
export type Duel = { Boss: string, TimeLeft: number, PlayerScore: number, BossScore: number }
export type State = {
  Defeated: { [string]: boolean },
  Duel: Duel?, -- só durante o duelo e no envio do resultado
  Result: ("Win" | "Lose")?, -- só no envio que encerra o duelo
}

local Public = {}

Public.ARENA_TAG = "Boss_Arena"
Public.ARENA_RANGE = 24 -- distância máxima do centro da arena para desafiar

Public.Bosses = {
  -- Score provisório: um jogador casual ganha perto disso em 60 s depois de uns 45 min de jogo
  Boss1 = { DisplayName = "Street Boss", Duration = 60, Score = 1_500_000, UnlocksLayer = 2 },
} :: { [string]: Boss }

return Public
