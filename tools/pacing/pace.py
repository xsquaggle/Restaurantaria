"""Pacing model for ROADMAP.md: one average new player, continuous play, 300 runs.
Every constant is a planning guess. Replace with measured values once analytics exist."""
import random, statistics
SEC_PER_PIZZA = 80     # make, bake (overlapped), cut, serve
DAY_OVERHEAD = 70      # first arrival, summary, shop
XP_PIZZA, XP_DAY = 20, 20
PAY = {"cheese": 12, "pepperoni": 15, "margherita": 15, "pepbasil": 18, "mushpep": 18, "garden": 21,
       "halfolive": 24, "hawaiian": 24, "meatlovers": 28, "veggie": 28}
LEVELS = [0, 60, 160, 270, 390, 520, 660, 810, 970, 1140, 1320, 1510, 1710]
STEP = 220
UNLOCK = {2: ["pepperoni"], 3: ["margherita", "pepbasil"], 4: ["mushpep"], 5: ["garden"], 6: ["halfolive"],
          7: ["hawaiian"], 9: ["meatlovers"], 10: ["veggie"]}
# name, price, level gate, star gate, effect, is a repair
SHOP = [("Tip jar", 20, 1, 0, {"coins": 1}, 0), ("Welcome mat", 30, 1, 0, {}, 0), ("Waiting bench", 60, 1, 0, {}, 0),
        ("Loyalty stamp", 50, 2, 0, {}, 0), ("Fix the second oven", 80, 2, 0, {}, 1),
        ("Patch the roof", 100, 2, 0, {"coins": 1}, 1), ("Striped awning", 120, 3, 0, {"guests": 1}, 0),
        ("Chalkboard", 130, 3, 0, {"coins": 1}, 0), ("Pete's radio", 140, 3, 0, {}, 0),
        ("Telephone", 160, 1, 2, {}, 0), ("Counter polish", 180, 4, 0, {"coins": 1}, 1),
        ("Gumball machine", 160, 4, 0, {}, 0), ("Big ladle", 140, 4, 0, {}, 0),
        ("New window glass", 240, 4, 0, {"guests": 1}, 1), ("Cash register", 260, 5, 0, {"coins": 1}, 0),
        ("Potted plants", 280, 5, 0, {}, 0), ("Fresh paint", 360, 5, 0, {"xp": 3}, 1),
        ("Portion cups", 160, 6, 0, {}, 0), ("Checked tables", 440, 6, 0, {"coins": 2}, 0),
        ("Manager computer", 450, 1, 3, {"guests": 1}, 0), ("New floor", 420, 7, 0, {}, 1),
        ("Pete's wheel cutter", 350, 7, 0, {}, 0), ("Bread oven", 600, 8, 0, {"side": 1}, 0),
        ("Hanging lights", 650, 8, 0, {"coins": 2}, 1), ("Neon OPEN sign", 800, 9, 0, {"guests": 1}, 0),
        ("Arcade cabinet", 700, 1, 4, {}, 0), ("Stone oven", 900, 1, 4, {}, 0)]


