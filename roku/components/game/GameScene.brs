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
' layout data); these were measured from a screenshot of the original. The
' left view's rows come from the lane geometry in Throw.brs so the ball and
' the elves always agree.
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

' Santa's spots. While aiming, only his hat and head peek up at the bottom of
' the lane, below the arrows (measured from the original). He rises to throw
' and sinks back while the rake works.
function SantaStand() as object
    return { x: 100, y: 416, aimY: 540 }
end function

' Pins, back row to front: horizontal slot in half-spacings from centre
function PinRows() as object
    return [[-3, -1, 1, 3], [-2, 0, 2], [-1, 1], [0]]
end function

' Timings (seconds)
function Timing() as object
    return {
        aimStep: 0.07        ' sweep moves one stop (arrow or gap) this often
        rise: 0.3            ' OK pressed -> Santa rises into view
        windup: 0.45         ' OK pressed -> ball leaves Santa's hand
        throwPose: 0.95      ' OK pressed -> Santa drops the follow-through pose
        zSpeed: 1.9          ' ball speed down the lane, depth units / s
        settle: 0.7          ' after the last elf falls
        joy: 1.4             ' Santa celebrates a strike
        rakeDown: 0.45
        rakeHold: 0.2
        rakeUp: 0.45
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
    m.L = layout.game
    m.lane = Lane()
    m.T = Timing()
    m.pins = Throw_Pins(m.lane)
    ' Close-up camera: ball's ground point passes each elf row at its feet
    place = ElfPlacement().right
    m.closeUp = CloseUp_Fit(m.pins[9].z, m.pins[0].z, place.backFeetY + 3 * place.rowStep, place.backFeetY, Lane_ZAtY(m.lane, m.lane.closeUpEnterY), 540)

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

sub setSantaY(cy as float)
    moveSprite(m.santa, SantaStand().x, cy)
end sub

' A ball: one Group holding a Poster for every pre-drawn size, all loaded up
' front. Switching size just swaps which Poster is visible; changing a
' Poster's image instead makes it blink while the new image loads.
' The Group sits on the ball's ground contact point.
function makeBall(view as object) as object
    g = view.createChild("Group")
    g.visible = false
    posters = {}
    for each size in Ball_Sizes()
        info = m.assets.images[size[1]]
        if info <> invalid
            p = g.createChild("Poster")
            p.width = info.w
            p.height = info.h
            p.translation = [-info.w / 2, -info.h]
            p.uri = info.file
            p.visible = false
            posters[size[1]] = p
        end if
    end for
    return { group: g, posters: posters, shown: "" }
end function

sub showBall(ball as object, stem as string, x as float, groundY as float)
    if ball.shown <> stem
        if ball.shown <> "" then ball.posters[ball.shown].visible = false
        p = ball.posters[stem]
        if p <> invalid then p.visible = true
        ball.shown = stem
    end if
    ball.group.translation = [x, groundY]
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
function addLaid(parent as object, name as string, stem as string) as object
    spot = m.L[name]
    if spot = invalid
        print "GameScene: no layout for "; name
        return invalid
    end if
    return addSprite(parent, stem, spot.x, spot.y)
end function

' Elf built from the original's three layers: body, head, arms
function addElf(parent as object, x as float, feetY as float, scale as float) as object
    place = ElfPlacement()
    g = parent.createChild("Group")
    cy = feetY - place.feetOffset * scale
    addSprite(g, "Elf_Body0", x, cy, scale)
    addSprite(g, "Elf0", x, cy, scale)
    addSprite(g, "Elf_ArmsNothing", x, cy, scale)
    return g
end function

' 10 elves in bowling-pin formation; returns them in pin order (see PinRows)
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
    ' Draw order follows the original's layout order: lane, aim arrows,
    ' little rake, then the top scenery (which hides the parked rake), then
    ' the elves, the ball and Santa
    v = m.leftView
    addLaid(v, "LeftSceneL", "LeftSceneBottom")
    addLaid(v, "LeftSceneR", "LeftSceneBottomRX")

    ' Aim arrows; the extra centre arrow (xMarker) sits just above the middle
    ' one and never lights
    m.arrows = []
    for i = 0 to m.lane.arrowCount - 1
        m.arrows.push(addSprite(v, "MarkerOff", Aim_ArrowX(m.lane, i), m.lane.arrowY))
    end for
    m.aimMarker = addLaid(v, "xMarker", "MarkerOff")

    ' The little rake's layout spot is its lowered position (its grate would
    ' show in the tunnel); it's parked higher, hidden behind the top scenery,
    ' and drops to that spot during the reset
    m.leftRake = addLaid(v, "LeftRake", "OneRacker")
    m.leftRakeDrop = 60
    m.leftRakeY = m.leftRake.translation[1] - m.leftRakeDrop
    m.leftRake.translation = [m.leftRake.translation[0], m.leftRakeY]
    addLaid(v, "LeftSceneTopL", "LeftSceneTop")
    addLaid(v, "LeftSceneTopR", "LeftSceneTopRX")

    m.leftElfBase = v.getChildCount()
    m.leftElves = addElfFormation(v, ElfPlacement().left)

    m.ballL = makeBall(v)
    stand = SantaStand()
    m.santaUpY = stand.y
    m.santaDownY = stand.aimY
    m.santa = addSprite(v, "Santa1", stand.x, m.santaDownY)
end sub

sub buildRightView()
    ' Original order: lane, the big rake, then the back wall, which hides the
    ' parked rake (the rake hangs at y=-170 and its crossbar would otherwise
    ' show at the top), then the elves and the ball
    v = m.rightView
    addLaid(v, "RightSceneL", "RightSceneBottom")
    addLaid(v, "RightSceneR", "RightSceneBottomRX")
    m.rake = addLaid(v, "Rake", "Rake")
    m.rakeUpY = m.rake.translation[1]
    addLaid(v, "BackWallL", "RightSceneTop")
    addLaid(v, "BackWallR", "RightSceneTopRX")
    m.rightElfBase = v.getChildCount()
    m.rightElves = addElfFormation(v, ElfPlacement().right)
    m.ballR = makeBall(v)
end sub

sub buildOverlay()
    o = m.overlay
    addLaid(o, "BlackLine", "BlackLine")

    ' Pin map: one dot per elf, in the same order as PinRows()
    addLaid(o, "PinsBoard", "PinsBoard")
    m.elfMarkers = []
    rowStart = [0, 4, 7, 9]
    rows = PinRows()
    for r = 0 to rows.count() - 1
        n = rows[r].count()
        for s = 0 to n - 1
            ' ElfMarker00 is the right-most dot of the back row
            idx = rowStart[r] + (n - 1 - s)
            m.elfMarkers.push(addLaid(o, "ElfMarker0" + idx.toStr(), "ElfMarkerOn"))
        end for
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
    for each name in ["BowlDrop", "pins", "gutterball2b", "rackpins"]
        info = m.assets.sounds[name]
        if info <> invalid
            s = m.top.createChild("SoundEffect")
            if s <> invalid
                s.uri = info.file
                m.sfx[name] = s
            end if
        end if
    end for
end sub

sub playSound(name as string)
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
' Game flow. One timer ticks ~30x a second; positions are computed from the
' real elapsed time, so a slow tick never changes the result.
'
'   aim     light sweeps across the arrows; OK locks it
'   throw   Santa winds up and lets go
'   roll    ball travels down the lane; elves fall as it reaches them
'   settle  short pause, then the ball is scored
'   joy     (strike) Santa celebrates
'   rake    rake drops, clears the lane (and resets the elves), lifts
'   over    game finished; OK starts a new game
' ---------------------------------------------------------------------------
sub newGame(numPlayers as integer)
    m.game = Bowling_NewGame(numPlayers)
    m.standing = []
    for i = 0 to 9
        m.standing.push(true)
    end for
    m.ballL.group.visible = false
    m.ballR.group.visible = false
    m.rake.translation = [m.rake.translation[0], m.rakeUpY]
    m.leftRake.translation = [m.leftRake.translation[0], m.leftRakeY]
    setSprite(m.santa, "Santa1")
    setSantaY(m.santaDownY)
    refreshPins()
    refreshScoreboard(m.game.current, m.game.frame)
    startAim()
end sub

sub enterState(name as string)
    m.state = name
    m.stateStart = m.clock.TotalMilliseconds() / 1000.0
end sub

function stateTime() as float
    return m.clock.TotalMilliseconds() / 1000.0 - m.stateStart
end function

sub startAim()
    m.aimState = (Aim_StateCount(m.lane) - 1) \ 2   ' sweep starts in the middle
    m.aimShown = ""
    enterState("aim")
end sub

' Ping-pong over the sweep stops, starting from the middle going right.
' Returns { state, rising }: the stop (arrow or gap) and the sweep direction.
function aimStateAt(t as float) as object
    n = Aim_StateCount(m.lane)
    period = 2 * (n - 1)
    p = (Int(t / m.T.aimStep) + (n - 1) \ 2) mod period
    rising = true
    if p > n - 1
        p = period - p
        rising = false
    end if
    return { state: p, rising: rising }
end function

' While sweeping, only whole arrows light: in a gap, the arrow it just passed
' stays lit. The two half-lit arrows only appear if it's stopped in a gap.
sub showSweep(a as object)
    state = a.state
    if state mod 2 = 1
        if a.rising then state = state - 1 else state = state + 1
    end if
    showAim(state)
end sub

sub showAim(state as integer)
    key = state.toStr()
    if key = m.aimShown then return
    m.aimShown = key
    lit = Aim_Lit(m.lane, state)
    for i = 0 to m.arrows.count() - 1
        setSprite(m.arrows[i], "MarkerOff")
    end for
    ' on an arrow: it lights yellow; between two: both light (half-lit art)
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
    wobble = (Rnd(0) * 2 - 1) * m.lane.jitter
    m.plan = Throw_Plan(m.lane, m.aimState, wobble)
    m.falls = Throw_Resolve(m.lane, m.plan, m.standing)
    for each f in m.falls
        f.time = (f.z - 1) / m.T.zSpeed + f.delay
        f.done = false
    end for
    m.firstHit = true
    m.gutterPlayed = false
    m.bowler = m.game.current
    m.bowlFrame = m.game.frame
    setSprite(m.santa, "Santa1")
    enterState("throw")
end sub

sub onTick()
    t = stateTime()
    if m.state = "aim"
        showSweep(aimStateAt(t))
    else if m.state = "throw"
        f = t / m.T.rise
        if f > 1 then f = 1
        setSantaY(m.santaDownY + (m.santaUpY - m.santaDownY) * f)
        if t >= m.T.rise then setSprite(m.santa, "Santa2")
        if t >= m.T.windup
            playSound("BowlDrop")
            enterState("roll")
            updateBall(1.0)
        end if
    else if m.state = "roll"
        if t >= m.T.throwPose - m.T.windup then setSprite(m.santa, "Santa1")
        z = 1 + t * m.T.zSpeed
        updateBall(z)
        allDone = true
        for each f in m.falls
            if not f.done
                if t >= f.time
                    knockDown(f.pin)
                    f.done = true
                else
                    allDone = false
                end if
            end if
        end for
        if z >= m.lane.endZ and allDone
            m.ballL.group.visible = false
            m.ballR.group.visible = false
            enterState("settle")
        end if
    else if m.state = "settle"
        if t >= m.T.settle then scoreBall()
    else if m.state = "joy"
        if t >= m.T.joy
            setSprite(m.santa, "Santa1")
            startRake()
        end if
    else if m.state = "rake"
        updateRake(t)
    end if
end sub

' Position both balls for depth z
sub updateBall(z as float)
    L = m.lane
    if z >= L.endZ
        m.ballL.group.visible = false
        m.ballR.group.visible = false
        return
    end if
    x = Throw_X(L, m.plan, z)
    if not m.gutterPlayed and Throw_InGutter(m.plan, z)
        m.gutterPlayed = true
        playSound("gutterball2b")
    end if

    ' Left view: long shot down the lane
    s = Lane_Screen(L, x, z)
    showBall(m.ballL, Ball_Sprite(L.ballSize * s.halfW), s.x, s.y)
    placeAmongElves(m.leftView, m.ballL.group, m.leftElfBase, z, 1)   ' Santa stays on top

    ' Right view: the close-up only shows the end of the lane, so the ball
    ' rolls in from the bottom just as the left view's ball nears the elves
    cam = m.closeUp
    if z >= cam.enterZ
        place = ElfPlacement().right
        pxPerLane = (place.spacing / 2) / L.pinStep
        size = CloseUp_BallSize(cam, z, 56)
        showBall(m.ballR, Ball_Sprite(size), place.cx + x * pxPerLane, CloseUp_Y(cam, z))
        placeAmongElves(m.rightView, m.ballR.group, m.rightElfBase, z, 0)
    else
        m.ballR.group.visible = false
    end if
end sub

' Keep the ball drawn behind elves nearer the viewer and in front of the
' rest. Before it reaches the elves it goes above everything except the last
' `keepOnTop` sprites (Santa, in the left view).
sub placeAmongElves(view as object, ball as object, elfBase as integer, z as float, keepOnTop as integer)
    farther = 0
    for each p in m.pins
        if p.z > z then farther = farther + 1
    end for
    ' index among the other children (the ball itself not counted)
    if farther = 10
        want = view.getChildCount() - 1 - keepOnTop
    else
        ' pins are stored back (farthest) to front: the first `farther` elves
        ' are behind the ball
        want = elfBase + farther
    end if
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

sub knockDown(pin as integer)
    if not m.standing[pin] then return
    m.standing[pin] = false
    if m.firstHit
        m.firstHit = false
        playSound("pins")
    end if
    refreshPins()
end sub

sub scoreBall()
    knocked = 0
    for each f in m.falls
        knocked = knocked + 1
    end for
    result = Bowling_Roll(m.game, knocked)
    m.lastResult = result
    if result.gameOver
        refreshScoreboard(m.bowler, -1)
    else
        refreshScoreboard(m.bowler, m.bowlFrame)
    end if
    ' all ten in one ball can only happen from a full rack: a strike
    if knocked = 10
        setSprite(m.santa, "SantaJoy")
        enterState("joy")
    else
        startRake()
    end if
end sub

sub startRake()
    playSound("rackpins")
    m.rakeReset = false
    enterState("rake")
end sub

' Rake drops over the elves, clears the lane (or sets a fresh rack), lifts
sub updateRake(t as float)
    ' (BrightScript names are case-insensitive: don't call this `T`)
    tm = m.T
    downY = 10        ' crossbar sweeps across the front of the formation
    total = tm.rakeDown + tm.rakeHold + tm.rakeUp
    if t < tm.rakeDown
        f = t / tm.rakeDown
    else if t < tm.rakeDown + tm.rakeHold
        f = 1.0
        if not m.rakeReset then rakeClears()
    else if t < total
        if not m.rakeReset then rakeClears()
        f = 1.0 - (t - tm.rakeDown - tm.rakeHold) / tm.rakeUp
    else
        f = 0.0
    end if
    m.rake.translation = [m.rake.translation[0], m.rakeUpY + (downY - m.rakeUpY) * f]
    m.leftRake.translation = [m.leftRake.translation[0], m.leftRakeY + m.leftRakeDrop * f]
    ' Santa sinks out of sight while the rake works
    sink = t / total
    if sink > 1 then sink = 1
    setSantaY(m.santaUpY + (m.santaDownY - m.santaUpY) * sink)
    if t >= total
        if not m.rakeReset then rakeClears()
        m.rake.translation = [m.rake.translation[0], m.rakeUpY]
        if m.lastResult.gameOver
            enterState("over")
        else
            refreshScoreboard(m.game.current, m.game.frame)
            startAim()
        end if
    end if
end sub

sub rakeClears()
    m.rakeReset = true
    if m.lastResult.resetPins and not m.lastResult.gameOver
        for i = 0 to 9
            m.standing[i] = true
        end for
    end if
    refreshPins()
end sub

' ---------------------------------------------------------------------------
' State -> screen
' ---------------------------------------------------------------------------
sub refreshPins()
    for i = 0 to 9
        up = m.standing[i]
        m.leftElves[i].visible = up
        m.rightElves[i].visible = up
        if up then setSprite(m.elfMarkers[i], "ElfMarkerOn") else setSprite(m.elfMarkers[i], "ElfMarker")
    end for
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
