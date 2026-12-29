import QtQuick
import QtTest
import "../History.js" as History
import "../Placement.js" as Placement

TestCase {
    name: "HistoryAndPlacement"
    readonly property real today: 1800000000000
    readonly property var part: ({source: "One", result: "Один", detected: "en"})

    function test_filterAndFavorite() {
        let rows = History.add([], [part, part], "auto", "ru", 30, today);
        compare(rows.length, 1);
        rows[0].star = true;
        const updated = {source: "One", result: "Одна", detected: "en"};
        rows = History.add(rows, [updated], "auto", "ru", 30, today + 1);
        compare(rows.length, 1);
        verify(rows[0].star);
        compare(rows[0].result, "Одна");
        verify(History.same(rows[0], JSON.parse(JSON.stringify(rows[0]))));
        rows = History.add(rows, [part], "auto", "de", 30, today + 2);
        compare(History.filter(rows, " ОДНА ", "en", "ru", true).length, 1);
        compare(History.filter(rows, "one", "en", "", false).length, 2);
        compare(History.filter(rows, "one", "", "de", true).length, 0);
        compare(History.filter(rows, "", "de", "", false).length, 0);
    }

    function test_retentionIncludesFavorites() {
        const rows = History.add([], [part], "en", "ru", 1, today);
        rows[0].star = true;
        compare(History.prune(rows, 1, today + 86399999).length, 1);
        compare(History.prune(rows, 1, today + 86400000).length, 0);
        compare(History.prune([{}, null, false].concat(rows), 1, today).length, 1);
        compare(History.prune(Array(350).fill(rows[0]), 1, today).length, 300);
    }

    function test_seamAndAdjacentRows() {
        const left = { x: -960, y: -75, width: 960, height: 540 };
        const right = { x: 0, y: 0, width: 1280, height: 800 };
        const screens = [left, right];
        const boxes = [{x:-120,y:50,w:100,h:20}, {x:-120,y:74,w:100,h:20},
                       {x:-10,y:100,w:70,h:25}];
        const a = Placement.layout(boxes, screens, left);
        const b = Placement.layout(boxes, screens, right);
        compare(a.length, 2);
        compare(b.length, 1);
        compare(b[0].index, 2);
        compare(b[0].x, 0);
        compare(a[0].x, 834);
        verify(a[0].y + a[0].h <= a[1].y);
        verify(a[0].x + a[0].w <= left.width);
    }
}
