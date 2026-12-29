--!strict
-- Camadas (trechos) na ordem em que são liberadas; o índice é o número da camada.
-- No mapa, da camada 2 em diante, cada uma é um Model em Workspace.Map com o atributo "Layer" e, dentro,
-- Basket e ShootZone (ver ShotConfig). Os portões têm a tag GATE_TAG e o atributo "Layer" que os abre
export type Layer = {
  DisplayName: string,
  ShootMultiplier: number, -- multiplica o Shoot dos arremessos feitos nesta camada
}

-- Máquina de arremesso: renda automática. No mapa, Model com a tag MACHINE_TAG, o atributo "Machine" (nome em
-- Machines, salvo no perfil: não renomear) e Prompt com Sign e ProximityPrompt
export type Machine = {
  DisplayName: string,
  Layer: number, -- camada em que fica à venda
  Currency: "Shoot" | "Rebirths",
  Cost: number,
  Share: number, -- fração do Shoot por segundo do jogador (Shoot.GetIncome): 0.1 = 10%
}

-- Estado enviado ao cliente. Unlocked: a camada mais alta já liberada
export type State = { Unlocked: number, Machines: { [string]: boolean } }

local Public = {}

Public.GATE_TAG = "Layer_Gate"
Public.MACHINE_TAG = "Shot_Machine"
Public.MACHINE_RANGE = 16 -- distância máxima para comprar

Public.Layers = {
  { DisplayName = "Street", ShootMultiplier = 1 },
  { DisplayName = "Gym", ShootMultiplier = 2 },
} :: { Layer }

-- Custos conferidos com tools/simulate_economy.py; validar com jogadores
Public.Machines = {
  Machine1 = { DisplayName = "Rookie Machine", Layer = 2, Currency = "Shoot", Cost = 50_000_000, Share = 0.1 },
  Machine2 = { DisplayName = "Pro Machine", Layer = 2, Currency = "Shoot", Cost = 200_000_000, Share = 0.15 },
  Machine3 = { DisplayName = "All-Star Machine", Layer = 2, Currency = "Rebirths", Cost = 2_000_000, Share = 0.25 },
} :: { [string]: Machine }

return Public
