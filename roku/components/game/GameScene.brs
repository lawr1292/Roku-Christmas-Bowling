' ---------------------------------------------------------------------------
' Where the original 640x480 screen goes on the 1280x720 TV picture. Many TVs
' crop the edges (overscan), so the game fits Roku's "action safe" area, the
' inner 90%: 1.35x -> 864x648, centred.
' ---------------------------------------------------------------------------
function StageFit() as object
    return { x: 208, y: 36, scale: 1.35 }
end function

' ---------------------------------------------------------------------------
' Elf placement. The original computes these in code (they are not in the
' layout data); these were measured from a screenshot of the original.
' ---------------------------------------------------------------------------
function ElfPlacement() as object
    L = Lane()
    return {
        ' Elf frames are 140x260; the elf's feet sit 43px below the frame centre
        feetOffset: 43
        ' Far end of the lane in the left view, at the quarter size the
        ' original pre-builds ("#4" frames)
        left: { cx: L.cx, backFeetY: L.backRowY, spacing: 17.5, rowStep: L.rowStepY, scale: 0.25 }
        ' Close-up in the right view, full size
        right: { cx: 480, backFeetY: 242, spacing: 70, rowStep: 30, scale: 1.0 }
    }
end function


' Elves in the original's numbering (as the pin map's ElfMarker00..09):
' back row right to left, then the next rows right to left, front elf last.
' Values are horizontal slots in half-spacings from the centre.
function PinRows() as object
    return [[3, 1, -1, -3], [2, 0, -2], [1, -1], [0]]
end function

function PinRowOf() as object
    return [0, 0, 0, 0, 1, 1, 1, 2, 2, 3]
end function

' Timings, from the original's code. Its motion runs on an engine tick it
' asks Windows for every 20-30ms, which the coarse Windows clock stretches;
' `step` is that tick as it plays out (the aim sweep was tuned to it).
function Timing() as object
    return {
        step: 0.04           ' one engine tick (aim sweep, rake, rods)
        ballStep: 0.048      ' ball tick: a touch slower than the original's, as
                             ' the lane looks longer on a TV
        settle: 0.5          ' ball gone -> Santa reacts (plus any taunt)
        react: 1.0           ' Santa reacts -> pinsetter
        liftPause: 0.4       ' rods hold the standing elves before lifting
        sweepPause: 0.3      ' rake waits at the front before raking back
        afterSweep: 0.1
        beforeSetDown: 0.3
    }
end function

' Pinsetter and sweeper travel, original screen px (right view; the left
' view moves a quarter as far)
function Machine() as object
    return {
        rodTravel: 336       ' rods come down 336px, 8px per tick
        rodStep: 8
        rodAboveHead: 120    ' rod centre sits this far above the elf's centre:
                             ' the cage covers hat and face, beard below (as
                             ' the original's OneRackerHead picture)
        rakeLowest: 152      ' rake comes down until its centre passes y=152
        rakeStep: 8
    }
end function

' ---------------------------------------------------------------------------
sub init()
    m.top.backgroundColor = "0x000000FF"
    m.top.backgroundURI = ""
    m.stage = m.top.findNode("stage")
    fit = StageFit()
    m.stage.translation = [fit.x, fit.y]
    m.stage.scale = [fit.scale, fit.scale]
    m.leftView = m.top.findNode("leftView")
    m.rightView = m.top.findNode("rightView")
    m.overlay = m.top.findNode("overlay")
    m.scoreText = m.top.findNode("scoreText")

    m.assets = ParseJson(ReadAsciiFile("pkg:/assets.json"))
    layout = ParseJson(ReadAsciiFile("pkg:/layout.json"))
    if m.assets = invalid or layout = invalid
        showError("Assets missing - run tools/build.py --exe elfbowl.exe")
        return
    end if
    ' JSON objects on the Roku are case-sensitive: look sounds up by
    ' lower-case name (the exe mixes "ElfScream" and "elfscream")
    m.soundIndex = {}
    for each k in m.assets.sounds
        m.soundIndex[LCase(k)] = m.assets.sounds[k]
    end for
    m.L = layout.game
    m.lane = Lane()
    m.T = Timing()
    m.mach = Machine()

    buildLeftView()
    buildRightView()
    buildOverlay()
    buildScoreText()
    buildSounds()

    m.clock = CreateObject("roTimespan")
    m.ticker = m.top.findNode("ticker")
    m.ticker.observeField("fire", "onTick")

    newGame(1)
    m.ticker.control = "start"
    m.top.setFocus(true)
