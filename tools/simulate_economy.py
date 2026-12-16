"""Simula a economia com os upgrades de Shoot e de Rebirth (valores esperados, sem variância).

Espelha src/Systems/Upgrade/Config.luau, src/Shared/ShotConfig.luau e src/Shared/RebirthConfig.luau.
Se mudar um deles, atualize as constantes abaixo.

O jogador simulado faz Rebirth ao juntar GOAL Rebirths base, compra os upgrades de Shoot
de menor tempo de retorno e, depois de cada Rebirth, o upgrade de Rebirth com mais ganho por custo.
Ignora o voo da bola, o presente de boas-vindas e o tempo gasto para clicar nos boards.

Uso: python3 tools/simulate_economy.py
"""
import math

UPGRADES = {
    # nome: (custo base, fator, nível máximo, valor base, incremento)
    "ShootValue": (10, 1.12, 100, 1, 1),
    "ShootRate": (100, 4, 6, 1, 0.25),
    "ShootLuck": (500, 1.35, 20, 1, 0.1),
    "BasketAmount": (1000, 6, 6, 1, 1),
}
REBIRTH_UPGRADES = {
    "ShootMultiplier": (1, 1.25, 99, 1, 1),
    "RebirthMultiplier": (5, 1.4, 99, 1, 1),
    "ShootDiscount": (3, 1.4, 25, 0, 0.02),
    "RareValue": (5, 1.5, 20, 1, 0.1),
}
COOLDOWN = 1.0
RARES = [(1 / 10000, 500), (1 / 2500, 50), (1 / 500, 25), (1 / 20, 3)]  # (chance, multiplicador)
SHOOT_PER_REBIRTH = 1000
DT = 0.25


def value(table, name, level):
    _, _, _, base, inc = table[name]
    return base + inc * level


def price(table, name, level, discount=0.0):
    base, growth, *_ = table[name]
    return math.floor(base * growth**level * (1 - discount) + 1e-6)


def income(levels, meta, click_rate):
    """Shoot esperado por segundo."""
    luck = value(UPGRADES, "ShootLuck", levels["ShootLuck"])
    rare_value = value(REBIRTH_UPGRADES, "RareValue", meta["RareValue"])
    rare_bonus = 1 + sum(c * luck * (m * rare_value - 1) for c, m in RARES)
    return (
        value(UPGRADES, "ShootRate", levels["ShootRate"]) / COOLDOWN * click_rate
        * value(UPGRADES, "ShootValue", levels["ShootValue"])
        * value(UPGRADES, "BasketAmount", levels["BasketAmount"])
        * value(REBIRTH_UPGRADES, "ShootMultiplier", meta["ShootMultiplier"])
        * rare_bonus
    )


def best_buy(levels, meta, click_rate):
    """Upgrade de Shoot com menor tempo de retorno: (tempo, nome, preço)."""
    now = income(levels, meta, click_rate)
    discount = value(REBIRTH_UPGRADES, "ShootDiscount", meta["ShootDiscount"])
    options = []
    for name, (_, _, max_level, *_rest) in UPGRADES.items():
        if levels[name] >= max_level:
            continue
        gain = income(dict(levels, **{name: levels[name] + 1}), meta, click_rate) - now
        cost = price(UPGRADES, name, levels[name], discount)
        options.append((cost / gain, name, cost))
    return min(options) if options else None


def buy_rebirth_upgrades(rebirths, meta):
    typical = {"ShootValue": 30, "ShootRate": 3, "ShootLuck": 5, "BasketAmount": 2}
    while True:
        options = []
        for name, (_, _, max_level, *_rest) in REBIRTH_UPGRADES.items():
            level = meta[name]
            if level >= max_level:
                continue
            nxt = dict(meta, **{name: level + 1})
            if name == "RebirthMultiplier":
                ratio = value(REBIRTH_UPGRADES, name, level + 1) / value(REBIRTH_UPGRADES, name, level)
            elif name == "ShootDiscount":
                ratio = (1 - value(REBIRTH_UPGRADES, name, level)) / (1 - value(REBIRTH_UPGRADES, name, level + 1))
            else:
                ratio = income(typical, nxt, 1) / income(typical, meta, 1)
            cost = price(REBIRTH_UPGRADES, name, level)
            options.append((cost / math.log(ratio), name, cost))
        if not options:
            return rebirths
        _, name, cost = min(options)
        if rebirths < cost:  # junta para o melhor
            return rebirths
        rebirths -= cost
        meta[name] += 1


def run(click_rate, goal, seconds):
    meta = {n: 0 for n in REBIRTH_UPGRADES}
    rebirths = t = 0.0
    history = []  # (tempo, duração do ciclo, níveis de rebirth)
    target = goal * SHOOT_PER_REBIRTH
    while t < seconds:
        levels = {n: 0 for n in UPGRADES}
        wallet, start = 0.0, t
        while wallet < target and t < seconds:
            wallet += income(levels, meta, click_rate) * DT
            t += DT
            while wallet < target:
                buy = best_buy(levels, meta, click_rate)
                # Não compra o que demora mais para se pagar do que o resto do ciclo
                if not buy or wallet < buy[2] or buy[0] > target / income(levels, meta, click_rate):
                    break
                wallet -= buy[2]
                levels[buy[1]] += 1
        if wallet < target:
            break
        multiplier = value(REBIRTH_UPGRADES, "RebirthMultiplier", meta["RebirthMultiplier"])
        rebirths = buy_rebirth_upgrades(rebirths + int(wallet // SHOOT_PER_REBIRTH) * multiplier, meta)
        history.append((t, t - start, dict(meta)))
    return history


if __name__ == "__main__":
    for click_rate, label in ((1.0, "clique no máximo"), (0.6, "casual (60% do máximo)")):
        for goal in (1, 5, 20):
            history = run(click_rate, goal, 10 * 3600)
            print(f"\n== {label}, rebirth a cada {goal} base: 1º em {history[0][0]:.0f} s ==")
            for hours in (0.5, 1, 3, 10):
                done = [h for h in history if h[0] <= hours * 3600]
                if done:
                    _, cycle, meta = done[-1]
                    levels = "  ".join(f"{n} {v}/{REBIRTH_UPGRADES[n][2]}" for n, v in meta.items())
                    print(f"{hours:>4} h: ciclo {cycle:>3.0f} s  {levels}")
