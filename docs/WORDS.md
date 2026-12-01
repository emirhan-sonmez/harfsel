# Harfsel — Turkish Word Lists & Licences

This document records the sources, verified licences, build pipeline, curation rules, and in-app attribution text for Harfsel's Turkish word lists under `Packages/HarfselKit/Sources/HarfselKit/Resources/words/`.

## Sources & Verified Licences

Every shipped word comes exclusively from permissively licensed open-source Turkish lexicons (Apache-2.0 and MIT). Frequency data is used **only** for ranking candidates and validating productive derivational headwords; no words are copied directly from frequency lists. No TDK (`sozluk.gov.tr`) scraping and no third-party word-game lists are used.

| Source | Repository & Pinned Commit | Verified Licence | Copyright | How It Is Used |
|---|---|---|---|---|
| **Zemberek-NLP** | `https://github.com/ahmetaa/zemberek-nlp`<br>Commit: `52d101beb52377ed21565974b952f2d10d2e28db` (v0.21.0+) | **Apache-2.0** (verified in root `LICENSE`) | Copyright 2018 Ahmet A. Akın, Mehmet D. Akın | Primary Turkish headword lexicon (`morphology/src/main/resources/tr/master-dictionary.dict`) providing nouns, adjectives, adverbs, infinitive verbs, POS tags, and morphological attributes (`Vulgar`, `ImplicitPlural`, `InverseHarmony`, `LastVowelDrop`); `first-10K` is used as a secondary commonness signal. |
| **Nuve** | `https://github.com/hrzafer/nuve`<br>Commit: `63ba3860264bc42179e24f9f45e689959a3ba11f` | **MIT** (verified in root `LICENSE`) | Copyright (c) 2014 hrzafer (Harun Reşit Zafer) | Secondary Turkish headword lexicon (`nuve/Resources/tr_TR/root.txt`) complementing Zemberek with additional dictionary headwords and POS/capitalisation flags (`Id`, `flags`, `BüyükHarf`, `AltTür`). |
| **FrequencyWords** | `https://github.com/hermitdave/FrequencyWords`<br>Commit: `525f9b560de45753a5ea01069454e72e9aa541c6` | Code: **MIT** (verified in root `LICENSE`)<br>Content: **CC BY-SA 4.0** (verified in `README.md`; derived from OpenSubtitles2018) | Copyright (c) 2016 Hermit Dave (OpenSubtitles2018 corpus data) | **Ranking & filtering only** (`content/2018/tr/tr_full.txt`). Used to sort dictionary headwords by spoken-Turkish familiarity and to filter morphologically derived headwords from Zemberek/Nuve roots so only genuinely used headwords enter the valid/candidate pools. |

## Output Files

All 12 files live in `Packages/HarfselKit/Sources/HarfselKit/Resources/words/` and conform to `docs/SPEC.md`:
- One word per line, trailing newline (`\n`).
- Lowercase Unicode NFC using Turkish case rules (`I → ı`, `İ → i`, `â → a`, `î → i`, `û → u`).
- Strictly the 29-letter Turkish alphabet: `a b c ç d e f g ğ h ı i j k l m n o ö p r s ş t u ü v y z`.
- Sorted in Python's default `str` order (identical to UTF-8 plain byte order), unique.

| File | Role | Word Count | Target Range |
|---|---|---:|---|
| `valid-4.txt` | Valid 4-letter guesses | 1,946 | Generous, clean |
| `valid-5.txt` | Valid 5-letter guesses | 5,067 | Generous, clean |
| `valid-6.txt` | Valid 6-letter guesses | 4,987 | Generous, clean |
| `valid-7.txt` | Valid 7-letter guesses | 5,023 | Generous, clean |
| `answer-4.txt` | 4-letter game answers (subset of `valid-4.txt`) | 597 | 400–700 |
| `answer-5.txt` | 5-letter game answers (subset of `valid-5.txt`) | 1,076 | 800–1,200 |
| `answer-6.txt` | 6-letter game answers (subset of `valid-6.txt`) | 834 | 600–900 |
| `answer-7.txt` | 7-letter game answers (subset of `valid-7.txt`) | 607 | 400–700 |
| `lock-9.txt` | 9-letter lock words | 277 | 150–300 |
| `lock-10.txt` | 10-letter lock words | 215 | 150–300 |
| `lock-11.txt` | 11-letter lock words | 170 | 150–300 |
| `lock-12.txt` | 12-letter lock words | 174 | 150–300 |

