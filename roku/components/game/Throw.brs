' ---------------------------------------------------------------------------
' Throw maths: aim sweep, the ball's path down the lane, and which elves fall.
' Pure logic (no SceneGraph), unit-tested off-device in tests/throw_test.brs.
'
' "Lane units": 0 = middle of the lane, +-1 = the lane edges (gutters beyond).
' Depth is `z`: 1 where the ball enters at the bottom of the screen, growing
' down the lane. Screen y in the left view = horizonY + (startY - horizonY) / z,
' which matches the perspective of the original lane art (its half-width is
' slope * (y - horizonY) on the 640x480 screen).
' ---------------------------------------------------------------------------

function Lane() as object
    return {
        horizonY: 160.6      ' where the lane edges would meet
        slope: 0.52          ' lane half-width in px per px below the horizon
        startY: 510.0        ' ball enters here (layout.json LeftBall y)
        cx: 160.0            ' lane centre x in the left view
        endZ: 6.2            ' the ball is gone into the tunnel after this
        closeUpEnterY: 260.0 ' the ball rolls into the close-up (right view) when
                             ' the left view's ball reaches this y, just short
                             ' of the elves

        ' Aim arrows: a row across the lane just under the centre "xMarker".
        ' Measured from a screenshot of the original: 15 arrows, 12px apart.
        arrowY: 386.0
        arrowCount: 15
        arrowSpacing: 12.0
        reach: 0.95          ' outermost arrow aims this far out (lane units) at the elves

        ' Elf formation in the left view (measured from the original): feet y
        ' of the back row and the step between rows
        backRowY: 225.5
        rowStepY: 7.0
        pinStep: 0.21        ' lane units between neighbouring slots (half-spacings)

        ballSize: 0.4        ' ball diameter, lane units
        hitRadius: 0.31      ' ball centre within this of an elf = direct hit
        knockTol: 0.12       ' how close behind-diagonal an elf must be to get knocked
        chance: 0.7          ' chance a falling elf takes down one behind it
        jitter: 0.04         ' random wobble on each throw, lane units
    }
end function

function Lane_ZAtY(L as object, y as float) as float
    return (L.startY - L.horizonY) / (y - L.horizonY)
end function

function Lane_YAtZ(L as object, z as float) as float
    return L.horizonY + (L.startY - L.horizonY) / z
end function

function Lane_HalfW(L as object, y as float) as float
    return L.slope * (y - L.horizonY)
end function

' Left-view screen point for lane position x at depth z
function Lane_Screen(L as object, x as float, z as float) as object
    y = Lane_YAtZ(L, z)
    return { x: L.cx + x * Lane_HalfW(L, y), y: y, halfW: Lane_HalfW(L, y) }
end function

' ---------------------------------------------------------------------------
' Aim sweep: 2N-1 stops, on each arrow and between each pair. Matches the
' original's code: a position 0..1400 (arrow i at 100*i) moves 50 per tick
' and bounces at the ends; stop = position / 50. Each arrow shows yellow at
' distance 0, half-lit at distance 50, off otherwise - so during the sweep
' you see arrow, half-lit pair, next arrow, and so on.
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

' Arrow centre x in the left view
function Aim_ArrowX(L as object, index as integer) as float
    return L.cx + (index - (L.arrowCount - 1) / 2) * L.arrowSpacing
end function

' ---------------------------------------------------------------------------
' Ball path: a straight line in lane space that crosses the arrow row at the
' aimed spot and reaches the elves at a proportional offset (centre = head-on,
' outermost stops = gutter). x(z) = x0 + (z - 1) * dx
' ---------------------------------------------------------------------------
function Throw_Plan(L as object, state as integer, wobble as float) as object
    half = (L.arrowCount - 1) / 2
    c = state / 2 - half                 ' arrows from centre, -half..half
    a = c * L.arrowSpacing / Lane_HalfW(L, L.arrowY)
    target = c / half * L.reach + wobble
    zA = Lane_ZAtY(L, L.arrowY)
    zF = Lane_ZAtY(L, Throw_RowY(L, 3))
    dx = (target - a) / (zF - zA)
    x0 = a - (zA - 1) * dx
    plan = { x0: x0, dx: dx, gutterZ: invalid, gutterSide: 0 }
    ' where (if anywhere) the ball drops into a gutter
    for each side in [1, -1]
        if dx * side > 0.0001
            z = 1 + (side * 1.0 - x0) / dx
            if z >= 1 and z < L.endZ and (plan.gutterZ = invalid or z < plan.gutterZ)
                plan.gutterZ = z
                plan.gutterSide = side
            end if
        end if
    end for
    if Abs(x0) >= 1
        plan.gutterZ = 1.0
        plan.gutterSide = Sgn(x0)
    end if
    return plan
end function

' Ball lane position at depth z (rides the gutter once it's in)
function Throw_X(L as object, plan as object, z as float) as float
    if plan.gutterZ <> invalid and z >= plan.gutterZ then return plan.gutterSide * 1.12
    return plan.x0 + (z - 1) * plan.dx
