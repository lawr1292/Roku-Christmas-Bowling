' ---------------------------------------------------------------------------
' The per-frame gags (phase 4b), from the original's code (see
' tools/reverse/NOTES.md, "Gags"). On a frame's first ball every elf starts
' the activity Gag_Activity gave it:
'   2  holds up a sign (frames flip every 400 ms)
'   3  "Hey Santa!": all turn round and slap their backsides
'   4  "Baby": all dance; the front elf sings every second dance
'   5  "Fewer": the front elf says it over and over, the others mouth along
'   6  the special elf: when the rods let go, its head goes up with them
'   7  the front elf farts; the others laugh and hold their noses
' Each step waits a while and then runs the next one, as the original's
' sprite timers do. Steps belong to one elf; they are dropped when that elf
' is knocked down or picked up (its generation number changes).
' ---------------------------------------------------------------------------

' The original's animation scripts used here: [frame, dx, dy, ms] steps,
' moves relative to the step before
function GagScripts() as object
    return {
        ' body anim 5: dance step
        dance: [[4, 0, 0, 250], [0, 0, 0, 250], [5, 0, 0, 250], [0, 0, 0, 250], [4, 0, 0, 250], [0, 0, 0, 250], [5, 0, 0, 250], [0, 0, 0, 250]]
        ' arms anim 0: dance arms
        danceArms: [[5, 0, 0, 250], [4, 0, 0, 250], [5, 0, 0, 250], [4, 0, 0, 250], [5, 0, 0, 250], [4, 0, 0, 250], [5, 0, 0, 250], [4, 0, 0, 250]]
        ' body anim 6: little hop
        hop: [[4, 0, -16, 30], [5, 0, -12, 30], [4, 0, -8, 30], [5, 0, -4, 30], [4, 0, 0, 30], [5, 0, 4, 30], [4, 0, 8, 30], [5, 0, 12, 30], [0, 0, 16, 30]]
        ' rod-with-head anim 0: bounce
        rodBounce: [[1, 0, -4, 50], [1, 0, -4, 50], [1, 0, 4, 50], [1, 0, 4, 50], [1, 0, 0, 200]]
        ' rod-with-head anim 1: last bounce, then up and away
        rodAway: [[1, 0, -4, 50], [1, 0, -4, 50], [1, 0, 0, 200]]
        rodAwayRise: 24      ' then 24 steps of 12 px every 30 ms
        rodAwayStep: 12
        rodAwayMs: 30
    }
end function

function GagTimes() as object
    return {
        startMs: 600         ' activities 3, 4, 5, 7 start this long after setup
        signStartMs: 400
        signFlipMs: 400
        talkMs: 160          ' mouth open/shut
        heyTurnMs: 1000
        turnMs: 700
        slapMs: 150
        slapGapMs: [1000, 1600]
        daddyMs: [3000, 4500]
        fewerMs: 2300
        fewerMouthMs: 1850
        fewerMouthGapMs: 100
        fartFaceMs: 450
        fartHopMs: 1000
        fartHeardMs: 1200
        fartLaughMs: 1000
        laughMs: 560
        laughTalkMs: 100
        noseMs: [250, 1450]
        neckMs: 170          ' bloody neck frames flip
    }
end function

sub resetGags()
    m.gagJobs = []
    m.elfGen = []
    m.headless = []
    for i = 0 to 9
        m.elfGen.push(0)
        m.headless.push(false)
    end for
    m.slapDeadline = 0
    m.slapCount = 0
    ' taunts (0x412740 / 0x4125f0 at game start)
    m.tauntOnce1b = false
    m.taunt2Count = 0
    m.taunt2Used = [false, false]
    m.tauntedThisBall = false
    m.aiming = false
    m.tauntCheckAt = -1
end sub

' Anything this elf was doing on a timer stops
sub gagForget(i as integer)
    m.elfGen[i] = m.elfGen[i] + 1
end sub

sub gagLater(i as integer, ms as integer, action as string)
    m.gagJobs.push({ at: nowSec() + ms / 1000.0, elf: i, gen: m.elfGen[i], action: action })
end sub

' Plays a voice with this elf's mouth moving until it ends
sub elfSpeak(i as integer, name as string, talkMs as integer)
    playSound(name)
    info = soundInfo(name)
    lenMs = 1000
    if info <> invalid and info.ms <> invalid then lenMs = info.ms
    elfTalk(i, talkMs, lenMs)
end sub

' Mouth opens and shuts every `ms` (0 = the original's 160) for `forMs`
' (-1 = until elfStopTalk)
sub elfTalk(i as integer, ms as integer, forMs as integer)
    if ms = 0 then ms = GagTimes().talkMs
    t = nowSec()
    untilT = -1
    if forMs >= 0 then untilT = t + forMs / 1000.0
    m.elfState[i].talk = { t0: t, ms: ms, until: untilT }
