/** Forever 寻求组队·战场（当前 4 张） */

export type ForeverBattleground = {
  id: string;
  name: string;
  nameEn: string;
  level: string;
  size: string;
};

export const FOREVER_BATTLEGROUNDS: readonly ForeverBattleground[] = [
  {
    id: "warsong-gulch",
    name: "战歌峡谷",
    nameEn: "Warsong Gulch",
    level: "10-60",
    size: "10v10",
  },
  {
    id: "arathi-basin",
    name: "阿拉希盆地",
    nameEn: "Arathi Basin",
    level: "20-60",
    size: "15v15",
  },
  {
    id: "darkspear-islands",
    name: "暗矛群岛",
    nameEn: "Darkspear Islands",
    level: "30-60",
    size: "15v15",
  },
  {
    id: "alterac-valley",
    name: "奥特兰克山谷",
    nameEn: "Alterac Valley",
    level: "51-60",
    size: "40v40",
  },
] as const;

const byId = new Map(FOREVER_BATTLEGROUNDS.map((b) => [b.id, b]));

export function foreverBattlegroundById(id: string) {
  return byId.get(id);
}

export function foreverBattlegroundNames(
  ids: string[] | undefined | null
): string[] {
  if (!ids?.length) return [];
  return ids
    .map((id) => foreverBattlegroundById(id)?.name || id)
    .filter(Boolean);
}
