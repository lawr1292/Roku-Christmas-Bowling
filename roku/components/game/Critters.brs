' ---------------------------------------------------------------------------
' The critters (phase 4c), from the original's code (tools/reverse/NOTES.md,
' "Critters"). All in the left view, drawn above the top scenery and below
' the front ball and Santa (the original's creation order):
'   Kalvin    the frog (scenario 2) or bunny (scenario 8) hopping across the
'             lane. The ball can squash the frog dead centre; a bird then
'             swoops down and carries it off. Otherwise it hops away. The
'             bunny leaves turds near the middle (up to 3, for the game).
'   Deer      walks in from a random frame (2nd-6th) on and stays. A gutter
'             ball thrown from the far left stop hits it: the ball bounces
'             off into the snow and the deer falls dead.
' Steps are [frame, dx, dy, ms] scripts, timers and a straight-line flight,
' as the original's sprite engine.
' ---------------------------------------------------------------------------

function CritterSpots() as object
    return {
        kalvin: [-32, 310], bird: [-40, 140], deer: [-45, 240], deerBall: [-50, 240]
        turds: [[-50, 240], [-50, 240], [-70, 240]]
        kalvinStartMs: [2400, 3400]
        hopGapMs: 100
        turdZone: 60, turdMax: 3
        squashPx: 10
        deerHeadAwayY: 330
    }
end function

' One hop: up, over, down; held `hold` ms on landing
function kalvinHop(fr as object, dx as integer, hold as integer) as object
    return [[fr[0], dx, -10, 30], [fr[0], dx, -5, 30], [fr[0], dx, -2, 30], [fr[1], dx, 0, 30], [fr[1], dx, 2, 30], [fr[1], dx, 5, 30], [fr[2], dx, 10, hold]]
end function

function hops(list as object) as object
    out = []
    for each h in list
        for each s in kalvinHop(h[0], h[1], h[2])
            out.push(s)
        end for
    end for
    return out
end function

' Kalvin's 12 animations (frog 0-5, bunny 6-11)
function KalvinAnims() as object
    anims = []
    for each k in [[[1, 2, 0], [4, 5, 3]], [[8, 9, 7], [11, 12, 10]]]
        r = k[0]
        l = k[1]
        anims.push(hops([[r, 10, 800], [r, 10, 800], [l, -10, 800], [r, 10, 800]]))
        anims.push(hops([[r, 9, 800], [r, 9, 1600]]))
        anims.push(hops([[r, 8, 800], [r, 8, 1600]]))
        anims.push(hops([[l, -10, 800], [l, -10, 800], [r, 10, 800], [l, -10, 800]]))
        anims.push(hops([[l, -10, 800], [l, -10, 1600]]))
        ' the escape: this one repeats 6 times (0x407ad8 count), off the lane
        anims.push(hops([[l, -12, 30], [l, -12, 30], [l, -12, 30], [l, -12, 30], [l, -12, 30], [l, -12, 30]]))
    end for
    return anims
end function

function DeerAnims() as object
    walk = []
    for n = 1 to 8
        for f = 0 to 2
            walk.push([f, 4, 0, 100])
        end for
    end for
    return {
        walk: walk
        fall: [[3, 0, 0, 1000], [4, 0, 0, 1000]]
        ' the ball off the deer: up and back, then down into the snow
        ballUp: [[0, -2, -30, 40], [0, -2, -24, 40], [0, -2, -18, 40], [1, -2, -12, 40], [1, -2, -6, 40], [1, -2, 0, 40], [2, -2, 6, 40], [2, -2, 12, 40]]
        ballDown: [[2, -1, -16, 40], [2, -1, -10, 40], [2, -1, -4, 40], [2, -1, 0, 40], [2, -1, 4, 40], [2, -1, 10, 40], [2, -1, 16, 40], [2, -1, 22, 40], [3, -1, 28, 40], [3, -1, 30, 40]]
    }
end function

