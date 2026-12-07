import { coerceForeverRegionKey } from "@wga/ui";
import { snapGuildKey } from "./snapshot";
import { api } from "./tauri";
import type { LocalCharacter, MyGuild, PublicConfig, SnapshotPayload } from "./types";

export type CharacterGuildKey = {
  flavor: string;
  region_key: string;
  realm_name: string;
  guild_name: string;
  is_leader: boolean;
  character_name: string;
};

function norm(s: string | null | undefined) {
  return (s || "").trim().toLowerCase();
}

export function buildCharacterGuildKey(
  meta: LocalCharacter | null | undefined,
  snap: SnapshotPayload | null | undefined
): CharacterGuildKey | null {
  const fromSnap = snapGuildKey(snap || null);
  if (fromSnap?.guild_name) {
    // 插件常把 region 写成 UNKNOWN，优先用本机角色表里的规则集
    let region = fromSnap.region_key;
    if (
      fromSnap.flavor === "forever" &&
      (!region || region === "UNKNOWN") &&
      meta?.region_key
    ) {
      region = coerceForeverRegionKey(meta.region_key);
    }
    return { ...fromSnap, region_key: region };
  }
  if (!meta?.guild_name) return null;
  const flavor = meta.flavor || "forever";
  return {
    flavor,
    region_key:
      flavor === "forever"
        ? coerceForeverRegionKey(meta.region_key)
        : meta.region_key || "UNKNOWN",
    realm_name: meta.realm || snap?.character?.realm || "",
    guild_name: meta.guild_name,
    is_leader: !!snap?.guild?.is_leader,
    character_name: meta.name || snap?.character?.name || "",
  };
}

/** 解析 forever 规则集：快照 → 配置 → localStorage */
export function resolveGuildRegionKey(
  key: CharacterGuildKey,
  config: PublicConfig | null | undefined
): string {
  let region =
    key.flavor === "forever"
      ? coerceForeverRegionKey(key.region_key)
      : key.region_key || "UNKNOWN";
  if (key.flavor === "forever" && (!region || region === "UNKNOWN")) {
    region = coerceForeverRegionKey(config?.forever_region_key || "");
  }
  if (key.flavor === "forever" && (!region || region === "UNKNOWN")) {
    try {
      region = coerceForeverRegionKey(
        localStorage.getItem("wga.foreverRuleset") || ""
      );
    } catch {
      region = "UNKNOWN";
    }
  }
  return region || "UNKNOWN";
}

function guildMatchesBase(
  g: MyGuild,
  wantName: string,
  wantRealm: string,
  wantFlavor: string
) {
  if (norm(g.name) !== wantName) return false;
  if (wantRealm && g.realm_name && norm(g.realm_name) !== wantRealm) {
    return false;
  }
  if (wantFlavor && g.flavor && norm(g.flavor) !== wantFlavor) {
    return false;
  }
  return true;
}

export function findMyGuild(
  guilds: MyGuild[],
  key: CharacterGuildKey
): MyGuild | undefined {
  const wantName = norm(key.guild_name);
  if (!wantName) return undefined;
  const wantRealm = norm(key.realm_name);
  const wantFlavor = norm(key.flavor);
  const wantRegion =
    key.region_key && key.region_key !== "UNKNOWN"
      ? norm(key.region_key)
      : "";
  // UNKNOWN 规则集不做名服模糊匹配，避免点进错误公会
  if (!wantRegion && key.flavor === "forever") return undefined;

  const exact = guilds.find((g) => {
    if (!guildMatchesBase(g, wantName, wantRealm, wantFlavor)) return false;
    const gr =
      g.region_key && g.region_key !== "UNKNOWN" ? norm(g.region_key) : "";
    // 必须规则集一致；对方也是 UNKNOWN 的不采纳
    if (!gr || wantRegion !== gr) return false;
    return true;
  });
  if (exact) return exact;

  // 回退：同名同 flavor 同服，云端规则集仍是 UNKNOWN（历史公会）
  // 绝不跨 flavor（避免 forever 角色点进 classic 空公会）
  if (key.flavor === "forever" && wantRegion) {
    return guilds.find((g) => {
      if (!guildMatchesBase(g, wantName, wantRealm, wantFlavor)) return false;
      return !g.region_key || g.region_key === "UNKNOWN";
    });
  }
  return undefined;
}

export function syncKeyString(
  characterId: number | string | null | undefined,
  key: CharacterGuildKey,
  region: string
) {
  return `${characterId ?? ""}|${key.flavor}|${region}|${key.realm_name}|${key.guild_name}`;
}

export type SyncGuildResult = {
  id: string;
  name: string;
  membership?: string;
  switched: boolean;
};

/** forever 且规则集仍为 UNKNOWN 时不可进公会（无法保证匹配正确） */
export function isGuildRegionUnknown(
  key: CharacterGuildKey,
  config: PublicConfig | null | undefined
) {
  if (key.flavor !== "forever") return false;
  const region = resolveGuildRegionKey(key, config);
  return !region || region === "UNKNOWN";
}

/**
 * 把桌面「当前公会」切到角色所属公会。
 * 优先用账号已加入的公会（按 名+服+flavor+规则集）；没有再 ensure。
 * forever + UNKNOWN 规则集：直接拒绝（不点名匹配、不 ensure）。
 */
export async function syncGuildForCharacter(opts: {
  key: CharacterGuildKey;
  config: PublicConfig | null | undefined;
  refreshConfig: () => Promise<PublicConfig | null>;
  /** 账号里没有该公会时是否 ensure（默认 true） */
  allowEnsure?: boolean;
}): Promise<SyncGuildResult | null> {
  const { key, config, refreshConfig, allowEnsure = true } = opts;
  if (!config?.has_token || !key.guild_name.trim()) return null;

  const region = resolveGuildRegionKey(key, config);
  if (key.flavor === "forever" && (!region || region === "UNKNOWN")) {
    throw new Error("规则集未知，请先选择规则集后再进入公会");
  }

  const keyWithRegion: CharacterGuildKey = {
    ...key,
    region_key: region,
  };

  const me = await api.me();
  const hit = findMyGuild(me.guilds || [], keyWithRegion);
  if (hit) {
    if (config.guild_id === hit.id) {
      return {
        id: hit.id,
        name: hit.name,
        membership: "member",
        switched: false,
      };
    }
    await api.selectGuild(hit.id, hit.name, "member");
    await refreshConfig();
    return {
      id: hit.id,
      name: hit.name,
      membership: "member",
      switched: true,
    };
  }

  if (!allowEnsure) return null;
  if (key.flavor === "forever" && (!region || region === "UNKNOWN")) {
    throw new Error("请先选择规则集后再关联该公会");
  }

  const r = await api.ensureGuild({
    flavor: key.flavor,
    regionKey: region,
    realmName: key.realm_name,
    guildName: key.guild_name,
    isLeader: key.is_leader,
    characterName: key.character_name,
  });
  await refreshConfig();
  if (!r?.id) return null;
  return {
    id: r.id,
    name: r.name,
    membership: r.membership,
    switched: true,
  };
}
