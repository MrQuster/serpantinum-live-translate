import QtQuick
import Quickshell.Io

FileView {
    preload: false
    blockLoading: true
    blockWrites: true
    atomicWrites: true
    printErrors: false
    property bool failed: false
    onLoadFailed: error => failed = error !== FileViewError.FileNotFound
    onSaveFailed: failed = true

    function read(filename) {
        path = filename;
        const raw = text();
        if (failed || !raw) return [];
        try {
            const rows = JSON.parse(raw);
            if (Array.isArray(rows)) return rows;
        } catch (_) {}
        failed = true;
        return [];
    }

    function write(rows) {
        failed = false;
        setText(JSON.stringify(rows));
        return !failed;
    }
}
