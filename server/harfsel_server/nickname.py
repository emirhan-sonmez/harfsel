import re
import unicodedata

ALLOWED = re.compile(r"^[0-9A-Za-zÇĞİÖŞÜçğıöşü _]{3,16}$")
FOLD = str.maketrans({"ç": "c", "ğ": "g", "ı": "i", "ö": "o", "ş": "s", "ü": "u", "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s"})


def turkish_lower(text):
    return text.replace("I", "ı").replace("İ", "i").lower()


def fold(text):
    lowered = turkish_lower(unicodedata.normalize("NFC", text)).translate(FOLD)
    return re.sub(r"[^a-z]", "", lowered)


def load_deny(path):
    try:
        with open(path, encoding="utf-8") as handle:
            return tuple(sorted({fold(line) for line in handle if line.strip() and not line.startswith("#")} - {""}))
    except FileNotFoundError:
        return ()


def clean(nickname):
    if not isinstance(nickname, str):
        return None
    collapsed = re.sub(r"\s+", " ", unicodedata.normalize("NFC", nickname)).strip()
    return collapsed if ALLOWED.match(collapsed) else None


def is_blocked(nickname, deny):
    folded = fold(nickname)
    return any(term in folded for term in deny)
