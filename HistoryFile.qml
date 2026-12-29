import QtQuick
import Quickshell.Io
import "History.js" as History

FileView {
    preload: false
    blockLoading: true
    blockWrites: true
    atomicWrites: true
    printErrors: false
    property bool missing: false
    property bool failed: false

    onLoadFailed: error => {
        missing = error === FileViewError.FileNotFound;
        failed = !missing;
    }
    onSaveFailed: failed = true

    function read(filename) {
        path = filename;
        const raw = text();
        if (failed || missing) return [];
        return History.parse(raw);
    }

    function write(rows) {
        failed = false;
        setText(JSON.stringify(rows));
        return !failed;
    }
}