end sub

' ---------------------------------------------------------------------------
' Sprite helpers
' ---------------------------------------------------------------------------

' Place image `stem` centred on (x, y) in original 640x480 coordinates
function addSprite(parent as object, stem as string, x as float, y as float, scale = 1.0 as float) as object
    info = m.assets.images[stem]
    if info = invalid
        print "GameScene: missing image "; stem
        return invalid
    end if
    p = parent.createChild("Poster")
    w = info.w * scale
    h = info.h * scale
    p.width = w
    p.height = h
    p.translation = [x - w / 2, y - h / 2]
    p.uri = info.file
    return p
end function

' Move a poster so it's centred on (cx, cy)
sub moveSprite(p as object, cx as float, cy as float)
    p.translation = [cx - p.width / 2, cy - p.height / 2]
end sub

' A ball: one Group holding a Poster for every size it uses, all loaded up
' front. Switching size just swaps which Poster is visible; changing a
' Poster's image instead makes it blink while the new image loads.
' The Group sits on the ball's centre.
function makeBall(view as object, sizes as object) as object
    g = view.createChild("Group")
    g.visible = false
    posters = []
    for each stem in sizes
        info = m.assets.images[stem]
        p = g.createChild("Poster")
        p.width = info.w
        p.height = info.h
        p.translation = [-info.w / 2, -info.h / 2]
        p.uri = info.file
        p.visible = false
        posters.push(p)
    end for
    return { group: g, posters: posters, shown: -1, layer: -1 }
end function

sub showBall(ball as object, size as integer, x as float, y as float)
    if ball.shown <> size
        if ball.shown >= 0 then ball.posters[ball.shown].visible = false
        ball.posters[size].visible = true
        ball.shown = size
    end if
    ball.group.translation = [x, y]
    ball.group.visible = true
end sub

' Swap a poster's image, keeping it centred on the same spot
sub setSprite(p as object, stem as string)
    info = m.assets.images[stem]
    if p = invalid or info = invalid then return
    if p.uri = info.file then return
    cx = p.translation[0] + p.width / 2
    cy = p.translation[1] + p.height / 2
    p.width = info.w
    p.height = info.h
    p.translation = [cx - info.w / 2, cy - info.h / 2]
    p.uri = info.file
end sub

' Place a sprite at the position the original layout gives `name`.
' Flipped pieces use the original's pre-built "RX" copies (stem + "RX").
function addLaid(parent as object, name as string, stem as string, scale = 1.0 as float) as object
    spot = m.L[name]
    if spot = invalid
        print "GameScene: no layout for "; name
        return invalid
    end if
    return addSprite(parent, stem, spot.x, spot.y, scale)
end function

' 10 elves in bowling-pin formation, in the original's numbering
function addElfFormation(parent as object, cfg as object) as object
    elves = []
    rows = PinRows()
    for r = 0 to rows.count() - 1
        for each slot in rows[r]
            x = cfg.cx + slot * cfg.spacing / 2
            feet = cfg.backFeetY + r * cfg.rowStep
            elves.push(addElf(parent, x, feet, cfg.scale))
        end for
    end for
    return elves
end function

' ---------------------------------------------------------------------------
' Screen construction (draw order follows the original's layout order)
' ---------------------------------------------------------------------------
sub buildLeftView()
    ' Original draw order: lane, aim arrows, ball, elves (with their rods),
    ' the quarter-size rake, then the top scenery - so the elves show through
    ' the tunnel opening, and the parked rake and lifted elves are hidden
    ' behind the scenery - then Santa
    v = m.leftView
    addLaid(v, "LeftSceneL", "LeftSceneBottom")
    addLaid(v, "LeftSceneR", "LeftSceneBottomRX")

    ' Aim arrows; the extra centre arrow (xMarker) sits just above the middle one
    m.arrows = []
    for i = 0 to m.lane.arrowCount - 1
        m.arrows.push(addSprite(v, "MarkerOff", Aim_ArrowX(m.lane, i), m.lane.arrowY))
    end for
    m.aimMarker = addLaid(v, "xMarker", "MarkerOff")

    m.ballL = makeBall(v, Ball_LeftSizes())
    m.leftElfBase = v.getChildCount()
    m.leftElves = addElfFormation(v, ElfPlacement().left)

    ' The original's LeftRake is the big rake at quarter size ("#Rake.bmp")
    m.leftRake = addLaid(v, "LeftRake", "Rake", 0.25)
    m.leftRakeY = m.leftRake.translation[1]
    addLaid(v, "LeftSceneTopL", "LeftSceneTop")
    addLaid(v, "LeftSceneTopR", "LeftSceneTopRX")

    critterBuild(v)
    santaBuild(v)
