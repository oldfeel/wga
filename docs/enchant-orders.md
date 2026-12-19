# 附魔订单（Enchant Orders）实现方案

> 状态：已实现（P0–P4 与后续扩展；2026-12-18，数据 build 1.60.1.71542）  
> 适用：WGA 插件 1.1.28-dev · 《魔兽世界：无限（Forever）》· Lua 5.1  
> 范围：纯插件、无服务端、无网络请求；订单仅通过**公会频道**的口令消息传播（测试模式只走 SAY，默认关闭）。  
> 定位：WGA 主体是**服务公会**；本功能只做公会内部协作，不走交易/世界等公开频道。  
> 阅读说明：正文保留设计意图；与实现不一致处已在 §0.1 标注「已调整」，仍未完成的事项集中在 §0.2。

## 0. 决策一览

| 项 | 决定 |
|----|------|
| 产品定位 | 服务公会：寻求组队是给公会拉新的广告位；附魔订单同样只服务公会，仅走公会频道 |
| 默认窗口 | 保持现有默认**小窗**（只含寻求组队）；订单页仅大窗可见。是否改默认大窗为条件性决策，见 §1.4 |
| 传播方式 | 公会频道 `SendChatMessage(text, "GUILD")` / `CHAT_MSG_GUILD` |
| 消息格式 | 附魔 `WGAE1 <orderId> <enchantId> <mats> <slot>`（5 段）；物品强化 `WGAE2 <orderId> I <itemId> <mats> <slot>`（6 段） |
| 订单 ID | 16 位小写十六进制（时间 + 会话序号 + 名称哈希），见 §5 |
| 存档 | `WGADB.enchant_orders`，不进快照 JSON、不接桌面端 |
| 过期 | 2 小时（自创建/最后一次广播起算），可重新广播（间隔 ≥10 分钟、最多 3 次） |
| 备注 | 仅本地保存订单作者**前后各 2 条**同作者公会留言，截断 120 字 |
| 角色面板 | 已调整：不新建独立窗口，改为在「角色」页签已有装备格旁显示附魔标记 |
| 订单页签 | 主窗口新增 `orders` 页签，含「我发起的 / 公会订单」；后续加入筛选、搜索与分页 |
| 可用附魔 | 某装备部位**可以附**的附魔列表（用于求助，不做专业能力匹配） |
| 静态数据 | 已调整：wago.tools（`wowf` = Forever）DB2 导出 → `scripts/gen-enchant-data.mjs` → `EnchantData.lua` |
| 战斗发送 | 已调整：广播按钮战斗中置灰禁用；outbox 队列与脱战补发保留 |
| 测试模式 | 新增：默认关闭；开启后广播/监听走 `SAY`，订单标 `test`，退出后不影响正式数据 |

---

## 0.1 实现状态与偏差（2026-12-18）

| 项 | 状态 | 位置 / 说明 |
|----|------|-------------|
| 协议编解码、长度与字段校验、异常丢弃 | 已完成 | `EnchantOrders.lua` Format/Parse |
| 16 位订单 ID、冲突重试 | 已完成 | 同文件 `EnchantNewOrderId` |
| 存档、迁移、200 条上限、48h 清理 | 已完成 | `EnchantEnsureDB` / `pruneOrders` |
| 公会监听、去重、作者冲突、限流、备注 | 已完成 | `processChat`、`collectBefore/After` |
| 2h TTL、重播 ≥10min、≤3 次、60s ticker | 已完成 | `EnchantBroadcast` / `EnchantTick` |
| 战斗入队、脱战补发、`/reload` 持久化 | 已完成 | `EnchantFlushOutbox` |
| 订单页签、角标、筛选、搜索、分页 50 | 已完成 | `EnchantUI.lua`、`ActivityUI.lua` |
| 角色侧附魔入口 | 已调整：装备格标记 + 浮层选择器 | `EnchantCharUI.lua`、`ArmoryUI.lua` |
| 小窗进入订单/角色页 | 已调整：自动切大窗后再进页签 | `ActivityUI.lua` `SetMainTab` |
| 静态数据 | 已调整：147 附魔 / 180 配方 / 31 物品强化；只存 ID 与数值，名称图标运行时取 | `EnchantData.lua` |
| 部位推导 | 已调整：`SpellEffect(53) → SpellEquippedItems` 掩码 | 生成脚本注释 |
| 物品强化（护甲片/马刺/瞄准镜） | 新增：只收永久效果（53），锻造/制皮/工程配方推导，`items` / `itemBySlot` | `scripts/gen-enchant-data.mjs` §8.6 |
| 选择器排序 | 已调整：按技能点数（配方所需技能）倒序，等值保持原顺序；专精推荐已移除 | `EnchantCharUI.lua` `EnchantOptionsForSlot` |
| 材料汇总与价格（Auctionator / 拍卖行扫价） | 新增 | `EnchantPrices.lua`、`EnchantUI.lua` |
| 密语发起人 / 复制订单文本 / 材料开关 | 新增 | `EnchantUI.lua`、`EnchantCharUI.lua` |
| 数据字段 `n/i/it/d`、独立角色窗口、窗口位置持久化 | 明确不做（P0 要求静态表只存 ID 与数值；后两项被后续需求推翻） | — |

## 0.2 待办（仍未完成）

- 选择器搜索框、「当前」chip、「已是当前附魔」拦截、空装备槽禁用下单。
- 物品数据未加载时的 `GET_ITEM_INFO_RECEIVED` 重试。
- 发送失败重试改为 10s/30s 退避；过期订单置底 0.5 透明度。
- `stats.dropped` 只保留最近 20 个原因键；`schema` 更新时在聊天框提示。
- `Snapshot.lua` 填 `enchant_id`（可选）；附魔数据版本在设置页展示（可选）；按作者筛选（可选）。
- P1/P2 的双端实机验收（同公会互发、皮肤/角标/小窗切换）。

---

## 1. 产品定位、目标与决策

### 1.1 产品定位

WGA 的主体是**服务公会**，不是面向全服的通用工具：

- **寻求组队**：定位是给公会拉新的「广告位」——借系统预组队板把外部玩家引流到公会，而不是做一个独立的全服组队工具。
- **附魔订单**：同样只服务公会内部协作。订单只通过 `GUILD` 频道传播，**不使用**交易频道、世界频道、寻求组队频道等公开频道；不承接跨公会撮合，也不做任何有偿代工/交易撮合。
- **取舍标准**：功能是否降低公会内部沟通成本、是否只影响本会成员。两条都满足才做；需要面向全服曝光的需求，优先交给「寻求组队」页承接。

### 1.2 目标

1. 比在公会频道里问「谁会附魔」更省事：把「我想要哪个部位的哪个附魔、是否自带材料」变成结构化订单，公会里装了插件的人自动收到。
2. 订单可用一键广播、可重新广播、可过期，界面内可读。
3. 收到订单时保留该角色前后几句公会留言作为备注，便于判断上下文。

### 1.3 非目标（明确不做）

- 不接服务端、不写桌面端/Web、不改 `WGA_Bridge`、不进入快照 JSON。
- 不做「谁会这个附魔」的专业/配方扫描与匹配。
- 不做自动密语、自动组队、自动交易、自动施法、自动接单。
- 不做身份认证/防伪签名；订单只是公告板信息，不驱动任何游戏动作。
- 不做离线补发：离线公会成员收不到订单（见 §11）。
- 不做全量聊天归档，备注仅窗口内少量同作者留言。
- 不做多语言数据切换；数据表按 zhCN 生成（英文名作为回退）。

### 1.4 条件性决策：默认窗口形态

**现状（本次不改）**：

- 主窗口有两套形态：**小窗**（只含寻求组队，约 620×540）与**大窗**（完整页签，顺序为寻求组队 / 公会活动 / 角色 / 订单 / 聊天 / 公会 / 设置）。
- 默认打开**小窗**：`addon/WGA/ActivityUI.lua` 的 `loadCompactWindow()` 在 `WGADB.ui.compact_window` 为 nil 时返回 `v ~= false`，即首次使用/无存档一律小窗；只有用户明确切过大窗（存档为 `false`）才用大窗。原因是除寻求组队外其他功能使用率很低，小窗更轻。
- 用户随时可点标题栏「公会活动」切到大窗；小窗没有页签栏，订单页签只在大窗可见（§9.1）。

**条件性决策**：

| 项 | 约定 |
|----|------|
| 触发条件 | 附魔订单上线后**被实际使用**：建议观察连续 2–4 周，每周有 ≥10 名不同公会成员通过插件发起或接收订单（阈值可在观察期结束后按公会规模调整） |
| 满足后动作 | 评估把**新用户默认形态**切到大窗；已有用户的选择保持不变 |
| 改哪里 | 只改 `addon/WGA/ActivityUI.lua` 的 `loadCompactWindow()`：`return v ~= false` → `return v == true`。语义为 nil（新用户/无存档）→ 大窗，显式 `true` → 小窗，显式 `false` → 大窗。同步更新 `.toc` 描述与 `CHANGELOG.md` |
| 未满足时 | 保持默认小窗，不做任何代码改动；订单功能仍可通过切大窗使用 |
| 明确不做 | 不做首次使用弹窗询问窗口形态；不按功能使用率自动切窗；不为附魔订单单独做小窗版界面 |

> 这是条件性决策，不是当前待办：实现附魔订单时默认窗口逻辑保持原样，观察数据后再单独评估。

---

## 2. 整体结构与数据流

### 2.1 文件划分

现有 `ActivityUI.lua` 顶层 `local` 已达 194 个（Lua 5.1 上限 200），不能再堆功能。附魔功能全部另开文件：

