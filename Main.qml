import QtQuick
import qs.sdk

PluginMain {
    id: root

    readonly property int maxInput: 2000
    readonly property int googleQueryLimit: 6000 // encoded q, leaving room for the rest of the URL
    readonly property int myMemoryByteLimit: 500 // UTF-8 bytes before URL encoding
    readonly property int maxCache: 32
    readonly property var supportedLangs: ["en", "ru", "uk", "es", "de", "fr", "pt", "pl", "it", "ja", "ko", "zh-CN", "tr", "ar"]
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
    property bool truncated: false
    property bool editing: false
    property bool hovered: false
    property bool copiedFlash: false
    property int _seq: 0
    property var _cache: ({})
    property var _cacheOrder: []

    readonly property bool isOpen: plugin !== null && plugin.windows.isOpen("overlay")
    readonly property string badgeText: {
        const tl = (targetLang || defaultTargetLang()).toUpperCase();
        if (status === "error") return "ERR";
        if (status === "idle" && !sourceText) return "TR · " + tl;
        const sl = (detectedLang || activeSourceLang || settingStr("sourceLang", "auto")).toUpperCase();
        return sl + " → " + tl;
    }

    function defaultTargetLang() {
        const raw = Qt.locale().name || "";
        const prefix = raw.slice(0, 2).toLowerCase();
        if (prefix === "zh") return "zh-CN";
        if (prefix === "ua") return "uk";
        return supportedLangs.indexOf(prefix) >= 0 ? prefix : "en";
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

    function normalizeFull(raw) {
        return String(raw || "").replace(/\s+/g, " ").trim();
    }

    function limitInput(text, provider) {
        const myMemory = provider === "mymemory";
        let budget = myMemory ? myMemoryByteLimit : googleQueryLimit;
        let result = "";
        let count = 0;
        // Iterate by code point so neither limit can split a surrogate pair.
        for (const ch of text) {
            if (count >= maxInput) break;
            const cp = ch.codePointAt(0);
            const safe = cp >= 0xd800 && cp <= 0xdfff ? "\uFFFD" : ch;
            const encoded = encodeURIComponent(safe);
            // Each %HH escape represents one byte of the original UTF-8 text.
            budget -= myMemory && encoded[0] === "%" ? encoded.length / 3 : encoded.length;
            if (budget < 0) break;
            result += safe;
            count++;
        }
        return result.trim();
    }

    function isSkippable(text) {
        return !text || ((text.indexOf("http://") === 0 || text.indexOf("https://") === 0 || text.indexOf("file://") === 0 || text.indexOf("/") === 0) && text.indexOf(" ") < 0);
    }

    function cacheGet(key) {
        return Object.prototype.hasOwnProperty.call(_cache, key) ? _cache[key] : null;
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
        if (hovered || editing) return;
        const sec = Number(plugin ? plugin.setting("displaySec", 10) : 10);
        if (!isFinite(sec) || sec <= 0) return;
        hideTimer.interval = Math.max(2000, Math.round(sec * 1000));
        hideTimer.restart();
    }

    function openOverlay(focusInput) {
        if (!plugin) return;
        editing = focusInput === true;
        if (editing) hideTimer.stop();
        plugin.windows.open("overlay");
        if (!editing && status !== "loading") scheduleHide();
    }

    function closeOverlay() {
        if (status === "loading") resetTranslation();
        else ++_seq; // Discard pending clipboard reads even when the window is hidden.
        hideTimer.stop();
        editing = false;
        hovered = false;
        if (plugin) plugin.windows.close("overlay");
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

    function copyTranslation() {
        if (!plugin || status !== "ok" || !translatedText) return false;
        if (!plugin.permissions.has("clipboard") || !plugin.clipboard) return false;
        plugin.clipboard.copy(displayText(translatedText));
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

    function resetTranslation() {
        ++_seq;
        copiedTimer.stop();
        copiedFlash = false;
        cacheHit = false;
        sourceText = "";
        translatedText = "";
        detectedLang = "";
        activeSourceLang = settingStr("sourceLang", "auto");
        targetLang = settingStr("targetLang", defaultTargetLang());
        truncated = false;
        errorText = "";
        status = "idle";
        editing = false;
    }

    function translateText(raw, sourceOverride, targetOverride) {
        if (!plugin) return;
        resetTranslation();
        const mySeq = _seq;
        const full = normalizeFull(raw);
        if (!full) {
            openOverlay(true);
            return;
        }
        const sl = String(sourceOverride || activeSourceLang).toLowerCase();
        const tl = String(targetOverride || targetLang).toLowerCase();
        const preferred = settingStr("provider", "google").toLowerCase();
        const fallback = preferred === "mymemory" ? "google" : "mymemory";
        const text = limitInput(full, preferred);
        const key = preferred + "|" + sl + "|" + tl + "|" + text;

        sourceText = text;
        truncated = text.length < full.length;
        activeSourceLang = sl;
        targetLang = tl;
        status = "loading";
        hideTimer.stop();
        openOverlay(false);

        if (!plugin.permissions.has("network")) {
            status = "error";
            errorText = plugin.t("perm_missing", "Enable Network permission for Live Translate");
            scheduleHide();
            return;
        }

        // A fallback may have translated a shorter prefix. Keep that prefix on cache hits too.
        function showResult(res, hit) {
            sourceText = res.source;
            truncated = sourceText.length < full.length;
            detectedLang = res.detectedLang;
            translatedText = res.text;
            cacheHit = hit;
            status = "ok";
            scheduleHide();
        }

        const cached = cacheGet(key);
        if (cached) {
            showResult(cached, true);
            return;
        }

        detectedLang = sl;
        function request(provider, input) {
            _fetchProvider(provider, input, sl, tl, (res, err) => {
                if (mySeq !== _seq) return;
                if (res) {
                    res.source = input;
                    cachePut(key, res);
                    showResult(res, false);
                    return;
                }
                if (provider === preferred) {
                    plugin.log.warn("primary provider failed: " + err);
                    request(fallback, limitInput(text, fallback));
                    return;
                }
                plugin.log.error("all providers failed: " + err);
                status = "error";
                errorText = plugin.t("error_providers", "Translation failed");
                scheduleHide();
            });
        }
        request(preferred, text);
    }

    function _readClipboard(primary, cb) {
        if (!plugin || !plugin.permissions.has("clipboard") || !plugin.permissions.has("exec")) {
            cb("", !plugin || !plugin.permissions.has("clipboard") ? "no_clipboard" : "no_exec");
            return;
        }
        const cmd = primary
            ? ["wl-paste", "--primary", "--no-newline", "--type", "text"]
            : ["wl-paste", "--no-newline", "--type", "text"];
        const started = plugin.exec(cmd, (code, out) => {
            // Serpantinum reports -1 when it cannot start the command.
            if (code === -1 || code === 127) {
                cb("", "no_wl_paste");
                return;
            }
            const full = code === 0 ? normalizeFull(out) : "";
            cb(isSkippable(full) ? "" : full, "");
        });
        if (started === false) cb("", "no_exec");
    }

    function translateFromClipboard(onlyClipboard) {
        if (!plugin) return;
        hideTimer.stop();
        const mySeq = ++_seq;
        function read(primary) {
            _readClipboard(primary, (text, err) => {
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
                } else if (primary && !text) {
                    read(false);
                } else {
                    translateText(text);
                }
            });
        }
        read(!onlyClipboard && settingBool("usePrimary", true));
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
            const full = root.normalizeFull(text);
            if (full) root.translateText(full);
            else root.translateFromClipboard(false);
            return "ok";
        }

        function clipboard() {
            root.translateFromClipboard(true);
            return "ok";
        }

        function toggle() {
            if (root.isOpen) {
                root.closeOverlay();
                return "closed";
            }
            root.translateFromClipboard(false);
            return "opened";
        }

        function open() {
            root.translateText("");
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
                "status": root.status,
                "sourceLang": root.detectedLang,
                "targetLang": root.targetLang,
                "source": root.sourceText,
                "translated": root.translatedText,
                "cacheHit": root.cacheHit,
                "truncated": root.truncated
            });
        }
    }
}
