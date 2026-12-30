--!strict
-- Passe de batalha: níveis, recompensas e quests. Todos os horários são em UTC.
-- XP só vem das quests: quando o jogador resgata a quest no modal ou, se ele esquecer, na virada do dia ou da semana
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RewardsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RewardsConfig"))

export type Kind = "Daily" | "Weekly"
export type Track = "Free" | "Premium"
export type Quest = {
  Id: string, -- salvo no perfil: não renomear
  Stat: string, -- "ShotCount" ou um campo de Lifetime (ver PlayerDataConfig)
  Text: string, -- %s vira a meta
  Goal: number?, -- meta fixa...
  IncomeSeconds: number?, -- ...ou proporcional: segundos do maior Shoot por segundo do jogador,
  Min: number?, -- com este mínimo
  Unit: number?, -- divide os números mostrados (60: segundos viram minutos)
}

export type QuestState = { Id: string, Goal: number, Progress: number, Done: boolean, Claimed: boolean }
export type State = {
  XP: number,
  Premium: boolean,
  Claimed: { [string]: { [string]: boolean } }, -- trilha -> nível (texto) -> resgatado
  Amounts: { [string]: { number } }, -- trilha -> valor de cada nível
  Quests: { [string]: { ResetIn: number, List: { QuestState } } },
}
-- Quest que acabou de ser concluída, para o aviso na tela
export type Completed = { Kind: Kind, Id: string, Goal: number }

local Public = {}

Public.PASS = "BattlePass" -- nome da game pass no MonetizationConfig
Public.TRACKS = { "Free", "Premium" } :: { Track }
Public.KINDS = { "Daily", "Weekly" } :: { Kind }
Public.QUESTS_PER_PERIOD = 4
Public.QUEST_XP = { Daily = 100, Weekly = 500 } :: { [string]: number }

-- XP do nível n: BASE + STEP * (n - 1). Com 25 níveis, 15.000 no total: cerca de 3 semanas fazendo
-- todas as quests (4.800 XP por semana) ou de 4 a 5 fazendo 70% delas
local BASE_XP = 300
local STEP_XP = 25

-- Sorteadas por dia e por semana, iguais para todos os jogadores
Public.Quests = {
  Daily = {
    { Id = "Shots", Stat = "ShotCount", Text = "Take %s shots", Goal = 300 },
    { Id = "Shoot", Stat = "BasketShoot", Text = "Score %s Shoot", IncomeSeconds = 300, Min = 5000 },
    { Id = "Rare", Stat = "RareBaskets", Text = "Score %s balls with an effect", Goal = 15 },
    { Id = "Rebirth", Stat = "RebirthCount", Text = "Rebirth %s times", Goal = 3 },
    { Id = "Upgrades", Stat = "UpgradeLevels", Text = "Buy %s upgrade levels", Goal = 25 },
    { Id = "PlayTime", Stat = "PlayTime", Text = "Play for %s minutes", Goal = 20 * 60, Unit = 60 },
    { Id = "Drinks", Stat = "DrinksUsed", Text = "Use %s Energy Drinks", Goal = 2 },
  },
  Weekly = {
    { Id = "Shots", Stat = "ShotCount", Text = "Take %s shots", Goal = 3000 },
    { Id = "Shoot", Stat = "BasketShoot", Text = "Score %s Shoot", IncomeSeconds = 1800, Min = 100000 },
    { Id = "Rare", Stat = "RareBaskets", Text = "Score %s balls with an effect", Goal = 150 },
    { Id = "Rebirth", Stat = "RebirthCount", Text = "Rebirth %s times", Goal = 20 },
    { Id = "Upgrades", Stat = "UpgradeLevels", Text = "Buy %s upgrade levels", Goal = 250 },
    { Id = "PlayTime", Stat = "PlayTime", Text = "Play for %s minutes", Goal = 120 * 60, Unit = 60 },
    { Id = "Drinks", Stat = "DrinksUsed", Text = "Use %s Energy Drinks", Goal = 7 },
  },
} :: { [string]: { Quest } }

local function shoot(seconds: number, min: number): RewardsConfig.Reward
  return { Currency = "Shoot", IncomeSeconds = seconds, Min = min }
end
local function rebirths(seconds: number, min: number): RewardsConfig.Reward
  return { Currency = "Rebirths", IncomeSeconds = seconds, Min = min }
end
local function drink(name: string, count: number): RewardsConfig.Reward
  return { Drink = name, Count = count }
