' ---------------------------------------------------------------------------
' Throw logic, reproduced from the original game's code (elfbowl.exe; see
' tools/reverse/NOTES.md for the addresses). Pure logic, no SceneGraph, so
' it's unit-tested off-device in tests/throw_test.brs.
'
' Coordinates are the original 640x480 screen. Integer maths follows the
' original (C division truncates toward zero: Idiv below).
'
' Elf (pin) numbering is the original's, matching the pin map dots
' ElfMarker00..09: 0-3 back row right to left, 4-6 next row right to left,
' 7-8 right to left, 9 the front elf.
' ---------------------------------------------------------------------------

' Layout of things the original places in code (not in the layout data)
function Lane() as object
    return {
        cx: 160.0            ' lane centre x in the left view

        ' Aim arrows: Marker00 at (76, 385), each 12px further right
        arrowY: 385.0
        arrowCount: 15
        arrowSpacing: 12.0

        ' Elf formation in the left view (measured from the original): feet
        ' y of the back row and the step between rows
        backRowY: 225.5
        rowStepY: 7.0
    }
end function

' C-style integer division (truncates toward zero)
function Idiv(a as integer, b as integer) as integer
    return Fix(a / b)
end function

' x on the line (x1,y1)-(x2,y2) at height y, computed as the original does
function LineX(y as integer, x1 as integer, y1 as integer, x2 as integer, y2 as integer) as integer
    pct = Idiv((y - y1) * 100, y2 - y1)
    return x1 + Idiv((x2 - x1) * pct, 100)
end function

' ---------------------------------------------------------------------------
' Aim sweep. Position 0..1400 (arrow i at 100*i) moves 50 per tick and
' bounces at the ends, starting from the left; the stop is position / 50.
' Each arrow is yellow at distance 0, half-lit at 50, off otherwise.
' ---------------------------------------------------------------------------
function Aim_StateCount(L as object) as integer
    return 2 * L.arrowCount - 1
end function

' Arrows lit for a sweep stop: one arrow (yellow), or the two either side of
' a gap (half-lit)
function Aim_Lit(L as object, state as integer) as object
    if state mod 2 = 0 then return [state \ 2]
    a = (state - 1) \ 2
    return [a, a + 1]
end function

function Aim_ArrowX(L as object, index as integer) as float
    return L.cx + (index - (L.arrowCount - 1) / 2) * L.arrowSpacing
end function

' The aim the ball uses: -50 (far left) .. +50 (far right)
function Aim_Value(state as integer) as integer
    return Idiv(state * 50, 14) - 50
end function

' ---------------------------------------------------------------------------
' Which elves fall. Decided as soon as the ball is thrown, from a table:
' only stops 9..19 can touch an elf; stops right of centre use the left
' side's rows, mirrored. A random variant (0-2) picks one of three rows.
'
' Each elf's rule is a bit mask:
'   &h400              the ball hits this elf
'   bit j (0-9)        falls if elf j fell on this ball ...
'   bit 16+k           ... unless elf k is still standing
' Applied front elf to back, up to 3 passes until nothing changes.
' ---------------------------------------------------------------------------
function Knock_Table() as object
    return [
        [&h0, &h0, &h0, &h400, &h0, &h0, &h0, &h0, &h0, &h0],                      ' stop 9, variant 0
        [&h60008, &h0, &h0, &h400, &h0, &h0, &h0, &h0, &h0, &h0],                  ' stop 9, variant 1
        [&h60008, &h0, &h0, &h400, &h0, &h0, &h0, &h0, &h0, &h0],                  ' stop 9, variant 2
        [&h0, &h0, &h40, &h400, &h0, &h0, &h400, &h0, &h0, &h0],                   ' stop 10, variant 0
        [&h0, &h40, &h40, &h400, &h0, &h0, &h400, &h0, &h0, &h0],                  ' stop 10, variant 1
        [&h200040, &h200040, &h0, &h400, &h0, &h0, &h400, &h0, &h0, &h0],          ' stop 10, variant 2
        [&h0, &h120, &h400, &h40, &h0, &h100, &h400, &h0, &h400, &h0],             ' stop 11, variant 0
        [&h10, &h0, &h400, &h40, &h100, &h100, &h400, &h0, &h400, &h0],            ' stop 11, variant 1
        [&h10, &h20, &h400, &h40, &h100, &h100, &h400, &h0, &h400, &h0],           ' stop 11, variant 2
        [&h0, &h0, &h400, &h40, &h0, &h400, &h400, &h0, &h400, &h400],             ' stop 12, variant 0
        [&h0, &hA0, &h400, &h40, &h0, &h400, &h400, &h200, &h400, &h400],          ' stop 12, variant 1
        [&h0, &h20, &h400, &h40, &h0, &h400, &h400, &h0, &h400, &h400],            ' stop 12, variant 2
        [&h290, &h20, &h400, &h140, &h280, &h400, &h100, &h200, &h400, &h400],     ' stop 13, variant 0
        [&h290, &h20, &h400, &h140, &h280, &h400, &h100, &h200, &h400, &h400],     ' stop 13, variant 1
        [&h290, &h20, &h400, &h140, &h280, &h400, &h100, &h200, &h400, &h400],     ' stop 13, variant 2
        [&h0, &h400, &h400, &h0, &h80, &h400, &h100, &h400, &h400, &h400],         ' stop 14, variant 0
        [&h0, &h400, &h400, &h0, &h0, &h400, &h100, &h400, &h400, &h400],          ' stop 14, variant 1
        [&h0, &h400, &h400, &h0, &h80, &h400, &h0, &h400, &h400, &h400]            ' stop 14, variant 2
    ]
end function

' Left-right mirror of the elf numbering
function Knock_Mirror() as object
    return [3, 2, 1, 0, 6, 5, 4, 8, 7, 9]
end function

function Bit(n as integer) as integer
    v = 1
    for i = 1 to n
        v = v * 2
    end for
    return v
end function

' `standing`: 10 booleans (original numbering). `variant`: 0-2 (the original
' rolls rand() mod 3). Returns 10 booleans: true = this elf falls.
function Knock_Resolve(state as integer, standing as object, variant as integer) as object
    falls = []
    work = []
    for i = 0 to 9
        falls.push(false)
        work.push(standing[i])
    end for
    if state < 9 or state > 19 then return falls

    mirrored = state > 14
    if mirrored then idx = 19 - state else idx = state - 9
    rules = Knock_Table()[idx * 3 + variant]
    mir = Knock_Mirror()

    count = 0
    for pass = 1 to 3
        before = count
        for i = 9 to 0 step -1
            if mirrored then P = mir[i] else P = i
            if work[P]
                mask = rules[i]
                knock = (mask and &h400) <> 0
                j = 0
                while not knock and j < 10
                    if mirrored then Jp = mir[j] else Jp = j
                    if (mask and Bit(j)) <> 0 and standing[Jp] and not work[Jp]
                        blocked = false
                        for k = 0 to 9
                            if mirrored then Kp = mir[k] else Kp = k
                            if work[Kp] and (mask and Bit(16 + k)) <> 0 then blocked = true
                        end for
                        if not blocked then knock = true
                    end if
                    j = j + 1
                end while
                if knock
                    work[P] = false
                    falls[P] = true
                    count = count + 1
                end if
            end if
        end for
        if count = before then exit for
    end for
    return falls
end function

' ---------------------------------------------------------------------------
' The ball's roll, step by step (one step = one engine tick; the original
' asks for 20ms). Returns an array of steps:
'   { x, y, size, gutter, newGutter, rightOn, rx, ry, rsize }
' Left view: starts at (160, 500) and moves up (16 - size) px per step, the
' size frame growing (ball shrinking) at depth thresholds. x follows the aim.
' Once it reaches y <= 266 the close-up ball is placed from it: the left
' ball's progress over y 266..212 maps to close-up y 530..168, and its
' position across the left lane maps across the close-up lane.
' The roll ends when y drops below 212.
' ---------------------------------------------------------------------------
function Ball_LeftSizes() as object
    return ["Ball100", "Ball90", "Ball80", "Ball70", "Ball60", "Ball50", "Ball40", "Ball30", "Ball20", "Ball10", "Ball00", "Ball-10"]
end function

function Ball_RightSizes() as object
    return ["Ball120", "Ball110", "Ball100", "Ball90"]
end function

function Ball_Simulate(state as integer) as object
    thresholds = [25, 40, 51, 60, 68, 75, 80, 84, 87, 90, 93, 1000]
    aim = Aim_Value(state)
    y = 500
    f = 0
    gutter = 0      ' -1 left gutter, 1 right gutter
    steps = []
    while y >= 212
        d = Idiv((500 - y) * 100, 288)
        newGutter = false
        if gutter = -1
            x = LineX(y, 0, 480, 126, 220)
        else if gutter = 1
            x = LineX(y, 320, 480, 194, 220)
        else
            x = 160 + Idiv(aim * d, 60)
            if d <= 96
                if x <= LineX(y, 24, 480, 130, 220)
                    gutter = -1
                    newGutter = true
                    x = LineX(y, 0, 480, 126, 220)
                else if x >= LineX(y, 296, 480, 190, 220)
                    gutter = 1
                    newGutter = true
                    x = LineX(y, 320, 480, 194, 220)
                end if
            end if
        end if
        st = { x: x, y: y, size: f, gutter: gutter, newGutter: newGutter, rightOn: false }
        if y <= 266
            p = Idiv((y - 266) * 100, -54)
            lx = LineX(y, 24, 480, 130, 220)
            rx = LineX(y, 296, 480, 190, 220)
            u = Idiv((x - lx) * 100, rx - lx)
            ry = 530 + Idiv(p * -362, 100)
            if gutter = -1
                rxPos = LineX(ry, 170, 480, 356, 195)
            else if gutter = 1
                rxPos = LineX(ry, 790, 480, 604, 195)
            else
                a = LineX(ry, 232, 480, 384, 195)
                b = LineX(ry, 728, 480, 576, 195)
                rxPos = a + Idiv((b - a) * u, 100)
            end if
            rs = 0
            if p >= 75
                rs = 3
            else if p >= 50
                rs = 2
            else if p >= 25
                rs = 1
            end if
            st.rightOn = true
            st.rx = rxPos
            st.ry = ry
            st.rsize = rs
        end if
        while thresholds[f] <= d
            f = f + 1
        end while
        st.size = f
        steps.push(st)
        y = y - (16 - f)
    end while
    return steps
end function
