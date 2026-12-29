import QtQuick
import QtQuick.Layouts
import qs.sdk
import "Languages.js" as Languages

SettingsPage {
    id: root

    property bool recording: false
    property string statusText: ""
    property string statusKind: "" // ok | conflict | error
    property string pendingCombo: ""
    property bool busy: false

    readonly property string ipcCmd: "serpantinum plugin ipc mrquster.live-translate toggle"
    readonly property string currentHotkey: plugin ? String(plugin.setting("hotkey", "")) : ""
    readonly property var targetLangCodes: Languages.codes
    readonly property var targetLangLabels: Languages.labels
    readonly property var sourceLangCodes: ["auto"].concat(targetLangCodes)
    readonly property var sourceLangLabels: [plugin ? plugin.t("opt_auto", "Auto-detect") : "Auto-detect"].concat(targetLangLabels)
    readonly property string defaultTarget: plugin && plugin.main ? plugin.main.defaultTargetLang() : "en"

    function keyNameFor(event) {
        const k = event.key;
        if (k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt || k === Qt.Key_Meta
                || k === Qt.Key_Super_L || k === Qt.Key_Super_R || k === Qt.Key_AltGr) {
            return "";
        }
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(65 + (k - Qt.Key_A));
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(48 + (k - Qt.Key_0));
        if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "F" + (1 + (k - Qt.Key_F1));
        const special = {};
        special[Qt.Key_Return] = "RETURN";
        special[Qt.Key_Enter] = "RETURN";
        special[Qt.Key_Space] = "SPACE";
        special[Qt.Key_Tab] = "TAB";
        special[Qt.Key_Backspace] = "BACKSPACE";
        special[Qt.Key_Delete] = "DELETE";
        special[Qt.Key_Insert] = "INSERT";
        special[Qt.Key_Home] = "HOME";
        special[Qt.Key_End] = "END";
        special[Qt.Key_PageUp] = "PRIOR";
        special[Qt.Key_PageDown] = "NEXT";
        special[Qt.Key_Left] = "LEFT";
        special[Qt.Key_Right] = "RIGHT";
        special[Qt.Key_Up] = "UP";
        special[Qt.Key_Down] = "DOWN";
        special[Qt.Key_Slash] = "SLASH";
        special[Qt.Key_Backslash] = "BACKSLASH";
        special[Qt.Key_Minus] = "MINUS";
        special[Qt.Key_Equal] = "EQUAL";
        special[Qt.Key_Comma] = "COMMA";
        special[Qt.Key_Period] = "PERIOD";
        special[Qt.Key_Semicolon] = "SEMICOLON";
        special[Qt.Key_Apostrophe] = "APOSTROPHE";
        special[Qt.Key_QuoteLeft] = "GRAVE";
        special[Qt.Key_BracketLeft] = "BRACKETLEFT";
        special[Qt.Key_BracketRight] = "BRACKETRIGHT";
        return special[k] || "";
    }

    function applyHotkey(combo, replaceConflict) {
        if (!plugin || busy) return;
        if (!plugin.permissions.has("exec")) {
            statusKind = "error";
            statusText = plugin.t("rebind_no_exec", "Enable Run commands permission to update keybinds");
            return;
        }
        busy = true;
        statusText = "";
        statusKind = "";
        pendingCombo = "";

        const args = ["python3", plugin.path + "/rebind.py"];
        if (combo === "") {
            args.push("--clear");
        } else {
            if (replaceConflict) args.push("--replace");
            args.push(combo);
        }

        plugin.exec(args, (code, out, err) => {
            busy = false;
            let res = null;
            try { res = JSON.parse(out.trim()); } catch (e) { res = null; }
            if (!res) {
                statusKind = "error";
                statusText = (err || out || plugin.t("rebind_failed", "Failed to update keybind")).trim();
                return;
            }
            if (res.ok) {
                plugin.setSetting("hotkey", res.combo || "");
                statusKind = "ok";
                statusText = res.combo
                    ? plugin.t("rebind_saved", "Bound to {combo}").replace("{combo}", res.combo)
                    : plugin.t("rebind_cleared", "Hotkey removed");
                return;
            }
            if (res.error === "need_modifier") {
                statusKind = "error";
                statusText = plugin.t("rebind_need_mod", "Include SUPER, CTRL, or ALT (unless using an F key)");
                return;
            }
            if (res.error === "conflict") {
                statusKind = "conflict";
                pendingCombo = res.combo || combo;
                statusText = plugin.t("rebind_conflict", "{combo} is already in use").replace("{combo}", pendingCombo);
                return;
            }
            if (res.error === "multiline_conflict") {
                statusKind = "error";
                statusText = plugin.t("rebind_multiline", "{combo} is bound across multiple lines — edit it manually").replace("{combo}", res.combo || combo);
                return;
            }
            if (res.error === "external_conflict") {
                statusKind = "error";
                statusText = plugin.t("rebind_external_conflict", "{combo} is already bound in {file}")
                    .replace("{combo}", res.combo || combo)
                    .replace("{file}", res.conflict_file || "");
                return;
            }
            if (res.error === "readonly") {
                if (plugin.clipboard && plugin.permissions.has("clipboard")) plugin.clipboard.copy(root.ipcCmd);
                statusKind = "error";
                statusText = plugin.t("rebind_readonly", "Keybind file is read-only — command copied");
                return;
            }
            if (res.error === "no_config") {
                if (plugin.clipboard && plugin.permissions.has("clipboard")) plugin.clipboard.copy(root.ipcCmd);
                statusKind = "error";
                statusText = plugin.t("rebind_no_config", "Hyprland config not found — command copied");
                return;
            }
            statusKind = "error";
            statusText = res.error || plugin.t("rebind_failed", "Failed to update keybind");
        });
    }

    function copyIpcCmd() {
        if (!plugin || !plugin.clipboard || !plugin.permissions.has("clipboard")) return;
        plugin.clipboard.copy(ipcCmd);
        statusKind = "ok";
        statusText = plugin.t("cmd_copied", "IPC command copied");
    }

    PluginCard {
        Layout.fillWidth: true
        implicitHeight: hotkeyCol.implicitHeight + Math.round(plugin ? plugin.s(24) : 24)

        ColumnLayout {
            id: hotkeyCol
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: Math.round(plugin ? plugin.s(12) : 12)
            }
            spacing: Math.round(plugin ? plugin.s(8) : 8)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(plugin ? plugin.s(10) : 10)

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    PluginText {
                        text: root.plugin ? root.plugin.t("set_hotkey", "Hotkey") : "Hotkey"
                        font.weight: Font.Medium
                    }
                    PluginText {
                        text: root.plugin ? root.plugin.t("set_hotkey_desc", "Click and press a key combination (Hyprland)") : ""
                        font.pixelSize: Math.round(root.plugin ? root.plugin.s(11) : 11)
                        color: root.plugin ? root.plugin.theme.subtext0 : "transparent"
                    }
                }

                Rectangle {
                    id: captureBox
                    focus: root.recording
                    implicitWidth: Math.max(Math.round(root.plugin ? root.plugin.s(150) : 150), captureLabel.implicitWidth + Math.round(root.plugin ? root.plugin.s(24) : 24))
                    implicitHeight: Math.round(root.plugin ? root.plugin.s(34) : 34)
                    radius: root.plugin ? root.plugin.theme.borderRadius : 8
                    color: root.plugin ? (root.recording ? root.plugin.theme.blue : root.plugin.theme.surface1) : "transparent"

                    PluginText {
                        id: captureLabel
                        anchors.centerIn: parent
                        text: {
                            if (!root.plugin) return "";
                            if (root.recording) return root.plugin.t("rebind_press", "Press keys…");
                            return root.currentHotkey !== "" ? root.currentHotkey : root.plugin.t("rebind_unset", "Not set");
                        }
                        font.pixelSize: Math.round(root.plugin ? root.plugin.s(12) : 12)
                        font.bold: root.currentHotkey !== "" || root.recording
                        color: root.plugin ? (root.recording ? root.plugin.theme.crust : root.plugin.theme.text) : "transparent"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.recording = !root.recording;
                            if (root.recording) {
                                root.statusText = "";
                                root.pendingCombo = "";
                                captureBox.forceActiveFocus();
                            }
                        }
                    }

                    Keys.onPressed: event => {
                        if (!root.recording) return;
                        event.accepted = true;
                        if (event.key === Qt.Key_Escape) {
                            root.recording = false;
                            return;
                        }
                        const key = root.keyNameFor(event);
                        if (!key) return;
                        const mods = [];
                        const hasPrimaryMod = (event.modifiers & Qt.MetaModifier)
                            || (event.modifiers & Qt.ControlModifier)
                            || (event.modifiers & Qt.AltModifier);
                        const isFKey = /^F([1-9]|1[0-2])$/.test(key);
                        if (!isFKey && !hasPrimaryMod) {
                            root.statusKind = "error";
                            root.statusText = root.plugin ? root.plugin.t("rebind_need_mod", "Include SUPER, CTRL, or ALT (unless using an F key)") : "";
                            return;
                        }
                        if (event.modifiers & Qt.MetaModifier) mods.push("SUPER");
                        if (event.modifiers & Qt.ControlModifier) mods.push("CTRL");
                        if (event.modifiers & Qt.AltModifier) mods.push("ALT");
                        if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
                        const combo = mods.concat([key]).join(" + ");
                        root.recording = false;
                        root.applyHotkey(combo, false);
                    }

                    onActiveFocusChanged: {
                        if (!activeFocus && root.recording) root.recording = false;
                    }
                }

                PluginIconButton {
                    visible: root.currentHotkey !== ""
                    icon: "󰅖"
                    onClicked: root.applyHotkey("", false)
                }

                PluginIconButton {
                    visible: root.plugin !== null && root.plugin.permissions.has("clipboard")
                    icon: "󰆏"
                    onClicked: root.copyIpcCmd()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: root.statusText !== ""
                spacing: Math.round(root.plugin ? root.plugin.s(8) : 8)

                PluginText {
                    Layout.fillWidth: true
                    text: root.statusText
                    textFormat: Text.PlainText
                    font.pixelSize: Math.round(root.plugin ? root.plugin.s(11) : 11)
                    color: {
                        if (!root.plugin) return "transparent";
                        if (root.statusKind === "ok") return root.plugin.theme.green;
                        if (root.statusKind === "conflict") return root.plugin.theme.yellow;
                        return root.plugin.theme.red;
                    }
                    wrapMode: Text.Wrap
                }

                PluginButton {
                    visible: root.statusKind === "conflict" && root.pendingCombo !== ""
                    text: root.plugin ? root.plugin.t("rebind_replace", "Replace") : "Replace"
                    onClicked: root.applyHotkey(root.pendingCombo, true)
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin ? root.plugin.t("set_source", "Source language") : "Source language"
        }
        PluginDropdown {
            settingKey: "sourceLang"
            defaultValue: "auto"
            options: root.sourceLangLabels
            values: root.sourceLangCodes
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin ? root.plugin.t("set_target", "Target language") : "Target language"
        }
        PluginDropdown {
            settingKey: "targetLang"
            defaultValue: root.defaultTarget
            options: root.targetLangLabels
            values: root.targetLangCodes
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin ? root.plugin.t("set_provider", "Provider") : "Provider"
        }
        PluginDropdown {
            settingKey: "provider"
            defaultValue: "google"
            options: ["Google Translate", "MyMemory"]
            values: ["google", "mymemory"]
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin ? root.plugin.t("set_position", "Overlay position") : "Overlay position"
        }
        PluginDropdown {
            settingKey: "position"
            defaultValue: "bottom"
            options: root.plugin
                ? [root.plugin.t("opt_bottom", "Bottom"), root.plugin.t("opt_top", "Top")]
                : ["Bottom", "Top"]
            values: ["bottom", "top"]
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin ? root.plugin.t("set_display_sec", "Auto-hide delay (0 = keep open)") : "Auto-hide delay"
        }
        PluginNumber {
            settingKey: "displaySec"
            defaultValue: 10
            from: 0
            to: 60
            stepSize: 1
            suffix: root.plugin ? root.plugin.t("suffix_sec", "s") : "s"
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin.t("autoPaste")
            wrapMode: Text.Wrap
        }
        PluginSwitch { settingKey: "autoPaste"; defaultValue: false }
    }
    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin.t("ocrLang")
            wrapMode: Text.Wrap
        }
        PluginDropdown {
            settingKey: "ocrLang"
            defaultValue: "auto"
            options: [root.plugin.t("opt_auto"), "English + Русский"].concat(Languages.names)
            values: ["auto", "eng+rus", "eng", "rus", "ukr", "spa", "deu", "fra", "por", "pol", "ita", "jpn", "kor", "chi_sim", "tur", "ara", "hye", "vie", "aze", "chi_tra", "ind", "nld", "fas", "hin", "bul", "hrv", "srp", "ben"]
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PluginText {
            Layout.fillWidth: true
            text: root.plugin ? root.plugin.t("set_translit", "Transliterate Cyrillic to Latin") : "Transliterate Cyrillic to Latin"
        }
        PluginSwitch {
            settingKey: "translit"
            defaultValue: false
        }
    }

    component Label: PluginText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
    }
    Label { font.bold: true; text: root.plugin.t("screen") }
    RowLayout {
        Layout.fillWidth: true
        Label { text: root.plugin.t("opacity") }
        PluginNumber { settingKey: "screenOpacity"; defaultValue: 100; from: 30; to: 100; stepSize: 2; suffix: "%" }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: root.plugin.t("size") }
        PluginNumber { settingKey: "screenText"; defaultValue: 100; from: 70; to: 180; stepSize: 5; suffix: "%" }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: root.plugin.t("set_display_sec") }
        PluginNumber { settingKey: "screenSec"; defaultValue: 0; from: 0; to: 120; stepSize: 1; suffix: root.plugin.t("suffix_sec") }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: root.plugin.t("outside") }
        PluginSwitch { settingKey: "screenClick"; defaultValue: true }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: root.plugin.t("motion") }
        PluginSwitch { settingKey: "reducedMotion"; defaultValue: false }
    }
    Label { font.bold: true; text: root.plugin.t("history") }
    Label {
        text: root.plugin.main && root.plugin.main.historyStore.failed
            ? root.plugin.t(root.plugin.main.historyStore.errorKey) : root.plugin.t("privacy")
        color: root.plugin.theme.subtext0
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: root.plugin.t("saveHistory") }
        PluginSwitch { settingKey: "saveHistory"; defaultValue: false }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: root.plugin.t("days") }
        PluginNumber { settingKey: "historyDays"; defaultValue: 30; from: 1; to: 365; stepSize: 1 }
    }
}
