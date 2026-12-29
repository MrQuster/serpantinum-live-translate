import QtQuick
import qs.sdk
import "Translation.js" as Translation
import "Languages.js" as Languages

PluginMain {
    id: root

    readonly property int maxCache: 32
    readonly property var cyrMap: ({
        "А": "A", "Б": "B", "В": "V", "Г": "G", "Ґ": "G", "Д": "D", "Е": "E", "Ё": "Yo", "Є": "Ye",
        "Ж": "Zh", "З": "Z", "И": "I", "І": "I", "Ї": "Yi", "Й": "Y", "К": "K", "Л": "L", "М": "M",
        "Н": "N", "О": "O", "П": "P", "Р": "R", "С": "S", "Т": "T", "У": "U", "Ф": "F", "Х": "Kh",
        "Ц": "Ts", "Ч": "Ch", "Ш": "Sh", "Щ": "Shch", "Ъ": "", "Ы": "Y", "Ь": "", "Э": "E", "Ю": "Yu", "Я": "Ya",
        "а": "a", "б": "b", "в": "v", "г": "g", "ґ": "g", "д": "d", "е": "e", "ё": "yo", "є": "ye",
        "ж": "zh", "з": "z", "и": "i", "і": "i", "ї": "yi", "й": "y", "к": "k", "л": "l", "м": "m",
        "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh",
        "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch", "ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya"
    })

    property string sourceText: ""
    property string translatedText: ""
    property string detectedLang: ""
    property string activeSourceLang: "auto"
    property string targetLang: defaultTargetLang()
    property string status: "idle" // idle | loading | ok | error
    property string errorText: ""
    property bool cacheHit: false
    readonly property bool truncated: false // Kept for IPC clients of version 1.0.
    property int completedLength: 0
    property var _job: null
    readonly property bool canRetry: status === "error" && _job !== null
    property bool choosingLanguages: false
    property bool clipboardEmpty: false
    property bool capturing: false
    property bool closing: false
    property string page: "editor"
    property var screenData: null
    property var screenResults: []
    readonly property alias historyStore: history
    readonly property bool reducedMotion: settingBool("reducedMotion", false)
    property int _historyToken: -1

    HistoryStore { id: history; plugin: root.plugin }

    function openHistory() {
        resetTranslation();
        history.expire();
        page = "history";
        openOverlay(false);
    }

    function retranslate(entry) {
        translateText(entry.source, entry.from, entry.to, false, null, true);
    }

    function remember(job) {
        if (!history.consent || _historyToken !== history.generation) return;
        if (screenData) {
            history.record(screenData.boxes.map((b, i) => ({
                source: b.text, result: screenResults[i], detected: job.languages[i]
            })), activeSourceLang, targetLang);
        } else {
            history.record([{source: sourceText, result: translatedText, detected: detectedLang}],
                           activeSourceLang, targetLang);
        }
    }

    function numberSetting(key, fallback, min, max) {
        const value = Number(plugin ? plugin.setting(key, fallback) : fallback);
        return Number.isFinite(value) ? Math.max(min, Math.min(max, value)) : fallback;
    }

    Timer {
        id: closeTimer
        interval: 165
        onTriggered: if (root.plugin && root.closing) root.plugin.windows.close("overlay")
    }
    property int islandTicket: 0
    signal loadEditor(string content)
    function manual() {
        resetTranslation();
        openOverlay(true);
        loadEditor("");
    }
    function launch() {
        if (settingBool("autoPaste", false)) translateFromClipboard(true);
        else manual();
    }
    function ocrError(key) {
        resetTranslation();
        status = "error";
        errorText = plugin.t("ocr_" + key);
        openOverlay(true);
    }
    function capture(screenMode, useCurrentPair) {
        if (capturing || !plugin) return false;
        if (!plugin.permissions.has("exec")) { ocrError("permission"); return false; }
        if (screenMode && !plugin.permissions.has("network")) {
            resetTranslation();
            checkNetwork();
            openOverlay(true);
            return false;
        }
        captureDelay.screenMode = !!screenMode;
        captureDelay.fromLang = useCurrentPair ? activeSourceLang : settingStr("sourceLang", "auto");
        captureDelay.toLang = useCurrentPair ? targetLang : settingStr("targetLang", defaultTargetLang());
        closeOverlay();
        capturing = true;
        if (!closing) return startCapture(_seq);
        captureDelay.serial = _seq;
        captureDelay.restart();
        return true;
    }
    Timer {
        id: captureDelay
        property int serial: 0
        property bool screenMode: false
        property string fromLang
        property string toLang
        interval: closeTimer.interval + 40
        onTriggered: root.startCapture(serial)
    }
    function startCapture(serial) {
        if (serial !== _seq || !plugin || !plugin.permissions.has("exec")) {
            capturing = false;
            return false;
        }
        const args = ["python3", "-I", "-B", plugin.path + "/ocr.py"];
        if (captureDelay.screenMode) args.push("--screen");
        args.push(settingStr("ocrLang", "auto"), captureDelay.fromLang);
        const started = plugin.exec(args, (code, output) => {
            capturing = false;
            if (serial !== _seq || !plugin || !plugin.permissions.has("exec")) return;
            let payload;
            try { payload = JSON.parse(output); } catch (_) {}
            if (code !== 0 || !payload) { ocrError(code === -1 ? "python" : "recognize"); return; }
            if (payload.error === "cancel") return;
            if (captureDelay.screenMode) {
                if (!payload.boxes || !payload.boxes.length) { ocrError(payload.error || "empty"); return; }
                translateText(payload.boxes.map(b => b.text).join("\n\n"),
                              captureDelay.fromLang, captureDelay.toLang, false, payload);
                return;
            }
            if (!payload.text) { ocrError(payload.error || "empty"); return; }
            resetTranslation();
            activeSourceLang = captureDelay.fromLang;
            targetLang = captureDelay.toLang;
            sourceText = payload.text;
            openOverlay(true);
            loadEditor(sourceText);
        });
        if (started === false) { capturing = false; ocrError("permission"); return false; }
        return true;
    }
    property bool editing: false
    property bool hovered: false
    property bool copiedFlash: false
    property int _seq: 0
    property var _cache: ({})
    property var _cacheOrder: []

    readonly property bool isOpen: plugin !== null && plugin.windows.isOpen("overlay")
    readonly property string badgeText: {
        const sl = detectedLang && detectedLang !== "auto" ? detectedLang : activeSourceLang;
        return sl.toUpperCase() + " → " + targetLang.toUpperCase();
    }

    onIsOpenChanged: {
        if (isOpen) return;
        if (closing) finishClose();
        else if (status === "loading" || page !== "editor") resetTranslation();
        closing = false;
    }

    function defaultTargetLang() {
        const raw = Qt.locale().name || "";
        const prefix = raw.slice(0, 2).toLowerCase();
        if (prefix === "zh") return /TW|HK|MO/.test(raw) ? "zh-TW" : "zh-CN";
        if (prefix === "ua") return "uk";
        return Languages.indexOf(prefix) >= 0 ? prefix : "en";
    }

    function settingStr(key, fallback) {
        if (!plugin) return fallback;
        const v = plugin.setting(key, fallback);
        const s = v === undefined || v === null ? "" : String(v).trim();
        return s !== "" ? s : fallback;
    }

    function settingBool(key, fallback) {
        return plugin ? plugin.setting(key, fallback) === true : fallback;
    }

    function displayText(raw) {
        const text = String(raw || "");
        if (!settingBool("translit", false)) return text;
        let out = "";
        for (let i = 0; i < text.length; i++) {
            const ch = text.charAt(i);
            out += Object.prototype.hasOwnProperty.call(cyrMap, ch) ? cyrMap[ch] : ch;
        }
        return out;
    }

    function isSkippable(text) {
        return !text || ((text.indexOf("http://") === 0 || text.indexOf("https://") === 0 || text.indexOf("file://") === 0 || text.indexOf("/") === 0) && !/\s/.test(text));
    }

    function cacheGet(key) {
        if (!Object.prototype.hasOwnProperty.call(_cache, key)) return null;
        _cacheOrder = _cacheOrder.filter(k => k !== key).concat([key]);
        return _cache[key];
    }

    function cachePut(key, value) {
        const next = Object.assign({}, _cache);
        next[key] = value;
        const order = _cacheOrder.filter(k => k !== key);
        order.push(key);
        while (order.length > maxCache) {
            delete next[order.shift()];
        }
        _cache = next;
        _cacheOrder = order;
    }

    function scheduleHide() {
        hideTimer.stop();
        if (closing || page === "history" || islandTicket || hovered || editing || choosingLanguages || status === "loading" || canRetry) return;
        const sec = page === "screen" ? numberSetting("screenSec", 0, 0, 120)
                                     : Number(plugin ? plugin.setting("displaySec", 10) : 10);
        if (!isFinite(sec) || sec <= 0) return;
        hideTimer.interval = Math.max(page === "screen" ? 1000 : 2000, Math.round(sec * 1000));
        hideTimer.restart();
    }

    function openOverlay(focusInput) {
        if (!plugin) return;
        closeTimer.stop();
        closing = false;
        editing = focusInput === true;
        if (editing) hideTimer.stop();
        plugin.windows.open("overlay");
        if (!editing && status !== "loading") scheduleHide();
    }

    function closeOverlay() {
        if (captureDelay.running) { captureDelay.stop(); capturing = false; }
        if (closing) {
            ++_seq;
            return;
        }
        // Invalidate pending reads and translations immediately. Keep the
        // visible layout intact until the exit animation has completed.
        ++_seq;
        hideTimer.stop();
        hovered = false;
        if (isOpen) {
            closing = true;
            closeTimer.restart();
        } else {
            finishClose();
            if (plugin) plugin.windows.close("overlay");
        }
    }

    function finishClose() {
        choosingLanguages = false;
        editing = false;
        // closeOverlay already advanced the request counter. Do not cancel
        // a new capture or paste that started during the exit animation.
        if (page !== "editor" || _job || status === "loading") clearTranslation(false);
        else if (status === "idle") sourceText = "";
    }

    function setHovered(flag) {
        hovered = flag === true;
        if (hovered) hideTimer.stop();
        else if (isOpen && !editing && status !== "loading") scheduleHide();
    }

    function setEditing(flag) {
        editing = flag === true;
        if (editing) hideTimer.stop();
        else if (isOpen && status !== "loading") scheduleHide();
    }

    function setChoosingLanguages(flag) {
        choosingLanguages = flag;
        if (flag) hideTimer.stop();
        else if (isOpen) scheduleHide();
    }

    function setLanguages(source, target) {
        const sl = source.toLowerCase();
        const tl = target.toLowerCase();
        if ((sl !== "auto" && Languages.indexOf(sl) < 0) || Languages.indexOf(tl) < 0) return;
        if (sl === activeSourceLang.toLowerCase() && tl === targetLang.toLowerCase()) return;
        if (sourceText && !editing) {
            translateText(sourceText, sl, tl);
            return;
        }
        // The editor owns its draft. Changing the pair must not submit or replace it.
        if (editing && sourceText) resetTranslation(true);
        activeSourceLang = sl;
        targetLang = tl;
    }

    function submitText(raw) {
        translateText(raw, activeSourceLang, targetLang);
    }

    function copyTranslation() {
        if (status !== "ok" || !translatedText) return false;
        return copyText(displayText(translatedText));
    }

    function copyText(text) {
        if (!plugin || !plugin.permissions.has("clipboard") || !plugin.clipboard) return false;
        // The SDK passes one argument to wl-copy. A UTF-16 unit can take up
        // to three UTF-8 bytes, and Linux can cap a single argument at 128 KiB.
        if (text.length * 3 >= 128 * 1024) {
            largeCopy.text = text;
            largeCopy.selectAll();
            largeCopy.copy();
            largeCopy.clear();
        } else {
            plugin.clipboard.copy(text);
        }
        copiedFlash = true;
        copiedTimer.restart();
        return true;
    }

    function swapLanguages() {
        if (!plugin) return;
        const curTarget = (targetLang || defaultTargetLang()).toLowerCase();
        const curSource = (detectedLang && detectedLang !== "auto")
            ? detectedLang.toLowerCase()
            : (activeSourceLang || settingStr("sourceLang", "auto")).toLowerCase();
        if (curSource === "auto" || curSource === curTarget) return;
        // Swap only for the current translation so saved "auto" detection stays intact.
        if (sourceText) {
            const nextText = (status === "ok" && translatedText) ? translatedText : sourceText;
            translateText(nextText, curTarget, curSource);
        }
    }

    function _googleUrl(text, sl, tl) {
        // shortcut: Google's undocumented gtx endpoint; MyMemory acts as automatic fallback
        return "https://translate.googleapis.com/translate_a/single?client=gtx"
            + "&sl=" + encodeURIComponent(sl)
            + "&tl=" + encodeURIComponent(tl)
            + "&dt=t&q=" + encodeURIComponent(text);
    }

    function _myMemoryUrl(text, sl, tl) {
        const src = sl === "auto" ? "Autodetect" : sl;
        return "https://api.mymemory.translated.net/get?q=" + encodeURIComponent(text)
            + "&langpair=" + encodeURIComponent(src + "|" + tl);
    }

    function _fetchProvider(provider, text, sl, tl, cb) {
        const url = provider === "mymemory" ? _myMemoryUrl(text, sl, tl) : _googleUrl(text, sl, tl);
        const ok = plugin.fetch(url, { "timeout": 10000, "headers": { "Accept": "application/json" } }, (httpStatus, body, data) => {
            if (httpStatus < 200 || httpStatus >= 300 || !data) {
                cb(null, provider + " HTTP " + httpStatus);
                return;
            }
            if (provider === "mymemory") {
                const respStatus = data.responseStatus !== undefined ? Number(data.responseStatus) : 200;
                if (respStatus !== 200) {
                    const details = typeof data.responseDetails === "string" ? data.responseDetails.trim() : "";
                    cb(null, details || ("mymemory status " + respStatus));
                    return;
                }
                const out = data.responseData && typeof data.responseData.translatedText === "string"
                    ? data.responseData.translatedText.trim()
                    : "";
                if (!out || out.toUpperCase() === "PLEASE SELECT TWO DISTINCT LANGUAGES") {
                    cb(null, out || "mymemory empty");
                    return;
                }
                let detected = sl;
                if (data.responseData && typeof data.responseData.detectedLanguage === "string" && data.responseData.detectedLanguage) {
                    detected = data.responseData.detectedLanguage;
                } else if (Array.isArray(data.matches) && data.matches[0] && typeof data.matches[0].source === "string" && data.matches[0].source) {
                    detected = data.matches[0].source;
                }
                cb({ "text": out, "detectedLang": detected }, null);
                return;
            }
            const parts = Array.isArray(data[0]) ? data[0] : [];
            let joined = "";
            for (let i = 0; i < parts.length; i++) {
                if (Array.isArray(parts[i]) && typeof parts[i][0] === "string") joined += parts[i][0];
            }
            joined = joined.trim();
            if (!joined) {
                cb(null, "google empty");
                return;
            }
            const detected = typeof data[2] === "string" && data[2] ? data[2] : sl;
            cb({ "text": joined, "detectedLang": detected }, null);
        });
        if (!ok) cb(null, plugin.t("perm_missing", "Enable Network permission for Live Translate"));
    }

    function resetTranslation(keepEditor) {
        ++_seq;
        clearTranslation(keepEditor);
    }

    function clearTranslation(keepEditor) {
        if (page !== "editor") hovered = false;
        page = "editor";
        screenData = null;
        screenResults = [];
        _job = null;
        islandTicket = 0;
        completedLength = 0;
        copiedTimer.stop();
        copiedFlash = false;
        cacheHit = false;
        clipboardEmpty = false;
        sourceText = "";
        translatedText = "";
        detectedLang = "";
        activeSourceLang = settingStr("sourceLang", "auto");
        targetLang = settingStr("targetLang", defaultTargetLang());
        errorText = "";
        status = "idle";
        choosingLanguages = false;
        if (!keepEditor) editing = false;
    }

    function translateText(raw, sourceOverride, targetOverride, inline, screen, refresh) {
        if (!plugin) return;
        resetTranslation();
        sourceText = Translation.normalize(raw);
        if (!sourceText) {
            openOverlay(true);
            return;
        }

        activeSourceLang = String(sourceOverride || activeSourceLang).toLowerCase();
        targetLang = String(targetOverride || targetLang).toLowerCase();
        const preferred = settingStr("provider", "google").toLowerCase();
        _historyToken = history.consent ? history.generation : -1;
        if (screen) {
            screenData = screen;
            page = "screen";
        }
        status = "loading";
        hideTimer.stop();
        if (inline) islandTicket = _seq;
        else openOverlay(false);

        if (!checkNetwork()) return;
        _job = { preferred, refresh: !!refresh, index: 0, offset: 0, languages: [] };
        beginPart(preferred);
    }

    // A screen phrase has its own cache key and provider cursor. Never rely
    // on a service preserving separators or returning one result per line.
    function beginPart(provider) {
        const job = _job;
        job.input = screenData ? screenData.boxes[job.index].text : sourceText;
        job.key = JSON.stringify([job.preferred, activeSourceLang, targetLang, job.input]);
        job.output = "";
        job.detected = "";
        job.cursor = 0;
        const cached = job.refresh ? null : cacheGet(job.key);
        if (cached) {
            if (!job.index) cacheHit = true;
            job.output = cached.text;
            job.detected = cached.detectedLang;
            finishPart(provider);
        } else {
            cacheHit = false;
            requestChunk(provider, false);
        }
    }

    function finishPart(provider) {
        const job = _job;
        if (!detectedLang || detectedLang === "auto") detectedLang = job.detected;
        completedLength = job.offset + job.input.length;
        if (screenData) {
            job.languages.push(job.detected);
            screenResults = screenResults.concat([job.output]);
            translatedText = screenResults.join("\n\n");
            if (++job.index < screenData.boxes.length) {
                job.offset = completedLength + 2;
                beginPart(provider);
                return;
            }
        } else translatedText = job.output;
        _job = null;
        status = "ok";
        remember(job);
        scheduleHide();
    }

    function checkNetwork() {
        if (plugin.permissions.has("network")) return true;
        _job = null;
        status = "error";
        errorText = plugin.t("perm_missing", "Enable Network permission for Live Translate");
        scheduleHide();
        return false;
    }

    function requestChunk(provider, isFallback) {
        if (!checkNetwork()) return;
        const seq = _seq;
        const chunk = Translation.nextChunk(_job.input, _job.cursor, provider);
        _fetchProvider(provider, chunk.input, activeSourceLang, targetLang, (res, err) => {
            if (seq !== _seq || !_job || !checkNetwork()) return;
            if (!res) {
                if (!isFallback) {
                    plugin.log.warn(provider + " failed, trying fallback");
                    requestChunk(provider === "google" ? "mymemory" : "google", true);
                    return;
                }
                plugin.log.error("all providers failed");
                status = "error";
                errorText = plugin.t("error_providers", "Translation failed");
                scheduleHide();
                return;
            }

            if (!_job.detected || _job.detected === "auto") _job.detected = res.detectedLang;
            _job.output += chunk.separator + res.text;
            _job.cursor = chunk.end;
            completedLength = _job.offset + chunk.end;
            if (!screenData) {
                detectedLang = _job.detected;
                translatedText = _job.output;
            }
            if (chunk.end < _job.input.length) {
                requestChunk(provider, false);
                return;
            }
            cachePut(_job.key, { text: _job.output, detectedLang: _job.detected });
            finishPart(provider);
        });
    }

    function retryTranslation() {
        if (!plugin || !canRetry) return;
        ++_seq;
        hideTimer.stop();
        status = "loading";
        errorText = "";
        requestChunk(_job.preferred, false);
    }

    function _readClipboard(cb) {
        if (!plugin || !plugin.permissions.has("clipboard") || !plugin.permissions.has("exec")) {
            cb("", !plugin || !plugin.permissions.has("clipboard") ? "no_clipboard" : "no_exec");
            return;
        }
        const cmd = ["wl-paste", "--no-newline", "--type", "text"];
        const started = plugin.exec(cmd, (code, out) => {
            // Serpantinum reports -1 when it cannot start the command.
            if (code === -1 || code === 127) {
                cb("", "no_wl_paste");
                return;
            }
            const full = code === 0 ? String(out || "").trim() : "";
            cb(full, "");
        });
        if (started === false) cb("", "no_exec");
    }

    function translateFromClipboard(preview) {
        if (!plugin) return;
        hideTimer.stop();
        const mySeq = ++_seq;
        _readClipboard((text, err) => {
            if (mySeq !== _seq) return;
            if (err) {
                resetTranslation();
                status = "error";
                if (err === "no_exec") {
                    errorText = plugin.t("perm_exec_missing", "Enable Run commands permission to read the clipboard");
                } else if (err === "no_wl_paste") {
                    errorText = plugin.t("wl_paste_missing", "Cannot start wl-paste. Install wl-clipboard to read the clipboard.");
                } else {
                    errorText = plugin.t("perm_clipboard_missing", "Enable Clipboard permission to read copied text");
                }
                openOverlay(true);
            } else if (!text || (!preview && isSkippable(text))) {
                resetTranslation();
                clipboardEmpty = true;
                openOverlay(true);
            } else if (preview) {
                resetTranslation();
                sourceText = text;
                openOverlay(true);
                loadEditor(text);
            } else {
                translateText(text);
            }
        });
    }

    TextEdit {
        id: largeCopy
        visible: false
        readOnly: true
        textFormat: TextEdit.PlainText
    }

    Timer {
        id: hideTimer
        repeat: false
        onTriggered: root.closeOverlay()
    }

    Timer {
        id: copiedTimer
        interval: 1500
        repeat: false
        onTriggered: root.copiedFlash = false
    }

    Ipc {
        plugin: root.plugin

        function translate(text) {
            if (String(text || "").trim()) root.translateText(text);
            else root.launch();
            return "ok";
        }

        function ocr() { return root.capture() ? "ok" : "busy"; }
        function screen() { return root.capture(true) ? "ok" : "busy"; }
        function history() { root.openHistory(); return "ok"; }
        function islandTranslate(text) {
            if (root.isOpen || root.capturing || root.status === "loading" || typeof text !== "string"
                    || !text.trim() || text.length > 32000) return 0;
            root.translateText(text, undefined, undefined, true);
            return root.islandTicket;
        }
        function clipboard() {
            root.translateFromClipboard(false);
            return "ok";
        }

        function toggle() {
            if (root.isOpen && !root.closing) {
                root.closeOverlay();
                return "closed";
            }
            root.launch();
            return "opened";
        }

        function open() {
            root.manual();
            return "ok";
        }

        function close() {
            root.closeOverlay();
            return "ok";
        }

        function swap() {
            root.swapLanguages();
            return "ok";
        }

        function status() {
            return JSON.stringify({
                "open": root.isOpen,
                "page": root.page,
                "capturing": root.capturing,
                "phrases": root.screenResults.length,
                "status": root.status,
                "sourceLang": root.detectedLang,
                "targetLang": root.targetLang,
                "source": root.sourceText,
                "translated": root.translatedText,
                "cacheHit": root.cacheHit,
                "canRetry": root.canRetry,
                "completedLength": root.completedLength,
                "truncated": root.truncated
            });
        }
    }
}
