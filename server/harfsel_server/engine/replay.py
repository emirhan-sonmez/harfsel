from dataclasses import replace
from .bank import WordBank, bank_from_lists, bundled_bank
from .config import STANDARD, GameConfig
from .reducer import reduce, start
from .state import VALID_MODES, RunEvent, RunState

CURRENT_VERSION = 3
SUPPORTED_VERSIONS = (1, 2, 3)
SIMPLE_EVENTS = frozenset(
    {
        "start",
        "timeout",
        "skip",
        "bank",
        "continue",
        "superAccept",
        "superDecline",
        "lockTick",
        "lockHold",
    }
)
TEXT_EVENTS = frozenset({"guess", "lockGuess"})
MAX_SEED = (1 << 64) - 1


def _is_int(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def parse_event(raw: object) -> RunEvent:
    if not isinstance(raw, dict):
        raise ValueError("event must be a dict")
    t = raw.get("t")
    if not _is_int(t):
        raise ValueError("event timestamp must be an int")
    kind = raw.get("e")
    if not isinstance(kind, str):
        raise ValueError("event kind must be a str")
    if kind in TEXT_EVENTS:
        text = raw.get("s")
        if not isinstance(text, str):
            raise ValueError(f"event {kind} requires string text")
        return RunEvent(t=t, kind=kind, text=text)
    if kind in SIMPLE_EVENTS:
        return RunEvent(t=t, kind=kind, text=None)
    raise ValueError(f"unknown event kind: {kind}")


def parse_mode(log: object) -> str:
    if not isinstance(log, dict):
        raise ValueError("log must be a dict")
    mode_raw = log.get("m")
    if mode_raw is None:
        return "solo"
    if isinstance(mode_raw, str) and mode_raw in VALID_MODES:
        return mode_raw
    raise ValueError(f"invalid mode: {mode_raw}")


def parse_log(log: object) -> tuple[int, tuple[RunEvent, ...]]:
    if not isinstance(log, dict):
        raise ValueError("log must be a dict")
    version = log.get("v")
    if not _is_int(version) or version not in SUPPORTED_VERSIONS:
        raise ValueError(f"unsupported version: {version}")
    parse_mode(log)
    seed_raw = log.get("seed")
    if not isinstance(seed_raw, str) or not seed_raw.isascii() or not seed_raw.isdigit():
        raise ValueError(f"invalid seed: {seed_raw}")
    seed = int(seed_raw)
    if seed > MAX_SEED:
        raise ValueError(f"seed out of range: {seed_raw}")
    raw_events = log.get("events")
    if not isinstance(raw_events, list):
        raise ValueError("events must be a list")
    events = tuple(parse_event(item) for item in raw_events)
    return seed, events


def config_for_version(version: int, config: GameConfig) -> GameConfig:
    if config is not STANDARD or version not in (1, 2):
        return config
    legacy = replace(
        config,
        stage1_word_count=5,
        stage2_word_count=5,
        stage1_threshold=550,
        stage2_threshold=950,
        lock_hold_ms=0,
        eliminated_keeps_kasa=False,
    )
    if version == 1:
        return replace(legacy, word_gap_ms=0)
    return legacy


def state_summary(state: RunState) -> dict:
    return {
        "finished": state.phase.is_finished,
        "phase": state.phase.canonical_name,
        "kasa": state.kasa,
        "finalScore": state.final_score,
        "stageScores": list(state.stage_scores),
        "mode": state.mode,
    }


def replay_state(
    log: dict,
    bank: WordBank,
    config: GameConfig = STANDARD,
) -> RunState:
    seed, events = parse_log(log)
    mode = parse_mode(log)
    config = config_for_version(log.get("v"), config)
    state = start(seed, bank, config, mode=mode)
    for event in events:
        state = reduce(state, event, bank, config)
    return state


def replay_with_bank(
    log: dict,
    bank_lists: dict[str, list[str]],
    config: GameConfig = STANDARD,
) -> dict:
    bank = bank_from_lists(bank_lists)
    return state_summary(replay_state(log, bank, config))


def replay(log: dict, config: GameConfig = STANDARD) -> dict:
    bank = bundled_bank()
    return state_summary(replay_state(log, bank, config))