end sub

sub elfStopTalk(i as integer)
    st = m.elfState[i]
    if st.talk = invalid then return
    st.talk = invalid
    elfMouth(i, false)
end sub

' The open mouth, only over the plain face
sub elfMouth(i as integer, open as boolean)
    show = open and m.leftElves[i].head.cur = 0 and m.leftElves[i].head.g.visible
    m.leftElves[i].mouth.visible = show
    m.rightElves[i].mouth.visible = show
end sub

' Runs a [frame, dx, dy, ms] script on one layer; `done` runs when it ends
sub elfScript(i as integer, layerName as string, steps as object, done as string)
    m.elfState[i].scripts[layerName] = { steps: steps, t0: nowSec(), idx: -1, done: done, gen: m.elfGen[i] }
end sub

' Flips one layer between `count` frames from `first` every `ms`
sub elfCycle(i as integer, layerName as string, first as integer, count as integer, ms as integer)
    m.elfState[i].cycles[layerName] = { first: first, count: count, ms: ms, t0: nowSec() }
end sub

' ---------------------------------------------------------------------------
' Starting a frame's gags (the original's 0x414024), first ball only
' ---------------------------------------------------------------------------
sub gagStart(i as integer)
    tm = GagTimes()
    a = m.elfState[i].activity
    if a = 2
        elfFrame(i, "arms", 0)
        gagLater(i, tm.signStartMs, "sign")
    else if a = 3
        elfFrame(i, "arms", 0)
        gagLater(i, tm.startMs, "hey")
    else if a = 4
        elfFrame(i, "arms", 0)
        gagLater(i, tm.startMs, "baby")
    else if a = 5
        elfFrame(i, "arms", 0)
        gagLater(i, tm.startMs, "fewer")
    else if a = 7
        elfFrame(i, "arms", 0)
        gagLater(i, tm.startMs, "fart")
    end if
end sub

' ---------------------------------------------------------------------------
' The steps
' ---------------------------------------------------------------------------
sub runGag(i as integer, action as string)
    tm = GagTimes()
    sc = GagScripts()
    st = m.elfState[i]
    if action = "sign"
        ' 0x4137d0: the sign for this frame's gag type
        elfCycle(i, "arms", 8 + 2 * m.roles.gagType, 2, tm.signFlipMs)

    ' --- Hey Santa (0x413b4c and on) ---
    else if action = "hey"
        if i = 9 then elfSpeak(i, "HeySanta", 100)
        gagLater(i, tm.heyTurnMs, "heyTurn")
    else if action = "heyTurn"
        elfStopTalk(i)
        elfFrame(i, "head", 3)
        elfFrame(i, "body", 2)
        gagLater(i, tm.turnMs, "heyBend")
    else if action = "heyBend"
        m.slapDeadline = nowSec() + randRange(tm.daddyMs[0], tm.daddyMs[1]) / 1000.0
        m.slapCount = 0
        elfFrame(i, "arms", 14)
        elfFrame(i, "body", 2)
        gagLater(i, tm.turnMs, "slapReady")
    else if action = "slapReady"
        elfFrame(i, "arms", 14)
        elfFrame(i, "body", 3)
        gagLater(i, tm.slapMs, "slapBack")
    else if action = "slapBack"
        elfFrame(i, "arms", 0)
        elfFrame(i, "body", 3)
        gagLater(i, tm.slapMs, "slap")
    else if action = "slap"
        if m.slapCount = 0 and i = 9 then elfSpeak(i, "ElvesLaugh", 100)
        elfFrame(i, "arms", 14)
        elfFrame(i, "body", 3)
        if nowSec() >= m.slapDeadline
            playSound("whosyrdaddy")
            m.slapDeadline = nowSec() + randRange(tm.daddyMs[0], tm.daddyMs[1]) / 1000.0
        else
            playSound("SlapAss")
        end if
        gagLater(i, tm.slapMs, "slapDone")
    else if action = "slapDone"
        elfFrame(i, "arms", 0)
        elfFrame(i, "body", 3)
        m.slapCount = m.slapCount + 1
        gagLater(i, randRange(tm.slapGapMs[0], tm.slapGapMs[1]), "slapReady")

    ' --- Baby (0x413e40, looped by 0x413de4) ---
    else if action = "baby"
        if i = 9
            elfSpeak(i, "elfbaby", 100)
        else
            elfTalk(i, 0, -1)
            gagLater(i, 1000, "shush")
        end if
        elfScript(i, "body", sc.dance, "")
        elfScript(i, "arms", sc.danceArms, "babyDance")
    else if action = "babyDance"
        ' 0x413de4: one more dance without the song, then 0x413e40 again
        elfScript(i, "body", sc.dance, "")
        elfScript(i, "arms", sc.danceArms, "baby")
    else if action = "shush"
        elfStopTalk(i)

    ' --- Fewer (0x413f20 / 0x413ee4) ---
    else if action = "fewer"
        if i = 9
            elfSpeak(i, "fewer", 100)
            gagLater(i, tm.fewerMs, "fewer")
        else if st.activity <> 2
            elfTalk(i, 0, -1)
            gagLater(i, tm.fewerMouthMs, "fewerShush")
        end if
    else if action = "fewerShush"
        elfStopTalk(i)
        gagLater(i, tm.fewerMouthGapMs, "fewer")

    ' --- Fart (0x413d64 and on) ---
    else if action = "fart"
        if i = m.roles.fart
            playSound("fart")
            elfFrame(i, "head", 7)
            gagLater(i, tm.fartFaceMs, "fartHop")
        else
            gagLater(i, tm.fartHeardMs, "fartHeard")
        end if
    else if action = "fartHop"
        elfFrame(i, "head", 2)
        elfScript(i, "body", sc.hop, "")
        gagLater(i, tm.fartHopMs, "blush")
    else if action = "blush"
        elfFrame(i, "head", 6)
    else if action = "fartHeard"
        if i = m.roles.fartPartner then elfSpeak(i, "ElliotFarted", 100)
        gagLater(i, tm.fartLaughMs, "fartLaugh")
    else if action = "fartLaugh"
        if i = m.roles.fartPartner
            elfSpeak(i, "ElvesLaugh", 100)
        else
            elfTalk(i, tm.laughTalkMs, -1)
        end if
        gagLater(i, tm.laughMs, "laughDone")
    else if action = "laughDone"
        elfStopTalk(i)
        gagLater(i, randRange(tm.noseMs[0], tm.noseMs[1]), "nose")
    else if action = "nose"
        if i <> m.roles.fart then elfFrame(i, "arms", 15)

    ' --- taunts (0x4124a4) ---
    else if action = "taunt1b"
        elfSpeak(i, "taunt1b", 100)
    else if action = "gutterTaunt"
        elfSpeak(i, "gutterball2b", 0)
    end if
end sub

' ---------------------------------------------------------------------------
' The special elf (activity 6). When the rods let go after a frame's fresh
' rack, its rod takes the head with it: bounce, bounce, bounce, pop, and up
' and away, leaving a bloody neck (the original's 0x4158d8 / 0x415848). If
' it is still standing for the second ball, the rods let go of it with the
' head still on (0x41523c).
' Returns true if this elf's rod is doing that instead of rising normally.
' ---------------------------------------------------------------------------
function gagRodsLetGo(i as integer) as boolean
    if m.elfState[i].activity <> 6 then return false
    if m.firstBall
        elfHeadless(i)
        m.headPop = { elf: i, bounces: 0 }
        rodHeadScript(i, GagScripts().rodBounce, "bounce")
        playSound("bounce")
        return true
    end if
    ' second ball: the head is still on its rod
    elfHeadless(i)
    rodShowHead(i, true)
    return false