end sub

sub buildRightView()
    ' Original draw order: lane, elves (with their rods) with the ball
    ' between the rows, the big rake (in front of the elves as it sweeps),
    ' then the back wall, which hides the parked rake and the lifted elves
    v = m.rightView
    addLaid(v, "RightSceneL", "RightSceneBottom")
    addLaid(v, "RightSceneR", "RightSceneBottomRX")
    m.rightElfBase = v.getChildCount()
    m.rightElves = addElfFormation(v, ElfPlacement().right)
    m.ballR = makeBall(v, Ball_RightSizes())
    m.rake = addLaid(v, "Rake", "Rake")
    m.rakeUpY = m.rake.translation[1]
    addLaid(v, "BackWallL", "RightSceneTop")
    addLaid(v, "BackWallR", "RightSceneTopRX")
end sub

sub buildOverlay()
    o = m.overlay
    addLaid(o, "BlackLine", "BlackLine")

    ' Pin map: dot ElfMarker0N is elf N
    addLaid(o, "PinsBoard", "PinsBoard")
    m.elfMarkers = []
    for i = 0 to 9
        m.elfMarkers.push(addLaid(o, "ElfMarker0" + i.toStr(), "ElfMarkerOn"))
    end for
    m.ballMarkers = [addLaid(o, "BallMarker0", "BallOn"), addLaid(o, "BallMarker1", "BallOn")]

    ' Scoreboard
    addLaid(o, "Scoreboard", "ScoreBoard")
    addLaid(o, "LightsOn", "LightsOn")
    m.scoreBoxes = []
    for i = 0 to 9
        stem = "ScoreBox"
        if i = 9 then stem = "ScoreBoxLast"
        m.scoreBoxes.push(addLaid(o, "Score0" + i.toStr(), stem))
    end for
    addLaid(o, "Quit", "QuitOff")
end sub

' Convert original coordinates to screen pixels
function toScreen(x as float, y as float) as object
    fit = StageFit()
    return [fit.x + x * fit.scale, fit.y + y * fit.scale]
end function

function makeLabel(parent as object, x as float, y as float, w as float, h as float, size as integer) as object
    lbl = parent.createChild("Label")
    k = StageFit().scale
    lbl.translation = toScreen(x, y)
    lbl.width = w * k
    lbl.height = h * k
    lbl.horizAlign = "center"
    lbl.vertAlign = "center"
    lbl.color = "0x000000FF"
    ' Built-in fonts are chosen by name; setting the string gives this label
    ' its own Font node, whose size can then be changed
    lbl.font = "font:SmallestBoldSystemFont"
    if lbl.font <> invalid then lbl.font.size = size
    return lbl
end function

' Each 31x26 score box: ball marks along the top, running total below.
' Normal frames: ball 1 left of the small square, ball 2 inside it.
' Tenth frame (ScoreBoxLast): three marks.
sub buildScoreText()
    m.markLabels = []
    m.totalLabels = []
    for i = 0 to 9
        spot = m.L["Score0" + i.toStr()]
        left = spot.x - 15.5
        top = spot.y - 13
        marks = []
        if i < 9
            marks.push(makeLabel(m.scoreText, left + 8, top, 11, 11, 14))
            marks.push(makeLabel(m.scoreText, left + 19, top, 11, 11, 14))
        else
            marks.push(makeLabel(m.scoreText, left, top, 8, 11, 14))
            marks.push(makeLabel(m.scoreText, left + 8, top, 11, 11, 14))
            marks.push(makeLabel(m.scoreText, left + 19, top, 11, 11, 14))
        end if
        m.markLabels.push(marks)
        m.totalLabels.push(makeLabel(m.scoreText, left, top + 12, 31, 14, 16))
    end for
end sub

