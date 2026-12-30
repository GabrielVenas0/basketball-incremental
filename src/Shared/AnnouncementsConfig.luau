--!strict
-- Avisos de efeitos raros no chat e a cutscene. Os limites são chances base por bola (ver
-- ShotConfig.EFFECTS): vale para todo efeito com essa chance ou mais raro
local Public = {}

Public.CUTSCENE_CHANCE = 1 / 500_000 -- Rainbow e Cosmic
Public.SERVER_CHANCE = 1 / 500_000 -- chat do próprio servidor: Rainbow e Cosmic
Public.GLOBAL_CHANCE = 1 / 1_000_000 -- chat de todos os servidores: Cosmic

-- Intervalo mínimo entre dois avisos do mesmo jogador. O efeito mais raro da espera sai no fim dela
Public.PLAYER_INTERVAL = 30

Public.TOPIC = "RareEffects" -- tópico do MessagingService

return Public
