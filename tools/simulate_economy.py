"""Simula a economia com os upgrades de Shoot e de Rebirth (valores esperados, sem variância).

Espelha src/Systems/Upgrade/Config.luau, src/Shared/ShotConfig.luau e src/Shared/RebirthConfig.luau.
Se mudar um deles, atualize as constantes abaixo.

O jogador simulado faz Rebirth a cada `cycle` segundos (ou quando juntar o 1º Rebirth, se demorar
mais), compra os upgrades de Shoot que se pagam até o fim do ciclo e, depois de cada Rebirth, o
upgrade de Rebirth com mais ganho por custo. Para cada caso, mostra o melhor ciclo entre CYCLES.
Ignora o voo da bola, o presente de boas-vindas e o tempo gasto para clicar nos boards.

Uso: python3 tools/simulate_economy.py
"""
import math

UPGRADES = {
    # nome: (custos por nível, valor base, incremento)
    "ShootValue": ([10 * 1.12**i for i in range(100)], 1, 1),
    "ShootRate": ([100 * 4**i for i in range(6)], 1, 0.25),
    "ShootLuck": ([10e3, 250e3, 5e6, 50e6, 500e6], 1, 0.2),
    "BasketAmount": ([1e3, 100e3, 1e6, 100e6, 1e9], 1, 1),
}
REBIRTH_UPGRADES = {
    "ShootMultiplier": ([1.4**i for i in range(99)], 1, 1),
    "RebirthMultiplier": ([10 * 2**i for i in range(99)], 1, 1),
    "ShootDiscount": ([25 * 2**i for i in range(25)], 0, 0.02),
    "RareValue": ([25 * 2.2**i for i in range(20)], 1, 0.1),
}
COOLDOWN = 1.0
RARES = [(1 / 10000, 500), (1 / 2500, 50), (1 / 500, 25), (1 / 20, 3)]  # (chance, multiplicador)
SHOOT_PER_REBIRTH = 1000
CYCLES = (30, 60, 180, 600)
DT = 0.5


def value(table, name, level):
    _, base, inc = table[name]
    return base + inc * level


def price(table, name, level, discount=0.0):
    return math.floor(table[name][0][level] * (1 - discount) + 1e-6)


def income(levels, meta, speed, luck_pass=1):
    """Shoot esperado por segundo. `speed` junta o ritmo de clique e os passes de Shoot."""
    luck = value(UPGRADES, "ShootLuck", levels["ShootLuck"]) * luck_pass
    rare_value = value(REBIRTH_UPGRADES, "RareValue", meta["RareValue"])
    rare_bonus = 1 + sum(c * luck * (m * rare_value - 1) for c, m in RARES)
    return (
        value(UPGRADES, "ShootRate", levels["ShootRate"]) / COOLDOWN * speed
        * value(UPGRADES, "ShootValue", levels["ShootValue"])
        * value(UPGRADES, "BasketAmount", levels["BasketAmount"])
        * value(REBIRTH_UPGRADES, "ShootMultiplier", meta["ShootMultiplier"])
        * rare_bonus
    )


def best_buy(levels, meta, speed, luck_pass):
    """Upgrade de Shoot com menor tempo de retorno: (tempo, nome, preço)."""
    now = income(levels, meta, speed, luck_pass)
    discount = value(REBIRTH_UPGRADES, "ShootDiscount", meta["ShootDiscount"])
    options = []
    for name, (costs, *_rest) in UPGRADES.items():
        if levels[name] >= len(costs):
            continue
        gain = income(dict(levels, **{name: levels[name] + 1}), meta, speed, luck_pass) - now
        cost = price(UPGRADES, name, levels[name], discount)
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
            elif name == "ShootDiscount":
                ratio = (1 - value(REBIRTH_UPGRADES, name, level)) / (1 - value(REBIRTH_UPGRADES, name, level + 1))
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


if __name__ == "__main__":
    cases = (
        ("casual (60% do clique), sem passes", 0.6, 1),
        ("clique no máximo, sem passes", 1.0, 1),
        ("clique no máximo, todos os passes de Shoot e sorte", 5.0, 2),
    )
    for label, speed, luck_pass in cases:
        print(f"\n== {label} ==")
        runs = [run(speed, luck_pass, cycle, 10 * 3600) for cycle in CYCLES]
        print(f"1º Rebirth em {min(r[0][0] for r in runs):.0f} s")
        for hours in (0.5, 1, 3, 10):
            states = [[h for h in r if h[0] <= hours * 3600] for r in runs]
            best = max((s[-1] for s in states if s), key=power)
            shown = "  ".join(f"{n} {v}/{len(REBIRTH_UPGRADES[n][0])}" for n, v in best[1].items())
            print(f"{hours:>4} h: {shown}")
        times = "  ".join(f"{m}x: {minutes_to_max_shoot(speed, luck_pass, m):.0f} min" for m in (1, 10, 30, 60))
        print(f"Todos os upgrades de Shoot numa rodada, por ShootMultiplier: {times}")