' One preloaded SoundEffect per original sound we use
sub buildSounds()
    m.sfx = {}
    for each name in ["BowlDrop", "pins", "GutterBall", "rackpins", "RackPins2", "gameovr", "ElfScream", "ElvesLaugh", "HeySanta", "SlapAss", "whosyrdaddy", "ElliotFarted", "fart", "elfbaby", "fewer", "HeadPop", "bounce", "HoHoHo", "taunt1b", "gutterball2b", "taunt2b", "taunt3b", "frogcroak", "froguh", "birddie", "Hit"]
        info = soundInfo(name)
        if info <> invalid
            s = m.top.createChild("SoundEffect")
            if s <> invalid
                s.uri = info.file
                m.sfx[name] = s
            end if
        end if
    end for
end sub

function soundInfo(name as string) as dynamic
    return m.soundIndex[LCase(name)]
end function

sub playSound(name as string)
    if m.soundLog <> invalid then m.soundLog.push(name)   ' tests
    s = m.sfx[name]
    if s <> invalid then s.control = "play"
end sub

sub showError(text as string)
    lbl = m.top.createChild("Label")
    lbl.translation = [40, 340]
    lbl.width = 1200
    lbl.horizAlign = "center"
    lbl.color = "0xFFFFFFFF"
    lbl.text = text
end sub

' ---------------------------------------------------------------------------
' Game flow, following the original. One timer ticks ~30x a second;
' positions come from the real elapsed time, so a slow tick never changes
' the result.
'
'   aim         light sweeps across the arrows; OK locks it
'   throw       Santa walks up; 60 px up he lets go (Santa.brs)
'   roll        ball rolls (both views) step by step; elves fall as it passes
'   settle      500 ms (plus any elf taunt), then Santa reacts
'   react       Santa hops (all down) and walks back; 1 s, then
'   rodsDown    rods come down onto the elves still standing
'   rodsHold    ...grab them
'   rodsUp      ...and lift them out of the way
'   rakeDown    rake comes down to the front (only if any elf fell)
'   rakeHold
'   rakeUp      rake goes back, clearing the fallen elves
'   afterSweep  game over? / new rack?
'   preSetDown
'   setDown     rods lower the elves back into place
'   over        game finished; OK starts a new game
' ---------------------------------------------------------------------------
sub newGame(numPlayers as integer)
    m.game = Bowling_NewGame(numPlayers)
    m.standing = []
    for i = 0 to 9
        m.standing.push(true)
    end for
    hideBalls()
    m.rake.translation = [m.rake.translation[0], m.rakeUpY]
    m.leftRake.translation = [m.leftRake.translation[0], m.leftRakeY]
    ' a fresh shuffle of the 10 per-frame gag scenarios
    m.scenarios = Gag_ShuffleScenarios()
    resetGags()
    critterGameStart()
    resetElfStates()
    for i = 0 to 9
        elfReset(i, true)
        for each e in [m.leftElves[i], m.rightElves[i]]
            moveSprite(e.rod, e.x, e.rodUpY)
            e.rod.visible = false
            e.rodHead.visible = false
        end for
    end for
    m.rodsRising = false
    m.rodScript = invalid
    m.headPop = invalid
    santaNextBall()
    refreshPins()
    refreshScoreboard(m.game.current, m.game.frame)
    setupRack()
    startAim()
end sub

' The elves just got set up for a ball: hand out this frame's roles and
' activities (the original's 0x41490c), and on a frame's first ball start
' what they do while you aim
sub setupRack()
    m.tauntedThisBall = false   ' one taunt per ball
    m.firstBall = (m.game.ball = 0)
    scenario = m.scenarios[m.game.frame]
    ' testing: launch with ?gag=N to get scenario N every frame
    if m.top.forceGag >= 0 and m.top.forceGag <= 9 then scenario = m.top.forceGag
    m.roles = Gag_Roles(scenario, Rnd(2) - 1, Rnd(2) - 1, Rnd(3) - 1)
    ' the frog or bunny scene (0x41490c -> 0x4163d4), first ball only
    if m.firstBall and m.roles.critter >= 0 then critterStart(m.roles.critter)
    for i = 0 to 9
        st = m.elfState[i]
        st.activity = Gag_Activity(m.roles, i, Rnd(100) - 1)
        if m.standing[i]
            if m.firstBall and st.activity = 1 then elfStartSmoking(i)
            if m.firstBall then gagStart(i)
            elfStartFidget(i)
        end if
    end for
    if m.firstBall then m.dodgeElf = m.roles.dodge else m.dodgeElf = -2
end sub

sub enterState(name as string)
    m.state = name
    m.stateStart = m.clock.TotalMilliseconds() / 1000.0
end sub

