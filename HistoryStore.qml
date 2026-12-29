import QtQuick
import "History.js" as History

Item {
    id: store
    required property var plugin
    readonly property bool consent: !!plugin && plugin.setting("saveHistory", false) === true
    readonly property int days: Math.min(365, Math.max(1, Number(plugin ? plugin.setting("historyDays", 30) : 30) || 30))
    property var entries: []
    property bool ready: false
    property bool wasEnabled: false
    readonly property bool canPrepare: !!plugin && plugin.permissions.has("exec")
    readonly property string directory: plugin ? plugin.dataDir + "/private" : ""
    readonly property string filename: directory + "/history.json"
    property string errorKey: ""
    readonly property bool failed: errorKey !== ""
    readonly property bool damaged: errorKey === "historyDamaged"
    property int generation: 0
    property bool started: false
    readonly property bool usable: consent && ready && !failed

    Loader { id: file }

    function configure() {
        if (!started || !plugin) return;
        const token = ++generation;
        ready = false;
        entries = [];
        if (!consent) {
            // A first launch with storage disabled never opens the file.
            // Revoking consent must also work while mkdir is still pending.
            if (wasEnabled) {
                file.source = "HistoryFile.qml";
                if (file.item) {
                    file.item.path = filename;
                    errorKey = file.item.write([]) ? "" : "historyError";
                } else errorKey = "historyError";
            }
            wasEnabled = false;
            file.source = "";
            return;
        }
        // A retry must read the current file, not the previous FileView cache.
        file.source = "";
        errorKey = "";
        wasEnabled = true;
        if (!canPrepare || plugin.exec(["mkdir", "-p", "-m", "700", "--", directory], code => {
            if (token !== generation || !consent) return;
            if (code !== 0) { errorKey = "historyError"; return; }
            file.source = "HistoryFile.qml";
            if (!file.item) { errorKey = "historyError"; return; }
            const rows = file.item.read(filename);
            if (file.item.failed) { errorKey = "historyError"; return; }
            if (rows === null) { errorKey = "historyDamaged"; return; }
            entries = rows;
            ready = true;
            expire();
        }) === false) errorKey = "historyError";
    }

    function save(next) {
        if (!usable) return;
        if (!file.item.write(next)) { errorKey = "historyError"; return; }
        entries = next;
    }

    function expire() {
        if (!usable) return;
        const next = History.prune(entries, days, Date.now());
        if (next.length !== entries.length) save(next);
    }

    function record(parts, from, to) {
        if (!usable) return;
        save(History.add(entries, parts, from, to, days, Date.now()));
    }

    function toggleStar(entry) {
        save(entries.map(e => History.same(e, entry) ? Object.assign({}, e, { star: !e.star }) : e));
    }

    function remove(entry) { save(entries.filter(e => !History.same(e, entry))); }
    // Called only by the confirmation button. A damaged file cannot go
    // through save(), since all ordinary writes stay locked until recovery.
    function clear() {
        if (!damaged) { save([]); return; }
        if (!consent || !file.item) return;
        if (!file.item.write([])) { errorKey = "historyError"; return; }
        configure();
    }

    onConsentChanged: configure()
    onCanPrepareChanged: if (canPrepare && errorKey === "historyError" && consent) configure()
    onDaysChanged: expire()
    Component.onCompleted: {
        started = true;
        configure();
    }
    Timer {
        running: store.usable && store.entries.length > 0
        interval: 60000
        repeat: true
        onTriggered: store.expire()
    }
}
