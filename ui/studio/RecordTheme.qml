import Quickshell
import Quickshell.Io
import QtQuick

Item {
    id: root

    readonly property string _xdgConfig: Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") || "") + "/.config")
    readonly property string configDir: _xdgConfig + "/enyxma"
    readonly property string hyprColorsPath: _xdgConfig + "/hypr/colors.lua"

    readonly property string _sysLocale: String(Quickshell.env("LC_ALL") || Quickshell.env("LANG") || "en_US.UTF-8").toLowerCase()
    property bool isSolid: false
    property color _solidAccent: "#f0b429"
    property color _solidAccentFg: "#07080b"
    property string lang: _sysLocale.indexOf("tr") === 0 ? "tr" : "en"
    property bool reduceMotion: false

    property color _dynPrimary: "#38bdf8"
    property color _dynPrimaryFg: "#00344a"
    property color _dynPrimaryContainer: "#0c4a6e"
    property color _dynSurface: "#0f1420"
    property color _dynSurfaceContainer: "#151b28"
    property color _dynSurfaceContainerHigh: "#1c2333"
    property color _dynSurfaceFg: "#e6e9f0"
    property color _dynSurfaceVariantFg: "#a7b0c0"
    property color _dynOutline: "#3a4356"
    property color _dynDanger: "#f43f5e"

    readonly property color bgPanel: root.isSolid ? Qt.rgba(0.043, 0.051, 0.071, 0.96) : Qt.rgba(root._dynSurface.r, root._dynSurface.g, root._dynSurface.b, 0.96)
    readonly property color surface1: root.isSolid ? "#11141c" : root._dynSurfaceContainer
    readonly property color surface2: root.isSolid ? "#171b26" : root._dynSurfaceContainerHigh
    readonly property color accent: root.isSolid ? root._solidAccent : root._dynPrimary
    readonly property color accentFg: root.isSolid ? root._solidAccentFg : root._dynPrimaryFg
    readonly property color accentDim: root.isSolid ? Qt.rgba(root._solidAccent.r, root._solidAccent.g, root._solidAccent.b, 0.16) : root._dynPrimaryContainer
    readonly property color danger: root.isSolid ? "#e11d48" : root._dynDanger
    readonly property color dangerFg: "#ffffff"
    readonly property color borderSubtle: root.isSolid ? "#222834" : root._dynOutline
    readonly property color textPrimary: root.isSolid ? "#e2e8f0" : root._dynSurfaceFg
    readonly property color textSecondary: root.isSolid ? "#94a3b8" : root._dynSurfaceVariantFg
    readonly property color badgeReady: root.isSolid ? root._solidAccent : "#10b981"

    readonly property int radiusPanel: root.isSolid ? 0 : 14
    readonly property int radiusCard: root.isSolid ? 0 : 10
    readonly property int radiusBtn: root.isSolid ? 0 : 8
    readonly property string fontHeader: root.isSolid ? "Orbitron" : "Inter"
    readonly property string fontBody: root.isSolid ? "JetBrainsMono Nerd Font" : "Inter"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    function t(trText, enText) {
        return root.lang === "en" ? enText : trText
    }

    function reload() {
        hyprColorsFile.reload()
        colorsFile.reload()
        settingsFile.reload()
    }

    function _parseHyprColors(raw) {
        var s = String(raw || "")
        if (/style_profile\s*=\s*"(solid|sharp)"/.test(s) || /preset\s*=\s*"gotham"/.test(s)) {
            root.isSolid = true
        } else if (/style_profile\s*=\s*"(glass|rounded)"/.test(s) || /preset\s*=\s*"dynamic"/.test(s)) {
            root.isSolid = false
        }
        var m = s.match(/accent_solid\s*=\s*"(#[0-9a-fA-F]{6})"/)
        if (m && m[1]) root._solidAccent = m[1]
    }

    function _parseColors(raw) {
        try {
            var s = String(raw || "").trim()
            if (!s) return
            var d = JSON.parse(s)
            if (!d || typeof d !== "object") return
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
            if (typeof d.primaryFg === "string" && re.test(d.primaryFg)) {
                root._dynPrimaryFg = d.primaryFg
                root._solidAccentFg = d.primaryFg
            }
            if (typeof d.primaryContainer === "string" && re.test(d.primaryContainer)) root._dynPrimaryContainer = d.primaryContainer
            if (typeof d.surface === "string" && re.test(d.surface)) root._dynSurface = d.surface
            if (typeof d.surfaceContainer === "string" && re.test(d.surfaceContainer)) root._dynSurfaceContainer = d.surfaceContainer
            if (typeof d.surfaceContainerHigh === "string" && re.test(d.surfaceContainerHigh)) root._dynSurfaceContainerHigh = d.surfaceContainerHigh
            if (typeof d.surfaceFg === "string" && re.test(d.surfaceFg)) root._dynSurfaceFg = d.surfaceFg
            if (typeof d.surfaceVariantFg === "string" && re.test(d.surfaceVariantFg)) root._dynSurfaceVariantFg = d.surfaceVariantFg
            if (typeof d.outline === "string" && re.test(d.outline)) root._dynOutline = d.outline
            if (typeof d.danger === "string" && re.test(d.danger)) root._dynDanger = d.danger
        } catch (e) {
            console.warn("RecordTheme: colors.json parse error", e)
        }
    }

    function _parseSettings(raw) {
        try {
            var s = String(raw || "").trim()
            if (!s) return
            var d = JSON.parse(s)
            if (!d || typeof d !== "object") return
            if (d.language === "en" || d.language === "tr") root.lang = d.language
            if (typeof d.reduceMotion === "boolean") root.reduceMotion = d.reduceMotion
            if (d.styleProfile === "solid" || d.styleProfile === "sharp") root.isSolid = true
            else if (d.styleProfile === "glass" || d.styleProfile === "rounded") root.isSolid = false
        } catch (e) {
            console.warn("RecordTheme: settings.json parse error", e)
        }
    }

    FileView {
        id: hyprColorsFile
        path: root.hyprColorsPath
        printErrors: false
        blockLoading: false
        watchChanges: true
        onFileChanged: hyprColorsFile.reload()
        onLoaded: root._parseHyprColors(hyprColorsFile.text())
    }

    FileView {
        id: colorsFile
        path: root.configDir + "/colors.json"
        printErrors: false
        blockLoading: false
        watchChanges: true
        onFileChanged: colorsFile.reload()
        onLoaded: root._parseColors(colorsFile.text())
    }

    FileView {
        id: settingsFile
        path: root.configDir + "/settings.json"
        printErrors: false
        blockLoading: false
        watchChanges: true
        onFileChanged: settingsFile.reload()
        onLoaded: root._parseSettings(settingsFile.text())
    }
}