function stateTime() as float
    return m.clock.TotalMilliseconds() / 1000.0 - m.stateStart
end function

' Whole engine ticks elapsed in the current state
function ticks(t as float) as integer
    return Int(t / m.T.step)
end function

sub startAim()
    m.aimState = 0   ' sweep starts at the left arrow
    m.aimShown = ""
    enterState("aim")
end sub

' Ping-pong over the sweep stops, starting at the left arrow going right
' (as the original does). Returns { state, rising }.
function aimStateAt(t as float) as object
    n = Aim_StateCount(m.lane)
    period = 2 * (n - 1)
    p = ticks(t) mod period
    rising = true
    if p > n - 1
        p = period - p
        rising = false
    end if
    return { state: p, rising: rising }
end function

sub showAim(state as integer)
    key = state.toStr()
    if key = m.aimShown then return
    m.aimShown = key
    lit = Aim_Lit(m.lane, state)
    for i = 0 to m.arrows.count() - 1
        setSprite(m.arrows[i], "MarkerOff")
    end for
    ' on an arrow: it lights yellow; between two: both half-lit
    stem = "MarkerOn"
    if state mod 2 = 1 then stem = "MarkerHalf"
    for each i in lit
        setSprite(m.arrows[i], stem)
    end for
end sub

' `forceState` (tests only) throws from a given sweep stop
sub throwBall(forceState = -1 as integer)
    ' stop where the sweep really is, which may be between two arrows
    m.aimState = aimStateAt(stateTime()).state
    if forceState >= 0 then m.aimState = forceState
    showAim(m.aimState)
    ' The original decides which elves fall as soon as the ball is thrown
    m.variant = Rnd(3) - 1
    m.falls = Knock_Resolve(m.aimState, m.standing, m.variant)
    m.scaredDone = false
    m.gutterSeen = false
    m.unscared = false
    m.roll = Ball_Simulate(m.aimState)
    m.rollShown = -1
    m.fallen = 0
    for each f in m.falls
        if f then m.fallen = m.fallen + 1
    end for
    m.bowler = m.game.current
    m.bowlFrame = m.game.frame
    m.rodsRising = false
    m.aiming = false
    santaThrow()
    enterState("throw")
end sub

sub onTick()
    elvesTick()
    crittersTick()
    santaTick()
    tauntTick()
    t = stateTime()
    if m.rodsRising then updateRisingRods()
    if m.state = "aim"
        showAim(aimStateAt(t).state)
    else if m.state = "throw"
        ' the ball leaves when Santa is 60 px up (0x417770)
        if santaRisen() >= SantaMoves().throwAt
            santaFrame("Santa2")
            playSound("BowlDrop")
            enterState("roll")
            m.rollStart = m.clock.TotalMilliseconds() / 1000.0
        end if
    else if m.state = "roll"
        n = Int(t / m.T.ballStep)
        while m.rollShown < n and m.rollShown < m.roll.count() - 1 and m.state = "roll"
            m.rollShown = m.rollShown + 1
            showRollStep(m.roll[m.rollShown])
        end while
        if m.state = "roll" and n >= m.roll.count() then endRoll()
    else if m.state = "deer"
        ' the ball hit the deer (Critters.brs); 0x416f10 scores the ball
        if m.deerScored
            scoreRoll()
            critterRollEnd()
            m.tauntDelay = 0
            enterState("deerSettle")
        end if
    else if m.state = "deerSettle"
        if t >= 0.5
            deerLook(true)
            santaReact(fallenTotal() = 10)
            enterState("react")
        end if
    else if m.state = "settle"
        ' 200ms after the roll, standing elves stop being scared
        if t >= 0.2 and not m.unscared then elvesUnscare()
        if t >= m.T.settle + m.tauntDelay
            deerLook(true)
            santaReact(fallenTotal() = 10)
            enterState("react")
        end if
    else if m.state = "react"
        if t >= m.T.react then startLift()
    else if m.state = "rodsDown"
        moved = moveRods(t, m.liftSet, true)
        if moved
            deerLook(false)   ' 0x41553c
            enterState("rodsHold")
        end if
    else if m.state = "rodsHold"
        if t >= m.T.liftPause
            playSound("rackpins")
            enterState("rodsUp")
        end if
    else if m.state = "rodsUp"
        if liftElves(t, m.liftSet, true)
            deerLook(true)    ' 0x415328
            startSweep()
        end if
    else if m.state = "rakeDown"
        if moveRake(t, true) then enterState("rakeHold")
    else if m.state = "rakeHold"
        if t >= m.T.sweepPause then enterState("rakeUp")
    else if m.state = "rakeUp"
        if moveRake(t, false) then enterState("afterSweep")
    else if m.state = "afterSweep"
        if t >= m.T.afterSweep then afterSweep()
    else if m.state = "preSetDown"
        if t >= m.T.beforeSetDown then startSetDown()
    else if m.state = "setDown"
        if liftElves(t, m.setSet, false) then finishSetDown()
    end if