See `tools/words/stats.md` for 30 random samples from each answer and lock file.

## Build & Curation Pipeline

1. **Base headword extraction**: `tools/words/build.py` fetches the pinned raw sources into `tools/words/cache/` (gitignored) and parses lowercase dictionary headwords from Zemberek (`master-dictionary.dict`) and Nuve (`root.txt`). Proper nouns, abbreviations, punctuation, `[A:Vulgar]` entries, reduplication half-words (`P:Dup`-only), distributive numbers, taxonomic `-lar/-ler` plurals (`ImplicitPlural`), and inflected pronoun forms are excluded.
2. **Productive Turkish derivational headwords**: Because morphological-analyzer root lexicons omit many everyday derived dictionary headwords (such as `kitaplık`, `mutluluk`, `güzellik`, `aydınlık`, `sessizlik`, `başarılı`, `sabırsız`, `zıtlaşmak`, `yardımlaşmak`), `build.py` generates standard non-inflectional derivational headwords (`-lIk`, `-lI`, `-sIz`, `-CI`, `-sAl`, `-lAmAk`, `-lAnmAk`, `-lAşmAk`, `-lAndIrmAk`, `-lAştIrmAk`, infinitive voice forms, `-(y)IcI`, `-(y)Iş`) from Zemberek/Nuve roots with vowel-harmony and inflection-collision guards, keeping only forms attested in the Turkish frequency corpus.
3. **Frequency ranking & batch review**: For each answer/lock length, candidates are ranked by frequency (with a boost for Zemberek `first-10K`), dumped in batches, and manually reviewed word by word. Every excluded answer/lock candidate is recorded in `tools/words/rejected.txt` with a short reason code (`profanity`, `sexual`, `drug`, `violence`, `religion`, `politics`, `body`, `brand`, `proper`, `archaic`, `obscure`, `dialect`, `loanword`, `inflection`, `grammar`).
4. **Overrides & automated checks**: `tools/words/manual-allow.txt` adds explicit curated words (`valid`, `answer`, `lock`) and `tools/words/manual-deny.txt` removes words from all 12 outputs. Before writing files, `build.py` enforces (failing loudly):
   - Every `answer-N.txt` word exists in `valid-N.txt`.
   - Exact word lengths, 29-letter Turkish alphabet only, Unicode NFC, sorted (both Python `str` and UTF-8 byte order), unique, non-empty, target counts in bounds, and zero words from `manual-deny.txt`.

### Rebuilding

Requires Python 3 (stdlib only) and network access on a cold cache:

```bash
python3 tools/words/build.py
```

Raw downloads are cached in `tools/words/cache/` and ignored by `tools/words/.gitignore`.

## In-App Attribution Text ("Hakkında" Screen)

```text
Sözlük Kaynakları ve Lisanslar

Harfsel'in Türkçe kelime listeleri açık kaynaklı dil kaynakları temel alınarak derlenmiştir:

• Zemberek-NLP — Ahmet A. Akın, Mehmet D. Akın
  Apache License 2.0 (github.com/ahmetaa/zemberek-nlp)

• Nuve — Harun Reşit Zafer
  MIT Lisansı (github.com/hrzafer/nuve)

• Kelime yaygınlık sıralaması için FrequencyWords (OpenSubtitles2018 tabanlı, CC BY-SA 4.0, github.com/hermitdave/FrequencyWords) yalnızca sıralama ve eleme amacıyla kullanılmıştır.
```
