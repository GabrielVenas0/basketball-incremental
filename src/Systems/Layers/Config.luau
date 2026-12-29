--!strict
-- Camadas (trechos) na ordem em que são liberadas; o índice é o número da camada
export type Layer = { DisplayName: string }

-- Estado enviado ao cliente. Unlocked: a camada mais alta já liberada
export type State = { Unlocked: number }

local Public = {}

Public.Layers = {
  { DisplayName = "Street" },
  { DisplayName = "Gym" },
} :: { Layer }

return Public
