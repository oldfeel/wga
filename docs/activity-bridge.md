# 公会活动桥接（插件 ↔ 桌面 ↔ API）

## 边界

- **插件优先**：游戏内创建 / 列表 / 报名 / 签到；桌面托盘做无感同步；Web/桌面窗为补充。
- **仅本会数据**：只读写自托管 ` /guilds/{id}/activities ` 等 API。
- **禁止集合石**：不读 MeetingStone SavedVariables、不 hook `C_LFGList`、不嵌其 UI、不解析其频道。UI **可参考**其信息架构，**禁止**复制其源码/贴图/主题表。
- **真相源**：PostgreSQL；插件本地 outbox / cache 不是权威。

## SavedVariables 字段（`WGADB`）

| 字段 | 含义 |
|------|------|
| `activity_outbox` | 表：本地意图队列（内存） |
| `activity_outbox_json` | 同上的 JSON 字符串，供桌面端正则提取 |
| `activity_cache` | 表：本会活动只读缓存 |
| `activity_cache_json` | 同上 JSON |
| `activity_meta` / `activity_meta_json` | `{ cache_fetched_at, guild_scope }` |

### outbox 条目

```json
{
  "client_id": "本地唯一 id",
  "op": "create|signup|check_in",
  "scope_key": "g:公会名-规范化服务器",
  "status": "pending|acked|error",
  "error": null,
  "server_activity_id": null,
  "payload": {},
  "created_at": "ISO8601"
}
```

`create` 的 `payload` 对齐 API：`title`、`description`、`starts_at`、`slots`、`category`、`instances`、`schedule_mode`、`host_name`、`host_realm`（桌面解析为 `host_character_id`）。

`signup`：`activity_id`（server id 或 pending 的 `client_id` 仅本地）、`status`、`role`、`note`。

`check_in`：`activity_id`。

### cache 条目

列表摘要：`id`、`title`、`starts_at`、`status`、`category`、`instances`、`schedule_mode`、`slots`、`host_character`、本人报名摘要（若有）。

## 桌面写回

监听 `WGA.lua` 变更后：

1. 解析 `activity_outbox_json`，对 `pending` 调 API。
2. 成功则 `acked` + `server_activity_id`；失败写 `error`。
3. `GET` 本会活动列表写入 `activity_cache_json` / `activity_meta_json`。
4. 写回：更新 `WGA.lua` 中上述字段，并写入同目录 `WGA_Bridge.lua`（`WGABridgeDB`）。主插件 Reload 时以 Bridge 的 ack/cache 为准合并，避免冲掉桌面确认。

玩家再 `/reload` 后可见「已同步」与服务器列表；UI 对 pending 显示「待上传」。需启用可选依赖插件 `WGA_Bridge`。

## 权限

见 [permissions.md](permissions.md)：正式成员可创建；编辑/取消 = 主持人用户或官员。
