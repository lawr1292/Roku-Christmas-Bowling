' ---------------------------------------------------------------------------
' Elves on screen: three stacked layers (body, head, arms) with the
' original's frame lists, plus the timed things elves do (from the
' original's code; see tools/reverse/NOTES.md, "Elf behaviour"):
'   falls      knocked into the air, land as a knocked-out elf
'   scared     scared face, arms flapping, as the ball comes
'   dodge      the front elf side-steps the ball
'   smoking    hand to mouth, puff of smoke, repeat
'   fidget     tiny random sideways shuffles
' Every elf exists twice (left view at 1/4 size, right view at full size);
' state is kept per elf number in m.elfState and drawn to both.
' ---------------------------------------------------------------------------

' The original's frame lists for each layer (index = frame number)
function ElfFrames() as object
    return {
        body: ["Elf_Body0", "Elf_Body_Kick", "Elf_Body_Back", "Elf_Body_Ass", "ElfBodySideStep", "ElfBodySideStepRX", "ElfFly0", "ElfFallBackRX", "ElfDead0", "ElfDead1", "ElfFly0RX", "ElfFallBack", "ElfDead0RX", "ElfDead1RX"]
        head: ["Elf0", "ElfSmoke2", "Elf2", "ElfHeadBack", "BloodyNeck1", "BloodyNeck2", "ElfHeadBlush", "ElfFart", "Elf0_Talk"]
        arms: ["Elf_ArmsNothing", "Arms_Flail", "Elf_ArmsSmoke1", "Elf_ArmsSmoke2", "ArmsDance1", "ArmsDance1RX", "Arms_Scared", "Arms_Scared2", "Elf_ArmsSign1a", "Elf_ArmsSign1b", "Elf_ArmsSign2a", "Elf_ArmsSign2b", "Arms_Sign3", "Arms_Sign3b", "Elf_Arms_Ass", "ArmsHoldNose"]
    }
end function

' Frames loaded up front (switching to an unloaded image blinks)
function ElfPreload() as object
    return {
        body: [0, 4, 6, 7, 8, 9, 10, 11, 12, 13]
        head: [0, 1, 2]
        arms: [0, 2, 3, 6, 7]
    }
end function

' Original numbers used below
function ElfMotion() as object
    return {
        launchVy: -18        ' px per tick upward when knocked
        gravity: 2           ' px per tick, per tick
        scaredFlapMs: 100
        ' the dodge (body animation 4): [frame, dx px, ms] steps
        dodge: [[4, 0, 60], [0, 30, 60], [4, 0, 60], [0, 30, 60], [4, 0, 60], [0, 30, 200], [4, -30, 80], [0, 0, 80], [4, -30, 80], [0, 0, 80], [4, -30, 80], [0, 0, 80]]
        smokeWaitMs: [1000, 3000]   ' between puffs
        smokeHoldMs: 1500           ' hand at mouth
        smokePuffMs: 250            ' smoke on the face
        smokeAfterMs: 300
        fidgetMs: [1500, 4500]
    }
end function

function nowSec() as float
    return m.clock.TotalMilliseconds() / 1000.0
end function

function randRange(lo as integer, hi as integer) as integer
    return lo + Rnd(hi - lo + 1) - 1
end function

' ---------------------------------------------------------------------------
' Building
' ---------------------------------------------------------------------------

' A layer: a Group holding one Poster per frame used, only one visible
function makeElfLayer(parent as object, stems as object, preload as object, x as float, cy as float, scale as float) as object
    g = parent.createChild("Group")
    posters = []
    for i = 0 to stems.count() - 1
        posters.push(invalid)
    end for
    layer = { g: g, stems: stems, posters: posters, cur: -1, x: x, cy: cy, scale: scale }
    for each f in preload
        elfLayerPoster(layer, f).visible = false
    end for
    setLayerFrame(layer, 0)
    return layer
end function

