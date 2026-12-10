import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// A popup card under the top-right of the bar. Closes on outside click or Esc.
PanelWindow {
    id: win
    required property string title
    required property string subtitle
    required property int glyph
    property bool open: false
    signal closeRequested()
    property var grabWith: []          // other windows that count as "inside" (clicking them keeps the panel open)
    default property alias content: body.data

    visible: open
    color: "transparent"
    // follows the top bar (top or bottom, set in Customize)
    readonly property bool barBottom: Settings.data.barPosition === "bottom"
    anchors { top: !barBottom; bottom: barBottom; right: true }
    margins { top: 46; bottom: 46; right: 10 }
    implicitWidth: 380
    implicitHeight: card.height
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "bar-popup"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    HyprlandFocusGrab { active: win.open; windows: [ win ].concat(win.grabWith); onCleared: win.closeRequested() }

    // never taller than the screen: a long panel scrolls
    readonly property real maxCardHeight: (screen ? screen.height : 1080) - 46 - 20
    Rectangle {
        id: card
        width: parent.width
        height: Math.min(col.implicitHeight + 32, win.maxCardHeight)
        radius: 14
        color: Theme.bg
        border.color: Theme.border
        border.width: 1
        focus: true
        Keys.onEscapePressed: win.closeRequested()

        Flickable {
            id: scroller
            x: 16; y: 16
            width: parent.width - 32
            height: parent.height - 32
            contentHeight: col.implicitHeight
            clip: true
            interactive: contentHeight > height
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: col
                width: scroller.width
                spacing: 14

                Row {
                    spacing: 14
                    Text { text: Theme.icon(win.glyph); color: Theme.fg; font.family: Theme.font; font.pixelSize: 26; anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text { text: win.title; color: Theme.fg; font.family: Theme.font; font.pixelSize: 15; font.bold: true }
                        Text { text: win.subtitle.toUpperCase(); color: Theme.dim; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 1; elide: Text.ElideRight; width: 280 }
                    }
                }
                Column { id: body; width: parent.width; spacing: 12 }
            }
        }
        // scroll position, when there is more below or above
        Rectangle {
            visible: scroller.interactive
            anchors.right: parent.right; anchors.rightMargin: 4
            y: 16 + scroller.visibleArea.yPosition * scroller.height
            width: 3; radius: 1.5; color: Theme.border
            height: scroller.visibleArea.heightRatio * scroller.height
        }
    }
}
