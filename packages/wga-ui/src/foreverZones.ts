/** Forever 寻求组队·任务地图（等级段对齐经典升级带 + 无限新增区域） */

export type ForeverZone = {
  id: string;
  name: string;
  nameEn: string;
  level: string;
};

export const FOREVER_ZONES: readonly ForeverZone[] = [
  { id: "zephyr-isle", name: "泽风岛", nameEn: "Zephyr Isle", level: "1-12" },
  { id: "durotar", name: "杜隆塔尔", nameEn: "Durotar", level: "1-10" },
  { id: "mulgore", name: "莫高雷", nameEn: "Mulgore", level: "1-10" },
  { id: "tirisfal-glades", name: "提瑞斯法林地", nameEn: "Tirisfal Glades", level: "1-10" },
  { id: "elwynn-forest", name: "艾尔文森林", nameEn: "Elwynn Forest", level: "1-10" },
  { id: "dun-morogh", name: "丹莫罗", nameEn: "Dun Morogh", level: "1-10" },
  { id: "teldrassil", name: "泰达希尔", nameEn: "Teldrassil", level: "1-10" },
  { id: "loch-modan", name: "洛克莫丹", nameEn: "Loch Modan", level: "10-20" },
  { id: "westfall", name: "西部荒野", nameEn: "Westfall", level: "10-20" },
  { id: "darkshore", name: "黑海岸", nameEn: "Darkshore", level: "10-20" },
  { id: "the-barrens", name: "贫瘠之地", nameEn: "The Barrens", level: "10-25" },
  { id: "redridge-mountains", name: "赤脊山", nameEn: "Redridge Mountains", level: "15-25" },
  { id: "stonetalon-mountains", name: "石爪山脉", nameEn: "Stonetalon Mountains", level: "15-27" },
  { id: "ashenvale", name: "灰谷", nameEn: "Ashenvale", level: "18-30" },
  { id: "wetlands", name: "湿地", nameEn: "Wetlands", level: "20-30" },
  { id: "duskwood", name: "暮色森林", nameEn: "Duskwood", level: "20-30" },
  { id: "hillsbrad-foothills", name: "希尔斯布莱德丘陵", nameEn: "Hillsbrad Foothills", level: "20-30" },
  { id: "thousand-needles", name: "千针石林", nameEn: "Thousand Needles", level: "25-35" },
  { id: "arathi-highlands", name: "阿拉希高地", nameEn: "Arathi Highlands", level: "30-40" },
  { id: "desolace", name: "凄凉之地", nameEn: "Desolace", level: "30-40" },
  { id: "stranglethorn-vale", name: "荆棘谷", nameEn: "Stranglethorn Vale", level: "30-45" },
  { id: "alterac-mountains", name: "奥特兰克山脉", nameEn: "Alterac Mountains", level: "30-40" },
  { id: "dustwallow-marsh", name: "尘泥沼泽", nameEn: "Dustwallow Marsh", level: "35-45" },
  { id: "badlands", name: "荒芜之地", nameEn: "Badlands", level: "35-45" },
  { id: "swamp-of-sorrows", name: "悲伤沼泽", nameEn: "Swamp of Sorrows", level: "35-45" },
  { id: "riverglades", name: "河林", nameEn: "Riverglades", level: "35-45" },
  { id: "feralas", name: "菲拉斯", nameEn: "Feralas", level: "40-50" },
  { id: "tanaris", name: "塔纳利斯", nameEn: "Tanaris", level: "40-50" },
  { id: "the-hinterlands", name: "辛特兰", nameEn: "The Hinterlands", level: "40-50" },
  { id: "deadwind-pass", name: "逆风小径", nameEn: "Deadwind Pass", level: "50-60" },
  { id: "searing-gorge", name: "灼热峡谷", nameEn: "Searing Gorge", level: "45-50" },
  { id: "azshara", name: "艾萨拉", nameEn: "Azshara", level: "45-55" },
  { id: "blasted-lands", name: "诅咒之地", nameEn: "Blasted Lands", level: "45-55" },
  { id: "felwood", name: "费伍德森林", nameEn: "Felwood", level: "48-55" },
  { id: "ungoro-crater", name: "安戈洛环形山", nameEn: "Un'Goro Crater", level: "48-55" },
  { id: "burning-steppes", name: "燃烧平原", nameEn: "Burning Steppes", level: "50-60" },
  { id: "western-plaguelands", name: "西瘟疫之地", nameEn: "Western Plaguelands", level: "51-58" },
  { id: "eastern-plaguelands", name: "东瘟疫之地", nameEn: "Eastern Plaguelands", level: "53-60" },
  { id: "winterspring", name: "冬泉谷", nameEn: "Winterspring", level: "53-60" },
  { id: "silithus", name: "希利苏斯", nameEn: "Silithus", level: "55-60" },
  { id: "mount-hyjal", name: "海加尔山", nameEn: "Mount Hyjal", level: "58-60" },
] as const;

const byId = new Map(FOREVER_ZONES.map((z) => [z.id, z]));

export function foreverZoneById(id: string) {
  return byId.get(id);
}

export function foreverZoneNames(ids: string[] | undefined | null): string[] {
  if (!ids?.length) return [];
  return ids.map((id) => foreverZoneById(id)?.name || id).filter(Boolean);
}
