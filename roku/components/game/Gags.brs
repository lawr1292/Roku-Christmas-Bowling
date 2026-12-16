' ---------------------------------------------------------------------------
' The elves' per-frame gags, reproduced from the original's code (see
' tools/reverse/NOTES.md, "Elf behaviour"). Pure logic, unit-tested
' off-device in tests/gags_test.brs.
'
' Each game shuffles 10 scenarios, one per frame. A frame's scenario hands
' out roles; every elf then gets an activity (what it does that frame):
'   0 idle            1 smoking          2 solo gag (elf 7 or 8)
'   3 "Hey Santa!"    4 baby voice       5 "fewer"
'   6 special (one of the front three)   7 fart gag
'   8 the dodger (the front elf tries to side-step the ball)
' ---------------------------------------------------------------------------

' A random order of the 10 scenarios (the original's 0x414890)
function Gag_ShuffleScenarios() as object
    order = []
    for i = 0 to 9
        order.push(-1)
    end for
    for s = 0 to 9
        slot = Rnd(10) - 1
        while order[slot] <> -1
            slot = Rnd(10) - 1
        end while
        order[slot] = s
    end for
    return order
end function

' Roles for a scenario (the original's 0x41490c). -2 = nobody, -1 = everyone,
' otherwise an elf number. `coin` and `third` are the random picks (0-1 and
' 0-2), passed in so tests can fix them.
function Gag_Roles(scenario as integer, coin as integer, coin2 as integer, third as integer) as object
    r = { gag: -2, gagType: 0, heySanta: -2, baby: -2, fewer: -2, special: -2, dodge: -2, fart: -2, fartPartner: -2, critter: -1 }
    if scenario = 3
        r.dodge = 9
        r.gag = 7 + coin
        r.gagType = coin2
    else if scenario = 0
        r.fart = 9
        r.fartPartner = 7 + coin
    else if scenario = 6
        r.baby = -1
    else if scenario = 7
        r.fewer = -1
        r.gag = 7 + coin
        r.gagType = 2
    else if scenario = 9
        r.special = 7 + third
    else if scenario = 1
        r.heySanta = -1
    else if scenario = 4
        r.gag = 7 + coin
        r.gagType = 0
    else if scenario = 5
        r.gag = 7 + coin
        r.gagType = 1
    else if scenario = 2
        r.critter = 0
    else if scenario = 8
        r.critter = 1
    end if
    return r
end function

function Gag_Is(role as integer, elf as integer) as boolean
    return role = -1 or role = elf
end function

' An elf's activity under these roles (the original's 0x414240, checked in
' the same order). `roll100` is a random 0-99 for the 30% smoking chance.
function Gag_Activity(roles as object, elf as integer, roll100 as integer) as integer
    if Gag_Is(roles.gag, elf) then return 2
    if Gag_Is(roles.heySanta, elf) then return 3
    if Gag_Is(roles.baby, elf) then return 4
    if Gag_Is(roles.fewer, elf) then return 5
    if Gag_Is(roles.special, elf) then return 6
    if Gag_Is(roles.dodge, elf) then return 8
    if roles.fart <> -2 then return 7
    ' otherwise: the front elf always smokes, the others 30% of the time
    if elf = 9 or roll100 < 30 then return 1
    return 0
end function

' Whether an elf gets scared as the ball comes (the original's 0x4145a4):
' not if busy with "Hey Santa!" or dodging on the first ball, not the special
' elf, and nobody once the ball is in the gutter
function Gag_GetsScared(activity as integer, firstBall as boolean, gutter as boolean) as boolean
    if gutter then return false
    if activity = 6 then return false
    if firstBall and (activity = 3 or activity = 8) then return false
    return true
end function

' How a falling elf flies: per-elf style (1 straight up, 2 drifts 3px per
' tick, 3 drifts 8px) from the original's 0x458b54, and a start delay (ms)
' for some knock-ons from 0x458e24. Same layout as Knock_Table(): 6 stops x
' 3 variants, indexed by the original elf number (mirrored for stops > 14).
function Fall_StyleTable() as object
    return [
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],   ' stop 9, variant 0
        [1, 1, 1, 3, 1, 1, 1, 1, 1, 1],   ' stop 9, variant 1
        [1, 1, 1, 3, 1, 1, 1, 1, 1, 1],   ' stop 9, variant 2
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],   ' stop 10, variant 0
        [1, 1, 1, 1, 1, 1, 2, 1, 1, 1],   ' stop 10, variant 1
        [1, 1, 1, 1, 1, 1, 3, 1, 1, 1],   ' stop 10, variant 2
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],   ' stop 11, variant 0
        [1, 1, 1, 1, 1, 1, 1, 2, 1, 1],   ' stop 11, variant 1
        [1, 1, 1, 1, 1, 1, 1, 2, 1, 1],   ' stop 11, variant 2
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],   ' stop 12 (all variants)
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],   ' stop 13
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],   ' stop 14
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    ]
end function

function Fall_DelayTable() as object
    return [
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],     ' stop 9, variant 0
        [500, 0, 0, 0, 0, 0, 0, 0, 0, 0],   ' stop 9, variant 1
        [500, 0, 0, 0, 0, 0, 0, 0, 0, 0],   ' stop 9, variant 2
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],     ' stop 10, variant 0
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],     ' stop 10, variant 1
        [500, 0, 0, 0, 0, 0, 0, 0, 0, 0],   ' stop 10, variant 2
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],     ' stops 11-14: no delays
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    ]
end function

' How elf `pin` flies when knocked down from aim stop `state`:
'   { vx, delayMs }   vx in px per tick (sign: away from the ball's side)
function Fall_For(state as integer, variant as integer, pin as integer) as object
    out = { vx: 0, delayMs: 0 }
    if state < 9 or state > 19 then return out
    mirrored = state > 14
    if mirrored then idx = 19 - state else idx = state - 9
    if mirrored then k = Knock_Mirror()[pin] else k = pin
    row = idx * 3 + variant
    style = Fall_StyleTable()[row][k]
    speed = 0
    if style = 2 then speed = 3
    if style = 3 then speed = 8
    if mirrored then out.vx = -speed else out.vx = speed
    out.delayMs = Fall_DelayTable()[row][k]
    return out
end function
