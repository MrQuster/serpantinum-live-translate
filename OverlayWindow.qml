pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs as Shell
import qs.sdk
import "Placement.js" as Placement

PluginWindow {
    id: root

    readonly property var m: plugin ? plugin.main : null
    readonly property bool isTop: plugin ? plugin.setting("position", "bottom") === "top" : false
    readonly property int edgeMargin: plugin ? Math.round(plugin.s(isTop ? 58 : 76)) : 76
    readonly property int cardWidth: Math.min(width > 48 ? width - 48 : 640, plugin ? Math.round(plugin.s(560)) : 560)
    readonly property bool picking: m ? m.choosingLanguages : false

    readonly property bool onScreen: !!m && m.page === "screen"
    readonly property bool browsing: !!m && m.page === "history"
    readonly property bool reduced: !!m && m.reducedMotion
    property bool mounted: false
    readonly property bool closing: !m || m.closing
    layer: "overlay"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.keyboardFocus: !closing && (m.editing || picking || browsing || onScreen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: closing ? noInput : null
    Region { id: noInput; width: 0; height: 0 }
    Shortcut { sequence: "Escape"; enabled: !root.closing; onActivated: root.m.closeOverlay() }
    // The first press outside dismisses the overlay, even on another monitor.
    Variants {
        model: root.closing && !root.onScreen ? [] : Quickshell.screens.filter(screen => screen !== root.screen)
        delegate: PluginWindow {
            id: extra
            required property var modelData
            screen: modelData
            plugin: root.plugin
            layer: "overlay"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            mask: root.closing ? emptyRegion : null
            Region { id: emptyRegion; width: 0; height: 0 }
            MouseArea {
                anchors.fill: parent
                enabled: !root.onScreen
                acceptedButtons: Qt.AllButtons
                onPressed: if (!root.closing) root.m.closeOverlay()
            }
            Loader {
                anchors.fill: parent
                active: root.onScreen
                sourceComponent: ScreenLayer {
                    plugin: root.plugin
                    output: extra.modelData
                    primary: false
                }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        enabled: !root.onScreen
        onPressed: mouse => {
            const panel = root.browsing ? library : card;
            if (!root.closing && !panel.contains(mapToItem(panel, mouse.x, mouse.y)))
                root.m.closeOverlay();
        }
    }
    Item {
        id: entrance
        visible: !root.browsing && !root.onScreen
        property real phase: root.mounted && !root.closing ? 1 : 0
        Behavior on phase {
            NumberAnimation {
                duration: root.closing ? 135 : 195
                easing.type: Easing.OutCubic
            }
        }
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cardWidth
        height: card.implicitHeight
        y: (root.isTop ? root.edgeMargin : parent.height - height - root.edgeMargin)
        transform: Translate { y: root.reduced ? 0 : (root.isTop ? -1 : 1) * root.plugin.s(14) * (1 - entrance.phase) }
        opacity: phase
        scale: root.reduced ? 1 : 0.97 + 0.03 * phase
        transformOrigin: root.isTop ? Item.Top : Item.Bottom

        PluginCard {
            id: card
            width: root.cardWidth
            implicitHeight: layout.implicitHeight + Math.round(root.plugin ? root.plugin.s(24) : 24)
            baseColor: root.plugin.theme.base
            color: baseColor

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
                        horizontalPadding: Math.round(root.plugin.s(9))
                        icon: root.picking ? "󰅃" : "󰅀"
                        text: {
                            if (!root.m) return "";
                            if (root.m.copiedFlash) return root.plugin.t("copied", "Copied");
                            return root.m.badgeText;
                        }
                        Accessible.name: root.plugin.t("choose_languages", "Choose languages") + " " + text
                        onClicked: if (root.m) root.m.setChoosingLanguages(!root.picking)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        // Align the first visible line independently of the hint and result height.
                        Layout.topMargin: Math.max(0, Math.round((languageButton.implicitHeight
                            - (sourceLabel.visible ? sourceLabel.implicitHeight : bodyMetrics.height)) / 2))
                        spacing: Math.round(root.plugin.s(2))

                        FontMetrics {
                            id: bodyMetrics
                            font: translatedLabel.font
                        }

                        PluginText {
                            id: sourceLabel
                            Layout.fillWidth: true
                            visible: root.m && root.m.sourceText !== "" && root.m.status !== "idle"
                            textFormat: Text.PlainText
                            text: root.m ? root.m.displayText(root.m.sourceText.slice(0, 240).replace(/\s+/g, " ")) : ""
                            font.pixelSize: Math.round(root.plugin.s(11))
                            color: root.plugin.theme.subtext0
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
                            color: root.plugin.theme.subtext0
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
                                id: captureButton
                                icon: "󰹑"
                                visible: !root.picking && !phraseInput.text.length && root.m.editing && !root.m.canRetry && root.m.status !== "loading"
                                Accessible.name: root.plugin.t("ocr")
                                onClicked: root.m.capture(false, true)
                            }
                            PluginIconButton {
                                id: screenButton
                                icon: "󰍹"
                                visible: captureButton.visible
                                Accessible.name: root.plugin.t("screen")
                                onClicked: root.m.capture(true, true)
                            }
                            PluginIconButton {
                                id: historyButton
                                icon: "󰋚"
                                visible: !root.picking && !phraseInput.text.length && root.m.status !== "loading"
                                Accessible.name: root.plugin.t("history")
                                onClicked: root.m.openHistory()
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
                                hintMetrics.advanceWidth(captureButton.Accessible.name),
                                hintMetrics.advanceWidth(screenButton.Accessible.name),
                                hintMetrics.advanceWidth(historyButton.Accessible.name),
                                hintMetrics.advanceWidth(editButton.Accessible.name),
                                hintMetrics.advanceWidth(closeButton.Accessible.name))) + 2
                            textFormat: Text.PlainText
                            text: {
                                if (screenButton.visible && screenButton.isHoveredOrHighlighted) return screenButton.Accessible.name;
                                if (historyButton.visible && historyButton.isHoveredOrHighlighted) return historyButton.Accessible.name;
                                if (captureButton.visible && captureButton.isHoveredOrHighlighted) return captureButton.Accessible.name;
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
                    color: root.plugin.theme.surface0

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

    Loader {
        anchors.fill: parent
        active: root.onScreen
        sourceComponent: ScreenLayer {
            plugin: root.plugin
            output: root.screen
            primary: true
        }
    }
    Loader {
        id: library
        anchors.centerIn: parent
        width: Math.min(parent.width - 24, root.plugin.s(760))
        height: Math.min(parent.height - 40, root.plugin.s(590))
        active: root.browsing
        focus: active
        opacity: entrance.phase
        scale: root.reduced ? 1 : 0.97 + 0.03 * entrance.phase
        sourceComponent: HistoryPage { plugin: root.plugin }
    }
    Connections {
        target: root.m
        ignoreUnknownSignals: true
        function onLoadEditor(content) {
            phraseInput.text = content;
            phraseInput.selectAll();
            phraseInput.forceActiveFocus();
        }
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
        const active = root.onScreen && root.m.screenData
            ? Placement.owner(root.m.screenData.region, Quickshell.screens) : Shell.Compositor.focusedScreen();
        if (active) root.screen = active;
        Qt.callLater(() => root.mounted = true);
        if (root.m && root.m.editing) root.startEditing();
    }
}
