import argparse
import csv
import pathlib
import random
import re
import socket
import sys
import unicodedata
import urllib.request

ROOT_DIR = pathlib.Path(__file__).resolve().parents[2]
TOOLS_DIR = pathlib.Path(__file__).resolve().parent
CACHE_DIR = TOOLS_DIR / "cache"
OUT_DIR = ROOT_DIR / "Packages" / "HarfselKit" / "Sources" / "HarfselKit" / "Resources" / "words"

ALPHABET = "abcçdefgğhıijklmnoöprsştuüvyz"
ALPHABET_SET = set(ALPHABET)
VOWELS = set("aeıioöuü")
FRONT_VOWELS = set("eiöü")
BACK_VOWELS = set("aıou")
VOICELESS = set("fstkçşhp")
VOICING_MAP = {"p": "b", "t": "d", "ç": "c", "k": "ğ"}
VOICING_REV = {"b": "p", "d": "t", "c": "ç", "ğ": "k"}

ZEMBEREK_COMMIT = "52d101beb52377ed21565974b952f2d10d2e28db"
NUVE_COMMIT = "63ba3860264bc42179e24f9f45e689959a3ba11f"
FREQWORDS_COMMIT = "525f9b560de45753a5ea01069454e72e9aa541c6"

SOURCES = {
    "zemberek/LICENSE": f"https://raw.githubusercontent.com/ahmetaa/zemberek-nlp/{ZEMBEREK_COMMIT}/LICENSE",
    "zemberek/master-dictionary.dict": f"https://raw.githubusercontent.com/ahmetaa/zemberek-nlp/{ZEMBEREK_COMMIT}/morphology/src/main/resources/tr/master-dictionary.dict",
    "zemberek/first-10K": f"https://raw.githubusercontent.com/ahmetaa/zemberek-nlp/{ZEMBEREK_COMMIT}/morphology/src/main/resources/tr/first-10K",
    "nuve/LICENSE": f"https://raw.githubusercontent.com/hrzafer/nuve/{NUVE_COMMIT}/LICENSE",
    "nuve/root.txt": f"https://raw.githubusercontent.com/hrzafer/nuve/{NUVE_COMMIT}/nuve/Resources/tr_TR/root.txt",
    "freqwords/LICENSE": f"https://raw.githubusercontent.com/hermitdave/FrequencyWords/{FREQWORDS_COMMIT}/LICENSE",
    "freqwords/tr_full.txt": f"https://raw.githubusercontent.com/hermitdave/FrequencyWords/{FREQWORDS_COMMIT}/content/2018/tr/tr_full.txt",
}

INFLECTED_PRONS = {
    "bazısı", "başkası", "birileri", "birkaçı", "birçoğu", "cümlesi",
    "diğeri", "kaffesi", "kimisi", "onlar", "bunlar", "şunlar", "neler",
    "topu", "tümü", "yekdiğeri", "çokları", "çoğu", "kırklar", "üçler",
    "yediler", "bende", "sende", "onda", "benden", "senden", "ondan",
    "bana", "sana", "ona", "bize", "size", "bizi", "sizi", "bizim",
    "sizin", "benim", "senin", "onun", "bunu", "şunu", "buna", "şuna",
    "bunda", "şunda", "bundan", "şundan", "kimin", "kime", "kimde",
    "kimden", "neyi", "neye", "neyin",
}

NON_VERB_MAK = {
    "ekmek", "parmak", "ırmak", "çakmak", "kaymak", "tokmak", "yumak",
    "yamak", "damak", "sumak", "tomak", "çomak", "oymak", "komak",
    "ilmek", "örnek", "yemek", "çatmak", "kıymak",
}

BAN_DERIV_ROOTS = {
    "be", "ce", "de", "fe", "ge", "he", "je", "ke", "le", "me", "ne",
    "pe", "re", "se", "şe", "te", "ve", "ye", "ze", "do", "mi", "fa",
    "la", "si", "sol", "as", "ak", "ben", "sen", "biz", "siz", "kim",
}

