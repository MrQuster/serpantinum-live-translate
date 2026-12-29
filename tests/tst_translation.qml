import QtQuick
import QtTest
import ".." as Plugin

TestCase {
    name: "Translation"

    Plugin.Main {
        id: main
        plugin: QtObject {
            id: api
            property string path: "/fixture"
            property var ipc
            property bool autoPaste: false
            property bool allowClipboard: true
            property bool allowExec: true
            property bool allowNetwork: true
            property string provider: "google"
            property var requests: []
            property var reads: []
            property var lastCommand: []
            property string source: "auto"
            property var permissions: ({
                has: p => (p !== "clipboard" || allowClipboard) && (p !== "exec" || allowExec)
                       && (p !== "network" || allowNetwork)
            })
            property bool trackWindow: false
            property bool shown: false
            property var windows: ({
                open() { if (api.trackWindow) api.shown = true; },
                close() { api.shown = false; },
                isOpen() { return api.shown; }
            })
            property var log: ({ warn() {}, error() {} })

            function registerIpc(obj) { ipc = obj; }
            function unregisterIpc(obj) { ipc = null; }
            function setting(key, fallback) {
                if (key === "sourceLang") return source;
                if (key === "autoPaste") return autoPaste;
                if (key === "displaySec") return 0;
                if (key === "provider") return provider;
                return fallback;
            }
            function t(key, fallback) { return key; }
            function exec(cmd, cb) { lastCommand = cmd; reads.push(cb); }
            function fetch(url, opts, cb) {
                requests.push({ url: url, reply: cb });
                return true;
            }
        }
    }

    function init() {
        api.source = "auto";
        api.autoPaste = false;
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
        api.ipc.clipboard();
        api.reads.shift()(0, "/tmp/example.txt");
        compareEmpty();
        compare(api.requests.length, 0);
    }

    function test_execPermissionMissing() {
        api.allowExec = false;
        api.ipc.clipboard();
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
        api.ipc.clipboard();
        api.reads.shift()(-1, "");
        compare(main.status, "error");
        compare(main.errorText, "wl_paste_missing");
        verify(main.editing);
        compare(api.reads.length, 0);
        compare(api.requests.length, 0);

    }

    function test_manualUnlessEnabled() {
        api.ipc.toggle();
        api.ipc.translate("");
        compareEmpty();
        compare(api.reads.length, 0);
        api.autoPaste = true;
        api.ipc.toggle();
        api.reads.shift()(0, "copied text");
        compare(main.sourceText, "copied text");
        verify(main.editing);
        compare(api.requests.length, 0);
        api.ipc.open();
        compareEmpty();
    }

    function test_cancelOcrSilently() {
        api.source = "de";
        api.ipc.ocr();
        compare(api.lastCommand.slice(-2), ["auto", "de"]);
        api.reads.shift()(0, JSON.stringify({error: "cancel"}));
        verify(!main.capturing && !main.editing);
        compare(main.errorText, "");
        compare(api.requests.length, 0);
    }

    function test_islandAndOcr() {
        const ticket = api.ipc.islandTranslate("abc");
        verify(ticket > 0);
        compare(api.ipc.islandTranslate("overlap"), 0);
        succeed(nextRequest(), "xyz");
        compare(main.translatedText,"xyz");
        api.ipc.ocr();
        api.reads.shift()(0, JSON.stringify({text:"Screen text"}));
        verify(main.editing);
        compare(main.sourceText, "Screen text");
        compare(api.requests.length, 0);
        api.ipc.ocr();
        api.ipc.open();
        api.reads.shift()(0, JSON.stringify({text:"stale"}));
        compareEmpty();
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

    function test_animatedCloseAndQuickReopen() {
        api.trackWindow = true;
        try {
            api.ipc.open();
            verify(main.isOpen);
            api.ipc.close();
            verify(main.closing && main.editing);
            api.ipc.toggle();
            wait(230);
            verify(main.isOpen && !main.closing && main.editing);
            api.ipc.close();
            tryVerify(() => !main.isOpen);
            verify(!main.editing && !main.closing);
        } finally {
            api.trackWindow = api.shown = false;
        }
    }

    function test_autopasteLinkIsOnlyADraft() {
        api.autoPaste = true;
        api.ipc.toggle();
        api.reads.shift()(0, "https://example.org");
        compare(main.sourceText, "https://example.org");
        compare(api.requests.length, 0);
        api.ipc.close();
        compare(main.sourceText, "");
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

    function test_wrappedLines_data() {
        return [
            {
                tag: "wrapped PDF sentence",
                text: "The old bridge was closed for repairs because the\nwood had begun to rot in the winter rain."
            },
            { tag: "200 short lines", text: "line\n".repeat(199) + "line" }
        ];
    }

    function test_wrappedLines(data) {
        const expected = data.text.replace(/\n/g, " ");
        main.translateText(data.text);
        const request = nextRequest();
        compare(request.input, expected);
        succeed(request, "Translated");
        compare(main.status, "ok");
        compare(api.requests.length, 0);
    }

    function test_wrapsBetweenParagraphs() {
        const original = "First  \r\n  line.\r\n\r\nSecond\nline.\n\n\nThird.";
        const expected = "First line.\n\nSecond line.\n\n\nThird.";
        const translated = "Première ligne.\n\nDeuxième ligne.\n\n\nTroisième.";
        main.translateText(original, "en", "fr");
        const request = nextRequest();
        compare(request.input, expected);
        succeed(request, translated);
        compare(main.translatedText, translated);
        compare(main.status, "ok");

        main.translateText(original, "en", "fr");
        verify(main.cacheHit);
        compare(main.translatedText, translated);
        compare(api.requests.length, 0);
        main.translateText(original.replace("\r\n\r\n", "\r\n"), "en", "fr");
        verify(!main.cacheHit);
        compare(nextRequest().input, expected.replace("\n\n", " "));
    }

    function test_blankLinesAndUnicodeBreaks() {
        main.translateText(" \tFirst\u2028 line.\u2029Next.\r\n \t \r\n  Final\rline.\n ");
        const request = nextRequest();
        compare(request.input, "First line.\n\nNext.\n\n  Final line.");
        succeed(request, request.input);
        compare(main.status, "ok");
        compare(api.requests.length, 0);
    }

    function test_packsParagraphsWithinProviderLimit_data() {
        // With the two line feeds, the first pair fills the exact request budget.
        return [
            { tag: "Google 6000 encoded characters", length: 333, fallback: false },
            { tag: "MyMemory 500 UTF-8 bytes", length: 83, fallback: true }
        ];
    }

    function test_packsParagraphsWithinProviderLimit(data) {
        const pair = "日".repeat(data.length) + "\n\n" + "月".repeat(data.length);
        const original = pair + "\n\n終";
        main.translateText(original, "ja", "en");
        if (data.fallback) {
            const google = nextRequest();
            compare(google.input, original);
            google.reply(429, "", null);
        }
        const first = nextRequest();
        compare(first.myMemory, data.fallback);
        compare(first.input, pair);
        succeed(first, "Sun\n\nMoon");
        const last = nextRequest();
        compare(last.myMemory, data.fallback);
        compare(last.input, "終");
        succeed(last, "End");
        compare(main.status, "ok");
        compare(main.translatedText, "Sun\n\nMoon\n\nEnd");
        compare(main.completedLength, main.sourceText.length);
        compare(api.requests.length, 0);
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
        compare(fallback.input, tail + "\n\n  End.");
        succeed(fallback, "suite\n\n  Fin.");
        compare(main.translatedText, "Une phrase.  suite\n\n  Fin.");
        compare(main.completedLength, main.sourceText.length);
        compare(main.status, "ok");
        compare(api.requests.length, 0);
    }

    function test_permissionRevokedDuringTranslation() {
        main.translateText("a".repeat(2000) + "\n\n" + "b".repeat(2000) + "\n\nThird");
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

    function test_retryResumesAtFailedBatch() {
        // A few words of the next paragraph fit, but it should be kept whole.
        const firstBatch = "a".repeat(970) + "\n\n" + "b".repeat(980);
        const secondBatch = "More text. ".repeat(12).trim() + "\n\nEnd.";
        api.ipc.clipboard();
        api.reads.shift()(0, firstBatch + "\n\n" + secondBatch);
        const first = nextRequest();
        compare(first.input, firstBatch);
        succeed(first, "Un\n\nDeux");
        for (let i = 0; i < 2; i++) {
            const request = nextRequest();
            compare(request.input, secondBatch);
            request.reply(0, "", null);
        }
        compare(main.status, "error");
        compare(main.translatedText, "Un\n\nDeux");
        compare(main.completedLength, firstBatch.length);
        verify(main.canRetry);
        main.retryTranslation();
        verify(!main.canRetry);
        const retry = nextRequest();
        compare(retry.input, secondBatch);
        succeed(retry, "Suite.\n\nFin.");
        tryCompare(main, "status", "ok");
        compare(main.translatedText, "Un\n\nDeux\n\nSuite.\n\nFin.");
        verify(!main.canRetry);
        compare(api.requests.length, 0);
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

    function screenJob() {
        compare(api.ipc.screen(), "ok");
        compare(api.ipc.screen(), "busy");
        verify(api.lastCommand.includes("--screen"));
        api.reads.shift()(0, JSON.stringify({boxes:[{text:"First"}, {text:"Second"}]}));
        compare(main.page, "screen");
    }

    function test_screenResumeAndCache() {
        screenJob();
        const first = nextRequest();
        compare(first.input, "First");
        succeed(first, "Un");
        compare(main.screenResults, ["Un"]);
        nextRequest().reply(500, "", null);
        const fallback = nextRequest();
        verify(fallback.myMemory);
        compare(fallback.input, "Second");
        fallback.reply(500, "", null);
        verify(main.canRetry);
        main.retryTranslation();
        const resumed = nextRequest();
        compare(resumed.input, "Second");
        succeed(resumed, "Deux");
        compare(main.screenResults, ["Un", "Deux"]);
        compare(main.completedLength, main.sourceText.length);
        compare(main.historyStore.entries.length, 0);
        screenJob();
        compare(main.translatedText, "Un\n\nDeux");
        verify(main.cacheHit);
        compare(api.requests.length, 0);
    }

    function test_screenCancellation() {
        screenJob();
        api.ipc.close();
        succeed(nextRequest(), "Late");
        compare(main.screenResults.length, 0);
        compare(api.requests.length, 0);
        compare(main.screenData, null);
        api.ipc.screen();
        api.reads.shift()(0, JSON.stringify({error:"cancel"}));
        compare(main.errorText, "");
        verify(!main.capturing);
    }

    function test_screenRequiresPermissionBeforeCapture() {
        api.allowNetwork = false;
        api.ipc.screen();
        compare(main.errorText, "perm_missing");
        compare(api.reads.length, 0);
        api.allowNetwork = true;
        api.allowExec = false;
        api.ipc.screen();
        compare(main.errorText, "ocr_permission");
        compare(api.reads.length, 0);
    }

    function test_historyRefreshBypassesCache() {
        const entry = {source:"Hello", from:"en", to:"fr"};
        main.translateText(entry.source, "en", "fr");
        succeed(nextRequest(), "Salut");
        api.ipc.history();
        compare(main.page, "history");
        main.retranslate(entry);
        const request = nextRequest();
        verify(request.url.includes("sl=en&tl=fr"));
        succeed(request, "Bonjour");
        compare(main.translatedText, "Bonjour");
        verify(!main.cacheHit);
        compare(api.reads.length, 0);
    }
}
