"""Simula a economia com os 4 upgrades juntos (valores esperados, sem variância).

Espelha src/Systems/Upgrade/Config.luau e src/Shared/ShotConfig.luau.
Se mudar um deles, atualize as constantes abaixo.

Uso: python3 tools/simulate_economy.py
"""

UPGRADES = {
    # nome: (custo base, fator, nível máximo, valor base, incremento)
    "ShootValue": (10, 1.12, 100, 1, 1),
    "ShootRate": (100, 4, 6, 1, 0.25),
    "ShootLuck": (500, 1.35, 20, 1, 0.1),
    "BasketAmount": (1000, 6, 6, 1, 1),
}
COOLDOWN = 1.0
RARES = [(1 / 10000, 500), (1 / 2500, 50), (1 / 500, 25), (1 / 20, 3)]  # (chance, multiplicador)

# Requisito: Shoot ganho na rodada (não o saldo), para não punir quem compra upgrades
REBIRTH_BASE = 100_000
REBIRTH_GROWTH = 3
FIRST_REBIRTHS = 6
DT = 0.25


def cost(name, level):
    base, growth, *_ = UPGRADES[name]
    return int(base * growth**level)


def value(name, level):
    _, _, _, base, inc = UPGRADES[name]
    return base + inc * level


def luck_bonus(luck):
    # Esperança do multiplicador de raridade (as faixas não se sobrepõem)
    return 1 + sum(c * luck * (m - 1) for c, m in RARES)


def income(levels, click_rate):
    shots = value("ShootRate", levels["ShootRate"]) / COOLDOWN * click_rate
    per_shot = (
        value("ShootValue", levels["ShootValue"])
        * value("BasketAmount", levels["BasketAmount"])
        * luck_bonus(value("ShootLuck", levels["ShootLuck"]))
    )
    return shots * per_shot


def best_buy(levels, click_rate):
    """Upgrade com menor tempo de retorno (custo / ganho de renda)."""
    now = income(levels, click_rate)
    best = None
    for name, (_, _, max_level, *_rest) in UPGRADES.items():
        if levels[name] >= max_level:
            continue
        nxt = dict(levels, **{name: levels[name] + 1})
        gain = income(nxt, click_rate) - now
        c = cost(name, levels[name])
        payback = c / gain
        if best is None or payback < best[0]:
            best = (payback, name, c)
    return best


def run(click_rate, multiplier, target, verbose=False):
    levels = {n: 0 for n in UPGRADES}
    wallet = earned = t = 0.0
    log = []
    while earned < target and t < 4 * 3600:
        gain = income(levels, click_rate) * multiplier * DT
        wallet += gain
        earned += gain
        t += DT
        while True:
            buy = best_buy(levels, click_rate)
            if not buy or wallet < buy[2]:
                break
            wallet -= buy[2]
            levels[buy[1]] += 1
            if levels[buy[1]] == 1:
                log.append((round(t), buy[1]))
    return t, levels, log


def fmt(seconds):
    return f"{int(seconds // 60)}m{int(seconds % 60):02d}s"


if __name__ == "__main__":
    for click_rate, label in ((1.0, "clique no máximo"), (0.6, "casual (60% do máximo)")):
        print(f"\n== {label} ==")
        total = 0.0
        for n in range(FIRST_REBIRTHS):
            target = REBIRTH_BASE * REBIRTH_GROWTH**n
            t, levels, log = run(click_rate, 1 + n, target)
            total += t
            print(
                f"rebirth {n + 1}: requisito {target:>10,.0f}  duração {fmt(t):>8}  total {fmt(total):>8}"
                f"  níveis {levels}"
            )
            if n == 0:
                print("  primeira compra de cada upgrade:", [(fmt(s), u) for s, u in log])