| 文件 | 职责 | 顶层 local 预算 |
|------|------|----------------|
| `addon/WGA/EnchantData.lua` | 生成数据：`WGA.ENCHANT_DATA`（id → 名称/图标/槽位/卷轴物品） | 由生成器产出，仅 1 个全局表 |
| `addon/WGA/EnchantOrders.lua` | 协议编解码、UUID、存档、公会监听、备注采集、过期、广播队列、命令 | ≤ 60 |
| `addon/WGA/EnchantUI.lua` | 主窗口「订单」页签（`Mount/Show/Hide/Refresh`） | ≤ 40 |
| `addon/WGA/EnchantCharUI.lua` | 「角色」页签装备格附魔标记 + 选择器 + 生成订单 | ≤ 50 |
| `scripts/gen-enchant-data.mjs` | 从 wow.tools 导出 CSV 生成 `EnchantData.lua` | — |

**不新增** `ActivityUI.lua` 的顶层 local：订单面板的实例引用保存在 `EnchantUI.lua` 内部，`ActivityUI` 只调用全局函数 `WGA.ShowEnchantOrdersPanel(frame)` / `WGA.HideEnchantOrdersPanel()` / `WGA.SetMainTabLabel(id, label)`。

依赖方向（禁止反向）：

```
EnchantData  ←  EnchantOrders  ←  EnchantCharUI
                      ↑                ↑
                  EnchantUI ───────────┘
                      ↑
                 ActivityUI（只调全局函数）
```

`.toc` 加载顺序（只列相对位置，其余不变）：

```text
ArmoryUI.lua        -- 现有：提供 WGA.SLOT_LABEL / ARMORY_*
EnchantData.lua     -- 新增：静态数据
EnchantOrders.lua   -- 新增：协议 / 存档 / 监听
EnchantCharUI.lua   -- 新增：独立角色面板
EnchantUI.lua       -- 新增：订单页签
ActivityUI.lua      -- 现有：页签定义与挂载
UI.lua              -- 现有
```

### 2.2 运行时数据流

```
┌────────────────────┐  选附魔生成订单   ┌──────────────────────────┐   广播（脱战队列）   ┌───────────────────────────┐
│ 角色面板            │ ───────────────→ │ WGADB.enchant_orders      │ ──────────────────→ │ SendChatMessage(text,      │
│ EnchantCharUI      │                  │ .orders[id] (mine=true)   │                     │ "GUILD")                   │
└────────────────────┘                  └──────────────────────────┘                     └─────────────┬─────────────┘
                                                    ▲                                                   │ 公会频道
                                                    │ 写入/更新                                          │
┌────────────────────┐   渲染列表/详情    ┌─────────┴────────────────┐   解析/校验/防刷    ┌─────────────▼─────────────┐
│ 订单页签            │ ←──────────────── │ .orders + 备注环形缓冲    │ ←────────────────── │ CHAT_MSG_GUILD            │
│ EnchantUI          │                  │ EnchantOrders            │                     │ EnchantOrders             │
└────────────────────┘                  └──────────────────────────┘                     └───────────────────────────┘
                                                    │ 60s ticker
                                                    ▼
                                              过期标记 / 清理
```

关键点：

- **订单只存在本地**：广播出去的消息是唯一传播载体；接收方靠重放格式重建订单。
- **备注不上传**：备注只写入本机 `WGADB`，不进入广播文本。
- **单向**：接收方无法回执「已接单/已完成」；状态仅本地可见。

### 2.3 硬约束

| 约束 | 影响 | 应对 |
|------|------|------|
| 频道消息 ≤ 255 字符 | 格式必须精简 | 固定 5 段 token，约 40 字符（§3.3） |
| 战斗中 `SendChatMessage` 受限 | 无法即时广播 | 禁用按钮 + 入队，脱战补发（§10.1） |
| Lua 5.1 无 uuid / bit 库 | 无法直接生成 UUID | 时间 + 序号 + 哈希拼十六进制（§5） |
| 11.x secret value | 作者/频道名可能不可读 | 复用 `plainString` 探测 + `pcall` 整条降级（§3.5） |
| `ActivityUI` local 接近上限 | 不能加局部变量 | 新文件 + 全局挂载函数（§2.1、§9.4） |

---

## 3. 频道协议

### 3.1 消息格式

```
WGAE1 <orderId> <enchantId> <mats> <slot>        -- 附魔
WGAE2 <orderId> <kind> <enhanceId> <mats> <slot> -- 物品强化（kind = I）
```

示例：

```
WGAE1 1a2b3c4d5e6f7081 3693 1 BACK
WGAE2 1a2b3c4d5e6f7081 I 7969 1 FEET
```

| 段 | 名称 | 规则 |
|----|------|------|
| 1 | 前缀/版本 | `WGAE1`（附魔）或 `WGAE2`（物品强化）。大小写不敏感匹配，发送恒为大写 |
| 2 | 订单 ID | 16 位小写十六进制 `^[0-9a-f]{16}$`，见 §5 |
| 3 | 附魔 ID / 类型 | `WGAE1`：附魔 ID（十进制正整数，1–9,999,999，对应 `SpellItemEnchantment.ID`）；`WGAE2`：类型标记 `I` = 物品强化（预留 `E` 表示附魔，当前不发送） |
| 4 | 材料 | `1` = 发布者自带材料；`0` = 需要制作者提供材料（`WGAE2` 中为第 5 段） |
| 5 | 装备部位 | 插件槽位码：`HEAD/NECK/SHOULDER/BACK/CHEST/SHIRT/TABARD/WRIST/HANDS/WAIST/LEGS/FEET/FINGER1/FINGER2/TRINKET1/TRINKET2/MAINHAND/OFFHAND/RELIC`（`WGAE2` 中为第 6 段） |

`WGAE2` 的强化 ID 是产物物品 ID（`EnchantData.items` 的键），例如 `7969` = 秘银马刺。

设计说明：

- 用**空格**分隔而非 `|`：聊天框可读、复制不易出错，解析用 `%S+` 即可。
- 不含角色名/服务器：作者取自 `CHAT_MSG_GUILD` 事件参数，天然受公会域约束。
- 不含附魔名称：名称由本地数据表还原，避免本地化差异和长度膨胀。
- 不含备注：备注仅本地采集。
- `slot` 必填：同一附魔可能对应多个部位（戒指、武器），接收方不能只靠附魔 ID 推断。

### 3.2 为什么需要 slot

`SpellItemEnchantment` 只描述附魔本身，戒指两个槽位、主副手武器、以及部分跨部位附魔会让「附魔 ID → 部位」不唯一。订单里带上发布者实际要附的部位，接收方 UI 才能准确显示「背部 · 附魔披风 - 强效敏捷」。

### 3.3 长度预算

| 组成 | 最大字符 |
|------|---------|
| 前缀 `WGAE1` / `WGAE2` | 5 |
| 空格 ×4 / ×5 | 4 / 5 |
| 订单 ID | 16 |
| 附魔 ID / 类型标记 | 7 / 1 |
| 强化 ID（物品 ID，6 位） | 6 |
| 材料标记 | 1 |
| 部位码（`SHOULDER` 8 位最长之一） | 8 |
| **合计** | **附魔 41 / 物品强化 42** |

远低于 255，为未来版本扩展（如 P4 追加物品链接）留出余量；解析严格按段数校验（见 §3.7）。

### 3.4 发送

```lua
SendChatMessage(text, "GUILD")
```

- 不加入自建频道、不依赖 `ActivityChannel.lua`。
- 发送前做长度断言（`#text <= 255`），超长直接本地报错，不发。
- 发送后本地记录 `last_broadcast_at`、`broadcasts`、`last_result`；不依赖客户端回显（有的端不回投自己的消息）。

### 3.5 接收与校验流程

```
CHAT_MSG_GUILD(text, author, ...)
  ├─ pcall 包裹整条处理（secret value 兜底）
  ├─ plainString(text/author)：secret 或空 → 丢弃
  ├─ 前缀快速判断（首 5 字符，大小写归一后比较；失败即当普通留言入环形缓冲）
  ├─ 普通留言 → 进备注环形缓冲，并尝试追加「之后」备注；订单行不入缓冲
  ├─ 按段解析 + 逐字段校验（§3.7）
  ├─ 作者域检查：作者键为空 / "?" → 丢弃
  ├─ 自回环：author_key == 本角色键 → 忽略（自己的订单已在 mine）
  ├─ 去重：id 已存在 → 同作者则刷新时间；不同作者 → 丢弃
  ├─ 防刷限流（§3.6）
  ├─ 写入/更新 orders[id]，必要时补备注
  └─ 通知 UI 刷新（WGA.RefreshEnchantOrders / 角标）
```

`plainString` / `isSecretValue` 直接从 `ActivityChannel.lua` 复制（该文件为私有局部函数，不导出）；副本保持逐字一致，便于日后统一抽公共库。整个 `OnEvent` 用 `pcall`，单条异常只丢当前消息。

### 3.6 防刷

本地限流只为抑制界面噪音，不承担安全职责：

| 规则 | 阈值 | 超限处理 |
|------|------|---------|
| 单作者新增订单 | 10 分钟 5 条（按新 id 计） | 丢弃，debug 计数 |
| 全公会新增订单 | 10 分钟 60 条 | 丢弃，debug 计数 |
| 同 id 刷新 | 30 秒 1 次 | 忽略本次刷新 |
| 订单总量 | 200 条 | 先清过期最旧，再清收到最旧 |
| 备注缓冲 | 12 条环形 | 覆盖最旧 |

### 3.7 异常消息丢弃规则

除标注「接受」外，全部**静默丢弃**（不刷聊天框），仅 `settings.debug = true` 时 `print` 一次原因，且同一原因 60 秒最多打印 1 次。

