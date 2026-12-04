sub init()
    m.image = m.top.findNode("image")
    m.stage = m.top.findNode("stage")
    m.imageInfo = m.top.findNode("imageInfo")
    m.soundInfo = m.top.findNode("soundInfo")
    m.sfx = m.top.findNode("sfx")
    m.sfx.observeField("loadStatus", "onSoundLoad")
    m.pendingPlay = false
    m.whiteBackdrop = false

    m.images = []
    m.sounds = []
    m.assets = ParseJson(ReadAsciiFile("pkg:/assets.json"))
    if m.assets = invalid
        m.imageInfo.text = "assets.json missing - run tools/build.py --exe elfbowl.exe"
        return
    end if
    m.images = sortedKeys(m.assets.images)
    m.sounds = sortedKeys(m.assets.sounds)

    ' Start on the logo if it's there
    m.imgIndex = 0
    for i = 0 to m.images.count() - 1
        if m.images[i] = "BowlingLogo" then m.imgIndex = i
    end for
    m.sndIndex = 0
    for i = 0 to m.sounds.count() - 1
        if m.sounds[i] = "HoHoHo" then m.sndIndex = i
    end for

    showImage()
    selectSound()
    m.top.setFocus(true)
end sub

function sortedKeys(aa as object) as object
    keys = []
    for each k in aa
        keys.push(k)
    end for
    keys.sort("i")
    return keys
end function

sub showImage()
    if m.images.count() = 0 then return
    name = m.images[m.imgIndex]
    info = m.assets.images[name]
    ' Show at 1.5x - the same scale the full game will use (640x480 -> 960x720)
    w = info.w * 1.5
    h = info.h * 1.5
    if w > 960 then
        h = h * 960 / w
        w = 960
    end if
    if h > 560 then
        w = w * 560 / h
        h = 560
    end if
    m.image.width = w
    m.image.height = h
    m.image.translation = [640 - w / 2, 330 - h / 2]
    m.image.uri = info.file

    flags = ""
    if info.transparent then flags = flags + "  transparent"
    if info.quarter_copy then flags = flags + "  #4"
    if info.percent_flag then flags = flags + "  %"
    counter = num(m.imgIndex + 1) + "/" + num(m.images.count())
    dims = num(info.w) + "x" + num(info.h)
    m.imageInfo.text = counter + "   " + info.original + "   " + dims + flags
end sub

sub selectSound()
    if m.sounds.count() = 0 then return
    name = m.sounds[m.sndIndex]
    info = m.assets.sounds[name]
    m.sfx.uri = info.file
    counter = num(m.sndIndex + 1) + "/" + num(m.sounds.count())
    m.soundInfo.text = "Sound " + counter + ": " + info.original + "   (press OK)"
end sub

function num(n as dynamic) as string
    return Str(n).Trim()
end function

sub playSound()
    if m.sfx.loadStatus = "ready"
        m.sfx.control = "play"
    else
        m.pendingPlay = true
    end if
end sub

sub onSoundLoad()
    if m.sfx.loadStatus = "ready" and m.pendingPlay
        m.pendingPlay = false
        m.sfx.control = "play"
    else if m.sfx.loadStatus = "failed"
        m.pendingPlay = false
        m.soundInfo.text = m.soundInfo.text + "  [failed to load]"
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "right" and m.images.count() > 0
        m.imgIndex = (m.imgIndex + 1) mod m.images.count()
        showImage()
    else if key = "left" and m.images.count() > 0
        m.imgIndex = (m.imgIndex - 1 + m.images.count()) mod m.images.count()
        showImage()
    else if key = "down" and m.sounds.count() > 0
        m.sndIndex = (m.sndIndex + 1) mod m.sounds.count()
        selectSound()
    else if key = "up" and m.sounds.count() > 0
        m.sndIndex = (m.sndIndex - 1 + m.sounds.count()) mod m.sounds.count()
        selectSound()
    else if key = "OK"
        playSound()
    else if key = "options"
        m.whiteBackdrop = not m.whiteBackdrop
        if m.whiteBackdrop then m.stage.color = "0xFFFFFFFF" else m.stage.color = "0x2A3370FF"
    else
        return false
    end if
    return true
end function
