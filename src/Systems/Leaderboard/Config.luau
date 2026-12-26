--!strict
-- Leaderboards globais. Cada entrada precisa de um SurfaceGui com o nome da Key em StarterGui.SurfaceGuis

export type Board = {
  Key: string, -- nome do SurfaceGui
  Field: string, -- campo de Lifetime no perfil, também publicado como atributo do Player
  Store: string, -- OrderedDataStore; trocar o nome zera o ranking
  Format: "Number" | "Time" | "Robux",
}

export type Entry = { UserId: number, Name: string, Value: number }

local Public = {}

Public.MAX_ENTRIES = 50

Public.Boards = {
  { Key = "TopShoot", Field = "TotalShoot", Store = "TopShoot_1", Format = "Number" },
  { Key = "TopPlaytime", Field = "PlayTime", Store = "TopPlaytime_1", Format = "Time" },
  { Key = "TopRobux", Field = "RobuxSpent", Store = "TopRobux_1", Format = "Robux" },
} :: { Board }

return Public
