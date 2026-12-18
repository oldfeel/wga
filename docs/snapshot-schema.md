# 快照 JSON Schema v1

插件只写本地文件，**无网络请求**。桌面端监控变更后上传。

## 路径约定

本机已探测到的无限服根目录（可被环境变量覆盖）：

`D:\World of Warcraft\_forever_`

| 用途 | 默认路径（Windows） |
|------|---------------------|
| 无限服根目录 | `D:\World of Warcraft\_forever_`（或 `$env:WOW_FOREVER_ROOT`） |
| 插件代码 | `<WoWRoot>\Interface\AddOns\WGA\` |
| SavedVariables | `<WoWRoot>\WTF\Account\<AccountName>\SavedVariables\WGA.lua` |
| 本机多角色库 | `%APPDATA%\WGA\wga-local.db`（桌面 SQLite；侧栏真源） |
| 导出 JSON 目录 | `%APPDATA%\WGA\snapshots\`（可选遗留） |

### SavedVariables 结构（插件 0.1.30+）

账号级 `WGADB`（非 PerCharacter）：

| 字段 | 含义 |
|------|------|
| `last` / `last_json` | 当前登录角色的**完整**最新快照（桌面 ingest 入口） |
| `last_char_key` | 当前角色 key（GUID 或 `flavor\|region\|realm\|name`） |
| `chars[key]` | 多角色累加表；只覆盖本 key；归档时去掉 `tooltip_lines` |
| `chars_json` | 上述 `chars` 的 JSON 字符串，供桌面一次解析全角色 |

游戏内 `/wga alts`：列出**同 flavor** 其它角色摘要。

安装插件到游戏目录：

```powershell
.\scripts\detect-wow.ps1
.\scripts\install-addon.ps1
# 或
.\scripts\install-addon.ps1 -WowRoot "D:\World of Warcraft\_forever_"
```

桌面端配置项：`wow_root`、`api_base_url`、`auto_upload`、`active_character_id`、`character_list_group`（`auto|flat|realm|guild`）。

写入 / 同步流程：

1. 游戏内插件采集 → 更新 `last` + `chars[key]` → Reload/登出落盘 `WGA.lua`
2. 桌面解析 `chars_json`（全角色）与 `last_json` → upsert 本机 SQLite → 侧栏切换只读库
3. 上传：当前选中角色的库内 payload → `POST /snapshots`（按快照公会，可匿名）；无公会字段时回退到当前 `guild_id`

插件自动保存（v0.1.4+，防卡顿）：

- **有变化才写**：装备 / 任务 / 幻化 / 专业 / CD 等事件标记 dirty，内容指纹未变则跳过
- **合并抖动**：变化后延迟约 **2 分钟**再写入（`/wga auto N` 可调），避免任务进度连跳狂写
- **战斗中跳过**自动写；脱战后补写
- 每角色仅最新一份（`chars` / SQLite / 服务端均无历史轴）
- `/wga auto` 查看；`on|off`；`/wga auto 2` 设延迟分钟数；`/wga alts` 同版本角色

## JSON 示例

```json
{
  "schema_version": 1,
  "addon_version": "0.1.0",
  "client_version": null,
  "captured_at": "2026-11-24T12:00:00+08:00",
  "character": {
    "name": "示例角色",
    "realm": "示例服务器",
    "race": "人类",
    "class": "战士",
    "spec": "防护",
    "level": 80,
    "item_level": 636.5
  },
  "guild": {
    "name": "示例公会",
    "rank": "会长",
    "rank_index": 0,
    "is_leader": true,
    "flavor": "forever",
    "region_key": "NORMAL",
    "realm_name": "示例服务器",
    "num_members": 2,
    "num_online": 1,
    "ranks": [
      { "index": 0, "name": "会长" },
      { "index": 1, "name": "官员" },
      { "index": 2, "name": "会员" }
    ],
    "members": [
      {
        "name": "示例角色",
        "realm": "示例服务器",
        "full_name": "示例角色-示例服务器",
        "rank": "会长",
        "rank_index": 0,
        "level": 80,
        "class": "战士",
        "class_file": "WARRIOR",
        "zone": "暴风城",
        "online": true
      }
    ]
  },
  "equipment": [
    {
      "slot": "HEAD",
      "item_id": 12345,
      "name": "示例头盔",
      "item_level": 639,
      "enchant_id": null,
      "gems": [],
      "quality": 4,
      "icon": "inv_helmet_01",
      "icon_file_id": null,
      "desc": "板甲 · 头部 · 拾取后绑定",
      "transmog": {
        "source_id": 1001,
        "appearance_id": 2002,
        "name": "示例外观",
        "is_transmogrified": true,
        "is_hidden": false,
        "illusion_id": null,
        "illusion_name": null
      }
    }
  ],
  "equipment_sets": [
    {
      "id": 1,
      "name": "防御",
      "is_equipped": true,
      "items": [{ "slot": "HEAD", "item_id": 12345, "name": "示例头盔" }]
    }
  ],
  "talents": {
    "loadout_string": "",
    "spec_id": null,
    "groups": [
      {
        "index": 1,
        "name": "主天赋",
        "active": true,
        "tabs": [
          {
            "group_id": 11650,
            "name": "Arms",
            "points_spent": 51,
            "nodes": [
              {
                "node_id": 1,
                "pos_x": 1000,
                "pos_y": 2000,
                "rank": 5,
                "max_rank": 5,
                "name": "示例天赋",
                "spell_id": 20154,
                "icon_file_id": 132223,
                "tooltip_lines": [
                  { "left": "示例天赋", "color": { "r": 255, "g": 210, "b": 0 } },
                  { "left": "使某某效果提高。" }
                ]
              }
            ]
          }
        ],
        "trees": [{ "tree_id": 1117, "points_spent": 51 }],
        "nodes": []
      },
      { "index": 2, "name": "副天赋", "active": false, "tabs": [], "nodes": [] }
    ]
  },
  "lockouts": [
    {
      "instance_id": null,
      "instance_name": "示例团本",
      "difficulty": "英雄",
      "reset_at": "2026-11-25T07:00:00+08:00",
      "bosses_killed": 2,
      "bosses_total": 8
    }
  ],
  "professions": [
    {
      "name": "锻造",
      "skill_current": 100,
      "skill_max": 100,
      "recipes": [{ "spell_id": 1, "name": "示例配方" }]
    }
  ],
  "quests": [
    {
      "quest_id": 12345,
      "title": "示例任务",
      "level": 80,
      "is_complete": false,
      "frequency": null,
      "objectives": [
        { "text": "击败 0/5", "finished": false, "num_fulfilled": 0, "num_required": 5 }
      ]
    }
  ],
  "availability_note": null
}
```

## 字段说明

| 字段 | 必填 | 说明 |
|------|------|------|
| `schema_version` | 是 | 固定 `1` |
| `addon_version` | 是 | 插件版本 |
| `captured_at` | 是 | ISO-8601 |
| `character.*` | 是 | 角色主键逻辑为 `(realm, name)` |
| `guild` | 否 | 未入会为 `null`；常规快照含 `name`/`is_leader`/`flavor`/`region_key`/`realm_name`/`num_members`/`num_online`。完整 `ranks`/`members` **仅** `/wga roster save` 手动写入（千人公会避免每次快照卡顿）；另见 `WGADB.guild_roster`。`region_key` 自动识别：优先 `GetRealmName` / `GetNormalizedRealmName` / `GetRealmInfo` 的规则集关键字，识别成功会迁移并覆盖 `WGADB.forever_region_key`；识别不到时沿用旧存档手动值，再回退 `PVP`。角色页不再提供手动下拉。 |
| `equipment` | 是 | 全槽位数组（空槽 `name` 为空）；含 `quality`/`icon`/`icon_file_id`/`desc`/`transmog` |
| `equipment_sets` | 否 | 装备配置方案（`C_EquipmentSet`，数量不限）；桌面端每个方案一个 tab |
| `talents` | 是 | 可空串；`groups` 为双天赋（最多 2） |
| `talents.groups` | 否 | 每组一个 tab；当前组含已点节点 |
| `lockouts` | 是 | 副本 CD |
| `professions` | 是 | 专业与配方；配方可截断过大列表 |
| `quests` | 否 | 当前任务日志（非全图世界任务）；快照时采集 |
| `client_version` | 否 | 客户端版本字符串 |
| `availability_note` | 否 | 玩家自填可上线说明（可后期由 Web 维护） |

上传时桌面端附加：登录 JWT、目标 `guild_id`；服务端校验成员身份后入库。
