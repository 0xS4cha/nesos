# The window of the disk image, read by dmgbuild. The places match Resources/DmgBackground.tiff.
app = defines["app"]  # noqa: F821

format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}
background = "Resources/DmgBackground.tiff"

# The picture is 440 high, under a title bar of 32.
window_rect = ((200, 200), (660, 472))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
icon_size = 128
text_size = 14
icon_locations = {"Nesos.app": (165, 206), "Applications": (495, 206)}
