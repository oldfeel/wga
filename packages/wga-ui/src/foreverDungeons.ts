/** Forever 寻求组队·地下城目录（等级段对齐游戏内 LFG；翅膀合并） */

export type ForeverDungeon = {
  id: string;
  name: string;
  nameEn: string;
  level: string;
};

export const FOREVER_DUNGEONS: readonly ForeverDungeon[] = [
  { id: "ragefire-chasm", name: "怒焰裂谷", nameEn: "Ragefire Chasm", level: "13-18" },
  { id: "halls-of-thane", name: "领主大厅", nameEn: "Halls of Thane", level: "13-20" },
  { id: "ruins-of-lordaeron", name: "洛丹伦废墟", nameEn: "Ruins of Lordaeron", level: "15-22" },
  { id: "wailing-caverns", name: "哀嚎洞穴", nameEn: "Wailing Caverns", level: "15-24" },
  { id: "the-deadmines", name: "死亡矿井", nameEn: "The Deadmines", level: "17-26" },
  { id: "shadowfang-keep", name: "影牙城堡", nameEn: "Shadowfang Keep", level: "20-30" },
  { id: "blackfathom-deeps", name: "黑暗深渊", nameEn: "Blackfathom Deeps", level: "24-32" },
  { id: "the-stockade", name: "暴风城监狱", nameEn: "The Stockade", level: "24-32" },
  { id: "wetlands-excavation", name: "挖掘场", nameEn: "Wetlands Excavation", level: "26-33" },
  { id: "scarlet-monastery-graveyard", name: "血色·墓地", nameEn: "Scarlet Monastery - Graveyard", level: "30-38" },
  { id: "scarlet-monastery-library", name: "血色·图书馆", nameEn: "Scarlet Monastery - Library", level: "33-41" },
  { id: "scarlet-monastery-armory", name: "血色·军械库", nameEn: "Scarlet Monastery - Armory", level: "36-44" },
  { id: "scarlet-monastery-cathedral", name: "血色·大教堂", nameEn: "Scarlet Monastery - Cathedral", level: "38-46" },
  { id: "city-of-dalaran", name: "达拉然城", nameEn: "City of Dalaran", level: "28-35" },
  { id: "gnomeregan", name: "诺莫瑞根", nameEn: "Gnomeregan", level: "29-38" },
  { id: "razorfen-kraul", name: "剃刀沼泽", nameEn: "Razorfen Kraul", level: "29-38" },
  { id: "the-sunken-city", name: "沉没之城", nameEn: "The Sunken City", level: "35-42" },
  { id: "razorfen-downs", name: "剃刀高地", nameEn: "Razorfen Downs", level: "37-46" },
  { id: "crodok-hold", name: "克罗多克要塞", nameEn: "Crodok Hold", level: "40-47" },
  { id: "uldaman", name: "奥达曼", nameEn: "Uldaman", level: "41-51" },
  { id: "zul-farrak", name: "祖尔法拉克", nameEn: "Zul'Farrak", level: "44-54" },
  { id: "maraudon", name: "玛拉顿", nameEn: "Maraudon", level: "46-55" },
  { id: "alcaz-island-prison", name: "奥卡兹监狱", nameEn: "Alcaz Island Prison", level: "48-55" },
  { id: "sunken-temple", name: "沉没的神庙", nameEn: "Sunken Temple", level: "50-60" },
  { id: "blackrock-depths", name: "黑石深渊", nameEn: "Blackrock Depths", level: "52-60" },
  { id: "dire-maul", name: "厄运之槌", nameEn: "Dire Maul", level: "54-60" },
  { id: "blackthroat-keep", name: "黑喉要塞", nameEn: "Blackthroat Keep", level: "55-60" },
  { id: "lower-blackrock-spire", name: "黑石塔下层", nameEn: "Lower Blackrock Spire", level: "55-60" },
  { id: "upper-blackrock-spire", name: "黑石塔上层", nameEn: "Upper Blackrock Spire", level: "59-60" },
  { id: "scholomance", name: "通灵学院", nameEn: "Scholomance", level: "58-60" },
  { id: "stratholme", name: "斯坦索姆", nameEn: "Stratholme", level: "58-60" },
  { id: "the-shapers-terrace", name: "塑造者之台", nameEn: "The Shaper's Terrace", level: "58-60" },
] as const;

/** Forever 团队副本目录（60 级团本，首批开放） */
export const FOREVER_RAIDS: readonly ForeverDungeon[] = [
  { id: "barrow-deeps", name: "深穴", nameEn: "Barrow Deeps", level: "60-60" },
  { id: "hyjal-summit", name: "海加尔峰", nameEn: "Hyjal Summit", level: "60-60" },
  { id: "onyxias-lair", name: "奥妮克希亚的巢穴", nameEn: "Onyxia's Lair", level: "60-60" },
] as const;

const byId = new Map(
  [...FOREVER_DUNGEONS, ...FOREVER_RAIDS].map((d) => [d.id, d])
);

/** 旧合并 id → 展示名（历史活动兼容） */
const LEGACY_ALIASES: Record<string, ForeverDungeon> = {
  "scarlet-monastery": {
    id: "scarlet-monastery",
    name: "血色修道院",
    nameEn: "Scarlet Monastery",
    level: "30-46",
  },
};

export function foreverDungeonById(id: string) {
  return byId.get(id) ?? LEGACY_ALIASES[id];
}

export function foreverDungeonNames(ids: string[] | undefined | null): string[] {
  if (!ids?.length) return [];
  return ids
    .map((id) => foreverDungeonById(id)?.name || id)
    .filter(Boolean);
}