end function

function Throw_InGutter(plan as object, z as float) as boolean
    return plan.gutterZ <> invalid and z >= plan.gutterZ
end function

' Feet y of a formation row in the left view (0 = back row, 3 = front)
function Throw_RowY(L as object, row as integer) as float
    return L.backRowY + row * L.rowStepY
end function

' The 10 elves in pin order (back row to front, matching PinRows()):
' lane x, depth z and row
function Throw_Pins(L as object) as object
    rows = [[-3, -1, 1, 3], [-2, 0, 2], [-1, 1], [0]]
    pins = []
    for r = 0 to 3
        for each slot in rows[r]
            pins.push({ x: slot * L.pinStep, z: Lane_ZAtY(L, Throw_RowY(L, r)), row: r })
        end for
    end for
    return pins
end function

' Which standing elves fall, and when. Returns an array of
'   { pin, z, delay, direct }   (z = where the ball is when it starts;
'                                delay = extra seconds for knock-on falls)
' `standing` is an array of 10 booleans. Randomness: L.chance per knock-on.
function Throw_Resolve(L as object, plan as object, standing as object) as object
    pins = Throw_Pins(L)
    down = []
    for i = 0 to 9
        down.push(false)
    end for
    falls = []

    ' Direct hits: the ball's centre passes within hitRadius of an elf
    for i = 9 to 0 step -1   ' front to back
        p = pins[i]
        if standing[i] and not Throw_InGutter(plan, p.z)
            xb = Throw_X(L, plan, p.z)
            if Abs(p.x - xb) < L.hitRadius
                down[i] = true
                falls.push({ pin: i, z: p.z, delay: 0.0, direct: true, push: p.x - xb })
            end if
        end if
    end for

    ' Knock-ons: a falling elf is pushed away from the ball's line and can
    ' take out elves diagonally behind it
    q = 0
    while q < falls.count()
        f = falls[q]
        p = pins[f.pin]
        if f.push > 0.02
            dir = 1
        else if f.push < -0.02
            dir = -1
        else if Rnd(0) < 0.5
            dir = -1
        else
            dir = 1
        end if
        for j = 0 to 9
            b = pins[j]
            rowsBack = p.row - b.row
            if standing[j] and not down[j] and rowsBack >= 1 and rowsBack <= 2
                aimX = p.x + dir * L.pinStep * rowsBack
                if Abs(b.x - aimX) < L.knockTol and Rnd(0) <= L.chance
                    down[j] = true
                    falls.push({ pin: j, z: b.z, delay: f.delay + 0.12 * rowsBack, direct: false, push: dir * 1.0 })
                end if
            end if
        end for
        q = q + 1
    end while
    return falls
end function

' The original's pre-drawn ball sizes: [diameter px, image]
function Ball_Sizes() as object
    return [[14, "Ball-10"], [16, "Ball00"], [18, "Ball10"], [20, "Ball20"], [22, "Ball30"], [24, "Ball40"], [28, "Ball50"], [32, "Ball60"], [38, "Ball70"], [42, "Ball80"], [48, "Ball90"], [56, "Ball100"], [68, "Ball110"], [80, "Ball120"]]
end function

' Ball sprite for a diameter in pixels
function Ball_Sprite(diameter as float) as string
    sizes = Ball_Sizes()
    best = sizes[0]
    for each s in sizes
        if Abs(s[0] - diameter) < Abs(best[0] - diameter) then best = s
    end for
    return best[1]
end function

' ---------------------------------------------------------------------------
' Close-up (right view) camera. It sits near the elves, so it has its own
' perspective: ground y = H + K / (z - c). Fitted so the ball's ground point
' passes the front and back elf rows at their feet, and comes up from the
' bottom (enterY) at enterZ.
' ---------------------------------------------------------------------------
function CloseUp_Fit(zFront as float, zBack as float, frontY as float, backY as float, enterZ as float, enterY as float) as object
    lo = 0.0
    hi = enterZ - 0.001
    for i = 1 to 60
        c = (lo + hi) / 2
        K = (frontY - backY) / (1 / (zFront - c) - 1 / (zBack - c))
        H = frontY - K / (zFront - c)
        if H + K / (enterZ - c) < enterY then lo = c else hi = c
    end for
    c = (lo + hi) / 2
    K = (frontY - backY) / (1 / (zFront - c) - 1 / (zBack - c))
    return { c: c, H: frontY - K / (zFront - c), K: K, zFront: zFront, enterZ: enterZ }
end function

function CloseUp_Y(cam as object, z as float) as float
    return cam.H + cam.K / (z - cam.c)
end function

' Ball diameter in the close-up. The original draws every elf row the same
' size, so the ball shrinks only gently with distance.
function CloseUp_BallSize(cam as object, z as float, frontSize as float) as float
    return frontSize * ((cam.zFront - cam.c) / (z - cam.c)) ^ 0.35
end function
