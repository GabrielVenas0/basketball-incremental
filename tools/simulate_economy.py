"""Simula a economia com os upgrades de Shoot e de Rebirth (valores esperados, sem variância).

Espelha src/Systems/Upgrade/Config.luau, src/Shared/ShotConfig.luau, src/Shared/BallsConfig.luau e
src/Shared/RebirthConfig.luau.
Se mudar um deles, atualize as constantes abaixo.

O jogador simulado faz Rebirth a cada `cycle` segundos (ou quando juntar o 1º Rebirth, se demorar
mais), compra os upgrades de Shoot que se pagam até o fim do ciclo e, depois de cada Rebirth, o
upgrade de Rebirth com mais ganho por custo. Para cada caso, mostra o melhor ciclo entre CYCLES.
Ignora o voo da bola e o tempo gasto para clicar nos boards.

A segunda parte (progress) mostra em que minuto caem os marcos do estágio 1: nós da UpgradeTree, chefe 1,
camada 2 e máquinas. Inclui Energy Drinks, recompensas de Playtime e acessórios. O jogador compra sempre na melhor ordem: na
prática, os marcos caem mais tarde.
As bolsas são sorteadas; o resultado é a mediana de SEEDS sorteios.

Uso: python3 tools/simulate_economy.py
"""
import math
import random
from multiprocessing import Pool
from statistics import median

UPGRADES = {
    # nome: (custos por nível, valor base, incremento)
    "ShootValue": ([10 * 1.12**i for i in range(100)], 1, 1),
    "ShootRate": ([100 * 4**i for i in range(6)], 1, 0.25),
    "ShootLuck": ([10e3, 250e3, 5e6, 50e6, 500e6], 1, 0.2),
    "BasketAmount": ([1e3, 100e3, 1e6, 100e6, 1e9], 1, 1),
}
GOLDEN_COST = 15e3
DIAMOND_COST = 2.5e6
DIAMOND_SHOOT, DIAMOND_LUCK = 4, 1.5  # BallsConfig.luau; a Golden é o valor do upgrade GoldenBall
REBIRTH_UPGRADES = {
    "ShootMultiplier": ([1.4**i for i in range(99)], 1, 1),
    "RebirthMultiplier": ([10 * 2**i for i in range(99)], 1, 1),
    "GoldenBall": ([GOLDEN_COST], 1, 1),
    "RareValue": ([25 * 2.2**i for i in range(20)], 1, 0.1),
}
COOLDOWN = 1.0
# Efeitos por bola, do mais raro ao mais comum: (chance, multiplicador)
EFFECTS = [(1 / 10e6, 1333), (1 / 675e3, 500), (1 / 25e3, 100), (1 / 1500, 25), (1 / 300, 10), (1 / 50, 3)]
SHOOT_PER_REBIRTH = 1000
CYCLES = (30, 60, 180, 600)
DT = 0.5

# --- Estágio 1 ---
# UpgradeTree/Config.luau, na ordem da corrente: (nome, moeda, custo, bônus)
NODES = [
    ("ShootBoost1", "Shoot", 5e3, {"Shoot": 1.25}),
    ("AutoShoot", "Shoot", 50e3, {}),
    ("RateBoost1", "Shoot", 1e6, {"Rate": 1.1}),
    ("RebirthBoost1", "Rebirths", 1e3, {"Rebirth": 1.25}),
    ("ShootBoost2", "Rebirths", 10e3, {"Shoot": 1.5}),
    ("DiamondBall", "Rebirths", DIAMOND_COST, {}),
]
BOSS_SCORE, BOSS_DURATION = 15e6, 60  # Bosses/Config.luau
LAYER2_SHOOT = 2  # Layers/Config.luau
# Layers/Config.luau, máquinas: (nome, moeda, custo, fração do GetIncome por segundo)
MACHINES = [
    ("Machine1", "Shoot", 50e6, 0.10),
    ("Machine2", "Shoot", 200e6, 0.15),
    ("Machine3", "Rebirths", 2e6, 0.25),
]
# AccessoriesConfig.luau: bolsas (moeda, preço, % por raridade) e bônus por tipo
BAGS = {
    "GymBag": ("Shoot", 100e3, [55, 28, 12, 4, 0.9, 0.095, 0.005]),
    "ProBag": ("Rebirths", 25e3, [0, 45, 33, 16, 5, 0.95, 0.05]),
}
GEAR = {
    "Shoot": [0.1, 0.2, 0.35, 0.6, 1, 2, 4],
    "Rate": [0.05, 0.1, 0.15, 0.2, 0.3, 0.45, 0.6],
    "Luck": [0.05, 0.1, 0.15, 0.25, 0.4, 0.6, 1],
    "Rebirth": [0.1, 0.2, 0.35, 0.6, 1, 2, 4],
}
# Drinks grátis do Playtime (Rewards/Config.luau): (minuto, buff); cada lata dura 10 min e vale 2x
FREE_DRINKS = [(5, "Shoot"), (15, "Luck"), (40, "Rebirth")]
PLAYTIME_SHOOT = [(2, 60, 500), (10, 180, 2500), (25, 300, 10000)]  # (minuto, segundos de renda, mínimo)
PAID_DRINK = 3  # tier 2, comprado com Robux e sempre ativo
PROGRESS_HOURS = 3
PROGRESS_CYCLES = (60, 180, 600, 1200)
SEEDS = 5


