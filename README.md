# 💎 Gem Cascade

![Gem Cascade gameplay](docs/gameplay.gif)

A polished match-3 puzzle built with **[Solar2D](https://solar2d.com/)** and **Lua**. Swap adjacent gems to line up three or more; matches clear, gems fall, and new gems drop in — often triggering **cascades** that chain into combo multipliers.

> Built as a portfolio piece to show *algorithmic* game programming, not just moving sprites: match detection, cascade resolution, dead-board detection with auto-reshuffle, and game logic cleanly decoupled from rendering. See **[DEVLOG.md](DEVLOG.md)** for the reasoning behind each system.

---

## 🎮 How to play

- **Swipe** a gem into an adjacent gem to swap them.
- Line up **3+** of the same shape to clear them and score.
- **Match 4** in a row → leaves a **Line Blast** (clears a whole row or column).
- **Match 5+** → leaves a **Color Bomb** (clears every gem of one colour).
- Special gems **chain** — detonating one can set off others.
- A swap that makes no match bounces back and costs nothing.
- Cleared gems fall and refill — chained clears (**cascades**) multiply your score.
- Clear the level's **target score** before you run out of **moves**, and earn **1–3 stars**.
- If the board ever runs out of legal moves, it **auto-reshuffles** so you're never stuck.

**Levels get harder as you progress** — the target score rises, moves tighten, and more gem colours are added.

Each gem is a **distinct shape as well as a colour**, so the board is fully readable for colour-blind players.

## ▶️ How to run

1. Install the free [Solar2D simulator](https://solar2d.com/).
2. **File → Open Project…** → select this folder's `main.lua`.
3. If the preview window is too tall, use **View → Zoom Out** in the simulator.

## 🗂️ Project structure

```
gem-cascade/
├── main.lua            # entry point → boots the menu scene
├── config.lua          # 720x1280 letterbox canvas
├── build.settings      # orientation / window / build config
├── lib/
│   ├── board.lua       # PURE match-3 logic — no display code, unit-testable
│   ├── ui.lua          # reusable UI kit (theme, panels, buttons, cards, bar)
│   └── save.lua        # crash-safe JSON level/stars persistence
├── scenes/
│   ├── menu.lua        # title + level/stars progress + play
│   ├── game.lua        # rendering, swipe input, levels, specials, state machine
│   └── gameover.lua    # level complete / failed, star rating, next/retry/menu
├── DEVLOG.md           # how each system works and why
├── LICENSE             # MIT
└── README.md
```

## 🧠 What this project demonstrates

- **Separation of concerns.** All game *rules* live in [`lib/board.lua`](lib/board.lua) as pure functions over a 2D colour array — no Solar2D dependency, testable in plain Lua. The scene only renders and animates. It never decides "is this a match?" itself.
- **An O(rows·cols) match detector** using a single run-length scan (no repeated full-grid re-scans).
- **Special gems with chain reactions** — match-4 → Line Blast, match-5 → Color Bomb, resolved through a work-list that detonates specials caught in a clear and re-queues any they trigger.
- **A cascade resolution loop** — clear → gravity → refill → *re-check* — with a combo multiplier that rewards chain reactions.
- **Level progression** — target score, move budget, and colour count all scale from the level number.
- **Swipe input** with directional detection and focus capture, plus the "illegal swaps bounce back" rule.
- **Dead-board detection + auto-reshuffle.** Before returning control, the game checks whether any legal move exists; if not, it reshuffles into a guaranteed-solvable layout.
- **A busy-lock animation state machine** so player input is safely ignored while the board is settling.
- **Guaranteed-fair board generation** — new boards contain zero pre-made matches *and* at least one legal move.
- **A reusable UI kit** ([`lib/ui.lua`](lib/ui.lua)) — one theme + shared builders (panels, buttons, stat cards, progress bar) drive every screen.
- **Accessibility by design** — shape + colour encoding, not colour alone.
- **No external art** — every gem and UI element is drawn with Solar2D vector shapes.

## 🛠️ Tech

- **Engine:** Solar2D (Lua)
- **Libraries:** `composer`, `transition`, `timer`, `json` (all built in)
- **Graphics:** procedural vector shapes (circle / square / diamond / triangle / pentagon / hexagon)

## 🚧 Roadmap

- A 3×3 bomb from L / T shaped matches (extends the current run detector).
- Combining two specials for a bigger blast (Line + Color, Color + Color).
- A move-hint system that highlights a legal move after idle time (reuses the existing dead-board search).
- Sound + particle bursts on clears.
- Unit tests for `board.lua` (it's already structured for them).

## 📄 License

MIT — see [LICENSE](LICENSE).
