import QtQuick
import "../components"
import Quickshell
import "../core"

import "../modules/background"
import "../modules/statusbar"
import "../modules/cheatsheet"
import "../modules/clipboard"
import "../modules/dock"
import "../modules/lockscreen"
import "../modules/notifications"
import "../modules/osd"
import "../modules/onScreenKeyboard"
import "../modules/launcher"
import "../modules/polkit"
import "../modules/regionSelector"
import "../modules/screenCorners"
import "../modules/screenTranslator"
import "../modules/sessionScreen"
import "../modules/settings"
import "../modules/drawers/right"
import "../modules/overlay"
import "../modules/connectivity"
import "../modules/themeInspector"
import "../modules/wallpaper"
import "../modules/fileExplorer"

Scope {
    id: root

    // Component loaders for all active UI views
    Background {}
    Bar {}
    Cheatsheet {}
    ClipboardPanel {}
    Dock { extraCondition: Config.options.dock.enable }
    FileExplorer {}
    Lock {}
    NotificationPopup {}
    OnScreenDisplay {}
    OnScreenKeyboard {}
    Overlay {}
    Overview {}
    Polkit {}
    RegionSelector {}
    ScreenCorners {}
    ScreenTranslator {}
    SessionScreen {}
    SettingsPanel {}
    SidebarRight {}
    ConnectivityPanel {}
    ThemeInspector {}
    WallpaperSelector {}
}