def value(table, name, level):
    _, base, inc = table[name]
    return base + inc * level


def price(table, name, level):
    return math.floor(table[name][0][level] + 1e-6)


def effects_bonus(luck, rare_value):
    """Multiplicador médio de uma bola. Do mais raro ao mais comum, cortando em 100%, como no ShotConfig."""
    left, bonus = 1.0, 1.0
    for chance, multiplier in EFFECTS:
        chance = min(chance * luck, left)
        left -= chance
        bonus += chance * (multiplier * rare_value - 1)
    return bonus


def income(levels, meta, speed, luck_pass=1):
    """Shoot esperado por segundo. `speed` junta o ritmo de clique e os passes de Shoot."""
    luck = value(UPGRADES, "ShootLuck", levels["ShootLuck"]) * luck_pass
    rare_value = value(REBIRTH_UPGRADES, "RareValue", meta["RareValue"])
    diamond = meta.get("DiamondBall", 0)
    if diamond:
        luck *= DIAMOND_LUCK
    return (
        value(UPGRADES, "ShootRate", levels["ShootRate"]) / COOLDOWN * speed
        * value(UPGRADES, "ShootValue", levels["ShootValue"])
        * value(UPGRADES, "BasketAmount", levels["BasketAmount"])
        * value(REBIRTH_UPGRADES, "ShootMultiplier", meta["ShootMultiplier"])
        * ball_shoot(meta) * effects_bonus(luck, rare_value)
    )


def ball_shoot(meta):
    """Só a melhor bola conta."""
    return DIAMOND_SHOOT if meta.get("DiamondBall") else value(REBIRTH_UPGRADES, "GoldenBall", meta["GoldenBall"])


def best_buy(levels, meta, speed, luck_pass):
    """Upgrade de Shoot com menor tempo de retorno: (tempo, nome, preço)."""
    now = income(levels, meta, speed, luck_pass)
    options = []
    for name, (costs, *_rest) in UPGRADES.items():
        if levels[name] >= len(costs):
            continue
        gain = income(dict(levels, **{name: levels[name] + 1}), meta, speed, luck_pass) - now
        cost = price(UPGRADES, name, levels[name])
        options.append((cost / gain, name, cost))
    return min(options) if options else None


def buy_rebirth_upgrades(rebirths, meta):
    typical = {"ShootValue": 30, "ShootRate": 3, "ShootLuck": 1, "BasketAmount": 2}
    while True:
        options = []
        for name, (costs, *_rest) in REBIRTH_UPGRADES.items():
            level = meta[name]
            if level >= len(costs):
                continue
            if name == "RebirthMultiplier":
                ratio = value(REBIRTH_UPGRADES, name, level + 1) / value(REBIRTH_UPGRADES, name, level)
            elif name == "GoldenBall" and meta.get("DiamondBall"):
                continue  # a Diamond já é melhor
            else:
                ratio = income(typical, dict(meta, **{name: level + 1}), 1) / income(typical, meta, 1)
            cost = price(REBIRTH_UPGRADES, name, level)
            options.append((cost / math.log(ratio), name, cost))
        if not options:
            return rebirths
        _, name, cost = min(options)
        if rebirths < cost:  # junta para o melhor
            return rebirths
        rebirths -= cost
        meta[name] += 1


