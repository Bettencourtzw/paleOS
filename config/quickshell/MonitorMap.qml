import QtQuick

// A small map of the monitors as they sit next to each other. Click one to pick it; drag one to move it.
// When dropped it snaps edge to edge against another monitor (no gaps, no overlap) and can sit anywhere
// along that edge; it only lines up tops, bottoms or centres when dropped right next to them (hold Shift
// to place it freely). Arrow keys nudge the picked monitor (10 px, Shift: 1 px).
// Monitors that are off are listed below the map.
// monitors: from `display list`. arranged(["NAME=XxY", ...]) gives every placed monitor's new position.
Column {
    id: map
    property var monitors: []
    property string selected: ""
    signal picked(string name)
    signal arranged(var positions)
    width: parent ? parent.width : 0
    spacing: 8

    readonly property var placed: monitors.filter(m => m.enabled && !m.mirrorOf)
    readonly property var off: monitors.filter(m => !m.enabled)
    readonly property real minX: placed.length ? Math.min(...placed.map(m => m.x)) : 0
    readonly property real minY: placed.length ? Math.min(...placed.map(m => m.y)) : 0
    readonly property real spanW: placed.length ? Math.max(...placed.map(m => m.x + m.logicalWidth)) - minX : 1
    readonly property real spanH: placed.length ? Math.max(...placed.map(m => m.y + m.logicalHeight)) - minY : 1
    // leave room around the layout so a monitor can be dragged to any side
    readonly property real k: Math.min((area.width - 24) / (spanW * 1.35), (area.height - 24) / (spanH * 1.35))
    readonly property real ox: (area.width - spanW * k) / 2
    readonly property real oy: (area.height - spanH * k) / 2
    function mirrors(name) { return monitors.filter(m => m.mirrorOf === name).map(m => m.number) }

    function overlaps(a, b) { return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h }
    // nearest spot to (px, py), in layout pixels, where d touches another monitor without overlapping any
    function snap(d, px, py, free) {
        const others = placed.filter(m => m.name !== d.name).map(m => ({ x: m.x, y: m.y, w: m.logicalWidth, h: m.logicalHeight }))
        const w = d.logicalWidth, h = d.logicalHeight, near = free ? 0 : 5 / k
        const along = (v, lo, size, osize) => {       // slide along the shared edge, catching aligned edges
            v = Math.max(lo - size + 1, Math.min(lo + osize - 1, v))
            for (const t of [lo, lo + osize - size, lo + (osize - size) / 2]) if (Math.abs(v - t) < near) return Math.round(t)
            return Math.round(v)
        }
        let best = null
        for (const o of others) {
            const spots = [{ x: o.x - w, y: along(py, o.y, h, o.h) }, { x: o.x + o.w, y: along(py, o.y, h, o.h) },
                           { x: along(px, o.x, w, o.w), y: o.y - h }, { x: along(px, o.x, w, o.w), y: o.y + o.h }]
            for (const s of spots) {
                if (others.some(r => overlaps({ x: s.x, y: s.y, w: w, h: h }, r))) continue
                const dist = Math.hypot(s.x - px, s.y - py)
                if (!best || dist < best.dist) best = { x: s.x, y: s.y, dist: dist }
            }
        }
        return best || { x: d.x, y: d.y }
    }
    readonly property var current: placed.find(m => m.name === selected) || null
    // move the picked monitor by (dx, dy), or to (x, y); it stays against a neighbour. Several quick
    // nudges are sent together once you stop.
    property var target: null
    function nudge(dx, dy) {
        if (!current || placed.length < 2) return
        const from = target || { x: current.x, y: current.y }
        moveTo(from.x + dx, from.y + dy)
    }
    function moveTo(x, y) {
        if (!current || placed.length < 2) return
        target = snap(current, x, y, true)
        send.restart()
    }
    Timer { id: send; interval: 500; onTriggered: { const t = map.target; map.target = null; if (t && map.current) map.drop(map.current, t.x, t.y) } }
    onMonitorsChanged: if (!send.running) target = null
    function drop(d, x, y) {
        if (x === d.x && y === d.y) return
        const moved = placed.map(m => m.name === d.name ? { name: m.name, x: x, y: y } : { name: m.name, x: m.x, y: m.y })
        const mx = Math.min(...moved.map(m => m.x)), my = Math.min(...moved.map(m => m.y))   // keep the top-left at 0,0
        arranged(moved.map(m => m.name + "=" + (m.x - mx) + "x" + (m.y - my)))
    }

    Rectangle {
        id: area
        width: parent.width; height: 200
        radius: 10; color: Theme.bgAlt; border.color: activeFocus ? Theme.dim : Theme.border
        activeFocusOnTab: true
        Keys.onPressed: event => {
            const dx = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0
            const dy = event.key === Qt.Key_Up ? -1 : event.key === Qt.Key_Down ? 1 : 0
            if (!dx && !dy) return
            event.accepted = true
            map.nudge(dx * (event.modifiers & Qt.ShiftModifier ? 1 : 10), dy * (event.modifiers & Qt.ShiftModifier ? 1 : 10))
        }

        // where the dragged monitor will land
        Rectangle {
            id: ghost
            visible: false
            radius: 6; color: "transparent"; border.color: Theme.dim; border.width: 1
        }

        Repeater {
            model: map.placed
            delegate: Rectangle {
                id: box
                required property var modelData
                readonly property bool picked: modelData.name === map.selected
                readonly property var copies: map.mirrors(modelData.name)
                property var landing: null
                readonly property var at: picked && map.target ? map.target : modelData
                x: map.ox + (at.x - map.minX) * map.k
                y: map.oy + (at.y - map.minY) * map.k
                width: Math.max(16, modelData.logicalWidth * map.k - 3)
                height: Math.max(12, modelData.logicalHeight * map.k - 3)
                radius: 6
                z: ma.drag.active ? 2 : 1
                color: picked ? Theme.fg : (ma.containsMouse ? Theme.hover : Theme.bg)
                border.color: picked ? Theme.fg : Theme.dim
                border.width: 1
                Accessible.role: Accessible.Button
                Accessible.name: "Screen " + modelData.number + ", " + modelData.label

                Column {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        text: box.modelData.number + (box.copies.length ? " = " + box.copies.join(" = ") : "")
                        color: box.picked ? Theme.bg : Theme.fg; font.family: Theme.font; font.bold: true
                        font.pixelSize: Math.max(11, Math.min(22, box.height / 3))
                    }
                    Text {
                        visible: box.height > 44
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: box.modelData.label
                        color: box.picked ? Theme.bg : Theme.dim; font.family: Theme.font; font.pixelSize: 9
                    }
                }

                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    drag.target: map.placed.length > 1 ? box : null
                    drag.threshold: 4
                    onPositionChanged: if (drag.active) {
                        box.landing = map.snap(box.modelData, Math.round((box.x - map.ox) / map.k + map.minX),
                                               Math.round((box.y - map.oy) / map.k + map.minY), mouse.modifiers & Qt.ShiftModifier)
                        ghost.x = map.ox + (box.landing.x - map.minX) * map.k
                        ghost.y = map.oy + (box.landing.y - map.minY) * map.k
                        ghost.width = box.width; ghost.height = box.height; ghost.visible = true
                    }
                    onReleased: {
                        ghost.visible = false
                        if (box.landing) {
                            const l = box.landing; box.landing = null
                            // jump to the snapped spot now; the real layout follows when it's applied
                            box.x = map.ox + (l.x - map.minX) * map.k; box.y = map.oy + (l.y - map.minY) * map.k
                            map.drop(box.modelData, l.x, l.y)
                        }
                    }
                    onClicked: { area.forceActiveFocus(); map.picked(box.modelData.name) }
                }
            }
        }
    }

    Row {
        visible: map.current !== null && map.placed.length > 1
        width: parent.width; spacing: 8
        Repeater {
            model: ["X", "Y"]
            delegate: Rectangle {
                required property string modelData
                required property int index
                width: (parent.width - 8) / 2; height: 32; radius: 8
                color: Theme.bgAlt; border.color: field.activeFocus ? Theme.dim : Theme.border
                Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData; color: Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
                TextInput {
                    id: field
                    x: 30; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: 13; selectByMouse: true
                    validator: IntValidator { bottom: -32768; top: 32768 }
                    readonly property var pos: map.target || map.current
                    text: pos ? String(index === 0 ? pos.x : pos.y) : ""
                    onAccepted: {
                        const v = parseInt(text); if (isNaN(v) || !map.current) return
                        const p = map.target || map.current
                        map.moveTo(index === 0 ? v : p.x, index === 0 ? p.y : v)
                    }
                }
            }
        }
    }

    // monitors that are switched off: click one to pick it (and turn it back on below)
    Flow {
        visible: map.off.length > 0
        width: parent.width; spacing: 6
        Repeater {
            model: map.off
            delegate: Rectangle {
                required property var modelData
                readonly property bool picked: modelData.name === map.selected
                width: offText.implicitWidth + 20; height: 26; radius: 13
                color: picked ? Theme.fg : (offMa.containsMouse ? Theme.hover : "transparent")
                border.color: Theme.border
                Text {
                    id: offText
                    anchors.centerIn: parent
                    text: parent.modelData.number + " · " + parent.modelData.label + " · off"
                    color: parent.picked ? Theme.bg : Theme.dim; font.family: Theme.font; font.pixelSize: 11
                }
                MouseArea { id: offMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: map.picked(parent.modelData.name) }
            }
        }
    }
}
