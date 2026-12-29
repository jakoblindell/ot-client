-- Mock test of mods/client_reconnect/resume.lua (#286): when a start of the
-- client goes back into the game it was closed in, and when it does not.
-- usage: luajit reconnect_resume_test.lua <repository root>   (or tests/lua/run.sh)
local root = arg[1]
local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end

-- what stays when the page goes away: the stored settings and the time
local stored, now = {}, 1000000
local owns, remembered, online, logins
local events

-- a new page: everything else starts over
local function start()
    events, logins, online = {}, 0, false
    G = { characters = nil, lastLogin = nil }
    os.time = function() return now end
    g_logger = { info = function() end }
    g_settings = {
        getNode = function(k) return stored[k] end,
        setNode = function(k, v) stored[k] = v end,
        remove = function(k) stored[k] = nil end,
        save = function() end,
    }
    g_platform = { isBrowser = function() return true end, getBrowserConfigString = function(k) return k == 'ownsGame' and owns and '1' or '' end }
    g_game = { isOnline = function() return online end }
    EnterGame = { hasSavedLogin = function() return remembered end, doLogin = function() logins = logins + 1 end }
    addEvent = function(f) table.insert(events, { f = f, ms = 0 }) return events[#events] end
    scheduleEvent = function(f, ms) table.insert(events, { f = f, ms = ms }) return events[#events] end
    cycleEvent = function(f, ms) table.insert(events, { f = function() end, ms = ms }) return events[#events] end
    removeEvent = function(e) e.gone = true end
    assert(loadfile(root .. '/mods/client_reconnect/resume.lua'))()
end
local function run(ms) for _, e in ipairs(events) do if e.ms <= ms and not e.gone then e.gone = true e.f() end end end
local function play(name)
    online = true
    G.lastLogin = { characterName = name, worldName = 'Elderwood', worldHost = 'h', worldPort = 1 }
    startNotes()
end
local function reset() stored, owns, remembered = {}, true, true start() end

reset()
check('nothing to go back to: the login screen', resumeGame() == false and logins == 0)

play('Knight') now = now + 60 start()
check('closed in a game: logs in', resumeGame() == true and isResuming())
check('but not before the game loop runs', logins == 0)
run(0)
check('then it does', logins == 1)
G.characters = { { name = 'Druid', worldName = 'Elderwood' }, { name = 'Knight', worldName = 'Elderwood', worldIp = 'new', worldPort = 9 } }
local info = resumeCharacter()
check('with the character it was', info and info.characterName == 'Knight' and info.worldHost == 'new' and info.worldPort == 9)
check('once', not isResuming() and resumeCharacter() == nil)

reset() play('Knight') start() resumeGame() run(0)
G.characters = { { name = 'Druid', worldName = 'Elderwood' } }
check('the character is gone: the player chooses', resumeCharacter() == nil and stored.resumeGame == nil)

reset() play('Knight') start() resumeGame() forgetGame() run(0)
check('cancelled before the login: none is made', logins == 0)

reset() play('Knight') forgetGame() start()
check('after the game ended: the login screen', resumeGame() == false)

reset() play('Knight') now = now + 3601 start()
check('away over an hour: the login screen', resumeGame() == false and stored.resumeGame == nil)

reset() remembered = false play('Knight')
check('password not remembered: nothing is written', stored.resumeGame == nil)

reset() play('Knight') owns = false start()
check('another page has the game: this one leaves it', resumeGame() == false and stored.resumeGame ~= nil)
play('Druid') forgetGame()
check('and leaves its note alone', stored.resumeGame and stored.resumeGame.character == 'Knight')

reset() play('Knight')
for i = 1, 2 do start() check('crash ' .. i .. ' in the game: logs in', resumeGame() == true) play('Knight') end
start()
check('crash 3: the login screen', resumeGame() == false)

reset() play('Knight') start() resumeGame() play('Knight') start() resumeGame() play('Knight') run(60 * 1000) start()
check('a minute of play starts the count over', resumeGame() == true)

reset() play('Knight')
local back = true
for i = 1, 5 do now = now + 90 start() back = back and resumeGame() == true play('Knight') now = now + 20 end
check('away for a while five times, twenty seconds of play each: logs in every time', back)

reset() play('Knight') now = now + 600 start()
for i = 1, 2 do check('crash ' .. i .. ' during the login: logs in', resumeGame() == true) now = now + 10 start() end
check('crash 3 during the login: the login screen', resumeGame() == false)

if fails > 0 then print(fails .. ' failed') os.exit(1) end