end function

sub elfHeadless(i as integer)
    m.headless[i] = true
    elfStopTalk(i)
    elfCycle(i, "head", 4, 2, GagTimes().neckMs)
end sub

sub rodShowHead(i as integer, show as boolean)
    for each e in [m.leftElves[i], m.rightElves[i]]
        e.rodHead.translation = e.rod.translation
        e.rodHead.visible = show and e.rod.visible
        if show then e.rod.visible = false
    end for
end sub

' The rod with the head runs a script from where the rod is now
sub rodHeadScript(i as integer, steps as object, done as string)
    for each e in [m.leftElves[i], m.rightElves[i]]
        e.rodHead.translation = e.rod.translation
        e.rodHead.visible = true
        e.rod.visible = false
    end for
    m.rodScript = { elf: i, steps: steps, t0: nowSec(), idx: -1, done: done, dy: 0, baseY: m.rightElves[i].rod.translation[1], leftBaseY: m.leftElves[i].rod.translation[1] }
end sub

sub rodScriptTick()
    rs = m.rodScript
    if rs = invalid then return
    elapsed = (nowSec() - rs.t0) * 1000
    acc = 0
    k = 0
    for k = 0 to rs.steps.count() - 1
        if elapsed < acc + rs.steps[k][3] then exit for
        acc = acc + rs.steps[k][3]
    end for
    while rs.idx < k and rs.idx < rs.steps.count() - 1
        rs.idx = rs.idx + 1
        rs.dy = rs.dy + rs.steps[rs.idx][2]
    end while
    re = m.rightElves[rs.elf]
    le = m.leftElves[rs.elf]
    re.rodHead.translation = [re.rodHead.translation[0], rs.baseY + rs.dy * re.scale]
    le.rodHead.translation = [le.rodHead.translation[0], rs.leftBaseY + rs.dy * le.scale]
    if k < rs.steps.count() then return
    m.rodScript = invalid
    if rs.done = "bounce"
        ' 0x415848: two more bounces, then the pop
        hp = m.headPop
        hp.bounces = hp.bounces + 1
        if hp.bounces <= 2
            rodHeadScript(rs.elf, GagScripts().rodBounce, "bounce")
            playSound("bounce")
        else
            sc = GagScripts()
            steps = []
            for each s in sc.rodAway
                steps.push(s)
            end for
            for n = 1 to sc.rodAwayRise
                steps.push([1, 0, -sc.rodAwayStep, sc.rodAwayMs])
            end for
            rodHeadScript(rs.elf, steps, "gone")
            playSound("HeadPop")
        end if
    else if rs.done = "gone"
        re.rodHead.visible = false
        le.rodHead.visible = false
        m.headPop = invalid
    end if