| 情况 | 处理 | debug 原因码 |
|------|------|-------------|
| 非 `CHAT_MSG_GUILD` | 不进入解析 | `event` |
| 文本/作者为 secret 或空 | 丢弃（也无法比较） | `secret` |
| 长度 > 255 | 不进订单解析 | `too_long` |
| 前缀不是 `WGAE1` / `WGAE2` | 不进订单解析（普通留言仍入备注缓冲） | `prefix` |
| 段数 ≠ 5（v1）/ ≠ 6（v2） | 丢弃 | `field_count` |
| 订单 ID 非 16 位十六进制 | 丢弃 | `id` |
| v2 类型标记不是 `I` / `E` | 丢弃 | `kind` |
| 附魔 ID / 强化 ID 非正整数或越界 | 丢弃 | `enchant` / `item` |
| 材料段非 `0/1` | 丢弃 | `mats` |
| 部位码不在已知集合 | 丢弃（未知部位靠版本升级） | `slot` |
| 作者键为空 / `"?"` | 丢弃 | `author` |
| 同 id 已绑定其他作者 | 丢弃（防顶替） | `author_conflict` |
| 同 id 同作者 | 接受：刷新 `received_at/expires_at` | — |
| 附魔 ID 本地数据表查不到 | **接受**，UI 显示 `附魔 #<id>` | `unknown_enchant`（提示级） |
| 触发限流 | 丢弃 | `rate_limited` |
| 自己的消息回环 | 忽略 | `self_echo` |

> `unknown_enchant` 必须接受：数据表可能落后于客户端，丢单比显示 `#id` 更糟。

### 3.8 版本演进

- 前缀版本号从 `WGAE1` 起步；`WGAE2` 用于物品强化（6 段，第 3 段为类型标记 `I`/`E`）。
- 解析器同时接受 v1 和 v2；未带 `kind` 的旧订单按附魔处理，旧版本客户端会丢弃 `WGAE2`（`prefix`），不影响附魔订单互通。
- 不做「尾字段可忽略」的宽松解析，避免脏数据被误认成订单。
- 后续再加字段时升到 `WGAE3`，并在本文档记录。

### 3.9 测试模式（实现新增，默认关闭）

一个人验证整条链路时使用，不影响公会成员：

| 项 | 行为 |
|----|------|
| 开关 | `/wga enchant test`，状态存 `settings.test_mode` |
| 广播 | 开启后 `SendChatMessage(text, "SAY")`，不要求公会身份 |
| 监听 | 只在测试模式解析 `CHAT_MSG_SAY`；自己 SAY 的回环也接收，形成完整闭环 |
| 标记 | 订单带 `test = true`，列表标题前缀 `[测试]`，tooltip 标明「只走 SAY 频道」 |
| 退出 | 不再解析 SAY，清空未发送的 SAY 队列；测试订单从列表与角标隐藏但保留数据 |
| 正式数据 | `CHAT_MSG_GUILD` 始终按正式订单处理，与测试模式开关无关 |

---

## 4. 订单模型与生命周期

### 4.1 状态机

```
（角色面板选附魔）
        │
        ▼
      draft ──广播成功──→ sent ──2h──→ expired
        │                  │  ▲
        │                  │  └── 重新广播（≤3 次，间隔 ≥10min，顺延 2h）
        │                  │
        └──发送失败/重试耗尽──→ failed ──手动重试──→ sent

（公会收到的订单）
      open ──2h──→ expired ──48h──→ 删除
        └──标记完成──→ done
```

- `mine = true` 的订单才有 `draft/failed` 与「广播」按钮。
- `mine = false` 的订单只有 `open/done/expired`，无广播能力（避免替别人转发造成误传）。

### 4.2 过期与重新广播

| 规则 | 值 | 说明 |
|------|----|------|
| TTL | 120 分钟 | 从 `created_at`（自己的）或 `received_at`（收到的）起算 |
| 重新广播间隔 | ≥600 秒 | 按钮倒计时，未到时间禁用 |
| 最多广播次数 | 3 | 用尽后只能新建订单（新 id） |
| 重新广播效果 | `expires_at = now + TTL`，`broadcasts + 1` | 接收方同 id 刷新 `received_at/expires_at` |
| 检查周期 | 60 秒 ticker | 只标状态、不立刻删数据 |
| 清理 | 过期 48 小时后删除 | 或超过 200 条时优先清理过期最旧 |

过期订单默认隐藏，勾选「显示过期」后才列出；数据保留到 48 小时清理。置底 + 0.5 透明度的原设计未实现（见 §0.2）。已完成订单按后续需求直接从列表移除、不计角标。

### 4.3 去重与合并

- 主键 `orders[orderId]`；同 id 同作者视为同一条订单，只更新时间，不重复插入。
- 同 id 不同作者：丢弃后来者（`author_conflict`），防止别人复用 id 顶替他人订单。
- 不做「id 归属全局唯一」的服务端保证；这是纯本地尽力而为的去重。

### 4.4 排序

UI 排序固定为：`open/draft/sent` 在前（按时间倒序）→ `failed` → `expired/done`（置底，时间倒序）。不随机、不按作者聚簇。

---

## 5. 订单 ID 生成

### 5.1 方案

16 位小写十六进制，语义上接近 UUID（时间有序 + 会话唯一 + 身份散列），但不是 RFC 4122：

```
[ 时间 32 位 ][ 会话序号 16 位 ][ 名称哈希 16 位 ]
   8 hex          4 hex             4 hex
```

- **时间**：`os.time()`（秒）低 32 位，拆成两个 16 位分别格式化，避免 `%x` 对 >2^31 的行为差异。
- **会话序号**：登录时用「时间 + 角色名 + 服务器 + `GetTime()` 小数」做 `hash16` 播种，取值 `% 4096`，每生成一单 +1（模 65536）。本客户端移除了 `math.randomseed` / `math.random`，**不能**依赖随机数。同会话 65536 单内不重复。
- **名称哈希**：`hash16(name|realm|time|seq)`，多项式滚动哈希（乘数 131、模 65536），全程整数 < 2^53，Lua 5.1 精确。

### 5.2 参考实现

```lua
local seq = 0

local function hex4(n)
  return string.format("%04x", n % 65536)
end

local function hash16(s)
  local h = 5381
  for i = 1, #s do
    h = (h * 131 + s:byte(i)) % 65536
  end
  return h
end

function WGA.EnchantInitOrderSeq()
  local name = (UnitName and UnitName("player")) or "?"
  local realm = (GetRealmName and GetRealmName()) or ""
  local t = (os.time and os.time()) or 0
  -- 本客户端无 math.randomseed / math.random：改用整数哈希播种
  local extra = type(GetTime) == "function" and string.format("%.3f", GetTime()) or ""
  seq = hash16(t .. "|" .. name .. "|" .. realm .. "|" .. extra) % 4096
end

function WGA.EnchantNewOrderId(salt)
  local name = (UnitName and UnitName("player")) or "?"
  local realm = (GetRealmName and GetRealmName()) or ""
  local t = (os.time and os.time()) or 0
  local mix = hash16(string.lower(name) .. "|" .. realm .. "|" .. t .. "|" .. seq ..
    "|" .. tostring(salt or ""))
  local id = hex4(math.floor(t / 65536)) .. hex4(t) .. hex4(seq) .. hex4(mix)
  seq = (seq + 1) % 65536
  return id
end
```

### 5.3 冲突处理

- 生成后先查 `orders[id]` 是否存在；存在则 `salt` 换一个重试，最多 5 次，仍冲突则报错并放弃（实际不会发生）。
- 跨会话同秒且序号相同、哈希又相同的概率约为 `1/4096 × 1/65536`，可忽略；订单还受「同 id 不同作者丢弃」保护。
- ID 前缀是时间，天然按时间排序，便于排查和 UI 稳定排序。

---

## 6. 备注采集

### 6.1 环形缓冲

模块内维护**内存**环形缓冲（不入库）：

```lua
ring = { { t = os.time(), key = "作者小写", author = "作者", text = "..." }, ... }  -- 最多 12 条
```

先做前缀判断：普通公会留言入 ring（最多 12 条）；订单格式的消息不入 ring，避免备注里出现 `WGAE1 ...` 噪音。

### 6.2 采集边界

| 项 | 规则 |
|----|------|
| 采集对象 | 仅订单**作者本人**的留言（同 `author_key`） |
| 之前 | 最多 2 条，且在订单消息前 90 秒内 |
| 之后 | 最多 2 条，订单消息后 60 秒内到达 |
| 其他作者 | 不采集（避免把别人的话算到订单作者头上） |
| 单条长度 | 120 字符，超出截断并置 `note_truncated` |
| 时间显示 | UI 用 `os.date("%H:%M", t)` 本地时区 |
| 插件加载前 | 无法回溯（客户端不提供历史），只能采到登录后的消息 |
| 订单本人 | 自己发起的订单不采集备注 |

「之后」的实现：接受订单时记录 `after = { id = orderId, key = authorKey, until = now + 60, left = 2 }`，后续公会消息命中则追加；窗口结束或满 2 条即清空。窗口状态只在内存，`/reload` 后未完成的「之后」采集自然丢失（已采到的备注已入库）。

### 6.3 存储形态

```lua
note = {
  { t = 1765999950, text = "今晚公会团结束后都在线" },
  { t = 1766000012, text = "材料我出，谢谢" },
},
note_truncated = false,
```

按时间升序保存；UI tooltip 逐行展示。备注不参与去重、不随广播发送、不写快照。

---

## 7. 存档结构（`WGADB.enchant_orders`）

### 7.1 结构

