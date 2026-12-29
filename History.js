.pragma library

function validEntry(e) {
    return !!e && Number.isFinite(e.time)
        && typeof e.source === "string" && e.source.length > 0
        && typeof e.result === "string" && e.result.length > 0
        && typeof e.from === "string" && typeof e.to === "string"
        && typeof e.detected === "string" && typeof e.star === "boolean";
}

// Reject the entire file before retention can rewrite a partially valid array.
function parse(text) {
    try {
        const rows = JSON.parse(text);
        if (Array.isArray(rows) && rows.every(validEntry)) return rows;
    } catch (_) {}
    return null;
}

// Newest first. Keep a bounded working set even for very long translations.
function prune(entries, days, now) {
    const cutoff = now - days * 86400000;
    let budget = 1000000;
    const kept = [];
    for (const e of entries) {
        if (!validEntry(e) || e.time <= cutoff || e.time > now + 86400000) continue;
        const size = e.source.length + e.result.length;
        if (size > budget) continue;
        budget -= size;
        kept.push(e);
        if (kept.length === 300) break;
    }
    return kept;
}

function add(entries, parts, from, to, days, now) {
    const existing = new Map();
    for (const e of entries) {
        if (e.from === from && e.to === to) existing.set(e.source, e);
    }
    const seen = new Set();
    const fresh = [];
    for (const part of parts) {
        if (seen.has(part.source)) continue;
        seen.add(part.source);
        const previous = existing.get(part.source);
        fresh.push({ source: part.source, result: part.result, from, to, detected: part.detected,
                     time: now, star: previous ? previous.star : false });
    }
    return prune(fresh.concat(entries.filter(e => e.from !== from || e.to !== to || !seen.has(e.source))), days, now);
}

function same(a, b) {
    return !!a && !!b && a.time === b.time && a.from === b.from && a.to === b.to && a.source === b.source;
}

function sourceCode(e) {
    const code = (e.from === "auto" && e.detected ? e.detected : e.from).toLowerCase();
    return code.startsWith("zh-") ? code : code.split(/[-_]/)[0];
}

function filter(entries, query, from, to, starred) {
    const needle = query.trim().toLocaleLowerCase();
    return entries.filter(e => (!starred || e.star)
        && (!from || from === sourceCode(e))
        && (!to || to === e.to.toLowerCase())
        && (!needle || e.source.toLocaleLowerCase().includes(needle)
            || e.result.toLocaleLowerCase().includes(needle)));
}
