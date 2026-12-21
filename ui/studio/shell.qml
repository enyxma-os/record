import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // On-demand acildiginda panel kapali ve kayit bosta iken 5 sn sonra bellekten cik
    readonly property bool onDemandMode: Quickshell.env("ENYXMA_RECORD_OPEN_ON_START") === "1"

    Timer {
        id: idleExitTimer
        interval: 5000
        repeat: false
        running: root.onDemandMode
            && !recordCtrl.isOpen
            && recordCtrl.countdownValue === 0
            && !recordCtrl.osdVisible
            && recordCtrl.status === "idle"
        onTriggered: Qt.quit()
    }

    RecordTheme {
        id: recordTheme
    }

    RecordController {
        id: recordCtrl
        onOpened: recordTheme.reload()
        onHudEvent: (kind) => {
            if (kind === "paused") {
                recordCtrl.triggerOsd("⏸", recordTheme.t("Kayıt Duraklatıldı", "Recording Paused"))
            } else if (kind === "resumed") {
                recordCtrl.triggerOsd("▶", recordTheme.t("Kayıt Devam Ediyor", "Recording Resumed"))
            } else if (kind === "replay_saved") {
                recordCtrl.triggerOsd("★", recordTheme.t("Son An Kaydedildi", "Moment Saved"))
            }
        }
    }

    IpcHandler {
        target: "record-studio"

        function toggle(): void { recordCtrl.toggle() }
        function open(): void { recordCtrl.open() }
        function close(): void { recordCtrl.close() }
        function showOsd(badge: string, text: string): void { recordCtrl.triggerOsd(badge, text) }
    }

    // ── Click-Through Outside-Box Corner Reticle (LazyLoaded) ────────
    LazyLoader {
        active: recordCtrl.showReticle
            && recordCtrl.activeRegion !== null
            && (recordCtrl.status === "recording" || recordCtrl.status === "paused")

        PanelWindow {
            id: reticleWin

            visible: true
            anchors { top: true; left: true; right: true; bottom: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "enyxma-record-reticle"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            readonly property int rx: recordCtrl.activeRegion ? Math.max(0, recordCtrl.activeRegion.x - 4) : 0
            readonly property int ry: recordCtrl.activeRegion ? Math.max(0, recordCtrl.activeRegion.y - 4) : 0
            readonly property int rw: recordCtrl.activeRegion ? Math.min(reticleWin.width - rx, recordCtrl.activeRegion.w + 8) : 0
            readonly property int rh: recordCtrl.activeRegion ? Math.min(reticleWin.height - ry, recordCtrl.activeRegion.h + 8) : 0
            readonly property color strokeCol: recordCtrl.status === "paused" ? recordTheme.accent : recordTheme.danger
            readonly property int arm: 18
            readonly property int thick: 2

            Item {
                visible: reticleWin.rw > 20 && reticleWin.rh > 20
                x: reticleWin.rx
                y: reticleWin.ry
                width: reticleWin.rw
                height: reticleWin.rh

                // Top-left
                Rectangle { x: 0; y: 0; width: reticleWin.arm; height: reticleWin.thick; color: reticleWin.strokeCol }
                Rectangle { x: 0; y: 0; width: reticleWin.thick; height: reticleWin.arm; color: reticleWin.strokeCol }

                // Top-right
                Rectangle { x: parent.width - reticleWin.arm; y: 0; width: reticleWin.arm; height: reticleWin.thick; color: reticleWin.strokeCol }
                Rectangle { x: parent.width - reticleWin.thick; y: 0; width: reticleWin.thick; height: reticleWin.arm; color: reticleWin.strokeCol }

                // Bottom-left
                Rectangle { x: 0; y: parent.height - reticleWin.thick; width: reticleWin.arm; height: reticleWin.thick; color: reticleWin.strokeCol }
                Rectangle { x: 0; y: parent.height - reticleWin.arm; width: reticleWin.thick; height: reticleWin.arm; color: reticleWin.strokeCol }

                // Bottom-right
                Rectangle { x: parent.width - reticleWin.arm; y: parent.height - reticleWin.thick; width: reticleWin.arm; height: reticleWin.thick; color: reticleWin.strokeCol }
                Rectangle { x: parent.width - reticleWin.thick; y: parent.height - reticleWin.arm; width: reticleWin.thick; height: reticleWin.arm; color: reticleWin.strokeCol }
            }
        }
    }

    // ── Click-Through Privacy-Safe Action HUD OSD (LazyLoaded) ───────
    LazyLoader {
        active: recordCtrl.osdVisible

        PanelWindow {
            id: osdWin

            visible: true
            anchors { bottom: true }
            margins { bottom: 56 }
            implicitWidth: osdPill.implicitWidth + 4
            implicitHeight: 40
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "enyxma-record-osd"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Rectangle {
                id: osdPill
                anchors.centerIn: parent
                implicitWidth: osdRow.implicitWidth + 24
                implicitHeight: 36
                radius: recordTheme.radiusBtn
                color: recordTheme.bgPanel
                border.width: 1
                border.color: recordTheme.accent

                Row {
                    id: osdRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        visible: recordCtrl.osdBadge.length > 0
                        text: recordCtrl.osdBadge
                        color: recordTheme.accent
                        font.family: recordTheme.fontMono
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Text {
                        text: recordCtrl.osdText
                        color: recordTheme.textPrimary
                        font.family: recordTheme.fontBody
                        font.pixelSize: 12
                        font.bold: true
                    }
                }
            }
        }
    }

    // ── Studio Control Panel & Countdown Overlay (LazyLoaded) ────────
    LazyLoader {
        active: recordCtrl.isOpen || recordCtrl.countdownValue > 0

        PanelWindow {
            id: studioWin

            visible: true
            anchors { top: true; left: true; right: true; bottom: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "enyxma-record"
            WlrLayershell.keyboardFocus: recordCtrl.isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            readonly property bool placeLeft: recordCtrl.activeRegion !== null
                && (recordCtrl.activeRegion.x + recordCtrl.activeRegion.w / 2) >= (studioWin.width / 2)

            Shortcut {
                sequences: ["Escape"]
                onActivated: recordCtrl.escapePressed()
            }

            // Click outside card to close
            MouseArea {
                anchors.fill: parent
                visible: recordCtrl.isOpen
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: recordCtrl.close()
            }

            // Countdown HUD (panel is already hidden)
            Rectangle {
                visible: !recordCtrl.isOpen && recordCtrl.countdownValue > 0
                anchors.centerIn: parent
                width: 164
                height: 120
                radius: recordTheme.radiusPanel
                color: recordTheme.bgPanel
                border.width: 2
                border.color: recordTheme.accent

                Column {
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(recordCtrl.countdownValue)
                        color: recordTheme.accent
                        font.family: recordTheme.fontHeader
                        font.pixelSize: 44
                        font.bold: true
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: recordTheme.t("İptal için Esc", "Esc to cancel")
                        color: recordTheme.textSecondary
                        font.family: recordTheme.fontMono
                        font.pixelSize: 10
                    }
                }
            }

            Item {
                id: studioHost
                anchors.fill: parent
                visible: recordCtrl.isOpen

                StudioCard {
                    readonly property int targetY: recordTheme.isGotham ? 42 : 48
                    theme: recordTheme
                    ctrl: recordCtrl
                    x: recordTheme.isGotham
                        ? (studioWin.placeLeft ? 8 : Math.max(8, studioWin.width - width - 8))
                        : (studioWin.placeLeft ? 12 : Math.max(12, studioWin.width - width - 12))
                    y: targetY
                }
            }
        }
    }
}
