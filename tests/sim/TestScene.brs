' Whole-game simulations: the real GameScene code, driven by a fake clock in
' 33 ms ticks (as the Roku's timer), with the throws made for it.

function makeClock() as object
    return { ms: 0, TotalMilliseconds: function() as integer
            return m.ms
        end function }
end function

sub startGame(scenario as integer)
    m.clock = makeClock()
    m.soundLog = []
    newGame(1)
    if scenario >= 0
        for i = 0 to 9
            m.scenarios[i] = scenario
        end for
        setupRack()
    end if
end sub

sub tickFor(ms as integer)
    for k = 1 to Int(ms / 33)
        m.clock.ms = m.clock.ms + 33
        onTick()
    end for
end sub

function soundCounts() as object
    counts = {}
    for each n in m.soundLog
        if counts[n] = invalid then counts[n] = 0
        counts[n] = counts[n] + 1
    end for
    return counts
end function

' A full game. aim = stop to throw at (-1: random); scenario = gag scenario
' every frame (-1: the usual shuffle)
function playGame(args as dynamic) as dynamic
    startGame(args.scenario)
    stats = { throws: 0, lyingMismatch: 0, midAir: 0, dodges: 0 }
    guard = 0
    lastState = ""
    while m.state <> "over" and guard < 300000
        guard = guard + 1
        m.clock.ms = m.clock.ms + 33
        if m.state = "aim" and stateTime() > 0.3 + Rnd(0) * 2
            throwBall(args.aim)
            stats.throws = stats.throws + 1
        end if
        onTick()
        if m.state <> lastState
            ' when the rake comes, every elf knocked down is lying down
            if m.state = "rakeDown" or (m.state = "afterSweep" and lastState = "rodsUp")
                lying = 0
                for i = 0 to 9
                    if m.elfState[i].lying then lying = lying + 1
                    if m.elfState[i].fall <> invalid and not m.elfState[i].fall.landed then stats.midAir = stats.midAir + 1
                end for
                if lying <> m.fallen then stats.lyingMismatch = stats.lyingMismatch + 1
            end if
            lastState = m.state
        end if
        for i = 0 to 9
            if m.elfState[i].dodge <> invalid and m.elfState[i].dodge.step = 0 and not m.elfState[i].counted = true
                stats.dodges = stats.dodges + 1
                m.elfState[i].counted = true
            end if
        end for
    end while
    stats.over = (m.state = "over")
    stats.total = Bowling_FrameScores(m.game.players[0].rolls)[9].total
    stats.sounds = soundCounts()
    stats.turds = m.turdCount
    stats.deerHit = m.deerHit
    return stats
end function

' The frog sits where the centre ball crosses its line; the ball squashes it
' and the bird carries it off
function frogSquash(args as dynamic) as dynamic
    startGame(2)
    tickFor(4000)
    out = { frogOut: m.kalvin.shown }
    crossX = 160
    for each st in Ball_Simulate(14)
        if st.y <= 310
            crossX = st.x
            exit for
        end if
    end for
    actorStop(m.kalvin)
    actorFrame(m.kalvin, 0)
    actorPlace(m.kalvin, crossX, 310)
    throwBall(14)
    tickFor(6000)
    out.squashed = m.soundLog.count() > 0 and soundCounts()["froguh"] <> invalid
    out.frogGone = not m.kalvin.shown
    out.birdHome = (m.bird.x = m.bird.homeX and m.bird.y = m.bird.homeY)
    return out
end function

' Gutter balls until the deer is out, then one from the far-left stop
function deerHit(args as dynamic) as dynamic
    startGame(-1)
    m.deerFrame = 1
    for b = 1 to 2
        throwBall(0)
        tickFor(15000)
    end for
    out = { deerOut: m.deerPresent }
    throwBall(0)
    tickFor(3000)
    out.hit = m.deerHit
    out.inDeerScene = (m.state = "deer")
    tickFor(8000)
    out.backToAim = (m.state = "aim")
    out.deerDead = (m.deer.cur = 4)
    return out
end function