```lua
WGADB.enchant_orders = {
  schema = 1,
  settings = {
    ttl_minutes = 120,
    rebroadcast_gap_sec = 600,
    max_broadcasts = 3,
    capture_notes = true,
    note_before_sec = 90,
    note_after_sec = 60,
    note_max_before = 2,
    note_max_after = 2,
    note_line_chars = 120,
    max_records = 200,
    prune_after_hours = 48,
    debug = false,
  },
  ui = {
    last_slot = "HEAD",
    mats = true,          -- 角色面板「我自带材料」默认勾选
    show_expired = false,
    char_pos = nil,       -- { point, x, y }（P4 可选）
  },
  -- 每个角色隐藏 / 收藏的配方：键 = 小写「角色名@服务器」；值 = { ["e:<附魔ID>"] = true, ["i:<物品强化ID>"] = true }
  hidden = {
    ["角色名@服务器"] = { ["e:7646"] = true },
  },
  favorite = {
    ["角色名@服务器"] = { ["e:7646"] = true },
  },
  orders = {
    ["1a2b3c4d5e6f7081"] = {
      id = "1a2b3c4d5e6f7081",
      enchant_id = 3693,
      slot = "BACK",
      mats = true,
      mine = false,
      author = "某某",
      author_key = "某某",          -- lower(author)，去重/绑定用
      received_at = 1766000000,
      created_at = 1766000000,
      expires_at = 1766007200,
      status = "open",             -- draft|sent|failed|open|done|expired
      broadcasts = 0,
      last_broadcast_at = nil,
      last_result = nil,           -- "ok"|"combat"|"error:<msg>"
      note = {},
      note_truncated = false,
    },
  },
  outbox = {
    -- 战斗/失败待发队列（持久化，避免 /reload 丢失）
    { id = "1a2b3c4d5e6f7081", text = "WGAE1 ...", queued_at = 1766000000,
      reason = "combat", attempts = 0 },
  },
  stats = {
    accepted_total = 0,
    dropped = {},                 -- { prefix = 3, id = 1, ... }，仅 debug 用，可清空
  },
}
```

### 7.2 约定

- 表键是订单 ID，SavedVariables 直接持久化；不进 `last_json` / `chars_json`，不影响桌面端契约（`docs/snapshot-schema.md` 保持 `enchant_id: null`）。
- `outbox` 最多 10 条，超过丢弃最旧并提示。
- `stats.dropped` 仅保留最近 20 个原因键，避免长期膨胀。
- `schema` 大于当前版本时不写入，只读展示并在聊天框提示「存档来自更新版本」。

### 7.3 初始化与迁移

- 模块提供 `WGA.EnchantEnsureDB()`：补齐 `settings/ui/orders/outbox`，校正非法状态与缺失字段。
- 在 `WGA.InitEnchantOrders()`（`PLAYER_LOGIN`）调用一次；不依赖 `WGA.lua` 的 `defaults()` 膨胀。
- 已知旧值迁移：`status = "new"` → `"open"`；`mats` 缺失按 `true`；`note` 不是表则清空。

---

## 8. 附魔静态数据

### 8.1 数据来源

- 主表：wago.tools 的 **wowf（Forever）** DB2 导出（实现时 build `1.60.1.71542`），涉及 `SpellItemEnchantment`、`Spell`、`SpellReagents`、`SkillLineAbility`、`SpellEquippedItems`、`SpellEffect`、`ItemEffect`、`ItemXItemEffect`、`ItemSparse`。wow.tools 没有 Forever 产品。
- 所需技能：`SkillLineAbility` 的 `TrivialSkillLineRankLow/High` 在本服数据里会超过 300（十字军为 320/360），不可用；改为「教该配方的配方物品」的 `ItemSparse.RequiredSkillRank`（十字军 300、强效属性 300、骑术 250、烈焰 265），超过 300 的一律截到 300。
- 图标/名称：不写入数据表，运行时用配方法术 ID 调客户端接口取名称与图标。
- 部位：客户端没有 `ItemClass = 8`（Item Enhancement）物品，改为 `SpellEffect(Effect=53) → SpellEquippedItems` 的 `EquippedItemInvTypes` / `EquippedItemSubclass` 位掩码推导，见 §8.3。
- 材料：`SpellReagents` 按配方法术取物品 ID 与数量。
- 描述：未收录；tooltip 只显示名称、ID、部位、所需技能与材料。

### 8.2 生成脚本

`scripts/gen-enchant-data.mjs`：

```
输入：scripts/data/*.csv（首次运行自动从 wago.tools 下载，缓存不入库）
输出：addon/WGA/EnchantData.lua
命令：npm run gen:enchant-data [--refresh] [--build=1.60.1.71542]
```

生成物格式（实际）：

```lua
-- 自动生成，勿手改。source=wago.tools wowf build=1.60.1.71542 generated=2026-12-18
WGA.ENCHANT_DATA = {
  build = "1.60.1.71542",
  generated = "2026-12-18",
  slots = { "BACK", "CHEST", "WRIST", "HANDS", "FEET", "NECK", "MAINHAND", "OFFHAND" },
  byId = {
    [247] = {
      slots = { "BACK" },
      recipes = {
        BACK = { spell = 13947, mats = { { 2770, 2 } }, skill = { 1, 75 } },
      },
    },
  },
  bySlot = { BACK = { 65, 247, ... }, ... },
  items = {
    [7969] = { slots = { "FEET" }, spell = 9783, ench = 464, mats = { { 3860, 4 }, { 7966, 3 } }, skill = { 230, 250 } },
  },
  itemBySlot = { FEET = { 7969, ... }, ... },
}
```

字段：

| 键 | 含义 | 说明 |
|----|------|------|
| `build` / `generated` | 数据版本 | 客户端 build 与生成日期 |
| `slots` | 实际有附魔的部位 | 当前 8 个 |
| `byId[id].slots` | 可附部位 | 槽位码数组 |
| `byId[id].recipes[slot]` | 配方 | `spell` 配方法术 ID；`mats` 为 `{物品ID, 数量}` 数组；`skill` 为 `{所需技能, 所需技能}`（配方物品 `RequiredSkillRank`，上限 300）；`w = "2H"` 表示双手 |
| `byId[id].stats` | 属性加成 | `{ 代码 = 数值 }`，代码为 `STR/AGI/INT/STA/SPI/AP/SP/HEAL/CRIT/HIT/HASTE/DEF/DODGE/PARRY/BLOCK/ARMOR/RESIST`；只存代码与数值，用于属性摘要 |
| `bySlot[slot]` | 部位 → 附魔 ID 数组 | 生成时按 ID 升序预计算 |
| `items[id]` | 物品强化 | `slots` 可用部位；`spell` 物品使用法术；`ench` 应用后的附魔 ID；`mats` 材料；`skill` 所需技能；`stats` 属性（可选） |
| `items[id].manual` | 手工补录标记 | `true` 表示来自生成器内 `MANUAL_ITEM_ENHANCEMENTS`，不参与配方推导；当前 0 条 |
| `itemBySlot[slot]` | 部位 → 物品强化 ID 数组 | 生成时按 ID 升序预计算 |

名称与图标不落表：附魔用 `recipes[slot].spell`、物品强化用物品 ID，运行时调客户端接口，查不到显示 `附魔 #<id>` / `物品 #<id>` 与问号图标。

### 8.3 部位映射（实现）

- 掩码位：`1 << InventoryType`；武器按 `1 << ItemSubClassID` 区分单手/双手（双手配方带 `w = "2H"`）。
- 附魔实际收录 8 个部位：`BACK / CHEST / WRIST / HANDS / FEET / NECK / MAINHAND / OFFHAND`。
- 物品强化覆盖 `CHEST / HANDS / LEGS / FEET / MAINHAND / OFFHAND / RELIC`；只有远程武器配方的强化（如瞄准镜）归到第三武器槽 `RELIC`。
- 没有数据的部位（`HEAD / SHOULDER / WAIST / FINGER* / TRINKET* / SHIRT / TABARD`）在 UI 显示「该部位没有可用的附魔配方」。
- 设计稿中的 `ItemSubClass`（class 8）映射不适用于本客户端，已由上述掩码替代；`enchant-overrides.json` 未使用。

### 8.4 体积与降级

- 实际数据：146 条附魔 / 179 条配方 / 26 条物品强化（102 条附魔带属性），生成文件约 43 KB，启动解析开销可忽略，保持单文件。
- 超过 600 KB 时按 ID 区间拆分 `EnchantDataA.lua` / `EnchantDataB.lua`（`.toc` 顺序加载，`byId` 合并），不引入 LoadOnDemand 子插件。
- 数据表缺失某 ID：UI 显示 `附魔 #<id>` / `物品 #<id>` + 问号图标，订单仍可生成和广播（发布者本地有数据时不影响）。

### 8.5 数据刷新

- 每次 Forever 客户端大版本更新后重新导出并跑 `npm run gen:enchant-data`，在 `EnchantData.lua` 头部记录 build 与生成日期（当前 `build = "1.60.1.71542"`、`generated = "2026-12-18"`）。
- 版本字段已写入 `WGA.ENCHANT_DATA.build/generated`；设置页展示与更新提示仍是待办（见 §0.2）。

### 8.6 物品强化推导（实现）

护甲片、秘银马刺、瞄准镜等不是附魔专业配方，按下面的链推导（`scripts/gen-enchant-data.mjs`）：

```
ItemXItemEffect.ItemID          → 物品
ItemXItemEffect.ItemEffectID    → ItemEffect
ItemEffect.SpellID              → 物品使用法术
SpellEffect(Effect = 53 永久) → EffectMiscValue_0 = SpellItemEnchantment.ID
物品使用法术 → SpellEquippedItems 掩码 → 可应用部位（与附魔同一套 decodeSlots）
SpellEffect(Effect = 24, EffectItemType = 产物物品) → 配方法术
SpellReagents(配方法术) → 材料；配方物品 ItemSparse.RequiredSkillRank → 所需技能
```

- 只收 `SkillLineAbility.SkillLine` ∈ {164 锻造, 165 制皮, 202 工程}；同一产物有多个配方时取 `TrivialSkillLineRankLow` 最低的一条。
- 只收**永久**效果（`Effect = 53`）。临时效果（`54`，磨刀石/平衡石这类 buff）默认排除；生成脚本顶部 `ITEM_ENHANCEMENT_EFFECTS = new Set([53])` 就是开关，改成 `new Set([53, 54])` 即可加回来。
- 推导漏掉的少量条目可写进 `MANUAL_ITEM_ENHANCEMENTS` 手工补录，每条必须带 `manual = true`；当前推导已覆盖全部目标品类，手工清单为空。

---

## 9. UI 结构

### 9.1 订单页签（`EnchantUI.lua`）

