import hashlib
import os
import re
from dataclasses import dataclass
from pathlib import Path

LINE_SPLIT_RE = re.compile(r"[\r\n]+")


class WordBankError(RuntimeError):
    pass


def kind_filename(kind: tuple[str, int]) -> str:
    return f"{kind[0]}-{kind[1]}.txt"


def parse_kind(filename: str) -> tuple[str, int] | None:
    if not filename.endswith(".txt"):
        return None
    stem = filename[:-4]
    parts = stem.split("-", 1)
    if len(parts) != 2:
        return None
    prefix, raw_len = parts
    if prefix not in ("valid", "answer", "lock"):
        return None
    if not raw_len.isascii() or not raw_len.isdigit():
        return None
    length = int(raw_len)
    if length <= 0:
        return None
    return (prefix, length)


def _build_valid_sets(
    lists: dict[tuple[str, int], tuple[str, ...]],
) -> dict[int, frozenset[str]]:
    buckets: dict[int, set[str]] = {}
    for (prefix, length), words in lists.items():
        if prefix in ("valid", "answer"):
            buckets.setdefault(length, set()).update(words)
    return {length: frozenset(words) for length, words in buckets.items()}


def _hash_from_lists(lists: dict[tuple[str, int], tuple[str, ...]]) -> str:
    sorted_kinds = sorted(lists.keys(), key=kind_filename)
    hasher = hashlib.sha256()
    for kind in sorted_kinds:
        words = lists[kind]
        if words:
            serialized = "\n".join(words) + "\n"
            hasher.update(serialized.encode("utf-8"))
    return hasher.hexdigest()[:12]


@dataclass(frozen=True)
class WordBank:
    lists: dict[tuple[str, int], tuple[str, ...]]
    valid_sets: dict[int, frozenset[str]]
    lists_hash: str

    def answers(self, length: int) -> tuple[str, ...]:
        return self.lists.get(("answer", length), ())

    def is_valid_guess(self, word: str, length: int) -> bool:
        if len(word) != length:
            return False
        valid = self.valid_sets.get(length)
        return valid is not None and word in valid

    def lock(self, length: int) -> tuple[str, ...]:
        return self.lists.get(("lock", length), ())

    def lock_words(self, lengths: tuple[int, ...]) -> tuple[str, ...]:
        result: list[str] = []
        for length in lengths:
            result.extend(self.lock(length))
        return tuple(result)


def bank_from_lists(raw_lists: dict[str, list[str]]) -> WordBank:
    parsed: dict[tuple[str, int], tuple[str, ...]] = {}
    for filename, words in raw_lists.items():
        kind = parse_kind(filename)
        if kind is not None:
            parsed[kind] = tuple(words)
    return WordBank(
        lists=parsed,
        valid_sets=_build_valid_sets(parsed),
        lists_hash=_hash_from_lists(parsed),
    )


def load_bank_from_directory(directory: Path) -> WordBank:
    try:
        entries = list(directory.iterdir())
    except OSError as exc:
        raise WordBankError(f"word lists directory missing: {directory}") from exc

    txt_files = sorted(
        (entry for entry in entries if entry.suffix == ".txt"),
        key=lambda p: p.name,
    )
    if not txt_files:
        raise WordBankError(f"no word lists found in: {directory}")

    hasher = hashlib.sha256()
    parsed: dict[tuple[str, int], tuple[str, ...]] = {}

    for file_path in txt_files:
        try:
            data = file_path.read_bytes()
        except OSError as exc:
            raise WordBankError(f"unreadable word list: {file_path.name}") from exc
        hasher.update(data)
        kind = parse_kind(file_path.name)
        if kind is not None:
            try:
                content = data.decode("utf-8")
            except UnicodeDecodeError:
                continue
            words = tuple(w for w in LINE_SPLIT_RE.split(content) if w)
            parsed[kind] = words

    return WordBank(
        lists=parsed,
        valid_sets=_build_valid_sets(parsed),
        lists_hash=hasher.hexdigest()[:12],
    )


def default_words_dir() -> Path:
    override = os.environ.get("HARFSEL_WORDS_DIR")
    if override:
        return Path(override)
    repo_root = Path(__file__).resolve().parents[3]
    return repo_root / "Packages" / "HarfselKit" / "Sources" / "HarfselKit" / "Resources" / "words"


_CACHE_KEY: tuple[str, tuple[tuple[str, int, int], ...]] | None = None
_CACHE_BANK: WordBank | None = None


def bundled_bank() -> WordBank:
    global _CACHE_KEY, _CACHE_BANK
    directory = default_words_dir()
    try:
        entries = sorted(
            (e for e in directory.iterdir() if e.suffix == ".txt"),
            key=lambda p: p.name,
        )
    except OSError as exc:
        raise WordBankError(f"word lists directory missing: {directory}") from exc

    if not entries:
        raise WordBankError(f"no word lists found in: {directory}")

    sig_items: list[tuple[str, int, int]] = []
    for entry in entries:
        try:
            st = entry.stat()
        except OSError as exc:
            raise WordBankError(f"unreadable word list: {entry.name}") from exc
        sig_items.append((entry.name, st.st_mtime_ns, st.st_size))

    key = (str(directory.resolve()), tuple(sig_items))
    if _CACHE_KEY == key and _CACHE_BANK is not None:
        return _CACHE_BANK

    bank = load_bank_from_directory(directory)
    _CACHE_KEY = key
    _CACHE_BANK = bank
    return bank


def lists_hash() -> str:
    return bundled_bank().lists_hash
