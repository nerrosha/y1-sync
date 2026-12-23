Y1 Sync app icon — "Groove Puff"

AppIcon.svg        The master artwork, exact source geometry (viewBox 0 0 256 256):
                   sky-blue squircle #7CC6F2, black cloud, tilted white eyes, music note.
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
