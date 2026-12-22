' Elf Bowling for Roku - entry point
'
' Launches the game. To open the phase 1 asset browser instead, launch the
' dev app with a parameter from a computer on the same network:
'   curl -d "" "http://<roku-ip>:8060/launch/dev?scene=assets"
sub Main(args as dynamic)
    sceneName = "GameScene"
    if args <> invalid and args.scene = "assets" then sceneName = "AssetBrowser"

    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.setMessagePort(port)
    scene = screen.CreateScene(sceneName)
    ' testing: ?gag=N plays gag scenario N every frame (9 = the head-pop)
    if args <> invalid and args.gag <> invalid and sceneName = "GameScene" then scene.forceGag = Val(args.gag)
    screen.show()

    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent" and msg.isScreenClosed() then return
    end while
end sub
