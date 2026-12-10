import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Floating speed test card in the middle of the focused screen: a gauge that follows the live speed,
// then ping / download / upload. Open: qs ipc call speedtest open (or Network panel → Speed test).
// Esc or × closes it (and stops a test that is still running). Uses ~/.local/bin/speedtest.
PanelWindow {
    id: w
    property bool open: false
    property string phase: ""          // "", "ping", "down", "up", "done", "error"
    property real live: 0              // Mbps shown on the gauge
    property string ping: ""
    property string jitter: ""
    property string down: ""
    property string up: ""
    property string where: ""
    property var history: []           // live speeds of the current part, for the graph
    function start() {
        if (test.running) return
        phase = "ping"; live = 0; ping = ""; jitter = ""; down = ""; up = ""; where = ""; history = []
        test.running = true
    }
    function show() {
        const m = Hyprland.focusedMonitor
        const s = m ? Quickshell.screens.find(x => x.name === m.name) : null
        if (s) w.screen = s
        open = true
        start()
    }
    function close() { open = false; if (test.running) test.signal(15) }

    visible: open || fade.running
    color: "transparent"
    implicitWidth: 440
    implicitHeight: card.height + 40
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "speedtest"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property var cities: ({ LIS: "Lisbon", OPO: "Porto", MAD: "Madrid", BCN: "Barcelona", LHR: "London", MAN: "Manchester",
        CDG: "Paris", MRS: "Marseille", FRA: "Frankfurt", AMS: "Amsterdam", BRU: "Brussels", DUB: "Dublin", ZRH: "Zurich",
        MXP: "Milan", FCO: "Rome", VIE: "Vienna", CPH: "Copenhagen", ARN: "Stockholm", OSL: "Oslo", HEL: "Helsinki", WAW: "Warsaw",
        PRG: "Prague", BUD: "Budapest", ATH: "Athens", IST: "Istanbul", JFK: "New York", EWR: "Newark", IAD: "Washington",
        ORD: "Chicago", ATL: "Atlanta", MIA: "Miami", DFW: "Dallas", DEN: "Denver", LAX: "Los Angeles", SJC: "San Jose",
        SEA: "Seattle", YYZ: "Toronto", GRU: "São Paulo", NRT: "Tokyo", SIN: "Singapore", SYD: "Sydney", HKG: "Hong Kong" })

    Process {
        id: test
        command: [Quickshell.env("HOME") + "/.local/bin/speedtest"]
        stdout: SplitParser { onRead: line => {
            const a = line.split(" ")
            if (a[0] === "server") w.where = (w.cities[a[1]] || a[1]) + " · " + a[2]
            else if (a[0] === "ping") { w.ping = a[1]; w.jitter = a[2]; w.phase = "down"; w.history = [] }
            else if (a[0] === "live") { w.live = +a[2]; w.history = w.history.concat([+a[2]]).slice(-60) }
            else if (a[0] === "down") { w.down = a[1]; w.phase = "up"; w.live = 0; w.history = [] }
            else if (a[0] === "up") { w.up = a[1]; w.phase = "done"; w.live = +w.down }   // rest on the download result
            else if (a[0] === "error") w.phase = "error"
        } }
        onExited: code => { if (w.phase !== "done" && w.open) w.phase = "error" }
    }

    // gauge position 0..1 on a log scale (1 Mbps … 1 Gbps), so slow and fast lines both move the needle
    function pos(mbps) { return mbps <= 1 ? mbps * 0.05 : Math.min(1, 0.05 + 0.95 * Math.log10(mbps) / 3) }
    property real shown: pos(live)
    Behavior on shown { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    onShownChanged: gauge.requestPaint()

    Rectangle {
        id: card
        x: 20; y: 20
        width: parent.width - 40
        height: col.implicitHeight + 48
        radius: 22
        color: Theme.bg
        border.color: Theme.border
        opacity: w.open ? 1 : 0
        scale: w.open ? 1 : 0.94
        Behavior on opacity { NumberAnimation { id: fade; duration: 160 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
        focus: w.open
        Keys.onEscapePressed: w.close()
        Keys.onReturnPressed: if (!test.running) w.start()

        Column {
            id: col
            x: 24; y: 24
            width: parent.width - 48
            spacing: 18

            // title row
            Item {
                width: parent.width; height: 22
                Text { text: "SPEED TEST"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 11; font.letterSpacing: 2; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    anchors.right: close.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    text: w.where ? Theme.icon(0xF034E) + " " + w.where : ""
                    color: Theme.dim; font.family: Theme.font; font.pixelSize: 11
                }
                Text {
                    id: close
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: Theme.icon(0xF0156); color: closeMa.containsMouse ? Theme.fg : Theme.dim; font.family: Theme.font; font.pixelSize: 16
                    MouseArea { id: closeMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.close() }
                }
            }

            // gauge
            Item {
                width: parent.width; height: 230
                Canvas {
                    id: gauge
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 260; height: 230
                    readonly property real a0: Math.PI * 0.75     // 270° sweep, open at the bottom
                    readonly property real sweep: Math.PI * 1.5
                    onPaint: {
                        const c = getContext("2d"), cx = width / 2, cy = 128, r = 110
                        c.reset()
                        c.lineCap = "round"
                        c.lineWidth = 10; c.strokeStyle = Theme.bgAlt
                        c.beginPath(); c.arc(cx, cy, r, a0, a0 + sweep); c.stroke()
                        // scale ticks: 1, 10, 100, 1000 Mbps
                        c.fillStyle = Theme.dim; c.font = "10px '" + Theme.font + "'"; c.textAlign = "center"; c.textBaseline = "middle"
                        for (const [v, label] of [[1, "1"], [10, "10"], [100, "100"], [1000, "1G"]]) {
                            const a = a0 + sweep * w.pos(v)
                            c.fillText(label, cx + Math.cos(a) * (r - 24), cy + Math.sin(a) * (r - 24))
                        }
                        if (w.shown > 0.001) {
                            c.lineWidth = 10; c.strokeStyle = Theme.fg
                            c.beginPath(); c.arc(cx, cy, r, a0, a0 + sweep * w.shown); c.stroke()
                            const a = a0 + sweep * w.shown       // glowing tip
                            c.fillStyle = Theme.fg
                            c.beginPath(); c.arc(cx + Math.cos(a) * r, cy + Math.sin(a) * r, 8, 0, Math.PI * 2); c.fill()
                            c.fillStyle = Theme.bg
                            c.beginPath(); c.arc(cx + Math.cos(a) * r, cy + Math.sin(a) * r, 3, 0, Math.PI * 2); c.fill()
                        }
                    }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 78
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: w.phase === "ping" ? (w.ping || "…") : w.phase === "done" ? w.down
                              : w.phase === "error" ? "—" : w.live.toFixed(w.live < 10 ? 1 : 0)
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: 52; font.bold: true
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: w.phase === "ping" ? "ms" : w.phase === "error" ? "" : "Mbps"
                        color: Theme.dim; font.family: Theme.font; font.pixelSize: 13
                    }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    spacing: 8
                    Text {
                        text: Theme.icon(w.phase === "up" ? 0xF0552 : w.phase === "down" ? 0xF01DA : w.phase === "done" ? 0xF012C : w.phase === "error" ? 0xF0026 : 0xF0A5F)
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: 14
                        SequentialAnimation on opacity {   // breathing while it measures
                            running: test.running; loops: Animation.Infinite
                            NumberAnimation { to: 0.35; duration: 600 } NumberAnimation { to: 1; duration: 600 }
                        }
                    }
                    Text {
                        text: ({ ping: "MEASURING PING", down: "DOWNLOAD", up: "UPLOAD", done: "DOWNLOAD SPEED", error: "NO CONNECTION" })[w.phase] || ""
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: 11; font.letterSpacing: 2; font.bold: true
                    }
                }
            }

            // live graph of the part being measured
            Canvas {
                id: graph
                width: parent.width; height: 44
                visible: w.phase === "down" || w.phase === "up"
                property var data: w.history
                onDataChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d"); c.reset()
                    const d = data; if (d.length < 2) return
                    const max = Math.max(...d, 1), step = width / Math.max(d.length - 1, 39)   // ~40 points per part
                    c.beginPath(); c.moveTo(0, height)
                    d.forEach((v, i) => c.lineTo(i * step, height - 4 - (v / max) * (height - 8)))
                    c.lineTo((d.length - 1) * step, height); c.closePath()
                    c.fillStyle = Qt.rgba(0.9, 0.9, 0.9, 0.08); c.fill()
                    c.beginPath()
                    d.forEach((v, i) => { const y = height - 4 - (v / max) * (height - 8); i ? c.lineTo(i * step, y) : c.moveTo(0, y) })
                    c.lineWidth = 2; c.strokeStyle = Theme.fg; c.stroke()
                }
            }

            // results
            Rectangle { width: parent.width; height: 1; color: Theme.border }
            Row {
                width: parent.width
                Repeater {
                    model: [
                        { k: "PING", icon: 0xF0A5F, v: w.ping, unit: "ms", extra: w.jitter ? "jitter " + w.jitter + " ms" : "", on: w.phase === "ping" },
                        { k: "DOWNLOAD", icon: 0xF01DA, v: w.down, unit: "Mbps", extra: "", on: w.phase === "down" },
                        { k: "UPLOAD", icon: 0xF0552, v: w.up, unit: "Mbps", extra: "", on: w.phase === "up" }
                    ]
                    delegate: Column {
                        required property var modelData
                        width: parent.width / 3; spacing: 4
                        Row {
                            spacing: 6
                            Text { text: Theme.icon(modelData.icon); color: modelData.on ? Theme.fg : Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
                            Text { text: modelData.k; color: modelData.on ? Theme.fg : Theme.dim; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 1 }
                        }
                        Row {
                            spacing: 4
                            Text { text: modelData.v || "–"; color: modelData.v ? Theme.fg : Theme.border; font.family: Theme.font; font.pixelSize: 22; font.bold: true }
                            Text { visible: !!modelData.v; anchors.baseline: parent.children[0].baseline; text: modelData.unit; color: Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
                        }
                        Text { text: modelData.extra; visible: !!modelData.extra; color: Theme.dim; font.family: Theme.font; font.pixelSize: 10 }
                    }
                }
            }

            // run again
            Rectangle {
                visible: !test.running
                width: parent.width; height: 40; radius: 12
                color: againMa.containsMouse ? Theme.fg : Theme.bgAlt
                border.color: Theme.border
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon(0xF0450) + "  Run again"
                    color: againMa.containsMouse ? Theme.bg : Theme.fg; font.family: Theme.font; font.pixelSize: 13; font.bold: true
                }
                MouseArea { id: againMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.start() }
            }
        }
    }
}