SHORT_DERIV_ROOTS = {
    "ev", "et", "at", "ad", "ot", "un", "su", "iş", "öz", "el",
    "iç", "eş", "ün", "uç", "ok", "av", "ay", "iz", "ip", "en",
}

POOL_LIMITS = {
    4: 850,
    5: 1550,
    6: 1120,
    7: 950,
    9: 520,
    10: 500,
    11: 450,
    12: 360,
}

ANSWER_LENGTHS = (4, 5, 6, 7)
LOCK_LENGTHS = (9, 10, 11, 12)
TARGET_BOUNDS = {
    "answer-4.txt": (400, 700),
    "answer-5.txt": (800, 1200),
    "answer-6.txt": (600, 900),
    "answer-7.txt": (400, 700),
    "lock-9.txt": (150, 300),
    "lock-10.txt": (150, 300),
    "lock-11.txt": (150, 300),
    "lock-12.txt": (150, 300),
}


def enable_ipv4_preference():
    orig = socket.getaddrinfo

    def ipv4_first(host, port, family=0, type=0, proto=0, flags=0):
        try:
            return orig(host, port, socket.AF_INET, type, proto, flags)
        except OSError:
            return orig(host, port, family, type, proto, flags)

    socket.getaddrinfo = ipv4_first


def normalize_turkish(text):
    text = unicodedata.normalize("NFC", text)
    text = text.replace("I", "ı").replace("İ", "i").lower()
    text = text.replace("â", "a").replace("î", "i").replace("û", "u")
    return unicodedata.normalize("NFC", text)


def is_valid_alphabet(word):
    return bool(word) and all(ch in ALPHABET_SET for ch in word)


def last_vowel(word):
    for ch in reversed(word):
        if ch in VOWELS:
            return ch
    return None


def harm2(vowel):
    return "e" if vowel in FRONT_VOWELS else "a"


def harm4(vowel):
    if vowel in ("a", "ı"):
        return "ı"
    if vowel in ("e", "i"):
        return "i"
    if vowel in ("o", "u"):
        return "u"
    return "ü"


def make_infinitive(stem):
    v = last_vowel(stem)
    return stem + ("mek" if v in FRONT_VOWELS else "mak")


