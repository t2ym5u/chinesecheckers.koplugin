local Blitbuffer     = require("ffi/blitbuffer")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager      = require("ui/uimanager")

local HexGrid = require("hex_grid")

local C_BG    = Blitbuffer.COLOR_WHITE
local C_INK   = Blitbuffer.COLOR_BLACK
local C_LINE  = Blitbuffer.COLOR_GRAY_B
local C_HOLE  = Blitbuffer.COLOR_GRAY_9
local C_POINT = Blitbuffer.COLOR_GRAY_E
local C_GREY  = Blitbuffer.COLOR_GRAY_7

-- ---------------------------------------------------------------------------
-- ChineseCheckersWidget — the star: lattice lines, holes, pieces.
--
-- E-ink has no colours, so the six players differ by shape and fill:
--   1 black disc, 2 white disc, 3 grey disc,
--   4 black square, 5 white square, 6 grey square
-- (white ones have a heavy black outline). The six points are lightly
-- shaded. The selected piece gets a ring, the holes it can reach a dot, and
-- the last move a small mark on the hole it left.
-- ---------------------------------------------------------------------------

local Widget = InputContainer:extend{
    board        = nil,
    selected     = nil,    -- cell index or nil
    targets      = nil,    -- set of cells the selected piece can reach
    onCellAction = nil,    -- callback(cell)
    max_width    = 300,
    max_height   = 300,
}

local SQ3 = math.sqrt(3)

function Widget:init()
    local g = self.board:geo()
    local umin, umax, zmin, zmax = math.huge, -math.huge, math.huge, -math.huge
    for _, c in ipairs(g.cells) do
        local u = c.x + c.z / 2
        umin, umax = math.min(umin, u), math.max(umax, u)
        zmin, zmax = math.min(zmin, c.z), math.max(zmax, c.z)
    end
    -- Spacing between holes: the star spans (umax - umin) spacings across
    -- and (zmax - zmin) rows of sqrt(3)/2 spacing, plus a spacing of margin.
    local s = math.min(self.max_width / (umax - umin + 1), self.max_height / ((zmax - zmin) * SQ3 / 2 + 1))
    s = math.max(8, math.floor(s))
    self.s = s
    self.umin, self.zmin = umin, zmin
    local w = math.floor((umax - umin + 1) * s)
    local h = math.floor(((zmax - zmin) * SQ3 / 2 + 1) * s)
    self.dimen = Geom:new{ w = w, h = h }
    self.paint_rect = Geom:new{ x = 0, y = 0, w = w, h = h }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = function() return self.paint_rect end } },
    }
end

function Widget:getSize()
    return self.dimen
end

-- Centre of cell i, widget-relative.
function Widget:center(i)
    local c = self.board:geo().cells[i]
    local s = self.s
    return (c.x + c.z / 2 - self.umin + 0.5) * s, ((c.z - self.zmin) * SQ3 / 2 + 0.5) * s
end

-- The hole nearest a point, if within half a spacing.
function Widget:cellAt(lx, ly)
    local best, bi = (self.s * 0.5) ^ 2, nil
    for i = 1, #self.board:geo().cells do
        local cx, cy = self:center(i)
        local d = (lx - cx) ^ 2 + (ly - cy) ^ 2
        if d < best then best, bi = d, i end
    end
    return bi
end

function Widget:onTap(_, ges)
    if not (ges and ges.pos) then return false end
    local i = self:cellAt(ges.pos.x - self.paint_rect.x, ges.pos.y - self.paint_rect.y)
    if i and self.onCellAction then self.onCellAction(i) end
    return true
end

function Widget:refresh(parent)
    UIManager:setDirty(parent or self, function()
        local r = self.paint_rect
        return "ui", Geom:new{ x = r.x, y = r.y, w = r.w, h = r.h }
    end)
end

local function square(bb, cx, cy, half, color)
    bb:paintRect(math.floor(cx - half + 0.5), math.floor(cy - half + 0.5),
        math.floor(2 * half + 0.5), math.floor(2 * half + 0.5), color)
end

-- One piece of player p, centred on (cx, cy), radius rad.
local function paintPiece(bb, p, cx, cy, rad)
    local px, py = math.floor(cx + 0.5), math.floor(cy + 0.5)
    local edge = math.max(2, math.floor(rad / 4))
    local disc = p <= 3
    local fill = (p == 1 or p == 4) and C_INK or (p == 2 or p == 5) and C_BG or C_GREY
    if disc then
        bb:paintCircle(px, py, rad, C_INK)
        if fill ~= C_INK then bb:paintCircle(px, py, rad - edge, fill) end
    else
        local half = rad * 0.86
        square(bb, cx, cy, half, C_INK)
        if fill ~= C_INK then square(bb, cx, cy, half - edge, fill) end
    end
end
Widget.paintPiece = paintPiece

