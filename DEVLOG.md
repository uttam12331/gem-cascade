# Gem Cascade — Engineering Devlog

A walkthrough of the systems behind Gem Cascade. Where the arcade game in my other project is about *game feel*, this one is about *algorithms and architecture* — so this document focuses on the four systems that were genuinely interesting to build, and the decisions inside each.

---

## 1. Logic and rendering are two separate worlds

The single most important decision was to put **every game rule in a pure module** — [`lib/board.lua`](lib/board.lua) — that knows nothing about Solar2D, display objects, or animation. It operates only on a plain 2D array of colour ids (`colours[row][col]`, with `0` for empty).

The scene ([`scenes/game.lua`](scenes/game.lua)) owns the on-screen gems and the animations, and whenever it needs a *decision* it snapshots the board into a colour array and asks the logic module:

```lua
if #board.findMatches(self:colours(), ROWS, COLS) > 0 then ...
```

Why this matters:

- **`board.lua` is unit-testable in plain Lua**, with no simulator — you can assert that a given grid produces exactly the expected matches.
- The rules exist in **exactly one place**. There's no risk of the "is this a match?" logic drifting between, say, the swap handler and the cascade handler, because both call the same function.
- The renderer is free to be messy about animation timing without ever corrupting the rules.

This is the classic model/view split, and in a match-3 it pays for itself immediately.

## 2. Match detection in one linear pass

The naïve way to find matches is to check, for every cell, whether it's the start of a run — which re-examines the same cells many times. Instead `findMatches` does a **single run-length scan** in each direction:

- Walk each row left→right, tracking the start of the current same-colour run. When the run breaks (or the row ends), if it was length ≥ 3, mark every cell in it.
- Do the same down each column.
- De-duplicate (a cell can be part of both a horizontal and a vertical match) using a `row*cols+col` key.

That's **O(rows · cols)** — each cell is visited a constant number of times. An 8×8 board is tiny, so raw speed isn't the point; the point is that the code reflects how the problem actually decomposes, which makes it obviously correct.

## 3. The cascade loop, and why input is locked

When a match clears, gems above fall to fill the gaps, new gems drop in from the top — and *those* can form brand-new matches. Handling this is a loop, not a one-shot:

```
resolve():
  matches = findMatches(board)
  if none: settle, hand control back to the player
  else:
    combo += 1
    score += matchCount * 10 * combo   -- deeper chains pay more
    animate the pops
    (after pop)   collapse existing gems + refill from the top
    (after fall)  resolve()   -- check again for chain reactions
```

Two things worth calling out:

- **The combo multiplier is the whole reason cascades feel good.** A gem that happens to fall into a new match while you're watching is worth *more* than the swap you actually made. That "free" reward is what makes players chase big boards.
- **Input must be locked while all this animates.** A single `self.busy` flag does it: every tap handler early-returns while `busy` is true, and the flag is only cleared once the board has fully settled (or a reshuffle finishes). Without this lock, a player could tap mid-fall and swap gems that are still in motion — a whole class of "impossible board state" bugs that simply can't occur here.

Because several gems animate at once, I sequence phases with fixed-duration timed continuations (`self:after(POP, …)`, `self:after(FALL, …)`) rather than counting individual tween completions. Every gem in a phase uses the same duration, so one timer per phase is enough — simpler and less error-prone than a completion counter.

## 4. The detail that separates real match-3 from fake: illegal swaps bounce back

In a proper match-3 you may **only** make a swap that results in a match. Getting this right is a small state dance:

1. Swap the two gems (data + animation).
2. Ask the logic module if the new board has any match.
3. If **yes** → it was a legal move: spend a move, run the cascade loop.
4. If **no** → swap them straight back and refund the move.

Skipping step 4 is the classic beginner bug — you end up able to rearrange the whole board freely, and the game stops being a puzzle. It's two extra lines, but it's the rule that makes the genre work.

## 5. Never soft-lock: dead-board detection + reshuffle

The scariest failure mode in a match-3 is a board with **no legal move** — the player is stuck and the game is broken. So before handing control back after every settle, the game asks:

```lua
if not board.hasValidMove(self:colours(), ROWS, COLS) then self:reshuffle() end
```

`hasValidMove` brute-forces the question the honest way: for every cell, try swapping it with its right and down neighbour, run `findMatches`, and restore. It only needs right/down swaps because that covers every adjacent pair exactly once. If nothing produces a match, the board is dead and we regenerate a fresh, guaranteed-solvable layout with a quick fade.

This same search is a freebie for a future **hint system** — "show me a move" is just "return the first swap `hasValidMove` finds" instead of a boolean.

## 6. Fair boards on the first frame

A subtle requirement: the *starting* board must have **no pre-made matches** (or gems clear before the player does anything, which looks broken) **and** at least one legal move. Both are handled in `board.generate`:

- **No pre-made matches** is built in as we fill left-to-right / top-to-bottom: when choosing a colour for a cell, we forbid any colour that would complete a run of three with the two cells already placed to its left or above. That single rule guarantees a match-free board in one pass.
- **At least one move** is verified with `hasValidMove`, regenerating on the rare miss.

## 7. Accessibility wasn't an afterthought

Every colour is also a distinct **shape** (circle, square, diamond, triangle, pentagon, hexagon). Roughly 1 in 12 men has some form of colour-vision deficiency; a match-3 that encodes state in colour *alone* is unplayable for them. Encoding it in shape too costs nothing and makes the game work for everyone — the kind of detail worth doing by default.

---

### Takeaway

None of these systems is individually huge, but together they're what separates "gems that swap" from "a match-3 that never breaks." The parts I'm most happy with are the ones you *don't* notice while playing: the input lock that prevents impossible states, the bounce-back on illegal swaps, and the reshuffle that means the game can never soft-lock.
