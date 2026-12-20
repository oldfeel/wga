// 生成附魔静态数据 addon/WGA/EnchantData.lua
//
// 数据来源：wago.tools 的客户端 DB2 导出（CSV），默认取《魔兽世界：无限》Forever 客户端
// build 1.60.1.71542（wago.tools 产品代号 wowf）。原始 CSV 缓存到 scripts/data/，不入库。
//
// 用法：
//   node scripts/gen-enchant-data.mjs                # 用缓存（缺失时自动下载）
//   node scripts/gen-enchant-data.mjs --refresh      # 强制重新下载
//   node scripts/gen-enchant-data.mjs --build=1.60.1.71542
//
// 输出「附魔 ID / 部位 / 材料 / 技能区间 / 配方法术 ID」这些 ID 与数值，
// 以及由 SpellItemEnchantment 效果字段推导出的中文效果说明（eff，如「+5 武器伤害」）；
// 名称与图标由插件在运行时通过客户端接口（C_Spell.GetSpellInfo 等）获取。
// 注意：附魔配方法术的客户端说明是配方文案，不能当效果文本用。

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..");
const CACHE_DIR = path.join(REPO_ROOT, "scripts", "data", "db2");
const OUT_FILE = path.join(REPO_ROOT, "addon", "WGA", "EnchantData.lua");

const DEFAULT_BUILD = "1.60.1.71542";
const ENCHANTING_SKILL_LINE = 333; // 附魔

const TABLES = [
  "SpellItemEnchantment",
  "SpellEffect",
  "SpellEquippedItems",
  "SpellReagents",
  "SkillLineAbility",
  "ItemEffect",
  "ItemXItemEffect",
  "ItemSparse",
];

const ITEM_ENHANCEMENT_SKILL_LINES = new Set([164, 165, 202]); // 锻造 / 制皮 / 工程

// 物品强化只收永久效果（SpellEffect.Effect = 53：护甲片、秘银马刺、瞄准镜）。
// 临时效果（54：磨刀石、平衡石这类 buff）默认排除；想加回来改成 new Set([53, 54]) 即可。
const ITEM_ENHANCEMENT_EFFECTS = new Set([53]);

// 手工补录：仅当客户端数据缺少部位/材料时使用，条目必须写明 manual = true
// 当前自动解析已覆盖护甲片、马刺、瞄准镜等永久强化，列表为空
const MANUAL_ITEM_ENHANCEMENTS = [
  // { item: 12345, slots: ["FEET"], mats: [[12345, 1]], skill: [0, 0], ench: 0, manual: true },
];

// 圣典秘药没有制造配方：按「使用物品 → 永久附魔 → 可附部位」收录。
// 材料是兑换任务需要的东西，不是成品秘药。祖尔格拉布头腿附魔和野性戒卫未开放，不进表。
const ARCANUM_ITEMS = [
  { item: 11642, req: 50, mats: [[11754, 1], [8411, 1], [11733, 1], [11952, 4]] },
  { item: 11643, req: 50, mats: [[11754, 1], [11734, 1], [11564, 4], [11753, 1]] },
  { item: 11644, req: 50, mats: [[11754, 1], [11567, 4], [11751, 1], [11736, 1]] },
  { item: 11622, req: 50, mats: [[11754, 1], [11752, 1], [8424, 1], [11732, 1]] },
  { item: 11645, req: 50, mats: [[11754, 1], [11737, 1], [11951, 4], [11563, 4]] },
  { item: 11646, req: 50, mats: [[11754, 1], [11737, 1], [11951, 4], [11563, 4]] },
  { item: 11647, req: 50, mats: [[11754, 1], [11737, 1], [11951, 4], [11563, 4]] },
  { item: 11648, req: 50, mats: [[11754, 1], [11737, 1], [11951, 4], [11563, 4]] },
  { item: 11649, req: 50, mats: [[11754, 1], [11737, 1], [11951, 4], [11563, 4]] },
  { item: 18330, req: 54, mats: [[18333, 1], [18335, 1], [14344, 4], [12753, 2]] },
  { item: 18329, req: 54, mats: [[18332, 1], [18335, 1], [14344, 2], [12938, 2]] },
  { item: 18331, req: 54, mats: [[18334, 1], [18335, 1], [14344, 2], [12735, 1]] },
];

// 未开放内容：依赖未开放副本掉落材料的配方一律过滤（附魔与物品强化都适用）。
// 副本开放后把对应条目的 open 改成 true 即可放开，不需要改其它代码。
// 材料 ID 取自客户端 ItemSparse：MC = 炽热之核 / 熔岩之核 / 熔岩之核兽皮（Core Leather，熔火犬剥皮）；
// BWL = 源质矿石 / 逐风者禁锢之颅；AQ = 其拉领主徽记类与黑曜石碎片、神像；
// Naxx = 冰冻符文 / 埃提耶什碎片。
const UNAVAILABLE_CONTENT = [
  { raid: "熔火之心（MC）", open: false, reagents: [17010, 17011, 17012] },
  { raid: "黑翼之巢（BWL）", open: false, reagents: [18562, 18563, 18564] },
  { raid: "安其拉（AQ20/AQ40）", open: false, reagents: [20874, 20879, 20888, 20889, 20890, 20891, 20892, 20893, 22203] },
  { raid: "纳克萨玛斯（Naxx）", open: false, reagents: [22682, 22733, 22734] },
];

const UNAVAILABLE_REAGENTS = new Map();
for (const entry of UNAVAILABLE_CONTENT) {
  if (entry.open === true) continue;
  for (const reagentId of entry.reagents) UNAVAILABLE_REAGENTS.set(Number(reagentId), entry.raid);
}

/** 材料里出现未开放副本掉落时返回 { raid, reagent }，否则 null */
function blockedByUnavailable(mats) {
  for (const [reagentId] of mats) {
    const raid = UNAVAILABLE_REAGENTS.get(Number(reagentId));
    if (raid) return { raid, reagent: Number(reagentId) };
  }
  return null;
}

const SLOT_ORDER = [
  "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "SHIRT", "TABARD", "WRIST", "HANDS",
  "WAIST", "LEGS", "FEET", "FINGER1", "FINGER2", "TRINKET1", "TRINKET2",
  "MAINHAND", "OFFHAND", "SHIELD", "HOLDABLE", "RELIC",
];

