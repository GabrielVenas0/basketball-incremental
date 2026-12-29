--!strict
-- Placas encadeadas da UpgradeTree, por nome. Vazio até a árvore ser implementada
export type Node = {
  DisplayName: string,
  Currency: "Shoot" | "Rebirths",
  Cost: number,
  Requires: { string }?, -- nós que precisam ser comprados antes
}

-- Estado enviado ao cliente
export type State = { Owned: { [string]: boolean } }

local Public = {}

Public.Nodes = {} :: { [string]: Node }

return Public
