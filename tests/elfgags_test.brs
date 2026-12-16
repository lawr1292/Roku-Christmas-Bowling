' Off-device tests for the gag scripts in roku/components/game/ElfGags.brs
' Run:  cd tests && brs ../roku/components/game/ElfGags.brs elfgags_test.brs
sub Main()
    m.fails = 0
    m.passes = 0
    sc = GagScripts()

    check("hop ends where it started", sumDy(sc.hop), 0)
    check("hop takes 9 x 30 ms", sumMs(sc.hop), 270)
    check("hop ends on the normal body", sc.hop[sc.hop.count() - 1][0], 0)
    check("rod bounce ends where it started", sumDy(sc.rodBounce), 0)
    check("rod bounce takes 400 ms", sumMs(sc.rodBounce), 400)
    check("rod away: up 8 before rising", sumDy(sc.rodAway), -8)
    check("rod away rises 288 px", sc.rodAwayRise * sc.rodAwayStep, 288)
    check("dance lasts 2 s", sumMs(sc.dance), 2000)
    check("dance arms keep time with the dance", sumMs(sc.danceArms), sumMs(sc.dance))
    check("dance never moves the elf", sumDy(sc.dance), 0)

    tm = GagTimes()
    check("Fewer every 2.3 s", tm.fewerMs, 2300)
    check("others mouth Fewer in step (1850 + 100 + 600 start)", tm.fewerMouthMs + tm.fewerMouthGapMs, 1950)
    check("default mouth speed", tm.talkMs, 160)
    check("bloody neck flips at 170 ms", tm.neckMs, 170)

    print ""
    print "passed: "; m.passes; "  failed: "; m.fails
    if m.fails > 0 then print "TESTS FAILED" else print "ALL TESTS PASSED"
end sub

function sumDy(steps as object) as integer
    t = 0
    for each s in steps
        t = t + s[2]
    end for
    return t
end function

function sumMs(steps as object) as integer
    t = 0
    for each s in steps
        t = t + s[3]
    end for
    return t
end function

sub check(name as string, got as dynamic, expected as dynamic)
    if got = expected
        m.passes = m.passes + 1
    else
        m.fails = m.fails + 1
        print "FAIL: "; name; "  got="; got; " expected="; expected
    end if
end sub
