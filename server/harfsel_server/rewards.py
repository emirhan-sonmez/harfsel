LEAGUES = (("Elmas", 1500), ("Altın", 800), ("Gümüş", 300), ("Bronz", 0))
TROPHY_DELTA = {1: 30, 2: 10, 3: -12}
COIN_POINTS = 70
COIN_CAP = 300


def league(trophies):
    return next(name for name, floor in LEAGUES if trophies >= floor)


def coins_for(points):
    return min(COIN_CAP, -(-max(0, points) // COIN_POINTS))


def match_coins(score, rank):
    return coins_for(score)


def solo_coins(final_score, kasa):
    return coins_for(final_score if final_score > 0 else kasa)


def trophy_change(current, rank):
    return max(0, current + TROPHY_DELTA.get(rank, TROPHY_DELTA[3])) - current


def rank_entries(entries):
    ordered = sorted(entries, key=lambda e: (-e["score"], e["finishedAt"], e["slot"]))
    return [dict(entry, rank=index + 1) for index, entry in enumerate(ordered)]
