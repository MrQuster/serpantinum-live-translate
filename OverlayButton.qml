import QtQuick
import qs.sdk

PluginButton {
    required property var plugin

    accentColor: plugin.theme.surface0
    textColor: plugin.theme.text
    action_highlight: activeFocus
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: clicked()

    // Activate directly. The SDK's key handler synthesizes a mouse event.
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()
}