挂载方式与 `ChatHubUI.lua` 一致：`Widgets:Panel(parent)`，锚点：

```lua
p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
```

**与小窗的关系**：主窗口默认是小窗，小窗只有寻求组队、不显示页签栏，因此订单页签**只在大窗可见**（见 §1.4）。实现：

- 小窗下进入 `orders` 或 `chars`（附魔标记所在页签）时，`WGA.SetMainTab` 先切回大窗（`rememberWindowSize` → `compactWindow = false` → `rememberCompactWindow(false)` → `applyCompactLayout`），再进页签；
- `/wga orders`、`/wga enchant` 等入口都复用这条路径，`EnchantUI` 不直接操作窗口状态；
- 其他非 `lfg` 页签在小窗仍回落寻求组队。

布局：

```
┌────────────────────────────────────────────────────────────────────────────┐
│ 附魔订单   3 个进行中              [显示过期][清理过期][材料清单(2)]        │
├──────────────────────────┬──────────────────────────┬──────────────────────┤
│ 我发起的                 │ 公会订单                 │ 订单详情              │
│ ┌──────────────────────┐ │ ┌──────────────────────┐ │ 强效敏捷              │
│ │[图标] 披风·强效敏捷   │ │ │[图标] 某某·披风·强效  │ │ 附魔 · 背部           │
│ │ 自带材料 待广播 [广播]│ │ │ 自带材料 5 分钟前 备注 │ │ 状态：进行中          │
│ └──────────────────────┘ │ └──────────────────────┘ │ 发起人：某某          │
│ …                        │ …                        │ 材料清单 …            │
└──────────────────────────┴──────────────────────────┴──────────────────────┘
```

窄窗口（面板宽度 < 880）自动收起右侧「订单详情」，两列列表按剩余宽度铺开，不挤压成不可用；小窗模式仍只有寻求组队，不出现本页签。

元素与行为（实现）：

| 元素 | 行为 |
|------|------|
| 标题行 | 显示进行中数量；`[材料清单]` 打开材料汇总与价格；`[显示过期]` 开关；`[清理过期]` 二次确认（`Widgets:Confirm`） |
| 筛选行 | 附魔名关键字、部位、材料、状态筛选，条件写入 `ui.filter` 持久化 |
| 我发起的行 | 附魔图标 + 名称、部位中文名、材料 chip、状态 chip、时间；右侧「广播 / 重新广播」 |
| 行选中 | 任意一列的行都可点击选中，选中行用 `rowSelected` 底色高亮；同一时间只选中一条。行是普通 `Frame`，本客户端**不支持给 Frame 设置 `OnClick`**（会抛 `Frame:SetScript(): Cannot assign script handler for 'onclick' (script type not supported by this object)`），因此选中走 `OnMouseUp`（只认左键），且行上的 `SetScript` / `EnableMouseWheel` 统一走 `safeScript` / `pcall` 兜底 |
| 订单详情 | 右侧面板展示所选订单：名称与类型（附魔 / 物品强化）、部位、状态、发起人、时间、是否自带材料、材料清单（每项名称 ×数量 · 缓存单价或「绑定 · 不可交易」/「无报价」）、备注逐行、订单 ID；未选中时提示去列表点选 |
| 广播按钮 | 战斗中置灰禁用，tooltip「战斗中无法发送，脱战后可发送」；未到间隔显示倒计时；用尽 3 次显示「次数用尽」 |
| 公会订单行 | 作者、附魔图标/名称、部位、材料、相对时间、备注；右上「密语」「复制」 |
| 备注 chip | 悬停 `GameTooltip` 逐行显示备注（含 `HH:MM`）；无备注不显示 |
| 完成 / 删除 | 完成即从列表移除且不计角标；删除需确认；均只改本地状态 |
| 过期 | 默认隐藏，勾选「显示过期」才列出；不做 0.5 透明度（待办） |
| 分页 | 每列首屏最多 50 条，其余「加载更多」 |
| 空状态 | 「还没有订单。到「角色」页签点装备格旁的附魔标记即可发起。」 |
| 刷新 | 模块解析成功/状态变化后调用 `WGA.RefreshEnchantOrders()`；面板未创建则跳过 |

状态色（只用现有主题角色，不新增色键）：

| 状态 | 颜色角色 |
|------|---------|
| 待广播 / 失败 | `warning` / `danger` |
| 已广播 / 完成 | `success` |
| 过期 | `muted` |
| 自带材料 / 求材料 | `accent` / `warning` |
| 普通文字 / 次要文字 | `text` / `muted` |
| 行悬停 / 选中 | `rowHover` / `rowSelected` |

### 9.2 角色页签装备格标记（`EnchantCharUI.lua`，已调整）

原设计的独立窗口已移除，改为在「角色」页签已有装备格上贴附魔标记：

- 只在查看**当前登录角色**（`is_self`）时显示；查看其他角色快照时全部隐藏。
- 装备行本身简化：只显示装备名字（含物品等级），部位标签与副行（如「皮甲 · 胸部」）都不再显示——部位由装备位本身表达；幻化等详情仍在悬停提示里。
- 标记 22×22（点击区域同步），按列贴在图标外侧且**不遮挡图标本体**：左列（图标靠行右缘）贴图标右侧，右列（图标靠行左缘）贴图标左侧，底部武器 / 副手 / 远程贴图标正下方（水平居中）；武器/远程格位内的图标与名称作为一组在各自格位内水平居中，整排仍按父级宽度平分三格。
- 只有 `bySlot` / `itemBySlot` 里存在候选的部位才显示加号占位；两者都没有且当前没有附魔的部位（肩、饰品、戒指、衬衫、战袍、圣物等）**不画标记**，已有附魔的部位仍显示附魔图标。
- 有附魔显示附魔图标（解析 `GetInventoryItemLink` 第 2 段；护甲片等物品强化会在附魔字段里显示对应 ID，按 `EnchantData.items` 反查名称）；无附魔显示淡色底 + 加号位，始终存在，不造成布局跳动。
- 装备变化（`PLAYER_EQUIPMENT_CHANGED` / `UNIT_INVENTORY_CHANGED`）自动刷新。
- 悬停：名称、类型（附魔/物品强化）、ID、部位、可附部位、所需技能、材料清单、双手提示；未附魔时提示可选项数。
- 点击：弹出该部位可用附魔浮层（附魔 + 物品强化混合，含图标、所需技能、材料种数、材料总价，可滚动）；只要该部位有附魔**或**物品强化就会打开（腿/远程这类只有护甲片/瞄准镜的部位同样可用）；行内「下单」按钮或整行点击都会 `WGA.EnchantCreateDraft` 生成草稿。
- 同 ID + 同部位 + 同模式已有未完成订单时直接复用并更新材料标记（替代原「60 秒防连点」）；此时该行按钮显示「已有订单」并置灰，点击只提示已有订单 ID 与状态，不重复生成。
- 入口：`/wga enchant`、设置页按钮 → 切到「角色」页签并高亮标记 1.2 秒；小窗下会先自动切大窗。
- 未实现：选择器搜索、「当前」chip、「已是当前附魔」拦截、空槽禁用、`GET_ITEM_INFO_RECEIVED` 重试（见 §0.2）。

数据来源全部走**实时 API**，不依赖快照，因此无需等待自动快照、也不会显示过期装备。

### 9.3 附魔选择器（实现）