function Widget:paintTo(bb, x, y)
    self.paint_rect = Geom:new{ x = x, y = y, w = self.dimen.w, h = self.dimen.h }
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, C_BG)
    local board, g, s = self.board, self.board:geo(), self.s

    -- The points, lightly shaded: a triangle through their outer holes.
    for k = 1, 6 do
        local apex = g.apex[k]
        local corners, far = {}, -1
        local ax, ay = self:center(apex)
        for _, i in ipairs(g.points[k]) do
            local d = g.dist(i, apex)
            if d == 3 then corners[#corners + 1] = i end
            if d > far then far = d end
        end
        if #corners >= 2 then
            local bx, by = self:center(corners[1])
            local cx2, cy2 = self:center(corners[#corners])
            -- Grow the triangle by half a spacing from its centre.
            local mx, my = (ax + bx + cx2) / 3, (ay + by + cy2) / 3
            local function grow(px, py)
                local dx, dy = px - mx, py - my
                local len = math.sqrt(dx * dx + dy * dy)
                return px + dx / len * s * 0.55, py + dy / len * s * 0.55
            end
            local p1x, p1y = grow(ax, ay)
            local p2x, p2y = grow(bx, by)
            local p3x, p3y = grow(cx2, cy2)
            HexGrid.fillPolygon(bb, { x + p1x, y + p1y, x + p2x, y + p2y, x + p3x, y + p3y }, C_POINT)
        end
    end

    -- Lattice lines between neighbouring holes (each once).
    local lw = math.max(1, math.floor(s / 22))
    for i = 1, #g.cells do
        local ix, iy = self:center(i)
        for d = 1, 3 do
            local j = g.nb[i][d]
            if j then
                local jx, jy = self:center(j)
                HexGrid.paintSegment(bb, x + ix, y + iy, x + jx, y + jy, lw, C_LINE)
            end
        end
    end

    local hole = math.max(2, math.floor(s * 0.12))
    local rad  = math.floor(s * 0.38)
    for i = 1, #g.cells do
        local cx, cy = self:center(i)
        cx, cy = x + cx, y + cy
        local px, py = math.floor(cx + 0.5), math.floor(cy + 0.5)
        local p = board.holes[i]
        if p == 0 then
            bb:paintCircle(px, py, hole, C_HOLE)
        else
            paintPiece(bb, p, cx, cy, rad)
        end
        if self.targets and self.targets[i] then
            bb:paintCircle(px, py, math.max(4, math.floor(s * 0.17)), C_INK)
        end
    end

    -- Last move: a small ring on the hole it left.
    local last = board.last
    if last and board.holes[last.from] == 0 then
        local cx, cy = self:center(last.from)
        bb:paintCircle(math.floor(x + cx + 0.5), math.floor(y + cy + 0.5),
            math.max(4, math.floor(s * 0.2)), C_INK, math.max(2, math.floor(s / 18)))
    end

    -- Selection: a heavy ring round the piece.
    if self.selected then
        local cx, cy = self:center(self.selected)
        local r2 = math.floor(s * 0.48)
        bb:paintCircle(math.floor(x + cx + 0.5), math.floor(y + cy + 0.5), r2, C_INK,
            math.max(3, math.floor(s / 12)))
    end
end

-- ---------------------------------------------------------------------------
-- HalmaWidget -- the 16x16 board of squares: light grid, shaded corner camps,
-- pieces on the squares. Same pieces, marks and taps as the star.
-- ---------------------------------------------------------------------------

local HalmaWidget = Widget:extend{}

function HalmaWidget:init()
    local n = self.board:geo().n
    local s = math.max(8, math.floor(math.min(self.max_width, self.max_height) / n))
    self.s = s
    self.dimen = Geom:new{ w = s * n + 1, h = s * n + 1 }
    self.paint_rect = Geom:new{ x = 0, y = 0, w = self.dimen.w, h = self.dimen.h }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = function() return self.paint_rect end } },
    }
end

function HalmaWidget:center(i)
    local c = self.board:geo().cells[i]
    return (c.c - 0.5) * self.s, (c.r - 0.5) * self.s
end

-- A tap anywhere in a square picks it.
function HalmaWidget:cellAt(lx, ly)
    local g, s = self.board:geo(), self.s
    local r, c = math.floor(ly / s) + 1, math.floor(lx / s) + 1
    if r < 1 or r > g.n or c < 1 or c > g.n then return nil end
    return (r - 1) * g.n + c
end

function HalmaWidget:paintTo(bb, x, y)
    self.paint_rect = Geom:new{ x = x, y = y, w = self.dimen.w, h = self.dimen.h }
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, C_BG)
    local board, g, s = self.board, self.board:geo(), self.s
    for i, cell in ipairs(g.cells) do
        if cell.point then
            bb:paintRect(x + (cell.c - 1) * s, y + (cell.r - 1) * s, s, s, C_POINT)
        end
    end
    for k = 0, g.n do
        bb:paintRect(x + k * s, y, 1, g.n * s + 1, C_LINE)
        bb:paintRect(x, y + k * s, g.n * s + 1, 1, C_LINE)
    end
    local rad = math.floor(s * 0.38)
    for i = 1, #g.cells do
        local cx, cy = self:center(i)
        cx, cy = x + cx, y + cy
        local p = board.holes[i]
        if p ~= 0 then paintPiece(bb, p, cx, cy, rad) end
        if self.targets and self.targets[i] then
            bb:paintCircle(math.floor(cx + 0.5), math.floor(cy + 0.5), math.max(3, math.floor(s * 0.17)), C_INK)
        end
    end
    local last = board.last
    if last and board.holes[last.from] == 0 then
        local cx, cy = self:center(last.from)
        bb:paintCircle(math.floor(x + cx + 0.5), math.floor(y + cy + 0.5),
            math.max(3, math.floor(s * 0.2)), C_INK, math.max(2, math.floor(s / 14)))
    end
    if self.selected then
        local cx, cy = self:center(self.selected)
        bb:paintCircle(math.floor(x + cx + 0.5), math.floor(y + cy + 0.5), math.floor(s * 0.48), C_INK,
            math.max(2, math.floor(s / 10)))
    end
end

-- The widget for a board: the star or Halma's squares.
function Widget.forBoard(board, opts)
    opts.board = board
    if board.layout == "halma" then return HalmaWidget:new(opts) end
    return Widget:new(opts)
end

return Widget
