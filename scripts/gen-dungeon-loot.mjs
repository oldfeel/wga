/**
 * 生成装备提升「地下城」硬编码掉落表 addon/WGA/UpgradeDungeonData.lua
 *
 * 数据来源：wowtbc.gg 公开的 Forever 掉落页（page-data.json），不是无限副本手册。
 * 用法：node scripts/gen-dungeon-loot.mjs
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..");
const OUT = path.join(REPO_ROOT, "addon", "WGA", "UpgradeDungeonData.lua");
const CACHE_DIR = path.join(REPO_ROOT, "scripts", "data", "dungeon-loot-cache");

const INDEX_URL = "https://wowtbc.gg/page-data/warcraftforever/loot-tables/dungeons/page-data.json";
const DUNGEON_URL = (slug) =>
  `https://wowtbc.gg/page-data/warcraftforever/loot-tables/dungeons/${slug}/page-data.json`;
const RAID_URL = (slug) =>
  `https://wowtbc.gg/page-data/warcraftforever/loot-tables/raids/${slug}/page-data.json`;

/** wowtbc 团本 slug → 活动目录 id。等级按 Forever 首批 60 级团本。 */
const RAID_SLUG_MAP = {
  "barrow-deeps": { id: "barrow-deeps", name: "深穴" },
  "hyjal-summit": { id: "hyjal-summit", name: "海加尔峰" },
  "onyxia-s-lair": { id: "onyxias-lair", name: "奥妮克希亚的巢穴" },
};

/** wowtbc slug → WGA 活动/展示用 id + 中文名 */
const SLUG_MAP = {
  "hall-of-thanes": { id: "halls-of-thane", name: "领主大厅" },
  "ragefire-chasm": { id: "ragefire-chasm", name: "怒焰裂谷" },
  "ruins-of-lordaeron": { id: "ruins-of-lordaeron", name: "洛丹伦废墟" },
  "wailing-caverns": { id: "wailing-caverns", name: "哀嚎洞穴" },
  "the-deadmines": { id: "the-deadmines", name: "死亡矿井" },
  "shadowfang-keep": { id: "shadowfang-keep", name: "影牙城堡" },
  "blackfathom-deeps": { id: "blackfathom-deeps", name: "黑暗深渊" },
  "the-stockade": { id: "the-stockade", name: "暴风城监狱" },
  "excavation-site-wetlands": { id: "wetlands-excavation", name: "挖掘场" },
  "city-of-dalaran": { id: "city-of-dalaran", name: "达拉然城" },
  "scarlet-monastery-graveyard": { id: "scarlet-monastery-graveyard", name: "血色·墓地" },
  "scarlet-monastery-library": { id: "scarlet-monastery-library", name: "血色·图书馆" },
  "scarlet-monastery-armory": { id: "scarlet-monastery-armory", name: "血色·军械库" },
  "scarlet-monastery-cathedral": { id: "scarlet-monastery-cathedral", name: "血色·大教堂" },
  gnomeregan: { id: "gnomeregan", name: "诺莫瑞根" },
  "razorfen-kraul": { id: "razorfen-kraul", name: "剃刀沼泽" },
  "the-drowned-city": { id: "the-sunken-city", name: "沉没之城" },
  "razorfen-downs": { id: "razorfen-downs", name: "剃刀高地" },
  "krol-dok-stronghold": { id: "crodok-hold", name: "克罗多克要塞" },
  uldaman: { id: "uldaman", name: "奥达曼" },
  "zul-farrak": { id: "zul-farrak", name: "祖尔法拉克" },
  maraudon: { id: "maraudon", name: "玛拉顿" },
  "alcaz-prison": { id: "alcaz-island-prison", name: "奥卡兹监狱" },
  "the-temple-of-atal-hakkar": { id: "sunken-temple", name: "沉没的神庙" },
  "blackrock-depths": { id: "blackrock-depths", name: "黑石深渊" },
  "dire-maul-east": { id: "dire-maul-east", name: "厄运之槌：东" },
  "dire-maul-west": { id: "dire-maul-west", name: "厄运之槌：西" },
  "dire-maul-north": { id: "dire-maul-north", name: "厄运之槌：北" },
  "blackmaw-hold": { id: "blackthroat-keep", name: "黑喉要塞" },
  "blackrock-spire-lower": { id: "lower-blackrock-spire", name: "黑石塔下层" },
  "blackrock-spire-upper": { id: "upper-blackrock-spire", name: "黑石塔上层" },
  scholomance: { id: "scholomance", name: "通灵学院" },
  stratholme: { id: "stratholme", name: "斯坦索姆" },
  "shaper-s-terrace": { id: "the-shapers-terrace", name: "塑造者之台" },
};

