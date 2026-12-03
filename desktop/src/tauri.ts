import { invoke as tauriInvoke } from "@tauri-apps/api/core";
import { listen as tauriListen } from "@tauri-apps/api/event";
import type {
  CaptchaPayload,
  IconSrc,
  JoinApp,
  LocalSnapshot,
  MePayload,
  PendingClaim,
  PendingGuild,
  PublicConfig,
  CharacterSettings,
  EnsureGuildResult,
  ActivityDetail,
  GuildActivity,
  GuildAnnouncement,
  GuildCharacterDetail,
  GuildCharacterRow,
  GuildDetail,
  GuildLookup,
  LocalCharacter,
} from "./types";

function ensureInvoke() {
  if (typeof tauriInvoke !== "function") {
    throw new Error(
      "Tauri API 不可用（invoke 未注入）。请用 tauri:dev / 安装包打开，不要只用浏览器打开 localhost:1420。"
    );
  }
  return tauriInvoke;
}

export function invoke<T>(cmd: string, args?: Record<string, unknown>) {
  return ensureInvoke()<T>(cmd, args);
}

export function listen<T>(
  event: string,
  handler: (payload: T) => void | Promise<void>
) {
  if (typeof tauriListen !== "function") {
    return Promise.resolve(() => {});
  }
  return tauriListen<T>(event, (e) => {
    void handler(e.payload);
  });
}

