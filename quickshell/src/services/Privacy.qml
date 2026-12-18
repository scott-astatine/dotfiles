pragma Singleton
pragma ComponentBehavior: Bound
import "../core"
import "../components"
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * Screensharing and mic activity.
 */
Singleton {
    id: root

    readonly property bool screenSharing: Pipewire.linkGroups.values.some(
        pwlg => pwlg?.source?.type === PwNodeType.VideoSource
    )
    readonly property bool micActive: Pipewire.linkGroups.values.some(
        pwlg => pwlg?.source?.type === PwNodeType.AudioSource && pwlg?.target?.type === PwNodeType.AudioInStream
    )
}