function elfLayerPoster(layer as object, f as integer) as object
    p = layer.posters[f]
    if p = invalid
        p = addSprite(layer.g, layer.stems[f], layer.x, layer.cy, layer.scale)
        layer.posters[f] = p
    end if
    return p
end function

sub setLayerFrame(layer as object, f as integer)
    if layer.cur = f then return
    if layer.cur >= 0 then layer.posters[layer.cur].visible = false
    p = elfLayerPoster(layer, f)
    if p <> invalid then p.visible = true
    layer.cur = f
end sub

' Elf built from the original's three layers (body, head, arms), plus its
' pinsetter rod drawn in front of it. The Group's translation moves the whole
' elf (and its rod): lifts, falls, dodges, fidgets.
function addElf(parent as object, x as float, feetY as float, scale as float) as object
    place = ElfPlacement()
    mach = m.mach
    frames = ElfFrames()
    pre = ElfPreload()
    g = parent.createChild("Group")
    cy = feetY - place.feetOffset * scale
    e = { g: g, x: x, cy: cy, scale: scale }
    e.body = makeElfLayer(g, frames.body, pre.body, x, cy, scale)
    e.head = makeElfLayer(g, frames.head, pre.head, x, cy, scale)
    ' talking: the original draws a small open mouth over the face
    e.mouth = addSprite(g, "Elf0_Talk", x, cy, scale)
    e.mouth.visible = false
    e.arms = makeElfLayer(g, frames.arms, pre.arms, x, cy, scale)
    e.rodDownY = cy - mach.rodAboveHead * scale
    e.rodUpY = e.rodDownY - mach.rodTravel * scale
    e.rod = addSprite(g, "OneRacker", x, e.rodUpY, scale)
    e.rod.visible = false
    ' the special elf's rod, taking its head with it
    e.rodHead = addSprite(g, "OneRackerHead", x, e.rodUpY, scale)
    e.rodHead.visible = false
    e.lift = mach.rodTravel * scale
    return e
end function

' ---------------------------------------------------------------------------
' Per-elf state, drawn to both views
' ---------------------------------------------------------------------------
function newElfState() as object
    return { fall: invalid, lying: false, scared: false, dodge: invalid, smoke: invalid, fidgetNext: -1, jx: 0, activity: 0, scripts: {}, cycles: {}, talk: invalid, gx: 0, gy: 0 }
end function

sub resetElfStates()
    m.elfState = []
    for i = 0 to 9
        m.elfState.push(newElfState())
    end for
end sub

sub elfFrame(i as integer, layerName as string, f as integer)
    setLayerFrame(m.leftElves[i][layerName], f)
    setLayerFrame(m.rightElves[i][layerName], f)
end sub

sub elfShowLayer(i as integer, layerName as string, show as boolean)
    m.leftElves[i][layerName].g.visible = show
    m.rightElves[i][layerName].g.visible = show
end sub

' Offset an elf from its spot (original right-view px; the left view moves
' a quarter as far)
sub elfOffset(i as integer, dx as float, dy as float)
    for each e in [m.leftElves[i], m.rightElves[i]]
        e.g.translation = [dx * e.scale, dy * e.scale]
    end for
end sub

' Back to standing normally (new rack, or survivors set back down)
sub elfReset(i as integer, visible as boolean)
    gagForget(i)
    m.elfState[i] = newElfState()
    for each e in [m.leftElves[i], m.rightElves[i]]
        e.g.translation = [0, 0]
        ' no clipping: a box far bigger than the screen (a 0x0 box hides
        ' everything on a real Roku)
        e.g.clippingRect = [-4000, -4000, 8000, 8000]
        e.g.visible = visible
        setLayerFrame(e.body, 0)
        setLayerFrame(e.head, 0)
        setLayerFrame(e.arms, 0)
        e.body.g.visible = true
        e.head.g.visible = true
        e.arms.g.visible = true
        e.mouth.visible = false
    end for
    ' a headless elf stays headless until the next fresh rack
    if m.headless[i] then elfCycle(i, "head", 4, 2, GagTimes().neckMs)