export const api = {
  getConfig: () => invoke<PublicConfig>("get_config"),
  saveSettings: (apiBaseUrl: string | null, autoUpload: boolean | null) =>
    invoke<PublicConfig>("save_settings", {
      apiBaseUrl,
      autoUpload,
      wowRoot: null,
    }),
  pickWowRoot: () => invoke<unknown>("pick_wow_root"),
  login: (username: string, password: string) =>
    invoke<unknown>("login", { username, password }),
  logout: () => invoke<unknown>("logout"),
  getCaptcha: () => invoke<CaptchaPayload>("get_captcha"),
  register: (body: {
    username: string;
    password: string;
    displayName: string;
    captchaId: string;
    captchaCode: string;
  }) => invoke<unknown>("register", body),
  me: () => invoke<MePayload>("me"),
  lookupGuild: (body: {
    flavor: string;
    regionKey: string;
    realmName: string;
    guildName: string;
  }) => invoke<GuildLookup>("lookup_guild", body),
  selectGuild: (id: string, name: string, membership?: string) =>
    invoke<PublicConfig>("select_guild", { id, name, membership: membership ?? null }),
  ensureGuild: (body: {
    flavor: string;
    regionKey: string;
    realmName: string;
    guildName: string;
    isLeader: boolean;
    characterName: string;
    message?: string;
  }) =>
    invoke<EnsureGuildResult>("ensure_guild", {
      flavor: body.flavor,
      regionKey: body.regionKey,
      realmName: body.realmName,
      guildName: body.guildName,
      isLeader: body.isLeader,
      characterName: body.characterName,
      message: body.message ?? null,
    }),
  getGuild: (guildId: string) => invoke<GuildDetail>("get_guild", { guildId }),
  requestGuildVerification: (guildId: string, message: string) =>
    invoke<unknown>("request_guild_verification", { guildId, message }),
  listAnnouncements: (guildId: string) =>
    invoke<{ announcements: GuildAnnouncement[] }>("list_announcements", {
      guildId,
    }),
  listCharacters: (guildId: string) =>
    invoke<{ characters: GuildCharacterRow[] }>("list_guild_characters", {
      guildId,
    }),
  getGuildCharacter: (guildId: string, charId: string) =>
    invoke<GuildCharacterDetail>("get_guild_character", {
      guildId,
      charId,
    }),
  ensureCharacter: (body: {
    guildId: string;
    name: string;
    realm: string;
    class?: string;
    spec?: string;
    level?: number;
  }) =>
    invoke<GuildCharacterRow>("ensure_character", {
      guildId: body.guildId,
      name: body.name,
      realm: body.realm,
      class: body.class ?? null,
      spec: body.spec ?? null,
      level: body.level ?? null,
    }),
  getCharacterSettings: (guildId: string, charId: string) =>
    invoke<CharacterSettings>("get_character_settings", { guildId, charId }),
  patchCharacterSettings: (
    guildId: string,
    charId: string,
    body: { visibility?: string; hidden?: boolean; uploadEnabled?: boolean }
  ) =>
    invoke<CharacterSettings>("patch_character_settings", {
      guildId,
      charId,
      visibility: body.visibility ?? null,
      hidden: body.hidden ?? null,
      uploadEnabled: body.uploadEnabled ?? null,
    }),
  favoriteCharacter: (guildId: string, charId: string) =>
    invoke<unknown>("favorite_character", { guildId, charId }),
  unfavoriteCharacter: (guildId: string, charId: string) =>
    invoke<unknown>("unfavorite_character", { guildId, charId }),
  listActivities: (guildId: string) =>
    invoke<{ activities: GuildActivity[] }>("list_activities", { guildId }),
  createActivity: (
    guildId: string,
    title: string,
    description: string,
    startsAt: string,
    slots?: { tank: number; healer: number; dps: number },
    category?: string,
    instances?: string[],
    hostCharacterId?: string,
    scheduleMode?: string
  ) =>
    invoke<unknown>("create_activity", {
      guildId,
      title,
      description,
      startsAt,
      slots: slots ?? null,
      category: category ?? null,
      instances: instances ?? null,
      hostCharacterId: hostCharacterId ?? null,
      scheduleMode: scheduleMode ?? null,
    }),
  getActivity: (activityId: string) =>
    invoke<ActivityDetail>("get_activity", { activityId }),
  signupActivity: (
    activityId: string,
    status: string,
    note: string,
    role?: string
  ) =>
    invoke<unknown>("signup_activity", {
      activityId,
      status,
      note,
      role: role ?? null,
    }),
  checkInActivity: (activityId: string) =>
    invoke<unknown>("check_in_activity", { activityId }),
  createGuild: (body: {
    name: string;
    flavor: string;
    regionKey: string;
    realmName: string;
  }) => invoke<unknown>("create_guild", body),
  applyJoinGuild: (guildId: string, message: string) =>
    invoke<unknown>("apply_join_guild", { guildId, message }),
  applyClaimGuild: (body: {
    guildId: string;
    characterName: string;
    realmName: string;
    isLeader: boolean;
    message: string;
  }) => invoke<unknown>("apply_claim_guild", body),
  listJoinApplications: (guildId: string) =>
    invoke<{ applications: JoinApp[] }>("list_join_applications", { guildId }),
  decideJoinApplication: (guildId: string, appId: string, decision: string) =>
    invoke<unknown>("decide_join_application", { guildId, appId, decision }),
  adminListGuilds: () => invoke<{ guilds: PendingGuild[] }>("admin_list_guilds"),
  adminVerifyGuild: (guildId: string, decision: string, regionKey: string) =>
    invoke<unknown>("admin_verify_guild", { guildId, decision, regionKey }),
  adminListClaims: () =>
    invoke<{ applications: PendingClaim[] }>("admin_list_claims"),
  adminDecideClaim: (appId: string, decision: string) =>
    invoke<unknown>("admin_decide_claim", { appId, decision }),
  getLocalSnapshot: () => invoke<LocalSnapshot>("get_local_snapshot"),
  listLocalCharacters: () =>
    invoke<{ characters: LocalCharacter[]; active_character_id?: number | null }>(
      "list_local_characters"
    ),
  setLocalCharacterPrivacy: (
    characterId: number,
    visibility: string,
    uploadEnabled: boolean
  ) =>
    invoke<{ character_id: number; visibility: string; upload_enabled: boolean }>(
      "set_local_character_privacy",
      { characterId, visibility, uploadEnabled }
    ),
  getLocalCharacterSnapshot: (characterId: number) =>
    invoke<LocalSnapshot>("get_local_character_snapshot", { characterId }),
  setActiveCharacter: (characterId: number) =>
    invoke<PublicConfig>("set_active_character", { characterId }),
  setCharacterListGroup: (group: string) =>
    invoke<PublicConfig>("set_character_list_group", { group }),
  setForeverRegionKey: (regionKey: string) =>
    invoke<PublicConfig>("set_forever_region_key", { regionKey }),
  uploadNow: () => invoke<unknown>("upload_now"),
  uploadPath: (path: string) => invoke<unknown>("upload_path", { path }),
  syncActivityBridge: () =>
    invoke<{ ok: boolean; message: string }>("sync_activity_bridge"),
  resolveEquipIcon: (iconFileId: number) =>
    invoke<IconSrc | null>("resolve_equip_icon", {
      icon: null,
      iconFileId,
      itemId: null,
    }),
};