- 浮层按部位列出可用项：附魔来自 `bySlot`，物品强化来自 `itemBySlot`，同一列表混合展示。每行三行文本：名称、**效果摘要**（有属性数据时显示属性，如 `敏捷+5 · 耐力+3`，五维相同合并为 `全属性+4`；没有属性数据时显示 `武器伤害` / `触发效果` / `永久强化` / `附魔效果`，不留空行）、**价格独占一行**（不与按钮抢右侧空间）。行高 54、行距 58，浮层宽度 420（按内容收窄，文本宽度按按钮组重新计算：400 − 图标 36 − 按钮组 144 − 间距 4 = 216px，过长截断）；行右端是垂直居中的按钮组，从右到左：**隐藏**（22×22 纯图标，最右）→ **收藏**（22×22 纯图标）→ **下单**（76×22）。
- 每行右侧有显式「下单」按钮（主色 contained），悬停提示「点击生成草稿订单（自带材料）并打开「订单」页签」并说明只走公会频道 / 测试模式走 SAY；整行点击仍可生成订单，两者共用同一个生成逻辑（`singlePress` 做 0.3 秒去重，避免行与按钮重复派发）。若该行已有未完成的同款订单（同类型、同 ID、同部位、同模式，复用 `WGA.EnchantFindDraft`），按钮文案变为「已有订单」、置灰，点击只提示订单 ID 与状态并打开「订单」页签，不会重复生成。
- 按钮**挂在浮框 `picker` 上**（不在滚动区内），锚到行右端构成一组：`隐藏` 贴行右缘 6px、`收藏` 在其左侧 5px、`下单` 再往左 5px，三者垂直居中；两个图标按钮与「下单」按钮共用同一个尺寸常量 `ROW_ICON_BTN = 22`（下单高度也取它），两者都直接锚到行（`RIGHT` + y=0），图标贴图在按钮内统一内缩 `ROW_ICON_INSET = 1`px 后铺满，真实收藏贴图与自绘星形兜底视觉中心一致（不做 `SetTexCoord` 裁剪）；`SetFrameLevel(picker+30/31)` 压过行与滚动区，滚动后由 `syncRowButtons` 按「行与滚动视口是否重叠」同步显隐（`OnVerticalScroll` / `OnMouseWheel` / `OnScrollRangeChanged` 都挂钩，并在浮框显示后再补一次同步，隐藏区那几行的按钮不会再漏显示）；`clearPickerRows` 会连同三个按钮和分割线一起销毁。行自身保留 `OnMouseDown` / `OnClick`，并按光标坐标兜底分区——只有落在按钮组的垂直带（行中心 ±11px）内且 X 在隐藏/收藏/下单区时才分发对应动作，其余位置算整行下单，避免按钮被别的控件挡住时误判。生成成功或命中已有订单后都会 `WGA.SetMainTab("orders")`（小窗自动切大窗）并刷新角标，聊天里给出订单 ID 与状态。
- 浮框标题下方独占一行的**搜索框**（`PICKER_TITLE_H = 26` + 搜索行 22 + 间距，滚动区从 `PICKER_HEADER` 开始）：按名称关键字做大小写不敏感的包含匹配，输入即筛，回车/失焦不改变结果，清空恢复完整列表。过滤发生在分组之前，因此「收藏置顶 → 普通 → 隐藏置底」的顺序与两条分割线（`已收藏（N）` / `已隐藏的配方（N）`）照常生效，计数按过滤后的结果算；无匹配时列表里显示「没有匹配「关键字」的配方 / 清空搜索框恢复完整列表」，标题显示「匹配 N / 共 M」。换部位会清空关键字，同一部位因收藏/隐藏/价格刷新重建时保留关键字。
- 点击链路有日志可查：行/按钮的 `OnMouseDown`、`OnClick`、隐藏切换、浮层打开、下单链路每一跳都会写入 `WGADB.debug.ui_log`（保留最近 40 条，含序号、行 ID、部位、点击分区、`GetMouseFocus` 焦点帧、行/按钮层级与按钮尺寸）。下单链路每跳都用 `pcall` 包住：失败写 `draft-fail` / `draft-step-fail` 并在聊天报「下单失败：<错误>」，成功写 `draft-created`（含订单 ID、去重命中 `existed`、存档是否真的写入 `stored`）、`draft-done`。游戏内 `/wga enchant uilog [条数]` 可直接打印，重载后也可从 `WTF/.../SavedVariables/WGA.lua` 读。
- 配方详情是自绘面板（`Widgets:Panel` + `Theme` 文本），与列表**刻意拉开对比**：纸面用更深的 `panelSoft`（浅色皮肤为 `#f3f6fa`，深色为 `#141b24`）、四周 1px 主色描边（深色绿 `accent`、浅色蓝 `accent`）、顶部 26px 标题底色（`rowSelected`）+ 标题用主色文字 + 分隔线，两种皮肤下都能和列表分开。宽度 300，逐行内容：名称、类型、**说明**、部位、属性、可附、技能、材料与单价、操作提示。说明优先取客户端配方法术描述；客户端没给说明时，由本插件**自行生成**一句可读文案（优先属性数据 → 名称关键词如威胁/武器伤害/马刺/瞄准镜/抗性/技能 → 材料 → 部位兜底），不复制任何第三方插件（如 DungeonsForeverProf，All Rights Reserved）的文案或数据。换行行先给足高度再按 `GetStringHeight` 实测收紧，并据此撑高面板，**不再截断成省略号**。层级为 `行层级 + 50`、strata `TOOLTIP`，压过列表与浮框；锚点自适应：优先行上方，空间不足放行下方，再不足放左侧，并 `SetClampedToScreen`。皮肤切换时由 `Theme:AddPaint` / `Theme:OnSkinChange` 重绘底色、描边、标题底色与分隔线；行 `OnLeave`、`closePicker` 都会隐藏详情。装备格悬停仍是原生 tooltip，但内容复用同一套行（`enchantDetailLines`）。
- 每行右端另有 22×22 **纯图标按钮**（直接用 `CreateFrame("Button")` 自建，不带 Widgets 按钮的底图与边框；图标用 `SetAllPoints` 铺满按钮，因此视觉居中，不再偏左上），贴图用**默认坐标**（不做 `SetTexCoord` 裁剪），悬停只提亮图标颜色。**隐藏**（最右）两态共用已验证存在的 `UI-Panel-MinimizeButton-Up`，隐藏态着绿；点击后该配方隐藏到列表最下方，与正常配方之间加一条「已隐藏的配方（N）」分割线，隐藏行文字变灰、整体半透明。**收藏**（隐藏左侧）优先用客户端真实的收藏 / 星标贴图（依次探测 `Interface\Common\FavoritesIcon`、`FavoritesIcon-Active`、`ReputationStar`，用 `GetFileIDFromPath` 返回的文件 ID 判活），**全部不可用时自绘八角星**（4 根 `SetColorTexture` 细条居中交叉，不依赖任何贴图文件），未收藏灰色、已收藏金色，不再使用团队标记图标；点击后该配方置顶，与普通列表之间加一条「已收藏（N）」分割线（样式与隐藏区一致、文案不同）。浮层标题会显示「，收藏 N，隐藏 M」。再点一次即恢复。悬停提示保留（说明当前角色下隐藏/收藏与不影响订单）。隐藏与收藏状态都**按角色**保存在 `WGADB.enchant_orders.hidden / favorite[角色名@服务器]`（键 `e:<附魔ID>` / `i:<物品强化ID>`），键为小写角色名 + `@` + 小写服务器名，切角色、跨服同名都不会串；旧存档里只有角色名的分组会在 `EnchantEnsureDB` 里自动补上当前服务器后缀。
- 金额统一用客户端 `Interface\MoneyFrame` 的金/银/铜图标拼接（`WGA.EnchantFormatMoneyIcon`：`|TInterface\MoneyFrame\UI-GoldIcon:12:12:0:0|t`），只显示非零单位，小额只有铜时直接显示铜，不出现「0金0银」；浮层行内、悬停详情的材料单价、材料汇总弹窗的逐行小计与「合计」都用这套显示。复制到剪贴板的纯文本仍用 `WGA.EnchantFormatMoney`（`12金3银`），避免把 `|T` 转义写进聊天/剪贴板。
- 不再提供「自带材料」勾选框：浮层生成订单统一按自带材料处理，存档里的旧偏好保留但界面不显示。
- 物品强化的名称/图标在运行时解析：名称优先物品名（`C_Item.GetItemNameByID` / `C_Item.GetItemInfo` / `GetItemInfo`），取不到时回退到配方法术名（`C_Spell.GetSpellInfo(item.spell)`），再取不到才显示 `物品强化 #ID`；图标优先物品图标，取不到回退配方法术图标（`C_Spell.GetSpellTexture`），最后用通用问号图标，不会留空。物品数据是异步的：未缓存时主动 `C_Item.RequestLoadItemData(id)`，并监听 `GET_ITEM_INFO_RECEIVED`——浮框只在有行仍在等物品名时重绘（分帧合并），同时刷新装备格附魔标记。
  - **注意 ID 语义**：装备链接里的附魔槽位对物品强化来说存的是**附魔 ID**（`items[].ench`，例如 `8489`），而 `items` / `itemBySlot` 的键是**物品 ID**（例如 `252462`）。两者数值可能撞到真实物品（`8489` 恰好是「猫笼(白猫)」），所以装备格标记会先把 `ench` 反查成物品 ID 再取名称；`WGA.EnchantGetDisplay(id, slot, "item")` 也做了同样的容错（传进来的是附魔 ID 时按 `items[].ench` 反查），详情里的 `item_id` 始终是解析后的物品 ID。

- 可做性判断（附魔与物品强化统一）：**所有材料都必须存在于客户端 `ItemSparse` 且有名称**，产物也必须存在（附魔看 `SpellItemEnchantment`，物品强化看产物物品）。配方物品不在 `ItemSparse` **不**作为过滤条件——本服大量真实配方（如 7646/7647 的配方物品 233998/233999）同样缺行，用它会误杀；因此判据只落在「材料是否真的存在、能否真的做出来」。
- 当前过滤结果：附魔 `7645`（附魔胸甲 - 活跃属性，材料 `234010`/`234011` 在 `ItemSparse` 无行）1 条，147 → 146 条附魔 / 180 → 179 条配方；物品强化 `233802`、`233803`、`235529` 3 条（31 → 28），再叠加未开放副本过滤 2 条（28 → 26）。
- 未开放内容过滤：生成器里的 `UNAVAILABLE_CONTENT` 按副本维护排除材料清单，当前把**熔火之心（MC）、黑翼之巢（BWL）、安其拉（AQ20/AQ40）、纳克萨玛斯（Naxx）**视为未开放（每个条目带 `open` 开关，副本开放后改成 `true` 一行即可放开）。
  - 命中材料：MC `17010` 炽热之核 / `17011` 熔岩之核 / `17012` Core Leather（熔火犬剥皮）；BWL `18562` 源质矿石 / `18563`、`18564` 逐风者禁锢之颅；AQ `20874`、`20879` 神像等 9 个；Naxx `22682` 冰冻符文 / `22733`、`22734` 埃提耶什碎片。
  - 实际过滤 2 条物品强化：`18251` 熔火护甲片（配方 22725 需 `17012`×3）、`18283` 比兹尼克精确瞄准镜（配方 22779 需 `17011`×2），物品强化 28 → 26 条；附魔侧当前无命中（179 条附魔配方的材料里没有出现任何团本材料 ID）。