const EQUIP_SLOTS = new Set([
  "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
  "finger", "trinket", "main hand", "one-hand", "off hand", "two-hand", "ranged", "held in off-hand",
  "relic", "shield",
]);

async function fetchJson(url) {
  const res = await fetch(url, {
    headers: {
      "user-agent": "WGA-dungeon-loot-gen/1.0 (+https://github.com/oldfeel/wga)",
      accept: "application/json",
    },
  });
  if (!res.ok) throw new Error(`${url} → HTTP ${res.status}`);
  return res.json();
}

function cachePath(slug) {
  return path.join(CACHE_DIR, `${slug}.json`);
}

async function loadPage(slug, url) {
  const cached = cachePath(slug);
  if (fs.existsSync(cached)) {
    return JSON.parse(fs.readFileSync(cached, "utf8"));
  }
  const data = await fetchJson(url);
  fs.mkdirSync(CACHE_DIR, { recursive: true });
  fs.writeFileSync(cached, JSON.stringify(data), "utf8");
  return data;
}

function gearById(page) {
  const map = new Map();
  const gear = page?.result?.pageContext?.gearData;
  if (Array.isArray(gear)) {
    for (const g of gear) {
      const id = Number(g.id);
      if (id > 0) map.set(id, g);
    }
  }
  return map;
}

function isEquipGear(g) {
  if (!g) return true; // 无详情时先收下，运行时再滤
  const rarity = String(g.rarity || "").toLowerCase();
  if (rarity && rarity !== "rare" && rarity !== "epic" && rarity !== "uncommon") {
    // uncommon=绿 rare=蓝 epic=紫；提升页也收绿
    if (rarity === "common" || rarity === "poor" || rarity === "artifact") return false;
  }
  const slot = String(g.slot || "").toLowerCase();
  if (slot && !EQUIP_SLOTS.has(slot) && !slot.includes("hand") && !slot.includes("weapon")) {
    // 任务头、图纸等
    if (slot === "quest" || slot === "consumable" || slot === "recipe") return false;
  }
  return true;
}

function extractDungeon(slug, page, meta, fallbackLevel) {
  meta = meta || SLUG_MAP[slug];
  if (!meta) return null;
  const loot = page?.result?.pageContext?.loot;
  if (!Array.isArray(loot) || !loot[0]) return null;
  const entry = loot[0];
  const levels = Array.isArray(entry.levels) ? entry.levels : [];
  const levelMin = Number(levels[0]) || fallbackLevel || 1;
  const levelMax = Number(levels[1]) || levelMin;
  const gear = gearById(page);
  const seen = new Set();
  const items = [];
  for (const boss of entry.bosses || []) {
    for (const raw of boss.items || []) {
      const id = Number(raw);
      if (!id || seen.has(id)) continue;
      if (!isEquipGear(gear.get(id))) continue;
      seen.add(id);
      items.push(id);
    }
  }
  items.sort((a, b) => a - b);
  return {
    id: meta.id,
    name: meta.name,
    nameEn: entry.dungeon || entry.raid || slug,
    levelMin,
    levelMax,
    items,
  };
}

function discoverSlugs(indexPage) {
  const raw = JSON.stringify(indexPage);
  const found = new Set();
  for (const m of raw.matchAll(/loot-tables\/dungeons\/([a-z0-9-]+)/g)) {
    const slug = m[1];
    if (slug !== "page-data" && SLUG_MAP[slug]) found.add(slug);
  }
  // 索引页可能不含全部链接：以 SLUG_MAP 为准
  return Object.keys(SLUG_MAP);
}

