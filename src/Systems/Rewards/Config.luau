--!strict
-- Recompensas por tempo de jogo (Playtime) e por login diário (Daily).
-- O valor acompanha o jogador: `IncomeSeconds` segundos do maior Shoot por segundo que ele já teve.
-- `Min` é o mínimo, para quem está começando. Rebirths usam o mesmo Shoot, convertido pela regra do Rebirth.
-- A posição na lista é o número do card (Reward1, Reward2...) no modal feito no Studio

export type Reward = {
  Currency: "Shoot" | "Rebirths",
  IncomeSeconds: number,
  Min: number,
  Minutes: number?, -- só no Playtime: minutos na sessão para liberar
}

export type State = {
  Playtime: { Seconds: number, Claimed: { [string]: boolean }, Amounts: { number } },
  -- Next: dia que pode ser resgatado agora, ou o próximo. Os anteriores já foram resgatados
  Daily: { Next: number, CanClaim: boolean, Amounts: { number } },
  ResetIn: number, -- segundos até a virada do dia
}

local Public = {}

Public.DAY = 86400 -- o dia vira às 00:00 UTC, para as duas recompensas

-- Conta só o tempo da sessão atual: sair do servidor zera o cronômetro. O que já foi resgatado
-- continua resgatado até as 00:00 UTC, quando prêmios e cronômetro recomeçam
Public.Playtime = {
  { Minutes = 2, Currency = "Shoot", IncomeSeconds = 60, Min = 500 },
  { Minutes = 5, Currency = "Rebirths", IncomeSeconds = 60, Min = 3 },
  { Minutes = 10, Currency = "Shoot", IncomeSeconds = 180, Min = 2500 },
  { Minutes = 15, Currency = "Rebirths", IncomeSeconds = 120, Min = 8 },
  { Minutes = 25, Currency = "Shoot", IncomeSeconds = 300, Min = 10000 },
  { Minutes = 40, Currency = "Rebirths", IncomeSeconds = 240, Min = 20 },
  { Minutes = 60, Currency = "Rebirths", IncomeSeconds = 600, Min = 50 },
} :: { Reward }

-- Um por dia, em ordem. Ficar dias fora não perde o progresso; depois do último, recomeça
Public.Daily = {
  { Currency = "Shoot", IncomeSeconds = 180, Min = 1000 },
  { Currency = "Rebirths", IncomeSeconds = 180, Min = 5 },
  { Currency = "Shoot", IncomeSeconds = 480, Min = 10000 },
  { Currency = "Rebirths", IncomeSeconds = 480, Min = 25 },
  { Currency = "Shoot", IncomeSeconds = 900, Min = 50000 },
  { Currency = "Rebirths", IncomeSeconds = 900, Min = 75 },
  { Currency = "Rebirths", IncomeSeconds = 2700, Min = 250 },
} :: { Reward }

return Public