// InventoryType -> 插件部位码（位掩码按 1 << InventoryType 编码）
// 14 = 盾牌、23 = 副手物品（held in off-hand），与可附魔的副手武器分开归类，
// 否则角色页副手格会把武器附魔和盾牌附魔混在一起。
const INV_TYPE_SLOT = {
  1: "HEAD",
  2: "NECK",
  3: "SHOULDER",
  4: "SHIRT",
  5: "CHEST",
  6: "WAIST",
  7: "LEGS",
  8: "FEET",
  9: "WRIST",
  10: "HANDS",
  11: "FINGER",
  12: "TRINKET",
  13: "MAINHAND",
  14: "SHIELD",
  15: null, // 远程武器：协议无对应部位
  16: "BACK",
  17: "MAINHAND",
  19: "TABARD",
  20: "CHEST",
  21: "MAINHAND",
  22: "OFFHAND",
  23: "HOLDABLE",
};

// ItemSubClass（武器）：位掩码按 1 << SubClassID 编码
const WEAPON_1H = new Set([0, 4, 7, 13, 15]); // 单手斧 / 单手锤 / 单手剑 / 拳套 / 匕首
const WEAPON_2H = new Set([1, 5, 6, 8, 10, 17]); // 双手斧 / 双手锤 / 长柄 / 双手剑 / 法杖 / 长矛
const ARMOR_SUBCLASS_BUCKLER = 5;
const ARMOR_SUBCLASS_SHIELD = 6;
const ITEM_CLASS_WEAPON = 2;
const ITEM_CLASS_ARMOR = 4;

function parseArgs(argv) {
  const opts = { build: DEFAULT_BUILD, refresh: false };
  for (const arg of argv.slice(2)) {
    if (arg === "--refresh") opts.refresh = true;
    else if (arg.startsWith("--build=")) opts.build = arg.slice("--build=".length);
    else if (arg === "--help" || arg === "-h") {
      console.log("用法: node scripts/gen-enchant-data.mjs [--refresh] [--build=X.Y.Z.N]");
      process.exit(0);
    } else {
      throw new Error(`未知参数: ${arg}`);
    }
  }
  return opts;
}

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
        } else {
          quoted = false;
        }
      } else {
        field += c;
      }
    } else if (c === '"') {
      quoted = true;
    } else if (c === ",") {
      row.push(field);
      field = "";
    } else if (c === "\n") {
      row.push(field);
      field = "";
      rows.push(row);
      row = [];
    } else if (c !== "\r") {
      field += c;
    }
  }
  if (field !== "" || row.length > 0) {
    row.push(field);
    rows.push(row);
  }
  const header = rows.shift();
  const out = [];
  for (const cells of rows) {
    if (cells.length === 1 && cells[0] === "") continue;
    const obj = {};
    for (let i = 0; i < header.length; i++) obj[header[i]] = cells[i] ?? "";
    out.push(obj);
  }
  return out;
}

async function loadTable(table, build, refresh) {
  const cacheFile = path.join(CACHE_DIR, `${table}.${build}.csv`);
  if (!refresh && fs.existsSync(cacheFile) && fs.statSync(cacheFile).size > 0) {
    return parseCsv(fs.readFileSync(cacheFile, "utf8"));
  }
  const url = `https://wago.tools/db2/${table}/csv?build=${build}`;
  console.log(`下载 ${table} … ${url}`);
  const res = await fetch(url);
  if (!res.ok) throw new Error(`下载 ${table} 失败：HTTP ${res.status}（build ${build} 是否存在？）`);
  const text = await res.text();
  fs.mkdirSync(CACHE_DIR, { recursive: true });
  fs.writeFileSync(cacheFile, text, "utf8");
  console.log(`  缓存 ${path.relative(REPO_ROOT, cacheFile)}（${text.length} 字节）`);
  return parseCsv(text);
}

function bitIndexes(mask) {
  const out = [];
  let m = mask;
  let i = 0;
  while (m > 0 && i < 31) {
    if (m % 2 === 1) out.push(i);
    m = Math.floor(m / 2);
    i++;
  }
  return out;
}

function decodeSlots(equipped) {
  const slots = [];
  const seen = new Set();
  const add = (code) => {
    if (code && !seen.has(code)) {
      seen.add(code);
      slots.push(code);
    }
  };
  if (!equipped) return { slots, twoHandOnly: false };

  const cls = Number(equipped.EquippedItemClass || 0);
  const invTypes = Number(equipped.EquippedItemInvTypes || 0);
  const subclasses = Number(equipped.EquippedItemSubclass || 0);

  if (cls === ITEM_CLASS_WEAPON) {
    const bits = bitIndexes(subclasses);
    const oneHand = bits.some((b) => WEAPON_1H.has(b));
    const twoHand = bits.some((b) => WEAPON_2H.has(b));
    if (!oneHand && !twoHand) {
      add("RELIC"); // 远程/圣物武器（弓枪弩等）：角色页签第三武器格
      return { slots, twoHandOnly: false };
    }
    add("MAINHAND");
    if (oneHand) add("OFFHAND");
    return { slots, twoHandOnly: twoHand && !oneHand };
  }

  if (cls === ITEM_CLASS_ARMOR) {
    if (invTypes > 0) {
      for (const bit of bitIndexes(invTypes)) {
        const code = INV_TYPE_SLOT[bit];
        if (code === "FINGER") {
          add("FINGER1");
          add("FINGER2");
        } else if (code === "TRINKET") {
          add("TRINKET1");
          add("TRINKET2");
        } else if (code) {
          add(code);
        }
      }
    } else if (Math.floor(subclasses / 2 ** ARMOR_SUBCLASS_SHIELD) % 2 === 1
      || Math.floor(subclasses / 2 ** ARMOR_SUBCLASS_BUCKLER) % 2 === 1) {
      add("SHIELD"); // 盾牌/小盾：部位掩码为 0，只能靠子类判断
    }
  }

  return { slots, twoHandOnly: false };
}

function readReagents(row) {
  if (!row) return [];
  const byItem = new Map();
  for (let i = 0; i < 8; i++) {
    const itemId = Number(row[`Reagent_${i}`] || 0);
    const count = Number(row[`ReagentCount_${i}`] || 0);
    if (itemId > 0 && count > 0) byItem.set(itemId, (byItem.get(itemId) || 0) + count);
  }
  return [...byItem.entries()].sort((a, b) => a[0] - b[0]);
}

// 属性代码（只存代码与数值，名称由插件翻译）
const STAT_KEYS = ["STR", "AGI", "INT", "STA", "SPI", "AP", "SP", "HEAL", "CRIT", "HIT", "HASTE", "DEF", "DODGE", "PARRY", "BLOCK", "ARMOR", "RESIST"];

