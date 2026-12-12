# API 契约草稿（MVP）

Base URL：`http://localhost:8080/api/v1`（生产由 Nginx 反代 `/api/`）

通用：

- `Authorization: Bearer <jwt>`
- 公会上下文：多数业务接口要求 path 中的 `guild_id`
- 错误：`{ "error": { "code": "string", "message": "string" } }`
- 时间均为 ISO-8601

## 鉴权

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/auth/captcha` | `{ captcha_id, image }` 图形验证码 |
| POST | `/auth/register` | `{ username, password, captcha_id, captcha_code, display_name? }` |
| POST | `/auth/login` | `{ username, password }` → `{ token, user }`（含 `is_admin`） |
| GET | `/auth/me` | 当前用户（含 `is_admin`）+ 所属公会列表（含 `verification_status`、服务器层级） |

## 公会定位键

唯一键：`(flavor, region_key, realm_name, guild_name)`。

| 字段 | 说明 |
|------|------|
| `flavor` | `forever` / `retail` / `classic` |
| `region_key` | 正式/怀旧：大区；无限服规则集：`NORMAL`（普通）/`PVP`/`RP`/`RP_PVP`/`HARDCORE`（专家模式）；未知：`UNKNOWN`（创建/查询前须由用户选定） |
| `realm_name` | 服务器名 |
| `name` / `guild_name` | 公会名 |

## 公会

| 方法 | 路径 | 权限 | 说明 |
|------|------|------|------|
| GET | `/guilds/lookup` | 登录 | query：`flavor,region_key,realm_name,guild_name` → `not_found` 或 `found`（含成员关系） |
| POST | `/guilds/ensure` | 登录 | `{ flavor, region_key, realm_name, guild_name, is_leader, character_name?, message? }`；`region_key` 不可为 `UNKNOWN`。同服同名可跨规则集兜底；空壳公会（无成员）首个登录用户成为 owner；无公会且 `is_leader`→创建为 owner；已存在非成员→`pending_join` |
| POST | `/guilds` | 登录 | `{ name, flavor, region_key, realm_name }` 创建；创建者为 owner；前期直接 `verification_status=verified`（桌面主流程改走 ensure） |
| POST | `/guilds/join` | — | **已停用**（410）；改走入会申请 / ensure |
| GET | `/guilds/{id}` | 成员或 `pending_join` | 公会信息 + `membership`（`member`\|`pending_join`）+ 认证状态；pending 仅见基础信息 |
| GET | `/guilds/{id}/members` | 成员 | 成员与角色 |
| PATCH | `/guilds/{id}/members/{userId}` | owner | `{ role }`；不可移除最后一位 owner |
| POST | `/guilds/{id}/join-applications` | 登录非成员 | 申请加入 |
| GET | `/guilds/{id}/join-applications` | officer+ | 列表（默认 pending） |
| POST | `/guilds/{id}/join-applications/{appId}/decide` | officer+ | `{ decision: approve\|reject }` |
| POST | `/guilds/{id}/claim-applications` | 登录 | `{ is_leader: true, character_name?, realm_name?, message? }` 认领 |
| POST | `/guilds/{id}/verification-applications` | owner | `{ message? }` 会长申请公会认证（平台 admin 终审） |

## 平台管理

需 `users.is_admin`（可用环境变量 `ADMIN_USERNAMES=alice,bob` 种子）。

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/admin/guilds?status=pending` | 待认证公会 |
| POST | `/admin/guilds/{id}/verify` | `{ decision: verify\|reject, region_key? }` |
| GET | `/admin/claim-applications?status=pending` | 待审认领 |
| POST | `/admin/claim-applications/{appId}/decide` | `{ decision: approve\|reject }`；通过则转移 owner 并标为已认证 |

## 角色与快照