def ensure_sources():
    enable_ipv4_preference()
    for rel_path, url in SOURCES.items():
        dest = CACHE_DIR / rel_path
        if dest.exists() and dest.stat().st_size > 0:
            continue
        dest.parent.mkdir(parents=True, exist_ok=True)
        req = urllib.request.Request(url, headers={"User-Agent": "harfsel-words-builder/1.0"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            data = resp.read()
        if not data:
            raise RuntimeError(f"Empty download from {url}")
        dest.write_bytes(data)


def load_frequency():
    freq = {}
    with (CACHE_DIR / "freqwords/tr_full.txt").open(encoding="utf-8") as handle:
        for line in handle:
            parts = line.strip().split()
            if len(parts) != 2:
                continue
            word = normalize_turkish(parts[0])
            if is_valid_alphabet(word):
                freq[word] = freq.get(word, 0) + int(parts[1])
    top10k = set()
    with (CACHE_DIR / "zemberek/first-10K").open(encoding="utf-8") as handle:
        for line in handle:
            word = normalize_turkish(line.strip())
            if is_valid_alphabet(word):
                top10k.add(word)
    return freq, top10k


def load_word_list(path):
    words = set()
    if not path.exists():
        return words
    with path.open(encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            word = normalize_turkish(line.split()[0])
            if word:
                words.add(word)
    return words


def load_rejected(path):
    rejected = {}
    if not path.exists():
        return rejected
    with path.open(encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) < 2:
                parts = line.split(None, 1)
            word = normalize_turkish(parts[0])
            reason = parts[1].strip() if len(parts) > 1 else "rejected"
            if word:
                rejected[word] = reason
    return rejected


def load_manual_allow(path):
    allow = {"valid": set(), "answer": set(), "lock": set()}
    if not path.exists():
        return allow
    with path.open(encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) == 1:
                parts = line.split()
            if len(parts) == 1:
                scope, word = "valid", normalize_turkish(parts[0])
            else:
                scope, word = parts[0].strip().lower(), normalize_turkish(parts[1])
            if scope not in allow:
                raise ValueError(f"Unknown manual-allow scope: {scope}")
            if not is_valid_alphabet(word):
                raise ValueError(f"Invalid alphabet word in manual-allow: {word}")
            allow[scope].add(word)
            if scope == "answer":
                allow["valid"].add(word)
    return allow


def load_lexicon(freq):
    zemb_entries = {}
    zemb_vulgar = set()
    zemb_drop_forms = set()
    zemb_inverse = set()
    zemb_implicit_plurals = set()

    with (CACHE_DIR / "zemberek/master-dictionary.dict").open(encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            match = re.match(r"^(\S+)(?:\s+\[(.*)\])?$", line)
            if not match:
                continue
            raw_word, meta = match.group(1), match.group(2) or ""
            if raw_word[0].isupper():
                continue
            pos = "Noun"
            for part in meta.split(";"):
                part = part.strip()
                if part.startswith("P:"):
                    pos = part[2:].strip()
            if any(tag in pos for tag in ("Punc", "Abbrv", "Prop", "Dist")):
                continue
            word = normalize_turkish(raw_word)
            if not is_valid_alphabet(word):
                continue
            if "Vulgar" in meta:
                zemb_vulgar.add(word)
                continue
            if "ImplicitPlural" in meta and (word.endswith("lar") or word.endswith("ler")):
                zemb_implicit_plurals.add(word)
                continue
            if "InverseHarmony" in meta:
                zemb_inverse.add(word)
            if "LastVowelDrop" in meta and len(word) >= 3:
                vowel_indices = [i for i, ch in enumerate(word) if ch in VOWELS]
                if vowel_indices:
                    idx = vowel_indices[-1]
                    dropped = word[:idx] + word[idx + 1:]
                    for suffix_v in "ıiuü":
                        zemb_drop_forms.add(dropped + suffix_v)
            zemb_entries.setdefault(word, set()).add(pos)

    base_words = set()
    nouns_adjs = set()
    verbs = set()

    for word, poses in zemb_entries.items():
        if poses == {"Dup"}:
            continue
        if word in INFLECTED_PRONS:
            continue
        base_words.add(word)
        is_verb = (
            (word.endswith("mak") or word.endswith("mek"))
            and len(word) >= 4
            and ("Noun" in poses or "Verb" in poses)
            and word not in NON_VERB_MAK
        )
        if is_verb:
            verbs.add(word[:-3])
        if "Adj" in poses:
            nouns_adjs.add(word)
        elif "Noun" in poses and not is_verb:
            nouns_adjs.add(word)

    with (CACHE_DIR / "nuve/root.txt").open(encoding="utf-8") as handle:
        for row in csv.DictReader(handle, delimiter="\t"):
            rid = (row.get("Id") or "").strip()
            flg = (row.get("flags") or "").strip()
            cap = (row.get("BüyükHarf") or "").strip()
            root = (row.get("root") or "").strip()
            alt = (row.get("AltTür") or "").strip()
            if not root or cap == "Evet" or root[0].isupper():
                continue
            if rid in ("OZEL", "KISALTMA", "NOKTALAMA", "SIMGE", "TAMLAMA", "IKILEME"):
                continue
            if any(tag in flg for tag in ("özel", "kısaltma", "kök_değil")):
                continue
            word = normalize_turkish(root)
            if not is_valid_alphabet(word):
                continue
            if word in zemb_vulgar or word in INFLECTED_PRONS or word in zemb_implicit_plurals:
                continue
            if (word.endswith("lar") or word.endswith("ler")) and (
                word.endswith("giller") or alt in ("hayvan bilimi", "bitki bilimi", "felsefe")
            ):
                continue
            if rid == "FIIL":
                inf = make_infinitive(word)
                base_words.add(inf)
                verbs.add(word)
            else:
                base_words.add(word)
                if rid in ("ISIM", "SIFAT"):
                    nouns_adjs.add(word)

    def looks_like_inflection(cand):
        if cand in zemb_drop_forms:
            return True
        if len(cand) >= 4 and cand[-1] in "ıiuü":
            stem = cand[:-1]
            if stem in base_words:
                return True
            if stem and stem[-1] in VOICING_REV:
                if (stem[:-1] + VOICING_REV[stem[-1]]) in base_words:
                    return True
        return False

    derived = set()

    def consider(cand, min_freq, check_infl=True, check_verb_stem=False):
        if cand in base_words or cand in zemb_vulgar or cand in INFLECTED_PRONS:
            return
        if freq.get(cand, 0) < min_freq:
            return
        if not is_valid_alphabet(cand):
            return
        if check_infl and looks_like_inflection(cand):
            return
        if check_verb_stem and ((cand + "mak") in base_words or (cand + "mek") in base_words):
            return
        derived.add(cand)

    for root in nouns_adjs:
        if len(root) < 2 or root in BAN_DERIV_ROOTS:
            continue
        v = last_vowel(root)
        if not v:
            continue
        if root in zemb_inverse:
            hv = "e" if v in ("a", "ı") else ("ö" if v in ("o", "u") else v)
        else:
            hv = v
        h2 = harm2(hv)
        h4 = harm4(hv)
        c_init = "ç" if root[-1] in VOICELESS else "c"
        for suf in (
            f"l{h4}k",
            f"s{h4}z",
            f"s{h2}l",
            f"{c_init}{h4}l{h4}k",
            f"l{h4}l{h4}k",
            f"s{h4}zl{h4}k",
        ):
            consider(root + suf, 15, check_infl=False)
        if len(root) >= 3 or root in SHORT_DERIV_ROOTS:
            if not ((root.endswith("ma") or root.endswith("me")) and root[:-2] in verbs):
                consider(root + f"l{h4}", 20, check_infl=True)
            consider(root + f"{c_init}{h4}", 20, check_infl=True)
        if len(root) >= 3:
            for suf in (
                f"l{h2}m{h2}k",
                f"l{h2}nm{h2}k",
                f"l{h2}şm{h2}k",
                f"l{h2}nd{h4}rm{h2}k",
                f"l{h2}şt{h4}rm{h2}k",
                f"l{h2}tm{h2}k",
            ):
                consider(root + suf, 5, check_infl=False)
            for suf in (f"l{h2}şm{h2}", f"l{h2}nd{h4}rm{h2}", f"l{h2}şt{h4}rm{h2}"):
                cand = root + suf
                if len(cand) >= 9:
                    consider(cand, 15, check_infl=False)

    for stem in verbs:
        if len(stem) < 2:
            continue
        v = last_vowel(stem)
        if not v:
            continue
        h2 = harm2(v)
        h4 = harm4(v)
        d_init = "t" if stem[-1] in VOICELESS else "d"
        if stem[-1] in VOWELS:
            for cand in (
                f"{stem}nm{h2}k",
                f"{stem}şm{h2}k",
                f"{stem}tm{h2}k",
                f"{stem}t{h4}lm{h2}k",
                f"{stem}n{h4}lm{h2}k",
            ):
                consider(cand, 5, check_infl=False)
            consider(f"{stem}y{h4}c{h4}", 20, check_infl=True)
            consider(f"{stem}y{h4}c{h4}l{h4}k", 10, check_infl=False)
            consider(f"{stem}y{h4}ş", 25, check_infl=False, check_verb_stem=True)
        else:
            if stem[-1] == "l":
                consider(f"{stem}{h4}nm{h2}k", 5, check_infl=False)
            else:
                consider(f"{stem}{h4}lm{h2}k", 5, check_infl=False)
                consider(f"{stem}{h4}nm{h2}k", 5, check_infl=False)
            for cand in (
                f"{stem}{h4}şm{h2}k",
                f"{stem}{d_init}{h4}rm{h2}k",
                f"{stem}{d_init}{h4}r{h4}lm{h2}k",
                f"{stem}tm{h2}k",
                f"{stem}t{h4}rm{h2}k",
                f"{stem}{h4}rm{h2}k",
                f"{stem}{h4}l{h4}ş",
            ):
                consider(cand, 5, check_infl=False)
            consider(f"{stem}{h4}c{h4}", 20, check_infl=True)
            consider(f"{stem}{h4}c{h4}l{h4}k", 10, check_infl=False)
            consider(f"{stem}{h4}ş", 25, check_infl=False, check_verb_stem=True)
            if stem[-1] in VOICING_MAP:
                vstem = stem[:-1] + VOICING_MAP[stem[-1]]
                consider(f"{vstem}{h4}lm{h2}k", 5, check_infl=False)
                consider(f"{vstem}{h4}nm{h2}k", 5, check_infl=False)
                consider(f"{vstem}{h4}c{h4}", 20, check_infl=True)
                consider(f"{vstem}{h4}c{h4}l{h4}k", 10, check_infl=False)
                consider(f"{vstem}{h4}ş", 25, check_infl=False, check_verb_stem=True)

    return base_words | derived, base_words, derived


def rank_score(word, freq, top10k):
    base = freq.get(word, 0)
    if word in top10k:
        base += 500
    return (base, word)


def build_lists(dump_candidates=False, strict_targets=True):
    ensure_sources()
    freq, top10k = load_frequency()
    all_words, _, _ = load_lexicon(freq)
    rejected = load_rejected(TOOLS_DIR / "rejected.txt")
    manual_allow = load_manual_allow(TOOLS_DIR / "manual-allow.txt")
    manual_deny = load_word_list(TOOLS_DIR / "manual-deny.txt")

    valid_by_len = {}
    for length in ANSWER_LENGTHS:
        words = {w for w in all_words if len(w) == length}
        words |= {w for w in manual_allow["valid"] if len(w) == length}
        words -= manual_deny
        valid_by_len[length] = sorted(words)

    candidates_by_len = {}
    answer_by_len = {}
    for length in ANSWER_LENGTHS:
        pool = sorted(
            valid_by_len[length],
            key=lambda w: (-rank_score(w, freq, top10k)[0], w),
        )[: POOL_LIMITS[length]]
        candidates_by_len[length] = pool
        selected = {w for w in pool if w not in rejected and w not in manual_deny}
        selected |= {w for w in manual_allow["answer"] if len(w) == length}
        selected -= manual_deny
        answer_by_len[length] = sorted(selected)

    lock_by_len = {}
    for length in LOCK_LENGTHS:
        raw_pool = {w for w in all_words if len(w) == length}
        raw_pool |= {w for w in manual_allow["lock"] if len(w) == length}
        raw_pool -= manual_deny
        pool = sorted(
            raw_pool,
            key=lambda w: (-rank_score(w, freq, top10k)[0], w),
        )[: POOL_LIMITS[length]]
        candidates_by_len[length] = pool
        selected = {w for w in pool if w not in rejected and w not in manual_deny}
        selected |= {w for w in manual_allow["lock"] if len(w) == length}
        selected -= manual_deny
        lock_by_len[length] = sorted(selected)

    if dump_candidates:
        cand_dir = CACHE_DIR / "candidates"
        cand_dir.mkdir(parents=True, exist_ok=True)
        for length, pool in candidates_by_len.items():
            out_path = cand_dir / f"cand-{length}.txt"
            lines = [f"{w}\t{freq.get(w, 0)}" for w in pool]
            out_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        print(f"Wrote candidate dumps to {cand_dir}")
        return

    outputs = {}
    for length in ANSWER_LENGTHS:
        outputs[f"valid-{length}.txt"] = valid_by_len[length]
        outputs[f"answer-{length}.txt"] = answer_by_len[length]
    for length in LOCK_LENGTHS:
        outputs[f"lock-{length}.txt"] = lock_by_len[length]

    verify_outputs(outputs, manual_deny, strict_targets=strict_targets)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for filename, words in outputs.items():
        (OUT_DIR / filename).write_text("\n".join(words) + "\n", encoding="utf-8")

    write_stats(outputs)
    for filename in sorted(outputs):
        print(f"{filename:14s}: {len(outputs[filename]):5d}")


def verify_outputs(outputs, manual_deny, strict_targets=True):
    expected_files = (
        [f"valid-{n}.txt" for n in ANSWER_LENGTHS]
        + [f"answer-{n}.txt" for n in ANSWER_LENGTHS]
        + [f"lock-{n}.txt" for n in LOCK_LENGTHS]
    )
    if set(outputs.keys()) != set(expected_files):
        raise AssertionError("Missing or unexpected output files")

    for filename, words in outputs.items():
        length = int(filename.split("-")[1].split(".")[0])
        if not words:
            raise AssertionError(f"{filename} is empty")
        if words != sorted(words):
            raise AssertionError(f"{filename} is not sorted by Python str order")
        if [w.encode("utf-8") for w in words] != sorted(w.encode("utf-8") for w in words):
            raise AssertionError(f"{filename} is not sorted by UTF-8 byte order")
        if len(words) != len(set(words)):
            raise AssertionError(f"{filename} contains duplicates")
        for word in words:
            if len(word) != length:
                raise AssertionError(f"{filename} wrong length: {word}")
            if word != unicodedata.normalize("NFC", word):
                raise AssertionError(f"{filename} non-NFC word: {word}")
            if not is_valid_alphabet(word):
                raise AssertionError(f"{filename} invalid alphabet word: {word}")
            if word in manual_deny:
                raise AssertionError(f"{filename} contains manual-deny word: {word}")
        if strict_targets and filename in TARGET_BOUNDS:
            low, high = TARGET_BOUNDS[filename]
            if not (low <= len(words) <= high):
                raise AssertionError(
                    f"{filename} count {len(words)} outside target range [{low}, {high}]"
                )

    for length in ANSWER_LENGTHS:
        valid_set = set(outputs[f"valid-{length}.txt"])
        for word in outputs[f"answer-{length}.txt"]:
            if word not in valid_set:
                raise AssertionError(f"answer-{length}.txt word not in valid-{length}.txt: {word}")


def write_stats(outputs):
    rng = random.Random(20261201)
    lines = ["# Harfsel Word List Statistics", "", "## File Counts", "", "| File | Words |", "|---|---:|"]
    ordered = (
        [f"valid-{n}.txt" for n in ANSWER_LENGTHS]
        + [f"answer-{n}.txt" for n in ANSWER_LENGTHS]
        + [f"lock-{n}.txt" for n in LOCK_LENGTHS]
    )
    for filename in ordered:
        lines.append(f"| `{filename}` | {len(outputs[filename])} |")
    lines.append("")
    lines.append("## Random Samples (30 per answer/lock file)")
    lines.append("")
    sample_files = (
        [f"answer-{n}.txt" for n in ANSWER_LENGTHS]
        + [f"lock-{n}.txt" for n in LOCK_LENGTHS]
    )
    for filename in sample_files:
        words = outputs[filename]
        sample = sorted(rng.sample(words, min(30, len(words))))
        lines.append(f"### `{filename}` ({len(words)} words)")
        lines.append("")
        lines.append(", ".join(sample))
        lines.append("")
    (TOOLS_DIR / "stats.md").write_text("\n".join(lines), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dump-candidates", action="store_true")
    parser.add_argument("--no-strict-targets", action="store_true")
    args = parser.parse_args()
    build_lists(
        dump_candidates=args.dump_candidates,
        strict_targets=not args.no_strict_targets,
    )


if __name__ == "__main__":
    main()
