' Off-device tests for roku/components/game/Scoring.brs
' Run:  npx brs roku/components/game/Scoring.brs tests/scoring_test.brs
sub Main()
    m.fails = 0
    m.passes = 0

    ' --- single-player totals -------------------------------------------
    checkTotal("gutter game", repeatRolls(0, 20), 0)
    checkTotal("all ones", repeatRolls(1, 20), 20)
    checkTotal("perfect game", repeatRolls(10, 12), 300)
    checkTotal("all spares 5/5 + 5", repeatRolls(5, 21), 150)
    checkTotal("strike then 3,4", pad([10, 3, 4]), 24)
    checkTotal("spare then 3", pad([4, 6, 3, 0]), 16)
    checkTotal("tenth frame X X X after gutters", padTo18([10, 10, 10]), 30)
    checkTotal("tenth frame spare + 7", padTo18([3, 7, 7]), 17)
    checkTotal("classic 9/X example", [9, 1, 10, 9, 1, 10, 9, 1, 10, 9, 1, 10, 9, 1, 10, 9, 1], 200)

    ' --- marks ------------------------------------------------------------
    f = Bowling_FrameScores(padTo18([10, 7, 3]))
    check("tenth marks X 7 /", join(f[9].marks), "X7/")
    f = Bowling_FrameScores([0, 9, 10])
    check("open frame marks", join(f[0].marks), "-9")
    check("strike mark", join(f[1].marks), "X")
    check("strike total pending", f[1].total, invalid)
    f = Bowling_FrameScores(padTo18([9, 0]))
    check("tenth open marks", join(f[9].marks), "9-")
    check("tenth open total", f[9].total, 9)

    ' --- game flow: one player ---------------------------------------------
    g = Bowling_NewGame(1)
    r = Bowling_Roll(g, 3)
    check("first ball not done", r.frameDone, false)
    check("standing after 3", g.standing, 7)
    r = Bowling_Roll(g, 9)   ' clamps to 7 standing
    check("clamped roll", g.players[0].rolls[1], 7)
    check("frame done after 2 balls", r.frameDone, true)
    check("single player keeps turn", r.nextPlayer, false)
    check("frame advanced", g.frame, 1)
    for i = 1 to 8
        Bowling_Roll(g, 10)
    end for
    check("reached tenth", g.frame, 9)
    r = Bowling_Roll(g, 10)
    check("tenth strike resets pins", r.resetPins, true)
    check("tenth strike not done", r.frameDone, false)
    r = Bowling_Roll(g, 4)
    check("tenth ball 2 not done", r.frameDone, false)
    check("tenth ball 2 leaves 6", g.standing, 6)
    r = Bowling_Roll(g, 6)
    check("game over after ball 3", r.gameOver, true)
    check("game flagged over", g.over, true)
    r = Bowling_Roll(g, 5)
    check("rolls ignored after game over", g.players[0].rolls.count(), 13)

    ' --- game flow: three players ------------------------------------------
    g = Bowling_NewGame(3)
    r = Bowling_Roll(g, 10)
    check("strike passes turn", r.nextPlayer, true)
    check("player 2 up", g.current, 1)
    check("still frame 1", g.frame, 0)
    Bowling_Roll(g, 2)
    r = Bowling_Roll(g, 3)
    check("player 3 up", g.current, 2)
    Bowling_Roll(g, 0)
    r = Bowling_Roll(g, 0)
    check("wraps to player 1", g.current, 0)
    check("frame 2", g.frame, 1)
    ' play out everyone: p1 strikes, p2 nines, p3 spares then 5
    while not g.over
        if g.current = 0
            Bowling_Roll(g, 10)
        else if g.current = 1
            Bowling_Roll(g, 9)
            if not g.over and g.ball = 1 then Bowling_Roll(g, 0)
        else
            Bowling_Roll(g, 5)
        end if
    end while
    s = Bowling_Standings(g)
    check("winner is player 1", s[0].player, 0)
    check("player 1 total", s[0].total, 300)
    check("player 3 second", s[1].player, 2)
    check("player 2 last", s[2].player, 1)
    check("player 2 total", s[2].total, 86)  ' 5 + 9*9

    print ""
    print "passed: "; m.passes; "  failed: "; m.fails
    if m.fails > 0 then print "TESTS FAILED" else print "ALL TESTS PASSED"
end sub

sub checkTotal(name as string, rolls as dynamic, expected as dynamic)
    if type(rolls) <> "roArray" then return
    frames = Bowling_FrameScores(rolls)
    check(name, frames[9].total, expected)
end sub

sub check(name as string, got as dynamic, expected as dynamic)
    ok = false
    if got = invalid or expected = invalid
        ok = (got = invalid and expected = invalid)
    else
        ok = (got = expected)
    end if
    if ok
        m.passes = m.passes + 1
    else
        m.fails = m.fails + 1
        print "FAIL: "; name; "  got="; got; " expected="; expected
    end if
end sub

function repeatRolls(v as integer, n as integer) as object
    a = []
    for i = 1 to n
        a.push(v)
    end for
    return a
end function

' rolls followed by gutter balls to complete nine frames + an open tenth
function pad(rolls as object) as object
    a = []
    a.append(rolls)
    total = 0
    frames = 0
    i = 0
    while i < a.count()
        if a[i] = 10 then i = i + 1 else i = i + 2
        frames = frames + 1
    end while
    for k = frames to 9
        a.push(0)
        a.push(0)
    end for
    return a
end function

' 18 gutter balls (frames 1-9) followed by the given tenth-frame balls
function padTo18(tenth as object) as object
    a = repeatRolls(0, 18)
    a.append(tenth)
    return a
end function

function join(arr as object) as string
    s = ""
    for each x in arr
        s = s + x
    end for
    return s
end function
