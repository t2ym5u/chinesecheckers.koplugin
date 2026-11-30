-- ---------------------------------------------------------------------------
-- ChineseCheckersAI — picks a move for a computer player.
--
-- The measure is how far the player's pieces still are from the apex of the
-- target point (Board:distanceLeft): a move is worth what it takes off.
-- Ties go to the move that advances the rearmost piece (stragglers are what
-- makes an endgame long), then to the lowest cells, so a position always
-- gives the same move.
--
--   easy    one move ahead, then a random pick among the moves that gain at
--           least half as much as the best (it gets home, slowly)
--   medium  two of its own moves ahead, over its 4 best first moves
--   hard    the same over its 12 best first moves (the opponents' replies
--           are not searched: with up to six players they barely change a
--           race)
--
-- A move that leaves the target point is never chosen while another move
-- exists. That the endgame does not go back and forth is checked, not
-- proven: computer-only games at every level and player count finish
-- (test_ai_spec.lua). Pure Lua; randomness from math.random only.
-- ---------------------------------------------------------------------------

local AI = {}

AI.LEVELS = { "easy", "medium", "hard" }

-- What a move gains for player p: distance taken off (positive is good),
-- and the tie-breakers.
-- A piece d steps from the apex weighs d^POW: with POW > 1, bringing up a
-- piece far behind is worth more than pushing a leader on, which keeps the
-- group together (stragglers are what makes an endgame long).
AI.POW = 2

local function weight(d) return d ^ AI.POW end

local function score(board, g, p, m)
    local apex = g.apex[board.target[p]]
    local gain = weight(g.dist(m.from, apex)) - weight(g.dist(m.to, apex))
    -- Leaving home, or going sideways at home, is never wanted.
    local home = board.target[p]
    local leaves = g.cells[m.from].point == home and g.cells[m.to].point ~= home
    return gain, leaves, g.dist(m.from, apex)
end

local function better(a, b)
    -- a and b: { gain, leaves, rear, from, to }
    if a.leaves ~= b.leaves then return not a.leaves end
    if a.gain ~= b.gain then return a.gain > b.gain end
    if a.rear ~= b.rear then return a.rear > b.rear end
    if a.from ~= b.from then return a.from < b.from end
    return a.to < b.to
end

-- The player's own previous move, so as not to play it straight back.
local function lastOwn(board, p)
    for i = #board.history, 1, -1 do
        local m = board.history[i]
        if m.player == p then return m end
    end
    return nil
end

local function rated(board, p, no_undo)
    local g = board:geo()
    local out = {}
    local back = no_undo and lastOwn(board, p)
    for _, m in ipairs(board:legalMoves(p)) do
      if not (back and m.from == back.to and m.to == back.from) then
        local gain, leaves, rear = score(board, g, p, m)
        out[#out + 1] = { gain = gain, leaves = leaves, rear = rear, from = m.from, to = m.to, path = m.path }
      end
    end
    table.sort(out, better)
    return out
end

-- Best follow-up gain of p after playing m (two-move lookahead).
local function followUp(board, p, m)
    board.holes[m.from], board.holes[m.to] = 0, p
    local best = 0
    local list = rated(board, p)
    if list[1] and not list[1].leaves then best = list[1].gain end
    board.holes[m.to], board.holes[m.from] = 0, p
    return best
end

-- The move for the player to move: { from, to, path }, or nil if none.
-- Candidates re-ranked by gain + the best gain one move later.
local LOOKAHEAD = { medium = 4, hard = 12 }

function AI.chooseMove(board, level)
    local p = board.turn
    -- Never the player's last move played straight back (with nothing else
    -- to gain, two pieces would swap places forever); if that is the only
    -- move, it is allowed.
    local list = rated(board, p, true)
    if #list == 0 then list = rated(board, p, false) end
    if #list == 0 then return nil end
    if LOOKAHEAD[level] then
        local top = math.min(#list, LOOKAHEAD[level])
        local best, best_total
        for i = 1, top do
            local m = list[i]
            if not m.leaves then
                local total = m.gain + followUp(board, p, m) * 0.9
                if not best_total or total > best_total + 1e-9 then best, best_total = m, total end
            end
        end
        return best or list[1]
    elseif level == "easy" then
        -- Any move that still advances at least half as much as the best
        -- (or, with none advancing, the best ones).
        local floor = list[1].gain >= 1 and math.max(1, list[1].gain * 0.5) or list[1].gain
        local pool = {}
        for _, m in ipairs(list) do
            if not m.leaves and m.gain >= floor then pool[#pool + 1] = m end
        end
        if #pool == 0 then return list[1] end
        return pool[math.random(#pool)]
    end
    return list[1]
end

return AI
