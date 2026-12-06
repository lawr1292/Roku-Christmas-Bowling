' Off-device tests for roku/components/game/Throw.brs
' Run:  cd tests && brs ../roku/components/game/Throw.brs throw_test.brs
sub Main()
    m.fails = 0
    m.passes = 0
    L = Lane()
    L.jitter = 0

    ' --- perspective matches the original lane art -----------------------
    checkNear("half-width at y=300", Lane_HalfW(L, 300), 72.5, 1.0)
    checkNear("half-width at y=400", Lane_HalfW(L, 400), 124.5, 1.0)
    checkNear("z round trip", Lane_YAtZ(L, Lane_ZAtY(L, 333)), 333, 0.01)
    checkNear("ball enters at z=1", Lane_YAtZ(L, 1), 510, 0.01)

    ' --- aim sweep ---------------------------------------------------------
    check("29 sweep stops", Aim_StateCount(L), 29)
    check("stop 0 lights arrow 0", join(Aim_Lit(L, 0)), "0")
    check("stop 1 lights arrows 0 and 1", join(Aim_Lit(L, 1)), "01")
    check("centre stop lights the centre arrow", join(Aim_Lit(L, 14)), "7")
    check("just left of centre lights arrows 6 and 7", join(Aim_Lit(L, 13)), "67")
    check("just right of centre lights arrows 7 and 8", join(Aim_Lit(L, 15)), "78")
    check("last stop lights arrow 14", join(Aim_Lit(L, 28)), "14")
    checkNear("centre arrow under xMarker", Aim_ArrowX(L, 7), 160, 0.01)

    ' --- ball path -----------------------------------------------------------
    p = Throw_Plan(L, 14, 0)
    checkNear("centre throw starts centred", p.x0, 0, 0.0001)
    checkNear("centre throw stays centred", Throw_X(L, p, 5), 0, 0.0001)
    check("centre throw no gutter", p.gutterZ, invalid)
    p = Throw_Plan(L, 20, 0)
    zA = Lane_ZAtY(L, L.arrowY)
    checkNear("ball crosses the lit arrow", Lane_Screen(L, Throw_X(L, p, zA), zA).x, Aim_ArrowX(L, 10), 0.01)
    p = Throw_Plan(L, 28, 0)
    check("outermost stop goes in the gutter", p.gutterZ <> invalid, true)
    check("right gutter", p.gutterSide, 1)
    p = Throw_Plan(L, 0, 0)
    check("left gutter", p.gutterSide, -1)

    ' --- elves ---------------------------------------------------------------
    standing = allUp()
    L.chance = 0
    falls = Throw_Resolve(L, Throw_Plan(L, 14, 0), standing)
    check("head-on, no knock-ons: 6 direct hits", falls.count(), 6)
    check("front elf goes first", falls[0].pin, 9)
    L.chance = 1
    falls = Throw_Resolve(L, Throw_Plan(L, 14, 0), standing)
    check("head-on, every knock-on: strike", falls.count(), 10)
    falls = Throw_Resolve(L, Throw_Plan(L, 0, 0), standing)
    check("gutter ball knocks nothing", falls.count(), 0)
    falls = Throw_Resolve(L, Throw_Plan(L, 28, 0), standing)
    check("other gutter knocks nothing", falls.count(), 0)

    ' standing elves only
    standing = allUp()
    for i = 0 to 9
        standing[i] = (i = 0)    ' only the back-left elf left
    end for
    L.chance = 1
    falls = Throw_Resolve(L, Throw_Plan(L, 14, 0), standing)
    check("down-the-middle misses a lone corner elf", falls.count(), 0)
    hit = false
    for s = 0 to 28
        if Throw_Resolve(L, Throw_Plan(L, s, 0), standing).count() = 1 then hit = true
    end for
    check("some aim picks off the corner elf", hit, true)

    ' every aim gives a legal count
    L.chance = 0.7
    ok = true
    for s = 0 to 28
        for t = 1 to 20
            n = Throw_Resolve(L, Throw_Plan(L, s, 0), allUp()).count()
            if n < 0 or n > 10 then ok = false
        end for
    end for
    check("counts always 0-10", ok, true)

    ' --- ball sprites --------------------------------------------------------
    check("big ball", Ball_Sprite(80), "Ball120")
    check("tiny ball", Ball_Sprite(5), "Ball-10")
    check("mid ball", Ball_Sprite(30), "Ball50")

    ' --- close-up camera -------------------------------------------------------
    zF = Lane_ZAtY(L, Throw_RowY(L, 3))
    zB = Lane_ZAtY(L, Throw_RowY(L, 0))
    zE = Lane_ZAtY(L, L.closeUpEnterY)
    cam = CloseUp_Fit(zF, zB, 332, 242, zE, 540)
    checkNear("close-up: front row at its feet", CloseUp_Y(cam, zF), 332, 0.5)
    checkNear("close-up: back row at its feet", CloseUp_Y(cam, zB), 242, 0.5)
    checkNear("close-up: enters from the bottom", CloseUp_Y(cam, zE), 540, 1)
    check("close-up: enters only near the elves", zE > 3.2, true)
    check("close-up: ball smaller at the back", CloseUp_BallSize(cam, zB, 56) < 56, true)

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
