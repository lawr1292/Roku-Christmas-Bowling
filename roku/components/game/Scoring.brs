' ---------------------------------------------------------------------------
' Ten-pin scoring for 1-8 players. Pure logic, no SceneGraph nodes, so it can
' be unit-tested off-device (see tests/).
'
' Rotation is standard league style: each player bowls a full frame, then
' play passes to the next player. After the last player, the frame advances.
' ---------------------------------------------------------------------------

function Bowling_NewGame(numPlayers as integer) as object
    players = []
    for i = 0 to numPlayers - 1
        players.push({ rolls: [] })
    end for
    return {
        players: players
        current: 0       ' index of player now bowling
        frame: 0         ' 0..9
        ball: 0          ' ball number within the current frame (0..2)
        standing: 10     ' elves still standing
        over: false
    }
end function

' Record a ball that knocked down `pins` elves. Returns what the screen should
' do next:
'   resetPins  - put all 10 elves back up
'   frameDone  - this player's frame is finished
'   nextPlayer - play passed to another player (new Santa)
'   gameOver   - everyone has finished frame 10
function Bowling_Roll(game as object, pins as integer) as object
    result = { resetPins: false, frameDone: false, nextPlayer: false, gameOver: false }
    if game.over then return result
    if pins < 0 then pins = 0
    if pins > game.standing then pins = game.standing

    game.players[game.current].rolls.push(pins)
    game.standing = game.standing - pins
    game.ball = game.ball + 1

    if game.frame < 9
        if game.standing = 0 or game.ball = 2 then result.frameDone = true
    else
        ' Tenth frame: up to three balls; pins reset after a strike or spare
        rolls = game.players[game.current].rolls
        n = rolls.count()
        if game.ball = 1
            if game.standing = 0
                game.standing = 10
                result.resetPins = true
            end if
        else if game.ball = 2
            first = rolls[n - 2]
            if first = 10 or first + pins = 10
                ' earned a third ball
                if game.standing = 0
                    game.standing = 10
                    result.resetPins = true
                end if
            else
                result.frameDone = true
            end if
        else
            result.frameDone = true
        end if
    end if

    if result.frameDone
        game.ball = 0
        game.standing = 10
        result.resetPins = true
        prev = game.current
        game.current = game.current + 1
        if game.current >= game.players.count()
            game.current = 0
            game.frame = game.frame + 1
        end if
        if game.frame > 9
            game.over = true
            game.frame = 9
            game.current = prev
            result.gameOver = true
        else
            result.nextPlayer = (game.current <> prev)
        end if
    end if
    return result
end function

' Scorecard for one player's rolls: an array of 10 frames, each
'   { marks: [up to 3 strings: "X", "/", "-", or a digit], total: integer or invalid }
' `total` is the running total, left invalid until bonus balls are known.
function Bowling_FrameScores(rolls as object) as object
    frames = []
    i = 0
    running = 0
    n = rolls.count()
    for f = 0 to 9
        fr = { marks: [], total: invalid }
        if i >= n
            ' not bowled yet
        else if f < 9
            if rolls[i] = 10
                fr.marks.push("X")
                if i + 2 < n
                    running = running + 10 + rolls[i + 1] + rolls[i + 2]
                    fr.total = running
                end if
                i = i + 1
            else
                fr.marks.push(Bowling_Mark(rolls[i]))
                if i + 1 < n
                    if rolls[i] + rolls[i + 1] = 10
                        fr.marks.push("/")
                        if i + 2 < n
                            running = running + 10 + rolls[i + 2]
                            fr.total = running
                        end if
                    else
                        fr.marks.push(Bowling_Mark(rolls[i + 1]))
                        running = running + rolls[i] + rolls[i + 1]
                        fr.total = running
                    end if
                end if
                i = i + 2
            end if
        else
            ' Tenth frame: marks are relative to the pins set up for each ball
            balls = []
            for j = i to n - 1
                balls.push(rolls[j])
            end for
            setupFresh = true
            prev = 0
            for b = 0 to balls.count() - 1
                v = balls[b]
                if setupFresh and v = 10
                    fr.marks.push("X")
                    setupFresh = true
                else if not setupFresh and prev + v = 10
                    fr.marks.push("/")
                    setupFresh = true
                else
                    fr.marks.push(Bowling_Mark(v))
                    setupFresh = not setupFresh
                end if
                prev = v
            end for
            complete = false
            if balls.count() = 3 then complete = true
            if balls.count() = 2 and balls[0] + balls[1] < 10 then complete = true
            if complete
                for each v in balls
                    running = running + v
                end for
                fr.total = running
            end if
        end if
        frames.push(fr)
    end for
    return frames
end function

function Bowling_Mark(pins as integer) as string
    if pins = 0 then return "-"
    return pins.toStr()
end function

' Final standings: array of { player: index, total } sorted best first.
' Uses each player's last known running total.
function Bowling_Standings(game as object) as object
    list = []
    for p = 0 to game.players.count() - 1
        total = 0
        for each fr in Bowling_FrameScores(game.players[p].rolls)
            if fr.total <> invalid then total = fr.total
        end for
        list.push({ player: p, total: total })
    end for
    list.sortBy("total", "r")
    return list
end function
