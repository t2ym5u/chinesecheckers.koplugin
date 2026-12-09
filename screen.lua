-- ---------------------------------------------------------------------------
-- ChineseCheckersScreen — full-screen UI: 2, 3, 4 or 6 players, any of them
-- the computer.
-- ---------------------------------------------------------------------------

local _dir = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
local function lrequire(name)
    local key = _dir .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. name .. ".lua"))()
    end
    return package.loaded[key]
end

local FrameContainer  = require("ui/widget/container/framecontainer")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local Size            = require("ui/size")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("i18n")
local T               = require("ffi/util").template

local MenuHelper  = require("menu_helper")
local ScreenBase  = require("screen_base")

local Board  = lrequire("board")
local AI     = lrequire("ai")
local Widget = lrequire("board_widget")

local GAME_RULES_EN = _([[
Chinese Checkers — Rules

Each player starts with ten pieces in one point of the star and must move them all into the opposite point.

On your turn, move one of your pieces:
• one step to a free neighbouring hole, or
• a chain of jumps: over one neighbouring piece (yours or anyone's) to the free hole just beyond it, then again from there as long as you like. Pieces jumped over stay on the board.

Tap one of your pieces to select it: the holes it can reach are marked with a dot. Tap one of them to move there.

The first player whose target point is full, with at least one of their own pieces in it, wins. (A piece another player leaves there cannot block you.)

2, 3, 4 or 6 players; any of them can be the computer (menu: Players, People).

Halma (menu: Board): the same race on a 16×16 board of squares, stepping and jumping in eight directions (diagonals too), from one corner camp to the opposite one: 19 pieces each with 2 players, 13 with 4.]])

local GAME_RULES_FR = [[
Dames chinoises — Règles

Chaque joueur part avec dix pions dans une pointe de l'étoile et doit tous les amener dans la pointe opposée.

À votre tour, déplacez un de vos pions :
• d'un pas vers un trou voisin libre, ou
• par une suite de sauts : par-dessus un pion voisin (le vôtre ou celui d'un autre) vers le trou libre juste derrière, puis de nouveau depuis là, autant de fois que vous voulez. Les pions sautés restent en place.

Touchez un de vos pions pour le choisir : les trous qu'il peut atteindre sont marqués d'un point. Touchez-en un pour y aller.

Le premier joueur dont la pointe d'arrivée est pleine, avec au moins un de ses pions dedans, gagne. (Un pion laissé là par un autre joueur ne peut pas vous bloquer.)

2, 3, 4 ou 6 joueurs ; chacun peut être l'ordinateur (menu : Joueurs, Personnes).

Halma (menu : Plateau) : la même course sur un damier de 16×16, avec pas et sauts dans les huit directions (diagonales comprises), d'un camp de coin au camp opposé : 19 pions chacun à 2 joueurs, 13 à 4.
]]

-- How each player's pieces look (board_widget.lua draws them so).
local PLAYER_NAMES = {
    _("Black discs"), _("White discs"), _("Grey discs"),
    _("Black squares"), _("White squares"), _("Grey squares"),
}

local AI_DELAY = 0.4   -- seconds between computer moves, so they can be followed

local Screen = ScreenBase:extend{}

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function Screen:newBoard()
    local layout = self.plugin:getSetting("layout", "star")
    local players = self:playerSetting()
    return Board:new{
        layout  = layout,
        players = players,
        humans  = math.min(players, self.plugin:getSetting("humans", 1)),
    }
end

-- The player count chosen for the current layout (Halma offers 2 or 4).
function Screen:playerSetting()
    local layout = self.plugin:getSetting("layout", "star")
    local n = self.plugin:getSetting(layout == "halma" and "halma_players" or "players", 2)
    for _, k in ipairs(Board.playerCounts(layout)) do
        if k == n then return n end
    end
    return 2
end

function Screen:init()
    local state = self.plugin:loadState()
    self.board = Board:new()
    if not self.board:load(state) then
        self.board = self:newBoard()
    end
    self.selected, self.targets = nil, nil
    ScreenBase.init(self)
    self:maybeAI()
end

function Screen:isRoundOver()
    return self.board:isOver()
end

function Screen:serializeState()
    return self.board:serialize()
end

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------

function Screen:buildLayout()
    local is_landscape = self:isLandscape()
    local title_bar = self:buildTitleBar(self.board.layout == "halma" and _("Halma") or _("Chinese Checkers"), function()
        local items = {
            { text = _("New game"), callback = function() self:onNewGame() end },
            { text = T(_("Board: %1"), self.board.layout == "halma" and _("Halma, 16×16") or _("Star")),
              callback = function() self:openLayoutMenu() end },
            { text = T(_("Players: %1"), self:playerSetting()),
              callback = function() self:openPlayersMenu() end },
            { text = T(_("People: %1"), math.min(self:playerSetting(),
                                               self.plugin:getSetting("humans", 1))),
              callback = function() self:openHumansMenu() end },
            { text = T(_("Difficulty: %1"), self:diffLabel()),
              callback = function() self:openDifficultyMenu() end },
            self:makeRulesButtonConfig(GAME_RULES_EN, GAME_RULES_FR),
        }
        -- Only on the person's turn against the computer, right after "New game".
        if self:canSuggest() then
            table.insert(items, 2, { text = _("Suggest a move"), callback = function() self:onSuggest() end })
        end
        return items
    end)

    self.status_text:setMaxWidth(self:getControlsWidth())
    local controls = VerticalGroup:new{
        align = "center",
        self.status_text,
        VerticalSpan:new{ width = Size.span.vertical_large },
        self:buildActionBar({
            { text = _("Undo"), callback = function() self:onUndo() end },
        }),
    }

    local budget_w, budget_h = self:getBoardBudget(title_bar, controls)
    self.board_widget = Widget.forBoard(self.board, {
        max_width    = budget_w,
        max_height   = budget_h,
        selected     = self.selected,
        targets      = self.targets,
        onCellAction = function(i) self:onCellAction(i) end,
    })
    local frame = FrameContainer:new{ padding = 0, margin = 0, bordersize = 0, self.board_widget }
    if is_landscape then
        self:buildLandscapeLayout(title_bar, HorizontalGroup:new{
            align = "center", frame, HorizontalSpan:new{ width = self:getGutter() }, controls,
        })
    else
        self:buildPortraitLayout(title_bar, frame,
            VerticalGroup:new{ align = "center", controls, VerticalSpan:new{ width = self:getGutter() } })
    end
    self:updateStatus()
end

-- ---------------------------------------------------------------------------
-- Play
-- ---------------------------------------------------------------------------

function Screen:isAITurn()
    return not self.board:isOver() and not self.board:isHuman(self.board.turn)
end

function Screen:setSelection(cell)
    self.selected = cell
    self.targets = nil
    if cell then
        self.targets = {}
        for to in pairs(self.board:destinations(cell)) do self.targets[to] = true end
    end
    self.board_widget.selected = self.selected
    self.board_widget.targets = self.targets
end

function Screen:onCellAction(cell)
    local board = self.board
    if board:isOver() or self:isAITurn() or self.ai_pending then return end
    -- A suggestion shows as a selection with one target: tapping that
    -- target plays it, any other tap drops it and goes on as usual.
    local sug = self.suggestion
    if sug then
        self:clearSuggestion()
        if cell == sug.to then
            return self:afterMove(board:move(sug.from, sug.to))
        end
    elseif self.selected and self.targets and self.targets[cell] then
        local result = board:move(self.selected, cell)
        self:setSelection(nil)
        self:afterMove(result)
        return
    end
    if board.holes[cell] == board.turn then
        if self.selected == cell then
            self:setSelection(nil)
        else
            self:setSelection(cell)
            if not next(self.targets) then
                self:setSelection(nil)
                self:updateStatus(_("That piece cannot move."))
                self.board_widget:refresh(self)
                return
            end
        end
    else
        self:setSelection(nil)
    end
    self.board_widget:refresh(self)
    self:updateStatus()
end

function Screen:afterMove(result)
    self.plugin:saveState(self:serializeState())
    self.board_widget:refresh(self)
    self:updateStatus()
    if result == "won" then
        self:showMessage(T(_("%1 win!"), PLAYER_NAMES[self.board.winner]), 3)
        return
    end
    self:maybeAI()
end

-- Computer players move one after the other, with a pause, until a person
-- is to move or the game is over.
function Screen:maybeAI()
    if not self:isAITurn() or self.ai_pending then return end
    self.ai_pending = true
    self:updateStatus(_("AI is thinking..."))
    local board = self.board
    self:schedule(AI_DELAY, function()
        self.ai_pending = false
        if board ~= self.board or not self:isAITurn() then return end
        local m = AI.chooseMove(board, self.plugin:getSetting("difficulty", "medium"))
        if not m then
            -- No legal move at all (never seen): pass.
            board.turn = board.turn % board.players + 1
            self:afterMove("moved")
            return
        end
        self:afterMove(board:move(m.from, m.to))
    end)
end

-- Takes back moves until a person is to move again (their own last move
-- included), so the computer's replies go with it.
function Screen:onUndo()
    if self.ai_pending then return end
    self:cancelScheduled()  -- a suggestion still being worked out
    self:clearSuggestion()
    local board = self.board
    if not board:undo() then
        self:updateStatus(_("Nothing to undo."))
        return
    end
    while not board:isHuman(board.turn) and board:canUndo() do board:undo() end
    self:setSelection(nil)
    self.plugin:saveState(self:serializeState())
    self.board_widget:refresh(self)
    self:updateStatus()
    self:maybeAI()
end

-- ---------------------------------------------------------------------------
-- Suggest a move (one person against the computer, on the person's turn)
--
-- The computer's Hard search plays the person's side (deterministic: no
-- random pick at Hard), so a suggestion never takes longer than its own Hard
-- move. Deferred like the computer's moves; it shows as the selection of the
-- piece with the one hole it should go to, without playing it. The next
-- tap, undo or new game clears it.
-- ---------------------------------------------------------------------------

function Screen:canSuggest()
    local board = self.board
    return board.humans == 1 and board.players > 1 and not board:isOver()
        and not self.ai_pending and board:isHuman(board.turn)
        and #board:legalMoves(board.turn) > 0
end

-- Drops the mark and any suggestion still being worked out.
function Screen:clearSuggestion()
    self._suggest_seq = (self._suggest_seq or 0) + 1
    if self.suggestion then
        self.suggestion = nil
        self:setSelection(nil)
    end
end

function Screen:onSuggest()
    if not self:canSuggest() then return end
    self:clearSuggestion()
    self:setSelection(nil)
    local seq = self._suggest_seq
    self:updateStatus(_("Thinking…"))
    self:schedule(0.05, function()
        if seq == self._suggest_seq then self:showSuggestion() end
    end)
end

function Screen:findSuggestion()
    local m = AI.chooseMove(self.board, "hard")
    return m and { from = m.from, to = m.to }
end

function Screen:showSuggestion()
    local move = self:canSuggest() and self:findSuggestion()
    if move then
        self.suggestion = move
        self.selected, self.targets = move.from, { [move.to] = true }
        self.board_widget.selected = self.selected
        self.board_widget.targets = self.targets
    end
    self:updateStatus()
end

function Screen:onNewGame()
    self:cancelScheduled()
    self:clearSuggestion()
    self.ai_pending = false
    self.board = self:newBoard()
    self.selected, self.targets = nil, nil
    self.plugin:saveState(self:serializeState())
    self:buildLayout()
    UIManager:setDirty(self, function() return "ui", self.dimen end)
    self:maybeAI()
end

-- ---------------------------------------------------------------------------
-- Menus
-- ---------------------------------------------------------------------------

function Screen:openLayoutMenu()
    MenuHelper.openPickerMenu{
        title = _("Board"),
        items = { { id = "star", text = _("Star") }, { id = "halma", text = _("Halma, 16×16") } },
        current_id = self.board.layout, parent = self,
        on_select = function(id)
            if id ~= self.board.layout then
                self.plugin:saveSetting("layout", id)
                self:onNewGame()
            end
        end,
    }
end

function Screen:openPlayersMenu()
    local layout = self.plugin:getSetting("layout", "star")
    local items = {}
    for _, n in ipairs(Board.playerCounts(layout)) do
        items[#items + 1] = { id = n, text = tostring(n) }
    end
    MenuHelper.openPickerMenu{
        title = _("Players"), items = items,
        current_id = self:playerSetting(), parent = self,
        on_select = function(id)
            self.plugin:saveSetting(layout == "halma" and "halma_players" or "players", id)
            self:onNewGame()
        end,
    }
end

function Screen:openHumansMenu()
    local players = self:playerSetting()
    local items = {}
    for k = 1, players do
        items[#items + 1] = {
            id = k,
            text = k == players and T(_("%1 (no computer)"), k)
                or T(_("%1 (and %2 computer)"), k, players - k),
        }
    end
    MenuHelper.openPickerMenu{
        title = _("People"), items = items,
        current_id = math.min(players, self.plugin:getSetting("humans", 1)), parent = self,
        on_select = function(id)
            self.plugin:saveSetting("humans", id)
            self:onNewGame()
        end,
    }
end

function Screen:openDifficultyMenu()
    MenuHelper.openDifficultyMenu{
        current = self.plugin:getSetting("difficulty", "medium"), parent = self,
        on_select = function(id)
            self.plugin:saveSetting("difficulty", id)
            self:updateStatus()
        end,
    }
end

function Screen:diffLabel()
    local d = self.plugin:getSetting("difficulty", "medium")
    return MenuHelper.DIFFICULTY_LABELS[d] or d
end

-- ---------------------------------------------------------------------------
-- Status
-- ---------------------------------------------------------------------------

function Screen:updateStatus(msg)
    local board = self.board
    -- Any move clears the suggestion first, so this lasts until the next one.
    if not msg and self.suggestion then msg = _("Suggested move highlighted") end
    local status = msg
    if not status then
        if board:isOver() then
            status = T(_("%1 win!"), PLAYER_NAMES[board.winner])
        else
            local p = board.turn
            local who = PLAYER_NAMES[p]
            if not board:isHuman(p) then who = T(_("%1 (computer)"), who) end
            status = self:joinStatus(
                T(_("%1 to move"), who),
                T(_("Home: %1/%2"), board:piecesHome(p), board:pieceCount()))
        end
    end
    ScreenBase.updateStatus(self, status)
    self:refreshActionBar()
end

return Screen
