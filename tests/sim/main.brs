' Whole-game checks. Run with tests/run_tests.py (needs a built
' roku/assets.json, from tools/build.py).
sub Main()
    m.fails = 0
    m.passes = 0

    ' every gag scenario, random aims: the game finishes and stays consistent
    names = ["fart", "Hey Santa", "frog", "dodge", "sign", "sign", "baby", "Fewer", "bunny", "head-pop"]
    want = [["fart", "ElliotFarted"], ["HeySanta", "SlapAss"], ["frogcroak"], [], [], [], ["elfbaby"], ["fewer"], [], ["bounce", "HeadPop"]]
    for s = 0 to 9
        r = game(-1, s)
        label = "scenario " + s.toStr() + " (" + names[s] + "): "
        sane(label, r)
        for each snd in want[s]
            check(label + "plays " + snd, r.sounds[snd] <> invalid, true)
        end for
        if s = 8 then check(label + "drops turds", r.turds > 0, true)
    end for

    ' the usual shuffled game
    for n = 1 to 2
        sane("shuffled game " + n.toStr() + ": ", game(-1, -1))
    end for

    ' a perfect game from the pocket: 12 strikes, 300, Santa hops every time
    r = game(13, 2)
    sane("pocket game: ", r)
    check("pocket game: 300", r.total, 300)
    check("pocket game: 12 balls", r.throws, 12)
    check("pocket game: HoHoHo every strike", r.sounds["HoHoHo"], 12)

    ' all gutters: 0, two balls a frame, a taunt after every second gutter
    r = game(28, 4)
    sane("gutter game: ", r)
    check("gutter game: 0", r.total, 0)
    check("gutter game: 20 balls", r.throws, 20)
    check("gutter game: gutter taunt each frame", r.sounds["gutterball2b"], 10)

    ' the front elf dodges sometimes in the dodge scenario
    r = game(14, 3)
    check("dodge scenario: someone dodged", r.dodges > 0, true)

    scene = CreateObject("roSGNode", "TestScene")
    f = scene.callFunc("frogSquash", {})
    check("frog: out on the lane", f.frogOut, true)
    check("frog: squashed by the ball", f.squashed, true)
    check("frog: carried off", f.frogGone, true)
    check("frog: bird flies home", f.birdHome, true)

    scene = CreateObject("roSGNode", "TestScene")
    d = scene.callFunc("deerHit", {})
    check("deer: out", d.deerOut, true)
    check("deer: hit from the far-left stop", d.hit, true)
    check("deer: the ball stops there", d.inDeerScene, true)
    check("deer: lies dead", d.deerDead, true)
    check("deer: game goes on", d.backToAim, true)

    print ""
    print "passed: "; m.passes; "  failed: "; m.fails
    if m.fails > 0 then print "TESTS FAILED" else print "ALL TESTS PASSED"
end sub

function game(aim as integer, scenario as integer) as object
    scene = CreateObject("roSGNode", "TestScene")
    return scene.callFunc("playGame", { aim: aim, scenario: scenario })
end function

sub sane(label as string, r as object)
    check(label + "game finishes", r.over, true)
    check(label + "score in range", r.total >= 0 and r.total <= 300, true)
    check(label + "knocked-down elves all lying down", r.lyingMismatch, 0)
    check(label + "nobody left in mid-air", r.midAir, 0)
end sub

sub check(name as string, got as dynamic, expected as dynamic)
    if got = expected
        m.passes = m.passes + 1
    else
        m.fails = m.fails + 1
        print "FAIL: "; name; "  got="; got; " expected="; expected
    end if
end sub
