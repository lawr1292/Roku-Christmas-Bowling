' Off-device tests for the critter scripts in roku/components/game/Critters.brs
' Run:  cd tests && brs ../roku/components/game/Critters.brs critters_test.brs
sub Main()
    m.fails = 0
    m.passes = 0
    k = KalvinAnims()
    check("12 Kalvin animations", k.count(), 12)
    check("frog anim 0: 4 hops, net 2 hops right", sumOf(k[0], 1), 140)
    check("frog anim 3: net 2 hops left", sumOf(k[3], 1), -140)
    check("frog hops land where they took off", sumOf(k[0], 2), 0)
    check("anim 5: six quick hops left, 504 px", sumOf(k[5], 1), -504)
    check("bunny anim 11 = frog anim 5, bunny frames", sumOf(k[11], 1), -504)
    check("bunny frames start at 7", k[6][k[6].count() - 1][0], 7)
    check("frog anim 1 ends with a 1.6 s rest", k[1][k[1].count() - 1][3], 1600)
    d = DeerAnims()
    check("deer walks in 96 px", sumOf(d.walk, 1), 96)
    check("deer walk takes 2.4 s", sumOf(d.walk, 3), 2400)
    check("ball flies up 72 px off the deer", sumOf(d.ballUp, 2), -72)
    check("then lands 80 px down", sumOf(d.ballDown, 2), 80)
    check("in the snow", d.ballDown[d.ballDown.count() - 1][0], 3)
    print ""
    print "passed: "; m.passes; "  failed: "; m.fails
    if m.fails > 0 then print "TESTS FAILED" else print "ALL TESTS PASSED"
end sub

function sumOf(steps as object, col as integer) as integer
    t = 0
    for each s in steps
        t = t + s[col]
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
