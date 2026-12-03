/** Classic / Forever 职业图标 file id（ClassIcon_*） */
const CLASS_ICON_FILE_ID: Record<string, number> = {
  warrior: 626008,
  战士: 626008,
  paladin: 626003,
  圣骑士: 626003,
  hunter: 626000,
  猎人: 626000,
  rogue: 626005,
  潜行者: 626005,
  盗贼: 626005,
  priest: 626004,
  牧师: 626004,
  "death knight": 135771,
  deathknight: 135771,
  死亡骑士: 135771,
  shaman: 626006,
  萨满祭司: 626006,
  萨满: 626006,
  mage: 626001,
  法师: 626001,
  warlock: 626007,
  术士: 626007,
  monk: 626002,
  武僧: 626002,
  druid: 625999,
  德鲁伊: 625999,
  "demon hunter": 1260827,
  demonhunter: 1260827,
  恶魔猎手: 1260827,
  evoker: 4574311,
  唤魔师: 4574311,
};

export function classIconFileId(className?: string | null): number {
  if (!className) return 0;
  const key = className.trim().toLowerCase();
  if (!key) return 0;
  return CLASS_ICON_FILE_ID[key] || CLASS_ICON_FILE_ID[className.trim()] || 0;
}
