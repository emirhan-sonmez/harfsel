# Harfsel market (Çarşı) — specification

Coins (sikke) are earned only by playing (see MULTIPLAYER.md) and are never sold for money. Everything in the market is cosmetic: no item changes attempts, time, hints or scoring. The server is authoritative for coins, ownership and equipped items; the app renders items by id.

## Catalog

`price` in coins. `league` items cannot be bought; they are granted automatically the first time the player's trophies reach that league and stay owned even if trophies drop later. Items marked default are owned by everybody and equipped when nothing else is.

| id | kind | name (TR) | price | notes |
|---|---|---|---|---|
| tiles.classic | tiles | Klasik | 0 | default |
| tiles.paper | tiles | Kâğıt | 500 | cream paper tiles, ink letters, subtle grain |
| tiles.pastel | tiles | Pastel | 500 | soft pastel versions of the state colours |
| tiles.wood | tiles | Ahşap | 600 | warm wood gradient tiles, engraved look |
| tiles.marble | tiles | Mermer | 700 | white/grey marble look, gold-ish correct tiles |
| tiles.neon | tiles | Neon | 800 | dark tiles with glowing coloured borders |
| frame.none | frame | Çerçevesiz | 0 | default |
| frame.leaf | frame | Yaprak | 300 | |
| frame.wave | frame | Dalga | 400 | |
| frame.star | frame | Yıldız | 600 | |
| frame.flame | frame | Alev | 1200 | animated (respects Reduce Motion) |
| frame.crown | frame | Taç | 2000 | animated (respects Reduce Motion) |
| frame.silver | frame | Gümüş Lig | league Gümüş | |
| frame.gold | frame | Altın Lig | league Altın | |
| frame.diamond | frame | Elmas Lig | league Elmas | animated |
| name.default | name | Varsayılan | 0 | default |
| name.mint | name | Nane | 150 | |
| name.saffron | name | Safran | 150 | |
| name.iris | name | Süsen | 200 | |
| name.rose | name | Gül | 200 | |
| name.gradient | name | Gökkuşağı | 1000 | gradient text |
| bg.night | bg | Gece | 0 | default (current background) |
| bg.sand | bg | Kum | 400 | |
| bg.forest | bg | Orman | 400 | |
| bg.dawn | bg | Şafak | 400 | |
| bg.aurora | bg | Kutup Işığı | 900 | slowly moving (respects Reduce Motion) |
| sound.classic | sound | Klasik | 0 | default (current synthesized sounds) |
| sound.typewriter | sound | Daktilo | 500 | |
| sound.chiptune | sound | 8-bit | 500 | |
| sound.piano | sound | Piyano | 600 | |
| sound.marimba | sound | Marimba | 600 | |
| celebration.classic | celebration | Klasik | 0 | default; subtle mint sparkles (Vortex) |
| celebration.confetti | celebration | Konfeti | 300 | |
| celebration.stars | celebration | Yıldız Yağmuru | 500 | |
| celebration.fireworks | celebration | Havai Fişek | 700 | bounded rocket bursts |
| celebration.letters | celebration | Harf yağmuru | 900 | falling Turkish letter tiles |
| celebration.aurora | celebration | Kutup ışığı | 1200 | soft mint/violet glow |
| celebration.firework_gold | celebration | Altın havai fişek | 1600 | gold league-style fireworks; purchasable, no league requirement |
| reaction.basic | reaction | Temel tepkiler | 0 | default: "Helal!", "👏", "Az kaldı!", "😮" |
| reaction.fun | reaction | Eğlenceli tepkiler | 300 | "🔥", "Rövanş!", "😅", "Bravo!" |
| share.classic | share | Klasik kart | 0 | default |
| share.tiles | share | Karo kart | 300 | |
| share.minimal | share | Sade kart | 300 | |

All sounds are synthesized in the app (no audio files, no third-party assets). All visuals are drawn in SwiftUI (no images needed).

Equip rules: one equipped item per kind, except `reaction`: owned reaction packs are all available together (no equip). Celebrations play on word solved (small), lock solved, stage passed, super word won new personal solo records and match 1st place (large).

Public cosmetics: `frame` and `name` are visible to other players (leaderboards, lobby seats, match players, live progress, match results). Everything else is local to the player's own device.

## Server

