pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.sdk
import qs as Shell
import "History.js" as History
import "Languages.js" as Languages

PluginCard {
    id: page
    required property var plugin
    readonly property var main: plugin.main
    readonly property var store: main.historyStore
    readonly property var rows: store.entries
    property Item hintAction: null
    property bool starred: false
    property bool confirming: false
    property bool narrow: width < s(610)
    property var expanded: null
    property var copied: null
    readonly property var matches: History.filter(rows, search.text, from.code, to.code, starred)
    function s(n) { return Math.round(plugin.s(n)); }
    function t(key) { return plugin.t(key); }

    baseColor: plugin.theme.base
    LayoutMirroring.enabled: Shell.I18n.rtl
    LayoutMirroring.childrenInherit: true
    onRowsChanged: {
        if (expanded && !rows.some(e => History.same(e, expanded))) expanded = null;
        if (copied && !rows.some(e => History.same(e, copied))) copied = null;
        if (!rows.length) confirming = false;
    }
    Component.onCompleted: if (store.consent) Qt.callLater(() => search.forceInputFocus())

    component Action: PluginIconButton {
        required property string label
        Accessible.name: label
        Accessible.role: Accessible.Button
        Accessible.onPressAction: clicked()
        readonly property bool showingHint: visible && (isHoveredOrHighlighted || activeFocus)
        onShowingHintChanged: {
            if (showingHint) page.hintAction = this;
            else if (page.hintAction === this) page.hintAction = null;
        }
    }

    component Filter: PluginDropdown {
        required property bool source
        readonly property var codes: {
            const result = [];
            for (const row of page.rows) {
                const c = source ? History.sourceCode(row) : row.to.toLowerCase();
                if (!result.includes(c)) result.push(c);
            }
            return [""].concat(result.sort());
        }
        readonly property string code: codes[currentIndex] || ""
        options: codes.map(c => {
            if (!c) return page.t(source ? "set_source" : "set_target");
            const i = Languages.indexOf(c);
            if (c === "auto") return page.t("opt_auto");
            return i < 0 ? c.toUpperCase() : Languages.names[i];
        })
        // Do not reset the active filter when starring or deleting a row.
        property string chosen: ""
        onSelected: chosen = code
        onCodesChanged: {
            currentIndex = Math.max(0, codes.indexOf(chosen));
            if (!currentIndex) chosen = "";
        }
        Layout.fillWidth: true
        Layout.preferredWidth: page.s(150)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: page.s(16)
        spacing: page.s(10)
        RowLayout {
            Layout.fillWidth: true
            Action { icon: "󰌍"; label: page.t("tip_edit"); onClicked: page.main.manual() }
            PluginText {
                Layout.fillWidth: true
                font.pixelSize: page.s(18)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                text: page.t("history")
            }
            PluginText {
                Layout.maximumWidth: page.width * 0.4
                font.pixelSize: page.s(11)
                color: page.plugin.theme.subtext0
                textFormat: Text.PlainText
                text: page.hintAction ? page.hintAction.label : ""
                elide: Text.ElideRight
            }
            Action {
                visible: page.store.usable && page.rows.length > 0
                icon: "󰃢"
                label: page.t("clear")
                onClicked: page.confirming = !page.confirming
            }
            Action { icon: "󰅖"; label: page.t("tip_close"); onClicked: page.main.closeOverlay() }
        }
        RowLayout {
            visible: page.confirming && (page.store.damaged || (page.store.usable && page.rows.length > 0))
            PluginText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: page.t("confirm")
            }
            OverlayButton {
                plugin: page.plugin
                text: page.t("cancel")
                onClicked: page.confirming = false
            }
            OverlayButton {
                plugin: page.plugin
                text: page.t("clear")
                accentColor: page.plugin.theme.red
                textColor: page.plugin.theme.crust
                onClicked: {
                    page.store.clear();
                    page.confirming = false;
                    page.expanded = null;
                    page.copied = null;
                }
            }
        }
        GridLayout {
            Layout.fillWidth: true
            visible: page.store.usable
            columns: page.narrow ? 3 : 4
            columnSpacing: page.s(8)
            rowSpacing: page.s(8)
            PluginInput {
                Layout.columnSpan: page.narrow ? 3 : 1
                id: search
                Layout.fillWidth: true
                placeholderText: page.t("search")
                leadingIcon: "󰍉"
                showClearButton: true
            }
            Filter { id: from; source: true }
            Filter { id: to; source: false }
            Action {
                icon: page.starred ? "󰓎" : "󰓒"
                label: page.t("favorites")
                accentColor: page.starred ? page.plugin.theme.blue : page.plugin.theme.surface0
                textColor: page.starred ? page.plugin.theme.crust : page.plugin.theme.text
                Accessible.checkable: true
                Accessible.checked: page.starred
                onClicked: page.starred = !page.starred
            }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !page.store.usable || !page.matches.length
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(page.s(400), parent.width)
                spacing: page.s(14)
                PluginText {
                    Layout.fillWidth: true
                    text: page.store.failed ? page.t(page.store.errorKey)
                        : !page.store.consent ? page.t("privacy")
                        : !page.matches.length && page.rows.length ? page.t("noMatch") : page.t("noHistory")
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: page.plugin.theme.subtext1
                }
                OverlayButton {
                    visible: page.store.damaged && !page.confirming
                    Layout.alignment: Qt.AlignHCenter
                    plugin: page.plugin
                    text: page.t("clear")
                    onClicked: page.confirming = true
                }
                OverlayButton {
                    visible: !page.store.consent || (page.store.failed && !page.store.damaged)
                    Layout.alignment: Qt.AlignHCenter
                    plugin: page.plugin
                    text: page.store.consent ? page.t("retry") : page.t("saveHistory")
                    accentColor: page.plugin.theme.blue
                    textColor: page.plugin.theme.crust
                    onClicked: page.store.consent ? page.store.configure() : page.plugin.setSetting("saveHistory", true)
                }
            }
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: page.store.usable && count > 0

            model: page.matches
            property string activeFilters: JSON.stringify([search.text, from.code, to.code, page.starred])
            onActiveFiltersChanged: positionViewAtBeginning()
            clip: true
            spacing: page.s(8)
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool full: History.same(page.expanded, modelData)
                readonly property bool flash: page.main.copiedFlash && History.same(page.copied, modelData)
                width: list.width - page.s(10)
                height: body.implicitHeight + page.s(18)
                radius: page.plugin.theme.borderRadius
                color: page.plugin.theme.surface0
                ColumnLayout {
                    id: body
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: page.s(9)
                    spacing: page.s(4)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: page.s(2)
                        PluginText {
                            Layout.leftMargin: page.s(4)
                            text: History.sourceCode(row.modelData).toUpperCase() + " → " + row.modelData.to.toUpperCase()
                            textFormat: Text.PlainText
                            font.weight: Font.DemiBold
                            color: page.plugin.theme.blue
                        }
                        PluginText {
                            Layout.leftMargin: page.s(10)
                            Layout.fillWidth: true
                            font.pixelSize: page.s(11)
                            color: page.plugin.theme.subtext0
                            elide: Text.ElideRight
                            text: row.flash ? page.t("copied") : new Date(row.modelData.time).toLocaleString(
                                Qt.locale(Shell.I18n.qtLocaleName), Locale.ShortFormat)
                        }
                        Action {
                            icon: row.modelData.star ? "󰓎" : "󰓒"
                            label: page.t("favorites")
                            textColor: row.modelData.star ? page.plugin.theme.blue : page.plugin.theme.text
                            Accessible.checkable: true
                            Accessible.checked: row.modelData.star
                            onClicked: page.store.toggleStar(row.modelData)
                        }
                        Action {
                            icon: "󰆏"
                            visible: page.plugin.permissions.has("clipboard")
                            label: page.t("copySource")
                            onClicked: if (page.main.copyText(row.modelData.source)) page.copied = row.modelData
                        }
                        Action {
                            icon: "󰗊"
                            visible: page.plugin.permissions.has("clipboard")
                            label: page.t("tip_copy")
                            onClicked: if (page.main.copyText(page.main.displayText(row.modelData.result))) page.copied = row.modelData
                        }
                        Action {
                            icon: "󰑐"
                            label: page.t("again")
                            onClicked: page.main.retranslate(row.modelData)
                        }
                        Action {
                            icon: "󰆴"
                            label: page.t("delete")
                            onClicked: page.store.remove(row.modelData)
                        }
                    }
                    PluginText {
                        id: source
                        Layout.fillWidth: true
                        Layout.leftMargin: page.s(4)
                        text: row.modelData.source
                        textFormat: Text.PlainText
                        maximumLineCount: row.full ? 2147483647 : 3
                        elide: Text.ElideRight
                        wrapMode: Text.Wrap
                        color: page.plugin.theme.subtext0
                    }
                    PluginText {
                        id: result
                        Layout.fillWidth: true
                        Layout.leftMargin: page.s(4)
                        font.pixelSize: page.s(15)
                        text: page.main.displayText(row.modelData.result)
                        textFormat: Text.PlainText
                        maximumLineCount: row.full ? 2147483647 : 3
                        elide: Text.ElideRight
                        wrapMode: Text.Wrap
                    }
                    Action {
                        Layout.alignment: Qt.AlignHCenter
                        visible: source.truncated || result.truncated || row.full
                        icon: row.full ? "󰅃" : "󰅀"
                        label: page.t(row.full ? "collapse" : "expand")
                        onClicked: page.expanded = row.full ? null : row.modelData
                    }
                }
            }
        }
    }
}
