local DIR = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
package.path = DIR .. "?.lua;" .. package.path

-- Halma: the 16x16 layout of the same race. Camps, eight-way steps and
-- jumps, the win, saves, and computer games that finish with the levels in
-- order.
describe("Halma", function()
    local Board, AI

    setup(function()
        Board = dofile(DIR .. "board.lua")
        package.loaded[DIR .. "board"] = Board
        AI = dofile(DIR .. "ai.lua")
    end)

    local function id(r, c) return (r - 1) * 16 + c end

    it("camps: 19 pieces with 2 players, 13 with 4, in opposite corners", function()
        local b2 = Board:new{ layout = "halma", players = 2 }
        assert.are.equal(19, b2:pieceCount())
        assert.are.equal(1, b2.holes[id(1, 1)])
        assert.are.equal(2, b2.holes[id(16, 16)])
        assert.are.equal(0, b2.holes[id(1, 16)])
        local b4 = Board:new{ layout = "halma", players = 4 }
        assert.are.equal(13, b4:pieceCount())
        assert.are.equal(3, b4.target[1])
        assert.are.equal(4, b4.target[2])
        assert.are.same({ 2, 4 }, Board.playerCounts("halma"))
    end)

    it("steps and jumps in eight directions, chaining jumps", function()
        local b = Board:new{ layout = "halma", players = 2 }
        for i = 1, #b.holes do b.holes[i] = 0 end
        b.holes[id(8, 8)] = 1
        b.holes[id(9, 9)] = 2          -- diagonal neighbour to jump
        b.holes[id(11, 11)] = 2        -- then again
        local d = b:destinations(id(8, 8))
        assert.is_truthy(d[id(7, 7)])   -- a diagonal step
        assert.is_truthy(d[id(8, 9)])   -- a sideways step
        assert.are.same({ id(10, 10) }, d[id(10, 10)])
        assert.are.same({ id(10, 10), id(12, 12) }, d[id(12, 12)])
    end)

    it("wins by filling the opposite camp; saves keep the layout", function()
        local b = Board:new{ layout = "halma", players = 2 }
        local g = b:geo()
        for i = 1, #b.holes do b.holes[i] = 0 end
        for _, cell in ipairs(g.points[3]) do b.holes[cell] = 1 end
        assert.is_true(b:hasWon(1))
        local b2 = Board:new()
        assert.is_true(b2:load(b:serialize()))
        assert.are.equal("halma", b2.layout)
        assert.are.same(b.holes, b2.holes)
        local star = Board:new{ players = 3 }:serialize()
        assert.is_nil(star.layout)
        assert.is_true(b2:load(star))
        assert.are.equal("star", b2.layout)
    end)

    local function play(players, levels, seed)
        math.randomseed(seed)
        local b = Board:new{ layout = "halma", players = players, humans = 0 }
        for ply = 1, 1500 do
            local m = AI.chooseMove(b, levels[b.turn])
            if m and b:move(m.from, m.to) == "won" then return b.winner, ply end
            if not m then b.turn = b.turn % b.players + 1 end
        end
        return nil
    end

    it("computer games finish at every level, with 2 and 4 players", function()
        for _, players in ipairs({ 2, 4 }) do
            for _, lv in ipairs({ "easy", "medium", "hard" }) do
                local levels = {}
                for p = 1, players do levels[p] = lv end
                assert.is_not_nil(play(players, levels, 3), players .. " " .. lv)
            end
        end
    end)

    it("a higher level beats a lower one", function()
        local m, h = 0, 0
        for seed = 1, 4 do
            if play(2, { "easy", "medium" }, seed) == 2 then m = m + 1 end
            if play(2, { "medium", "hard" }, seed + 50) == 2 then h = h + 1 end
        end
        assert.is_true(m >= 3, "medium beat easy " .. m .. "/4")
        assert.is_true(h >= 3, "hard beat medium " .. h .. "/4")
    end)
end)