end sub

' ---------------------------------------------------------------------------
' Starting things
' ---------------------------------------------------------------------------

' Knocked down: after `delayMs`, fly up with sideways speed vx (px/tick)
sub elfStartFall(i as integer, vx as integer, delayMs as integer)
    st = m.elfState[i]
    st.scared = false
    st.dodge = invalid
    st.smoke = invalid
    st.fidgetNext = -1
    st.scripts = {}
    st.cycles = {}
    st.talk = invalid
    elfMouth(i, false)
    gagForget(i)
    ' one of the four flying poses: fly or fall back, plain or mirrored
    pose = 6
    if Rnd(2) = 1 then pose = 10
    pose = pose + Rnd(2) - 1
    st.fall = { t0: nowSec() + delayMs / 1000.0, started: false, vx: vx, pose: pose, landed: false }
end sub

sub elfStartScared(i as integer)
    elfStopActivity(i)
    st = m.elfState[i]
    st.smoke = invalid
    st.scared = true
    st.scaredT0 = nowSec()
    elfFrame(i, "head", 2)
end sub

' The original's 0x4141d0, run first when an elf gets scared: its timers and
' animations stop (dance, sign, slaps, chant), arms go down, mouth stops
sub elfStopActivity(i as integer)
    gagForget(i)
    st = m.elfState[i]
    st.scripts = {}
    st.cycles = {}
    elfStopTalk(i)
    elfFrame(i, "arms", 0)
end sub

sub elfStopScared(i as integer)
    st = m.elfState[i]
    if not st.scared then return
    st.scared = false
    elfFrame(i, "head", 0)
    elfFrame(i, "arms", 0)
end sub

sub elfStartDodge(i as integer)
    st = m.elfState[i]
    st.scared = false
    st.smoke = invalid
    st.dodge = { t0: nowSec(), step: -1, dx: 0 }
    elfFrame(i, "head", 0)
    elfFrame(i, "arms", 0)
end sub

sub elfStartSmoking(i as integer)
    mo = ElfMotion()
    st = m.elfState[i]
    elfFrame(i, "arms", 2)
    st.smoke = { phase: "wait", until: nowSec() + randRange(mo.smokeWaitMs[0], mo.smokeWaitMs[1]) / 1000.0 }
end sub

sub elfStartFidget(i as integer)
    mo = ElfMotion()
    m.elfState[i].fidgetNext = nowSec() + randRange(mo.fidgetMs[0], mo.fidgetMs[1]) / 1000.0
end sub

' ---------------------------------------------------------------------------
' Every tick
' ---------------------------------------------------------------------------
sub elvesTick()
    gagsTick()
    t = nowSec()
    mo = ElfMotion()
    for i = 0 to 9
        st = m.elfState[i]
        if st.fall <> invalid and not st.fall.landed then updateFall(i, st, t, mo)
        if st.scared
            if Int((t - st.scaredT0) * 1000 / mo.scaredFlapMs) mod 2 = 0 then elfFrame(i, "arms", 6) else elfFrame(i, "arms", 7)
        end if
        if st.dodge <> invalid then updateDodge(i, st, t, mo)
        if st.smoke <> invalid then updateSmoke(i, st, t, mo)
        if st.fidgetNext > 0 and t >= st.fidgetNext and st.fall = invalid and st.dodge = invalid and st.scripts.count() = 0
            st.jx = randRange(-2, 2)
            elfOffset(i, st.jx, 0)
            elfStartFidget(i)
        end if
    end for
end sub

