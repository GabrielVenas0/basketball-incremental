--!strict
-- Camadas (trechos) na ordem em que são liberadas; o índice é o número da camada.
-- No mapa, da camada 2 em diante, cada uma é um Model em Workspace.Map com o atributo "Layer" e, dentro,
-- Basket e ShootZone (ver ShotConfig). Os portões têm a tag GATE_TAG e o atributo "Layer" que os abre
export type Layer = {
  DisplayName: string,
  ShootMultiplier: number, -- multiplica o Shoot dos arremessos feitos nesta camada
}

-- Estado enviado ao cliente. Unlocked: a camada mais alta já liberada
export type State = { Unlocked: number }

local Public = {}

Public.GATE_TAG = "Layer_Gate"

Public.Layers = {
  { DisplayName = "Street", ShootMultiplier = 1 },
  { DisplayName = "Gym", ShootMultiplier = 2 }, -- provisório: falta o simulador de economia
} :: { Layer }

return Public
