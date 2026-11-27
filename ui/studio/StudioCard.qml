import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card

    required property var theme
    required property var ctrl

    implicitWidth: 428
    implicitHeight: Math.min(640, mainCol.implicitHeight + 28)
    radius: theme.radiusPanel
    color: theme.bgPanel
    border.width: 1
    border.color: theme.borderSubtle
    clip: true

    // Gotham 2.0 top amber tactical accent line
    Rectangle {
        visible: theme.isGotham
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: 2
        color: theme.accent
        z: 10
    }

    // Consume clicks inside card so backdrop MouseArea doesn't close it
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
    }

    component SegButton: Rectangle {
        id: seg
        property string label: ""
        property bool active: false
        property bool enabledBtn: true
        signal clicked()

        Layout.fillWidth: true
        implicitHeight: 30
        radius: theme.radiusBtn
        color: seg.active ? theme.accent : (segMa.containsMouse && seg.enabledBtn ? theme.surface2 : theme.surface1)
        border.width: 1
        border.color: seg.active ? theme.accent : theme.borderSubtle
        opacity: seg.enabledBtn ? 1.0 : 0.45

        Text {
            anchors.centerIn: parent
            text: seg.label
            color: seg.active ? theme.accentFg : theme.textPrimary
            font.family: theme.fontBody
            font.pixelSize: 11
            font.bold: seg.active
        }

        MouseArea {
            id: segMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: seg.enabledBtn
            cursorShape: seg.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: seg.clicked()
        }
    }

    component ToggleRow: Rectangle {
        id: trow
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        property string badge: ""
        signal toggled()

        Layout.fillWidth: true
        implicitHeight: subtitle.length > 0 ? 48 : 38
        radius: theme.radiusBtn
        color: trowMa.containsMouse ? theme.surface2 : theme.surface1
        border.width: 1
        border.color: trow.checked ? theme.accent : theme.borderSubtle

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                RowLayout {
                    spacing: 6
                    Text {
                        text: trow.title
                        color: theme.textPrimary
                        font.family: theme.fontBody
                        font.pixelSize: 12
                        font.bold: true
                    }
                    Rectangle {
                        visible: trow.badge.length > 0
                        radius: theme.isGotham ? 0 : 4
                        color: theme.accentDim
                        border.width: 1
                        border.color: theme.accent
                        implicitWidth: badgeTxt.implicitWidth + 10
                        implicitHeight: 16
                        Text {
                            id: badgeTxt
                            anchors.centerIn: parent
                            text: trow.badge
                            color: theme.accent
                            font.family: theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }

                Text {
                    visible: trow.subtitle.length > 0
                    text: trow.subtitle
                    color: theme.textSecondary
                    font.family: theme.fontBody
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            Rectangle {
                implicitWidth: 36
                implicitHeight: 20
                radius: theme.isGotham ? 0 : 10
                color: trow.checked ? theme.accent : theme.bgPanel
                border.width: 1
                border.color: trow.checked ? theme.accent : theme.borderSubtle

                Rectangle {
                    width: 14
                    height: 14
                    radius: theme.isGotham ? 0 : 7
                    y: 2
                    x: trow.checked ? 19 : 3
                    color: trow.checked ? theme.accentFg : theme.textSecondary
                    Behavior on x {
                        enabled: !theme.reduceMotion
                        NumberAnimation { duration: 120 }
                    }
                }
            }
        }

        MouseArea {
            id: trowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: trow.toggled()
        }
    }

    ColumnLayout {
        id: mainCol
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 14
            topMargin: theme.isGotham ? 16 : 14
        }
        spacing: 12

        // ── Header ───────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 8
                height: 8
                radius: theme.isGotham ? 0 : 4
                color: ctrl.status === "recording" ? theme.danger : (ctrl.status === "paused" ? theme.accent : theme.badgeReady)
            }

            Text {
                text: theme.isGotham ? "ENYXMA // RECORD" : "Enyxma Record"
                color: theme.textPrimary
                font.family: theme.fontHeader
                font.pixelSize: 14
                font.bold: true
                Layout.fillWidth: true
            }

            Rectangle {
                visible: ctrl.rnnoiseAvailable
                radius: theme.isGotham ? 0 : 6
                color: theme.surface1
                border.width: 1
                border.color: theme.borderSubtle
                implicitWidth: rnTxt.implicitWidth + 12
                implicitHeight: 22

                Text {
                    id: rnTxt
                    anchors.centerIn: parent
                    text: "RNNoise"
                    color: theme.accent
                    font.family: theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            Rectangle {
                implicitWidth: 26
                implicitHeight: 26
                radius: theme.radiusBtn
                color: closeMa.containsMouse ? theme.danger : theme.surface1
                border.width: 1
                border.color: theme.borderSubtle

                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    color: closeMa.containsMouse ? theme.dangerFg : theme.textPrimary
                    font.family: theme.fontMono
                    font.pixelSize: 11
                }

                MouseArea {
                    id: closeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ctrl.close()
                }
            }
        }

        // ── Live Recording Control Banner ────────────────────────────
        Rectangle {
            visible: ctrl.status !== "idle"
            Layout.fillWidth: true
            implicitHeight: activeCol.implicitHeight + 20
            radius: theme.radiusCard
            color: theme.surface1
            border.width: 1
            border.color: ctrl.status === "paused" ? theme.accent : theme.danger

            ColumnLayout {
                id: activeCol
                anchors {
                    fill: parent
                    margins: 10
                }
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: ctrl.status === "paused"
                                ? theme.t("KAYIT DURAKLATILDI", "RECORDING PAUSED")
                                : (ctrl.status === "saving"
                                    ? theme.t("DOSYA KAYDEDİLİYOR...", "SAVING RECORDING...")
                                    : theme.t("CANLI KAYIT DEVAM EDİYOR", "LIVE RECORDING ACTIVE"))
                            color: ctrl.status === "paused" ? theme.accent : theme.danger
                            font.family: theme.fontMono
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Text {
                            text: (ctrl.targetLabel.length > 0 ? ctrl.targetLabel : "screen") + " · " + ctrl.activeFps + " fps"
                            color: theme.textSecondary
                            font.family: theme.fontMono
                            font.pixelSize: 11
                        }
                    }

                    Text {
                        text: ctrl.formatDuration(ctrl.elapsedMs)
                        color: theme.textPrimary
                        font.family: theme.fontMono
                        font.pixelSize: 22
                        font.bold: true
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: theme.radiusBtn
                        color: stopMa.containsMouse ? theme.danger : theme.surface2
                        border.width: 1
                        border.color: theme.danger

                        Text {
                            anchors.centerIn: parent
                            text: "■  " + theme.t("Bitir & Kaydet", "Stop & Save")
                            color: stopMa.containsMouse ? theme.dangerFg : theme.textPrimary
                            font.family: theme.fontBody
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: stopMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ctrl.stopRecording()
                        }
                    }

                    Rectangle {
                        implicitWidth: 108
                        implicitHeight: 34
                        radius: theme.radiusBtn
                        color: pauseMa.containsMouse ? theme.accent : theme.surface2
                        border.width: 1
                        border.color: theme.accent

                        Text {
                            anchors.centerIn: parent
                            text: ctrl.status === "paused"
                                ? "▶  " + theme.t("Devam", "Resume")
                                : "⏸  " + theme.t("Duraklat", "Pause")
                            color: pauseMa.containsMouse ? theme.accentFg : theme.textPrimary
                            font.family: theme.fontBody
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: pauseMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ctrl.togglePause()
                        }
                    }

                    Rectangle {
                        implicitWidth: 74
                        implicitHeight: 34
                        radius: theme.radiusBtn
                        color: discMa.containsMouse ? theme.danger : theme.surface2
                        border.width: 1
                        border.color: theme.borderSubtle

                        Text {
                            anchors.centerIn: parent
                            text: "✕  " + theme.t("Sil", "Discard")
                            color: discMa.containsMouse ? theme.dangerFg : theme.textSecondary
                            font.family: theme.fontBody
                            font.pixelSize: 11
                        }

                        MouseArea {
                            id: discMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ctrl.discardRecording()
                        }
                    }
                }
            }
        }

        // ── Error Banner ─────────────────────────────────────────────
        Rectangle {
            visible: ctrl.lastError.length > 0 && ctrl.status === "idle"
            Layout.fillWidth: true
            implicitHeight: errTxt.implicitHeight + 14
            radius: theme.radiusBtn
            color: theme.surface1
            border.width: 1
            border.color: theme.danger

            Text {
                id: errTxt
                anchors { fill: parent; margins: 7 }
                text: ctrl.lastError
                color: theme.danger
                font.family: theme.fontMono
                font.pixelSize: 10
                wrapMode: Text.WrapAnywhere
            }
        }

        // ── Tab Switcher ─────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            SegButton {
                label: theme.t("Stüdyo", "Studio")
                active: ctrl.activeTab === "capture"
                onClicked: ctrl.activeTab = "capture"
            }
            SegButton {
                label: theme.t("Anlık Tekrar", "Replay") + (ctrl.replayRunning ? " ●" : "")
                active: ctrl.activeTab === "replay"
                onClicked: ctrl.activeTab = "replay"
            }
            SegButton {
                label: theme.t("Geçmiş", "History")
                active: ctrl.activeTab === "history"
                onClicked: {
                    ctrl.activeTab = "history"
                    ctrl.refreshHistory()
                }
            }
        }

        // ── TAB 1: STUDIO CAPTURE ────────────────────────────────────
        ColumnLayout {
            visible: ctrl.activeTab === "capture"
            Layout.fillWidth: true
            spacing: 10

            // Target selection
            Text {
                text: theme.t("YAKALAMA HEDEFİ", "CAPTURE TARGET")
                color: theme.textSecondary
                font.family: theme.fontMono
                font.pixelSize: 10
                font.bold: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SegButton {
                    label: theme.t("Ekran", "Screen")
                    active: ctrl.target === "screen"
                    onClicked: ctrl.setPref(() => { ctrl.target = "screen" })
                }
                SegButton {
                    label: theme.t("Pencere", "Window")
                    active: ctrl.target === "portal"
                    onClicked: ctrl.setPref(() => { ctrl.target = "portal" })
                }
                SegButton {
                    label: theme.t("Bölge", "Region")
                    active: ctrl.target === "region"
                    onClicked: ctrl.setPref(() => { ctrl.target = "region" })
                }
            }

            // Monitor selector if > 1 monitor and target === "screen"
            RowLayout {
                visible: ctrl.target === "screen" && ctrl.monitors.length > 1
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: ctrl.monitors
                    delegate: SegButton {
                        required property var modelData
                        label: String(modelData.id || "")
                        active: ctrl.selectedMonitor === String(modelData.id || "")
                        onClicked: ctrl.selectedMonitor = String(modelData.id || "")
                    }
                }
            }

            // Audio toggles
            Text {
                text: theme.t("SES KAYNAKLARI", "AUDIO SOURCES")
                color: theme.textSecondary
                font.family: theme.fontMono
                font.pixelSize: 10
                font.bold: true
            }

            ToggleRow {
                title: theme.t("Masaüstü Sesi", "Desktop Audio")
                subtitle: theme.t("Sistem çıkışını PipeWire üzerinden kaydet", "Capture system output via PipeWire")
                checked: ctrl.desktopAudio
                onToggled: ctrl.setPref(() => { ctrl.desktopAudio = !ctrl.desktopAudio })
            }

            ToggleRow {
                title: theme.t("Mikrofon", "Microphone")
                subtitle: ctrl.rnnoiseAvailable && ctrl.noiseSuppression
                    ? theme.t("RNNoise yapay zeka gürültü engelleme aktif", "RNNoise noise suppression active")
                    : theme.t("Varsayılan mikrofon girişi", "Default microphone input")
                checked: ctrl.micAudio
                onToggled: ctrl.setPref(() => { ctrl.micAudio = !ctrl.micAudio })
            }

            ToggleRow {
                visible: ctrl.micAudio
                title: theme.t("RNNoise Gürültü Engelleme", "RNNoise Denoise")
                subtitle: ctrl.rnnoiseAvailable
                    ? theme.t("Sanal filtre zinciri hazır", "Virtual filter chain ready")
                    : theme.t("Sistemde rnnoise_source bulunamadı", "rnnoise_source not found on system")
                badge: ctrl.rnnoiseAvailable ? "PIPEWIRE" : ""
                checked: ctrl.noiseSuppression
                onToggled: ctrl.setPref(() => { ctrl.noiseSuppression = !ctrl.noiseSuppression })
            }

            // Video parameters
            Text {
                text: theme.t("VİDEO VE ZAMANLAMA", "VIDEO & TIMING")
                color: theme.textSecondary
                font.family: theme.fontMono
                font.pixelSize: 10
                font.bold: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SegButton {
                    label: "30 FPS"
                    active: ctrl.fps === 30
                    onClicked: ctrl.setPref(() => { ctrl.fps = 30 })
                }
                SegButton {
                    label: "60 FPS"
                    active: ctrl.fps === 60
                    onClicked: ctrl.setPref(() => { ctrl.fps = 60 })
                }
                SegButton {
                    label: "120 FPS"
                    active: ctrl.fps === 120
                    onClicked: ctrl.setPref(() => { ctrl.fps = 120 })
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SegButton {
                    label: "H.264"
                    active: ctrl.codec === "h264"
                    onClicked: ctrl.setPref(() => { ctrl.codec = "h264" })
                }
                SegButton {
                    label: "HEVC"
                    active: ctrl.codec === "hevc"
                    onClicked: ctrl.setPref(() => { ctrl.codec = "hevc" })
                }
                SegButton {
                    label: "AV1"
                    active: ctrl.codec === "av1"
                    onClicked: ctrl.setPref(() => { ctrl.codec = "av1" })
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SegButton {
                    label: theme.t("Orta", "Medium")
                    active: ctrl.quality === "medium"
                    onClicked: ctrl.setPref(() => { ctrl.quality = "medium" })
                }
                SegButton {
                    label: theme.t("Yüksek", "High")
                    active: ctrl.quality === "high"
                    onClicked: ctrl.setPref(() => { ctrl.quality = "high" })
                }
                SegButton {
                    label: theme.t("Çok Yüksek", "Very High")
                    active: ctrl.quality === "very_high"
                    onClicked: ctrl.setPref(() => { ctrl.quality = "very_high" })
                }
                SegButton {
                    label: "Ultra"
                    active: ctrl.quality === "ultra"
                    onClicked: ctrl.setPref(() => { ctrl.quality = "ultra" })
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SegButton {
                    label: theme.t("Anında Başlat", "Instant")
                    active: ctrl.countdownSecs === 0
                    onClicked: ctrl.setPref(() => { ctrl.countdownSecs = 0 })
                }
                SegButton {
                    label: theme.t("3 sn Geri Sayım", "3s Countdown")
                    active: ctrl.countdownSecs === 3
                    onClicked: ctrl.setPref(() => { ctrl.countdownSecs = 3 })
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SegButton {
                    label: (ctrl.cursor ? "✓ " : "") + theme.t("İmleç", "Cursor")
                    active: ctrl.cursor
                    onClicked: ctrl.setPref(() => { ctrl.cursor = !ctrl.cursor })
                }
                SegButton {
                    label: (ctrl.copyPath ? "✓ " : "") + theme.t("Yolu Kopyala", "Copy Path")
                    active: ctrl.copyPath
                    onClicked: ctrl.setPref(() => { ctrl.copyPath = !ctrl.copyPath })
                }
            }

            // Primary Start CTA
            Rectangle {
                visible: ctrl.status === "idle"
                Layout.fillWidth: true
                implicitHeight: 42
                radius: theme.radiusBtn
                color: startMa.containsMouse ? Qt.lighter(theme.accent, 1.08) : theme.accent

                Text {
                    anchors.centerIn: parent
                    text: "●  " + (ctrl.target === "region"
                        ? theme.t("BÖLGE SEÇ VE KAYDET", "SELECT REGION & RECORD")
                        : theme.t("KAYDI BAŞLAT", "START RECORDING"))
                    color: theme.accentFg
                    font.family: theme.fontHeader
                    font.pixelSize: 12
                    font.bold: true
                }

                MouseArea {
                    id: startMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ctrl.requestStart()
                }
            }
        }

        // ── TAB 2: REPLAY BUFFER ─────────────────────────────────────
        ColumnLayout {
            visible: ctrl.activeTab === "replay"
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: repInfoCol.implicitHeight + 18
                radius: theme.radiusCard
                color: theme.surface1
                border.width: 1
                border.color: ctrl.replayRunning ? theme.accent : theme.borderSubtle

                ColumnLayout {
                    id: repInfoCol
                    anchors { fill: parent; margins: 9 }
                    spacing: 4

                    Text {
                        text: ctrl.replayRunning
                            ? theme.t("ANLIK TEKRAR TAMPONU AKTİF", "REPLAY BUFFER RUNNING")
                            : theme.t("RAM ÜZERİNDE ANLIK TEKRAR", "ZERO-DISK RAM REPLAY BUFFER")
                        color: ctrl.replayRunning ? theme.accent : theme.textPrimary
                        font.family: theme.fontMono
                        font.pixelSize: 11
                        font.bold: true
                    }

                    Text {
                        text: theme.t(
                            "Disk yazımı olmadan son saniyeleri RAM'de döngüde tutar; tek tıkla MP4 olarak kaydeder.",
                            "Keeps the last seconds rolling in RAM with zero disk wear; saves MP4 on demand."
                        )
                        color: theme.textSecondary
                        font.family: theme.fontBody
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            Text {
                text: theme.t("TAMPON SÜRESİ", "BUFFER DURATION")
                color: theme.textSecondary
                font.family: theme.fontMono
                font.pixelSize: 10
                font.bold: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SegButton {
                    label: "30s"
                    active: ctrl.replaySeconds === 30
                    enabledBtn: !ctrl.replayRunning
                    onClicked: ctrl.setPref(() => { ctrl.replaySeconds = 30 })
                }
                SegButton {
                    label: "60s"
                    active: ctrl.replaySeconds === 60
                    enabledBtn: !ctrl.replayRunning
                    onClicked: ctrl.setPref(() => { ctrl.replaySeconds = 60 })
                }
                SegButton {
                    label: "120s"
                    active: ctrl.replaySeconds === 120
                    enabledBtn: !ctrl.replayRunning
                    onClicked: ctrl.setPref(() => { ctrl.replaySeconds = 120 })
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: theme.radiusBtn
                    color: repToggleMa.containsMouse
                        ? (ctrl.replayRunning ? theme.danger : Qt.lighter(theme.accent, 1.08))
                        : (ctrl.replayRunning ? theme.surface2 : theme.accent)
                    border.width: 1
                    border.color: ctrl.replayRunning ? theme.danger : theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: ctrl.replayRunning
                            ? "■  " + theme.t("Tamponu Durdur", "Stop Buffer")
                            : "▶  " + theme.t("Tamponu Başlat", "Start Buffer")
                        color: ctrl.replayRunning
                            ? (repToggleMa.containsMouse ? theme.dangerFg : theme.textPrimary)
                            : theme.accentFg
                        font.family: theme.fontBody
                        font.pixelSize: 12
                        font.bold: true
                    }

                    MouseArea {
                        id: repToggleMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ctrl.toggleReplay()
                    }
                }

                Rectangle {
                    visible: ctrl.replayRunning
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: theme.radiusBtn
                    color: repSaveMa.containsMouse ? Qt.lighter(theme.accent, 1.08) : theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: "★  " + theme.t("Son Anı Kaydet", "Save Clip")
                        color: theme.accentFg
                        font.family: theme.fontBody
                        font.pixelSize: 12
                        font.bold: true
                    }

                    MouseArea {
                        id: repSaveMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ctrl.saveReplay()
                    }
                }
            }
        }

        // ── TAB 3: HISTORY ───────────────────────────────────────────
        ColumnLayout {
            visible: ctrl.activeTab === "history"
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: theme.t("SON KAYITLAR", "RECENT RECORDINGS")
                    color: theme.textSecondary
                    font.family: theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: folderTxt.implicitWidth + 16
                    implicitHeight: 24
                    radius: theme.radiusBtn
                    color: folderMa.containsMouse ? theme.surface2 : theme.surface1
                    border.width: 1
                    border.color: theme.borderSubtle

                    Text {
                        id: folderTxt
                        anchors.centerIn: parent
                        text: theme.t("Klasörü Aç", "Open Folder")
                        color: theme.accent
                        font.family: theme.fontBody
                        font.pixelSize: 10
                        font.bold: true
                    }

                    MouseArea {
                        id: folderMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ctrl.openFolder()
                    }
                }
            }

            Rectangle {
                visible: ctrl.historyItems.length === 0
                Layout.fillWidth: true
                implicitHeight: 72
                radius: theme.radiusCard
                color: theme.surface1
                border.width: 1
                border.color: theme.borderSubtle

                Text {
                    anchors.centerIn: parent
                    text: theme.t("Henüz kayıt geçmişi yok.", "No recordings yet.")
                    color: theme.textSecondary
                    font.family: theme.fontBody
                    font.pixelSize: 12
                }
            }

            ListView {
                visible: ctrl.historyItems.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(280, ctrl.historyItems.length * 48)
                clip: true
                spacing: 6
                model: ctrl.historyItems

                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: 42
                    radius: theme.radiusBtn
                    color: theme.surface1
                    border.width: 1
                    border.color: theme.borderSubtle

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: modelData.name
                                color: theme.textPrimary
                                font.family: theme.fontMono
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                            Text {
                                text: modelData.kind.toUpperCase() + " · " + modelData.sizeLabel
                                color: theme.textSecondary
                                font.family: theme.fontMono
                                font.pixelSize: 9
                            }
                        }

                        Rectangle {
                            implicitWidth: 52
                            implicitHeight: 26
                            radius: theme.radiusBtn
                            color: playMa.containsMouse ? theme.accent : theme.surface2
                            border.width: 1
                            border.color: theme.borderSubtle

                            Text {
                                anchors.centerIn: parent
                                text: theme.t("Aç", "Play")
                                color: playMa.containsMouse ? theme.accentFg : theme.textPrimary
                                font.family: theme.fontBody
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                id: playMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ctrl.openFile(modelData.path)
                            }
                        }

                        Rectangle {
                            implicitWidth: 56
                            implicitHeight: 26
                            radius: theme.radiusBtn
                            color: cpMa.containsMouse ? theme.accent : theme.surface2
                            border.width: 1
                            border.color: theme.borderSubtle

                            Text {
                                anchors.centerIn: parent
                                text: theme.t("Kopyala", "Copy")
                                color: cpMa.containsMouse ? theme.accentFg : theme.textPrimary
                                font.family: theme.fontBody
                                font.pixelSize: 10
                            }

                            MouseArea {
                                id: cpMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ctrl.copyPathToClipboard(modelData.path)
                            }
                        }
                    }
                }
            }
        }
    }
}