function luaEntry(d, kind) {
  const lines = [];
  lines.push("    {");
  lines.push(`      id = "${d.id}",`);
  lines.push(`      name = "${d.name.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}",`);
  lines.push(`      name_en = "${String(d.nameEn || "").replace(/\\/g, "\\\\").replace(/"/g, '\\"')}",`);
  if (kind) lines.push(`      kind = "${kind}",`);
  lines.push(`      level_min = ${d.levelMin},`);
  lines.push(`      level_max = ${d.levelMax},`);
  lines.push(`      items = { ${d.items.join(", ")} },`);
  lines.push("    },");
  return lines;
}

function toLua(dungeons, raids, sourceNote) {
  const lines = [];
  lines.push("--[[ 地下城与团本掉落目录（自动生成，勿手改）");
  lines.push(`  ${sourceNote}`);
  lines.push("  每本只列首领装备物品 ID；运行时再按当前穿着打分。");
  lines.push("]]");
  lines.push("WGA = WGA or {}");
  lines.push("WGA.UPGRADE_DUNGEON_LOOT = {");
  lines.push(`  generated_at = "${new Date().toISOString()}",`);
  lines.push('  source = "wowtbc.gg/warcraftforever/loot-tables",');
  lines.push("  dungeons = {");
  for (const d of dungeons) lines.push(...luaEntry(d));
  lines.push("  },");
  lines.push("  raids = {");
  for (const d of raids) lines.push(...luaEntry(d, "raid"));
  lines.push("  },");
  lines.push("}");
  lines.push("");
  return lines.join("\n");
}

async function main() {
  console.log("==> 拉取地下城索引");
  let indexPage = null;
  try {
    indexPage = await fetchJson(INDEX_URL);
  } catch (err) {
    console.warn("索引失败，改用内置 slug 列表:", err.message);
  }
  const slugs = discoverSlugs(indexPage || {});
  console.log(`==> ${slugs.length} 本地下城`);

  const dungeons = [];
  for (const slug of slugs) {
    process.stdout.write(`  ${slug} ... `);
    try {
      const page = await loadPage(slug, DUNGEON_URL(slug));
      const d = extractDungeon(slug, page);
      if (!d) {
        console.log("跳过");
        continue;
      }
      console.log(`${d.items.length} 件`);
      dungeons.push(d);
      await new Promise((r) => setTimeout(r, 120));
    } catch (err) {
      console.log(`失败: ${err.message}`);
    }
  }

  const raids = [];
  for (const slug of Object.keys(RAID_SLUG_MAP)) {
    process.stdout.write(`  raid ${slug} ... `);
    try {
      const page = await loadPage(`raid-${slug}`, RAID_URL(slug));
      const d = extractDungeon(slug, page, RAID_SLUG_MAP[slug], 60);
      if (!d) {
        console.log("跳过");
        continue;
      }
      console.log(`${d.items.length} 件`);
      raids.push(d);
      await new Promise((r) => setTimeout(r, 120));
    } catch (err) {
      console.log(`失败: ${err.message}`);
    }
  }

  dungeons.sort((a, b) => a.levelMin - b.levelMin || a.name.localeCompare(b.name, "zh"));
  const lua = toLua(
    dungeons,
    raids,
    `来源：wowtbc.gg Forever 掉落表 · 生成于 ${new Date().toISOString().slice(0, 10)}`,
  );
  fs.writeFileSync(OUT, lua, "utf8");
  const totalItems = dungeons.reduce((n, d) => n + d.items.length, 0)
    + raids.reduce((n, d) => n + d.items.length, 0);
  console.log(
    `输出 ${path.relative(REPO_ROOT, OUT)}：${dungeons.length} 本地下城，${raids.length} 个团本，${totalItems} 件，${(fs.statSync(OUT).size / 1024).toFixed(1)} KB`,
  );
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
