-- ---------------------------------------------------------------------------
-- ChineseCheckersBoard — the star board, its moves, turns and win.
--
-- The 121 holes are cells of a triangular lattice, in cube coordinates
-- (x, y, z) with x + y + z = 0: the star is two big triangles, "every
-- coordinate <= 4" and "every coordinate >= -4". The six points (10 holes
-- each) are where one coordinate goes past 4: clockwise from the top,
--   1 top (z <= -5), 2 top-right (x >= 5), 3 bottom-right (y <= -5),
--   4 bottom (z >= 5), 5 bottom-left (x <= -5), 6 top-left (y >= 5).
-- Point k faces point k + 3. On screen, a hole sits at column x + z / 2 and
-- row z (see board_widget.lua).
--
-- Players start in their point and race to fill the opposite one. A move
-- is one step to a free neighbouring hole, or a chain of jumps, each over
-- one neighbouring piece (anyone's) to the free hole just beyond. A player
-- wins when every hole of the target point is taken and at least one of
-- them by their own pieces (so a piece left there by another player cannot
-- block a win). The first player to finish wins the game.
--
-- Halma (layout = "halma", a menu option): the same race on a 16x16 board of
-- squares, moving and jumping in eight directions. Each player starts in a
-- corner camp (19 holes with 2 players, 13 with 4: a staircase from the
-- corner) and races to the opposite one; same win rule. Its cells carry
-- r, c instead of x, y, z, and its geometry is built per player count (the
-- camps' size depends on it). Code that needs the geometry asks the board
-- (board:geo()); Board.geometry() stays the star's.
--
-- Pure Lua, no KOReader dependency.
-- ---------------------------------------------------------------------------

local Board = {}
Board.__index = Board

local R = 4                  -- the central hexagon's radius
local DIRS = {               -- the six neighbours (cube coordinate steps)
    { 1, -1, 0 }, { 1, 0, -1 }, { 0, 1, -1 }, { -1, 1, 0 }, { -1, 0, 1 }, { 0, -1, 1 },
}

-- Seats used for each number of players (points, clockwise from the top).
local SEATS = {
    [2] = { 1, 4 },
    [3] = { 1, 3, 5 },
    [4] = { 2, 3, 5, 6 },
    [6] = { 1, 2, 3, 4, 5, 6 },
}
local PLAYER_COUNTS = { 2, 3, 4, 6 }

-- The board's geometry, built once: cells (list of { x, y, z }), id of a
-- coordinate, neighbours per cell and direction, the point of each cell.
local GEO
local function key(x, z) return (x + 16) * 64 + (z + 16) end

local function pointOf(x, y, z)
    if z <= -R - 1 then return 1 end
    if x >= R + 1 then return 2 end
    if y <= -R - 1 then return 3 end
    if z >= R + 1 then return 4 end
    if x <= -R - 1 then return 5 end
    if y >= R + 1 then return 6 end
    return nil
end

local function geometry()
    if GEO then return GEO end
    local cells, id_of = {}, {}
    -- Row by row (z), left to right: a stable order for saves and specs.
    for z = -2 * R, 2 * R do
        for x = -2 * R, 2 * R do
            local y = -x - z
            local in_a = x <= R and y <= R and z <= R
            local in_b = x >= -R and y >= -R and z >= -R
            if in_a or in_b then
                cells[#cells + 1] = { x = x, y = y, z = z, point = pointOf(x, y, z) }
                id_of[key(x, z)] = #cells
            end
        end
    end
    local nb = {}
    for i, c in ipairs(cells) do
        nb[i] = {}
        for d, v in ipairs(DIRS) do
            nb[i][d] = id_of[key(c.x + v[1], c.z + v[3])] or false
        end
    end
    -- Cells of each point, and the apex (the hole farthest from the centre).
    local points, apex = {}, {}
    for k = 1, 6 do points[k] = {} end
    for i, c in ipairs(cells) do
        if c.point then
            local list = points[c.point]
            list[#list + 1] = i
            local far = math.max(math.abs(c.x), math.abs(c.y), math.abs(c.z))
            if far == 2 * R then apex[c.point] = i end
        end
    end
    -- Steps between two cells (the lattice distance), for the AI.
    local function dist(a, b)
        local ca, cb = cells[a], cells[b]
        return math.max(math.abs(ca.x - cb.x), math.abs(ca.y - cb.y), math.abs(ca.z - cb.z))
    end
    GEO = { cells = cells, nb = nb, points = points, apex = apex, dist = dist, id_of = id_of,
            ndirs = 6, layout = "star" }
    return GEO
end
Board.geometry = geometry

local function opposite(k) return (k + 2) % 6 + 1 end
Board.opposite = opposite

-- Halma ----------------------------------------------------------------------

local HALMA_N = 16
local HALMA_DIRS = {
    { 0, 1 }, { 1, 1 }, { 1, 0 }, { 1, -1 }, { 0, -1 }, { -1, -1 }, { -1, 0 }, { -1, 1 },
}
-- Camp rows from the corner, by player count.
local HALMA_CAMP = { [2] = { 5, 5, 4, 3, 2 }, [4] = { 4, 4, 3, 2 } }
-- Corners: 1 top-left, 2 top-right, 3 bottom-right, 4 bottom-left.
local HALMA_SEATS = { [2] = { 1, 3 }, [4] = { 1, 2, 3, 4 } }
local HALMA_COUNTS = { 2, 4 }
local function halmaOpposite(k) return (k + 1) % 4 + 1 end

local HALMA_GEO = {}
local function halmaGeometry(players)
    if HALMA_GEO[players] then return HALMA_GEO[players] end
    local n = HALMA_N
    local cells = {}
    for r = 1, n do
        for c = 1, n do cells[#cells + 1] = { r = r, c = c } end
    end
    local function id(r, c)
        if r < 1 or r > n or c < 1 or c > n then return false end
        return (r - 1) * n + c
    end
    local nb = {}
    for i, cell in ipairs(cells) do
        nb[i] = {}
        for d, v in ipairs(HALMA_DIRS) do nb[i][d] = id(cell.r + v[1], cell.c + v[2]) end
    end
    local points, apex = {}, {}
    for k = 1, 4 do
        points[k] = {}
        local flip_r, flip_c = (k == 3 or k == 4), (k == 2 or k == 3)
        for i, w in ipairs(HALMA_CAMP[players]) do
            for j = 1, w do
                local r = flip_r and n + 1 - i or i
                local c = flip_c and n + 1 - j or j
                local cell = id(r, c)
                cells[cell].point = k
                points[k][#points[k] + 1] = cell
            end
        end
        table.sort(points[k])
        apex[k] = id(flip_r and n or 1, flip_c and n or 1)
    end
    -- The AI's measure: rows plus columns to go. A king-move count would
    -- rate a hole outside the camp as close as one inside (the camp is a
    -- staircase, r + c small), and the computer then shuffled round the
    -- camp's edge for ever (measured 2026-11-30: no 2-player Medium game
    -- finished in 3000 moves).
    local function dist(a, b)
        local ca, cb = cells[a], cells[b]
        return math.abs(ca.r - cb.r) + math.abs(ca.c - cb.c)
    end
    HALMA_GEO[players] = { cells = cells, nb = nb, points = points, apex = apex, dist = dist,
                           ndirs = 8, layout = "halma", n = n }
    return HALMA_GEO[players]
end

-- The geometry this board plays on.
function Board:geo()
    if self.layout == "halma" then return halmaGeometry(self.players) end
    return geometry()
end

-- opts: players (2, 3, 4 or 6), humans (how many of them are people; the
-- others are the computer, seats after the people's), first (seat index
-- that moves first, default 1).
function Board:new(opts)
    opts = opts or {}
    local layout = opts.layout == "halma" and "halma" or "star"
    local seats_of = layout == "halma" and HALMA_SEATS or SEATS
    local players = seats_of[opts.players or 2] and (opts.players or 2) or 2
    local opp = layout == "halma" and halmaOpposite or opposite
    local b = setmetatable({
        layout  = layout,
        players = players,
        humans  = math.max(0, math.min(players, opts.humans or 1)),
        seats   = {},       -- seats[p] = point player p starts from
        target  = {},       -- target[p] = point player p must fill
        holes   = {},       -- holes[cell] = player index or 0
        turn    = opts.first or 1,
        winner  = nil,
        moves   = 0,        -- plies played
        history = {},       -- { from, to, path, player } per move, for undo
        last    = nil,      -- the last move, for the widget
    }, self)
    local g = b:geo()
    for i = 1, #g.cells do b.holes[i] = 0 end
    for p, seat in ipairs(seats_of[players]) do
        b.seats[p]  = seat
        b.target[p] = opp(seat)
        for _, cell in ipairs(g.points[seat]) do b.holes[cell] = p end
    end
    return b
end

function Board:isHuman(p)
    return p <= self.humans
end

function Board:isOver()
    return self.winner ~= nil
end

-- Every hole a piece on `from` can reach this turn: a map to -> path (list
-- of cells from the first hop to `to`). Steps first, then jump chains
-- breadth-first (so each destination keeps its shortest chain).
function Board:destinations(from)
    local g, holes = self:geo(), self.holes
    local nd = g.ndirs
    local out = {}
    for d = 1, nd do
        local n = g.nb[from][d]
        if n and holes[n] == 0 then out[n] = { n } end
    end
    local seen = { [from] = true }
    local queue, head = { { from, {} } }, 1
    while head <= #queue do
        local cell, path = queue[head][1], queue[head][2]
        head = head + 1
        for d = 1, nd do
            local over = g.nb[cell][d]
            if over and holes[over] ~= 0 and over ~= from then
                local land = g.nb[over][d]
                if land and (holes[land] == 0 or land == from) and not seen[land] then
                    seen[land] = true
                    local p2 = {}
                    for i = 1, #path do p2[i] = path[i] end
                    p2[#p2 + 1] = land
                    if land ~= from and not out[land] then out[land] = p2 end
                    queue[#queue + 1] = { land, p2 }
                end
            end
        end
    end
    return out
end

-- Every legal move of player p: list of { from, to, path }, in cell order.
function Board:legalMoves(p)
    p = p or self.turn
    local list = {}
    for cell = 1, #self.holes do
        if self.holes[cell] == p then
            local dests = self:destinations(cell)
            local tos = {}
            for to in pairs(dests) do tos[#tos + 1] = to end
            table.sort(tos)
            for _, to in ipairs(tos) do
                list[#list + 1] = { from = cell, to = to, path = dests[to] }
            end
        end
    end
    return list
end

-- Has player p filled the target point (with at least one own piece)?
function Board:hasWon(p)
    local own = false
    for _, cell in ipairs(self:geo().points[self.target[p]]) do
        local h = self.holes[cell]
        if h == 0 then return false end
        if h == p then own = true end
    end
    return own
end

-- Plays from -> to for the player to move. Returns "moved", "won", or
-- "illegal" / "over".
function Board:move(from, to)
    if self.winner then return "over" end
    local p = self.turn
    if self.holes[from] ~= p then return "illegal" end
    local path = self:destinations(from)[to]
    if not path then return "illegal" end
    self.holes[from], self.holes[to] = 0, p
    local m = { from = from, to = to, path = path, player = p }
    self.history[#self.history + 1] = m
    self.last = m
    self.moves = self.moves + 1
    if self:hasWon(p) then
        self.winner = p
        return "won"
    end
    self.turn = p % self.players + 1
    return "moved"
end

function Board:canUndo()
    return #self.history > 0
end

function Board:undo()
    local m = table.remove(self.history)
    if not m then return false end
    self.holes[m.to], self.holes[m.from] = 0, m.player
    self.turn = m.player
    self.winner = nil
    self.moves = self.moves - 1
    self.last = self.history[#self.history]
    return true
end

-- Sum over player p's pieces of the steps to their target's apex: 0 is
-- impossible (one hole), lower is closer to done. The AI's measure.
function Board:distanceLeft(p)
    local g = self:geo()
    local apex = g.apex[self.target[p]]
    local sum = 0
    for cell = 1, #self.holes do
        if self.holes[cell] == p then sum = sum + g.dist(cell, apex) end
    end
    return sum
end

-- How many of player p's pieces sit in their target point.
function Board:piecesHome(p)
    local k = 0
    for _, cell in ipairs(self:geo().points[self.target[p]]) do
        if self.holes[cell] == p then k = k + 1 end
    end
    return k
end

-- ---------------------------------------------------------------------------
-- Persistence
-- ---------------------------------------------------------------------------

function Board:serialize()
    local history = {}
    for i, m in ipairs(self.history) do
        history[i] = { m.from, m.to, m.player }
    end
    return {
        layout  = self.layout ~= "star" and self.layout or nil,
        players = self.players,
        humans  = self.humans,
        holes   = table.concat(self.holes, ","),
        turn    = self.turn,
        winner  = self.winner,
        moves   = self.moves,
        history = history,
    }
end

function Board:load(data)
    if type(data) ~= "table" or type(data.holes) ~= "string" then return false end
    local layout = data.layout == "halma" and "halma" or "star"
    if not (layout == "halma" and HALMA_SEATS or SEATS)[data.players or 0] then return false end
    local b = Board:new{ layout = layout, players = data.players, humans = data.humans }
    local g = b:geo()
    local holes = {}
    for v in data.holes:gmatch("[^,]+") do holes[#holes + 1] = tonumber(v) end
    if #holes ~= #g.cells then return false end
    for k, v in pairs(b) do self[k] = v end
    setmetatable(self, Board)
    self.holes  = holes
    self.turn   = data.turn or 1
    self.winner = data.winner
    self.moves  = data.moves or 0
    self.history = {}
    for i, m in ipairs(data.history or {}) do
        self.history[i] = { from = m[1], to = m[2], player = m[3] }
    end
    self.last = self.history[#self.history]
    return true
end

Board.SEATS         = SEATS
Board.PLAYER_COUNTS = PLAYER_COUNTS
Board.DIRS          = DIRS
Board.HALMA_COUNTS  = HALMA_COUNTS
Board.LAYOUTS       = { "star", "halma" }

-- Player counts a layout offers.
function Board.playerCounts(layout)
    return layout == "halma" and HALMA_COUNTS or PLAYER_COUNTS
end

-- Pieces each player has.
function Board:pieceCount()
    return #self:geo().points[self.seats[1]]
end

return Board
