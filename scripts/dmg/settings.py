# dmgbuild settings for a Cam Group app's disk image; make-dmg.sh passes the paths with -D.
# The view is 640 x 400 pt (the window adds the 32 pt title bar) with no toolbar, sidebar or bars, the app on the left and Applications on the right, as
# drawn in background.swift. No hide_extensions: it sets FinderInfo on the bundle, and codesign --verify --strict
# then fails on the app inside the image.
import os.path

app = defines["app"]
app_name = os.path.basename(app)

files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines.get("icon") or None
background = defines["background"]   # a 1x PNG; see background.swift for why there is no 2x

format = "ULFO"          # lzfse: small and quick to open, macOS 10.11 or later
filesystem = "HFS+"

window_rect = ((200, 120), (640, 432))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False

arrange_by = None
icon_size = 128
text_size = 13
label_pos = "bottom"
icon_locations = {app_name: (160, 160), "Applications": (480, 160)}
