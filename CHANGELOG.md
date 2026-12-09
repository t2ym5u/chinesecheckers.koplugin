# Changelog

All notable changes to this project will be documented in this file.

## [1.1.2] - 2026-12-09

### Changed
- Picks up game-common 1.26.0: countdowns and timers measure fractions of a
  second (a round ends on time), and in the board zoom several short drags
  add up.

## [1.1.1] - 2026-12-09

### Changed
- Picks up game-common 1.25.0: thick lines from the Display setting reach
  more boards, the board zoom keeps clue bands on every side, and board
  refreshes go through the screen.

## [1.1.0] - 2026-12-09

### Added
- "Suggest a move" in the menu, when one person plays against the
  computer, on their turn: the computer looks for their best move at the
  Hard level (no longer than its own Hard move) and selects that piece with
  the one hole it should go to, without playing it. Tapping that hole plays
  it; any other tap, Undo or a new game clears it.

### Changed
- Picks up game-common 1.24.0: the shared Display setting (larger text,
  thicker grid lines, landscape controls on the left), Records and Daily
  Challenge solves, board zoom where cells are small.


## [1.0.2] - 2026-12-09

### Changed
- Picks up game-common 1.23.0: timers and play time stop while the reader
  sleeps, and a saved game that can no longer be read offers to start a new
  one instead of keeping the game from opening.

## [1.0.1] - 2026-12-09

### Changed
- Picks up game-common 1.22.1: the category table knows the games released
  on 2026-11-30. No change to this game.

## [1.0.0] - 2026-11-30

### Added
- First release: Chinese Checkers on the 121-hole star for 2, 3, 4 or 6
  players, any of them the computer, at three levels. Steps and chains of
  jumps, every reachable hole shown when a piece is selected, a win rule
  that a piece left in your target point cannot block, undo, auto-save.
- Halma (menu: Board): the same race on a 16×16 board of squares, eight-way
  steps and jumps, corner camps of 19 pieces (2 players) or 13 (4), same
  computer levels.
- Needs game-common 1.21.0 (hex_grid).
