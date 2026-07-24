# 💎 Gem Cascade

A polished match-3 puzzle built with **[Solar2D](https://solar2d.com/)** and **Lua**. Swap adjacent gems to line up three or more; matches clear, gems fall, and new gems drop in — often triggering **cascades** that chain into combo multipliers.

> Built as a portfolio piece to show *algorithmic* game programming, not just moving sprites: match detection, cascade resolution, dead-board detection with auto-reshuffle, and game logic cleanly decoupled from rendering. See **[DEVLOG.md](DEVLOG.md)** for the reasoning behind each system.

---

## 🎮 How to play

- **Tap** a gem to select it (a white outline appears).
- **Tap an adjacent gem** to swap them.
- A swap that makes a match of 3+ clears those gems and scores points.
- A swap that makes **no** match bounces back and costs you nothing.
- Cleared gems fall and refill — chained clears (**cascades**) multiply your score.
- You get **20 moves**. Maximise your score before they run out.
- If the board ever runs out of legal moves, it **auto-reshuffles** so you're never stuck.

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
│   └── save.lua        # crash-safe JSON high-score persistence
├── scenes/
│   ├── menu.lua        # title + best score
│   ├── game.lua        # rendering, input, and the animation state machine
│   └── gameover.lua    # results + new-best + retry/menu
├── DEVLOG.md           # how each system works and why
├── LICENSE             # MIT
└── README.md
```

## 🧠 What this project demonstrates

- **Separation of concerns.** All game *rules* live in [`lib/board.lua`](lib/board.lua) as pure functions over a 2D colour array — no Solar2D dependency, testable in plain Lua. The scene only renders and animates. It never decides "is this a match?" itself.
- **An O(rows·cols) match detector** using a single run-length scan (no repeated full-grid re-scans).
- **A cascade resolution loop** — clear → gravity → refill → *re-check* — with a combo multiplier that rewards chain reactions.
- **The "illegal swaps bounce back" rule**, the detail that separates a real match-3 from a broken one.
- **Dead-board detection + auto-reshuffle.** Before returning control, the game checks whether any legal move exists; if not, it reshuffles into a guaranteed-solvable layout.
- **A busy-lock animation state machine** so player input is safely ignored while the board is settling.
- **Guaranteed-fair board generation** — new boards contain zero pre-made matches *and* at least one legal move.
- **Accessibility by design** — shape + colour encoding, not colour alone.
- **No external art** — every gem is drawn with Solar2D vector shapes, so it runs anywhere with zero asset setup.

## 🛠️ Tech

- **Engine:** Solar2D (Lua)
- **Libraries:** `composer`, `transition`, `timer`, `json` (all built in)
- **Graphics:** procedural vector shapes (circle / square / diamond / triangle / pentagon / hexagon)

## 🚧 Roadmap

- Special gems (line-clearers, bombs) from matches of 4 / 5 / L-shapes.
- A move-hint system that highlights a legal move after idle time (reuses the existing dead-board search).
- Sound + particle bursts on clears.
- Unit tests for `board.lua` (it's already structured for them).

## 📄 License

MIT — see [LICENSE](LICENSE).
