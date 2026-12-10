import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// "Keep these display settings?" in the middle of every screen while a display change is a preview
// (~/.config/hypr/monitors.lua.pending exists). On every screen, so it's seen even when one screen
// went black. Keep / Revert, or Enter / Esc; it reverts by itself when the countdown ends.
Scope {
    id: root
    property real deadline: 0                       // seconds since 1970, from the pending file
    property int left: 0
    readonly property bool shown: deadline > 0 && left > 0
    readonly property var windows: badges.instances   // so the Display panel's outside-click doesn't close on them
    signal finished()
    readonly property string tool: Quickshell.env("HOME") + "/.local/bin/display"

    FileView {
        id: pending
        path: Quickshell.env("HOME") + "/.config/hypr/monitors.lua.pending"
        printErrors: false
        onLoaded: { try { root.deadline = JSON.parse(text()).deadline } catch (e) { root.deadline = 0 } tick() }
        onLoadFailed: { root.deadline = 0; root.left = 0 }
    }
    function tick() { root.left = deadline > 0 ? Math.max(0, Math.ceil(deadline - Date.now() / 1000)) : 0 }
    Timer { interval: 500; repeat: true; running: true; onTriggered: { pending.reload(); root.tick() } }

    Process { id: act; onExited: { pending.reload(); root.finished() } }
    function run(what) { if (act.running) return; root.deadline = 0; root.left = 0; act.command = [root.tool, what]; act.running = true }

    Variants {
        id: badges
        model: Quickshell.screens
        PanelWindow {
            id: w
            required property var modelData
            readonly property bool focusedScreen: Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === modelData.name
            screen: modelData
            visible: root.shown
            color: "transparent"
            implicitWidth: 400
            implicitHeight: card.height
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "display-confirm"
            WlrLayershell.keyboardFocus: root.shown && focusedScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Rectangle {
                id: card
                width: parent.width
                height: col.implicitHeight + 48
                radius: 20
                color: Theme.bg
                border.color: Theme.border
                focus: true
                Keys.onReturnPressed: root.run("confirm")
                Keys.onEnterPressed: root.run("confirm")
                Keys.onEscapePressed: root.run("revert")

                Column {
                    id: col
                    x: 24; y: 24
                    width: parent.width - 48
                    spacing: 16
                    Row {
                        spacing: 14
                        Text { text: Theme.icon(0xF0379); color: Theme.fg; font.family: Theme.font; font.pixelSize: 26; anchors.verticalCenter: parent.verticalCenter }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: "Keep these display settings?"; color: Theme.fg; font.family: Theme.font; font.pixelSize: 15; font.bold: true }
                            Text { text: "Going back in " + root.left + " s"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
                        }
                    }
                    // countdown bar
                    Rectangle {
                        width: parent.width; height: 4; radius: 2; color: Theme.bgAlt
                        Rectangle {
                            height: parent.height; radius: 2; color: Theme.fg
                            width: parent.width * Math.min(1, root.left / 20)
                            Behavior on width { NumberAnimation { duration: 500 } }
                        }
                    }
                    Row {
                        width: parent.width; spacing: 10
                        Repeater {
                            model: [{ label: "Revert", what: "revert", main: false }, { label: "Keep changes", what: "confirm", main: true }]
                            delegate: Rectangle {
                                required property var modelData
                                width: (parent.width - 10) / 2; height: 40; radius: 12
                                color: modelData.main ? (ma.containsMouse ? "#ffffff" : Theme.fg) : (ma.containsMouse ? Theme.hover : Theme.bgAlt)
                                border.color: modelData.main ? Theme.fg : Theme.border
                                Text {
                                    anchors.centerIn: parent; text: modelData.label
                                    color: modelData.main ? Theme.bg : Theme.fg; font.family: Theme.font; font.pixelSize: 13; font.bold: true
                                }
                                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.run(modelData.what) }
                            }
                        }
                    }
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        text: "Enter keeps · Esc goes back"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 10
                    }
                }
            }
        }
    }
}
