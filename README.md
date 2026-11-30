# chinesecheckers.koplugin

Chinese Checkers for [KOReader](https://github.com/koreader/koreader).

## Screenshot

![Screenshot](images/chinesecheckers.png)

## Rules

Each player starts with ten pieces in one point of the star and must move
them all into the opposite point. A move is one step to a free neighbouring
hole, or a chain of jumps, each over one neighbouring piece (anyone's) to the
free hole just beyond. The first player whose target point is full, with at
least one of their own pieces in it, wins (so a piece another player leaves
there cannot block you).

## Features

- **2, 3, 4 or 6 players**, any of them the computer (menu: Players, People)
- **Halma** (menu: Board) — the 16×16 square-board version, 2 or 4 players
- **Three computer levels** — Easy picks among the moves that advance well,
  Medium and Hard look two of their own moves ahead (Hard over more
  candidates). Measured over 30 games with random openings: Medium beat
  Easy 30/30, Hard beat Medium 22/30
- **Six piece styles** told apart without colour: black, white and grey
  discs and squares
- **Tap a piece** to see every hole it can reach, tap one to move there
- **Undo** takes back the computer's replies with your move
- **Auto-save** — the game is restored on next launch

## Installation

1. Download `chinesecheckers.koplugin.zip` from the [latest release](../../releases/latest).
2. Extract it into KOReader's `plugins/` directory.
3. Restart KOReader.
4. Open the menu → **Tools** → **Games** → **Board games** → **Chinese Checkers**.
