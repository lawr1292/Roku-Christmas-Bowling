' ---------------------------------------------------------------------------
' Santa, from the original's code (tools/reverse/NOTES.md, "Santa"):
'   next ball (0x4178c4): back to his home spot (layout y 610, mostly below
'     the screen), Santa1, walks up 6 px per 60 ms tick to 72 px higher
'   throw (0x4177f0): walks up 10 px per 30 ms tick, 100 px in all; 60 px
'     up he switches to Santa2 and the ball leaves (0x417770); 800 ms after
'     he stops, back to Santa1 (0x417748 -> 0x417734)
'   reaction (0x4176bc), after the roll: if no elf is left standing he hops
'     (anim 0, SantaJoy, 4 hops) with HoHoHo.wav; then (or straight away) 300 ms,
'     and he walks back (anim 1, SantaWalkBack, 6 x 32 px down)
' Ticks of 30 ms use the port's Timing().step, as the rest of the game.
' ---------------------------------------------------------------------------

function SantaMoves() as object
    return {
        x: 100
        homeY: 610
        walkUpStep: 6, walkUpTicks: 12        ' every 2 ticks (60 ms)
        throwStep: 10, throwTicks: 10          ' every tick (30 ms)
        throwAt: 60                            ' px risen when the ball leaves
        poseBackMs: 800
        reactGapMs: 300
        ' anim 0: hop, played 4 times (its 0x407ad8 repeat count). [frame, dy, ms]
        hop: repeatSteps([["SantaJoy", -5, 30], ["SantaJoy", -5, 30], ["SantaJoy", -5, 30], ["SantaJoy", -5, 30], ["SantaJoy", 5, 30], ["SantaJoy", 5, 30], ["SantaJoy", 5, 30], ["SantaJoy", 5, 30], ["SantaJoy", 0, 30]], 4)
        ' anim 1: walk back, played 6 times
        walkBack: repeatSteps([["SantaWalkBack", 8, 30], ["SantaWalkBack", 8, 30], ["SantaWalkBack", 8, 30], ["SantaWalkBack", 8, 30], ["SantaWalkBack", 0, 140]], 6)
    }
end function

sub santaBuild(v as object)
    sm = SantaMoves()
    m.santaPosters = {}
    m.santaCur = ""
    for each name in ["Santa1", "Santa2", "SantaJoy", "SantaWalkBack"]
        p = addSprite(v, name, sm.x, sm.homeY)
        if p <> invalid then p.visible = false
        m.santaPosters[name] = p
    end for
    m.santaY = sm.homeY
    m.santaWalk = invalid
    m.santaScript = invalid
    m.santaJobs = []
    santaFrame("Santa1")
end sub

sub santaFrame(name as string)
    if m.santaCur = name then return
    if m.santaCur <> "" and m.santaPosters[m.santaCur] <> invalid then m.santaPosters[m.santaCur].visible = false
    p = m.santaPosters[name]
    if p <> invalid then p.visible = true
    m.santaCur = name
end sub

sub santaPlace(y as float)
    m.santaY = y
    x = SantaMoves().x
    for each name in m.santaPosters
        p = m.santaPosters[name]
        if p <> invalid then moveSprite(p, x, y)
    end for
end sub

' Next ball: home, then walk up into the aiming spot
sub santaNextBall()
    sm = SantaMoves()
    m.santaScript = invalid
    m.santaJobs = []
    santaFrame("Santa1")
    santaPlace(sm.homeY)
    santaStartWalk(-sm.walkUpStep, 2 * m.T.step, sm.walkUpTicks, "")
end sub

' The throw: walk up; the caller watches santaRisen() to let the ball go
sub santaThrow()
    sm = SantaMoves()
    m.santaJobs = []
    m.santaThrowFromY = m.santaY
    santaFrame("Santa1")
    santaStartWalk(-sm.throwStep, m.T.step, sm.throwTicks, "throwTop")
end sub

function santaRisen() as float
    return m.santaThrowFromY - m.santaY
end function

' After the roll: hop if every elf is down, then walk back
sub santaReact(allDown as boolean)
    sm = SantaMoves()
    if allDown
        santaStartScript(sm.hop, "hopDone")
        playSound("HoHoHo")
    else
        santaLater(sm.reactGapMs, "walkBack")
    end if
end sub

sub santaStartWalk(dy as integer, tickSec as float, nTicks as integer, done as string)
    m.santaWalk = { fromY: m.santaY, dy: dy, tickSec: tickSec, ticks: nTicks, t0: nowSec(), done: done }
end sub

sub santaStartScript(steps as object, done as string)
    m.santaScript = { steps: steps, t0: nowSec(), idx: -1, done: done, y: m.santaY }
end sub

sub santaLater(ms as integer, action as string)
    m.santaJobs.push({ at: nowSec() + ms / 1000.0, action: action })
end sub

sub santaRun(action as string)
    sm = SantaMoves()
    if action = "throwTop"
        santaLater(sm.poseBackMs, "pose0")
    else if action = "pose0"
        santaFrame("Santa1")
    else if action = "hopDone"
        santaLater(sm.reactGapMs, "walkBack")
    else if action = "walkBack"
        santaStartScript(sm.walkBack, "")
    end if
end sub

sub santaTick()
    t = nowSec()
    w = m.santaWalk
    if w <> invalid
        n = Int((t - w.t0) / w.tickSec)
        if n > w.ticks then n = w.ticks
        santaPlace(w.fromY + w.dy * n)
        if n >= w.ticks
            m.santaWalk = invalid
            if w.done <> "" then santaRun(w.done)
        end if
    end if
    s = m.santaScript
    if s <> invalid
        elapsed = (t - s.t0) * 1000
        acc = 0
        k = 0
        for k = 0 to s.steps.count() - 1
            if elapsed < acc + s.steps[k][2] then exit for
            acc = acc + s.steps[k][2]
        end for
        while s.idx < k and s.idx < s.steps.count() - 1
            s.idx = s.idx + 1
            santaFrame(s.steps[s.idx][0])
            s.y = s.y + s.steps[s.idx][1]
            santaPlace(s.y)
        end while
        if k >= s.steps.count()
            m.santaScript = invalid
            if s.done <> "" then santaRun(s.done)
        end if
    end if
    if m.santaJobs.count() > 0
        due = []
        keep = []
        for each j in m.santaJobs
            if t >= j.at then due.push(j) else keep.push(j)
        end for
        m.santaJobs = keep
        for each j in due
            santaRun(j.action)
        end for
    end if
end sub

' An animation played `n` times over (the original's repeat count)
function repeatSteps(steps as object, n as integer) as object
    out = []
    for k = 1 to n
        for each s in steps
            out.push(s)
        end for
    end for
    return out
end function
