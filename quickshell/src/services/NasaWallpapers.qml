pragma Singleton

import "../core"
import "../core/functions"
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string downloadDirectory: `${FileUtils.trimFileProtocol(Directories.pictures)}/Universe Wallpapers`
    property var images: []
    property string source: "webb"
    property string query: ""
    property string error: ""
    property string status: ""
    property string downloadStderr: ""
    property bool downloadResponseHandled: false
    property bool loading: false
    property bool downloading: false
    property bool hasMore: false
    property int page: 0
    property int requestSerial: 0
    property int activeSerial: 0
    property bool queuedSearch: false

    signal downloadFinished(string path)

    function search(nextSource, nextQuery, append = false) {
        source = nextSource;
        query = nextQuery;
        if (!append) {
            page = 1;
            images = [];
            hasMore = false;
        }
        else if (!hasMore || loading) return;
        else page += 1;
        error = "";
        loading = true;
        activeSerial = ++requestSerial;
        if (searchProc.running) {
            queuedSearch = true;
            return;
        }
        startSearch();
    }

    function startSearch() {
        queuedSearch = false;
        searchProc.requestSerial = activeSerial;
        searchProc.command = ["python3", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/wallpaper/nasa_wallpapers.py`, "search", source, query, String(page), String(activeSerial)];
        searchProc.running = true;
    }

    function loadMore() {
        search(source, query, true);
    }

    function download(image) {
        if (!image || downloading) return;
        error = "";
        status = "Downloading verified original…";
        downloadStderr = "";
        downloadResponseHandled = false;
        downloading = true;
        downloadProc.command = [
            "python3", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/wallpaper/nasa_wallpapers.py`,
            "download", String(image.id), String(image.source), String(image.downloadUrl || ""),
            String(image.title || "NASA image"), downloadDirectory
        ];
        downloadProc.running = true;
    }

    Process {
        id: searchProc
        property int requestSerial: 0
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const response = JSON.parse(text);
                    if (response.requestId !== root.activeSerial) return;
                    if (!response.ok) root.error = response.error || "NASA image search failed.";
                    else {
                        root.images = root.page === 1 ? response.images : root.images.concat(response.images);
                        root.hasMore = response.hasMore;
                    }
                } catch (exception) {
                    if (text.trim().length > 0) root.error = "Could not read the NASA search response.";
                }
                if (text.trim().length > 0) root.loading = false;
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (root.queuedSearch) {
                root.startSearch();
                return;
            }
            if (searchProc.requestSerial !== root.activeSerial || !root.loading) return;
            root.loading = false;
            if (exitCode !== 0 && !root.error.length) root.error = "NASA search could not be completed.";
        }
    }

    Process {
        id: downloadProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.downloading = false;
                root.downloadResponseHandled = true;
                try {
                    const response = JSON.parse(text);
                    if (response.ok && response.path) {
                        root.error = "";
                        root.status = `Saved original: ${response.path}`;
                        root.downloadFinished(response.path);
                    } else {
                        root.error = response.error || "Could not download this image.";
                        root.status = "";
                    }
                } catch (exception) {
                    root.error = text.trim() || root.downloadStderr || "Could not read the image download response.";
                    root.status = "";
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: root.downloadStderr = text.trim()
        }
        onExited: (exitCode, exitStatus) => {
            root.downloading = false;
            if (exitCode !== 0 && !root.downloadResponseHandled) {
                root.error = root.downloadStderr || `Downloader exited with status ${exitCode}.`;
                root.status = "";
            }
        }
    }
}
