import unicodedata

ALPHABET = (
    "a", "b", "c", "ç", "d", "e", "f", "g", "ğ", "h",
    "ı", "i", "j", "k", "l", "m", "n", "o", "ö", "p",
    "r", "s", "ş", "t", "u", "ü", "v", "y", "z",
)

ALPHABET_SET = frozenset(ALPHABET)

NORMALIZE_MAP = {
    "a": "a", "A": "a", "â": "a", "Â": "a",
    "b": "b", "B": "b",
    "c": "c", "C": "c",
    "ç": "ç", "Ç": "ç",
    "d": "d", "D": "d",
    "e": "e", "E": "e",
    "f": "f", "F": "f",
    "g": "g", "G": "g",
    "ğ": "ğ", "Ğ": "ğ",
    "h": "h", "H": "h",
    "ı": "ı", "I": "ı",
    "i": "i", "İ": "i", "î": "i", "Î": "i", "i\u0307": "i",
    "j": "j", "J": "j",
    "k": "k", "K": "k",
    "l": "l", "L": "l",
    "m": "m", "M": "m",
    "n": "n", "N": "n",
    "o": "o", "O": "o",
    "ö": "ö", "Ö": "ö",
    "p": "p", "P": "p",
    "r": "r", "R": "r",
    "s": "s", "S": "s",
    "ş": "ş", "Ş": "ş",
    "t": "t", "T": "t",
    "u": "u", "U": "u", "û": "u", "Û": "u",
    "ü": "ü", "Ü": "ü",
    "v": "v", "V": "v",
    "y": "y", "Y": "y",
    "z": "z", "Z": "z",
}

DISPLAY_MAP = {
    "a": "A", "â": "Â",
    "b": "B",
    "c": "C",
    "ç": "Ç",
    "d": "D",
    "e": "E",
    "f": "F",
    "g": "G",
    "ğ": "Ğ",
    "h": "H",
    "ı": "I",
    "i": "İ", "î": "Î", "i\u0307": "İ",
    "j": "J",
    "k": "K",
    "l": "L",
    "m": "M",
    "n": "N",
    "o": "O",
    "ö": "Ö",
    "p": "P",
    "r": "R",
    "s": "S",
    "ş": "Ş",
    "t": "T",
    "u": "U", "û": "Û",
    "ü": "Ü",
    "v": "V",
    "y": "Y",
    "z": "Z",
}


def _is_combining(ch: str) -> bool:
    return unicodedata.category(ch) in ("Mn", "Mc", "Me") or ch == "\u200d"


def _clusters(s: str) -> list[str]:
    result: list[str] = []
    for ch in s:
        if result and _is_combining(ch):
            result[-1] += ch
        else:
            result.append(ch)
    return result


def normalize(s: str) -> str:
    out: list[str] = []
    for cluster in _clusters(s):
        nfc = unicodedata.normalize("NFC", cluster)
        mapped = NORMALIZE_MAP.get(nfc)
        if mapped is not None:
            out.append(mapped)
    return "".join(out)


def display(s: str) -> str:
    out: list[str] = []
    for cluster in _clusters(s):
        nfc = unicodedata.normalize("NFC", cluster)
        mapped = DISPLAY_MAP.get(nfc)
        if mapped is not None:
            out.append(mapped)
        else:
            out.append(cluster)
    return "".join(out)


def is_word(s: str) -> bool:
    return bool(s) and all(ch in ALPHABET_SET for ch in s)