end sub

' ---------------------------------------------------------------------------
' The roll
' ---------------------------------------------------------------------------
sub hideBalls()
    m.ballL.group.visible = false
    m.ballR.group.visible = false
end sub

sub showRollStep(st as object)
    if st.newGutter then playSound("BowlDrop")
    if st.gutter <> 0 then m.gutterSeen = true
    if st.y <= 330 then ballApproaching()
    if critterBallStep(st)
        enterState("deer")
        return
    end if
    showBall(m.ballL, st.size, st.x, st.y)
    layer = 4
    if st.rightOn
        showBall(m.ballR, st.rsize, st.rx, st.ry)
        ' close-up: the ball goes behind each elf row once it's past its feet
        place = ElfPlacement().right
        for r = 0 to 3
            if place.backFeetY + r * place.rowStep >= st.ry
                layer = r
                exit for
            end if
        end for
    end if
    setBallLayer(layer)
end sub

' Ball drawn behind elf rows layer..3 (layer 4: in front of all). The
' original keeps five ball sprites per view: in the close-up they sit between
' the elf rows; in the left view four sit behind all the elves and the fifth
' in front of everything but Santa.
sub setBallLayer(layer as integer)
    if layer = m.ballL.layer then return
    m.ballL.layer = layer
    m.ballR.layer = layer
    rowStart = [0, 4, 7, 9, 10]
    if layer = 4
        ballBehindSanta()
    else
        placeBall(m.leftView, m.ballL.group, m.leftElfBase - 1)
    end if
    placeBall(m.rightView, m.ballR.group, m.rightElfBase + rowStart[layer])
    ' elves the ball has now reached go down
    rowOf = PinRowOf()
    for i = 0 to 9
        if m.falls[i] and rowOf[i] >= layer and m.standing[i] then knockDown(i)
    end for
end sub

' Front layer (left view): above the elves and scenery, just behind Santa
sub ballBehindSanta()
    v = m.leftView
    ball = m.ballL.group
    for i = 0 to v.getChildCount() - 1
        if v.getChild(i).isSameNode(ball)
            v.removeChildIndex(i)
            exit for
        end if
    end for
    first = v.getChildCount()
    for i = 0 to v.getChildCount() - 1
        c = v.getChild(i)
        for each name in m.santaPosters
            p = m.santaPosters[name]
            if p <> invalid and c.isSameNode(p) and i < first then first = i
        end for
    end for
    v.insertChild(ball, first)
end sub

' Move the ball to position `want` among the view's other children
sub placeBall(view as object, ball as object, want as integer)
    current = -1
    for i = 0 to view.getChildCount() - 1
        if view.getChild(i).isSameNode(ball)
            current = i
            exit for
        end if
    end for
    if current <> -1 and current <> want
        view.removeChildIndex(current)
        view.insertChild(ball, want)
    end if
end sub

