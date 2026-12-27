import QtQuick
import QtQuick.Controls
import qs.sdk

AbstractButton {
    id: control
    required property var plugin
    property color accent: plugin.theme.blue
    property bool primary: false
    property bool compact: false

    implicitHeight: Math.round(plugin.s(compact ? 28 : 32))
    implicitWidth: label.implicitWidth + Math.round(plugin.s(compact ? 18 : 26))
    hoverEnabled: true
    Accessible.name: text
    background: Rectangle {
        radius: Math.min(height / 2, control.plugin.theme.borderRadius)
        color: {
            const color = control.accent;
            if (control.primary) return control.down ? Qt.darker(color, 1.12) : color;
            return Qt.alpha(color, control.down ? 0.28 : control.hovered ? 0.22 : 0.12);
        }
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? control.plugin.theme.text : Qt.alpha(control.accent, 0.4)
    }
    contentItem: PluginText {
        id: label
        textFormat: Text.PlainText
        text: control.text
        font.pixelSize: Math.round(control.plugin.s(control.compact ? 11 : 12))
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: control.primary ? control.plugin.theme.crust : control.accent
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