end sub

' ---------------------------------------------------------------------------
' Every tick: due steps, scripts, cycles, mouths
' ---------------------------------------------------------------------------
sub gagsTick()
    t = nowSec()
    if m.gagJobs.count() > 0
        due = []
        keep = []
        for each j in m.gagJobs
            if t >= j.at then due.push(j) else keep.push(j)
        end for
        m.gagJobs = keep
        for each j in due
            if j.gen = m.elfGen[j.elf] then runGag(j.elf, j.action)
        end for
    end if
    rodScriptTick()
    for i = 0 to 9
        st = m.elfState[i]
        for each layerName in st.scripts.keys()
            scriptTick(i, layerName, st.scripts[layerName], t)
        end for
        for each layerName in st.cycles
            cy = st.cycles[layerName]
            n = Int((t - cy.t0) * 1000 / cy.ms) mod cy.count
            elfFrame(i, layerName, cy.first + n)
        end for
        if st.talk <> invalid
            if st.talk.until > 0 and t >= st.talk.until
                elfStopTalk(i)
            else
                elfMouth(i, Int((t - st.talk.t0) * 1000 / st.talk.ms) mod 2 = 1)
            end if
        end if
    end for
end sub

sub scriptTick(i as integer, layerName as string, s as object, t as float)
    if s.gen <> m.elfGen[i]
        m.elfState[i].scripts.delete(layerName)
        return
    end if
    elapsed = (t - s.t0) * 1000
    acc = 0
    k = 0
    for k = 0 to s.steps.count() - 1
        if elapsed < acc + s.steps[k][3] then exit for
        acc = acc + s.steps[k][3]
    end for
    st = m.elfState[i]
    while s.idx < k and s.idx < s.steps.count() - 1
        s.idx = s.idx + 1
        stp = s.steps[s.idx]
        elfFrame(i, layerName, stp[0])
        if stp[1] <> 0 or stp[2] <> 0
            st.gx = st.gx + stp[1]
            st.gy = st.gy + stp[2]
            elfOffset(i, st.jx + st.gx, st.gy)
        end if
    end while
    if k >= s.steps.count()
        st.scripts.delete(layerName)
        if s.done <> "" then runGag(i, s.done)
    end if