' ---------------------------------------------------------------------------
' A small sprite engine: frames preloaded as posters, a position (centre),
' a script, a frame cycle and a flight
' ---------------------------------------------------------------------------
function makeActor(v as object, stems as object, home as object) as object
    a = { posters: [], stems: stems, cur: 0, x: home[0], y: home[1], homeX: home[0], homeY: home[1], shown: false, script: invalid, cycle: invalid, fly: invalid, follow: invalid }
    for each s in stems
        p = addSprite(v, s, home[0], home[1])
        if p <> invalid then p.visible = false
        a.posters.push(p)
    end for
    m.actors.push(a)
    return a
end function

sub actorRefresh(a as object)
    for k = 0 to a.posters.count() - 1
        p = a.posters[k]
        if p <> invalid then p.visible = (a.shown and k = a.cur)
    end for
end sub

sub actorFrame(a as object, f as integer)
    if a.cur = f then return
    a.cur = f
    actorRefresh(a)
end sub

sub actorShow(a as object, show as boolean)
    a.shown = show
    actorRefresh(a)
    if a.follow <> invalid then actorShow(a.follow, show)
end sub

sub actorPlace(a as object, x as float, y as float)
    dx = x - a.x
    dy = y - a.y
    a.x = x
    a.y = y
    for each p in a.posters
        if p <> invalid then moveSprite(p, x, y)
    end for
    ' the deer's head goes where the deer goes (the original's link at +0xcc)
    if a.follow <> invalid then actorPlace(a.follow, a.follow.x + dx, a.follow.y + dy)
end sub

' 0x406c00: back to its home spot
sub actorHome(a as object)
    actorPlace(a, a.homeX, a.homeY)
end sub

' 0x40806c + 0x407834: stop animating and drop its timers
sub actorStop(a as object)
    a.script = invalid
    a.cycle = invalid
    a.fly = invalid
    a.gen = a.gen + 1
end sub

sub actorScript(a as object, steps as object, done as string)
    a.script = { steps: steps, t0: nowSec(), idx: -1, done: done }
end sub

' 0x407858: flip through `count` frames from `first` every `ms`
sub actorCycle(a as object, first as integer, count as integer, ms as integer)
    a.cycle = { first: first, count: count, ms: ms, t0: nowSec() }
end sub

' 0x406970 / 0x406ac4: a straight flight. Progress runs 0-10000, `10000 /
' speedDiv` per tick of `tickMs`; past slowAt% it slows by 2/3 each tick (not
' under 100); `done` runs once progress reaches doneAt%.
' o = { x0, y0, x1, y1, tickMs, speedDiv, slowAt, done, doneAt }
sub actorFly(a as object, o as object)
    tick = o.tickMs / 1000.0
    if tick < m.T.step then tick = m.T.step
    a.fly = { x0: o.x0, y0: o.y0, x1: o.x1, y1: o.y1, tick: tick, p: 0, v: Int(10000 / o.speedDiv), slowAt: o.slowAt * 100, doneAt: o.doneAt * 100, done: o.done, next: nowSec() + tick }
    actorPlace(a, o.x0, o.y0)
end sub

sub critterLater(a as object, ms as integer, action as string)
    m.critterJobs.push({ at: nowSec() + ms / 1000.0, actor: a, gen: a.gen, action: action })
end sub

sub actorTick(a as object, t as float)
    s = a.script
    if s <> invalid
        elapsed = (t - s.t0) * 1000
        acc = 0
        k = 0
        for k = 0 to s.steps.count() - 1
            if elapsed < acc + s.steps[k][3] then exit for
            acc = acc + s.steps[k][3]
        end for
        while s.idx < k and s.idx < s.steps.count() - 1
            s.idx = s.idx + 1
            stp = s.steps[s.idx]
            actorFrame(a, stp[0])
            if stp[1] <> 0 or stp[2] <> 0 then actorPlace(a, a.x + stp[1], a.y + stp[2])
        end while
        if k >= s.steps.count()
            a.script = invalid
            if s.done <> "" then critterRun(a, s.done)
        end if
    end if
    c = a.cycle
    if c <> invalid then actorFrame(a, c.first + (Int((t - c.t0) * 1000 / c.ms) mod c.count))
    f = a.fly
    while f <> invalid
        if t < f.next then exit while
        f.next = f.next + f.tick
        f.p = f.p + f.v
        if f.p > 10000 then f.p = 10000
        if f.p >= f.slowAt
            f.v = Int(f.v * 2 / 3)
            if f.v < 100 then f.v = 100
        end if
        if f.p < 10000
            actorPlace(a, f.x0 - (f.x0 - f.x1) * f.p / 10000, f.y0 - (f.y0 - f.y1) * f.p / 10000)
        else
            actorPlace(a, f.x1, f.y1)
            a.fly = invalid
        end if
        if f.p >= f.doneAt and f.done <> ""
            d = f.done
            f.done = ""
            critterRun(a, d)
        end if
        f = a.fly
    end while
end sub

' ---------------------------------------------------------------------------
' Setup and game start
' ---------------------------------------------------------------------------
sub critterBuild(v as object)
    sp = CritterSpots()
    m.actors = []
    m.critterJobs = []
    m.deer = makeActor(v, ["Deer1", "Deer2", "Deer3", "DeerFall", "DeerDead"], sp.deer)
    m.deerHead = makeActor(v, ["DeerHeadWalk", "DeerHeadLook"], sp.deer)
    m.deer.follow = m.deerHead
    m.deerBall = makeActor(v, ["Ball50", "Ball40", "Ball30", "Ball30Snow"], sp.deerBall)
    m.turds = []
    for each spot in sp.turds
        m.turds.push(makeActor(v, ["Turds1", "Turds2", "Turds3"], spot))
    end for
    m.kalvin = makeActor(v, ["Kalvin_Hop_A", "Kalvin_Hop_B", "Kalvin_Hop_C", "Kalvin_Hop_ARX", "Kalvin_Hop_BRX", "Kalvin_Hop_CRX", "KalvinDead", "Bunny1", "Bunny2", "Bunny3", "Bunny1RX", "Bunny2RX", "Bunny3RX"], sp.kalvin)
    m.bird = makeActor(v, ["Bird1", "Bird2", "Bird3", "BirdFrog1", "BirdFrog2", "BirdFrog3"], sp.bird)
    for each a in m.actors
        a.gen = 0
    end for
    m.kalvinAnims = KalvinAnims()
    m.deerAnims = DeerAnims()
end sub

' Game start: 0x4164d8 (Kalvin, turds, bird) and 0x412e08 (deer)
sub critterGameStart()
    m.critterJobs = []
    for each a in m.actors
        actorStop(a)
        actorHome(a)
        actorShow(a, false)
        actorFrame(a, 0)
    end for
    m.turdCount = 0
    m.critterKind = 0
    m.kalvinPassed = true
    m.birdDone = true
    m.deerFrame = Rnd(5)      ' 1-5: the frame index it may first come out on
    m.deerPresent = false
    m.deerHit = false
    m.deerScored = false
    m.kalvinY = m.kalvin.homeY
    m.kalvinY2 = m.kalvinY - 10
end sub

' ---------------------------------------------------------------------------
' Kalvin (0x4163d4 and on)
' ---------------------------------------------------------------------------
sub critterStart(kind as integer)
    sp = CritterSpots()
    m.critterKind = kind
    actorStop(m.bird)
    actorHome(m.bird)
    actorShow(m.bird, false)
    kalvinReset()
    m.kalvinPassed = true
    m.birdDone = false
    m.kalvinY = m.kalvin.homeY
    m.kalvinY2 = m.kalvinY - 10
    critterLater(m.kalvin, randRange(sp.kalvinStartMs[0], sp.kalvinStartMs[1]), "hop")
    m.kalvinPassed = false
end sub

' 0x415f80
sub kalvinReset()
    actorStop(m.kalvin)
    actorHome(m.kalvin)
    actorShow(m.kalvin, false)
end sub

function kalvinBase() as integer
    if m.critterKind = 0 then return 0
    return 6
end function

sub critterRun(a as object, action as string)
    sp = CritterSpots()
    if action = "hop"
        ' 0x415ddc: right if left of the middle, else left
        actorShow(m.kalvin, true)
        if m.kalvin.x < 160
            n = kalvinBase() + Rnd(3) - 1
        else
            n = kalvinBase() + 3 + Rnd(2) - 1
        end if
        actorScript(m.kalvin, m.kalvinAnims[n], "hopped")
        if m.critterKind = 0 then playSound("frogcroak")
    else if action = "hopped"
        critterLater(m.kalvin, sp.hopGapMs, "nextHop")
    else if action = "nextHop"
        ' 0x415eb0: the bunny leaves a turd near the middle
        if m.critterKind = 1 and m.turdCount < sp.turdMax and Abs(m.kalvin.x - 160) < sp.turdZone
            td = m.turds[m.turdCount]
            m.turdCount = m.turdCount + 1
            actorShow(td, true)
            actorPlace(td, m.kalvin.x, m.kalvin.y)
            actorFrame(td, Rnd(3) - 1)
        end if
        critterRun(a, "hop")
    else if action = "birdLanded"
        ' 0x4160c0 -> 0x41608c -> 0x415fc8
        m.bird.cycle = invalid
        actorFrame(m.bird, 2)
        critterLater(m.bird, 200, "birdPeck")
    else if action = "birdPeck"
        actorFrame(m.bird, 2)
        critterLater(m.bird, 200, "birdAway")
    else if action = "birdAway"
        kalvinReset()
        actorCycle(m.bird, 3, 3, 200)
        actorFly(m.bird, { x0: m.bird.x, y0: m.bird.y, x1: m.bird.homeX, y1: m.bird.homeY, tickMs: 50, speedDiv: 30, slowAt: 100, done: "", doneAt: 100 })
        playSound("birddie")
    ' --- deer ---
    else if action = "deerIn"
        critterLater(m.deer, 400, "deerLook")
    else if action = "deerLook"
        ' 0x412d5c
        m.deerPresent = true
        if not m.deerHit then actorFrame(m.deerHead, 1)
    else if action = "deerBallUp"
        ' 0x416f5c: the deer goes down
        elvesUnscare()
        actorShow(m.deerHead, false)
        m.deer.follow = invalid
        actorScript(m.deer, m.deerAnims.fall, "")
        playSound("Hit")
        actorScript(m.deerBall, m.deerAnims.ballDown, "deerBallDown")
    else if action = "deerBallDown"
        critterLater(m.deerBall, 1500, "deerDone")
    else if action = "deerDone"
        ' 0x416f10: the scoreboard, then Santa 500 ms later (GameScene)
        m.deerScored = true
    end if
end sub

' Every left-view ball step while it rolls (0x417074 calls). Returns true if
' the ball hit the deer (the roll ends there).
function critterBallStep(st as object) as boolean
    sp = CritterSpots()
    ' 0x412d2c: the deer looks away as the ball comes
    if m.deerPresent and not m.deerHit and st.y <= sp.deerHeadAwayY then actorFrame(m.deerHead, 0)
    ' 0x416288: Kalvin
    kalvinLive = not m.kalvinPassed
    if m.birdDone then kalvinLive = false
    if kalvinLive and st.y <= m.kalvinY
        hit = false
        if m.kalvin.shown then hit = ballOverlaps(m.kalvin, st)
        if hit
            if m.critterKind = 0 and Abs(m.kalvin.x - st.x) < sp.squashPx
                ' squashed
                actorStop(m.kalvin)
                actorFrame(m.kalvin, 6)
                playSound("froguh")
            else
                critterRollEnd()
            end if
        end if
        if st.y <= m.kalvinY2 then m.kalvinPassed = true
    end if
    ' 0x417074 / 0x412cc8: into the left gutter from the far-left stop with
    ' the deer out: it gets hit (once)
    deerHittable = (st.newGutter and st.gutter = -1)
    if not m.deerPresent or m.deerHit or m.aimState <> 0 then deerHittable = false
    if deerHittable
        m.deerHit = true
        deerStruck(st)
        return true
    end if
    return false
end function

' The original's sprite hit test (0x406868): the opaque areas overlap
function ballOverlaps(a as object, st as object) as boolean
    r1 = opaqueRect(a.stems[a.cur], a.x, a.y, 1.0)
    sizes = Ball_LeftSizes()
    k = Int(st.size)
    if k < 0 then k = 0
    if k > sizes.count() - 1 then k = sizes.count() - 1
    r2 = opaqueRect(sizes[k], st.x, st.y, 1.0)
    if r1 = invalid or r2 = invalid then return false
    return r1[0] < r2[2] and r2[0] < r1[2] and r1[1] < r2[3] and r2[1] < r1[3]
end function

function opaqueRect(stem as dynamic, cx as dynamic, cy as dynamic, scale as dynamic) as dynamic
    if stem = invalid then return invalid
    info = m.assets.images[stem]
    if info = invalid then return invalid
    x0 = cx - info.w * scale / 2
    y0 = cy - info.h * scale / 2
    b = info.bbox
    if b = invalid then b = [0, 0, info.w, info.h]
    return [x0 + b[0] * scale, y0 + b[1] * scale, x0 + b[2] * scale, y0 + b[3] * scale]
end function

' After the roll (0x4160f4): Kalvin hops off, or the bird comes for the frog
sub critterRollEnd()
    if not m.kalvin.shown or m.birdDone then return
    if m.kalvin.cur <> 6
        actorStop(m.kalvin)
        actorScript(m.kalvin, m.kalvinAnims[kalvinBase() + 5], "")
        if m.critterKind = 0 then playSound("frogcroak")
    else
        actorStop(m.bird)
        actorHome(m.bird)
        actorShow(m.bird, true)
        actorCycle(m.bird, 0, 3, 200)
        actorFly(m.bird, { x0: m.bird.homeX, y0: m.bird.homeY, x1: m.kalvin.x, y1: m.kalvin.y - 10, tickMs: 20, speedDiv: 30, slowAt: 80, done: "birdLanded", doneAt: 100 })
        playSound("birddie")
    end if
    m.birdDone = true
end sub

' ---------------------------------------------------------------------------
' The deer (0x412d90, 0x416fac)
' ---------------------------------------------------------------------------
' Each set-down (0x418008): from its frame on, the deer walks in if it isn't out
sub critterSetDown()
    if m.game.frame < m.deerFrame or m.deerPresent then return
    actorStop(m.deer)
    m.deer.follow = m.deerHead
    actorHome(m.deer)
    m.deerHead.x = m.deer.x
    m.deerHead.y = m.deer.y
    actorPlace(m.deerHead, m.deer.x, m.deer.y)
    actorFrame(m.deer, 0)
    actorFrame(m.deerHead, 0)
    actorShow(m.deer, true)
    actorScript(m.deer, m.deerAnims.walk, "deerIn")
    m.deerHit = false
end sub

sub deerStruck(st as object)
    hideBalls()
    actorStop(m.deerBall)
    actorFrame(m.deerBall, 0)
    actorPlace(m.deerBall, st.x, st.y)
    actorShow(m.deerBall, true)
    playSound("BowlDrop")
    m.deerScored = false
    actorScript(m.deerBall, m.deerAnims.ballUp, "deerBallUp")
end sub

' The deer turns to look (Santa's reaction 0x4128d4, after the lift 0x415328)
' or away (the rods grabbing, 0x41553c)
sub deerLook(look as boolean)
    if not m.deerPresent or m.deerHit then return
    if look then actorFrame(m.deerHead, 1) else actorFrame(m.deerHead, 0)
end sub

sub crittersTick()
    t = nowSec()
    if m.critterJobs.count() > 0
        due = []
        keep = []
        for each j in m.critterJobs
            if t >= j.at then due.push(j) else keep.push(j)
        end for
        m.critterJobs = keep
        for each j in due
            if j.gen = j.actor.gen then critterRun(j.actor, j.action)
        end for
    end if
    for each a in m.actors
        actorTick(a, t)
    end for
end sub