- 口径参考（不照抄数据）：副本助手 `DungeonsForeverProf` 的每条配方带 `availability` 字段，全部 2553 条都手写成 `"live"`，代码只把 `== "live"` 视为可用（`ProfClientScan` / `ProfessionUI` 对非 live 条目隐藏或标 `clientUnavailable`）。也就是说它是**作者手工核对后的白名单标记**，不是从客户端数据推导的；本插件不读它的数据，改用自己的「材料可验证 + 副本未开放清单」推断。这些条目属于数据残留（客户端 ItemSparse 无对应行，副本助手 `DungeonsForeverProf` 的 1.60.1.71346 数据里也没有，且 7645 的同类兄弟法术 1213622/1213626 却在其数据中），玩家学不到也做不出。
- 材料总价：复用 `EnchantPrices` 的缓存价与 `WGA.EnchantGetPrice`（优先 Auctionator），打开浮层时按材料去重批量读取一次，不逐行触发拍卖行扫描；全部材料有价时显示合计，缺 1 种显示「该材料无报价」，缺多种显示「N 种材料无报价」，不显示 0 或估算值；悬停详情的每种材料后面也会标出单价或「无报价」。
- 缺价原因区分：生成器把 `ItemSparse.Bonding ≠ 0` 的材料写进 `EnchantData.bound_mats`。行内金额只算**可交易部分**，有绑定材料时**直接写材料实名并用顿号连接**（如 `5金 + 暗影之皮`、`无报价 + 暗影之皮、魔化皮`），不再出现「绑定材料」这种统称；非绑定部分也没价或全是绑定材料（无可算金额）时写「无报价 + 材料名」，不把绑定材料当成取价失败。材料名取 `WGA.EnchantItemName`，取不到时退回 `物品 #ID`；名称过长时按可用宽度截断。每种绑定材料的名称与数量仍在行悬停提示里（显示为「材料绑定 · 不可交易」）。当前数据有 4 个绑定材料：`12735`、`12753`、`13180`、`12938`，涉及 6 条附魔（`7646`、`7647` 手套与 `7664`、`7940`、`7942`、`7943`）共 9 条配方；物品强化侧无命中。
- 点击一条即生成草稿（无二次确认），随后自动切到「订单」页签；同类型 + 同 ID + 同部位 + 同模式已有未完成订单时直接复用并提示该订单。
- 排序：按技能点数（配方所需技能，`skill[1]`）**倒序**，等值保持原顺序（稳定）；技能点数缺失的置底。
- 已移除专精推荐标记与按专精排序；行内只保留属性摘要（效果类别），技能点数/可附部位/完整材料与单价仍在行悬停提示里。
- 生成订单时附魔走 `WGAE1`、物品强化走 `WGAE2`，两者共用同一套部位/材料/队列逻辑。
- 无可用项时提示「该部位没有可用的附魔配方」。
- 未实现：搜索框、「当前」chip、已是当前附魔拦截、空槽禁用（见 §0.2）。

#### 9.3.1 Auctionator 取价（实测 v360）

- 版本：`Auctionator.toc` 显示 `## Version: 360`，`## Interface: ... 16001`（Forever 走 `Source_Forever` / `Source_LegacyAH`）。
- 首选公开 API（第一个参数必须是插件名字符串，返回铜币，查不到返回 nil）：
  - `Auctionator.API.v1.GetAuctionPriceByItemID("WGA", itemID)`
  - `Auctionator.API.v1.GetAuctionPriceByItemLink("WGA", "item:<id>")`（ID 查不到时的回退，Forever 会展开 `gr:<id>:<后缀>` 键）
- 依次兜底：
  1. `Auctionator.Database:GetPrice(tostring(itemID))`，价格存放在条目的 `m` 字段（最近最低价，铜币）；`Auctionator.Database` 未建立时先调一次 `Auctionator.Variables.InitializeDatabase()`。
  2. 直读 `Auctionator.Database.db[tostring(itemID)].m`。
  3. `AUCTIONATOR_PRICE_DATABASE[realm][tostring(itemID)].m`；realm 键为 `<服务器> <阵营>`（实测存档键为 `PvP Alliance`，即 `GetRealmName()` + `" " + UnitFactionGroup("player")`），并优先使用 `Auctionator.State.CurrentRealm`；其他 realm 表会被扫描。
  4. realm 仍是 `serialized` 分片时，用 Auctionator 自带的 `LibStub("LibCBOR-1.0"):Deserialize(part)` 解一次并缓存（每张表只解一次）。
  5. 客户端拍卖行缓存：与 `DungeonsForeverProf` 相同的做法，读 `C_AuctionHouse.GetNumReplicateItems()` / `GetReplicateItemInfo(idx)`（第 3 个返回数量、第 10 个返回 buyout、第 17 个返回物品 ID，读不到 ID 时用 `GetReplicateItemLink`），单位价 = `buyout / count`，取同一物品的最低值；分帧扫描（每帧最多 400 条 / 6ms），结果只放内存，扫描完成后回调界面重绘。来源标记为「拍卖行缓存价」。
  6. 都没有才回退到客户端拍卖行异步扫价；界面按 `Auctionator 缓存价 / 拍卖行缓存价 / 当前拍卖行扫价 / 未知` 标注来源。
- 购物清单：与 `DungeonsForeverProf` 相同的接口——`Auctionator.API.v1.ConvertToSearchString(callerID, { searchString = 名称, isExact = true })` 生成搜索串，再 `Auctionator.API.v1.CreateShoppingList(callerID, 清单名, 搜索串数组)`；不再使用猜测的 `AddToShoppingList` 系列。
- 旧实现的问题：用猜测的函数名（`GetAuctionPrice` 等）、没传 callerID、直读序列化存档时用了不带阵营的 realm 键，且没有读客户端复制数据，导致一直显示「价格未知」。
- 客户端沙盒没有 `os` 库：所有时间戳改走 `WGA.NowEpoch()`（`time()` → `GetServerTime()` → `GetTime()`），日期格式化走 `WGA.FormatTime()`（全局 `date()`）；时间源回退到运行秒数、重启归零时按「已过期」处理（`age < 0` 视为失效）。
- 调试入口：
  - `/wga enchant price <物品ID>`：逐层打印 `API ID → API link → Database:GetPrice → Database.db → SavedVariables（含 realm 键与 serialized 状态）→ C_AuctionHouse 条数 → WGA.EnchantGetPrice`，并写入 `WGADB.debug.price_log`（最多保留 40 条）。
  - `/wga enchant price dump`：把 Auctionator 状态、realm 候选、复制数据条数、后台扫描进度和当前价格缓存（最多 100 条）写入同一个日志；重载后可直接读 WTF 下的 `WGA.lua`。

### 9.4 主题与组件

- 一律使用 `Widgets:Panel/Text/Button/Row/Input/Check/ScrollArea/Chip/Confirm` 与 `Theme:Color/ApplyText/SetColorTexture`。
- 不新增主题键；皮肤切换由 `Theme:AddPaint` / 登记表自动重绘。
- `Widgets:Button` 没有 `SetEnabled`，封装一个局部 `setEnabled(btn, on, tip)`：`btn:Enable()/Disable()` + `btn:SetAlpha(on and 1 or 0.45)` + 悬停 tooltip。
- 页签角标复用现有机制：在 `ActivityUI.lua` 新增全局 `WGA.SetMainTabLabel(id, label)`，内部做 `mainTabBar:SetTabLabel` + `layoutHeaderTabs(frame)` + `syncMainTabs()`；`EnchantUI` 调它把「订单」改成「订单·3」。不新增 `ActivityUI` 顶层 local。

---

## 10. 与现有代码的接入点

> 行号以当前仓库版本（WGA 1.1.26）为参考，实现时以符号为准。

| 文件 | 位置 | 改动 | 说明 |
|------|------|------|------|
| `addon/WGA/WGA.toc` | 文件列表 | 在 `ArmoryUI.lua` 之后、`ActivityUI.lua` 之前插入 `EnchantData.lua`、`EnchantOrders.lua`、`EnchantCharUI.lua`、`EnchantPrices.lua`、`EnchantUI.lua` | 数据最先，UI 最后；`EnchantCharUI` 依赖 `WGA.SLOT_LABEL`（`ArmoryUI.lua` 定义） |
| `addon/WGA/WGA.lua` | `PLAYER_LOGIN` 分支 | `if WGA.InitEnchantOrders then pcall(WGA.InitEnchantOrders) end` | 与 `InitChatStore` 并列 |
| `addon/WGA/WGA.lua` | `SLASH_WGA1` 处理 | 新增 `enchant` / `orders` 子命令；`help` 增两行 | 不加新顶层 local |
| `addon/WGA/ActivityUI.lua` | `C.MAIN_TABS` | 把 `角色` 调到 `公会活动` 与 `订单` 之间（寻求组队 / 公会活动 / 角色 / 订单 / 聊天 / 公会 / 设置） | 7 个页签，宽度仍够（`TabBar:Layout` 自适应） |
| `addon/WGA/ActivityUI.lua` | `loadLastMainTab` | 白名单加 `orders` | 否则重启回落到 `lfg` |
| `addon/WGA/ActivityUI.lua` | `WGA.SetMainTab` | 白名单加 `orders`/`chars`；`orders` 分支调用 `WGA.ShowEnchantOrdersPanel(f)`；小窗下 `orders`/`chars` 先自动切大窗（`rememberWindowSize` + `compactWindow=false` + `rememberCompactWindow(false)` + `applyCompactLayout`），其余页签仍回落 `lfg` | 不新增 `ordersPanel` local；切窗在 `SetMainTab` 内完成 |
| `addon/WGA/ActivityUI.lua` | `hideAllContent` | 加 `if WGA.HideEnchantOrdersPanel then WGA.HideEnchantOrdersPanel() end` | 切页签时隐藏 |
| `addon/WGA/ActivityUI.lua` | 新增全局函数 | `function WGA.SetMainTabLabel(id, label)` | 订单角标，复用 `mainTabBar`/`layoutHeaderTabs`/`syncMainTabs` |
| `addon/WGA/EnchantPrices.lua` | 新增 | Auctionator 价格探测（实测 v359：`API.v1.GetAuctionPriceByItemID(callerID, itemID)` / `GetAuctionPriceByItemLink`，`Database:GetPrice(dbKey)` 与 `AUCTIONATOR_PRICE_DATABASE[realm][id].m` 兜底）、30 分钟缓存、拍卖行异步扫价、购物清单 | 材料汇总的价格来源；失败明确提示 |
| `addon/WGA/Snapshot.lua` | `collectEquipment`（可选，P4） | 从 `link` 第 2 段填 `enchant_id` | **未做**（见 §0.2）；不填不影响本功能 |
| `addon/WGA/ChatStore.lua` | 不改 | 现只处理密语/自建频道，不复用 | 附魔订单独立监听公会事件 |
| `addon/WGA/ActivityChannel.lua` | 不改 | 复制 `isSecretValue/plainString` | 避免改动活动频道逻辑 |
| `addon/WGA/Theme.lua` / `Widgets.lua` | 不改 | 只用现有 API 与颜色角色 | 新 UI 自动跟随皮肤 |
| `addon/WGA_Bridge` | 不改 | 不新增字段 | 保持插件↔桌面契约不变 |

