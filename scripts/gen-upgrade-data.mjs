// 生成装备提升用的装绑蓝紫目录 addon/WGA/UpgradeData.lua
// 客户端无法枚举全部物品，拍卖行分支靠这份目录列出装备绑定的蓝紫装备。

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..");
const CACHE = path.join(REPO_ROOT, "scripts", "data", "db2", "ItemSparse.1.60.1.71542.csv");
const OUT = path.join(REPO_ROOT, "addon", "WGA", "UpgradeData.lua");

const EQUIP_TYPES = new Set([1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 22, 23, 25, 26]);

function parseCsv(text) {
  const rows = [];
  let row = [];
  let field = "";
  let quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"') {
        if (text[i + 1] === '"') {
          field += '"';
          i++;
        } else quoted = false;
      } else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ",") {
      row.push(field);
      field = "";
    } else if (c === "\n") {
      row.push(field);
      field = "";
      rows.push(row);
      row = [];
    } else if (c !== "\r") field += c;
  }
  if (field || row.length) {
    row.push(field);
    rows.push(row);
  }
  const header = rows[0];
  return rows.slice(1).map((cells) => {
    const obj = {};
    for (let i = 0; i < header.length; i++) obj[header[i]] = cells[i] ?? "";
    return obj;
  });
}

const rows = parseCsv(fs.readFileSync(CACHE, "utf8"));
const items = [];
for (const row of rows) {
  const id = Number(row.ID);
  const quality = Number(row.OverallQualityID || 0);
  const bonding = Number(row.Bonding || 0);
  const inv = Number(row.InventoryType || 0);
  const name = String(row.Display_lang || "").trim();
  if (!id || !name) continue;
  if (quality !== 3 && quality !== 4) continue;
  if (bonding !== 2) continue;
  if (!EQUIP_TYPES.has(inv)) continue;
  items.push({
    id,
    q: quality,
    lvl: Number(row.RequiredLevel || 0),
    ilvl: Number(row.ItemLevel || 0),
    inv,
    cls: Number(row.AllowableClass || 0),
  });
}
items.sort((a, b) => a.id - b.id);

const lines = [];
lines.push("--[[ 装绑蓝紫装备目录（自动生成，勿手改）");
lines.push("  来源：ItemSparse build 1.60.1.71542 · 品质 3/4 · Bonding 2");
lines.push("]]");
lines.push("WGA = WGA or {}");
lines.push("WGA.UPGRADE_DATA = {");
lines.push("  build = \"1.60.1.71542\",");
lines.push("  items = {");
for (const it of items) {
  lines.push(`    { id = ${it.id}, q = ${it.q}, lvl = ${it.lvl}, ilvl = ${it.ilvl}, inv = ${it.inv}, cls = ${it.cls} },`);
}
lines.push("  },");
lines.push("}");
lines.push("");
fs.writeFileSync(OUT, lines.join("\n"), "utf8");
console.log(`输出 ${path.relative(REPO_ROOT, OUT)}：${items.length} 件，${(fs.statSync(OUT).size / 1024).toFixed(1)} KB`);
