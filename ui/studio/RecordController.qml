import Quickshell
import Quickshell.Io
import QtQuick

Item {
    id: root

    signal opened()
    signal hudEvent(string kind)

    readonly property string _xdgConfig: Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") || "") + "/.config")
    readonly property string configDir: _xdgConfig + "/enyxma"
    readonly property string configPath: configDir + "/record.json"

    property bool isOpen: Quickshell.env("ENYXMA_RECORD_OPEN_ON_START") === "1"
    property string activeTab: "capture"
    property bool showAdvanced: false

    // Live daemon state
    property string status: "idle"
    property int elapsedMs: 0
    property string targetLabel: ""
    property int activeFps: 60
    property bool replayRunning: false
    property int replayBufferSeconds: 60
    property bool exportActive: false
    property string exportPreset: ""
    property string expandedExportPath: ""
    property string lastSavedPath: ""
    property string lastError: ""

    // Probed devices and history
    property var monitors: []
    property string focusedMonitor: ""
    property var windows: []
    property string selectedWindowGeom: ""
    property bool rnnoiseAvailable: false
    property var historyItems: []

    // Persistent preferences
    property string target: "screen"
    property string selectedMonitor: ""
    property int fps: 60
    property string codec: "h264"
    property string quality: "very_high"
    property bool desktopAudio: true
    property bool micAudio: false
    property bool noiseSuppression: true
    property bool cursor: true
    property bool copyPath: false
    property bool showReticle: true
    property bool showOsd: true
    property int countdownSecs: 0
    property int replaySeconds: 60
    property string recordingsDir: ""

    // Active region coordinates parsed from targetLabel ("region:WxH+X+Y")
    property var activeRegion: null

    // Privacy-safe action HUD OSD
    property string osdBadge: ""
    property string osdText: ""
    property bool osdVisible: false
    property bool _watchInitialized: false

    // Countdown & capture sequencing
    property int countdownValue: 0
    property string _pendingRegion: ""
    property bool _configLoaded: false
    property string copiedPath: ""

    function open() {
        root.isOpen = true
        root.opened()
        root.refreshDevices()
        root.refreshHistory()
    }

    function close() {
        root.isOpen = false
    }

    function toggle() {
        if (root.isOpen) root.close()
        else root.open()
    }

    function triggerOsd(badge, text) {
        if (!root.showOsd) return
        root.osdBadge = String(badge || "")
        root.osdText = String(text || "")
        root.osdVisible = true
        osdHideTimer.restart()
    }

    function escapePressed() {
        if (root.countdownValue > 0) {
            countdownTimer.stop()
            postCountdownTimer.stop()
            root.countdownValue = 0
            root._pendingRegion = ""
            return
        }
        if (root.isOpen) root.close()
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

    function formatBytes(bytes) {
        var b = Number(bytes || 0)
        if (b < 1024) return b + " B"
        if (b < 1024 * 1024) return (b / 1024).toFixed(1) + " KB"
        if (b < 1024 * 1024 * 1024) return (b / (1024 * 1024)).toFixed(1) + " MB"
        return (b / (1024 * 1024 * 1024)).toFixed(2) + " GB"
    }

    function saveConfig() {
        var payload = {
            target: root.target,
            fps: root.fps,
            codec: root.codec,
            quality: root.quality,
            desktop_audio: root.desktopAudio,
            mic_audio: root.micAudio,
            noise_suppression: root.noiseSuppression,
            cursor: root.cursor,
            copy_path: root.copyPath,
            show_reticle: root.showReticle,
            show_osd: root.showOsd,
            countdown_secs: root.countdownSecs,
            replay_seconds: root.replaySeconds,
            recordings_dir: root.recordingsDir.length > 0 ? root.recordingsDir : null
        }
        try {
            configFile.setText(JSON.stringify(payload, null, 2))
        } catch (e) {
            console.warn("RecordController: config save error", e)
        }
    }

    function _loadConfig(raw) {
        root._configLoaded = true
        try {
            var s = String(raw || "").trim()
            if (!s) return
            var d = JSON.parse(s)
            if (!d || typeof d !== "object") return
            if (d.target === "screen" || d.target === "portal" || d.target === "region") root.target = d.target
            if (typeof d.fps === "number" && d.fps > 0) root.fps = Math.round(d.fps)
            if (d.codec === "h264" || d.codec === "hevc" || d.codec === "av1") root.codec = d.codec
            if (d.quality === "medium" || d.quality === "high" || d.quality === "very_high" || d.quality === "ultra") root.quality = d.quality
            if (typeof d.desktop_audio === "boolean") root.desktopAudio = d.desktop_audio
            if (typeof d.mic_audio === "boolean") root.micAudio = d.mic_audio
            if (typeof d.noise_suppression === "boolean") root.noiseSuppression = d.noise_suppression
            if (typeof d.cursor === "boolean") root.cursor = d.cursor
            if (typeof d.copy_path === "boolean") root.copyPath = d.copy_path
            if (typeof d.show_reticle === "boolean") root.showReticle = d.show_reticle
            if (typeof d.show_osd === "boolean") root.showOsd = d.show_osd
            if (typeof d.countdown_secs === "number") root.countdownSecs = d.countdown_secs === 3 ? 3 : 0
            if (typeof d.replay_seconds === "number" && d.replay_seconds >= 5) root.replaySeconds = Math.round(d.replay_seconds)
            if (typeof d.recordings_dir === "string") root.recordingsDir = d.recordings_dir
        } catch (e) {
            console.warn("RecordController: config parse error", e)
        }
    }

    function setPref(fn) {
        fn()
        root.saveConfig()
    }

    function refreshDevices() {
        if (devicesProc.running) return
        devicesProc.running = true
    }

    function refreshHistory() {
        if (historyProc.running) return
        historyProc.running = true
    }

    function requestStart() {
        if (root.status !== "idle") return
        root.saveConfig()
        root.isOpen = false
        preCaptureTimer.restart()
    }

    function _continueAfterTarget() {
        if (root.countdownSecs > 0) {
            root.countdownValue = root.countdownSecs
            countdownTimer.restart()
        } else {
            root.dispatchStart()
        }
    }

    function _cliQuality(q) {
        if (q === "very_high") return "very-high"
        return q
    }

    function dispatchStart() {
        var useWindowGeom = (root.target === "portal" && root.selectedWindowGeom.length > 0)
        var effectiveTarget = useWindowGeom ? "region" : root.target
        var args = [
            "enyxma-record", "start",
            "--quiet-start",
            "--target", effectiveTarget,
            "--fps", String(root.fps),
            "--codec", root.codec,
            "--quality", root._cliQuality(root.quality)
        ]
        if (effectiveTarget === "screen" && root.selectedMonitor.length > 0) {
            args.push("--output")
            args.push(root.selectedMonitor)
        }
        if (useWindowGeom) {
            args.push("--region")
            args.push(root.selectedWindowGeom)
        } else if (root.target === "region" && root._pendingRegion.length > 0) {
            args.push("--region")
            args.push(root._pendingRegion)
        }
        if (!root.desktopAudio) args.push("--no-desktop-audio")
        if (root.micAudio) args.push("--mic")
        if (!root.noiseSuppression) args.push("--no-denoise")
        if (!root.cursor) args.push("--no-cursor")
        if (root.copyPath) args.push("--copy-path")

        root._pendingRegion = ""
        Quickshell.execDetached(args)
    }

    function stopRecording() {
        Quickshell.execDetached(["enyxma-record", "stop"])
    }

    function togglePause() {
        Quickshell.execDetached(["enyxma-record", "pause"])
    }

    function discardRecording() {
        Quickshell.execDetached(["enyxma-record", "discard"])
    }

    function toggleReplay() {
        root.saveConfig()
        if (root.replayRunning) {
            Quickshell.execDetached(["enyxma-record", "replay", "stop"])
        } else {
            var args = [
                "enyxma-record", "replay", "start",
                "--fps", String(root.fps),
                "--buffer-seconds", String(root.replaySeconds)
            ]
            if (root.selectedMonitor.length > 0) {
                args.push("--output")
                args.push(root.selectedMonitor)
            }
            if (!root.desktopAudio) args.push("--no-desktop-audio")
            if (root.micAudio) args.push("--mic")
            if (!root.noiseSuppression) args.push("--no-denoise")
            Quickshell.execDetached(args)
        }
    }

    function saveReplay() {
        Quickshell.execDetached(["enyxma-record", "replay", "save"])
    }

    function openFile(path) {
        if (!path) return
        Quickshell.execDetached(["xdg-open", path])
    }

    function copyFile(path) {
        if (!path) return
        Quickshell.execDetached(["enyxma-record", "copy", path])
        root.copiedPath = path
        copiedResetTimer.restart()
    }

    function deleteHistoryItem(path) {
        if (!path || deleteProc.running) return
        deleteProc.command = ["enyxma-record", "delete", path]
        deleteProc.running = true
    }

    function clearError() {
        root.lastError = ""
        Quickshell.execDetached(["enyxma-record", "clear-error"])
    }

    function startExport(path, preset) {
        if (!path || !preset) return
        root.expandedExportPath = ""
        Quickshell.execDetached(["enyxma-record", "export", path, "--preset", preset])
    }

    function openFolder() {
        Quickshell.execDetached(["enyxma-record", "open-dir"])
    }

    function _handleWatchLine(line) {
        var s = String(line || "").trim()
        if (!s) return
        try {
            var d = JSON.parse(s)
            if (!d || typeof d !== "object") return
            var st = (typeof d.state === "object" && d.state !== null) ? d.state : d
            var prevStatus = root.status
            var rawStatus = typeof st.status === "string" ? st.status : "idle"
            var nextStatus = (rawStatus === "idle" || rawStatus === "recording" || rawStatus === "paused" || rawStatus === "saving") ? rawStatus : "idle"
            root.status = nextStatus
            if (typeof st.elapsed_ms === "number") root.elapsedMs = st.elapsed_ms
            root.targetLabel = st.target_label ? String(st.target_label) : ""
            root.activeFps = typeof st.fps === "number" ? st.fps : root.fps
            root.replayRunning = st.replay_running === true
            if (typeof st.replay_buffer_seconds === "number") root.replayBufferSeconds = st.replay_buffer_seconds
            root.exportActive = st.export_active === true
            root.exportPreset = st.export_preset ? String(st.export_preset) : ""
            var prevSaved = root.lastSavedPath
            root.lastSavedPath = st.last_saved_path ? String(st.last_saved_path) : ""
            root.lastError = st.last_error ? String(st.last_error) : ""

            var m = (nextStatus === "recording" || nextStatus === "paused")
                ? root.targetLabel.match(/^region:(\d+)x(\d+)\+(\d+)\+(\d+)$/)
                : null
            if (m) {
                root.activeRegion = {
                    w: parseInt(m[1], 10),
                    h: parseInt(m[2], 10),
                    x: parseInt(m[3], 10),
                    y: parseInt(m[4], 10)
                }
            } else {
                root.activeRegion = null
            }

            if (root._watchInitialized) {
                if (prevStatus === "recording" && nextStatus === "paused") {
                    root.hudEvent("paused")
                } else if (prevStatus === "paused" && nextStatus === "recording") {
                    root.hudEvent("resumed")
                } else if (root.lastSavedPath !== "" && root.lastSavedPath !== prevSaved && root.replayRunning && nextStatus === "idle") {
                    root.hudEvent("replay_saved")
                }
            }
            root._watchInitialized = true

            if (root.lastSavedPath !== "" && root.lastSavedPath !== prevSaved) {
                root.refreshHistory()
            }
        } catch (e) {
            console.warn("RecordController: watch JSON error", e)
        }
    }

    Component.onCompleted: {
        mkdirConfigProc.running = true
        watchProc.running = true
        if (root.isOpen) {
            root.refreshDevices()
            root.refreshHistory()
        }
    }

    Process {
        id: mkdirConfigProc
        running: false
        command: ["mkdir", "-p", root.configDir]
        onExited: configFile.reload()
    }

    FileView {
        id: configFile
        path: root.configPath
        printErrors: false
        blockLoading: false
        onLoaded: root._loadConfig(configFile.text())
        onLoadFailed: {
            if (!root._configLoaded) {
                root._configLoaded = true
                root.saveConfig()
            }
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
        onExited: watchReconnectTimer.restart()
    }

    Timer {
        id: watchReconnectTimer
        interval: 2000
        repeat: false
        onTriggered: watchProc.running = true
    }

    Process {
        id: devicesProc
        running: false
        command: ["enyxma-record", "devices", "--json"]
        stdout: StdioCollector { id: devicesOut }
        onExited: (code) => {
            if (code !== 0) return
            try {
                var d = JSON.parse(devicesOut.text || "{}")
                if (d && d.devices) {
                    var mons = Array.isArray(d.devices.monitors) ? d.devices.monitors : []
                    root.monitors = mons
                    root.focusedMonitor = d.devices.focused_monitor ? String(d.devices.focused_monitor) : ""
                    root.rnnoiseAvailable = d.devices.rnnoise_available === true
                    if (root.selectedMonitor === "" && root.focusedMonitor !== "") {
                        root.selectedMonitor = root.focusedMonitor
                    }
                    var wins = Array.isArray(d.devices.windows) ? d.devices.windows : []
                    root.windows = wins
                    var found = false
                    for (var wi = 0; wi < wins.length; wi++) {
                        if (String(wins[wi].geometry || "") === root.selectedWindowGeom) {
                            found = true
                            break
                        }
                    }
                    if (!found) {
                        root.selectedWindowGeom = wins.length > 0 ? String(wins[0].geometry || "") : ""
                    }
                }
            } catch (e) {
                console.warn("RecordController: devices parse error", e)
            }
        }
    }

    Process {
        id: historyProc
        running: false
        command: ["enyxma-record", "history", "--limit", "15", "--json"]
        stdout: StdioCollector { id: historyOut }
        onExited: (code) => {
            if (code !== 0) return
            try {
                var d = JSON.parse(historyOut.text || "{}")
                if (d && Array.isArray(d.history)) {
                    var list = []
                    for (var i = 0; i < d.history.length; i++) {
                        var item = d.history[i]
                        var p = String(item.path || "")
                        var parts = p.split("/")
                        var fname = parts.length > 0 ? parts[parts.length - 1] : p
                        list.push({
                            path: p,
                            name: fname,
                            kind: String(item.kind || "regular"),
                            sizeLabel: root.formatBytes(item.size_bytes || 0)
                        })
                    }
                    root.historyItems = list
                }
            } catch (e) {
                console.warn("RecordController: history parse error", e)
            }
        }
    }

    Timer {
        id: preCaptureTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (root.target === "region") {
                slurpProc.running = true
            } else {
                root._pendingRegion = ""
                root._continueAfterTarget()
            }
        }
    }

    Process {
        id: slurpProc
        running: false
        command: ["slurp", "-f", "%wx%h+%x+%y"]
        stdout: StdioCollector { id: slurpOut }
        onExited: (code) => {
            if (code !== 0) {
                root._pendingRegion = ""
                return
            }
            var geom = (slurpOut.text || "").trim()
            if (geom === "") {
                root._pendingRegion = ""
                return
            }
            root._pendingRegion = geom
            root._continueAfterTarget()
        }
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.countdownValue > 1) {
                root.countdownValue -= 1
            } else {
                countdownTimer.stop()
                root.countdownValue = 0
                postCountdownTimer.restart()
            }
        }
    }

    Timer {
        id: postCountdownTimer
        interval: 120
        repeat: false
        onTriggered: root.dispatchStart()
    }

    Timer {
        id: copiedResetTimer
        interval: 1600
        repeat: false
        onTriggered: root.copiedPath = ""
    }

    Timer {
        id: osdHideTimer
        interval: 1500
        repeat: false
        onTriggered: root.osdVisible = false
    }

    Process {
        id: deleteProc
        running: false
        onExited: root.refreshHistory()
    }
}