// SpellItemEnchantment.Effect = 5（ITEM_MOD）的 EffectArg → 属性
const ITEM_MOD_STAT = {
  3: "AGI", 4: "STR", 5: "INT", 6: "SPI", 7: "STA",
  12: "DEF", 13: "DODGE", 15: "BLOCK",
  31: "HIT", 32: "CRIT", 36: "HASTE", 38: "AP",
  41: "HEAL", 45: "SP", 51: "RESIST",
  84: "SP", 85: "SP", 86: "SP", 89: "SP", 119: "SP", 121: "SP",
};

// Effect = 3（附魔法术）→ SpellEffect.ApplyAura 的光环类型 → 属性
const AURA_STAT = {
  29: (misc) => {
    if (misc === -1) return ["STR", "AGI", "INT", "STA", "SPI"]; // All Stats
    const map = { 0: "STR", 1: "AGI", 2: "STA", 3: "INT", 4: "SPI" };
    return map[misc] ? [map[misc]] : [];
  },
  13: () => ["SP"],
  22: () => ["RESIST"],
  30: (misc) => (misc === 95 ? ["DEF"] : []), // 防御技能；武器技能忽略
  49: () => ["DODGE"],
  51: () => ["BLOCK"],
  52: () => ["CRIT"],
  54: () => ["HIT"],
  55: () => ["SP", "HEAL"],
  57: () => ["CRIT"],
  65: () => ["HASTE"],
  99: () => ["AP"],
  124: () => ["AP"],
  135: () => ["HEAL"],
  674: () => ["ARMOR"],
};

function decodeStats(row, effectsBySpell) {
  const stats = {};
  const add = (code, value) => {
    if (code && value > 0) stats[code] = (stats[code] || 0) + value;
  };
  for (let i = 0; i < 3; i++) {
    const type = Number(row[`Effect_${i}`] || 0);
    const arg = Number(row[`EffectArg_${i}`] || 0);
    const points = Number(row[`EffectPointsMin_${i}`] || 0);
    if (type === 4) {
      add("ARMOR", points);
      continue;
    }
    if (type === 5) {
      add(ITEM_MOD_STAT[arg], points);
      continue;
    }
    if (type !== 3 || arg <= 0) continue;
    for (const effect of effectsBySpell.get(String(arg)) || []) {
      if (String(effect.Effect) !== "6") continue;
      const aura = Number(effect.EffectAura || 0);
      const misc = Number(effect.EffectMiscValue_0 || 0);
      const value = Number(effect.EffectBasePointsF || 0);
      const decoder = AURA_STAT[aura];
      if (!decoder) continue;
      for (const code of decoder(misc)) add(code, value);
    }
  }
  return stats;
}

function luaStats(stats) {
  const parts = STAT_KEYS.filter((key) => stats[key] > 0).map((key) => `${key} = ${stats[key]}`);
  return parts.length ? `{ ${parts.join(", ")} }` : null;
}

// ---------------------------------------------------------------- 效果说明文本
//
// 附魔配方法术的客户端说明（C_Spell.GetSpellDescription）是「把某材料附加到某个部位」这类
// 配方文案，不能拿来当效果。这里直接按 SpellItemEnchantment.Effect / EffectArg / EffectPointsMin
// 以及它们引用的 SpellEffect 行推导效果文本，例如「+5 武器伤害」「耐力+8」「击中时可能：…」。

// SpellItemEnchantment.Effect 取值
const ENCHANT_EFFECT_DAMAGE = 2; // 附加武器伤害
const ENCHANT_EFFECT_ARMOR = 4; // 附加护甲
const ENCHANT_EFFECT_ITEM_MOD = 5; // 属性
const ENCHANT_EFFECT_PROC = 1; // 击中时可能触发（EffectArg = 法术 ID）
const ENCHANT_EFFECT_EQUIP = 3; // 装备后生效（EffectArg = 法术 ID）
const ENCHANT_EFFECT_USE = 7; // 使用后生效（EffectArg = 法术 ID）

// SpellEffect.Effect 取值
const SPELL_EFFECT_APPLY_AURA = 6;
const SPELL_EFFECT_SCHOOL_DAMAGE = 2;
const SPELL_EFFECT_HEAL = 10;
const SPELL_EFFECT_HEALTH_LEECH = 9;
const SPELL_EFFECT_TRIGGER_SPELL = 64;

// SpellEffect.EffectAura 取值
const AURA_PROC_TRIGGER_SPELL = 42;

// 法力回复的 ItemMod 与「每 5 秒」写法不同，单独处理
const ITEM_MOD_MANA_REGEN = 43;

const ITEM_MOD_TEXT = {
  3: "敏捷", 4: "力量", 5: "智力", 6: "精神", 7: "耐力",
  12: "防御", 13: "躲闪", 15: "格挡", 31: "命中", 32: "暴击", 36: "急速",
  38: "攻击强度", 41: "治疗", 42: "法术伤害", 45: "法术强度",
  51: "火焰抗性", 114: "剥皮技能",
  84: "神圣法术强度", 85: "火焰法术强度", 86: "自然法术强度", 89: "奥术法术强度",
  119: "法术强度", 121: "法术强度",
};

// 法术系别掩码（SpellEffect.EffectMiscValue_0 里的取值）
const SCHOOL_TEXT = { 1: "物理", 2: "神圣", 4: "火焰", 8: "自然", 16: "冰霜", 32: "暗影", 64: "奥术" };

// EffectAura = 29（属性）的 EffectMiscValue_0
const AURA_STAT_TEXT = { 0: "力量", 1: "敏捷", 2: "耐力", 3: "智力", 4: "精神" };

// EffectAura = 30（技能）的 EffectMiscValue_0
const AURA_SKILL_TEXT = {
  43: "单手剑技能", 44: "单手斧技能", 45: "拳套技能", 46: "匕首技能", 54: "单手锤技能",
  55: "双手剑技能", 95: "防御技能", 136: "长柄武器技能", 160: "双手锤技能", 173: "法杖技能",
  176: "投掷武器技能", 182: "采药技能", 186: "采矿技能", 226: "弓技能", 228: "弩技能",
  229: "枪械技能", 356: "钓鱼技能", 393: "剥皮技能",
};

// EffectAura = 59（对特定类型目标增伤）的 EffectMiscValue_0
const AURA_TARGET_TEXT = { 1: "野兽", 8: "元素" };

const roundText = (value) => String(Math.round(Number(value) || 0));

/** 增减都能读的写法：正值「力量+5」，负值「移动速度降低30%」 */
function deltaText(label, value, unit = "") {
  const n = Math.round(Number(value) || 0);
  return n < 0 ? `${label}降低${Math.abs(n)}${unit}` : `${label}+${n}${unit}`;
}

