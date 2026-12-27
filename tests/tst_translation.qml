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
            property bool allowNetwork: true
            property string provider: "google"
            property var requests: []
            property var reads: []
            property var permissions: ({
                has: p => (p !== "clipboard" || allowClipboard) && (p !== "exec" || allowExec)
                       && (p !== "network" || allowNetwork)
            })
            property var windows: ({ open() {}, close() {}, isOpen() { return false; } })
            property var log: ({ warn() {}, error() {} })

            function registerIpc(obj) { ipc = obj; }
            function unregisterIpc(obj) { ipc = null; }
            function setting(key, fallback) {
                if (key === "displaySec") return 0;
                if (key === "provider") return provider;
                return fallback;
            }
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
        api.allowNetwork = true;
        api.provider = "google";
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
        verify(!main.clipboardEmpty);
        const text = "source";
        main.translateText(text);
        api.requests[0].reply(200, "", [[["translated"]], null, "en"]);
        main.translateText(text);
        verify(main.cacheHit);
        main.copiedFlash = true;
        api.ipc.clipboard();
        api.reads.shift()(0, "   ");
        compareEmpty();
        verify(main.clipboardEmpty);
        api.ipc.open();
        verify(!main.clipboardEmpty);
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

    function nextRequest() {
        tryVerify(() => api.requests.length > 0, 1000);
        compare(api.requests.length, 1, "Only one chunk should be in flight");
        const request = api.requests.shift();
        const encoded = /[?&]q=([^&]+)/.exec(request.url)[1];
        request.input = decodeURIComponent(encoded);
        request.myMemory = request.url.indexOf("langpair=") >= 0;
        if (request.myMemory) {
            verify(encoded.replace(/%[0-9A-F]{2}/gi, ".").length <= 500);
        } else {
            verify(encoded.length <= 6000);
            verify(request.input.replace(/[\uD800-\uDBFF][\uDC00-\uDFFF]/g, ".").length <= 2000);
        }
        return request;
    }

    function succeed(request, text) {
        const data = request.myMemory
            ? { responseStatus: 200, responseData: { translatedText: text } }
            : [[[text]], null, "en"];
        request.reply(200, "", data);
    }

    function test_longInput_data() {
        return [
            { tag: "character limit", text: "a".repeat(2000) + "z" },
            { tag: "encoded limit", text: "界".repeat(666) + "🚀終" },
            { tag: "UTF-8 fallback", text: "я".repeat(249) + "🚀!", fallback: true }
        ];
    }

    function test_longInput(data) {
        main.translateText(data.text, "en", "fr");
        if (data.fallback) nextRequest().reply(429, "", null);
        let sent = "";
        while (sent.length < data.text.length) {
            const request = nextRequest();
            if (data.fallback && !sent) verify(request.myMemory);
            sent += request.input;
            succeed(request, request.input);
        }
        compare(sent, data.text);
        tryCompare(main, "status", "ok");
        compare(main.sourceText, data.text);
        compare(main.translatedText, data.text);
        verify(!main.truncated && !main.cacheHit);

        main.translateText(data.text, "en", "fr");
        verify(main.cacheHit);
        compare(main.translatedText, data.text);
        compare(api.requests.length, 0);
        main.translateText(data.text + "x", "en", "fr");
        verify(!main.cacheHit);
    }

    function test_invalidSurrogate() {
        main.translateText("a\ud800", "en", "fr");
        compare(nextRequest().input, "a\ufffd");
    }

    function test_switchProviderMidParagraph() {
        api.provider = "mymemory";
        const head = "One sentence.";
        const tail = "b".repeat(850);
        main.translateText(head + "  " + tail + "\r\n\r\n  End.", "en", "fr");
        const first = nextRequest();
        verify(first.myMemory);
        compare(first.input, head);
        succeed(first, "Une phrase.");
        const second = nextRequest();
        verify(second.myMemory);
        compare(second.input, tail.slice(0, 500));
        second.reply(429, "", null);
        const fallback = nextRequest();
        verify(!fallback.myMemory);
        compare(fallback.input, tail);
        succeed(fallback, "suite");
        const last = nextRequest();
        verify(!last.myMemory);
        compare(last.input, "End.");
        succeed(last, "Fin.");
        compare(main.translatedText, "Une phrase.  suite\n\n  Fin.");
        compare(main.completedLength, main.sourceText.length);
        compare(main.status, "ok");
    }

    function test_permissionRevokedDuringTranslation() {
        main.translateText("First\nSecond\nThird");
        succeed(nextRequest(), "Un");
        const second = nextRequest();
        api.allowNetwork = false;
        succeed(second, "Deux");
        compare(main.translatedText, "Un");
        compare(main.status, "error");
        compare(main.errorText, "perm_missing");
        verify(!main.canRetry);
        compare(api.requests.length, 0);
    }

    function test_retryResumesAtFailedParagraph() {
        api.ipc.clipboard();
        api.reads.shift()(0, "One\n\nTwo");
        const first = nextRequest();
        compare(first.input, "One");
        succeed(first, "Un");
        for (let i = 0; i < 2; i++) {
            const request = nextRequest();
            compare(request.input, "Two");
            request.reply(0, "", null);
        }
        compare(main.status, "error");
        verify(main.canRetry);
        main.retryTranslation();
        verify(!main.canRetry);
        const retry = nextRequest();
        compare(retry.input, "Two");
        succeed(retry, "Deux");
        tryCompare(main, "status", "ok");
        compare(main.translatedText, "Un\n\nDeux");
        verify(!main.canRetry);
        compare(api.reads.length, 0);
    }

    function test_retryAfterPartialFallback() {
        const first = "я".repeat(250);
        const rest = "界".repeat(300);
        main.translateText(first + rest, "ru", "fr");
        nextRequest().reply(429, "", null);
        const shortPart = nextRequest();
        verify(shortPart.myMemory);
        compare(shortPart.input, first);
        succeed(shortPart, "Début");
        nextRequest().reply(0, "", null);
        nextRequest().reply(0, "", null);
        compare(main.translatedText, "Début");
        compare(main.completedLength, first.length);
        verify(main.canRetry);
        main.retryTranslation();
        main.retryTranslation();
        const resumed = nextRequest();
        compare(resumed.input, rest);
        succeed(resumed, "…fin");
        compare(main.translatedText, "Début…fin");
        verify(!main.canRetry);
        compare(api.requests.length, 0);
    }

    function test_pairChangeWhileEditing() {
        main.translateText("One\nTwo", "en", "fr");
        const pending = nextRequest();
        main.setEditing(true);
        main.setLanguages("auto", "zh-CN");
        succeed(pending, "Un");
        compareEmpty();
        compare(api.requests.length, 0);
        main.submitText("New text");
        const current = nextRequest();
        compare(current.input, "New text");
        verify(current.url.includes("sl=auto&tl=zh-cn"));
    }

    function test_missingPermissionIsNotRetryable() {
        api.allowNetwork = false;
        main.translateText("Hello");
        compare(main.status, "error");
        compare(main.canRetry, false);
        compare(api.requests.length, 0);
    }

    function test_overlayLanguages() {
        main.setLanguages("en", "de");
        verify(main.editing);
        compare(api.requests.length, 0);
        main.submitText("Hello");
        const previous = nextRequest();
        verify(previous.url.includes("sl=en&tl=de"));
        main.setLanguages("en", "fr");
        const current = nextRequest();
        compare(current.input, "Hello");
        verify(current.url.includes("sl=en&tl=fr"));
        succeed(current, "Bonjour");
        succeed(previous, "Hallo");
        compare(main.translatedText, "Bonjour");
        compare(main.targetLang, "fr");
        api.ipc.open();
        compare(main.activeSourceLang, "auto");
        compare(main.targetLang.toLowerCase(), main.defaultTargetLang().toLowerCase());
    }
}
