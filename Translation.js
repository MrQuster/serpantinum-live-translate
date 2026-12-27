.pragma library

// One request at a time. Keep the cursor in the normalized string so the
// fallback can use its own limits, even in the middle of a paragraph.
function nextChunk(text, offset, provider) {
    let start = offset;
    while (start < text.length && /\s/.test(text[start])) start++;

    const myMemory = provider === "mymemory";
    let budget = myMemory ? 500 : 6000;
    let end = start;
    let wordBreak = start;
    let sentenceBreak = start;
    let paragraphBreak = start;
    let count = 0;
    while (end < text.length && count < 2000) {
        const size = text.codePointAt(end) > 0xffff ? 2 : 1;
        const ch = text.slice(end, end + size);
        const encoded = encodeURIComponent(ch);
        // MyMemory counts UTF-8 bytes. Google gets a budget for the encoded q.
        budget -= myMemory && encoded[0] === "%" ? encoded.length / 3 : encoded.length;
        if (budget < 0) break;
        if (ch === "\n" && text[end - 1] !== "\n") paragraphBreak = end;
        if (/\s/.test(ch)) wordBreak = end;
        end += size;
        count++;
        if (/[。！？]/.test(ch) || (/[.!?]/.test(ch) && /\s/.test(text[end]))) {
            sentenceBreak = end;
        }
    }

    if (end < text.length && text[end] !== "\n") {
        // Keep the last paragraph intact for the next request if possible.
        if (paragraphBreak > start) end = paragraphBreak;
        else if (sentenceBreak > start) end = sentenceBreak;
        else if (wordBreak > start && !/\s/.test(text[end])) end = wordBreak;
    }
    // Whitespace belongs between translated runs, outside provider trimming.
    while (end > start && /\s/.test(text[end - 1])) end--;
    return { input: text.slice(start, end), separator: text.slice(offset, start), end: end };
}

function normalize(raw) {
    const text = String(raw || "").replace(/\r\n?|\u2028/g, "\n").replace(/\u2029/g, "\n\n").trim()
        .replace(/[\uD800-\uDBFF][\uDC00-\uDFFF]|[\uD800-\uDFFF]/g,
                 ch => ch.length === 2 ? ch : "\uFFFD");
    if (!text.includes("\n")) return text;

    // A single newline usually wraps a sentence copied from a PDF or email.
    // Keep blank lines and the indentation at the start of a new paragraph.
    const parts = [];
    let previousHasText = false;
    for (const line of text.split("\n")) {
        const trimmed = line.trim();
        if (parts.length) parts.push(previousHasText && trimmed ? " " : "\n");
        if (!previousHasText && trimmed) parts.push(line.match(/^\s*/)[0]);
        parts.push(trimmed);
        previousHasText = trimmed.length > 0;
    }
    return parts.join("");
}
