import QtQuick
import QtTest
import ".." as Plugin

TestCase {
    name: "Translation"

    Plugin.Main {
        id: main
        plugin: QtObject {
            id: api
            property var ipc
            property bool allowClipboard: true
            property bool allowExec: true
            property var requests: []
            property var reads: []
            property var permissions: ({
                has: p => (p !== "clipboard" || allowClipboard) && (p !== "exec" || allowExec)
            })
            property var windows: ({ open() {}, close() {}, isOpen() { return false; } })
            property var log: ({ warn() {}, error() {} })

            function registerIpc(obj) { ipc = obj; }
            function unregisterIpc(obj) { ipc = null; }
            function setting(key, fallback) { return key === "displaySec" ? 0 : fallback; }
            function t(key, fallback) { return key; }
            function exec(cmd, cb) { reads.push(cb); }
            function fetch(url, opts, cb) {
                requests.push({ url: url, reply: cb });
                return true;
            }
        }
    }

    function init() {
        api.allowClipboard = true;
        api.allowExec = true;
        api.reads = [];
        api.requests = [];
        main._cache = {};
        main._cacheOrder = [];
        api.ipc.open();
    }

    function compareEmpty() {
        compare(main.status, "idle");
        verify(main.editing);
        compare(main.sourceText, "");
        compare(main.translatedText, "");
        compare(main.detectedLang, "");
        compare(main.errorText, "");
        verify(!main.cacheHit && !main.truncated && !main.copiedFlash);
    }

    function test_emptyClipboardAfterSuccess() {
        const text = "a".repeat(2001);
        main.translateText(text);
        api.requests[0].reply(200, "", [[["translated"]], null, "en"]);
        main.translateText(text);
        verify(main.cacheHit && main.truncated);
        main.copiedFlash = true;
        api.ipc.clipboard();
        api.reads.shift()(0, "   ");
        compareEmpty();
    }

    function test_emptySelectionAfterPermissionRestored() {
        api.allowClipboard = false;
        api.ipc.clipboard();
        compare(api.reads.length, 0);
        compare(main.errorText, "perm_clipboard_missing");
        api.allowClipboard = true;
        api.ipc.toggle();
        api.reads.shift()(1, "");
        api.reads.shift()(0, "/tmp/example.txt");
        compareEmpty();
        compare(api.requests.length, 0);
    }

    function test_execPermissionMissing() {
        api.allowExec = false;
        api.ipc.toggle();
        compare(main.status, "error");
        compare(main.errorText, "perm_exec_missing");
        verify(main.editing);
        compare(api.reads.length, 0);
        compare(api.requests.length, 0);

        api.allowExec = true;
        api.ipc.clipboard();
        api.reads.shift()(1, "");
        compareEmpty();
    }

    function test_wlPasteMissing() {
        api.ipc.toggle();
        api.reads.shift()(-1, "");
        compare(main.status, "error");
        compare(main.errorText, "wl_paste_missing");
        verify(main.editing);
        compare(api.reads.length, 0);
        compare(api.requests.length, 0);

        // A failed primary selection can still be followed by a normal clipboard read.
        api.ipc.toggle();
        api.reads.shift()(1, "");
        api.reads.shift()(0, "copied text");
        compare(main.sourceText, "copied text");
        compare(main.errorText, "");
        compare(api.requests.length, 1);
    }

    function test_staleReplies() {
        main.translateText("first");
        api.ipc.clipboard();
        api.reads.shift()(1, "");
        api.requests[0].reply(200, "", [[["late"]], null, "fr"]);
        compareEmpty();

        api.ipc.clipboard();
        api.ipc.open();
        api.reads.shift()(0, "late clipboard");
        compareEmpty();
        compare(api.requests.length, 1);
    }

    function test_closeCancelsPendingRequests() {
        main.translateText("in progress");
        api.ipc.close();
        api.requests[0].reply(429, "", null);
        compare(api.requests.length, 1);
        compare(main.status, "idle");
        verify(!main.editing);

        api.ipc.clipboard();
        api.ipc.close();
        api.reads.shift()(0, "late clipboard");
        compare(api.requests.length, 1);
        verify(!main.editing);
    }

    function test_encodedLimits() {
        compare(main.limitInput("a".repeat(2100), "google").length, 2000);
        compare(main.limitInput("界".repeat(2000), "google"), "界".repeat(666));
        compare(main.limitInput("🚀".repeat(501), "google"), "🚀".repeat(500));
        compare(main.limitInput("🚀".repeat(126), "mymemory"), "🚀".repeat(125));
        compare(main.limitInput("я".repeat(249) + "!?x", "mymemory"), "я".repeat(249) + "!?");
        compare(main.limitInput("a\ud800", "google"), "a\ufffd");
    }

    function test_fallbackAndCache() {
        const text = "日".repeat(2000);
        main.translateText(text);
        verify(api.requests[0].url.length < 8192);
        api.requests[0].reply(400, "", null);
        const q = decodeURIComponent(api.requests[1].url.split("?q=")[1].split("&")[0]);
        compare(q, "日".repeat(166));
        api.requests[1].reply(200, "", { responseStatus: 200, responseData: { translatedText: "day" } });
        compare(main.sourceText, q);
        verify(main.truncated && !main.cacheHit);
        main.translateText(text);
        compare(api.requests.length, 2);
        compare(main.sourceText, q);
        compare(main.translatedText, "day");
        verify(main.truncated && main.cacheHit);
    }
}
