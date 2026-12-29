pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.sdk
import "Placement.js" as Placement

Item {
    id: canvasRoot
    required property var plugin
    required property var output
    required property bool primary
    readonly property var m: plugin.main
    readonly property var dataSet: m ? m.screenData : null
    readonly property var region: dataSet ? dataSet.region : null
    readonly property var boxes: dataSet && output ? Placement.layout(dataSet.boxes, Quickshell.screens, output) : []
    readonly property bool closing: !m || m.closing
    readonly property real textScale: m ? m.numberSetting("screenText", 100, 70, 180) / 100 : 1
    readonly property real tint: m ? m.numberSetting("screenOpacity", 100, 30, 100) / 100 : 1
    property int expanded: -1
    property bool mounted: false
    Component.onCompleted: Qt.callLater(() => mounted = true)
    clip: true

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: {
            if (canvasRoot.expanded >= 0) canvasRoot.expanded = -1;
            else if (!canvasRoot.closing && canvasRoot.m.settingBool("screenClick", true)) canvasRoot.m.closeOverlay();
        }
    }

    component FadeIn: Item {
        property bool shown: true
        property real phase: canvasRoot.mounted && shown && !canvasRoot.closing ? 1 : 0
        opacity: phase
        transform: Translate { y: canvasRoot.m && !canvasRoot.m.reducedMotion ? (1 - fade.phase) * 3 : 0 }
        id: fade
        Behavior on phase {
            NumberAnimation {
                duration: canvasRoot.closing ? 125 : 180
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1]
            }
        }
    }

    Repeater {
        model: canvasRoot.boxes
        delegate: FadeIn {
            id: phrase
            required property var modelData
            readonly property int idx: modelData.index
            readonly property string translation: canvasRoot.m && idx < canvasRoot.m.screenResults.length
                ? canvasRoot.m.displayText(canvasRoot.m.screenResults[idx]) : ""
            x: modelData.x
            y: modelData.y
            width: modelData.w
            height: modelData.h
            shown: translation !== ""
            visible: shown

            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(canvasRoot.plugin.theme.base, canvasRoot.tint)
                radius: Math.min(height / 4, canvasRoot.plugin.theme.borderRadius)
                border.width: hover.hovered ? 1 : 0
                border.color: canvasRoot.plugin.theme.blue
                clip: true
                PluginText {
                    anchors.fill: parent
                    anchors.leftMargin: Math.min(5, parent.width / 10)
                    anchors.rightMargin: anchors.leftMargin
                    textFormat: Text.PlainText
                    text: phrase.translation
                    font.weight: Font.Medium
                    font.pixelSize: Math.round(Math.max(12, phrase.modelData.font * 1.14) * canvasRoot.textScale)
                    fontSizeMode: Text.Fit
                    minimumPixelSize: Math.min(font.pixelSize, 10)
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (canvasRoot.m) canvasRoot.m.setHovered(hovered)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: canvasRoot.expanded = phrase.idx
                }
            }
        }
    }

    FadeIn {
        id: bar
        visible: canvasRoot.primary && !!canvasRoot.region
        width: Math.min(canvasRoot.width - 12, buttons.implicitWidth + 16)
        height: buttons.implicitHeight + 10
        x: !visible ? 0 : Math.round(Math.max(6, Math.min(canvasRoot.width - width - 6,
            canvasRoot.region.x - canvasRoot.output.x + (canvasRoot.region.w - width) / 2)))
        y: {
            if (!visible) return 0;
            const above = canvasRoot.region.y - canvasRoot.output.y - height - 8;
            const below = canvasRoot.region.y - canvasRoot.output.y + canvasRoot.region.h + 8;
            if (above >= 6) return above;
            return Math.min(canvasRoot.height - height - 6, below);
        }
        PluginCard {
            anchors.fill: parent
            color: canvasRoot.plugin.theme.base
            border.color: canvasRoot.plugin.theme.surface1
            HoverHandler { onHoveredChanged: if (canvasRoot.m) canvasRoot.m.setHovered(hovered) }
            MouseArea { anchors.fill: parent }
            RowLayout {
                id: buttons
                anchors.centerIn: parent
                width: parent.width - 16
                spacing: 4
                PluginText {
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: {
                        if (!canvasRoot.m || !canvasRoot.dataSet) return "";
                        if (canvasRoot.m.status === "error") return canvasRoot.m.errorText;
                        if (canvasRoot.m.copiedFlash) return canvasRoot.plugin.t("copied");
                        if (canvasRoot.m.status === "loading")
                            return canvasRoot.plugin.t("translating") + "  " + canvasRoot.m.screenResults.length + "/" + canvasRoot.dataSet.boxes.length;
                        return canvasRoot.m.badgeText;
                    }
                }
                OverlayButton {
                    plugin: canvasRoot.plugin
                    visible: canvasRoot.m && canvasRoot.m.canRetry
                    text: canvasRoot.plugin.t("retry")
                    onClicked: canvasRoot.m.retryTranslation()
                }
                PluginIconButton {
                    visible: canvasRoot.m && canvasRoot.m.status === "ok" && canvasRoot.plugin.permissions.has("clipboard")
                    icon: "󰆏"
                    Accessible.name: canvasRoot.plugin.t("tip_copy")
                    onClicked: canvasRoot.m.copyTranslation()
                }
                PluginIconButton {
                    icon: "󰅖"
                    Accessible.name: canvasRoot.plugin.t("tip_close")
                    onClicked: canvasRoot.m.closeOverlay()
                }
            }
        }
    }

    // A short source string can translate to several lines even at the
    // smallest readable size. Click the phrase to read it at full size.
    PluginCard {
        visible: canvasRoot.expanded >= 0 && !!canvasRoot.dataSet
        anchors.centerIn: parent
        width: Math.min(canvasRoot.width - 28, canvasRoot.plugin.s(520))
        height: Math.min(canvasRoot.height - 28, detail.implicitHeight + 32)
        color: canvasRoot.plugin.theme.base
        border.color: canvasRoot.plugin.theme.blue
        HoverHandler { onHoveredChanged: if (canvasRoot.m) canvasRoot.m.setHovered(hovered) }
        MouseArea { anchors.fill: parent; onClicked: canvasRoot.expanded = -1 }
        Flickable {
            anchors.fill: parent
            anchors.margins: 16
            clip: true
            contentHeight: detail.implicitHeight
            ScrollBar.vertical: ScrollBar {}
            PluginText {
                id: detail
                width: parent.width
                textFormat: Text.PlainText
                text: !canvasRoot.dataSet || canvasRoot.expanded < 0 ? "" : canvasRoot.dataSet.boxes[canvasRoot.expanded].text
                    + "\n\n" + canvasRoot.m.displayText(canvasRoot.m.screenResults[canvasRoot.expanded])
                wrapMode: Text.Wrap
                font.pixelSize: Math.round(canvasRoot.plugin.s(16) * canvasRoot.textScale)
            }
        }
    }
}
