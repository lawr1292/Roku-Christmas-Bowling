' Off-device tests for roku/components/game/Gags.brs
' Run:  cd tests && brs ../roku/components/game/Throw.brs ../roku/components/game/Gags.brs gags_test.brs
sub Main()
    m.fails = 0
    m.passes = 0

    ' --- scenario shuffle: each scenario exactly once ----------------------
    for t = 1 to 20
        o = Gag_ShuffleScenarios()
        seen = {}
        ok = (o.count() = 10)
        for each s in o
            if s < 0 or s > 9 or seen.doesExist(s.toStr()) then ok = false
            seen[s.toStr()] = true
        end for
        if not ok then exit for
    end for
    check("shuffle is a permutation of 0-9", ok, true)

    ' --- roles and activities ------------------------------------------------
    r = Gag_Roles(3, 1, 0, 0)
    check("scenario 3: front elf dodges", Gag_Activity(r, 9, 99), 8)
    check("scenario 3: elf 8 does a solo gag", Gag_Activity(r, 8, 99), 2)
    check("scenario 3: others idle at 30%+", Gag_Activity(r, 0, 50), 0)
    check("scenario 3: others smoke under 30", Gag_Activity(r, 0, 10), 1)

    r = Gag_Roles(1, 0, 0, 0)
    for i = 0 to 9
        if Gag_Activity(r, i, 99) <> 3 then ok = false else ok = true
        if not ok then exit for
    end for
    check("scenario 1: everyone says Hey Santa", ok, true)

    r = Gag_Roles(0, 0, 0, 0)
    check("scenario 0: everyone in the fart gag", Gag_Activity(r, 3, 0), 7)

    r = Gag_Roles(7, 1, 0, 0)
    check("scenario 7: gag elf keeps its gag", Gag_Activity(r, 8, 0), 2)
    check("scenario 7: others say fewer", Gag_Activity(r, 2, 0), 5)

    r = Gag_Roles(9, 0, 0, 2)
    check("scenario 9: special elf is 9 when third=2", Gag_Activity(r, 9, 0), 6)
    check("scenario 9: other front elves smoke at random", Gag_Activity(r, 7, 99), 0)

    r = Gag_Roles(2, 0, 0, 0)
    check("scenario 2: front elf smokes", Gag_Activity(r, 9, 99), 1)
    check("scenario 2: critter scene 0", r.critter, 0)

    ' --- scared reaction -----------------------------------------------------
    check("idle elf gets scared", Gag_GetsScared(0, true, false), true)
    check("nobody scared once in the gutter", Gag_GetsScared(0, true, true), false)
    check("dodger not scared on ball 1", Gag_GetsScared(8, true, false), false)
    check("dodger scared on ball 2", Gag_GetsScared(8, false, false), true)
    check("special elf never scared", Gag_GetsScared(6, false, false), false)

    ' --- fall style/delay ----------------------------------------------------
    f = Fall_For(9, 1, 3)
    check("stop 9 var 1: left corner flies sideways fast", f.vx, 8)
    f = Fall_For(19, 1, 0)
    check("mirrored: right corner flies the other way", f.vx, -8)
    f = Fall_For(9, 1, 0)
    check("stop 9 var 1: knock-on corner waits 500ms", f.delayMs, 500)
    f = Fall_For(14, 0, 9)
    check("head-on: straight up", f.vx, 0)
    f = Fall_For(3, 0, 9)
    check("out of range: nothing", f.vx = 0 and f.delayMs = 0, true)

    print ""
    print "passed: "; m.passes; "  failed: "; m.fails
    if m.fails > 0 then print "TESTS FAILED" else print "ALL TESTS PASSED"
end sub

sub check(name as string, got as dynamic, expected as dynamic)
    if got = expected
        m.passes = m.passes + 1
    else
        m.fails = m.fails + 1
        print "FAIL: "; name; "  got="; got; " expected="; expected
    end if
end sub
