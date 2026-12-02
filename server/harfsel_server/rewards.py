LEAGUES = (("Elmas", 1500), ("Altın", 800), ("Gümüş", 300), ("Bronz", 0))
TROPHY_DELTA = {1: 30, 2: 10, 3: -12}
PLACEMENT_COINS = {1: 40, 2: 20, 3: 10}


def league(trophies):
    return next(name for name, floor in LEAGUES if trophies >= floor)


def match_coins(score, rank):
    return max(0, score) // 50 + PLACEMENT_COINS.get(rank, 0)


def solo_coins(score):
    return max(0, score) // 100


def trophy_change(current, rank):
    return max(0, current + TROPHY_DELTA.get(rank, TROPHY_DELTA[3])) - current


def rank_entries(entries):
    ordered = sorted(entries, key=lambda e: (-e["score"], e["finishedAt"], e["slot"]))
    return [dict(entry, rank=index + 1) for index, entry in enumerate(ordered)]
