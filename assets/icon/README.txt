Y1 Sync app icon — "Groove Puff"

AppIcon.svg        The master artwork, exact source geometry (viewBox 0 0 256 256):
                   sky-blue squircle #7CC6F2, black cloud, white eyes centred on the cloud
                   (slight -6 deg slant), white music note tucked half onto the cloud (Option B).
                   It fills 240/256 (94 %) of the canvas.
AppIcon-macos.svg  The same artwork wrapped in
                   translate(18.1333 18.1333) scale(0.858333)
                   so the squircle spans 206/256 (80.5 %) of the canvas with a transparent
                   margin, matching the size of standard macOS Dock icons (824/1024).
                   Resources/AppIcon.icns is made from this file.

Export (macOS, no extra tools): AppKit loads SVG natively (NSImage, _NSSVGImageRep).
Render every iconset size straight from AppIcon-macos.svg into a transparent
NSBitmapImageRep (16, 32, 64, 128, 256, 512, 1024 px), name them
icon_16x16.png … icon_512x512@2x.png in AppIcon.iconset, then
    iconutil -c icns AppIcon.iconset -o Resources/AppIcon.icns
The iconset folder is not committed. assets/icon.png (README) is AppIcon.svg at 256 px.

AppIcon.icon       Icon Composer document (macOS 26+): cloud.svg, eyes.svg and note.svg cut
                   from AppIcon.svg (viewBox 8 8 240 240, so the system squircle replaces the
                   drawn one). Eyes and note are separate layers so each appearance can
                   colour them on its own. icon.json gives the appearances:
                     default  sky #7CC6F2 fill, black cloud, white eyes and note
                     dark     charcoal #12151B fill, sky-blue cloud, white eyes and note
                     tinted   white cloud and note, black eyes (the system tints them)
                   The note is tucked half onto the cloud (Option B): it straddles the
                   cloud edge, so it has to contrast with both the cloud and the
                   background at once.
                   build-app.sh compiles it with `xcrun actool` into Assets.car and sets
                   CFBundleIconName; without actool the app falls back to AppIcon.icns.
                   Preview any appearance without Xcode's UI:
                     "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" \
                       assets/icon/AppIcon.icon --export-image --output-file dark.png \
                       --platform macOS --rendition Dark --width 1024 --height 1024 --scale 1
                   (renditions: Default, Dark, ClearLight, ClearDark, TintedLight, TintedDark)
