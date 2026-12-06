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
' layout data), so they're derived from the pin-map triangle and the elf
' sprites' measured bounds. Tweak here.
' ---------------------------------------------------------------------------
function ElfPlacement() as object
    return {
        ' Elf frames are 140x260; the elf's feet sit 43px below the frame centre
        feetOffset: 43
        ' Far end of the lane in the left view, at the quarter size the
        ' original pre-builds ("#4" frames)
        left: { cx: 160, backFeetY: 230, spacing: 19, rowStep: 4, scale: 0.25 }
        ' Close-up in the right view, full size
        right: { cx: 480, backFeetY: 250, spacing: 74, rowStep: 40, scale: 1.0 }
    }
end function

' Santa's standing spot while bowling (layout.json has him off-screen at
' y=610: the game slides him in). Final timing comes with the throw in phase 3.
function SantaStand() as object
    return { x: 100, y: 416 }
end function

' Pins, back row to front: horizontal slot in half-spacings from centre
function PinRows() as object
    return [[-3, -1, 1, 3], [-2, 0, 2], [-1, 1], [0]]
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
    m.resetTimer = m.top.findNode("resetTimer")
    m.resetTimer.observeField("fire", "onResetTimer")

    m.assets = ParseJson(ReadAsciiFile("pkg:/assets.json"))
    layout = ParseJson(ReadAsciiFile("pkg:/layout.json"))
    if m.assets = invalid or layout = invalid
        showError("Assets missing - run tools/build.py --exe elfbowl.exe")
        return
    end if
    m.L = layout.game

    buildLeftView()
    buildRightView()
    buildOverlay()
    buildScoreText()

    m.busy = false
    newGame(1)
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
    v = m.leftView
    addLaid(v, "LeftSceneL", "LeftSceneBottom")
    addLaid(v, "LeftSceneR", "LeftSceneBottomRX")
    addLaid(v, "LeftSceneTopL", "LeftSceneTop")
    addLaid(v, "LeftSceneTopR", "LeftSceneTopRX")
    addLaid(v, "LeftRake", "OneRacker")
    m.leftElves = addElfFormation(v, ElfPlacement().left)
    m.aimMarker = addLaid(v, "xMarker", "MarkerOff")
    stand = SantaStand()
    m.santa = addSprite(v, "Santa1", stand.x, stand.y)
end sub

sub buildRightView()
    v = m.rightView
    addLaid(v, "RightSceneL", "RightSceneBottom")
    addLaid(v, "RightSceneR", "RightSceneBottomRX")
    addLaid(v, "BackWallL", "RightSceneTop")
    addLaid(v, "BackWallR", "RightSceneTopRX")
    m.rightElves = addElfFormation(v, ElfPlacement().right)
    ' The big rake that resets the elves. layout.json parks it at y=-170, but
    ' it's 360px tall so its crossbar pokes 10px into view; keep it fully
    ' above the screen until the reset animation (phase 3) brings it down.
    m.rake = addLaid(v, "Rake", "Rake")
    if m.rake <> invalid then m.rake.translation = [m.rake.translation[0], -m.rake.height - 1]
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
            name = "ElfMarker0" + idx.toStr()
            m.elfMarkers.push(addLaid(o, name, "ElfMarkerOn"))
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
    lbl.font.size = size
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

sub showError(text as string)
    lbl = m.top.createChild("Label")
    lbl.translation = [40, 340]
    lbl.width = 1200
    lbl.horizAlign = "center"
    lbl.color = "0xFFFFFFFF"
    lbl.text = text
end sub

' ---------------------------------------------------------------------------
' Game state -> screen
' ---------------------------------------------------------------------------
sub newGame(numPlayers as integer)
    m.game = Bowling_NewGame(numPlayers)
    m.standing = []
    for i = 0 to 9
        m.standing.push(true)
    end for
    m.resetTimer.control = "stop"
    m.busy = false
    refreshPins()
    refreshScoreboard(m.game.current, m.game.frame)
end sub

sub refreshPins()
    for i = 0 to 9
        up = m.standing[i]
        m.leftElves[i].visible = up
        m.rightElves[i].visible = up
        if up then m.elfMarkers[i].uri = m.assets.images.ElfMarkerOn.file else m.elfMarkers[i].uri = m.assets.images.ElfMarker.file
    end for
    left = 2 - m.game.ball
    if m.game.frame = 9 then left = 3 - m.game.ball
    for b = 0 to 1
        if b < left then m.ballMarkers[b].uri = m.assets.images.BallOn.file else m.ballMarkers[b].uri = m.assets.images.BallOff.file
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
        m.scoreBoxes[i].uri = m.assets.images[stem].file
    end for
end sub

' ---------------------------------------------------------------------------
' Phase 2 stand-in for a real throw: each standing elf has a 60% chance to go
' down. Replaced by aim/power/physics in phase 3.
' ---------------------------------------------------------------------------
sub fakeThrow()
    bowler = m.game.current
    frame = m.game.frame
    knocked = 0
    for i = 0 to 9
        if m.standing[i] and Rnd(100) <= 60
            m.standing[i] = false
            knocked = knocked + 1
        end if
    end for
    result = Bowling_Roll(m.game, knocked)
    refreshPins()
    ' The bowler's card updates straight away...
    if result.gameOver then refreshScoreboard(bowler, -1) else refreshScoreboard(bowler, frame)
    if result.resetPins and not result.gameOver
        ' ...the knocked elves stay down for a moment, then everything resets
        ' and (in multiplayer) the next player's card and Santa appear
        m.busy = true
        m.resetTimer.control = "start"
    end if
end sub

sub onResetTimer()
    for i = 0 to 9
        m.standing[i] = true
    end for
    m.busy = false
    refreshPins()
    refreshScoreboard(m.game.current, m.game.frame)
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "OK"
        if not m.busy and not m.game.over then fakeThrow()
        return true
    else if key = "options"
        newGame(1)
        return true
    end if
    return false
end function
