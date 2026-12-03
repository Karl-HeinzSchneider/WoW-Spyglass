import assert from "node:assert/strict";
import test from "node:test";
import { type CuratedFile } from "../../src/curated.js";
import { type Discovered, type DiscoveredItem } from "../../src/discovered.js";
import { importDiscovered } from "../../src/import.js";
import { type Reference } from "../../src/reference.js";

function fixture(): { discovered: Discovered; ref: Reference; files: CuratedFile[] } {
  const discovered: Discovered = {
    locale: "enUS",
    items: new Map([[101, { id: 101, name: "Scanned Item", quality: 2, stats: undefined } as DiscoveredItem]]),
    loot: new Map([[7, { kills: 12, items: new Map([[101, 3]]) }]]),
    trainers: new Map(),
  };
  const ref = {
    build: "test",
    items: new Map(),
    itemLocales: ["enUS"],
    wagoItemNames: new Map(),
    instances: new Map([[36, { id: 36, type: "dungeon", expansionID: 0, encounters: [7] }]]),
    encounters: new Map([[7, { id: 7, mapID: 36, order: 0 }]]),
    names: new Map([
      [
        "enUS",
        { items: new Map(), instances: new Map([[36, "Test Dungeon"]]), encounters: new Map([[7, "Test Boss"]]) },
      ],
    ]),
  } as unknown as Reference;
  const files: CuratedFile[] = [
    {
      path: "test.json",
      folder: "dungeon",
      slug: "test",
      data: { map: 36, encounters: [{ id: 7, loot: [] }] },
    },
  ];
  return { discovered, ref, files };
}

test("importing scanned items leaves observed loot alone by default", () => {
  const { discovered, ref, files } = fixture();
  importDiscovered(discovered, ref, files);
  assert.equal(ref.items.get(101)?.names.enUS, "Scanned Item");
  assert.deepEqual(files[0].data.encounters[0].loot, []);
});

test("item report distinguishes new, unchanged and changed records across imports", () => {
  const { discovered, ref, files } = fixture();
  assert.match(importDiscovered(discovered, ref, files)[0], /1 read, 1 new, 0 unchanged, 0 updated/);
  assert.match(importDiscovered(discovered, ref, files)[0], /1 read, 0 new, 1 unchanged, 0 updated/);
  discovered.items.get(101)!.quality = 3;
  assert.match(importDiscovered(discovered, ref, files)[0], /1 read, 0 new, 0 unchanged, 1 updated/);
  discovered.items.clear();
  assert.match(importDiscovered(discovered, ref, files)[0], /0 read, 0 new, 0 unchanged, 0 updated/);
});

test("item updates include individual stat changes and localized names", () => {
  const { discovered, ref, files } = fixture();
  const item = discovered.items.get(101)!;
  item.stats = { STAMINA: 4, INTELLECT: 2 };
  importDiscovered(discovered, ref, files);
  ref.items.get(101)!.names.deDE = "Gegenstand";

  item.stats = { INTELLECT: 2, STAMINA: 4 };
  assert.match(importDiscovered(discovered, ref, files)[0], /1 unchanged, 0 updated/);

  item.stats.STAMINA = 5;
  assert.match(importDiscovered(discovered, ref, files)[0], /0 unchanged, 1 updated/);
  assert.equal(ref.items.get(101)?.stats?.STAMINA, 5);

  delete item.stats.INTELLECT;
  item.stats.SPIRIT = 2;
  assert.match(importDiscovered(discovered, ref, files)[0], /0 unchanged, 1 updated/);
  assert.deepEqual(ref.items.get(101)?.stats, { STAMINA: 5, SPIRIT: 2 });

  item.name = "Renamed Item";
  assert.match(importDiscovered(discovered, ref, files)[0], /0 unchanged, 1 updated/);
  assert.deepEqual(ref.items.get(101)?.names, { enUS: "Renamed Item", deDE: "Gegenstand" });
});

test("observed loot is imported when requested", () => {
  const { discovered, ref, files } = fixture();
  importDiscovered(discovered, ref, files, true);
  assert.deepEqual(files[0].data.encounters[0].loot, [{ item: 101, name: "Scanned Item", chance: 0.25 }]);
});