function schoolText(misc) {
  if (misc === 126 || misc === 127) return "法术";
  return SCHOOL_TEXT[misc] || "";
}

/** 单条 SpellEffect 行（不含触发类光环）→ 效果片段，无法识别返回 null */
function spellEffectText(effect) {
  const type = Number(effect.Effect || 0);
  const base = Number(effect.EffectBasePointsF || 0);
  const misc = Number(effect.EffectMiscValue_0 || 0);
  if (type === SPELL_EFFECT_SCHOOL_DAMAGE) {
    return `造成${roundText(base)}点${SCHOOL_TEXT[misc] || ""}伤害`;
  }
  if (type === SPELL_EFFECT_HEAL) return `回复${roundText(base)}点生命值`;
  if (type === SPELL_EFFECT_HEALTH_LEECH) return `吸取${roundText(base)}点生命值`;
  if (type !== SPELL_EFFECT_APPLY_AURA) return null;

  const aura = Number(effect.EffectAura || 0);
  switch (aura) {
    case 10: return deltaText("威胁值", base, "%");
    case 12: return "使目标昏迷";
    case 13: return deltaText(`${schoolText(misc)}伤害`, base);
    case 15:
    case 43: return `对攻击者造成${roundText(base)}点伤害`;
    case 22:
      return deltaText(`${misc === 126 || misc === 127 ? "全抗性" : `${SCHOOL_TEXT[misc] || ""}抗性`}`, base);
    case 29:
      return misc === -1 ? deltaText("全属性", base) : deltaText(AURA_STAT_TEXT[misc] || "属性", base);
    case 30: return deltaText(AURA_SKILL_TEXT[misc] || "技能", base);
    case 31:
    case 33: return deltaText("移动速度", base, "%");
    case 49: return deltaText("躲闪", base, "%");
    case 51: return deltaText("格挡", base, "%");
    case 52:
    case 57:
    case 290: return deltaText("暴击", base, "%");
    case 54: return deltaText("命中", base, "%");
    case 55: return deltaText("法术强度", base);
    case 59: return deltaText(`对${AURA_TARGET_TEXT[misc] || "特定"}目标伤害`, base);
    case 65: return deltaText("急速", base, "%");
    case 69: return `吸收${roundText(base)}点伤害`;
    case 77: return "免疫缴械";
    case 85: return `每5秒回复${roundText(base)}点法力值`;
    case 99:
    case 124: return deltaText("攻击强度", base);
    case 130: return deltaText("坐骑移动速度", base, "%");
    case 135: return deltaText("治疗", base);
    case 154: return deltaText("潜行等级", base);
    case 319: return deltaText("攻击速度", base, "%");
    case 674: return deltaText("护甲", base);
    default: return null;
  }
}

/**
 * 法术的实际效果片段。
 * 光环 42（触发型）会跟随 EffectTriggerSpell 继续解析，并把结果标记成 proc。
 */
function spellEffectsText(spellId, effectsBySpell, depth = 0) {
  const parts = [];
  let proc = false;
  const rows = effectsBySpell.get(String(spellId)) || [];
  const sorted = rows.slice().sort((a, b) => Number(a.EffectIndex || 0) - Number(b.EffectIndex || 0));
  for (const effect of sorted) {
    if (Number(effect.EffectAura || 0) === AURA_PROC_TRIGGER_SPELL) {
      proc = true;
      const trigger = Number(effect.EffectTriggerSpell || 0);
      if (trigger > 0 && trigger !== Number(spellId) && depth < 2) {
        const sub = spellEffectsText(trigger, effectsBySpell, depth + 1);
        for (const part of sub.parts) parts.push(part);
      }
      continue;
    }
    if (Number(effect.Effect || 0) === SPELL_EFFECT_TRIGGER_SPELL && Number(effect.EffectTriggerSpell || 0) > 0) {
      const trigger = Number(effect.EffectTriggerSpell);
      if (depth < 2) {
        const sub = spellEffectsText(trigger, effectsBySpell, depth + 1);
        for (const part of sub.parts) parts.push(part);
      }
      continue;
    }
    const text = spellEffectText(effect);
    if (text) parts.push(text);
  }
  return { parts, proc };
}

/** 效果文本去重（同一条目常有多个配方指向同一触发法术） */
function joinUnique(parts, sep) {
  const seen = new Set();
  const out = [];
  for (const part of parts) {
    if (!part || seen.has(part)) continue;
    seen.add(part);
    out.push(part);
  }
  return out.join(sep);
}

/**
 * 一条附魔 / 物品强化的效果说明。
 * 返回 null 表示客户端数据里确实没有可用的结构化效果（调用方给兜底文案）。
 */
function effectText(row, effectsBySpell) {
  if (!row) return null;
  const parts = [];
  const kinds = new Set();
  for (let i = 0; i < 3; i++) {
    const type = Number(row[`Effect_${i}`] || 0);
    const arg = Number(row[`EffectArg_${i}`] || 0);
    const points = Number(row[`EffectPointsMin_${i}`] || 0);
    if (type === ENCHANT_EFFECT_DAMAGE) {
      parts.push(`+${roundText(points)} 武器伤害`);
      continue;
    }
    if (type === ENCHANT_EFFECT_ARMOR) {
      parts.push(`护甲+${roundText(points)}`);
      continue;
    }
    if (type === ENCHANT_EFFECT_ITEM_MOD) {
      if (arg === ITEM_MOD_MANA_REGEN) parts.push(`每5秒回复${roundText(points)}点法力值`);
      else if (ITEM_MOD_TEXT[arg]) parts.push(`${ITEM_MOD_TEXT[arg]}+${roundText(points)}`);
      continue;
    }
    if (!(type === ENCHANT_EFFECT_PROC || type === ENCHANT_EFFECT_EQUIP || type === ENCHANT_EFFECT_USE) || !arg) continue;
    kinds.add(type);
    const { parts: sub, proc } = spellEffectsText(arg, effectsBySpell);
    const text = joinUnique(sub, "，");
    if (!text) continue;
    if (type === ENCHANT_EFFECT_USE) parts.push(`使用：${text}`);
    else if (type === ENCHANT_EFFECT_PROC || proc) parts.push(`击中时可能：${text}`);
    else parts.push(text);
  }
  const text = joinUnique(parts, "；");
  if (text) return text;
  const named = String(row.Name_lang || "");
  const hp = named.match(/^HP \+(\d+)$/i);
  if (hp) return `生命值+${hp[1]}`;
  const mana = named.match(/^Mana \+(\d+)$/i);
  if (mana) return `法力值+${mana[1]}`;
  // 引用了法术但一条都解析不出来：按效果类别给出结构化兜底，绝不能退回配方/材料文案
  if (kinds.has(ENCHANT_EFFECT_PROC)) return "攻击时可能触发额外效果";
  if (kinds.has(ENCHANT_EFFECT_USE)) return "使用后获得额外强化效果";
  if (kinds.has(ENCHANT_EFFECT_EQUIP)) return "装备后获得额外强化效果";
  return null;
}

