# Changelog

All notable changes to this project will be documented in this file.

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