' The ball is close (left view y <= 330), from the original's 0x413834 and
' 0x4145a4: on a frame's first ball the dodger may side-step it (50%, if it
' was going to fall), and every elf not otherwise busy gets scared
sub ballApproaching()
    d = m.dodgeElf
    if d >= 0
        m.dodgeElf = -2
        if m.falls[d] and m.standing[d] and Rnd(2) = 1
            m.falls[d] = false
            m.fallen = m.fallen - 1
            elfStartDodge(d)
        end if
    end if
    if m.scaredDone then return
    m.scaredDone = true
    anyScared = false
    for i = 0 to 9
        st = m.elfState[i]
        if m.standing[i] and st.dodge = invalid and Gag_GetsScared(st.activity, m.firstBall, m.gutterSeen)
            elfStartScared(i)
            anyScared = true
        end if
    end for
    if anyScared then playSound("ElfScream")
end sub

' Elf i is hit: it flies up (straight, or sideways for some, sometimes a
' moment later) and lands knocked out
sub knockDown(i as integer)
    if not m.standing[i] then return
    m.standing[i] = false
    setSprite(m.elfMarkers[i], "ElfMarker")
    f = Fall_For(m.aimState, m.variant, i)
    elfStartFall(i, f.vx, f.delayMs)
end sub

sub endRoll()
    hideBalls()
    if m.fallen > 0 then playSound("pins") else playSound("GutterBall")
    scoreRoll()
    ' Kalvin hops off, or the bird comes for a squashed frog (0x4160f4)
    critterRollEnd()
    ' an elf may taunt after the second ball (0x4124f8)
    m.tauntDelay = tauntAfterRoll() / 1000.0
    enterState("settle")
end sub

' The ball's pins go on the scoreboard (0x412c60)
sub scoreRoll()
    for i = 0 to 9
        if m.falls[i] then knockDown(i)
    end for
    result = Bowling_Roll(m.game, m.fallen)
    ' all ten in one ball can only happen from a full rack: a strike
    result.strike = (m.fallen = 10)
    m.lastResult = result
    if result.gameOver
        refreshScoreboard(m.bowler, -1)
    else
        refreshScoreboard(m.bowler, m.bowlFrame)
    end if
    refreshBallMarkers()
end sub

' Standing elves stop being scared (0x414570 / 0x414510)
sub elvesUnscare()
    m.unscared = true
    for i = 0 to 9
        if m.standing[i] then elfStopScared(i)
    end for
end sub

' Elves down right now (the original's 0x412c30 counts those standing)
function fallenTotal() as integer
    n = 0
    for i = 0 to 9
        if not m.standing[i] then n = n + 1
    end for
    return n
end function

' ---------------------------------------------------------------------------
' Pinsetter and sweeper
' ---------------------------------------------------------------------------

' Lift the elves still standing, if any; otherwise straight to the sweep
sub startLift()
    m.liftSet = []
    for i = 0 to 9
        if m.standing[i] then m.liftSet.push(i)
    end for
    if m.liftSet.count() = 0
        startSweep()
        return
    end if
    ' a head still going up on its rod is gone by now
    if m.rodScript <> invalid
        for each e in [m.leftElves[m.rodScript.elf], m.rightElves[m.rodScript.elf]]
            e.rodHead.visible = false
        end for
        m.rodScript = invalid
        m.headPop = invalid
    end if
    for each i in m.liftSet
        elfReset(i, true)
        for each e in [m.leftElves[i], m.rightElves[i]]
            moveSprite(e.rod, e.x, e.rodUpY)
            e.rod.visible = true
        end for
    end for
    playSound("rackpins")
    enterState("rodsDown")
end sub

' Rods for elves `set` move down (or back up); true when done
function moveRods(t as float, set as object, down as boolean) as boolean
    mach = m.mach
    off = ticks(t) * mach.rodStep
    if off > mach.rodTravel then off = mach.rodTravel
    f = off / mach.rodTravel
    if not down then f = 1 - f
    for each i in set
        for each e in [m.leftElves[i], m.rightElves[i]]
            moveSprite(e.rod, e.x, e.rodUpY + (e.rodDownY - e.rodUpY) * f)
            e.rodHead.translation = e.rod.translation
        end for
    end for
    return off >= mach.rodTravel
end function

' Elves `set` (with their rods) rise out of view (up) or come back down;
' true when done
function liftElves(t as float, set as object, up as boolean) as boolean
    mach = m.mach
    off = ticks(t) * mach.rodStep
    if off > mach.rodTravel then off = mach.rodTravel
    f = off / mach.rodTravel
    if not up then f = 1 - f
    for each i in set
        for each e in [m.leftElves[i], m.rightElves[i]]
            e.g.translation = [0, -e.lift * f]
        end for
    end for
    return off >= mach.rodTravel
end function

' The rake only runs if any elf fell
sub startSweep()
    if m.fallen > 0
        enterState("rakeDown")
    else
        enterState("afterSweep")
    end if
end sub

' Rake down to the front (or back up); the left view's quarter-size rake
' moves a quarter as far. True when done.
function moveRake(t as float, down as boolean) as boolean
    mach = m.mach
    travel = mach.rakeLowest - m.L.Rake.y
    off = ticks(t) * mach.rakeStep
    done = off >= travel
    if done then off = travel
    if not down then off = travel - off
    m.rake.translation = [m.rake.translation[0], m.rakeUpY + off]
    m.leftRake.translation = [m.leftRake.translation[0], m.leftRakeY + off / 4]
    if not down
        elvesRakeWipe(m.rake.translation[1] + m.rake.height, m.leftRake.translation[1] + m.leftRake.height)
    end if
    return done