def run(speed, luck_pass, cycle, seconds):
    meta = {n: 0 for n in REBIRTH_UPGRADES}
    rebirths = t = 0.0
    history = []  # (tempo, níveis de rebirth, níveis de Shoot no fim do ciclo)
    while t < seconds:
        levels = {n: 0 for n in UPGRADES}
        wallet, start = 0.0, t
        while (t - start < cycle or wallet < SHOOT_PER_REBIRTH) and t < seconds:
            rate = income(levels, meta, speed, luck_pass)
            wallet += rate * DT
            t += DT
            while True:
                buy = best_buy(levels, meta, speed, luck_pass)
                if not buy or wallet < buy[2] or buy[0] > max(cycle - (t - start), SHOOT_PER_REBIRTH / rate):
                    break
                wallet -= buy[2]
                levels[buy[1]] += 1
        if wallet < SHOOT_PER_REBIRTH:
            break
        multiplier = value(REBIRTH_UPGRADES, "RebirthMultiplier", meta["RebirthMultiplier"])
        rebirths = buy_rebirth_upgrades(rebirths + int(wallet // SHOOT_PER_REBIRTH) * multiplier, meta)
        history.append((t, dict(meta), levels))
    return history


def power(state):
    _, meta, _ = state
    return (1 + meta["ShootMultiplier"]) * (1 + meta["RebirthMultiplier"])


def minutes_to_max_shoot(speed, luck_pass, shoot_multiplier):
    """Minutos para comprar todos os upgrades de Shoot numa rodada só."""
    meta = dict({n: 0 for n in REBIRTH_UPGRADES}, ShootMultiplier=shoot_multiplier - 1)
    levels = {n: 0 for n in UPGRADES}
    wallet = t = 0.0
    while buy := best_buy(levels, meta, speed, luck_pass):
        if wallet >= buy[2]:
            wallet -= buy[2]
            levels[buy[1]] += 1
        else:
            wait = max(DT, (buy[2] - wallet) / income(levels, meta, speed, luck_pass))
            wallet += wait * income(levels, meta, speed, luck_pass)
            t += wait
    return t / 60


def progress(args):
    """Minuto de cada marco para um jogador que abre bolsas, compra a árvore e enfrenta o chefe quando pode."""
    clicks, passes, luck_pass, paid_drinks, cycle, seed = args
    rng = random.Random(seed)
    meta = {n: 0 for n in REBIRTH_UPGRADES}
    bonus = {"Shoot": 1.0, "Rate": 1.0, "Rebirth": 1.0}
    gear = {stat: 0.0 for stat in GEAR}
    nodes, machines = list(NODES), list(MACHINES)
    machine_share, best_income = 0.0, 0.0
    layer = 1
    rebirths = t = 0.0
    marks = {}

    def open_bag(name):
        stat = rng.choice(list(GEAR))
        rarity = rng.choices(range(7), BAGS[name][2])[0]
        gear[stat] = max(gear[stat], GEAR[stat][rarity])

    def drink(buff):
        if paid_drinks:
            return PAID_DRINK
        return 2 if any(b == buff and m * 60 <= t < (m + 10) * 60 for m, b in FREE_DRINKS) else 1

    def buy_permanent(currency, wallet):
        """Compra o próximo nó e a próxima máquina, se o saldo der. Retorna o saldo."""
        nonlocal machine_share, clicks
        while nodes and nodes[0][1] == currency and wallet >= nodes[0][2]:
            name, _, cost, bonuses = nodes.pop(0)
            wallet -= cost
            marks[name] = t / 60
            for stat, factor in bonuses.items():
                bonus[stat] *= factor
            if name == "AutoShoot":
                clicks = 1.0
            elif name == "DiamondBall":
                meta["DiamondBall"] = 1
        for machine in list(machines):
            name, machine_currency, cost, share = machine
            if layer == 2 and machine_currency == currency and wallet >= cost:
                machines.remove(machine)
                wallet -= cost
                machine_share += share
                marks[name] = t / 60
        return wallet

    seconds = PROGRESS_HOURS * 3600
    while t < seconds:
        levels = {n: 0 for n in UPGRADES}
        wallet, start, bags_opened = 0.0, t, 0
        rate = 0.0
        while (t - start < cycle or wallet < SHOOT_PER_REBIRTH) and t < seconds:
            luck = luck_pass * (1 + gear["Luck"]) * drink("Luck")
            permanent = passes * bonus["Shoot"] * bonus["Rate"] * (1 + gear["Shoot"]) * (1 + gear["Rate"])
            speed = clicks * permanent * drink("Shoot") * (LAYER2_SHOOT if layer == 2 else 1)
            # GetIncome: sem cestas raras, drinks nem camada
            plain = permanent * (
                value(UPGRADES, "ShootRate", levels["ShootRate"]) / COOLDOWN
                * value(UPGRADES, "ShootValue", levels["ShootValue"])
                * value(UPGRADES, "BasketAmount", levels["BasketAmount"])
                * value(REBIRTH_UPGRADES, "ShootMultiplier", meta["ShootMultiplier"]) * ball_shoot(meta))
            best_income = max(best_income, plain)
            active = income(levels, meta, speed, luck)
            rate = active + plain * machine_share
            for minute, income_seconds, minimum in PLAYTIME_SHOOT:
                if t == minute * 60:
                    wallet += max(best_income * income_seconds, minimum)
            wallet += rate
            t += 1
            if layer == 1 and active * BOSS_DURATION > BOSS_SCORE:
                layer = 2
                marks["Boss1"] = t / 60
            while True:
                buy = best_buy(levels, meta, speed, luck)
                if not buy or wallet < buy[2] or buy[0] > max(cycle - (t - start), SHOOT_PER_REBIRTH / rate):
                    break
                wallet -= buy[2]
                levels[buy[1]] += 1
            wallet = buy_permanent("Shoot", wallet)
            if bags_opened < 3 and wallet >= 4 * BAGS["GymBag"][1]:
                wallet -= BAGS["GymBag"][1]
                bags_opened += 1
                open_bag("GymBag")
        if wallet < SHOOT_PER_REBIRTH:
            break
        multiplier = (value(REBIRTH_UPGRADES, "RebirthMultiplier", meta["RebirthMultiplier"])
                      * bonus["Rebirth"] * (1 + gear["Rebirth"]) * drink("Rebirth"))
        rebirths += int(int(wallet // SHOOT_PER_REBIRTH) * multiplier)
        rebirths = buy_permanent("Rebirths", rebirths)
        if layer == 2 and rebirths >= 4 * BAGS["ProBag"][1]:
            rebirths -= BAGS["ProBag"][1]
            open_bag("ProBag")
        rebirths = buy_rebirth_upgrades(rebirths, meta)
        if meta["GoldenBall"]:
            marks.setdefault("GoldenBall", t / 60)
    return marks


def print_progress(pool):
    cases = (
        ("casual (60% do clique), drinks grátis", 0.6, 1, 1, False),
        ("clique no máximo, drinks grátis", 1.0, 1, 1, False),
        ("clique no máximo, drinks pagos sempre ativos", 1.0, 1, 1, True),
        ("clique no máximo, todos os passes e drinks pagos", 1.0, 5, 2, True),
    )
    jobs = [case[1:] + (cycle, seed) for case in cases for cycle in PROGRESS_CYCLES for seed in range(SEEDS)]
    results = iter(pool.map(progress, jobs, chunksize=1))
    names = [n[0] for n in NODES] + ["GoldenBall"] + ["Boss1"] + [m[0] for m in MACHINES]
    print(f"\n== Marcos do estágio 1, em minutos (mediana de {SEEDS} sorteios; '-' = não chegou em {PROGRESS_HOURS} h) ==")
    for case in cases:
        print(case[0])
        for cycle in PROGRESS_CYCLES:
            runs = [next(results) for _ in range(SEEDS)]
            shown = []
            for name in names:
                time = median(run.get(name, math.inf) for run in runs)
                shown.append(f"{name} {'-' if time == math.inf else format(time, '.0f')}")
            print(f"  Rebirth a cada {cycle:>4} s: " + "  ".join(shown))


if __name__ == "__main__":
    with Pool() as pool:
        print_progress(pool)
    cases = (
        ("casual (60% do clique), sem passes", 0.6, 1),
        ("clique no máximo, sem passes", 1.0, 1),
        ("clique no máximo, todos os passes de Shoot e sorte", 5.0, 2),
    )
    with Pool() as pool:
        jobs = [(speed, luck_pass, cycle, 10 * 3600) for _, speed, luck_pass in cases for cycle in CYCLES]
        histories = iter(pool.starmap(run, jobs, chunksize=1))
    for label, speed, luck_pass in cases:
        print(f"\n== {label} ==")
        runs = [next(histories) for _ in CYCLES]
        print(f"1º Rebirth em {min(r[0][0] for r in runs):.0f} s")
        for hours in (0.5, 1, 3, 10):
            states = [[h for h in r if h[0] <= hours * 3600] for r in runs]
            best = max((s[-1] for s in states if s), key=power)
            shown = "  ".join(f"{n} {v}/{len(REBIRTH_UPGRADES[n][0])}" for n, v in best[1].items() if n in REBIRTH_UPGRADES)
            print(f"{hours:>4} h: {shown}")
        times = "  ".join(f"{m}x: {minutes_to_max_shoot(speed, luck_pass, m):.0f} min" for m in (1, 10, 30, 60))
        print(f"Todos os upgrades de Shoot numa rodada, por ShootMultiplier: {times}")