' Up at launchVy with gravity, sideways at vx; lands back at its own height
' as a knocked-out elf (the original's 0x414d30 / 0x414cb4)
sub updateFall(i as integer, st as object, t as float, mo as object)
    f = st.fall
    if t < f.t0 then return
    if not f.started
        f.started = true
        elfShowLayer(i, "head", false)
        elfShowLayer(i, "arms", false)
        elfFrame(i, "body", f.pose)
    end if
    n = Int((t - f.t0) / m.T.step)
    y = mo.launchVy * n + mo.gravity * n * (n - 1) / 2
    x = st.jx + f.vx * n
    if n > 0 and y >= 0
        y = 0
        f.landed = true
        st.lying = true
        st.lyingX = x
        ' knocked out: one of two poses, mirrored if it flew mirrored
        if f.pose < 10 then dead = 8 else dead = 12
        elfFrame(i, "body", dead + Rnd(2) - 1)
    end if
    elfOffset(i, x, y)
end sub

sub updateDodge(i as integer, st as object, t as float, mo as object)
    d = st.dodge
    elapsed = (t - d.t0) * 1000
    acc = 0
    k = 0
    for k = 0 to mo.dodge.count() - 1
        if elapsed < acc + mo.dodge[k][2] then exit for
        acc = acc + mo.dodge[k][2]
    end for
    ' apply every step started since last tick
    while d.step < k and d.step < mo.dodge.count() - 1
        d.step = d.step + 1
        s = mo.dodge[d.step]
        d.dx = d.dx + s[1]
        elfFrame(i, "body", s[0])
        elfOffset(i, st.jx + d.dx, 0)
    end while
    if k >= mo.dodge.count()
        elfFrame(i, "body", 0)
        elfOffset(i, st.jx, 0)
        st.dodge = invalid
        elfSpeak(i, "ElvesLaugh", 100)   ' 0x4137f8
    end if
end sub

sub updateSmoke(i as integer, st as object, t as float, mo as object)
    s = st.smoke
    if t < s.until then return
    if s.phase = "wait"
        elfFrame(i, "arms", 3)               ' hand to mouth
        s.phase = "hold"
        s.until = t + mo.smokeHoldMs / 1000.0
    else if s.phase = "hold"
        elfFrame(i, "arms", 2)
        elfFrame(i, "head", 1)               ' puff of smoke
        s.phase = "puff"
        s.until = t + mo.smokePuffMs / 1000.0
    else if s.phase = "puff"
        elfFrame(i, "head", 0)
        s.phase = "after"
        s.until = t + (mo.smokeAfterMs - mo.smokePuffMs) / 1000.0
    else
        s.phase = "wait"
        s.until = t + randRange(mo.smokeWaitMs[0], mo.smokeWaitMs[1]) / 1000.0
    end if
end sub

' ---------------------------------------------------------------------------
' The rake going back up wipes knocked-out elves into the pit (the original's
' 0x417a00): each is cut off at the rake's crossbar as it passes; once the
' crossbar reaches the pit's edge the rest sinks out of sight.
' rakeBottom/leftRakeBottom: bottom edge of each rake on screen.
' ---------------------------------------------------------------------------
sub elvesRakeWipe(rakeBottom as float, leftRakeBottom as float)
    for i = 0 to 9
        st = m.elfState[i]
        if st.lying
            ' right view
            e = m.rightElves[i]
            sink = 0
            bar = rakeBottom + 10
            if rakeBottom <= 210
                sink = (210 - rakeBottom) / 3
                bar = 194
            end if
            e.g.translation = [e.g.translation[0], sink]
            elfBottom = e.cy + 130
            if bar < elfBottom then e.g.clippingRect = [-2000, -2000, 4000, (bar - sink) + 2000]
            ' left view
            e = m.leftElves[i]
            bar = leftRakeBottom + 2
            elfBottom = e.cy + 130 * e.scale
            if bar < elfBottom then e.g.clippingRect = [-2000, -2000, 4000, bar + 2000]
            if leftRakeBottom <= 224 then e.g.visible = false
        end if
    end for
end sub
