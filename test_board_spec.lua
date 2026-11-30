local DIR = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"

describe("Chinese checkers board", function()
    local Board

    setup(function()
        Board = dofile(DIR .. "board.lua")
    end)

    local function cellAt(x, z)
        return Board.geometry().id_of[(x + 16) * 64 + (z + 16)]
    end

    it("has 121 holes, six points of ten, opposite points facing", function()
        local g = Board.geometry()
        assert.are.equal(121, #g.cells)
        for k = 1, 6 do
            assert.are.equal(10, #g.points[k])
            assert.is_not_nil(g.apex[k])
            assert.are.equal(k, Board.opposite(Board.opposite(k)))
            -- The two apexes of facing points are 16 steps apart.
            assert.are.equal(16, g.dist(g.apex[k], g.apex[Board.opposite(k)]))
        end
        for i, c in ipairs(g.cells) do
            assert.are.equal(0, c.x + c.y + c.z)
            local n = 0
            for d = 1, 6 do if g.nb[i][d] then n = n + 1 end end
            assert.is_true(n >= 2 and n <= 6)
        end
    end)

    it("seats every player count in its points, ten pieces each", function()
        for _, np in ipairs(Board.PLAYER_COUNTS) do
            local b = Board:new{ players = np }
            local count = {}
            for _, h in ipairs(b.holes) do if h ~= 0 then count[h] = (count[h] or 0) + 1 end end
            for p = 1, np do
                assert.are.equal(10, count[p])
                assert.are.equal(Board.opposite(b.seats[p]), b.target[p])
            end
        end
    end)

    it("a step goes to a free neighbour; a jump goes over one piece, in chains", function()
        local b = Board:new{ players = 2 }
        for i = 1, #b.holes do b.holes[i] = 0 end
        local a = cellAt(0, 0)
        b.holes[a] = 1
        local dests = b:destinations(a)
        local n = 0
        for _ in pairs(dests) do n = n + 1 end
        assert.are.equal(6, n)
        -- Pieces on (1, 0) and (3, 0): jump to (2, 0), then to (4, 0).
        b.holes[cellAt(1, 0)] = 2
        b.holes[cellAt(3, 0)] = 2
        dests = b:destinations(a)
        assert.is_nil(dests[cellAt(1, 0)])
        assert.are.same({ cellAt(2, 0) }, dests[cellAt(2, 0)])
        assert.are.same({ cellAt(2, 0), cellAt(4, 0) }, dests[cellAt(4, 0)])
        -- No jump over two pieces in a row, nor onto a piece.
        b.holes[cellAt(2, 0)] = 2
        dests = b:destinations(a)
        assert.is_nil(dests[cellAt(2, 0)])
        assert.is_nil(dests[cellAt(3, 0)])
    end)

    it("moves alternate, illegal moves are refused, undo takes them back", function()
        local b = Board:new{ players = 3 }
        local m = b:legalMoves()[1]
        assert.are.equal("illegal", b:move(m.from, m.from))
        assert.are.equal("moved", b:move(m.from, m.to))
        assert.are.equal(2, b.turn)
        assert.is_true(b:undo())
        assert.are.equal(1, b.turn)
        assert.are.equal(1, b.holes[m.from])
        assert.are.equal(0, b.holes[m.to])
    end)

    it("wins on a full target point with one own piece; another player's piece cannot block", function()
        local b = Board:new{ players = 2 }
        local g = Board.geometry()
        local target = g.points[b.target[1]]
        for i = 1, #b.holes do b.holes[i] = 0 end
        for k = 1, 10 do b.holes[target[k]] = 1 end
        assert.is_true(b:hasWon(1))
        b.holes[target[1]] = 2
        assert.is_true(b:hasWon(1))
        for k = 1, 10 do b.holes[target[k]] = 2 end
        assert.is_false(b:hasWon(1))
        b.holes[target[10]] = 0
        assert.is_false(b:hasWon(1))
    end)

    it("the winning move ends the game", function()
        local b = Board:new{ players = 2 }
        local g = Board.geometry()
        local target = g.points[b.target[1]]
        for i = 1, #b.holes do b.holes[i] = 0 end
        -- Leave empty a target hole that has a free neighbour outside the
        -- point, and put the tenth piece there.
        local last, from
        for _, t in ipairs(target) do
            for d = 1, 6 do
                local n = g.nb[t][d]
                if n and not g.cells[n].point and not from then last, from = t, n end
            end
        end
        for k = 1, 10 do b.holes[target[k]] = (target[k] == last) and 0 or 1 end
        b.holes[from] = 1
        assert.are.equal("won", b:move(from, last))
        assert.are.equal(1, b.winner)
        assert.are.equal("over", b:move(from, last))
    end)

    it("saves and loads mid-game", function()
        local b = Board:new{ players = 4, humans = 2 }
        local m = b:legalMoves()[3]
        b:move(m.from, m.to)
        local b2 = Board:new()
        assert.is_true(b2:load(b:serialize()))
        assert.are.equal(4, b2.players)
        assert.are.equal(2, b2.humans)
        assert.are.same(b.holes, b2.holes)
        assert.are.equal(b.turn, b2.turn)
        assert.is_true(b2:undo())
        assert.are.equal(1, b2.turn)
        assert.is_false(Board:new():load({ players = 5, holes = "" }))
    end)
end)