end
local function gear(id: string): RewardsConfig.Reward
  return { Accessory = id, Count = 1 }
end

-- Uma linha por nível; a quantidade de linhas é o nível máximo. O Premium é pago: nada de sorte nele
-- (LuckDrink ou Mouthguard), por causa da restrição de item aleatório pago. O servidor confere ao iniciar
Public.Levels = {
  { Free = shoot(120, 1000), Premium = shoot(300, 5000) },
  { Free = drink("ShootDrink1", 1), Premium = drink("ShootDrink1", 3) },
  { Free = shoot(180, 2500), Premium = shoot(480, 10000) },
  { Free = drink("LuckDrink1", 1), Premium = drink("RebirthDrink1", 3) },
  { Free = rebirths(300, 25), Premium = gear("Sleeve_Rare") },

  { Free = shoot(240, 5000), Premium = shoot(600, 25000) },
  { Free = drink("ShootDrink1", 2), Premium = drink("ShootDrink2", 2) },
  { Free = shoot(300, 7500), Premium = rebirths(900, 100) },
  { Free = drink("RebirthDrink1", 1), Premium = drink("RebirthDrink2", 2) },
  { Free = rebirths(600, 50), Premium = gear("Tape_Rare") },

  { Free = shoot(360, 10000), Premium = shoot(900, 50000) },
  { Free = drink("LuckDrink1", 2), Premium = drink("ShootDrink2", 3) },
  { Free = shoot(420, 15000), Premium = rebirths(1200, 200) },
  { Free = drink("ShootDrink1", 2), Premium = drink("RebirthDrink2", 3) },
  { Free = rebirths(900, 100), Premium = gear("ShinGuard_Epic") },

  { Free = shoot(480, 20000), Premium = shoot(1200, 100000) },
  { Free = drink("RebirthDrink1", 2), Premium = drink("ShootDrink2", 4) },
  { Free = shoot(540, 30000), Premium = rebirths(1800, 400) },
  { Free = drink("LuckDrink2", 1), Premium = drink("RebirthDrink2", 4) },
  { Free = rebirths(1200, 200), Premium = gear("Sleeve_Epic") },

  { Free = shoot(600, 50000), Premium = shoot(1800, 250000) },
  { Free = drink("ShootDrink2", 1), Premium = drink("ShootDrink2", 5) },
  { Free = shoot(720, 75000), Premium = rebirths(2700, 750) },
  { Free = drink("RebirthDrink2", 1), Premium = drink("RebirthDrink2", 5) },
  { Free = gear("Tape_Epic"), Premium = gear("Tape_Legendary") },
} :: { { [string]: RewardsConfig.Reward } }

Public.MAX_LEVEL = #Public.Levels

function Public.GetLevelXP(level: number): number
  return BASE_XP + STEP_XP * (level - 1)
end

Public.MAX_XP = 0
for level = 1, Public.MAX_LEVEL do
  Public.MAX_XP += Public.GetLevelXP(level)
end

-- Nível alcançado (0 a MAX_LEVEL), XP dentro do próximo e quanto ele pede (0 no máximo)
function Public.GetLevel(xp: number): (number, number, number)
  local level = 0
  while level < Public.MAX_LEVEL do
    local needed = Public.GetLevelXP(level + 1)
    if xp < needed then return level, xp, needed end
    xp -= needed
    level += 1
  end
  return level, 0, 0
end

-- Número do dia ou da semana, desde 1970, e quando ele acaba. A semana vira na segunda-feira, 00:00 UTC
-- (1/1/1970 foi quinta: daí os 3 dias)
function Public.GetPeriod(kind: Kind, now: number): (number, number)
  local day = now // RewardsConfig.DAY
  if kind == "Daily" then return day, (day + 1) * RewardsConfig.DAY end
  local week = (day + 3) // 7
  return week, ((week + 1) * 7 - 3) * RewardsConfig.DAY
end

-- As quests do período. A semente é o próprio período: todo servidor sorteia as mesmas
function Public.PickQuests(kind: Kind, period: number): { Quest }
  local pool = table.clone(Public.Quests[kind])
  Random.new(period):Shuffle(pool)
  return table.move(pool, 1, math.min(Public.QUESTS_PER_PERIOD, #pool), 1, {})
end

-- nil se a quest saiu da config depois de ir para o perfil
function Public.FindQuest(kind: Kind, id: string): Quest?
  for _, quest in Public.Quests[kind] do
    if quest.Id == id then return quest end
  end
  return nil
end

return Public