def level_of(xp):
    lvl = sum(1 for t in LEVELS if xp >= t)
    return lvl + int((xp - LEVELS[-1]) // STEP) if xp >= LEVELS[-1] else lvl


def run(seed):
    R = random.Random(seed)
    t = xp = coins = earned = day = pizzas = medals = regulars = raves = star = points = 0
    lvl, owned, recipes, serves, punches, ev = 1, [], ["cheese"], {}, {}, {}

    def mark(k):
        ev.setdefault(k, t / 60)

    while t < 420 * 60:
        day += 1
        dow = (day - 1) % 7
        eff = lambda k: sum(e.get(k, 0) for n, p, l, s, e, r in SHOP if n in owned)
        guests = 1 if day == 1 else min(8, 3 + eff("guests") + (dow == 4) + (points >= 6))
        bonus = eff("coins") + min(3, points // 4) + (2 if dow == 4 and day > 1 else 0)
        pool = 3 + 2 * ("Striped awning" in owned) + 2 * ("Neon OPEN sign" in owned) + max(0, star - 1)
        skill = 0.78 + 0.12 * min(1, pizzas / 60)
        dc = dx = 0
        for g in range(guests + (1 if "Telephone" in owned and day > 1 else 0)):
            grade = max(0.3, min(1.0, R.gauss(skill, 0.09)))
            dish = R.choice(recipes + recipes[-2:])
            pay = round(PAY[dish] * grade * 0.96) + bonus
            if g >= guests:
                pay = round(pay * 1.5)
            if "Bread oven" in owned and R.random() < 0.5:
                pay += 8
                t += 15
            if "Gumball machine" in owned and g % 3 == 2:
                pay += 2
            n = serves.get(dish, 0)
            pay += (n >= 3) + (n >= 10) + (n >= 25)
            who = R.randrange(pool)
            if "Loyalty stamp" in owned and grade >= 0.8:
                punches[who] = punches.get(who, 0) + 1
                if punches[who] == 5:
                    regulars += 1
                    mark("regular %d" % regulars)
            if punches.get(who, 0) >= 5:
                pay += 2
            if grade >= 0.85:
                serves[dish] = n + 1
                if serves[dish] in (3, 10, 25):
                    medals += 1
                    mark("medal %d" % medals)
            dc += pay
            dx += round(XP_PIZZA * grade) + eff("xp")
            t += SEC_PER_PIZZA
            pizzas += 1
            if dow == 6 and g == guests - 1 and grade >= 0.9:
                raves += 1
                mark("rave %d" % raves)
        dc += 5 if day > 1 else 0
        t += DAY_OVERHEAD
        xp += dx + XP_DAY
        coins += dc
        earned += dc
        while lvl < level_of(xp):
            lvl += 1
            points += 1
            recipes += UNLOCK.get(lvl, [])
            mark("LEVEL %d" % lvl)
        repairs = sum(1 for n, p, l, s, e, r in SHOP if n in owned and r)
        if star == 0:
            star = 1
            mark("STAR 1")
        if star == 1 and pizzas >= 15 and "Patch the roof" in owned and "Fix the second oven" in owned and lvl >= 3:
            star, points = 2, points + 1
            mark("STAR 2")
        if star == 2 and lvl >= 6 and len(owned) >= 10 and medals >= 4 and regulars >= 1:
            star, points = 3, points + 2
            mark("STAR 3")
        if star == 3 and raves >= 1 and lvl >= 9 and "Bread oven" in owned and medals >= 10 and regulars >= 3:
            star, points = 4, points + 2
            mark("STAR 4")
        if star == 4 and repairs >= 7 and lvl >= 12 and medals >= 20 and raves >= 3:
            star, points = 5, points + 3
            mark("STAR 5")
        while True:  # a sensible buyer: repairs and earning pieces first, then cheapest
            can = [s for s in SHOP if s[0] not in owned and s[2] <= lvl and s[3] <= star and s[1] <= coins]
            if not can:
                break
            s = min(can, key=lambda s: (0 if (s[5] or s[4]) else 1, s[1]))
            owned.append(s[0])
            coins -= s[1]
            mark("buy " + s[0])
        if dow == 6:
            mark("week %d paper" % (day // 7))
        for m in (30, 60, 90, 120, 180):
            if t / 60 >= m and "at %d min" % m not in ev:
                ev["at %d min" % m] = "pizzas %d, days %d, earned %d, owned %d, guests %d, points %d" % (
                    pizzas, day, earned, len(owned), guests, points)
    return ev


if __name__ == "__main__":
    runs = [run(s) for s in range(300)]
    timed = {k for r in runs for k in r if not k.startswith("at ")}
    med = {k: statistics.median([r.get(k, 999) for r in runs]) for k in timed}
    for k in sorted(timed, key=med.get):
        print("%6.0f min  %s" % (med[k], k) if med[k] < 999 else "    later   %s" % k)
    for m in (30, 60, 90, 120, 180):
        print("seed 0, at %d min: %s" % (m, runs[0].get("at %d min" % m)))
