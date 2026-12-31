# CLAUDE.md

Guidance for Claude Code in this repository.

**Pick the Berries** (working title from the user) is a browser game in the box games' wireframe 3D: farm, road
and market. Odin compiled to `js_wasm32`. Started December 30, 2026. `DESIGN.md` separates the user's decisions
from provisional choices; record any new rule there with the date.

## Layout

- `game/`: all rules and state, no JS. `game_test.odin` (`#+build !js`) has a scripted player that does a whole
  round with real commands.
- `src/web/main.odin`: frame, 3D helpers, text, HUD, shop, saving. `src/web/scenes.odin`: farm, market, road.
- `web/lootlocker.js`: the shared feedback form, copied unchanged from the vault; its link stays hidden while
  `LL_KEY` in `index.html` is empty.
- `web/index.html`: the canvas shim, `SOUNDS` (ordered like `game.Sound`), keys, touch, gamepad, `localStorage`.

`game.Save` is stored byte for byte: only ever add fields at its end, and never reorder enums it holds.

## Build and run

`tools/test.sh`, `tools/build.sh` (`--size` for shipping), `python3 -m http.server -d build/web 8077`.
In the page, `memory.exports.qa_advance(secs)` steps and draws; `qa_set(what, n)` jumps (see `main.odin`).

## Rules

- The repetition and the length of the drive are the design: do not report or "fix" them.
- Vault: `/home/yermom/git/bok-of-splorr/splorr` (`Home.md` first). This game's note is `Games/Pick the Berries.md`.
- Never `git push` or ship to itch.io unless the user says so. GitHub Pages serves `main` `/docs` at
  https://playdeezgames.github.io/pick-the-berries/ (public repo, December 30, 2026). To update: `tools/pages.sh`,
  commit `docs/`, push only when the user says push.
- itch.io: https://thegrumpygamedev.itch.io/pick-the-berries is a Draft (edit id 5860742); first release booked for February 22, 2027 (Coxswain 121). `tools/ship.sh` (TARGET
  `thegrumpygamedev/pick-the-berries:html`) and the `shippit.sh` wrapper push only with `--push`, only on the user's
  "ship", after `ship_today` in Coxswain. `ITCH_DESCRIPTION.md`, `assets/cover.png` and `devlog/20270222/` were
  approved by the user December 31, 2026.
- `tools/make_shots.sh` redraws `assets/screenshots/` and the cover from the real build (`tools/shot.html`).
