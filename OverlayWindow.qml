import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Wayland
import qs.sdk

PluginWindow {
    id: root

    readonly property var m: plugin ? plugin.main : null
    readonly property bool isTop: plugin ? plugin.setting("position", "bottom") === "top" : false
    readonly property int edgeMargin: plugin ? Math.round(plugin.s(isTop ? 58 : 76)) : 76
    readonly property int cardWidth: Math.min(screen ? screen.width - 48 : 640, plugin ? Math.round(plugin.s(560)) : 560)
    readonly property int maxBodyHeight: plugin ? Math.round(plugin.s(220)) : 220
    readonly property color accentColor: {
        if (!plugin || !m) return "transparent";
        if (m.status === "error") return plugin.theme.red;
        if (m.status === "loading") return plugin.theme.yellow;
        if (m.cacheHit && m.status === "ok") return plugin.theme.green;
        return plugin.theme.blue;
    }

    layer: "overlay"
    keyboardFocus: false
    WlrLayershell.keyboardFocus: m && m.editing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusiveZone: 0
    implicitWidth: cardWidth
    implicitHeight: Math.max(Math.round(plugin ? plugin.s(64) : 64), card.implicitHeight)

    anchors {
        top: root.isTop
        bottom: !root.isTop
    }
    margins {
        top: root.isTop ? root.edgeMargin : 0
        bottom: !root.isTop ? root.edgeMargin : 0
    }

    Item {
        anchors.fill: parent
        opacity: 1

        Behavior on opacity {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        PluginCard {
            id: card
            width: root.cardWidth
            implicitHeight: layout.implicitHeight + Math.round(root.plugin ? root.plugin.s(24) : 24)
            baseColor: Qt.alpha(root.plugin.theme.base, 0.95)
            border.width: 1
            border.color: Qt.alpha(root.accentColor, 0.45)

            HoverHandler {
                onHoveredChanged: if (root.m) root.m.setHovered(hovered)
            }

            ColumnLayout {
                id: layout
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: Math.round(root.plugin.s(12))
                }
                spacing: Math.round(root.plugin.s(8))

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(root.plugin.s(10))

                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        spacing: Math.round(root.plugin.s(4))

                        Rectangle {
                            implicitWidth: badgeLabel.implicitWidth + Math.round(root.plugin.s(16))
                            implicitHeight: Math.round(root.plugin.s(26))
                            radius: Math.round(root.plugin.s(13))
                            color: Qt.alpha(root.accentColor, 0.16)
                            border.width: 1
                            border.color: Qt.alpha(root.accentColor, 0.45)

                            PluginText {
                                id: badgeLabel
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: root.m ? (root.m.copiedFlash ? root.plugin.t("copied", "Copied") : root.m.badgeText) : "TR"
                                font.pixelSize: Math.round(root.plugin.s(11))
                                font.bold: true
                                color: root.m && root.m.copiedFlash ? root.plugin.theme.green : root.accentColor
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Math.round(root.plugin.s(2))

                        PluginText {
                            Layout.fillWidth: true
                            visible: root.m && root.m.sourceText !== ""
                            textFormat: Text.PlainText
                            text: root.m ? root.m.displayText(root.m.sourceText) : ""
                            font.pixelSize: Math.round(root.plugin.s(11))
                            color: Qt.alpha(root.plugin.theme.subtext0, 0.85)
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Flickable {
                            id: bodyScroll
                            Layout.fillWidth: true
                            implicitHeight: Math.min(translatedLabel.implicitHeight, root.maxBodyHeight)
                            contentWidth: width
                            contentHeight: translatedLabel.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            interactive: contentHeight > height

                            ScrollBar.vertical: ScrollBar {
                                policy: bodyScroll.contentHeight > bodyScroll.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                            }

                            PluginText {
                                id: translatedLabel
                                width: bodyScroll.width
                                textFormat: Text.PlainText
                                text: {
                                    if (!root.m) return "";
                                    if (root.m.status === "loading") return root.plugin.t("translating", "Translating…");
                                    if (root.m.status === "error") return root.m.errorText;
                                    if (root.m.status === "ok") return root.m.displayText(root.m.translatedText);
                                    return root.plugin.t("empty_clipboard", "Clipboard is empty — type a phrase below");
                                }
                                font.pixelSize: Math.round(root.plugin.s(14))
                                font.weight: Font.Medium
                                color: root.m && root.m.status === "error" ? root.plugin.theme.red : root.plugin.theme.text
                                wrapMode: Text.Wrap
                            }
                        }

                        PluginText {
                            Layout.fillWidth: true
                            visible: root.m && root.m.truncated
                            textFormat: Text.PlainText
                            text: root.plugin.t("truncated_note", "Input shortened to fit the translation limit")
                            wrapMode: Text.Wrap
                            font.pixelSize: Math.round(root.plugin.s(10))
                            color: root.plugin.theme.yellow
                        }
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        Layout.fillWidth: false
                        spacing: Math.round(root.plugin.s(2))

                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            spacing: Math.round(root.plugin.s(2))

                            PluginIconButton {
                                id: copyButton
                                visible: root.m && root.m.status === "ok" && root.m.translatedText !== ""
                                icon: root.m && root.m.copiedFlash ? "󰄬" : "󰆏"
                                textColor: root.m && root.m.copiedFlash ? root.plugin.theme.green : root.plugin.theme.subtext1
                                Accessible.role: Accessible.Button
                                Accessible.onPressAction: clicked()
                                Accessible.name: root.plugin ? root.plugin.t("tip_copy", "Copy translation") : ""
                                onClicked: if (root.m) root.m.copyTranslation()
                            }

                            PluginIconButton {
                                id: swapButton
                                visible: root.m && root.m.detectedLang !== "" && root.m.detectedLang !== "auto"
                                icon: "󰓡"
                                textColor: root.plugin.theme.subtext1
                                Accessible.role: Accessible.Button
                                Accessible.onPressAction: clicked()
                                Accessible.name: root.plugin ? root.plugin.t("tip_swap", "Swap languages") : ""
                                onClicked: if (root.m) root.m.swapLanguages()
                            }

                            PluginIconButton {
                                id: editButton
                                icon: "󰏫"
                                textColor: root.m && root.m.editing ? root.plugin.theme.blue : root.plugin.theme.subtext1
                                Accessible.role: Accessible.Button
                                Accessible.onPressAction: clicked()
                                Accessible.name: root.plugin ? root.plugin.t("tip_edit", "Type phrase") : ""
                                onClicked: {
                                    if (!root.m) return;
                                    root.m.setEditing(!root.m.editing);
                                    if (root.m.editing) phraseInput.forceActiveFocus();
                                }
                            }

                            PluginIconButton {
                                id: closeButton
                                icon: "󰅖"
                                textColor: root.plugin.theme.subtext1
                                Accessible.role: Accessible.Button
                                Accessible.onPressAction: clicked()
                                Accessible.name: root.plugin ? root.plugin.t("tip_close", "Close") : ""
                                onClicked: if (root.m) root.m.closeOverlay()
                            }
                        }

                        // Size the column before hover, even when only Edit and Close are visible.
                        FontMetrics {
                            id: hintMetrics
                            font: actionHint.font
                        }

                        PluginText {
                            id: actionHint
                            Layout.alignment: Qt.AlignRight
                            Layout.minimumWidth: Math.ceil(Math.max(
                                copyButton.visible ? hintMetrics.advanceWidth(copyButton.Accessible.name) : 0,
                                swapButton.visible ? hintMetrics.advanceWidth(swapButton.Accessible.name) : 0,
                                hintMetrics.advanceWidth(editButton.Accessible.name),
                                hintMetrics.advanceWidth(closeButton.Accessible.name))) + 2
                            textFormat: Text.PlainText
                            text: {
                                if (copyButton.isHoveredOrHighlighted) return copyButton.Accessible.name;
                                if (swapButton.isHoveredOrHighlighted) return swapButton.Accessible.name;
                                if (editButton.isHoveredOrHighlighted) return editButton.Accessible.name;
                                if (closeButton.isHoveredOrHighlighted) return closeButton.Accessible.name;
                                return " ";
                            }
                            font.pixelSize: Math.round(root.plugin.s(10))
                            color: root.plugin.theme.subtext0
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    visible: root.m ? root.m.editing : false
                    implicitHeight: Math.round(root.plugin.s(36))
                    radius: Math.max(6, root.plugin.theme.borderRadius - 2)
                    color: Qt.alpha(root.plugin.theme.surface0, 0.85)
                    border.width: 1
                    border.color: phraseInput.activeFocus ? Qt.alpha(root.plugin.theme.blue, 0.8) : Qt.alpha(root.plugin.theme.surface2, 0.5)

                    TextInput {
                        id: phraseInput
                        anchors {
                            fill: parent
                            leftMargin: Math.round(root.plugin.s(10))
                            rightMargin: Math.round(root.plugin.s(10))
                        }
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: root.plugin.theme.fontFamily
                        font.pixelSize: Math.round(root.plugin.s(13))
                        color: root.plugin.theme.text
                        selectionColor: Qt.alpha(root.plugin.theme.blue, 0.35)
                        selectedTextColor: root.plugin.theme.text
                        clip: true

                        onAccepted: {
                            if (root.m && text.trim() !== "") {
                                const q = text;
                                text = "";
                                root.m.translateText(q);
                            }
                        }
                        Keys.onEscapePressed: if (root.m) root.m.closeOverlay()
                    }

                    PluginText {
                        anchors {
                            left: phraseInput.left
                            right: phraseInput.right
                            verticalCenter: parent.verticalCenter
                        }
                        visible: phraseInput.text === ""
                        textFormat: Text.PlainText
                        text: root.plugin.t("placeholder", "Type text to translate and press Enter…")
                        font.pixelSize: Math.round(root.plugin.s(12))
                        color: Qt.alpha(root.plugin.theme.subtext0, 0.7)
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Connections {
        target: root.m
        ignoreUnknownSignals: true
        function onEditingChanged() {
            if (root.m && root.m.editing) {
                phraseInput.text = root.m.sourceText;
                phraseInput.selectAll();
                phraseInput.forceActiveFocus();
            }
        }
    }

    Component.onCompleted: {
        if (root.m && root.m.editing) {
            phraseInput.forceActiveFocus();
        }
    }
}
