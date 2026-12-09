-- "Suggest a move": one person against the computer, on the person's turn,
-- the computer's Hard choice is shown as a selection (the piece and the one
-- hole it should reach) without being played. It is never offered when the
-- game is over, with several people or on a computer's turn, and a tap,
-- Undo or a new game drops it, even one still being worked out.
local DIR = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
package.path = DIR .. "?.lua;" .. package.path

describe("Chinese checkers suggest a move", function()
    local saved = {}
    local Screen, Board, AI

    -- Every other module is a stub: any field is another stub, and calling
    -- one returns its last argument, so Class:extend{} returns its table
    -- and _("x") returns "x".
    local function stub()
        return setmetatable({}, {
            __index = function(t, k) local s = stub(); rawset(t, k, s); return s end,
            __call  = function(_, a, b) if b ~= nil then return b end return a end,
        })
    end
    local function stubSearcher(name)
        return function() return stub() end, name
    end

    setup(function()
        for k, v in pairs(package.loaded) do saved[k] = v end
        for _, name in ipairs{ "screen_base", "menu_helper", "i18n", "grid_widget_base",
                                "ui/uimanager" } do
            package.loaded[name] = stub()
        end
        local searchers = package.searchers or package.loaders
        searchers[#searchers + 1] = stubSearcher
        -- The widget is drawing only: a stub (the screen sets its fields).
        package.loaded[DIR .. "board_widget"] = stub()
        Screen = dofile(DIR .. "screen.lua")
        Board = package.loaded[DIR .. "board"]
        AI = package.loaded[DIR .. "ai"]
    end)

    teardown(function()
        local searchers = package.searchers or package.loaders
        for i = #searchers, 1, -1 do
            if searchers[i] == stubSearcher then table.remove(searchers, i) end
        end
        for k in pairs(package.loaded) do
            if saved[k] == nil then package.loaded[k] = nil end
        end
        for k, v in pairs(saved) do package.loaded[k] = v end
    end)

    -- A screen on a fresh game (methods it does not define do nothing);
    -- deferred actions queue up in `pending` until run by hand, and
    -- cancelScheduled drops them as ScreenBase does.
    local function newScreen(settings)
        settings = settings or {}
        local scr = setmetatable({
            plugin = {
                getSetting  = function(_, k, d) if settings[k] == nil then return d end return settings[k] end,
                saveSetting = function(_, k, v) settings[k] = v end,
                saveState   = function() end,
            },
            board_widget = { refresh = function() end },
            pending      = {},
            schedule     = function(self, _, fn) self.pending[#self.pending + 1] = fn end,
            cancelScheduled = function(self) self.pending = {} end,
            buildLayout  = function() end,
            updateStatus = function(self, msg)
                if not msg and self.suggestion then msg = "Suggested move highlighted" end
                self.status = msg
            end,
        }, { __index = function(_, k)
            if Screen[k] ~= nil then return Screen[k] end
            -- Plain fields the screen keeps; anything else is a method that does nothing.
            if k == "suggestion" or k == "_suggest_seq" or k == "selected"
                or k == "targets" or k == "ai_pending" or k == "status" then return nil end
            return function() end
        end })
        scr.board = scr:newBoard()
        return scr
    end

    local function runPending(scr)
        local list = scr.pending
        scr.pending = {}
        for _, fn in ipairs(list) do fn() end
    end

    it("selects a legal move for the person and does not play it", function()
        for _, layout in ipairs{ "star", "halma" } do
            for _, players in ipairs{ 2, 4 } do
                local scr = newScreen{ layout = layout, players = players, halma_players = players }
                -- A few moves in, the person's turn again.
                for _ = 1, 2 * players do
                    local m = AI.chooseMove(scr.board, "medium")
                    scr.board:move(m.from, m.to)
                end
                assert.equals(1, scr.board.turn)
                local before = scr.board:serialize()
                scr:onSuggest()
                assert.equals("Thinking…", scr.status)
                assert.is_nil(scr.suggestion)
                runPending(scr)
                local m = scr.suggestion
                assert.is_table(m)
                assert.equals(1, scr.board.holes[m.from])
                assert.is_truthy(scr.board:destinations(m.from)[m.to])
                assert.equals(m.from, scr.board_widget.selected)
                assert.same({ [m.to] = true }, scr.board_widget.targets)
                assert.same(before, scr.board:serialize())
                assert.equals("Suggested move highlighted", scr.status)
            end
        end
    end)

    it("is not offered when the game is over, with several people or on the computer's turn", function()
        local scr = newScreen{ humans = 2 }
        assert.is_false(scr:canSuggest())
        scr:onSuggest()
        assert.equals(0, #scr.pending)

        scr = newScreen()
        local m = AI.chooseMove(scr.board, "easy")
        scr.board:move(m.from, m.to)      -- the computer's turn now
        assert.is_false(scr:canSuggest())

        scr = newScreen()
        scr.board.winner = 2
        assert.is_false(scr:canSuggest())
        scr:onSuggest()
        assert.equals(0, #scr.pending)
    end)

    it("is dropped by a new game and by Undo, even while being worked out", function()
        local scr = newScreen()
        scr:onSuggest()
        local stale = scr.pending[1]
        scr:onNewGame()
        assert.equals(0, #scr.pending)
        stale()   -- an action that ran anyway must not mark the new game
        assert.is_nil(scr.suggestion)

        -- One move each, then a suggestion, then Undo.
        local function oneRound()
            local m = AI.chooseMove(scr.board, "medium")
            scr:onCellAction(m.from)
            scr:onCellAction(m.to)
            runPending(scr)                    -- the computer replies
            assert.equals(1, scr.board.turn)
        end
        oneRound()
        scr:onSuggest()
        stale = scr.pending[1]
        scr:onUndo()
        assert.equals(0, #scr.pending)
        stale()
        assert.is_nil(scr.suggestion)

        oneRound()
        scr:onSuggest()
        runPending(scr)
        assert.is_table(scr.suggestion)
        scr:onUndo()
        assert.is_nil(scr.suggestion)
        assert.is_nil(scr.board_widget.selected)
    end)

    it("plays on a tap on its hole, and goes on any other tap", function()
        local scr = newScreen()
        scr:onSuggest()
        runPending(scr)
        local m = scr.suggestion
        -- Another piece of the person's: the suggestion goes, that piece is selected.
        local other
        for cell, h in ipairs(scr.board.holes) do
            if h == 1 and cell ~= m.from and next(scr.board:destinations(cell)) then other = cell break end
        end
        scr:onCellAction(other)
        assert.is_nil(scr.suggestion)
        assert.equals(other, scr.selected)

        scr:onCellAction(other)          -- deselect
        scr:onSuggest()
        runPending(scr)
        m = scr.suggestion
        scr:onCellAction(m.to)
        assert.is_nil(scr.suggestion)
        assert.equals(1, scr.board.holes[m.to])
        assert.equals(2, scr.board.turn)
    end)
end)