end sub

' ---------------------------------------------------------------------------
' Taunts. The front-most standing elf (from elf 9 down, never the special
' elf) mouths off on a frame's second ball:
'   - after the roll (0x4124f8): GutterBall2b after a gutter ball, every
'     time; otherwise Taunt1b, once a game. 1200 ms after the roll (800 for
'     the gutter one); Santa waits that + 1500 ms longer
'   - while you take your time aiming (0x412768 -> 0x4126f8 -> 0x412618):
'     5 s into the aim, Taunt2b or Taunt3b, each once a game
' Only one taunt per ball.
' ---------------------------------------------------------------------------
function tauntElf() as integer
    for i = 9 to 0 step -1
        if m.standing[i] and m.elfState[i].activity <> 6 then return i
    end for
    return -1
end function

' Returns the extra delay (ms) before Santa reacts
function tauntAfterRoll() as integer
    if m.firstBall or m.tauntedThisBall then return 0
    k = 0
    if m.gutterSeen then k = 1
    if k = 0 and m.tauntOnce1b then return 0
    i = tauntElf()
    if i < 0 then return 0
    if k = 0 then m.tauntOnce1b = true
    m.tauntedThisBall = true
    delayMs = 1200 - 400 * k
    if k = 0 then gagLater(i, delayMs, "taunt1b") else gagLater(i, delayMs, "gutterTaunt")
    return delayMs + 1500
end function

' The rods are up after a set-down: the aim clock starts
sub tauntBallStart()
    m.aiming = true
    m.aimT0 = nowSec()
    m.tauntCheckAt = -1
    if not m.firstBall then m.tauntCheckAt = m.aimT0 + 1.0
end sub

sub tauntTick()
    if m.tauntCheckAt < 0 or nowSec() < m.tauntCheckAt then return
    m.tauntCheckAt = -1
    if not m.aiming then return
    if nowSec() - m.aimT0 >= 5.0
        tauntWhileAiming()
    else
        m.tauntCheckAt = nowSec() + 1.0
    end if
end sub

sub tauntWhileAiming()
    if m.taunt2Count >= 2 then return
    i = tauntElf()
    if i < 0 then return
    k = Rnd(2) - 1
    while m.taunt2Used[k]
        k = (k + 1) mod 2
    end while
    m.taunt2Used[k] = true
    m.taunt2Count = m.taunt2Count + 1
    if k = 0 then elfSpeak(i, "taunt2b", 100) else elfSpeak(i, "taunt3b", 100)
    m.tauntedThisBall = true
end sub
