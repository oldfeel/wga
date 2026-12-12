import type { EquipItem } from "@wga/ui";

export type PublicConfig = {
  api_base_url: string;
  wow_root: string;
  auto_upload: boolean;
  username: string;
  guild_id: string;
  guild_name: string;
  guild_membership?: string;
  has_token: boolean;
  active_character_id?: number | null;
  character_list_group?: string;
  /** 用户自选无限服规则集；插件常为 UNKNOWN */
  forever_region_key?: string;
};

export type GuildDetail = {
  id: string;
  name: string;
  verification_status?: string;
  verification_requested?: boolean;
  flavor?: string;
  region_key?: string;
  realm_name?: string;
  membership?: string;
  role?: string;
  join_application_id?: string;
};

export type GuildAnnouncement = {
  id: string;
  title: string;
  body: string;
  created_at?: string;
};

export type GuildCharacterProfession = {
  name?: string;
  skill_current?: number;
  skill_max?: number;
};

export type GuildCharacterRow = {
  id: string;
  name: string;
  realm?: string;
  class?: string;
  /** 主专精（点数最多的天赋树名，或角色 spec） */
  spec?: string;
  level?: number;
  item_level?: number;
  /** 三系点数，如 32/11/8 */
  talent_points?: string;
  /** 如「神圣 32/11/8」 */
  talent_label?: string;
  professions?: GuildCharacterProfession[];
  last_snapshot_at?: string;
  is_favorite?: boolean;
  is_mine?: boolean;
  visibility?: string;
};

/** GET /guilds/{id}/characters/{charId} */
export type GuildCharacterDetail = {
  id: string;
  name: string;
  realm: string;
  race?: string | null;
  class?: string | null;
  spec?: string | null;
  level?: number | null;
  item_level?: number | null;
  availability_note?: string | null;
  last_snapshot_at?: string | null;
  is_favorite?: boolean;
  latest_snapshot?: {
    id: string;
    captured_at?: string;
    addon_version?: string | null;
    payload?: SnapshotPayload;
  } | null;
};

export type ActivitySlots = {
  tank: number;
  healer: number;
  dps: number;
};

/** dungeon=地下城 raid=团队副本 quest=任务 battleground=战场 custom=自定义 */
export type ActivityCategory =
  | "dungeon"
  | "raid"
  | "quest"
  | "battleground"
  | "custom";

/** fill=在线组满开 scheduled=预约时间 */
export type ActivityScheduleMode = "fill" | "scheduled";

export type ActivityHostCharacter = {
  id: string;
  name?: string | null;
  class?: string | null;
  spec?: string | null;
};

export type GuildActivity = {
  id: string;
  title: string;
  starts_at: string;
  status: string;
  description?: string;
  slots?: ActivitySlots;
  category?: ActivityCategory | string;
  /** Forever 地下城/团队副本 id 列表（category=dungeon/raid） */
  instances?: string[];
  schedule_mode?: ActivityScheduleMode | string;
  host_character_id?: string | null;
  host_character?: ActivityHostCharacter | null;
  /** 列表接口可能附带简要报名 */
  signups?: ActivitySignup[];
};

export type ActivitySignup = {
  id: string;
  user_id: string;
  character_id?: string | null;
  status: string;
  role?: string | null;
  note?: string | null;
  signed_at?: string;
  checked_in_at?: string | null;
  username?: string;
  display_name?: string | null;
  character_name?: string | null;
  character_class?: string | null;
  character_spec?: string | null;
};

export type ActivityDetail = {
  id: string;
  guild_id: string;
  title: string;
  description?: string | null;
  starts_at: string;
  ends_at?: string | null;
  status: string;
  category?: ActivityCategory | string;
  instances?: string[];
  schedule_mode?: ActivityScheduleMode | string;
  host_character_id?: string | null;
  host_character?: ActivityHostCharacter | null;
  slots?: ActivitySlots;
  signups: ActivitySignup[];
  roster?: unknown[];
};

export type CharacterSettings = {
  character_id: string;
  visibility: string;
  hidden: boolean;
  upload_enabled: boolean;
};

export type EnsureGuildResult = GuildDetail & {
  join_application_id?: string;
};

