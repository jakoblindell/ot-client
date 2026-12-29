-- Logs in again when the page went away during a game (ot-client#286). A
-- phone ends a page in the background without notice and loads it anew when
-- the player comes back: the game they were in is written down while they
-- play and taken up again at the next start.
-- Only with "Remember password" ticked (the saved login is used, nothing
-- else is stored), and not after a logout, a death, or a session the server
-- ended: those end the game, and the note goes with it.
-- The browser's pages share the saved files: only one of them, the page that
-- holds the lock (browser/shell.html), writes and reads the note.

local SETTING = 'resumeGame'
-- Away longer than this: the login screen, as after any other visit
local MAX_AWAY = 60 * 60
-- Starts within a minute of the one before (or of entering the game): a
-- client that keeps crashing in the game stops at the login screen. A phone
-- that ends the page each time the player is away longer is no crash.
local MAX_TRIES = 2
local STEADY_AFTER = 60 * 1000
local WRITE_EVERY = 5 * 60 * 1000

local resuming -- the note this start works on, until its character is found
local tries = 0
local steadyEvent, writeEvent

local function ownsGame()
    return g_platform.isBrowser and g_platform.isBrowser() and g_platform.getBrowserConfigString('ownsGame') == '1'
end

local function write(info)
    g_settings.setNode(SETTING, {
        character = info.characterName,
        world = info.worldName,
        at = os.time(),
        tries = tries,
    })
    g_settings.save()
end

local function stopEvents()
    if steadyEvent then
        removeEvent(steadyEvent)
        steadyEvent = nil
    end
    if writeEvent then
        removeEvent(writeEvent)
        writeEvent = nil
    end
end

-- In a game: note it down. Called again when the page goes to the
-- background, which is when a phone may end it.
function noteGame()
    if g_game.isOnline() and ownsGame() and G.lastLogin and EnterGame.hasSavedLogin() then
        write(G.lastLogin)
    end
end

function startNotes()
    stopEvents()
    noteGame()
    steadyEvent = scheduleEvent(function()
        steadyEvent = nil
        tries = 0
        noteGame()
    end, STEADY_AFTER)
    writeEvent = cycleEvent(noteGame, WRITE_EVERY)
end

-- The game is over (or the player chose the login screen)
function forgetGame()
    stopEvents()
    resuming = nil
    tries = 0
    if ownsGame() and g_settings.getNode(SETTING) then
        g_settings.remove(SETTING)
        g_settings.save()
    end
end

-- At the start of the client, with the login screen open: logs the account
-- in when a game was cut off. Returns whether it does.
function resumeGame()
    if not ownsGame() then
        return false
    end
    local note = g_settings.getNode(SETTING)
    if type(note) ~= 'table' or not note.character then
        return false
    end
    local away = os.time() - (tonumber(note.at) or 0)
    tries = away * 1000 < STEADY_AFTER and tonumber(note.tries) or 0
    if away < 0 or away > MAX_AWAY or tries >= MAX_TRIES or not EnterGame.hasSavedLogin() then
        forgetGame()
        return false
    end
    g_logger.info('Reconnect: the page was closed during a game ' .. away .. ' s ago, logging in again')
    tries = tries + 1
    note.tries = tries
    note.at = os.time()
    g_settings.setNode(SETTING, note)
    g_settings.save()
    resuming = note
    -- (not from here: the start of the client runs on another thread than the
    -- game loop, and a connection made there never hears the server)
    addEvent(function()
        if resuming then
            EnterGame.doLogin()
        end
    end)
    return true
end

-- The account's characters are here: the login (as the character list makes
-- it) of the one to go on with, or nil: the player chooses
function resumeCharacter()
    local note = resuming
    resuming = nil
    if not note then
        return nil
    end
    for _, character in pairs(G.characters or {}) do
        if character.name == note.character and character.worldName == note.world then
            return {
                worldHost = character.worldIp,
                worldPort = character.worldPort,
                worldName = character.worldName,
                characterName = character.name,
            }
        end
    end
    forgetGame()
    return nil
end

function isResuming()
    return resuming ~= nil
end
