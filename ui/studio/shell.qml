import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    RecordTheme {
        id: recordTheme
    }

    RecordController {
        id: recordCtrl
        onOpened: recordTheme.reload()
    }

    IpcHandler {
        target: "record-studio"

        function toggle(): void { recordCtrl.toggle() }
        function open(): void { recordCtrl.open() }
        function close(): void { recordCtrl.close() }
    }

    PanelWindow {
        id: studioWin

        visible: recordCtrl.isOpen || recordCtrl.countdownValue > 0
        anchors { top: true; left: true; right: true; bottom: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "enyxma-record"
        WlrLayershell.keyboardFocus: recordCtrl.isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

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

        StudioCard {
            visible: recordCtrl.isOpen
            theme: recordTheme
            ctrl: recordCtrl
            anchors {
                top: parent.top
                right: parent.right
                topMargin: 46
                rightMargin: 16
            }
        }
    }
}

