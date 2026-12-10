import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Panel {
    id: p
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    // microphones and other inputs (not the "monitor" of an output, which only records what is playing)
    readonly property var inputs: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio && !/\.monitor$/.test(n.name || ""))
    // Friendly names; if two outputs would get the same name, show their real names instead
    function desc(n) { return n ? (n.description || n.nickname || n.name) : "" }
    function isHdmi(n) { return /\bHDMI\b|DisplayPort/i.test(desc(n)) }
    function friendly(n) { return isHdmi(n) ? "Monitor (HDMI)" : /Analog/i.test(desc(n)) ? "Speakers" : desc(n) }
    function nice(n) {
        if (!n) return "No output"
        const f = friendly(n)
        return outputs.filter(o => friendly(o) === f).length > 1 ? desc(n) : f
    }
    function isHeadset(n) { return /headset|headphone|bluez|bluetooth/i.test(desc(n) + " " + (n ? n.name : "")) }
    function isUsb(n) { return /usb/i.test(n ? n.name : "") }
    function friendlyIn(n) {
        const d = desc(n)
        return /Analog|Digital Microphone|Internal|Built-in/i.test(d) && !isUsb(n) && !isHeadset(n) ? "Built-in microphone" : d
    }
    function niceIn(n) {
        if (!n) return "No microphone"
        const f = friendlyIn(n)
        return inputs.filter(o => friendlyIn(o) === f).length > 1 ? desc(n) : f
    }
    function pct(n) { return n && n.audio ? Math.round(n.audio.volume * 100) + "%" : "" }

    title: "Sound"
    glyph: sink && sink.audio && sink.audio.muted ? 0xF0581 : 0xF057E
    subtitle: nice(sink)

    PwObjectTracker { objects: [ p.sink, p.source ] }

    Heading { text: "VOLUME"; value: p.sink && p.sink.audio && p.sink.audio.muted ? "Muted" : p.pct(p.sink) }
    Row {
        width: parent.width; spacing: 12
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.icon(p.sink && p.sink.audio && p.sink.audio.muted ? 0xF0581 : 0xF057E)
            color: Theme.fg; font.family: Theme.font; font.pixelSize: 18
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (p.sink && p.sink.audio) p.sink.audio.muted = !p.sink.audio.muted }
        }
        Level {
            width: parent.width - 32
            accessibleName: "Output volume"
            value: p.sink && p.sink.audio ? Math.min(1, p.sink.audio.volume) : 0
            onMoved: v => { if (p.sink && p.sink.audio) { p.sink.audio.muted = false; p.sink.audio.volume = v } }
        }
    }

    Heading { text: "OUTPUT" }
    Column {
        width: parent.width; spacing: 2
        Repeater {
            model: p.outputs
            delegate: Entry {
                required property var modelData
                glyph: p.isHdmi(modelData) ? 0xF0379 : 0xF04C3
                text: p.nice(modelData)
                active: modelData === p.sink
                detail: active ? "In use" : ""
                onClicked: Pipewire.preferredDefaultAudioSink = modelData
            }
        }
    }

    Heading { text: "MICROPHONE"; value: p.source && p.source.audio && p.source.audio.muted ? "Muted" : p.pct(p.source) }
    Row {
        width: parent.width; spacing: 12
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.icon(p.source && p.source.audio && p.source.audio.muted ? 0xF036D : 0xF036C)
            color: Theme.fg; font.family: Theme.font; font.pixelSize: 18
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (p.source && p.source.audio) p.source.audio.muted = !p.source.audio.muted }
        }
        Level {
            width: parent.width - 32
            accessibleName: "Microphone volume"
            value: p.source && p.source.audio ? Math.min(1, p.source.audio.volume) : 0
            onMoved: v => { if (p.source && p.source.audio) { p.source.audio.muted = false; p.source.audio.volume = v } }
        }
    }

    Heading { text: "INPUT" }
    Column {
        width: parent.width; spacing: 2
        Repeater {
            model: p.inputs
            delegate: Entry {
                required property var modelData
                glyph: p.isHeadset(modelData) ? 0xF02CB : 0xF036C
                text: p.niceIn(modelData)
                active: modelData === p.source
                detail: active ? "In use" : ""
                onClicked: Pipewire.preferredDefaultAudioSource = modelData
            }
        }
        Text {
            visible: p.inputs.length === 0
            text: "No microphone found"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12
        }
    }
}
