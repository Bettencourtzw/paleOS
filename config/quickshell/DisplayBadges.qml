import QtQuick
import Quickshell
import Quickshell.Wayland

// While the Display panel is open (and more than one monitor is connected), each screen shows its
// number and name in the bottom-left corner, matching the map in the panel. The picked one is inverted.
// Clicks go straight through.
Variants {
    id: badges
    property bool shown: false
    property var monitors: []
    property string selected: ""
    model: Quickshell.screens

    PanelWindow {
        id: w
        required property var modelData
        readonly property var info: badges.monitors.find(m => m.name === modelData.name) || null
        readonly property bool picked: info !== null && info.name === badges.selected
        screen: modelData
        visible: badges.shown && info !== null
        color: "transparent"
        anchors { left: true; bottom: true }
        margins { left: 24; bottom: 24 }
        implicitWidth: card.width
        implicitHeight: card.height
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "display-badge"
        mask: Region {}

        Rectangle {
            id: card
            width: Math.max(120, col.implicitWidth + 40); height: col.implicitHeight + 28
            radius: 16
            color: w.picked ? Theme.fg : Theme.bg
            border.color: w.picked ? Theme.fg : Theme.border
            Column {
                id: col
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: w.info ? w.info.number : ""
                    color: w.picked ? Theme.bg : Theme.fg; font.family: Theme.font; font.pixelSize: 56; font.bold: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: w.info ? w.info.label + " · " + w.info.name : ""
                    color: w.picked ? Theme.bg : Theme.dim; font.family: Theme.font; font.pixelSize: 12
                }
            }
        }
    }
}
