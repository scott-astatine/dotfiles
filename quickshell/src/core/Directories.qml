pragma Singleton
pragma ComponentBehavior: Bound

import "../services"
import "../components"
import "./functions"
import QtCore
import QtQuick
import Quickshell

Singleton {
    // XDG Dirs, with "file://"
    readonly property string home: StandardPaths.standardLocations(StandardPaths.HomeLocation)[0]
    readonly property string config: StandardPaths.standardLocations(StandardPaths.ConfigLocation)[0]
    readonly property string state: StandardPaths.standardLocations(StandardPaths.StateLocation)[0]
    readonly property string cache: StandardPaths.standardLocations(StandardPaths.CacheLocation)[0]
    readonly property string genericCache: StandardPaths.standardLocations(StandardPaths.GenericCacheLocation)[0]
    readonly property string documents: StandardPaths.standardLocations(StandardPaths.DocumentsLocation)[0]
    readonly property string downloads: StandardPaths.standardLocations(StandardPaths.DownloadLocation)[0]
    readonly property string pictures: StandardPaths.standardLocations(StandardPaths.PicturesLocation)[0]
    readonly property string music: StandardPaths.standardLocations(StandardPaths.MusicLocation)[0]
    readonly property string videos: StandardPaths.standardLocations(StandardPaths.MoviesLocation)[0]

    // Greeter isolation mode (when running as unprivileged `greeter` user under greetd)
    readonly property bool isGreeterMode: Quickshell.env("QUICKSHELL_GREETER_MODE") === "1"
    readonly property string greeterStateDir: FileUtils.trimFileProtocol((Quickshell.env("QUICKSHELL_GREETER_STATE_DIR") || "").trim()).replace(/\/$/, "")

    // Other dirs used by the shell, without "file://"
    property string assetsPath: Quickshell.shellPath("assets")
    property string scriptPath: Quickshell.shellPath("src/scripts")
    property string homePath: FileUtils.trimFileProtocol(Directories.home).replace(/\/$/, "")
    readonly property string privateTempRoot: FileUtils.trimFileProtocol(StandardPaths.standardLocations(StandardPaths.RuntimeLocation)[0] || Directories.cache)
    property string favicons: FileUtils.trimFileProtocol(`${Directories.cache}/media/favicons`)
    property string coverArt: FileUtils.trimFileProtocol(`${Directories.cache}/media/coverart`)
    property string tempImages: `${Directories.privateTempRoot}/quickshell/media/images`
    property string latexOutput: FileUtils.trimFileProtocol(`${Directories.cache}/media/latex`)
    property string shellConfig: FileUtils.trimFileProtocol(`${Directories.config}/quickshell`)
    property string shellConfigName: "config.json"
    property string shellConfigPath: (isGreeterMode && greeterStateDir)
        ? `${greeterStateDir}/config.json`
        : `${Directories.shellConfig}/${Directories.shellConfigName}`
    property string todoPath: FileUtils.trimFileProtocol(`${Directories.state}/user/todo.json`)
    property string notesPath: FileUtils.trimFileProtocol(`${Directories.state}/user/notes.txt`)
    property string clipboardMetaPath: FileUtils.trimFileProtocol(`${Directories.state}/user/clipboard_meta.json`)
    property string conflictCachePath: FileUtils.trimFileProtocol(`${Directories.cache}/conflict-killer`)
    property string notificationsPath: FileUtils.trimFileProtocol(`${Directories.cache}/notifications/notifications.json`)
    property string generatedMaterialThemePath: (isGreeterMode && greeterStateDir)
        ? `${greeterStateDir}/colors.json`
        : FileUtils.trimFileProtocol(`${Directories.state}/user/generated/colors.json`)
    property string generatedThemeStatePath: (isGreeterMode && greeterStateDir)
        ? `${greeterStateDir}/theme_state.json`
        : FileUtils.trimFileProtocol(`${Directories.state}/user/generated/theme_state.json`)
    property string generatedLastValidThemeStatePath: (isGreeterMode && greeterStateDir)
        ? `${greeterStateDir}/theme_state.json`
        : FileUtils.trimFileProtocol(`${Directories.state}/user/generated/last_valid_theme_state.json`)
    property string generatedPreviousValidThemeStatePath: (isGreeterMode && greeterStateDir)
        ? `${greeterStateDir}/theme_state.json`
        : FileUtils.trimFileProtocol(`${Directories.state}/user/generated/previous_valid_theme_state.json`)
    property string generatedWallpaperCategoryPath: FileUtils.trimFileProtocol(`${Directories.state}/user/generated/wallpaper/category.txt`)
    property string cliphistDecode: `${Directories.privateTempRoot}/quickshell/media/cliphist`
    property string screenshotTemp: `${Directories.privateTempRoot}/quickshell/media/screenshot`
    property string wallpaperSwitchScriptPath: FileUtils.trimFileProtocol(`${Directories.shellConfig}/src/scripts/wallpaper/setwallpaper.sh`)
    property string wallpaperShuffleScriptPath: FileUtils.trimFileProtocol(`${Directories.shellConfig}/src/scripts/wallpaper/shufflewallpaper`)
    property string wallpaperFetchScriptPath: FileUtils.trimFileProtocol(`${Directories.shellConfig}/src/scripts/wallpaper/fetch_wallpaper.py`)
    property string wallpaperSetScriptPath: FileUtils.trimFileProtocol(`${Directories.shellConfig}/src/scripts/wallpaper/setwallpaper.sh`)
    property string wallpaperExtractColorsScriptPath: FileUtils.trimFileProtocol(`${Directories.shellConfig}/src/scripts/wallpaper/extract_colors.py`)
    property string userActions: FileUtils.trimFileProtocol(`${Directories.shellConfig}/actions`)
    property string aiTranslationScriptPath: FileUtils.trimFileProtocol(`${Directories.scriptPath}/ai/gemini-translate.sh`)
    property string recordScriptPath: FileUtils.trimFileProtocol(`${Directories.scriptPath}/videos/record.sh`)
    property string userAvatarPathAccountsService: FileUtils.trimFileProtocol(`/var/lib/AccountsService/icons/${SystemInfo.username}`)
    property string userAvatarPathRicersAndWeirdSystems: FileUtils.trimFileProtocol(`${Directories.home}.face`)
    property string userAvatarPathRicersAndWeirdSystems2: FileUtils.trimFileProtocol(`${Directories.home}.face.icon`)
    // Cleanup on init
    Component.onCompleted: {
        if (isGreeterMode) return;
        Quickshell.execDetached(["mkdir", "-p", `${shellConfig}`]);
        Quickshell.execDetached(["mkdir", "-p", `${favicons}`]);
        Quickshell.execDetached(["bash", "-c", 'rm -rf -- "$1" && mkdir -p -- "$1"', "reset-directory", coverArt]);
        Quickshell.execDetached(["bash", "-c", 'rm -rf -- "$1" && mkdir -p -- "$1"', "reset-directory", latexOutput]);
        Quickshell.execDetached(["bash", "-c", 'rm -rf -- "$1" && mkdir -p -- "$1"', "reset-directory", cliphistDecode]);
        Quickshell.execDetached(["mkdir", "-p", `${userActions}`]);
        Quickshell.execDetached(["bash", "-c", 'rm -rf -- "$1" && mkdir -p -- "$1"', "reset-directory", tempImages]);
        Quickshell.execDetached(["mkdir", "-p", screenshotTemp]);
    }
}
