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
  -- Score conferido com tools/simulate_economy.py; validar com jogadores. A renda da camada 1 quase para de
  -- crescer perto de 30 milhões por minuto: acima disso, o jogador fica preso no chefe por horas
  Boss1 = { DisplayName = "Street Boss", Duration = 60, Score = 15_000_000, UnlocksLayer = 2 },
} :: { [string]: Boss }

return Public
