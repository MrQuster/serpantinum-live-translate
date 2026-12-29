import QtQuick
import Quickshell

// Launched only from a disposable directory by test_history_store.py.
ShellRoot {
    id: probe
    HistoryStore {
        id: store
        plugin: QtObject {
            readonly property string dataDir: Quickshell.env("HISTORY_TEST_ROOT")
            property bool enabled: !!dataDir
            readonly property var permissions: ({ has: permission => permission === "exec" })
            function setting(key, fallback) { return key === "saveHistory" ? enabled : fallback; }
            // The test runner prepares the private directory.
            function exec(args, callback) { callback(0); return true; }
        }
    }
    Component.onCompleted: Qt.callLater(run)

    function run() {
        const action = Quickshell.env("HISTORY_TEST_ACTION");
        if (action === "clear") store.clear();
        if (action === "disable") store.plugin.enabled = false;
        if (action === "record" || action === "disable") {
            store.record([{source: "Hello", result: "Привет", detected: "en"}], "auto", "ru");
            if (store.entries.length) store.toggleStar(store.entries[0]);
        }
        console.log("HISTORY_TEST_RESULT", JSON.stringify({
            error: store.errorKey, usable: store.usable, entries: store.entries
        }));
        Qt.quit();
    }
}
