import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card

    required property var theme
    required property var ctrl

    readonly property int contentWantedHeight: headerRow.implicitHeight + scrollCol.implicitHeight + footerBox.implicitHeight + 52

    implicitWidth: 424
    implicitHeight: Math.min(620, contentWantedHeight)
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
        implicitHeight: 32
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

                Text {
                    text: trow.title
                    color: theme.textPrimary
                    font.family: theme.fontBody
                    font.pixelSize: 12
                    font.bold: true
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
        anchors {
            fill: parent
            margins: 14
            topMargin: theme.isGotham ? 16 : 14
        }
        spacing: 10

        // ── Pinned Header ────────────────────────────────────────────
        RowLayout {
            id: headerRow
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

        // ── Scrollable Middle Body ───────────────────────────────────
        Flickable {
            id: bodyFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: scrollCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            ColumnLayout {
                id: scrollCol
                width: bodyFlick.width
                spacing: 11

                // ── Active Recording Banner ──────────────────────────
                Rectangle {
                    visible: ctrl.status === "recording" || ctrl.status === "paused" || ctrl.status === "saving"
                    Layout.fillWidth: true
                    implicitHeight: activeCol.implicitHeight + 20
                    radius: theme.radiusCard
                    color: theme.surface1
                    border.width: 1
                    border.color: ctrl.status === "paused" ? theme.accent : theme.danger

                    ColumnLayout {
                        id: activeCol
                        anchors { fill: parent; margins: 10 }
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: ctrl.status === "paused"
                                        ? theme.t("DURAKLATILDI", "PAUSED")
                                        : (ctrl.status === "saving"
                                            ? theme.t("KAYDEDİLİYOR...", "SAVING...")
                                            : theme.t("KAYIT DEVAM EDİYOR", "RECORDING"))
                                    color: ctrl.status === "paused" ? theme.accent : theme.danger
                                    font.family: theme.fontMono
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                Text {
                                    text: (ctrl.targetLabel.length > 0 ? ctrl.targetLabel : theme.t("Tam Ekran", "Screen")) + " · " + ctrl.activeFps + " fps"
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
                                implicitHeight: 36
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
                                implicitHeight: 36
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
                                implicitWidth: 82
                                implicitHeight: 36
                                radius: theme.radiusBtn
                                color: discMa.containsMouse ? theme.danger : theme.surface2
                                border.width: 1
                                border.color: theme.borderSubtle

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕  " + theme.t("İptal Et", "Discard")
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

                // ── Dismissible Error Banner ─────────────────────────
                Rectangle {
                    visible: ctrl.lastError.length > 0 && ctrl.status === "idle"
                    Layout.fillWidth: true
                    implicitHeight: errRow.implicitHeight + 14
                    radius: theme.radiusBtn
                    color: theme.surface1
                    border.width: 1
                    border.color: theme.danger

                    RowLayout {
                        id: errRow
                        anchors { fill: parent; margins: 7 }
                        spacing: 6

                        Text {
                            text: ctrl.lastError
                            color: theme.danger
                            font.family: theme.fontMono
                            font.pixelSize: 10
                            wrapMode: Text.WrapAnywhere
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            implicitWidth: 20
                            implicitHeight: 20
                            radius: theme.radiusBtn
                            color: errCloseMa.containsMouse ? theme.danger : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: errCloseMa.containsMouse ? theme.dangerFg : theme.danger
                                font.family: theme.fontMono
                                font.pixelSize: 10
                            }

                            MouseArea {
                                id: errCloseMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ctrl.clearError()
                            }
                        }
                    }
                }

                // ── Tab Switcher ─────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    SegButton {
                        label: theme.t("Kaydet", "Record")
                        active: ctrl.activeTab === "capture"
                        onClicked: ctrl.activeTab = "capture"
                    }
                    SegButton {
                        label: theme.t("Son Anlar", "Replay") + (ctrl.replayRunning ? " ●" : "")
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

                // ── TAB 1: RECORD ────────────────────────────────────
                ColumnLayout {
                    visible: ctrl.activeTab === "capture"
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: theme.t("NE KAYDEDİLSİN", "WHAT TO RECORD")
                        color: theme.textSecondary
                        font.family: theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        SegButton {
                            label: theme.t("Tam Ekran", "Full Screen")
                            active: ctrl.target === "screen"
                            onClicked: ctrl.setPref(() => { ctrl.target = "screen" })
                        }
                        SegButton {
                            label: theme.t("Pencere", "Window")
                            active: ctrl.target === "portal"
                            onClicked: ctrl.setPref(() => { ctrl.target = "portal" })
                        }
                        SegButton {
                            label: theme.t("Alan Seç", "Select Area")
                            active: ctrl.target === "region"
                            onClicked: ctrl.setPref(() => { ctrl.target = "region" })
                        }
                    }

                    ColumnLayout {
                        visible: ctrl.target === "portal"
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: theme.t("KAYDEDİLECEK PENCERE", "TARGET WINDOW")
                                color: theme.textSecondary
                                font.family: theme.fontMono
                                font.pixelSize: 10
                                font.bold: true
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                implicitWidth: 24
                                implicitHeight: 22
                                radius: theme.radiusBtn
                                color: refWinMa.containsMouse ? theme.surface2 : theme.surface1
                                border.width: 1
                                border.color: theme.borderSubtle

                                Text {
                                    anchors.centerIn: parent
                                    text: "↻"
                                    color: theme.accent
                                    font.family: theme.fontMono
                                    font.pixelSize: 11
                                }

                                MouseArea {
                                    id: refWinMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ctrl.refreshDevices()
                                }
                            }
                        }

                        Rectangle {
                            visible: ctrl.windows.length === 0
                            Layout.fillWidth: true
                            implicitHeight: portalHintTxt.implicitHeight + 12
                            radius: theme.radiusBtn
                            color: theme.surface1
                            border.width: 1
                            border.color: theme.borderSubtle

                            Text {
                                id: portalHintTxt
                                anchors { fill: parent; margins: 6 }
                                text: theme.t(
                                    "Bu çalışma alanında açık pencere bulunamadı; başlatınca sistem seçicisi açılır.",
                                    "No open windows found on this workspace; system picker will open."
                                )
                                color: theme.textSecondary
                                font.family: theme.fontBody
                                font.pixelSize: 10
                                wrapMode: Text.WordWrap
                            }
                        }

                        Repeater {
                            model: ctrl.windows
                            delegate: Rectangle {
                                required property var modelData
                                readonly property string winGeom: String(modelData.geometry || "")
                                readonly property bool isSel: ctrl.selectedWindowGeom === winGeom
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: theme.radiusBtn
                                color: isSel ? theme.accentDim : (winMa.containsMouse ? theme.surface2 : theme.surface1)
                                border.width: 1
                                border.color: isSel ? theme.accent : theme.borderSubtle

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        text: String(modelData.class || "app")
                                        color: isSel ? theme.accent : theme.textSecondary
                                        font.family: theme.fontMono
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        text: String(modelData.title || "")
                                        color: theme.textPrimary
                                        font.family: theme.fontBody
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    id: winMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ctrl.selectedWindowGeom = winGeom
                                }
                            }
                        }
                    }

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

                    Text {
                        text: theme.t("SES", "AUDIO")
                        color: theme.textSecondary
                        font.family: theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                    }

                    ToggleRow {
                        title: theme.t("Bilgisayar Sesi", "System Audio")
                        subtitle: theme.t("Oyun, video ve uygulama sesleri", "Games, videos, and app audio")
                        checked: ctrl.desktopAudio
                        onToggled: ctrl.setPref(() => { ctrl.desktopAudio = !ctrl.desktopAudio })
                    }

                    ToggleRow {
                        title: theme.t("Mikrofon", "Microphone")
                        subtitle: theme.t("Sesiniz otomatik gürültü azaltma ile kaydedilir", "Recorded with automatic noise reduction")
                        checked: ctrl.micAudio
                        onToggled: ctrl.setPref(() => { ctrl.micAudio = !ctrl.micAudio })
                    }

                    // Collapsible Advanced Settings
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: theme.radiusBtn
                        color: advMa.containsMouse ? theme.surface2 : "transparent"
                        border.width: 1
                        border.color: theme.borderSubtle

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Text {
                                text: (ctrl.showAdvanced ? "▾ " : "▸ ") + theme.t("Gelişmiş Ayarlar", "Advanced Settings")
                                color: theme.textSecondary
                                font.family: theme.fontBody
                                font.pixelSize: 11
                                font.bold: true
                                Layout.fillWidth: true
                            }

                            Text {
                                text: ctrl.fps + " fps · " + ctrl.codec.toUpperCase()
                                color: theme.textSecondary
                                font.family: theme.fontMono
                                font.pixelSize: 10
                            }
                        }

                        MouseArea {
                            id: advMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ctrl.showAdvanced = !ctrl.showAdvanced
                        }
                    }

                    ColumnLayout {
                        visible: ctrl.showAdvanced
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: theme.t("KARE HIZI VE BİÇİM", "FRAME RATE & FORMAT")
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

                        Text {
                            text: theme.t("KALİTE VE BAŞLATMA", "QUALITY & DELAY")
                            color: theme.textSecondary
                            font.family: theme.fontMono
                            font.pixelSize: 10
                            font.bold: true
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
                                label: theme.t("Anında", "Instant")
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
                                label: (ctrl.cursor ? "✓ " : "") + theme.t("İmleci Göster", "Show Cursor")
                                active: ctrl.cursor
                                onClicked: ctrl.setPref(() => { ctrl.cursor = !ctrl.cursor })
                            }
                            SegButton {
                                label: (ctrl.copyPath ? "✓ " : "") + theme.t("Yolu Kopyala", "Copy Path")
                                active: ctrl.copyPath
                                onClicked: ctrl.setPref(() => { ctrl.copyPath = !ctrl.copyPath })
                            }
                            SegButton {
                                visible: ctrl.micAudio
                                label: (ctrl.noiseSuppression ? "✓ " : "") + theme.t("Gürültü Azalt", "Denoise")
                                active: ctrl.noiseSuppression
                                onClicked: ctrl.setPref(() => { ctrl.noiseSuppression = !ctrl.noiseSuppression })
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            SegButton {
                                label: (ctrl.showReticle ? "✓ " : "") + theme.t("Alan Çerçevesi", "Region Frame")
                                active: ctrl.showReticle
                                onClicked: ctrl.setPref(() => { ctrl.showReticle = !ctrl.showReticle })
                            }
                            SegButton {
                                label: (ctrl.showOsd ? "✓ " : "") + theme.t("Durum Balonu", "Action HUD")
                                active: ctrl.showOsd
                                onClicked: ctrl.setPref(() => { ctrl.showOsd = !ctrl.showOsd })
                            }
                        }
                    }
                }

                // ── TAB 2: RECENT MOMENTS ────────────────────────────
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
                                    ? theme.t("SON ANLAR AÇIK", "RECENT MOMENTS ACTIVE")
                                    : theme.t("SON ANLARI YAKALA", "CAPTURE RECENT MOMENTS")
                                color: ctrl.replayRunning ? theme.accent : theme.textPrimary
                                font.family: theme.fontMono
                                font.pixelSize: 11
                                font.bold: true
                            }

                            Text {
                                text: theme.t(
                                    "Açık tuttuğunuzda son saniyeleri arka planda saklar; önemli bir anı kaçırdığınızda tek tıkla videoya çevirir.",
                                    "Keeps recent moments ready in the background so you can save them to video with one click."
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
                        text: theme.t("SÜRE", "DURATION")
                        color: theme.textSecondary
                        font.family: theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        SegButton {
                            label: theme.t("30 sn", "30s")
                            active: ctrl.replaySeconds === 30
                            enabledBtn: !ctrl.replayRunning
                            onClicked: ctrl.setPref(() => { ctrl.replaySeconds = 30 })
                        }
                        SegButton {
                            label: theme.t("60 sn", "60s")
                            active: ctrl.replaySeconds === 60
                            enabledBtn: !ctrl.replayRunning
                            onClicked: ctrl.setPref(() => { ctrl.replaySeconds = 60 })
                        }
                        SegButton {
                            label: theme.t("120 sn", "120s")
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
                            implicitHeight: 40
                            radius: theme.radiusBtn
                            color: repToggleMa.containsMouse
                                ? (ctrl.replayRunning ? theme.danger : Qt.lighter(theme.accent, 1.08))
                                : (ctrl.replayRunning ? theme.surface2 : theme.accent)
                            border.width: 1
                            border.color: ctrl.replayRunning ? theme.danger : theme.accent

                            Text {
                                anchors.centerIn: parent
                                text: ctrl.replayRunning
                                    ? "■  " + theme.t("Kapat", "Disable")
                                    : "▶  " + theme.t("Aç", "Enable")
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
                            implicitHeight: 40
                            radius: theme.radiusBtn
                            color: repSaveMa.containsMouse ? Qt.lighter(theme.accent, 1.08) : theme.accent

                            Text {
                                anchors.centerIn: parent
                                text: "★  " + theme.t("Son Anı Kaydet", "Save Moment")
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

                // ── TAB 3: HISTORY ───────────────────────────────────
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
                        visible: ctrl.exportActive
                        Layout.fillWidth: true
                        implicitHeight: 28
                        radius: theme.radiusBtn
                        color: theme.accentDim
                        border.width: 1
                        border.color: theme.accent

                        Text {
                            anchors.centerIn: parent
                            text: "⚙  " + theme.t("Video dışa aktarılıyor...", "Exporting video...")
                            color: theme.accent
                            font.family: theme.fontMono
                            font.pixelSize: 10
                            font.bold: true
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

                    Repeater {
                        model: ctrl.historyItems
                        delegate: ColumnLayout {
                            required property var modelData
                            readonly property bool isCopied: ctrl.copiedPath === modelData.path
                            readonly property bool isExp: ctrl.expandedExportPath === modelData.path
                            Layout.fillWidth: true
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 44
                                radius: theme.radiusBtn
                                color: theme.surface1
                                border.width: 1
                                border.color: (isCopied || isExp) ? theme.accent : theme.borderSubtle

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 5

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
                                            text: (modelData.kind === "replay"
                                                ? theme.t("SON AN", "REPLAY")
                                                : (modelData.kind === "export"
                                                    ? theme.t("DIŞA AKTARIM", "EXPORT")
                                                    : theme.t("KAYIT", "RECORDING"))) + " · " + modelData.sizeLabel
                                            color: modelData.kind === "export" ? theme.accent : theme.textSecondary
                                            font.family: theme.fontMono
                                            font.pixelSize: 9
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: 38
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
                                        color: isCopied ? theme.accent : (cpMa.containsMouse ? theme.accent : theme.surface2)
                                        border.width: 1
                                        border.color: isCopied ? theme.accent : theme.borderSubtle

                                        Text {
                                            anchors.centerIn: parent
                                            text: isCopied ? ("✓ " + theme.t("Tamam", "Done")) : theme.t("Kopyala", "Copy")
                                            color: (isCopied || cpMa.containsMouse) ? theme.accentFg : theme.textPrimary
                                            font.family: theme.fontBody
                                            font.pixelSize: 10
                                        }

                                        MouseArea {
                                            id: cpMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ctrl.copyFile(modelData.path)
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: 26
                                        implicitHeight: 26
                                        radius: theme.radiusBtn
                                        color: isExp ? theme.accent : (expMa.containsMouse ? theme.surface2 : theme.surface2)
                                        border.width: 1
                                        border.color: isExp ? theme.accent : theme.borderSubtle

                                        Text {
                                            anchors.centerIn: parent
                                            text: "✦"
                                            color: isExp ? theme.accentFg : theme.accent
                                            font.family: theme.fontMono
                                            font.pixelSize: 11
                                        }

                                        MouseArea {
                                            id: expMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                ctrl.expandedExportPath = isExp ? "" : modelData.path
                                            }
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: 26
                                        implicitHeight: 26
                                        radius: theme.radiusBtn
                                        color: delMa.containsMouse ? theme.danger : theme.surface2
                                        border.width: 1
                                        border.color: theme.borderSubtle

                                        Text {
                                            anchors.centerIn: parent
                                            text: "✕"
                                            color: delMa.containsMouse ? theme.dangerFg : theme.textSecondary
                                            font.family: theme.fontMono
                                            font.pixelSize: 10
                                        }

                                        MouseArea {
                                            id: delMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ctrl.deleteHistoryItem(modelData.path)
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                visible: isExp
                                Layout.fillWidth: true
                                spacing: 6

                                SegButton {
                                    label: theme.t("X / Sosyal", "X / Social")
                                    enabledBtn: !ctrl.exportActive
                                    onClicked: ctrl.startExport(modelData.path, "social")
                                }
                                SegButton {
                                    label: "Mockup"
                                    enabledBtn: !ctrl.exportActive
                                    onClicked: ctrl.startExport(modelData.path, "mockup")
                                }
                                SegButton {
                                    label: theme.t("Oto-Zoom", "Auto-Zoom")
                                    enabledBtn: !ctrl.exportActive
                                    onClicked: ctrl.startExport(modelData.path, "auto-zoom")
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── Pinned Primary Start CTA (Never Clipped) ─────────────────
        Item {
            id: footerBox
            visible: ctrl.activeTab === "capture" && ctrl.status === "idle"
            Layout.fillWidth: true
            implicitHeight: visible ? 44 : 0

            Rectangle {
                anchors.fill: parent
                radius: theme.radiusBtn
                color: startMa.containsMouse ? Qt.lighter(theme.accent, 1.08) : theme.accent

                Text {
                    anchors.centerIn: parent
                    text: "●  " + (ctrl.target === "region"
                        ? theme.t("ALAN SEÇ VE KAYDET", "SELECT AREA & RECORD")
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
    }
}
