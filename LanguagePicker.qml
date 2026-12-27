pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.sdk
import "Languages.js" as Languages

ColumnLayout {
    id: picker

    required property var plugin
    readonly property int rowHeight: Math.round(plugin.s(30))
    readonly property int listInset: Math.round(plugin.s(4))
    signal accepted(string source, string target)
    signal cancelled()

    spacing: Math.round(plugin.s(8))

    function selectPair(source, target) {
        from.select(source);
        to.select(target);
        from.list.forceActiveFocus();
    }

    Keys.onEscapePressed: cancelled()
    Keys.onReturnPressed: confirmSelection()
    Keys.onEnterPressed: confirmSelection()

    function confirmSelection() {
        if (cancelButton.activeFocus) cancelled();
        else applyButton.clicked();
    }

    component LanguageColumn: ColumnLayout {
        id: column
        required property string title
        required property bool allowAuto
        readonly property var codes: allowAuto ? ["auto"].concat(Languages.codes) : Languages.codes
        readonly property var labels: allowAuto
            ? [picker.plugin.t("opt_auto", "Auto-detect")].concat(Languages.labels) : Languages.labels
        property alias list: choices

        function select(code) {
            const index = Languages.indexOf(code);
            choices.currentIndex = Math.max(0, index + (allowAuto ? 1 : 0));
            choices.positionViewAtIndex(choices.currentIndex, ListView.Contain);
        }

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: Math.round(picker.plugin.s(4))

        PluginText {
            Layout.fillWidth: true
            text: column.title
            textFormat: Text.PlainText
            font.pixelSize: Math.round(picker.plugin.s(12))
            font.weight: Font.DemiBold
            color: picker.plugin.theme.subtext1
            elide: Text.ElideRight
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 5 * picker.rowHeight + 2 * picker.listInset
            radius: Math.max(4, picker.plugin.theme.borderRadius - 3)
            color: Qt.alpha(picker.plugin.theme.surface0, 0.65)

            ListView {
                id: choices
                anchors.fill: parent
                anchors.margins: picker.listInset
                clip: true
                activeFocusOnTab: true
                Accessible.name: column.title
                model: column.labels
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 0
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AlwaysOn }

                delegate: AbstractButton {
                    id: option
                    required property int index
                    required property string modelData
                    readonly property bool selected: ListView.isCurrentItem

                    width: choices.width - Math.round(picker.plugin.s(10))
                    height: picker.rowHeight
                    hoverEnabled: true
                    focusPolicy: Qt.NoFocus
                    text: modelData
                    Accessible.name: text
                    Accessible.role: Accessible.ListItem
                    Accessible.selected: selected
                    onClicked: {
                        choices.currentIndex = index;
                        choices.forceActiveFocus();
                    }
                    background: Rectangle {
                        radius: Math.max(4, picker.plugin.theme.borderRadius - 5)
                        color: option.selected ? Qt.alpha(picker.plugin.theme.blue, 0.2)
                            : option.hovered ? Qt.alpha(picker.plugin.theme.text, 0.08) : "transparent"
                        border.width: choices.activeFocus && option.selected ? 1 : 0
                        border.color: picker.plugin.theme.blue
                    }
                    contentItem: PluginText {
                        leftPadding: Math.round(picker.plugin.s(9))
                        text: option.text
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(picker.plugin.s(12))
                        font.weight: option.selected ? Font.DemiBold : Font.Normal
                        color: option.selected ? picker.plugin.theme.blue : picker.plugin.theme.text
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(picker.plugin.s(10))

        LanguageColumn {
            id: from
            title: picker.plugin.t("set_source", "Source language")
            allowAuto: true
            list.KeyNavigation.right: to.list
        }
        LanguageColumn {
            id: to
            title: picker.plugin.t("set_target", "Target language")
            allowAuto: false
            list.KeyNavigation.left: from.list
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(picker.plugin.s(8))
        Item { Layout.fillWidth: true }

        OverlayButton {
            id: cancelButton
            plugin: picker.plugin
            accent: picker.plugin.theme.subtext1
            text: picker.plugin.t("cancel", "Cancel")
            onClicked: picker.cancelled()
        }
        OverlayButton {
            id: applyButton
            plugin: picker.plugin
            primary: true
            text: picker.plugin.t("apply", "Apply")
            KeyNavigation.tab: from.list
            onClicked: picker.accepted(from.codes[from.list.currentIndex], to.codes[to.list.currentIndex])
        }
    }
}