Tables: `inventory(device_id, item_id, acquired, PRIMARY KEY(device_id, item_id))`, `equipped(device_id, kind, item_id, PRIMARY KEY(device_id, kind))`; `profiles` gains `max_trophies`.

| Method | Path | Body / query | Response |
|---|---|---|---|
| GET | `/v1/market` | `?deviceId=` | `{coins, items: [{id, kind, price, league?, owned, equipped}]}` |
| POST | `/v1/market/buy` | `{deviceId, itemId}` | 200 `{coins, owned: true}`; 402 `{reason: "coins"}`; 409 `{reason: "owned"}`; 403 `{reason: "league"}`; 404 unknown item |
| POST | `/v1/market/equip` | `{deviceId, itemId}` | 200 `{equipped: {kind: itemId, ...}}`; 403 not owned |
| POST | `/v1/mp/react` | `{matchId, deviceId, reaction}` | 204; reaction must be in an owned pack; max 1 per 3 s per device |

- Buying is one SQLite transaction: check ownership and coins, subtract, insert; coins never go negative.
- `/v1/profile` gains `equipped: {kind: itemId}` (all kinds, defaults filled in) and `cosmetics: {frame, name}`.
- Every place that lists other players adds `cosmetics: {frame, name}`: leaderboard entries, lobby seats, match players, progress players, result standings. Bots get a random cosmetic set (mostly defaults, sometimes a bought frame/name, never league frames above the lobby's league).
- Progress responses add `reactions: [{slot, reaction, at}]` for reactions sent in the last 6 s.
- League rewards are granted whenever trophies change (match close) and on `/v1/profile` read, based on `max_trophies`.
- Rate limits: market reads 60/min per device, buy/equip 30/min per device.

## App

- Home: new "Çarşı" button (bag icon) next to Liderlik/Ayarlar; profile chip shows the equipped frame around a small avatar/initial.
- Market screen: coin balance on top, tabs/sections per kind (Karolar, Çerçeveler, İsim rengi, Arka plan, Sesler, Kutlamalar, Tepkiler, Paylaşım kartı), each item a card with a live preview (tile row "HARF" in the theme, framed initial, coloured name, background swatch, ▶ sound preview, celebration preview, reaction chips, share card thumbnail), price or "Sahip" / "Kullanılıyor" / "🔒 Altın Lig". Buy → confirm alert "X sikkeye satın al?" → buy → auto-equip. Offline: read-only cached view.
- Equipped items are cached locally and applied immediately: tile theme to all letter tiles and keyboard colours, background to AppBackground, sound pack to SoundPlayer, celebration to success effects, share style to the share card. Colour-blind mode still overrides state colours in every theme (correct/present must stay distinguishable); text contrast must stay AA.
- Frames and name colours render wherever nicknames of players appear.
- Match: a reaction button in the opponents strip opens a small row of owned reactions; incoming reactions pop briefly above the sender's card. Max 1 per 3 s.
- League reward toast when a league frame is granted.

## Celebration playback

All seven celebrations use Vortex 1.0.6. Pow 1.0.6 supplies board feedback and milestone highlights. Both packages are pinned with `exactVersion` in `project.yml`; their MIT notices are included in `App/Resources/Licenses.txt`.

The market list shows stable, distinct symbols. Tapping a celebration opens an animated detail sheet, plays once and offers “Yeniden oynat”; it never purchases or equips the item. Prices and ownership remain authoritative on the server. `-demo -screen market-celebrations` selects Kutlamalar and is included in `scripts/ci-screenshots.sh`.

Celebrations never intercept input or change layout. Retained guess overlays last at most 550 ms, within the existing reveal gaps; other celebrations last at most 1.2 seconds. Leaving a phase cancels its overlay. Systems render at 30 fps, with no repeating emission or on-update secondary systems: classic 8/14 particles, confetti and stars 24/48, letters 12/24, aurora 10/20, fireworks 1/2 rockets plus 18/28 particles per rocket (small/large). The maximum is 58 emitted particles per effect. All particles have finite lifetimes and smooth fade ramps; there is no flashing or strobing.

Reduce Motion replaces particles with a static sparkle and suppresses flips, waves, pop, shake, glow and shine. Inactive scenes and removed overlays discard their particle systems; returning to the same trigger does not replay it. No animation delays the reducer, locks input or changes GameConfig. Classic remains the free default.
