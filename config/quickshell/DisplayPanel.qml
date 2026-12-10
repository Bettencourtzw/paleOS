import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Display panel. With more than one monitor: a map of how they sit next to each other (drag to move,
// click to pick), quick layouts (extend / mirror / only one), and every setting below is for the picked
// monitor: on/off, mirror, resolution, refresh rate, scale, rotation, HDR. Uses ~/.local/bin/display.
// While it's open every screen shows its number (DisplayBadges.qml), so the map is easy to match up.
Panel {
    id: p
    property var mon: null
    property var monitors: []              // from `display list`
    property string selected: ""           // monitor the settings below are for; "" = the focused one
    property var modes: []                 // [{ resolution, rates: [..] }]
    property var scales: [1]
    property real pending: 1
    property bool night: false
    property string res: ""
    readonly property string tool: Quickshell.env("HOME") + "/.local/bin/display"
    readonly property var resList: modes.map(m => m.resolution)
    readonly property var rateList: (modes.find(m => m.resolution === res) || { rates: [] }).rates.map(r => r + " Hz")
    readonly property bool multi: monitors.length > 1
    readonly property var sel: monitors.find(m => m.name === (mon ? mon.name : "")) || null
    readonly property bool selOn: mon ? mon.enabled !== false : true
    readonly property bool selMirror: !!(mon && mon.mirrorOf)
    readonly property int onCount: monitors.filter(m => m.enabled && !m.mirrorOf).length
    function number(name) { const m = monitors.find(x => x.name === name); return m ? m.number : 0 }
    function labelOf(name) { const m = monitors.find(x => x.name === name); return m ? m.label : name }
    function target() { return p.selected ? ["-o", p.selected] : [] }

    title: "Display"
    glyph: 0xF0379
    subtitle: mon ? (multi ? number(mon.name) + " · " : "") + (mon.label || mon.name)
                    + (selOn && !selMirror ? " · " + mon.width + "×" + mon.height + " @ " + Math.round(mon.refreshRate) + " Hz"
                       : selMirror ? " · mirrors " + number(mon.mirrorOf) : " · off") : ""
    onOpenChanged: if (open) { selected = ""; refresh() }
    function refresh() { ls.running = true; info.running = true; md.running = true; sc.running = true; nl.running = true }
    function pick(name) { if (name === p.selected) return; p.selected = name; p.modes = []; p.refresh() }

    // monitors plugged in or out while the panel is open
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (p.open && /^monitor(added|removed)/.test(event.name)) settle.restart() }
    }

    Process { id: ls; command: [p.tool, "list"]; stdout: StdioCollector { onStreamFinished: {
        try { p.monitors = JSON.parse(this.text) } catch (e) { return }
        if (p.selected && !p.monitors.some(m => m.name === p.selected)) p.selected = ""   // unplugged
    } } }
    Process { id: info; command: [p.tool].concat(p.target()).concat(["info"])
        stdout: StdioCollector { onStreamFinished: { p.mon = JSON.parse(this.text); p.pending = p.mon.scale; p.res = p.mon.width + "x" + p.mon.height } } }
    Process { id: md; command: [p.tool].concat(p.target()).concat(["modes"]); stdout: StdioCollector { onStreamFinished: p.modes = JSON.parse(this.text) } }
    Process { id: sc; command: [p.tool].concat(p.target()).concat(["scales"]); stdout: StdioCollector { onStreamFinished: p.scales = this.text.trim().split("\n").map(Number) } }
    Process { id: nl; command: ["pgrep", "-x", "hyprsunset"]; onExited: code => p.night = code === 0 }
    Process { id: apply
        stderr: StdioCollector { id: err }
        onExited: code => {
            if (code !== 0) Quickshell.execDetached(["notify-send", "Display settings", err.text.trim() || "Could not update the monitor settings. Check monitors.lua."])
            if (p.queued.length) { const next = p.queued; p.queued = []; Qt.callLater(() => { apply.command = next; apply.running = true }) } else settle.restart()
        } }
    property var queued: []
    function run(args, all) {        // a change made while another is still applying waits for it
        const cmd = [p.tool].concat(all ? [] : p.target()).concat(args)
        if (apply.running) { queued = cmd; return }
        apply.command = cmd; apply.running = true
    }
    Timer { id: settle; interval: 600; onTriggered: p.refresh() }
    function setMode(resolution, hz) { p.run(["set", "mode", resolution + "@" + hz]) }

    Timer { interval: 1000; repeat: true; running: p.open && p.mon && p.mon.confirmSeconds > 0; onTriggered: p.refresh() }
    Heading { visible: p.mon && p.mon.confirmSeconds > 0; text: "KEEP THESE SETTINGS?"; value: p.mon ? p.mon.confirmSeconds + " s" : "" }
    Entry { visible: p.mon && p.mon.confirmSeconds > 0; text: "Keep display settings"; onClicked: p.run(["confirm"], true) }
    Entry { visible: p.mon && p.mon.confirmSeconds > 0; text: "Revert now"; onClicked: p.run(["revert"], true) }

    // ---- several monitors ----
    Heading { visible: p.multi; text: "ARRANGEMENT"; value: "drag · arrows · shift = free" }
    MonitorMap {
        visible: p.multi
        monitors: p.monitors
        selected: p.mon ? p.mon.name : ""
        onPicked: name => p.pick(name)
        onArranged: positions => p.run(["arrange"].concat(positions), true)
    }
    Choice {
        visible: p.multi
        options: [{ label: "Extend", value: "extend" }, { label: "Mirror", value: "mirror" },
                  { label: "Only " + (p.mon ? p.number(p.mon.name) : ""), value: "only" }]
        current: p.onCount > 1 ? "extend" : p.monitors.some(m => m.mirrorOf) ? "mirror" : p.onCount === 1 && p.monitors.some(m => !m.enabled) ? "only" : ""
        onPicked: v => p.run(["layout", v])
    }

    Heading { visible: p.multi; text: p.mon ? "SCREEN " + p.number(p.mon.name) + " · " + p.mon.name : "SCREEN" }
    Switcher {
        visible: p.multi
        text: "Use this screen"
        checked: p.selOn
        onToggled: p.run(["set", "enabled", p.selOn ? "off" : "on"])
    }
    Dropdown {
        visible: p.multi && p.selOn
        readonly property var others: p.monitors.filter(m => p.mon && m.name !== p.mon.name && m.enabled && !m.mirrorOf)
        model: ["Its own part of the desktop"].concat(others.map(m => "Same picture as " + m.number + " · " + m.label))
        currentIndex: p.selMirror ? 1 + others.findIndex(m => m.name === p.mon.mirrorOf) : 0
        onActivated: i => p.run(["set", "mirror", i === 0 ? "none" : others[i - 1].name])
    }

    // ---- the picked monitor ----
    Heading { visible: p.selOn; text: "RESOLUTION" }
    Dropdown {
        visible: p.selOn
        model: p.resList
        currentIndex: p.resList.indexOf(p.res)
        onActivated: i => {   // new resolution: use its highest refresh rate
            const m = p.modes[i]; p.res = m.resolution; p.setMode(m.resolution, m.rates[0])
        }
    }

    Heading { visible: p.selOn; text: "REFRESH RATE" }
    Dropdown {
        visible: p.selOn
        model: p.rateList
        currentIndex: p.mon ? p.rateList.indexOf(Math.round(p.mon.refreshRate) + " Hz") : -1
        onActivated: i => p.setMode(p.res, parseInt(p.rateList[i]))
    }

    // scale: drag freely; the label shows the nearest scale Hyprland supports on this monitor
    // (whole-pixel ones only, from `display scales`), applied when you let go
    function nearest(v) { return scales.reduce((a, b) => Math.abs(b - v) < Math.abs(a - v) ? b : a) }
    readonly property real minScale: scales[0]
    readonly property real maxScale: scales[scales.length - 1]
    property real dragPos: -1             // handle position while dragging (follows the mouse, not the snap)
    function scalePos(v) { return maxScale > minScale ? (v - minScale) / (maxScale - minScale) : 0 }
    function applyScaleNow() {
        if (p.mon && Math.abs(p.pending - p.mon.scale) > 0.001) p.run(["set", "scale", String(p.pending)])
    }
    Timer { id: applyScale; interval: 600; onTriggered: p.applyScaleNow() }
    Heading { visible: p.selOn && !p.selMirror; text: "SCALE"; value: (+p.pending.toFixed(2)) + "x" }
    Level {
        visible: p.selOn && !p.selMirror
        accessibleName: "Display scale"
        value: p.dragPos >= 0 ? p.dragPos : p.scalePos(p.pending)
        onMoved: v => {
            if (dragging) {
                p.dragPos = v
                p.pending = p.nearest(p.minScale + v * (p.maxScale - p.minScale))
            } else {                   // scroll wheel: one supported scale per notch, applied after a short pause
                const pos = p.scalePos(p.pending), dir = v > pos + 0.001 ? 1 : v < pos - 0.001 ? -1 : 0
                const i = p.scales.indexOf(p.nearest(p.pending)) + dir
                p.pending = p.scales[Math.max(0, Math.min(p.scales.length - 1, i))]
                applyScale.restart()
            }
        }
        onReleased: { p.dragPos = -1; applyScale.stop(); p.applyScaleNow() }
    }

    Heading { visible: p.selOn && !p.selMirror; text: "ROTATION" }
    Choice {
        visible: p.selOn && !p.selMirror
        options: [{ label: "Normal", value: 0 }, { label: "90°", value: 90 }, { label: "180°", value: 180 }, { label: "270°", value: 270 }]
        current: p.mon ? p.mon.rotation : 0
        onPicked: v => p.run(["set", "rotation", String(v)])
    }

    // HDR is never switched on by apps (cm_auto_hdr = 0); it's on all the time or off all the time.
    // Only shown for monitors that can do it (or still have it on, so it can be turned off).
    readonly property bool hdrShown: p.selOn && p.mon && (p.mon.hdrSupported || p.mon.hdr)
    Heading { visible: p.hdrShown; text: "HDR" }
    Switcher {
        visible: p.hdrShown
        text: "HDR (always on)"
        checked: p.mon ? p.mon.hdr : false
        onToggled: p.run(["set", "hdr", p.mon && p.mon.hdr ? "off" : "on"])
    }
    // brightness of normal (non-HDR) content while HDR is on, applied when you let go
    property int sdrPending: 250
    onMonChanged: if (mon && mon.sdr) sdrPending = mon.sdr
    Timer { id: applySdr; interval: 450
        onTriggered: if (p.mon && p.sdrPending !== p.mon.sdr) p.run(["set", "sdr", String(p.sdrPending)]) }
    Heading { visible: p.hdrShown && p.mon.hdr; text: "SDR BRIGHTNESS"; value: p.sdrPending + " nits" }
    Level {
        accessibleName: "SDR brightness"
        visible: p.hdrShown && p.mon.hdr
        value: (p.sdrPending - 80) / 320
        onMoved: v => { p.sdrPending = Math.round((80 + v * 320) / 10) * 10; applySdr.restart() }
    }

    Heading { text: "NIGHT LIGHT" }
    Switcher {
        text: "Warm colors"
        checked: p.night
        onToggled: { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/toggle-nightlight"]); p.night = !p.night }
    }

    Heading { text: "SETTINGS" }
    Entry {
        glyph: 0xF03EB
        text: "Open display settings file"
        onClicked: { Quickshell.execDetached(["foot", "-e", "nvim", Quickshell.env("HOME") + "/.config/hypr/monitors.lua"]); p.closeRequested() }
    }
}
