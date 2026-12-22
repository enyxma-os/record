import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    readonly property string _xdgConfig: Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") || "") + "/.config")
    readonly property string _configDir: _xdgConfig + "/enyxma"

    readonly property string _sysLocale: String(Quickshell.env("LC_ALL") || Quickshell.env("LANG") || "en_US.UTF-8").toLowerCase()
    property bool isSolid: false
    property color _solidAccent: "#f0b429"
    property string lang: _sysLocale.indexOf("tr") === 0 ? "tr" : "en"
    property bool reduceMotion: false
    property color _dynPrimary: "#38bdf8"
    property color _dynSurfaceContainer: "#151b28"
    property color _dynSurfaceFg: "#e6e9f0"
    property color _dynOutline: "#3a4356"
    property color _dynDanger: "#f43f5e"

    property string status: "idle"
    property int elapsedMs: 0
    property bool replayRunning: false
    property int replayBufferSeconds: 60

    readonly property bool isRecording: status === "recording"
    readonly property bool isBusy: status !== "idle"
    readonly property color accentColor: isSolid ? _solidAccent : _dynPrimary
    readonly property color dangerColor: isSolid ? "#e11d48" : _dynDanger
    readonly property color surfaceColor: isSolid ? "#11141c" : _dynSurfaceContainer
    readonly property color textColor: isSolid ? "#e2e8f0" : _dynSurfaceFg
    readonly property color outlineColor: isSolid ? "#222834" : _dynOutline

    visible: true
    Layout.fillHeight: root.isSolid
    implicitWidth: pillRect.implicitWidth
    implicitHeight: root.isSolid ? 33 : 24

    onStatusChanged: _reloadTheme()
    onReplayRunningChanged: _reloadTheme()

    function _reloadTheme() {
        hyprColorsFile.reload()
        colorsFile.reload()
        settingsFile.reload()
    }

    function formatDuration(ms) {
        var total = Math.max(0, Math.floor(ms / 1000))
        var hrs = Math.floor(total / 3600)
        var mins = Math.floor((total % 3600) / 60)
        var secs = total % 60
        var mm = (mins < 10 ? "0" : "") + mins
        var ss = (secs < 10 ? "0" : "") + secs
        if (hrs > 0) return hrs + ":" + mm + ":" + ss
        return mm + ":" + ss
    }

    function _handleWatchLine(line) {
        var s = String(line || "").trim()
        if (!s) return
        try {
            var d = JSON.parse(s)
            if (!d || typeof d !== "object") return
            var st = (typeof d.state === "object" && d.state !== null) ? d.state : d
            var rawStatus = typeof st.status === "string" ? st.status : "idle"
            if (rawStatus === "idle" || rawStatus === "recording" || rawStatus === "paused" || rawStatus === "saving") {
                root.status = rawStatus
            } else {
                root.status = "idle"
            }
            if (typeof st.elapsed_ms === "number") root.elapsedMs = st.elapsed_ms
            root.replayRunning = st.replay_running === true
            if (typeof st.replay_buffer_seconds === "number") root.replayBufferSeconds = st.replay_buffer_seconds
        } catch (e) {}
    }

    Component.onCompleted: {
        watchProc.running = true
        _reloadTheme()
    }

    FileView {
        id: hyprColorsFile
        path: root._xdgConfig + "/hypr/colors.lua"
        printErrors: false
        blockLoading: false
        watchChanges: true
        onFileChanged: hyprColorsFile.reload()
        onLoaded: {
            var s = String(hyprColorsFile.text() || "")
            if (/style_profile\s*=\s*"(solid|sharp)"/.test(s) || /preset\s*=\s*"gotham"/.test(s)) {
                root.isSolid = true
            } else if (/style_profile\s*=\s*"(glass|rounded)"/.test(s) || /preset\s*=\s*"dynamic"/.test(s)) {
                root.isSolid = false
            }
            var m = s.match(/accent_solid\s*=\s*"(#[0-9a-fA-F]{6})"/)
            if (m && m[1]) root._solidAccent = m[1]
        }
    }

    FileView {
        id: colorsFile
        path: root._configDir + "/colors.json"
        printErrors: false
        blockLoading: false
        watchChanges: true
        onFileChanged: colorsFile.reload()
        onLoaded: {
            try {
                var d = JSON.parse(String(colorsFile.text() || "").trim() || "{}")
                var re = /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
                if (d.styleProfile === "solid" || d.styleProfile === "sharp" || d.preset === "gotham") {
                    root.isSolid = true
                } else if (d.styleProfile === "glass" || d.styleProfile === "rounded" || d.preset === "dynamic") {
                    root.isSolid = false
                }
                if (typeof d.primary === "string" && re.test(d.primary)) {
                    root._dynPrimary = d.primary
                    root._solidAccent = d.primary
                }
                if (typeof d.surfaceContainer === "string" && re.test(d.surfaceContainer)) root._dynSurfaceContainer = d.surfaceContainer
                if (typeof d.surfaceFg === "string" && re.test(d.surfaceFg)) root._dynSurfaceFg = d.surfaceFg
                if (typeof d.outline === "string" && re.test(d.outline)) root._dynOutline = d.outline
                if (typeof d.danger === "string" && re.test(d.danger)) root._dynDanger = d.danger
            } catch (e) {}
        }
    }

    FileView {
        id: settingsFile
        path: root._configDir + "/settings.json"
        printErrors: false
        blockLoading: false
        watchChanges: true
        onFileChanged: settingsFile.reload()
        onLoaded: {
            try {
                var d = JSON.parse(String(settingsFile.text() || "").trim() || "{}")
                if (d.language === "en" || d.language === "tr") root.lang = d.language
                if (typeof d.reduceMotion === "boolean") root.reduceMotion = d.reduceMotion
                if (d.styleProfile === "solid" || d.styleProfile === "sharp") root.isSolid = true
                else if (d.styleProfile === "glass" || d.styleProfile === "rounded") root.isSolid = false
            } catch (e) {}
        }
    }

    Process {
        id: watchProc
        running: false
        command: ["enyxma-record", "watch"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (data) => root._handleWatchLine(data)
        }
        onExited: reconnectTimer.restart()
    }

    Timer {
        id: reconnectTimer
        interval: 2000
        repeat: false
        onTriggered: watchProc.running = true
    }

    Rectangle {
        id: pillRect
        y: root.isSolid ? 0 : Math.round((parent.height - height) / 2)
        implicitWidth: row.implicitWidth + (root.isSolid ? 16 : 14)
        height: root.isSolid && parent ? parent.height : 24
        radius: root.isSolid ? 0 : 12
        color: root.isSolid
            ? (root.isBusy ? Qt.rgba(0.15, 0.18, 0.25, 0.90) : (ma.containsMouse ? Qt.rgba(0.12, 0.14, 0.20, 0.78) : "transparent"))
            : (ma.containsMouse ? Qt.lighter(root.surfaceColor, 1.18) : root.surfaceColor)
        border.width: root.isSolid ? 0 : 1
        border.color: root.isRecording
            ? root.dangerColor
            : (root.status === "paused" || root.status === "saving" || root.replayRunning ? root.accentColor : root.outlineColor)

        Rectangle {
            visible: root.isSolid && (root.isBusy || root.replayRunning)
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 2
            color: root.isRecording ? root.dangerColor : root.accentColor
        }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                visible: root.isRecording || (root.status === "idle" && !root.replayRunning)
                width: 7
                height: 7
                radius: root.isSolid ? 0 : 4
                color: root.isRecording ? root.dangerColor : root.accentColor

                SequentialAnimation on opacity {
                    running: root.isRecording && !root.reduceMotion
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.25; duration: 650 }
                    NumberAnimation { from: 0.25; to: 1.0; duration: 650 }
                }
            }

            Text {
                visible: root.status === "paused" || root.status === "saving" || (root.status === "idle" && root.replayRunning)
                text: root.status === "paused" ? "⏸" : (root.status === "saving" ? "…" : "↺")
                color: root.accentColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 10
                font.bold: true
            }

            Text {
                text: {
                    if (root.status === "saving") return root.lang === "en" ? "SAVING" : "KAYDEDİLİYOR"
                    if (root.isBusy) return root.formatDuration(root.elapsedMs)
                    if (root.replayRunning) return root.replayBufferSeconds + "s"
                    return root.lang === "en" ? "REC" : "KAYIT"
                }
                color: root.textColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                font.bold: true
            }
        }

        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (mouse.button === Qt.MiddleButton) {
                    if (root.status === "recording" || root.status === "paused") {
                        Quickshell.execDetached(["enyxma-record", "pause"])
                    }
                } else if (mouse.button === Qt.RightButton) {
                    if (root.status === "recording" || root.status === "paused") {
                        Quickshell.execDetached(["enyxma-record", "stop"])
                    } else if (root.replayRunning) {
                        Quickshell.execDetached(["enyxma-record", "replay", "save"])
                    }
                } else {
                    Quickshell.execDetached(["enyxma-record", "panel", "toggle"])
                }
            }
        }
    }
}