/** Lua 字符串（只处理本项目数据里出现的字符） */
function luaText(text) {
  return `"${text.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
}

function luaSlots(slots) {
  return `{ ${slots.map((s) => `"${s}"`).join(", ")} }`;
}

function luaMats(mats) {
  if (!mats.length) return null;
  return `{ ${mats.map(([id, count]) => `{ ${id}, ${count} }`).join(", ")} }`;
}

function sortSlots(slots) {
  return slots.slice().sort((a, b) => SLOT_ORDER.indexOf(a) - SLOT_ORDER.indexOf(b));
}

async function main() {
  const opts = parseArgs(process.argv);
  const build = opts.build;

  const [sie, effects, equippedItems, reagents, skillAbilities, itemEffects, itemXItemEffects, itemSparse] = await Promise.all(
    TABLES.map((t) => loadTable(t, build, opts.refresh))
  );

  const enchantById = new Map(sie.map((r) => [r.ID, r]));
  const equippedBySpell = new Map(equippedItems.map((r) => [r.SpellID, r]));
  const reagentsBySpell = new Map(reagents.map((r) => [r.SpellID, r]));
  const effectsBySpell = new Map();
  for (const row of effects) {
    const spellId = String(row.SpellID || row.Spell || 0);
    if (!effectsBySpell.has(spellId)) effectsBySpell.set(spellId, []);
    effectsBySpell.get(spellId).push(row);
  }

  // 法术 -> 附魔 ID：法术效果 53（ENCHANT_ITEM）的 EffectMiscValue_0 即 SpellItemEnchantment.ID
  const enchantBySpell = new Map();
  for (const row of effects) {
    if (row.Effect !== "53") continue;
    const enchantId = Number(row.EffectMiscValue_0 || 0);
    if (enchantId > 0 && !enchantBySpell.has(row.SpellID)) {
      enchantBySpell.set(row.SpellID, enchantId);
    }
  }

  // 所需技能：SkillLineAbility 的 Trivial 值在本服数据里超出 300（如十字军 320/360），
  // 不再可信。改用「学会该配方的配方物品」的 RequiredSkillRank（经典值，十字军 = 300）。
  const requiredSkillByItem = new Map();
  for (const row of itemSparse) {
    const rank = Number(row.RequiredSkillRank || 0);
    if (rank <= 0) continue;
    requiredSkillByItem.set(row.ID, { skill: Number(row.RequiredSkill || 0), rank });
  }
  // 客户端 ItemSparse 里真实存在的物品（有名称）：产物/材料缺行的都是数据残留，玩家拿不到也做不出
  const namedItems = new Set(
    itemSparse.filter((row) => String(row.Display_lang || "").trim() !== "").map((row) => Number(row.ID))
  );
  // 绑定 / 不可交易物品：ItemSparse.Bonding ≠ 0（1 拾取绑定 / 2 装备绑定 / 3 使用绑定 / 4 任务物品）
  // 这类材料不可能出现在拍卖行，行情「无报价」是常态而不是取价失败，界面要区分开
  const boundItems = new Set(
    itemSparse.filter((row) => Number(row.Bonding || 0) !== 0).map((row) => Number(row.ID))
  );
  const itemEffectById = new Map(itemEffects.map((r) => [r.ID, r]));
  const itemsByLearnedSpell = new Map();
  for (const link of itemXItemEffects) {
    const effect = itemEffectById.get(link.ItemEffectID);
    if (!effect) continue;
    if (!itemsByLearnedSpell.has(effect.SpellID)) itemsByLearnedSpell.set(effect.SpellID, new Set());
    itemsByLearnedSpell.get(effect.SpellID).add(link.ItemID);
  }

  function formulaRequiredSkill(spellId, skillLine) {
    let best = 0;
    for (const itemId of itemsByLearnedSpell.get(String(spellId)) || []) {
      const info = requiredSkillByItem.get(itemId);
      if (!info || info.skill !== skillLine) continue;
      if (!best || info.rank < best) best = info.rank;
    }
    return best;
  }

  // 技能点数统一为「所需技能」，超过本服上限 300 的一律截到 300
  function normalizeSkill(low, high, required) {
    const cap = 300;
    let value = Number(required || 0);
    if (!(value > 0)) value = Number(low || 0) > 0 ? Number(low) : Number(high || 0);
    if (value > cap) value = cap;
    return value > 0 ? [value, value] : null;
  }

  // 附魔配方：技能线 333 的法术，且能反查到附魔 ID
  const recipeBySpell = new Map();
  for (const row of skillAbilities) {
    if (Number(row.SkillLine) !== ENCHANTING_SKILL_LINE) continue;
    const spellId = Number(row.Spell);
    const enchantId = enchantBySpell.get(row.Spell);
    if (!enchantId || !enchantById.has(String(enchantId))) continue;
    if (!recipeBySpell.has(spellId)) {
      recipeBySpell.set(spellId, {
        spellId,
        enchantId,
        skill: [Number(row.TrivialSkillLineRankLow || 0), Number(row.TrivialSkillLineRankHigh || 0)],
        required: formulaRequiredSkill(spellId, ENCHANTING_SKILL_LINE),
      });
    }
  }

  const byId = new Map(); // enchantId -> { slots:Set, recipes:Map(slot -> {spell,mats,skill,twoHand}) }
  const skipped = [];
  const skillAnomalies = [];
  const filteredEnchants = [];
  const filteredUnavailable = [];

  for (const recipe of recipeBySpell.values()) {
    const mats = readReagents(reagentsBySpell.get(String(recipe.spellId)));
    // 未开放副本：材料依赖未开放团本掉落的配方先过滤（如 MC 未开 → 熔火护甲片链条）
    const blocked = blockedByUnavailable(mats);
    if (blocked) {
      filteredUnavailable.push({ kind: "附魔", id: recipe.enchantId, spell: recipe.spellId, ...blocked });
      continue;
    }
    // 可做性：所有材料都必须在客户端 ItemSparse 里（有名称），否则玩家做不出（如 7645 的 234010/234011）。
    // 配方物品缺失不作为判据：本服大量真实配方（7646/7647 的 233998/233999 等）的配方物品不在 ItemSparse。
    const missMats = mats.filter(([reagentId]) => !namedItems.has(Number(reagentId))).map(([reagentId]) => reagentId);
    if (!mats.length || missMats.length) {
      filteredEnchants.push({ spell: recipe.spellId, enchant: recipe.enchantId, missing: missMats });
      continue;
    }
    const { slots, twoHandOnly } = decodeSlots(equippedBySpell.get(String(recipe.spellId)));
    if (!slots.length) {
      skipped.push(recipe.spellId);
      continue;
    }
    const entry = byId.get(recipe.enchantId) || { slots: new Set(), recipes: new Map() };

    let skill = null;
    const [low, high] = recipe.skill;
    if (low > 0 || high > 0) {
      if (low > 0 && high > 0 && low > high) skillAnomalies.push(`${recipe.spellId}:${low}>${high}`);
    }
    skill = normalizeSkill(low, high, recipe.required);
    const data = {
      spell: recipe.spellId,
      mats,
      skill,
      twoHand: twoHandOnly,
    };

    for (const slot of slots) {
      entry.slots.add(slot);
      const existing = entry.recipes.get(slot);
      // 同一附魔同一部位可能有多个配方（如双手/单手武器）：优先保留通用（非双手）配方
      if (!existing || (existing.twoHand && !data.twoHand)) {
        entry.recipes.set(slot, data);
      }
    }
    byId.set(recipe.enchantId, entry);
  }

  if (byId.size === 0) throw new Error("没有生成任何附魔数据，检查 build 是否匹配");

  // 物品强化：护甲片 / 马刺 / 瞄准镜等永久强化
  // 数据链：产物物品 → 使用法术（效果 53，见 ITEM_ENHANCEMENT_EFFECTS）→ 附魔 ID；部位取使用法术的 SpellEquippedItems；
  // 材料取「制造该物品的配方」的 SpellReagents；技能取制造配方的 SkillLineAbility。
  const useEnchantBySpell = new Map();
  for (const row of effects) {
    if (!ITEM_ENHANCEMENT_EFFECTS.has(Number(row.Effect))) continue;
    const enchantId = Number(row.EffectMiscValue_0 || 0);
    if (enchantId > 0 && !useEnchantBySpell.has(row.SpellID)) {
      useEnchantBySpell.set(row.SpellID, enchantId);
    }
  }
  const useSpellsByItem = new Map();
  for (const link of itemXItemEffects) {
    const effect = itemEffectById.get(link.ItemEffectID);
    if (!effect) continue;
    if (!useSpellsByItem.has(link.ItemID)) useSpellsByItem.set(link.ItemID, []);
    useSpellsByItem.get(link.ItemID).push(effect.SpellID);
  }
  const skillBySpell = new Map(skillAbilities.map((r) => [r.Spell, r]));
  const createSpellByItem = new Map();
  for (const row of effects) {
    if (row.Effect !== "24" || !row.EffectItemType) continue;
    const skill = skillBySpell.get(row.SpellID);
    if (!skill || !ITEM_ENHANCEMENT_SKILL_LINES.has(Number(skill.SkillLine))) continue;
    const candidate = {
      craft: Number(row.SpellID),
      skill: [Number(skill.TrivialSkillLineRankLow || 0), Number(skill.TrivialSkillLineRankHigh || 0)],
    };
    const existing = createSpellByItem.get(row.EffectItemType);
    if (!existing || candidate.skill[0] < existing.skill[0]) {
      createSpellByItem.set(row.EffectItemType, candidate);
    }
  }

  const itemById = new Map();
  const filteredItems = [];
  for (const [itemId, craft] of createSpellByItem) {
    let useSpell = null;
    let enchantId = null;
    for (const spell of useSpellsByItem.get(itemId) || []) {
      const found = useEnchantBySpell.get(spell);
      if (found) {
        useSpell = spell;
        enchantId = found;
        break;
      }
    }
    if (!enchantId) continue;
    const { slots } = decodeSlots(equippedBySpell.get(String(useSpell)));
    if (!slots.length) continue;
    // 可做性：产物物品和所有材料都必须在客户端 ItemSparse 里（有名称）。
    // 只有效果链路、产物/材料缺行的条目（如 233802/233803/235529）玩家学不到也做不出，直接过滤。
    const mats = readReagents(reagentsBySpell.get(String(craft.craft)));
    // 未开放副本：配方材料依赖未开放团本掉落（如 18251 熔火护甲片要 MC 的熔岩之核兽皮）
    const blocked = blockedByUnavailable(mats);
    if (blocked) {
      filteredUnavailable.push({ kind: "物品强化", id: Number(itemId), craft: craft.craft, ...blocked });
      continue;
    }
    const missing = [];
    if (!namedItems.has(Number(itemId))) missing.push(Number(itemId));
    for (const [reagentId] of mats) {
      if (!namedItems.has(Number(reagentId))) missing.push(Number(reagentId));
    }
    if (missing.length) {
      filteredItems.push({ item: Number(itemId), craft: craft.craft, missing });
      continue;
    }
    const productSkill = requiredSkillByItem.get(itemId);
    const required = productSkill && ITEM_ENHANCEMENT_SKILL_LINES.has(productSkill.skill) ? productSkill.rank : 0;
    itemById.set(Number(itemId), {
      item: Number(itemId),
      spell: Number(useSpell),
      ench: Number(enchantId),
      slots: new Set(slots),
      mats,
      skill: normalizeSkill(craft.skill[0], craft.skill[1], required),
      manual: false,
    });
  }
  for (const arcanum of ARCANUM_ITEMS) {
    const itemId = Number(arcanum.item);
    let useSpell = null;
    let enchantId = null;
    for (const spell of useSpellsByItem.get(String(itemId)) || useSpellsByItem.get(itemId) || []) {
      const found = useEnchantBySpell.get(spell) || useEnchantBySpell.get(String(spell));
      if (found) {
        useSpell = spell;
        enchantId = found;
        break;
      }
    }
    if (!enchantId) {
      console.log(`秘药 ${itemId} 没有永久附魔使用法术，跳过`);
      continue;
    }
    const { slots } = decodeSlots(equippedBySpell.get(String(useSpell)) || equippedBySpell.get(useSpell));
    if (!slots.length) {
      console.log(`秘药 ${itemId} 没有可附部位，跳过`);
      continue;
    }
    const mats = (arcanum.mats || []).map(([id, n]) => [Number(id), Number(n)]);
    const missing = [];
    if (!namedItems.has(itemId)) missing.push(itemId);
    for (const [reagentId] of mats) {
      if (!namedItems.has(Number(reagentId))) missing.push(Number(reagentId));
    }
    if (missing.length) {
      filteredItems.push({ item: itemId, craft: useSpell, missing });
      continue;
    }
    itemById.set(itemId, {
      item: itemId,
      spell: Number(useSpell),
      ench: Number(enchantId),
      slots: new Set(slots),
      mats,
      skill: null,
      req_level: Number(arcanum.req) || 0,
      manual: false,
    });
  }

  for (const manual of MANUAL_ITEM_ENHANCEMENTS) {
    itemById.set(Number(manual.item), {
      item: Number(manual.item),
      slots: new Set(manual.slots),
      mats: manual.mats || [],
      skill: manual.skill || null,
      ench: manual.ench || 0,
      manual: true,
    });
  }

  const itemBySlot = new Map(SLOT_ORDER.map((s) => [s, []]));
  const itemIds = [...itemById.keys()].sort((a, b) => a - b);
  for (const id of itemIds) {
    for (const slot of itemById.get(id).slots) itemBySlot.get(slot).push(id);
  }

  const bySlot = new Map(SLOT_ORDER.map((s) => [s, []]));
  const ids = [...byId.keys()].sort((a, b) => a - b);
  for (const id of ids) {
    for (const slot of byId.get(id).slots) bySlot.get(slot).push(id);
  }

  // 技能点数校对样本：应分别为 300 / 300 / 250 / 265
  const skillChecks = [
    [20034, "十字军"],
    [20025, "强效属性"],
    [13947, "骑术"],
    [13898, "烈焰"],
    [20011, "强效耐力"],
  ].map(([spellId, label]) => {
    const r = recipeBySpell.get(spellId);
    const skill = r ? normalizeSkill(r.skill[0], r.skill[1], r.required) : null;
    return `${label}=${skill ? skill[0] : "?"}`;
  });
  let overCap = 0;
  for (const entry of byId.values()) {
    for (const r of entry.recipes.values()) {
      if (r.skill && r.skill[1] > 300) overCap++;
    }
  }

  const lines = [];
  lines.push("--[[ 附魔静态数据（自动生成，勿手改）");
  lines.push(`  来源：wago.tools DB2 导出 · build ${build}（wowf = 《魔兽世界：无限》Forever 客户端）`);
  lines.push(`  生成：${new Date().toISOString().slice(0, 10)} · 生成器：scripts/gen-enchant-data.mjs`);
  lines.push(`  规模：${byId.size} 条附魔 / ${recipeBySpell.size - filteredEnchants.length} 条附魔配方（技能线 ${ENCHANTING_SKILL_LINE} = 附魔）· ${itemById.size} 条物品强化`);
  lines.push("");
  lines.push("  字段：");
  lines.push("    byId[id].slots            可附部位（协议部位码）");
  lines.push("    byId[id].recipes[slot].spell  附魔配方法术 ID：名称与图标运行时用 C_Spell.GetSpellInfo 取");
  lines.push("    byId[id].recipes[slot].w      仅双手武器配方为 \"2H\"（该附魔只能作用于双手武器）");
  lines.push("    byId[id].recipes[slot].mats   材料 { {物品ID, 数量}, ... }（按物品 ID 升序；nil = 无数据）");
  lines.push("    byId[id].recipes[slot].skill  所需技能 { 值, 值 }（配方物品 RequiredSkillRank；缺失时回退平凡下限，上限 300）");
  lines.push("    byId[id].stats            属性加成 { 代码 = 数值 }：STR/AGI/INT/STA/SPI/AP/SP/HEAL/CRIT/HIT/HASTE/DEF/DODGE/PARRY/BLOCK/ARMOR/RESIST");
  lines.push("    byId[id].eff              效果说明（中文）：由 SpellItemEnchantment 效果字段与其引用的 SpellEffect 行推导，如「+5 武器伤害」「耐力+8」");
  lines.push("    bySlot[slot]              该部位可附的附魔 ID 数组（升序）");
  lines.push("    items[id]                 物品强化（护甲片/马刺/瞄准镜等永久效果）：slots 部位、spell 使用法术、ench 附魔 ID、mats 材料、skill 所需技能、stats 属性、eff 效果说明");
  lines.push("    items[id].manual           true = 生成器内手工补录（其余均由客户端配方数据推导）");
  lines.push("    itemBySlot[slot]          该部位可用的物品强化 ID 数组（升序）");
  lines.push("    bound_mats[id]            true = 材料绑定/不可交易（ItemSparse.Bonding ≠ 0，拍卖行必然无货）");
  lines.push("]]");
  lines.push("");
  lines.push("WGA = WGA or {}");
  lines.push("WGA.ENCHANT_DATA = {");
  lines.push(`  build = "${build}",`);
  lines.push(`  generated = "${new Date().toISOString().slice(0, 10)}",`);
  lines.push("  schema = 2,");
  lines.push(`  skill_line = ${ENCHANTING_SKILL_LINE},`);
  lines.push("  byId = {");
  let withStats = 0;
  let withEffect = 0;
  for (const id of ids) {
    const entry = byId.get(id);
    const slots = sortSlots([...entry.slots]);
    const enchantRow = enchantById.get(String(id)) || {};
    const stats = decodeStats(enchantRow, effectsBySpell);
    const statsLua = luaStats(stats);
    if (statsLua) withStats++;
    const effect = effectText(enchantRow, effectsBySpell);
    if (effect) withEffect++;
    const parts = [`slots = ${luaSlots(slots)}`];
    if (effect) parts.push(`eff = ${luaText(effect)}`);
    if (statsLua) parts.push(`stats = ${statsLua}`);
    const recipeLines = [];
    for (const slot of slots) {
      const r = entry.recipes.get(slot);
      if (!r) continue;
      const fields = [`spell = ${r.spell}`];
      if (r.twoHand) fields.push('w = "2H"');
      const mats = luaMats(r.mats);
      if (mats) fields.push(`mats = ${mats}`);
      if (r.skill) fields.push(`skill = { ${r.skill[0]}, ${r.skill[1]} }`);
      recipeLines.push(`        ${slot} = { ${fields.join(", ")} },`);
    }
    lines.push(`    [${id}] = {`);
    lines.push(`      ${parts.join(", ")},`);
    lines.push("      recipes = {");
    for (const l of recipeLines) lines.push(l);
    lines.push("      },");
    lines.push("    },");
  }
  lines.push("  },");
  lines.push("  items = {");
  for (const id of itemIds) {
    const entry = itemById.get(id);
    const slots = sortSlots([...entry.slots]);
    const fields = [`slots = ${luaSlots(slots)}`];
    if (entry.spell) fields.push(`spell = ${entry.spell}`);
    if (entry.ench) fields.push(`ench = ${entry.ench}`);
    const mats = luaMats(entry.mats);
    if (mats) fields.push(`mats = ${mats}`);
    if (entry.skill) fields.push(`skill = { ${entry.skill[0]}, ${entry.skill[1]} }`);
    if (entry.req_level) fields.push(`req_level = ${entry.req_level}`);
    if (entry.ench) {
      const enchantRow = enchantById.get(String(entry.ench)) || {};
      const effect = effectText(enchantRow, effectsBySpell);
      if (effect) fields.push(`eff = ${luaText(effect)}`);
      const statsLua = luaStats(decodeStats(enchantRow, effectsBySpell));
      if (statsLua) fields.push(`stats = ${statsLua}`);
    }
    if (entry.manual) fields.push("manual = true");
    lines.push(`    [${id}] = { ${fields.join(", ")} },`);
  }
  lines.push("  },");
  lines.push("  bySlot = {");
  for (const slot of SLOT_ORDER) {
    const list = bySlot.get(slot);
    if (!list.length) continue;
    lines.push(`    ${slot} = { ${list.join(", ")} },`);
  }
  lines.push("  },");
  lines.push("  itemBySlot = {");
  for (const slot of SLOT_ORDER) {
    const list = itemBySlot.get(slot);
    if (!list.length) continue;
    lines.push(`    ${slot} = { ${list.join(", ")} },`);
  }
  lines.push("  },");
  // 数据里实际用到的绑定材料（拍卖行不会有货，界面按「材料绑定 · 不可交易」显示）
  const boundMats = new Set();
  for (const entry of byId.values()) {
    for (const r of entry.recipes.values()) {
      for (const [reagentId] of r.mats || []) if (boundItems.has(Number(reagentId))) boundMats.add(Number(reagentId));
    }
  }
  for (const entry of itemById.values()) {
    for (const [reagentId] of entry.mats || []) if (boundItems.has(Number(reagentId))) boundMats.add(Number(reagentId));
  }
  const boundList = [...boundMats].sort((a, b) => a - b);
  lines.push("  bound_mats = {");
  for (const id of boundList) lines.push(`    [${id}] = true,`);
  lines.push("  },");
  lines.push("}");
  lines.push("");

  fs.mkdirSync(path.dirname(OUT_FILE), { recursive: true });
  fs.writeFileSync(OUT_FILE, lines.join("\n"), "utf8");

  const sizeKb = (fs.statSync(OUT_FILE).size / 1024).toFixed(1);
  console.log("");
  console.log(`输出 ${path.relative(REPO_ROOT, OUT_FILE)}：${byId.size} 条附魔，${recipeBySpell.size - filteredEnchants.length} 条配方，${sizeKb} KB`);
  console.log(`带属性附魔：${withStats} 条；带效果说明：${withEffect} 条`);
  if (filteredEnchants.length) {
    console.log(`  过滤不可做附魔 ${filteredEnchants.length} 条（材料不在客户端 ItemSparse）：`
      + filteredEnchants.map((f) => `附魔 ${f.enchant}/法术 ${f.spell}（缺 ${f.missing.join("/") || "无材料"}）`).join("，"));
  }
  if (filteredUnavailable.length) {
    console.log(`  过滤未开放内容 ${filteredUnavailable.length} 条（依赖未开放副本材料）：`
      + filteredUnavailable.map((f) => `${f.kind} ${f.id}（${f.raid} 材料 ${f.reagent}）`).join("，"));
  }
  console.log(`物品强化：${itemById.size} 条（永久效果，锻造/制皮/工程配方推导，手工补录 ${MANUAL_ITEM_ENHANCEMENTS.length} 条；效果开关 ${[...ITEM_ENHANCEMENT_EFFECTS].join("/")}）`);
  if (filteredItems.length) {
    console.log(`  过滤不可做条目 ${filteredItems.length} 条（产物或材料不在客户端 ItemSparse）：`
      + filteredItems.map((f) => `${f.item}（缺 ${f.missing.join("/")}）`).join("，"));
  }
  console.log("物品强化部位：" + SLOT_ORDER.filter((s) => itemBySlot.get(s).length).map((s) => `${s}=${itemBySlot.get(s).length}`).join(" "));
  console.log("按部位：" + SLOT_ORDER.filter((s) => bySlot.get(s).length).map((s) => `${s}=${bySlot.get(s).length}`).join(" "));
  const multi = ids.filter((id) => byId.get(id).slots.size > 1).length;
  console.log(`多部位附魔：${multi} 条；无部位跳过配方：${skipped.length} 条；技能区间倒序：${skillAnomalies.length} 条`);
  console.log(`技能点数校对：${skillChecks.join(" ")}；超过 300 的配方：${overCap} 条`);
  console.log(`物品强化技能样本：秘银马刺=${(itemById.get(7969) || {}).skill ? itemById.get(7969).skill[0] : "?"}，中甲片=${(itemById.get(2313) || {}).skill ? itemById.get(2313).skill[0] : "?"}`);
  // 效果说明抽查：改解码逻辑后先看这几条对不对
  const effectSamples = [
    ["附魔武器-超强打击", effectText(enchantById.get("1897") || {}, effectsBySpell)],
    ["附魔胸甲-强效属性", effectText(enchantById.get("1891") || {}, effectsBySpell)],
    ["附魔武器-十字军", effectText(enchantById.get("1900") || {}, effectsBySpell)],
    ["中甲片", effectText(enchantById.get(String((itemById.get(2313) || {}).ench || 0)) || {}, effectsBySpell)],
  ];
  for (const [label, text] of effectSamples) console.log(`效果抽查：${label} = ${text || "（无）"}`);
  const itemsWithEffect = itemIds.filter((id) => effectText(enchantById.get(String(itemById.get(id).ench || 0)) || {}, effectsBySpell)).length;
  console.log(`物品强化带效果说明：${itemsWithEffect}/${itemIds.length} 条`);
  if (skillAnomalies.length) console.log("  倒序样例：" + skillAnomalies.slice(0, 5).join(", "));
  if (skipped.length) console.log("  跳过样例（远程武器/无部位）：" + skipped.slice(0, 5).join(", "));
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
