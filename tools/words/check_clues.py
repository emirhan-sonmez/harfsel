#!/usr/bin/env python3
"""Verify App/Resources/lock-clues.tsv against Harfsel lock word lists."""

from __future__ import annotations

import pathlib
import sys
import unicodedata

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
WORDS_DIR = REPO_ROOT / "Packages" / "HarfselKit" / "Sources" / "HarfselKit" / "Resources" / "words"
CLUES_PATH = REPO_ROOT / "App" / "Resources" / "lock-clues.tsv"
LOCK_LENGTHS = (9, 10, 11, 12)

MIN_WORDS = 2
MAX_WORDS = 7
MAX_CHARS = 45
PREFIX_LEN = 5


def tr_lower(text: str) -> str:
    """Lowercase text using Turkish case rules (I -> ı, İ -> i) and NFC normalization."""
    nfc = unicodedata.normalize("NFC", text)
    mapped = nfc.replace("I", "ı").replace("İ", "i").lower()
    return unicodedata.normalize("NFC", mapped)


def load_lock_words() -> tuple[list[str], list[str]]:
    errors: list[str] = []
    all_words: list[str] = []
    seen: set[str] = set()

    for length in LOCK_LENGTHS:
        path = WORDS_DIR / f"lock-{length}.txt"
        if not path.is_file():
            errors.append(f"Missing lock list: {path}")
            continue

        raw = path.read_bytes()
        if b"\r" in raw:
            errors.append(f"{path.name}: contains CR characters (must use LF)")
        if not raw.endswith(b"\n"):
            errors.append(f"{path.name}: missing trailing newline")

        text = raw.decode("utf-8")
        lines = text.splitlines()
        if lines != sorted(lines):
            errors.append(f"{path.name}: not sorted in UTF-8/str order")
        if len(lines) != len(set(lines)):
            errors.append(f"{path.name}: contains duplicate entries")

        for idx, word in enumerate(lines, start=1):
            if len(word) != length:
                errors.append(f"{path.name}:{idx}: '{word}' has length {len(word)}, expected {length}")
            if word != tr_lower(word):
                errors.append(f"{path.name}:{idx}: '{word}' is not Turkish-lowercased NFC")
            if word in seen:
                errors.append(f"{path.name}:{idx}: duplicate lock word '{word}' across lists")
            seen.add(word)
            all_words.append(word)

    return all_words, errors


def check_clues() -> list[str]:
    lock_words, errors = load_lock_words()
    lock_set = set(lock_words)

    if not CLUES_PATH.is_file():
        errors.append(f"Missing clues file: {CLUES_PATH}")
        return errors

    raw = CLUES_PATH.read_bytes()
    if b"\r" in raw:
        errors.append(f"{CLUES_PATH}: contains CR characters (must use LF)")
    if not raw.endswith(b"\n"):
        errors.append(f"{CLUES_PATH}: missing trailing newline")

    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        errors.append(f"{CLUES_PATH}: invalid UTF-8: {exc}")
        return errors

    lines = text.splitlines()
    clue_words: list[str] = []
    seen_words: dict[str, int] = {}

    for lineno, line in enumerate(lines, start=1):
        if not line:
            errors.append(f"line {lineno}: empty line")
            continue
        parts = line.split("\t")
        if len(parts) != 2:
            errors.append(f"line {lineno}: expected exactly 1 TAB, got {len(parts) - 1}: {line!r}")
            continue

        word, clue = parts
        if word != word.strip() or not word:
            errors.append(f"line {lineno}: invalid word formatting: {word!r}")
        if clue != clue.strip() or not clue:
            errors.append(f"line {lineno} ({word}): empty or untrimmed clue: {clue!r}")
            continue

        if word in seen_words:
            errors.append(f"line {lineno} ({word}): duplicate clue (first at line {seen_words[word]})")
        else:
            seen_words[word] = lineno
        clue_words.append(word)

        if word not in lock_set:
            errors.append(f"line {lineno} ({word}): word is not in lock-9..lock-12 lists")

        token_count = len(clue.split())
        if not (MIN_WORDS <= token_count <= MAX_WORDS):
            errors.append(
                f"line {lineno} ({word}): word count {token_count} out of range [{MIN_WORDS}, {MAX_WORDS}]: {clue!r}"
            )

        char_count = len(clue)
        if char_count > MAX_CHARS:
            errors.append(
                f"line {lineno} ({word}): char count {char_count} exceeds {MAX_CHARS}: {clue!r}"
            )

        word_low = tr_lower(word)
        clue_low = tr_lower(clue)
        if word_low in clue_low:
            errors.append(f"line {lineno} ({word}): clue contains the word itself: {clue!r}")
        prefix = word_low[:PREFIX_LEN]
        if len(prefix) == PREFIX_LEN and prefix in clue_low:
            errors.append(
                f"line {lineno} ({word}): clue contains first {PREFIX_LEN} letters '{prefix}': {clue!r}"
            )

    if clue_words != sorted(clue_words):
        errors.append(f"{CLUES_PATH}: entries are not sorted in UTF-8/str order like the lock lists")

    missing = sorted(lock_set - set(seen_words))
    for word in missing:
        errors.append(f"missing clue for lock word: '{word}'")

    extra = sorted(set(seen_words) - lock_set)
    for word in extra:
        errors.append(f"clue exists for non-lock word: '{word}'")

    return errors


def main() -> int:
    errors = check_clues()
    if errors:
        print(f"FAIL: {len(errors)} error(s) found:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    lock_words, _ = load_lock_words()
    print(f"OK: verified {len(lock_words)} lock words and clues in {CLUES_PATH.relative_to(REPO_ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
