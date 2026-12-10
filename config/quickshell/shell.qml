// One Quickshell process: password dialog + top-bar panels.
// Toggle a panel: qs ipc call panel toggle sound|bluetooth|network
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: shell
    property string current: ""
    property string lastClosed: ""
    property double closedAt: 0
    function close() { if (current !== "") { lastClosed = current; closedAt = Date.now() } current = "" }
    function toggle(name) {
        // clicking the bar icon of an open panel: the outside-click already closed it, don't reopen
        if (current === "" && lastClosed === name && Date.now() - closedAt < 350) return
        if (current === name) close(); else current = name
    }

    Polkit {}
    Background {}
    Screensaver {}
    FullscreenQuiet {}
    Dock {}
    WindowHeader {}
    Customize { id: customize }
    SoundPanel     { open: shell.current === "sound";     onCloseRequested: shell.close() }
    BluetoothPanel { open: shell.current === "bluetooth"; onCloseRequested: shell.close() }
    NetworkPanel   { open: shell.current === "network";   onCloseRequested: shell.close() }
    DisplayConfirm { id: confirm; onFinished: if (display.open) display.refresh() }
    DisplayPanel   { id: display; open: shell.current === "display"; grabWith: confirm.windows; onCloseRequested: shell.close() }
    SpeedTest      { id: speedtest }
    DisplayBadges  { shown: shell.current === "display" && display.multi; monitors: display.monitors; selected: display.mon ? display.mon.name : "" }
    PowerPanel     { open: shell.current === "power";     onCloseRequested: shell.close() }

    IpcHandler {
        target: "panel"
        function toggle(name: string): void { shell.toggle(name) }
        function close(): void { shell.close() }
    }
    IpcHandler {
        target: "speedtest"
        function open(): void { shell.close(); speedtest.show() }
        function close(): void { speedtest.close() }
    }
    IpcHandler {
        target: "customize"
        function open(): void { customize.open = true }
        function toggle(): void { customize.open = !customize.open }
        function page(n: int): void { customize.tab = n; customize.open = true }   // 0 background · 1 animation · 2 windows · 3 bar · 4 dock · 5 window header
    }
}
