.pragma library

// Both slurp and the Wayland screen geometry are in logical desktop units.
// Draw a phrase spanning a seam once, on the output with most of its ink.
function owner(box, screens) {
    let best = null, area = 0;
    for (const s of screens) {
        const w = Math.min(box.x + box.w, s.x + s.width) - Math.max(box.x, s.x);
        const h = Math.min(box.y + box.h, s.y + s.height) - Math.max(box.y, s.y);
        if (w > 0 && h > 0 && w * h > area) {
            area = w * h;
            best = s;
        }
    }
    return best;
}

function layout(boxes, screens, screen) {
    const result = [];
    boxes.forEach((b, index) => {
        if (owner(b, screens) !== screen) return;
        // Share the gap with neighbouring lines. Extra space accommodates
        // longer words without painting over an adjacent phrase.
        let left = Math.max(screen.x, b.x - 6);
        let right = Math.min(screen.x + screen.width, b.x + b.w + Math.max(18, b.w * 0.32));
        let top = Math.max(screen.y, b.y - Math.max(4, b.h * 0.22));
        let bottom = Math.min(screen.y + screen.height, b.y + b.h + Math.max(8, b.h * 0.5));
        for (const other of boxes) {
            if (b === other) continue;
            if (other.y >= b.y + b.h) bottom = Math.min(bottom, (b.y + b.h + other.y) / 2 - 0.5);
            else if (other.y + other.h <= b.y) top = Math.max(top, (b.y + other.y + other.h) / 2 + 0.5);
            else if (other.x >= b.x + b.w) right = Math.min(right, (b.x + b.w + other.x) / 2 - 0.5);
            else if (other.x + other.w <= b.x) left = Math.max(left, (b.x + other.x + other.w) / 2 + 0.5);
        }
        result.push({ index, x: Math.floor(left - screen.x), y: Math.floor(top - screen.y),
            w: Math.max(1, Math.round(right - left)), h: Math.max(1, Math.round(bottom - top)),
            font: b.h });
    });
    return result;
}