export type LocalCharacter = {
  id: number;
  flavor: string;
  region_key: string;
  realm: string;
  name: string;
  guild_name?: string | null;
  class?: string | null;
  spec?: string | null;
  level?: number | null;
  item_level?: number | null;
  captured_at?: string | null;
  addon_version?: string | null;
  content_hash?: string | null;
  updated_at?: string | null;
  addon_char_key?: string | null;
  /** guild=公开(本会) | officers | private=隐私 */
  visibility?: string;
  upload_enabled?: boolean;
};

export type LogRow = { level: string; message: string; at: string };

export type SnapGuild = {
  name?: string;
  rank?: string;
  rank_index?: number;
  is_leader?: boolean;
  flavor?: string;
  region_key?: string;
  realm_name?: string;
};

export type SnapEquipItem = EquipItem & { iconFileId?: number };

export type SnapEquipSet = {
  id?: number;
  name?: string;
  icon_file_id?: number;
  is_equipped?: boolean;
  items?: SnapEquipItem[];
};

export type SnapTalentTipLine = {
  left?: string;
  right?: string;
  color?: { r?: number; g?: number; b?: number };
};

export type SnapTalentNode = {
  node_id?: number;
  tree_id?: number;
  group_id?: number;
  pos_x?: number;
  pos_y?: number;
  rank?: number;
  max_rank?: number;
  name?: string;
  spell_id?: number;
  icon_file_id?: number;
  tooltip_lines?: SnapTalentTipLine[];
  description?: string;
};

export type SnapTalentTab = {
  group_id?: number;
  name?: string;
  icon_file_id?: number;
  order_index?: number;
  points_spent?: number;
  nodes?: SnapTalentNode[];
};

export type SnapTalentGroup = {
  index?: number;
  name?: string;
  active?: boolean;
  config_name?: string;
  tree_id?: number;
  trees?: Array<{ tree_id?: number; points_spent?: number }>;
  tabs?: SnapTalentTab[];
  nodes?: SnapTalentNode[];
};

export type SnapCharacter = {
  name?: string;
  realm?: string;
  race?: string;
  class?: string;
  spec?: string;
  level?: number;
  item_level?: number;
};

export type SnapshotPayload = {
  captured_at?: string;
  addon_version?: string;
  character?: SnapCharacter;
  guild?: SnapGuild | null;
  equipment?: SnapEquipItem[];
  equipment_sets?: SnapEquipSet[];
  talents?: {
    loadout_string?: string;
    spec_id?: number;
    groups?: SnapTalentGroup[];
  };
  lockouts?: Array<{
    instance_name?: string;
    difficulty?: string;
    bosses_killed?: number;
    bosses_total?: number;
    reset_at?: string;
  }>;
  professions?: Array<{
    name?: string;
    skill_current?: number;
    skill_max?: number;
  }>;
  quests?: Array<{
    quest_id?: number;
    title?: string;
    level?: number;
    is_complete?: boolean;
    is_elite?: boolean;
    is_dungeon?: boolean;
    tag?: string;
    suggested_group?: number;
    objectives?: Array<{ text?: string; finished?: boolean }>;
  }>;
};

export type LocalSnapshot = {
  path?: string;
  hash: string;
  character_id?: number;
  payload: SnapshotPayload;
};

export type GuildLookup = {
  status: string;
  id?: string;
  name?: string;
  verification_status?: string;
  is_member?: boolean;
  is_owner?: boolean;
  role?: string;
  flavor?: string;
  region_key?: string;
  realm_name?: string;
  guild_name?: string;
  is_leader?: boolean;
  character_name?: string;
};

export type MyGuild = {
  id: string;
  name: string;
  role: string;
  verification_status?: string;
  flavor?: string;
  region_key?: string;
  realm_name?: string;
};

export type MePayload = {
  user?: { is_admin?: boolean };
  guilds: MyGuild[];
};

export type JoinApp = {
  id: string;
  username: string;
  display_name?: string;
  message?: string;
  created_at: string;
};

export type PendingGuild = {
  id: string;
  name: string;
  flavor: string;
  region_key: string;
  realm_name: string;
  created_by?: string;
};

export type PendingClaim = {
  id: string;
  guild_name: string;
  username: string;
  character_name?: string;
  realm_name?: string;
};

export type CaptchaPayload = { captcha_id: string; image: string };

export type IconSrc = { b64?: string; source?: string; ms?: number };
