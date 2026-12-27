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
    readonly property bool picking: m ? m.choosingLanguages : false
    readonly property color accentColor: {
        if (!plugin || !m) return "transparent";
        if (m.status === "error") return plugin.theme.red;
        if (m.status === "loading") return plugin.theme.yellow;
        if (m.cacheHit && m.status === "ok") return plugin.theme.green;
        return plugin.theme.blue;
    }

    layer: "overlay"
    keyboardFocus: false
    WlrLayershell.keyboardFocus: m && (m.editing || picking) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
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

                    OverlayButton {
                        id: languageButton
                        Layout.alignment: Qt.AlignTop
                        plugin: root.plugin
                        compact: true
                        accent: root.m && root.m.copiedFlash ? root.plugin.theme.green : root.accentColor
                        text: {
                            if (!root.m) return "";
                            if (root.m.copiedFlash) return root.plugin.t("copied", "Copied");
                            return root.m.badgeText + (root.picking ? "  ▴" : "  ▾");
                        }
                        Accessible.name: root.plugin.t("choose_languages", "Choose languages") + " " + text
                        onClicked: if (root.m) root.m.setChoosingLanguages(!root.picking)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Math.round(root.plugin.s(2))

                        PluginText {
                            Layout.fillWidth: true
                            visible: root.m && root.m.sourceText !== ""
                            textFormat: Text.PlainText
                            text: root.m ? root.m.displayText(root.m.sourceText.slice(0, 240).replace(/\s+/g, " ")) : ""
                            font.pixelSize: Math.round(root.plugin.s(11))
                            color: Qt.alpha(root.plugin.theme.subtext0, 0.85)
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Flickable {
                            id: bodyScroll
                            Layout.fillWidth: true
                            implicitHeight: {
                                const full = translatedLabel.implicitHeight;
                                if (root.picking && translatedLabel.lineCount > 4)
                                    return Math.ceil(full * 4 / translatedLabel.lineCount);
                                return Math.min(full, Math.round(root.plugin.s(220)));
                            }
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
                                    if (root.m.translatedText) return root.m.displayText(root.m.translatedText);
                                    if (root.m.status === "loading") return root.plugin.t("translating", "Translating…");
                                    if (root.m.status === "error") return root.m.errorText;
                                    if (root.m.editing && phraseInput.text.length > 0)
                                        return root.plugin.t("input_ready", "Press Enter to translate");
                                    if (root.m.clipboardEmpty)
                                        return root.plugin.t("empty_clipboard", "Clipboard is empty — type a phrase below");
                                    return root.plugin.t("input_prompt", "Type or paste text to translate");
                                }
                                font.pixelSize: Math.round(root.plugin.s(14))
                                font.weight: Font.Medium
                                color: root.m && root.m.status === "error" && !root.m.translatedText
                                    ? root.plugin.theme.red : root.plugin.theme.text
                                wrapMode: Text.Wrap
                            }
                        }

                        PluginText {
                            Layout.fillWidth: true
                            visible: root.m && root.m.completedLength > 0 && root.m.status !== "ok"
                            textFormat: Text.PlainText
                            text: {
                                if (!visible || !root.m || !root.m.sourceText) return "";
                                if (root.m.status === "error" && !root.m.canRetry) return root.m.errorText;
                                const percent = Math.floor(100 * root.m.completedLength / root.m.sourceText.length);
                                const label = root.m.status === "error"
                                    ? root.plugin.t("interrupted", "Translation interrupted")
                                    : root.plugin.t("translating", "Translating…");
                                return label + " · " + percent + "%";
                            }
                            wrapMode: Text.Wrap
                            font.pixelSize: Math.round(root.plugin.s(11))
                            color: root.accentColor
                        }
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        Layout.fillWidth: false
                        spacing: Math.round(root.plugin.s(2))

                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            spacing: Math.round(root.plugin.s(2))

                            OverlayButton {
                                id: retryButton
                                visible: root.m && root.m.canRetry && !root.m.editing && !root.picking
                                plugin: root.plugin
                                text: root.plugin.t("retry", "Retry")
                                onClicked: root.m.retryTranslation()
                            }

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
                                visible: root.m && root.m.status === "ok" && !root.m.editing
                                    && root.m.detectedLang !== "" && root.m.detectedLang !== "auto"
                                    && root.m.detectedLang.toLowerCase() !== root.m.targetLang.toLowerCase()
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
                                    root.m.setChoosingLanguages(false);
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

                LanguagePicker {
                    id: picker
                    Layout.fillWidth: true
                    visible: root.picking
                    plugin: root.plugin
                    onAccepted: (source, target) => {
                        root.m.setChoosingLanguages(false);
                        root.m.setLanguages(source, target);
                    }
                    onCancelled: root.m.setChoosingLanguages(false)
                }

                Rectangle {
                    Layout.fillWidth: true
                    visible: root.m && root.m.editing && !root.picking
                    implicitHeight: Math.max(Math.round(root.plugin.s(36)), Math.min(
                        Math.round(root.plugin.s(112)), phraseInput.contentHeight + Math.round(root.plugin.s(16))))
                    radius: Math.max(6, root.plugin.theme.borderRadius - 2)
                    color: Qt.alpha(root.plugin.theme.surface0, 0.85)
                    border.width: 1
                    border.color: phraseInput.activeFocus ? Qt.alpha(root.plugin.theme.blue, 0.8) : Qt.alpha(root.plugin.theme.surface2, 0.5)

                    Flickable {
                        id: editorScroll
                        anchors.fill: parent
                        anchors.leftMargin: Math.round(root.plugin.s(10))
                        anchors.rightMargin: anchors.leftMargin
                        anchors.topMargin: Math.round(root.plugin.s(8))
                        anchors.bottomMargin: anchors.topMargin
                        contentWidth: width
                        contentHeight: phraseInput.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height

                        function revealCursor() {
                            const cursor = phraseInput.cursorRectangle;
                            const bottom = cursor.y + cursor.height;
                            if (cursor.y < contentY) contentY = cursor.y;
                            else if (bottom > contentY + height) contentY = Math.max(0, bottom - height);
                        }

                        TextEdit {
                            id: phraseInput
                            width: editorScroll.width
                            height: Math.max(editorScroll.height, contentHeight)
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.Wrap
                            selectByMouse: true
                            font.family: root.plugin.theme.fontFamily
                            font.pixelSize: Math.round(root.plugin.s(13))
                            color: root.plugin.theme.text
                            selectionColor: Qt.alpha(root.plugin.theme.blue, 0.35)
                            selectedTextColor: root.plugin.theme.text
                            onCursorRectangleChanged: editorScroll.revealCursor()

                            Keys.onPressed: event => {
                                if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                                event.accepted = true;
                                if (event.modifiers & Qt.ShiftModifier) {
                                    if (selectedText) remove(selectionStart, selectionEnd);
                                    insert(cursorPosition, "\n");
                                } else if (root.m && text.trim()) {
                                    root.m.submitText(text);
                                    clear();
                                }
                            }
                            Keys.onEscapePressed: if (root.m) root.m.closeOverlay()
                        }
                    }

                    PluginText {
                        anchors {
                            left: editorScroll.left
                            right: editorScroll.right
                            verticalCenter: parent.verticalCenter
                        }
                        visible: phraseInput.text === "" && !phraseInput.inputMethodComposing
                        textFormat: Text.PlainText
                        text: root.plugin.t("placeholder", "Enter to translate · Shift+Enter for a new line")
                        font.pixelSize: Math.round(root.plugin.s(12))
                        color: Qt.alpha(root.plugin.theme.subtext0, 0.85)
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
            if (root.m && root.m.editing) root.startEditing();
        }
        function onChoosingLanguagesChanged() {
            if (!root.m) return;
            if (root.m.choosingLanguages) {
                picker.selectPair(root.m.activeSourceLang, root.m.targetLang);
            } else if (root.m.editing) {
                phraseInput.forceActiveFocus();
            }
        }
        function onSourceTextChanged() { bodyScroll.contentY = 0; }
    }

    function startEditing() {
        phraseInput.text = root.m.sourceText;
        phraseInput.selectAll();
        phraseInput.forceActiveFocus();
    }

    Component.onCompleted: {
        if (root.m && root.m.editing) root.startEditing();
    }
}
