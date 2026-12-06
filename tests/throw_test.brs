' Off-device tests for roku/components/game/Throw.brs
' Run:  cd tests && brs ../roku/components/game/Throw.brs throw_test.brs
sub Main()
    m.fails = 0
    m.passes = 0
    L = Lane()

    ' --- maths helpers -------------------------------------------------------
    check("Idiv truncates toward zero", Idiv(-7, 2), -3)
    check("Idiv positive", Idiv(7, 2), 3)
    check("lane edge at the bottom", LineX(480, 24, 480, 130, 220), 24)
    check("lane edge at the far end", LineX(220, 24, 480, 130, 220), 130)

    ' --- aim sweep -----------------------------------------------------------
    check("29 sweep stops", Aim_StateCount(L), 29)
    check("stop 0 lights arrow 0", join(Aim_Lit(L, 0)), "0")
    check("stop 1 lights arrows 0 and 1", join(Aim_Lit(L, 1)), "01")
    check("centre stop lights the centre arrow", join(Aim_Lit(L, 14)), "7")
    check("last stop lights arrow 14", join(Aim_Lit(L, 28)), "14")
    checkNear("Marker00 at x=76", Aim_ArrowX(L, 0), 76, 0.01)
    checkNear("centre arrow at x=160", Aim_ArrowX(L, 7), 160, 0.01)
    check("aim far left", Aim_Value(0), -50)
    check("aim centre", Aim_Value(14), 0)
    check("aim far right", Aim_Value(28), 50)

    ' --- knock-down table (original numbering) --------------------------------
    for v = 0 to 2
        vs = v.toStr()
        st = standingAfter(14, v, allUp())
        check("stop 14 var " + vs + ": back corners 0 and 3 always stand", Instr(1, st, "0") > 0 and Instr(1, st, "3") > 0, true)
        check("stop 13 var " + vs + ": pocket strike", fallCount(13, v, allUp()), 10)
        check("stop 15 var " + vs + ": mirrored pocket strike", fallCount(15, v, allUp()), 10)
        check("stop 8 var " + vs + ": misses", fallCount(8, v, allUp()), 0)
        check("stop 20 var " + vs + ": misses", fallCount(20, v, allUp()), 0)
    end for
    check("stop 14 var 0 leaves the 7-10 split", standingAfter(14, 0, allUp()), "03")
    check("stop 14 var 1 leaves 0, 3, 4", standingAfter(14, 1, allUp()), "034")
    check("stop 9 var 0 takes the left corner only", fallenAfter(9, 0, allUp()), "3")
    check("stop 19 var 0 takes the right corner only", fallenAfter(19, 0, allUp()), "0")
    check("stop 9 var 1: corner 0 goes too once 1,2 are gone", fallenAfter(9, 1, upExcept([1, 2])), "03")
    check("stop 9 var 1: but not while 1 or 2 stand", fallenAfter(9, 1, allUp()), "3")
    check("knock-ons only follow elves that fell on this ball", fallCount(13, 0, upExcept([9, 8, 7])), 3)

    ' --- ball roll -------------------------------------------------------------
    s = Ball_Simulate(14)
    last = s[s.count() - 1]
    check("roll starts at (160,500)", s[0].x = 160 and s[0].y = 500, true)
    check("first step moves 16px", s[0].y - s[1].y, 16)
    check("centre roll stays centred", last.x, 160)
    check("roll ends just above y=212", last.y >= 212 and last.y - (16 - last.size) < 212, true)
    check("ball ends at its smallest size", last.size, 11)
    firstRight = -1
    for i = 0 to s.count() - 1
        if s[i].rightOn and firstRight = -1 then firstRight = i
    end for
    check("close-up starts at y<=266", s[firstRight].y <= 266 and s[firstRight - 1].y > 266, true)
    check("close-up starts below the screen", s[firstRight].ry > 480, true)
    check("close-up ball ends in the pit (y<=200)", last.ry <= 200, true)
    check("close-up ball centred for a centre roll", last.rx, 480)
    check("about 26 steps for a roll", s.count() >= 24 and s.count() <= 30, true)
    g = Ball_Simulate(0)
    gutterStep = -1
    for i = 0 to g.count() - 1
        if g[i].newGutter then gutterStep = i
    end for
    check("far-left roll drops into the left gutter", gutterStep >= 0 and g[g.count() - 1].gutter = -1, true)
    g = Ball_Simulate(28)
    check("far-right roll ends in the right gutter", g[g.count() - 1].gutter, 1)
    g = Ball_Simulate(13)
    check("pocket roll stays on the lane", g[g.count() - 1].gutter, 0)

    print ""
    print "passed: "; m.passes; "  failed: "; m.fails
    if m.fails > 0 then print "TESTS FAILED" else print "ALL TESTS PASSED"
end sub

function allUp() as object
    a = []
    for i = 0 to 9
        a.push(true)
    end for
    return a
end function

function upExcept(down as object) as object
    a = allUp()
    for each i in down
        a[i] = false
    end for
    return a
end function

function fallCount(state as integer, v as integer, standing as object) as integer
    n = 0
    for each f in Knock_Resolve(state, standing, v)
        if f then n = n + 1
    end for
    return n
end function

function fallenAfter(state as integer, v as integer, standing as object) as string
    f = Knock_Resolve(state, standing, v)
    s = ""
    for i = 0 to 9
        if f[i] then s = s + i.toStr()
    end for
    return s
end function

function standingAfter(state as integer, v as integer, standing as object) as string
    f = Knock_Resolve(state, standing, v)
    s = ""
    for i = 0 to 9
        if standing[i] and not f[i] then s = s + i.toStr()
    end for
    return s
end function

function join(arr as object) as string
    s = ""
    for each x in arr
        s = s + x.toStr()
    end for
    return s
end function

sub checkNear(name as string, got as float, expected as float, tol as float)
    if Abs(got - expected) <= tol
        m.passes = m.passes + 1
    else
        m.fails = m.fails + 1
        print "FAIL: "; name; "  got="; got; " expected="; expected
    end if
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