| 方法 | 路径 | 权限 | 说明 |
|------|------|------|------|
| GET | `/guilds/{id}/characters` | 成员 | 筛选：`class`,`spec`,`min_ilvl`,`has_lockout`,`profession`；按 `character_settings` 过滤可见性；含 `is_favorite`、`is_mine`；附最新快照摘要 `talent_label`/`talent_points`（如「神圣 32/11/8」）、`professions[]` |
| POST | `/guilds/{id}/characters/ensure` | 成员 | `{ name, realm, class?, spec?, level? }` upsert 本会角色并归自己（开组用，无需先传快照） |
| GET | `/guilds/{id}/characters/{charId}` | 成员 | 档案 + 最新快照（受可见性约束） |
| GET | `/guilds/{id}/characters/{charId}/settings` | 角色 owner | `{ visibility, hidden, upload_enabled }`；默认 `guild` / false / true |
| PATCH | `/guilds/{id}/characters/{charId}/settings` | 角色 owner | 同上字段；`visibility`: `guild`\|`officers`\|`private` |
| POST | `/guilds/{id}/characters/{charId}/favorite` | 成员 | 收藏（仅本会角色） |
| DELETE | `/guilds/{id}/characters/{charId}/favorite` | 成员 | 取消收藏 |
| GET | `/snapshots/{id}` | 成员 | 完整 `payload` |
| POST | `/snapshots` | 可选登录 | 按快照 `guild`（flavor/region/realm/name）解析或创建公会壳后上传；**可匿名**；同会同名角色以更新的 `captured_at` 覆盖，登录则 `owner`/`uploaded_by` 记为本次上传者 |
| POST | `/guilds/{id}/snapshots` | 可选登录 | 指定公会上传（无需已是成员）；规则同上；无快照公会字段时桌面端回退用此路径 |

## 活动 / 报名 / 签到 / 排表

| 方法 | 路径 | 权限 | 说明 |
|------|------|------|------|
| GET | `/guilds/{id}/activities` | 成员 | 列表；含 `category`、`instances`、`schedule_mode`（`fill`/`scheduled`）、`host_character`/`host_character_id`、`slots` `{tank,healer,dps}` |
| POST | `/guilds/{id}/activities` | 成员+ | 创建；必填 `host_character_id`（本会且归自己的角色）；`schedule_mode`=`fill`（组满开，可不传 `starts_at`）/`scheduled`（预约，必填 `starts_at`）；`category`=`dungeon`/`raid`/`quest`/`battleground`/`custom`；`dungeon`/`raid` 时 `instances` 至少 1 个 Forever 地下城/团本 id；可选 `slots`（默认 `2/4/14`） |
| GET | `/activities/{id}` | 成员 | 详情含报名与排表；`category`、`instances`、`schedule_mode`、`slots`；`signups[]` 含 `username`/`display_name`、`status`（`signed`/`backup`/`declined`/`checked_in`）、`role`（`tank`/`healer`/`dps` 或 null）、`checked_in_at` |
| PATCH | `/activities/{id}` | 主持人用户或 officer+ | 改标题/时间/状态/`category` |
| POST | `/activities/{id}/signups` | 成员 | `{ character_id?, status?, role?, note? }`；`signed`/`checked_in` 需 `role`；该职责满员时自动改为 `backup` |
| POST | `/activities/{id}/check-in` | 本人或 officer+ | `{ user_id? }` |
| PUT | `/activities/{id}/roster` | officer+ | 整表覆盖排表 |

## 公告

| 方法 | 路径 | 权限 | 说明 |
|------|------|------|------|
| GET | `/guilds/{id}/announcements` | 成员或 `pending_join` | 列表（新→旧）；pending 可见公告 |
| POST | `/guilds/{id}/announcements` | officer+ | `{ title, body }` |

## 错误码

| code | HTTP | 含义 |
|------|------|------|
| `unauthorized` | 401 | 未登录或 token 无效 |
| `forbidden` | 403 | 非本公会或权限不足 |
| `not_found` | 404 | 资源不存在 |
| `validation_error` | 400 | 参数错误 |
| `conflict` | 409 | 冲突（已存在、重复申请等） |
| `gone` | 410 | 接口已停用（如邀请码加入） |