### 10.1 战斗中的发送

`SendChatMessage` 在战斗/受保护状态下可能被拒绝或静默失败，订单无法即时传播。处理：

1. 广播按钮在战斗中**置灰禁用**，tooltip「战斗中无法发送，脱战后可发送」；核心 `WGA.EnchantBroadcast` 仍保留战斗分支，用于命令、切窗瞬间进入战斗等边角情况：不调用 `SendChatMessage`，订单保持 `draft`、`last_result = "combat"`，推入 `outbox`（持久化，最多 10 条）。
2. 注册一次 `PLAYER_REGEN_ENABLED`；脱战后 `C_Timer.After(1.5, flush)`，逐条发送（间隔 2 秒），成功则出队并更新状态；`outbox` 为空时也会触发一次 UI 刷新，让按钮恢复可用。
3. 发送失败（`pcall` 返回 false 或返回错误）累计重试 3 次（间隔 2 秒），仍失败则 `status = "failed"`、`last_result = "error:<msg>"`，UI 可通过「广播」手动重试。原设计的 10s / 30s 退避未实现（见 §0.2）。
4. 影响说明：
   - 战斗中生成的订单在脱战前**不会**出现在公会频道；
   - 若战斗队列期间 `/reload` 或掉线，`outbox` 已持久化，下次登录尝试发送一次（`attempts` 上限 3，防刷屏）；
   - 无法检测「客户端静默丢弃」，因此只按调用是否报错判断成功；可在 debug 模式打印实际发送文本供人工核对。

### 10.2 命令

| 命令 | 行为 |
|------|------|
| `/wga enchant` | 切到「角色」页签并高亮装备格附魔标记（小窗先自动切大窗） |
| `/wga orders` | 打开订单页签（小窗先自动切大窗） |
| `/wga enchant test` | 切换测试模式（广播/监听走 SAY） |
| `/wga enchant new <附魔ID> <部位> [0|1]` | 直接用命令生成草稿订单 |
| `/wga enchant debug` | 切换解析日志 |
| `/wga enchant dump` | 打印最近 10 条订单（id/附魔/作者/状态） |
| `/wga enchant clear` | 清理过期记录（不发消息） |
| `/wga enchant help` | 命令帮助 |

`/wga help` 只加两行（`enchant` / `orders`）。

---

## 11. 实现边界与明确不做的事

| 边界 | 说明 |
|------|------|
| 无服务端、无历史 | 订单只在广播瞬间对在线公会成员可见；离线成员永远收不到，除非上线后有人再次广播（同 id 会刷新） |
| 无送达确认 | 无法知道谁收到、谁接单；「完成」只是本地标记 |
| 无身份认证 | 任何人可手打或伪造 `WGAE1` / `WGAE2` 消息、复用/伪造 ID；本地仅做「同 id 不同作者丢弃」 |
| 不自动交易 | 不密语、不邀请、不组队、不发起交易、不施放附魔；一切线下确认 |
| 不做能力匹配 | 不读玩家专业/已知配方，不判断「谁会附魔」、不把订单派给某人；静态表里的配方数据只用于展示与推荐标记 |
| 不做全量聊天归档 | 备注仅同作者前后各 2 条、≤120 字、仅本地 |
| 不改快照契约 | `equipment.enchant_id` 仍可为 `null`；订单数据不进 JSON、不上桌面端 |
| 不做多语言/多客户端 | 数据按 zhCN 生成；其他语言客户端显示回退名，不做切换 |
| 不做跨公会/跨服 | 只用 `GUILD` 频道；不加入自建频道、不发 `Say/Yell/Whisper/Party` |
| 不做公开频道曝光 | 附魔订单不进交易/世界/寻求组队频道；需要全服曝光的需求交给「寻求组队」页，不混入订单 |
| 不做自动重发风暴 | 手动最多 3 次、间隔 ≥10 分钟；登录补发最多 1 轮、`attempts` ≤3 |
| 不新增美术资源 | 图标用客户端 fileDataID；无数据时用 `INV_Misc_QuestionMark` |
| Lua 5.1 限制 | 不用 `goto`、位运算库、`utf8`；不新增 `ActivityUI` 顶层 local（剩余 6 个额度不动） |

---

## 12. 风险与兜底

| 风险 | 影响 | 兜底 |
|------|------|------|
| secret value（11.x/Forever） | 整条公会消息不可读 | `plainString` + `pcall`，单条丢弃不刷错 |
| `SendChatMessage` 战斗限制 | 广播延迟 | 脱战队列 + 持久化 + 按钮禁用提示 |
| 客户端限流/静默失败 | 消息未发出但本地以为成功 | 记录 `last_result`，允许手动重发；文档说明「不保证送达」 |
| 数据表过期 | 新附魔显示 `#id` | 接受订单；提示「附魔数据较旧」；提供生成脚本 |
| 伪装/冒用 ID | 顶替他人订单 | 同 id 不同作者丢弃；UI 显示作者；不做更强认证 |
| SavedVariables 膨胀 | 存档变大 | 200 条上限 + 48h 清理 + 备注截断 |
| 物品链接格式差异 | 读不到当前附魔 | 只取第 2 个数字段；失败显示「未知」；不影响下单 |
| 页签变多 | 顶栏拥挤 | `TabBar` 自适应测宽；实测 1080 宽足够；不够再缩短标签（如「订单」保持 2 字） |

---

## 13. 分阶段实施

每阶段可独立合并、独立验收；前两阶段不依赖 UI。

### P0 数据与协议（无 UI）

> 状态：已完成。

1. 写 `scripts/gen-enchant-data.mjs`，产出 `EnchantData.lua`（先跑一次，核对 20 个常见附魔的名称/图标/槽位）。
2. 新建 `EnchantOrders.lua`：`EnchantEnsureDB`、`Format/Parse`、`NewOrderId`、debug 命令。
3. 验收：
   - `/run print(WGA.EnchantFormatOrder({id="1a2b3c4d5e6f7081", enchant_id=3693, mats=true, slot="BACK"}))` 输出 ≤41 字符；
   - 对 15 组非法样例（§3.7）返回 nil + 正确原因；
   - 生成 1000 个 ID 无重复，长度恒 16。

### P1 监听、存储、备注与过期

> 状态：已完成（逻辑自测通过；双端实机互发待验，见 §0.2）。

1. `InitEnchantOrders`：注册 `CHAT_MSG_GUILD`、60s ticker、`PLAYER_REGEN_ENABLED`。
2. 备注环形缓冲与「前后各 2 条」窗口。
3. 去重、限流、容量清理、`/wga enchant dump`。
4. 验收：
   - 两端同公会互发，A 广播后 B 在 1 秒内入库；
   - 重复消息不重复插入；伪造作者冲突被丢弃；
   - 2 条前置留言 + 2 条后置留言正确入库，他人留言不入；
   - `/reload` 后订单与备注仍在；过期标记正确。

### P2 订单页签

> 状态：已完成（逻辑自测通过；实机皮肤/角标待验）。

1. `EnchantUI.lua`：`Mount/Show/Hide/Refresh`、角标。
2. 按 §10 完成 `ActivityUI` 接入（页签、白名单、切窗、隐藏、角标）。
3. 广播按钮 + 战斗队列 + 倒计时 + 完成/删除/清理。
4. 验收：
   - 页签切换、小窗模式、皮肤切换正常；
   - 广播文本与公会频道显示一致且 ≤255；
   - 战斗中按钮禁用，脱战自动发送且只发一次；
   - 角标数字随新订单变化。

### P3 角色面板与下单

> 状态：已完成（形态调整为「角色」页签装备格标记；选择器搜索等细节未做，见 §0.2）。

1. `EnchantCharUI.lua`：装备格标记、实时物品/附魔、浮层选择器、材料勾选（选择器搜索未做）。
2. 生成订单与「60 秒防连点」。
3. 验收：
   - 已附魔装备正确显示当前附魔图标/名称；
   - 选附魔即生成 `draft` 订单并出现在订单页；
   - 空槽/无数据部位按钮禁用且提示正确；
   - 2H 提示出现，不影响生成。

### P4 打磨（可选）

> 状态：部分完成——已做页签筛选/搜索/只看未过期、材料汇总与价格、密语/复制、分页；未做按作者筛选、`Snapshot.enchant_id`、数据版本展示（见 §0.2）。角色面板位置持久化不适用（无独立窗口）。

- 页签内搜索/只看未过期/只看某作者；
- `Snapshot.lua` 填 `enchant_id`，供桌面端后续展示；
- 角色面板位置持久化；
- 附魔数据版本展示与更新提示；
- 更新 `CHANGELOG.md` / `history.md` 与本文状态。

---

## 14. 验收清单（整体）

- [x] 订单格式在公会频道可复制、可手打，长度 ≤255。
- [x] 非法消息全部静默丢弃，登录期间不产生 Lua 错误。
- [x] 自己的订单可广播/重新广播，次数与间隔受限。
- [x] 收到的订单显示作者、部位、附魔、材料、备注。
- [x] 备注只含同作者前后各 2 条，超长截断。
- [x] 2 小时过期、48 小时清理、200 条上限生效。
- [x] 战斗中广播按钮禁用并进入队列（命令/边角情况），脱战后自动发送；`/reload` 不丢队列。
- [x] 角色页签显示实时装备与当前附魔；点附魔标记即生成订单。
- [x] 页签/角标/主题正常；小窗进入订单/角色页自动切大窗；默认窗口配置未改（§1.4）。
- [x] 快照 JSON、`WGA_Bridge`、活动频道逻辑零改动。
- [x] 未新增 `ActivityUI.lua` 顶层 local（新增的是全局函数）。
