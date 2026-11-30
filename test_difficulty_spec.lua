local DIR = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"

-- Computer players: every level plays legal moves, finishes a game at every
-- player count, the levels are ordered (Hard gets home in fewer moves than
-- Medium, Medium than Easy, and Hard beats Medium head to head), the same
-- position gives the same move on Medium and Hard, and a move stays within
-- a Kobo-scale budget.
describe("Chinese checkers AI", function()
    local Board, AI

    setup(function()
        Board = dofile(DIR .. "board.lua")
        AI    = dofile(DIR .. "ai.lua")
    end)

    -- Plays a computer-only game; returns the board and the plies played.
    -- `opening` random plies first, so that two deterministic levels do not
    -- replay the same game whoever starts.
    local function play(np, levels, seed, cap, opening)
        math.randomseed(seed)
        local b = Board:new{ players = np, humans = 0 }
        for _ = 1, opening or 0 do
            local ms = b:legalMoves()
            local m = ms[math.random(#ms)]
            b:move(m.from, m.to)
        end
        local n = 0
        while not b:isOver() and n < (cap or 1500) do
            local m = AI.chooseMove(b, levels[b.turn] or levels[1])
            assert.is_not_nil(m)
            assert.are_not.equal("illegal", b:move(m.from, m.to))
            n = n + 1
        end
        return b, n
    end

    it("finishes a game at every player count and level", function()
        for _, np in ipairs(Board.PLAYER_COUNTS) do
            for _, lvl in ipairs(AI.LEVELS) do
                local b = play(np, { lvl }, np)
                assert.is_true(b:isOver(), np .. " players, " .. lvl)
            end
        end
    end)

    it("levels are ordered: fewer plies to finish as they go up", function()
        local avg = {}
        for _, lvl in ipairs(AI.LEVELS) do
            local sum = 0
            for seed = 1, 4 do
                local _, n = play(2, { lvl }, seed, 1500, 4)
                sum = sum + n
            end
            avg[lvl] = sum / 4
        end
        assert.is_true(avg.hard < avg.medium and avg.medium < avg.easy,
            ("%.0f / %.0f / %.0f"):format(avg.easy, avg.medium, avg.hard))
    end)

    -- Measured 2026-11-30 over 30 games with 4 random opening plies: Medium
    -- beat Easy 30/30, Hard beat Medium 22/30. Fewer games here, so a margin.
    local function headToHead(strong, weak, games)
        local wins = 0
        for seed = 1, games do
            local levels = seed % 2 == 1 and { strong, weak } or { weak, strong }
            local b = play(2, levels, seed, 1500, 4)
            if b.winner and levels[b.winner] == strong then wins = wins + 1 end
        end
        return wins
    end

    it("Medium beats Easy and Hard beats Medium head to head", function()
        local w1 = headToHead("medium", "easy", 8)
        assert.is_true(w1 >= 7, "medium won " .. w1 .. "/8")
        local w2 = headToHead("hard", "medium", 10)
        assert.is_true(w2 >= 6, "hard won " .. w2 .. "/10")
    end)

    it("never plays its last move straight back while it has another move", function()
        local b = play(2, { "medium" }, 7, 30, 4)
        for _ = 1, 80 do
            if b:isOver() then break end
            local p = b.turn
            local prev
            for i = #b.history, 1, -1 do
                if b.history[i].player == p then prev = b.history[i] break end
            end
            local m = AI.chooseMove(b, "medium")
            if prev and m.from == prev.to and m.to == prev.from then
                assert.are.equal(1, #b:legalMoves(p))
            end
            b:move(m.from, m.to)
        end
    end)

    it("never moves a piece out of its target point while it has another move", function()
        local b = play(2, { "medium" }, 3, 40)
        local g = Board.geometry()
        for _ = 1, 60 do
            if b:isOver() then break end
            local p = b.turn
            local m = AI.chooseMove(b, "medium")
            local leaves = g.cells[m.from].point == b.target[p] and g.cells[m.to].point ~= b.target[p]
            if leaves then
                for _, other in ipairs(b:legalMoves(p)) do
                    local o_leaves = g.cells[other.from].point == b.target[p]
                        and g.cells[other.to].point ~= b.target[p]
                    assert.is_true(o_leaves, "left home with another move available")
                end
            end
            b:move(m.from, m.to)
        end
    end)

    it("Medium and Hard give the same move for the same position", function()
        for _, lvl in ipairs({ "medium", "hard" }) do
            local b = play(3, { "medium" }, 5, 25)
            local a = AI.chooseMove(b, lvl)
            local c = AI.chooseMove(b, lvl)
            assert.are.same({ a.from, a.to }, { c.from, c.to })
        end
    end)

    it("a Hard move with six players stays within budget", function()
        local b = play(6, { "medium" }, 2, 60)
        local t0 = os.clock()
        for _ = 1, 10 do AI.chooseMove(b, "hard") end
        -- Kobo ~25x slower than this machine: 40 ms here is about 1 s there.
        assert.is_true((os.clock() - t0) / 10 < 0.04)
    end)
end)