end function

sub afterSweep()
    r = m.lastResult
    if r.gameOver
        playSound("gameovr")
        enterState("over")
        return
    end if
    if r.resetPins
        for i = 0 to 9
            m.standing[i] = true
            m.headless[i] = false
        end for
    end if
    ' the next ball (0x418008): the deer may come out, Santa back home and
    ' walking up (0x4178c4)
    critterSetDown()
    santaNextBall()
    enterState("preSetDown")
end sub

' Rods bring the elves down into place: the survivors, or a fresh rack
sub startSetDown()
    m.setSet = []
    for i = 0 to 9
        elfReset(i, m.standing[i])
        for each e in [m.leftElves[i], m.rightElves[i]]
            if m.standing[i]
                e.g.translation = [0, -e.lift]
                moveSprite(e.rod, e.x, e.rodDownY)
                e.rod.visible = true
            end if
        end for
        if m.standing[i] then m.setSet.push(i)
    end for
    playSound("RackPins2")
    enterState("setDown")
end sub

' Elves are down: rods let go and go back up while the next aim starts
sub finishSetDown()
    refreshPins()
    refreshScoreboard(m.game.current, m.game.frame)
    setupRack()
    ' rods let go; the special elf's may keep its head (ElfGags.brs)
    m.riseSet = []
    for each i in m.setSet
        if not gagRodsLetGo(i) then m.riseSet.push(i)
    end for
    m.rodsRising = true
    m.rodsRiseStart = m.clock.TotalMilliseconds() / 1000.0
    startAim()
end sub

sub updateRisingRods()
    t = m.clock.TotalMilliseconds() / 1000.0 - m.rodsRiseStart
    if moveRods(t, m.riseSet, false)
        m.rodsRising = false
        for each i in m.riseSet
            for each e in [m.leftElves[i], m.rightElves[i]]
                e.rod.visible = false
                e.rodHead.visible = false
            end for
        end for
        ' rods are up: the next ball's aim taunt clock starts (0x415780 -> 0x412768)
        tauntBallStart()
    end if
end sub

' ---------------------------------------------------------------------------
' State -> screen
' ---------------------------------------------------------------------------
sub refreshPins()
    for i = 0 to 9
        up = m.standing[i]
        m.leftElves[i].g.visible = up
        m.rightElves[i].g.visible = up
        if up then setSprite(m.elfMarkers[i], "ElfMarkerOn") else setSprite(m.elfMarkers[i], "ElfMarker")
    end for
    refreshBallMarkers()
end sub

sub refreshBallMarkers()
    left = 2 - m.game.ball
    if m.game.frame = 9 then left = 3 - m.game.ball
    for b = 0 to 1
        if b < left then setSprite(m.ballMarkers[b], "BallOn") else setSprite(m.ballMarkers[b], "BallOff")
    end for
end sub

' Show one player's card (multiplayer: always the player bowling now, or who
' just bowled), with `activeFrame` highlighted (-1 for none)
sub refreshScoreboard(player as integer, activeFrame as integer)
    g = m.game
    frames = Bowling_FrameScores(g.players[player].rolls)
    for i = 0 to 9
        fr = frames[i]
        labels = m.markLabels[i]
        for k = 0 to labels.count() - 1
            if k < fr.marks.count()
                text = fr.marks[k]
            else
                text = ""
            end if
            ' a strike in frames 1-9 goes in the small square
            if i < 9 and fr.marks.count() = 1 and fr.marks[0] = "X"
                if k = 1 then text = "X" else text = ""
            end if
            labels[k].text = text
        end for
        if fr.total <> invalid then m.totalLabels[i].text = fr.total.toStr() else m.totalLabels[i].text = ""

        current = (i = activeFrame)
        if i = 9
            if current then stem = "ScoreBoxLast2" else stem = "ScoreBoxLast"
        else
            if current then stem = "ScoreBox2" else stem = "ScoreBox"
        end if
        setSprite(m.scoreBoxes[i], stem)
    end for
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "OK"
        if m.state = "aim"
            throwBall()
        else if m.state = "over"
            newGame(1)
        end if
        return true
    else if key = "options"
        newGame(1)
        return true
    end if
    return false
end function
