# 附魔订单（Enchant Orders）实现方案

> 状态：设计稿（未实现，本文不含代码改动）  
> 适用：WGA 插件 1.1.26 · 《魔兽世界：无限（Forever）》· Lua 5.1  
> 范围：纯插件、无服务端、无网络请求；订单仅通过**公会频道**的口令消息传播。  
> 定位：WGA 主体是**服务公会**；本功能只做公会内部协作，不走交易/世界等公开频道。

## 0. 决策一览

| 项 | 决定 |
|----|------|
| 产品定位 | 服务公会：寻求组队是给公会拉新的广告位；附魔订单同样只服务公会，仅走公会频道 |
| 默认窗口 | 保持现有默认**小窗**（只含寻求组队）；订单页仅大窗可见。是否改默认大窗为条件性决策，见 §1.4 |
| 传播方式 | 公会频道 `SendChatMessage(text, "GUILD")` / `CHAT_MSG_GUILD` |
| 消息格式 | `WGAE1 <orderId> <enchantId> <mats> <slot>`（5 段，空格分隔） |
| 订单 ID | 16 位小写十六进制（时间 + 会话序号 + 名称哈希），见 §5 |
| 存档 | `WGADB.enchant_orders`，不进快照 JSON、不接桌面端 |
| 过期 | 2 小时（自创建/最后一次广播起算），可重新广播（间隔 ≥10 分钟、最多 3 次） |
| 备注 | 仅本地保存订单作者**前后各 2 条**同作者公会留言，截断 120 字 |
| 角色面板 | 新建独立窗口，不复用快照/英雄榜界面 |
| 订单页签 | 主窗口新增 `orders` 页签，含「我发起的 / 公会订单」 |
| 可用附魔 | 某装备部位**可以附**的附魔列表（用于求助，不做专业能力匹配） |
| 静态数据 | wow.tools `SpellItemEnchantment` 导出 → 生成 `EnchantData.lua` |
| 战斗发送 | 入队，脱战后自动补发；按钮同时禁用并提示 |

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

- 主窗口有两套形态：**小窗**（只含寻求组队，约 620×540）与**大窗**（完整页签，含寻求组队/公会活动/聊天/角色/公会/设置）。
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
| `addon/WGA/EnchantCharUI.lua` | 独立「角色装备」面板 + 附魔选择器 + 生成订单 | ≤ 50 |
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
WGAE1 <orderId> <enchantId> <mats> <slot>
```

示例：

```
WGAE1 1a2b3c4d5e6f7081 3693 1 BACK
```

| 段 | 名称 | 规则 |
|----|------|------|
| 1 | 前缀/版本 | 固定 `WGAE1`（Enchant v1）。大小写不敏感匹配，发送恒为大写 |
| 2 | 订单 ID | 16 位小写十六进制 `^[0-9a-f]{16}$`，见 §5 |
| 3 | 附魔 ID | 十进制正整数，1–9,999,999；对应 `SpellItemEnchantment.ID` |
| 4 | 材料 | `1` = 发布者自带材料；`0` = 需要附魔师提供材料 |
| 5 | 装备部位 | 插件槽位码：`HEAD/NECK/SHOULDER/BACK/CHEST/SHIRT/TABARD/WRIST/HANDS/WAIST/LEGS/FEET/FINGER1/FINGER2/TRINKET1/TRINKET2/MAINHAND/OFFHAND/RELIC` |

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
| 前缀 `WGAE1` | 5 |
| 空格 ×4 | 4 |
| 订单 ID | 16 |
| 附魔 ID（7 位） | 7 |
| 材料标记 | 1 |
| 部位码（`SHOULDER` 8 位最长之一） | 8 |
| **合计** | **41** |

远低于 255，为未来版本扩展（如 P4 追加物品链接）留出余量；v1 解析必须严格 5 段（见 §3.7）。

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
| 前缀不是 `WGAE1` | 不进订单解析（普通留言仍入备注缓冲） | `prefix` |
| 段数 ≠ 5 | 丢弃 | `field_count` |
| 订单 ID 非 16 位十六进制 | 丢弃 | `id` |
| 附魔 ID 非正整数或越界 | 丢弃 | `enchant` |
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

- 前缀版本号从 `WGAE1` 起步；未来加字段用 `WGAE2`，v1 解析器遇到未知前缀直接丢弃，不尝试兼容。
- 不做「尾字段可忽略」的宽松解析，避免脏数据被误认成订单。
- v1 若真要扩展，只能改 `WGAE2` 并在文档记录。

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

过期订单在 UI 默认折叠/置底（可设置 `ui.show_expired` 显示，置灰 0.5 透明度），不直接删除，避免用户刚看到就消失。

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
- **会话序号**：登录时用 `math.random(0, 4095)` 播种，每生成一单 +1（模 65536）。同会话 65536 单内不重复。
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
  local t = (os.time and os.time()) or 0
  math.randomseed((t % 100000) + #name * 97)
  seq = math.random(0, 4095)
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

- 主表：wow.tools 的 **SpellItemEnchantment** 导出（按当前 Forever 客户端 build 导出 CSV，列名形如 `ID`、`Name_lang`、`ItemName_lang`、`Src_itemID`、`Effect_1_EffectArg`、`Condition_id`、`ReqSkill`、`ReqSkillRank` 等）。
- 图标：`Effect_1_EffectArg`（附魔效果法术 ID）→ `SpellMisc.SpellIconID` → `SpellIconFileData.IconFileDataID`；取不到时回退 `Src_itemID`（附魔卷轴物品）的 `ItemSparse.IconFileDataID`。
- 槽位：`Src_itemID` → `ItemSparse.ItemClass = 8`（Item Enhancement）与 `ItemSubClass`；按子类名映射到插件槽位，见 §8.3。
- 描述：可选拼接效果法术的 `Description_lang`，仅用于 tooltip；缺失时 tooltip 只显示名称/ID/部位。

### 8.2 生成脚本

`scripts/gen-enchant-data.mjs`：

```
输入：scripts/data/spellitemenchantment.csv（本地下载，不入库）+ 相关 Spell/SpellMisc/ItemSparse 导出
输出：addon/WGA/EnchantData.lua
```

生成物格式：

```lua
-- 自动生成，勿手改。source=wow.tools build=11.x.x.xxxxx generated=2026-12-18
WGA = WGA or {}
WGA.ENCHANT_DATA = {
  version = "2026-12-18",
  byId = {
    [3693] = { n = "附魔披风 - 强效敏捷", i = 135873, s = { "BACK" }, it = 38973, d = "永久性地为一件披风附魔……" },
    [1234] = { n = "附魔武器 - 双手武器", i = 135942, s = { "MAINHAND" }, w = "2H" },
  },
  bySlot = {
    BACK = { 3693, 3694 },
    MAINHAND = { ... },
  },
}
```

字段：

| 键 | 含义 | 说明 |
|----|------|------|
| `n` | 显示名 | 优先 `Name_lang`（zhCN），空则 `ItemName_lang` |
| `i` | 图标 | fileDataID（数字）优先；也可为 `Interface\Icons\xxx` 字符串 |
| `s` | 可附部位 | 槽位码数组，用于反查和校验 |
| `it` | 卷轴物品 ID | tooltip 可显示「卷轴：xxx」；缺省 nil |
| `w` | 武器限制 | `"1H"` / `"2H"` / nil；由卷轴物品的 `ItemSubClass` 或名称推断，仅武器附魔有值 |
| `d` | 描述 | 可选，已截断到 80 字 |

`bySlot` 在生成时预计算（按 ID 升序），运行时零遍历；UI 直接取数组。

### 8.3 部位映射（`ItemSubClass`，class 8）

| ItemSubClass 名称 | 插件槽位 |
|-------------------|---------|
| Head | `HEAD` |
| Neck | `NECK` |
| Shoulder | `SHOULDER` |
| Cloak / Back | `BACK` |
| Chest | `CHEST` |
| Wrist | `WRIST` |
| Hands / Gloves | `HANDS` |
| Waist / Belt | `WAIST` |
| Legs | `LEGS` |
| Feet / Boots | `FEET` |
| Finger / Ring | `FINGER1`、`FINGER2`（同时写入两个键） |
| Weapon / 1H / 2H | `MAINHAND`；同时写 `w = "1H"/"2H"`，UI 据此提示「双手附魔会覆盖副手」 |
| Shield / Off-hand | `OFFHAND` |

- 子类**名称**为权威；数字 ID 随 build 可能变化，生成器按 `ItemSubClass.db2` 的 `Name_lang` 匹配，避免硬编码数字。
- 匹配不到的名称写入 `scripts/data/enchant-overrides.json`（人工补丁表），生成时合并；该文件入库、体积小。
- `RELIC`、`SHIRT`、`TABARD`、`TRINKET*` 通常无附魔，`bySlot` 为空数组，UI 显示「该部位没有可用附魔」。

### 8.4 体积与降级

- 预估 3–8k 条，生成文件 300–800 KB；作为普通 Lua 文件在启动时解析，实测若不明显拖慢登录则保持单文件。
- 超过 600 KB 时按 ID 区间拆分 `EnchantDataA.lua` / `EnchantDataB.lua`（`.toc` 顺序加载，`byId` 合并），不引入 LoadOnDemand 子插件。
- 数据表缺失某 ID：UI 显示 `附魔 #<id>` + 问号图标，订单仍可生成和广播（发布者本地有数据时不影响）。

### 8.5 数据刷新

- 每次 Forever 客户端大版本更新后重新导出并跑 `npm run gen:enchant-data`，在 `EnchantData.lua` 头部记录 build 与生成日期。
- 版本号写入 `WGA.ENCHANT_DATA.version`，设置页「附魔数据」可显示来源与日期（P4）。

---

## 9. UI 结构

### 9.1 订单页签（`EnchantUI.lua`）

挂载方式与 `ChatHubUI.lua` 一致：`Widgets:Panel(parent)`，锚点：

```lua
p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
```

**与小窗的关系**：主窗口默认是小窗，小窗只有寻求组队、不显示页签栏，因此订单页签**只在大窗可见**（见 §1.4）。在小窗下：

- 不渲染订单页，也不为订单另做小窗界面；
- 角色面板是**独立窗口**，小窗下依然可以通过 `/wga enchant` 打开并生成订单；
- `/wga orders` 与「查看订单」入口统一走 `WGA.SetMainTab("orders")`，由 `SetMainTab` 在小窗时先切大窗（复用 `WGA.OpenActivitySettings` 的切窗写法），`EnchantUI` 不直接操作窗口状态；
- 更轻的替代：提示「点标题栏『公会活动』切到大窗后查看订单」。

布局：

```
┌────────────────────────────────────────────────────────────────────┐
│ 附魔订单   3 个进行中                         [角色装备] [清理过期] │
├──────────────────────────────┬─────────────────────────────────────┤
│ 我发起的                      │ 公会订单                             │
│ ┌──────────────────────────┐ │ ┌─────────────────────────────────┐ │
│ │[图标] 披风·强效敏捷        │ │ │[图标] 某某 · 披风·强效敏捷       │ │
│ │ 自带材料  待广播  [广播]   │ │ │ 自带材料  5 分钟前  备注 2        │ │
│ └──────────────────────────┘ │ │                        [完成][×] │ │
│ …                            │ …                                   │ │
└──────────────────────────────┴─────────────────────────────────────┘
```

元素与行为：

| 元素 | 行为 |
|------|------|
| 标题行 | 显示进行中数量；`[角色装备]` 打开独立角色面板；`[清理过期]` 删除已过期记录（确认框 `Widgets:Confirm`） |
| 我发起的行 | 附魔图标 + 名称、部位中文名、材料 chip、状态 chip、时间；右侧按钮「广播 / 重新广播」 |
| 广播按钮 | 战斗中禁用并 tooltip「战斗中无法发送，脱战后自动发送」；未到间隔显示倒计时；用尽 3 次显示「请新建订单」 |
| 公会订单行 | 作者（text 色）、附魔图标/名称、部位、材料、相对时间（`x 分钟前`）、备注 chip |
| 备注 chip | 悬停 `GameTooltip` 逐行显示备注（含 `HH:MM`）；无备注不显示 |
| 完成 / 删除 | 仅本地状态，不发任何消息；删除需确认 |
| 过期 | 默认折叠到列表末尾并 0.5 透明度；设置项可显示/隐藏 |
| 空状态 | 「还没有订单。打开角色装备，选择部位和附魔即可发起。」 |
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

### 9.2 角色面板（`EnchantCharUI.lua`）

独立窗口，首次打开时创建（避免启动开销）：

- `Widgets:Shell("WGAEnchantFrame", UIParent)`，标题「附魔订单 · 角色装备」，隐藏品牌 logo（`f.logo:Hide()`），创建后 `SetSize(820, 560)`、`SetSizeBounds(680, 460, 1200, 900)`。
- 加入 `UISpecialFrames`，ESC 可关（参考 `ActivityUI.lua` 对主窗口的处理）。
- 不注册主窗口页签；入口：`/wga enchant`、订单页「角色装备」按钮、订单行点击部位。

布局：

```
┌──────────────────────────────┬──────────────────────────────────────┐
│ 装备（左，可滚动）             │ 选中部位（右）                        │
│ 头部    [物品图标] 头盔名       │ [大图标] 头盔名  ilvl 639             │
│        当前：[附魔图标] 名称    │ 当前附魔：[图标] 名称（ID 3003）       │
│ 颈部    …                     │ [添加附魔 / 更换附魔]                  │
│ …                             │ ── 可用附魔（滚动 + 搜索）──           │
│ 主手    …                     │ [图标] 附魔名  [当前]                  │
│                               │ [图标] 附魔名                         │
│                               │ ☑ 我自带材料        [关闭]             │
└──────────────────────────────┴──────────────────────────────────────┘
```

行为：

1. 左列固定 19 个槽位（顺序复用 `WGA.ARMORY_LEFT/RIGHT/WEAPONS`，共 19 项，含 RELIC）。
2. 每行显示：槽位中文名（`WGA.SLOT_LABEL`）、物品图标（`GetInventoryItemTexture` 或 `C_Item.GetItemIconByID`）、物品名（截断）、当前附魔图标与名称（解析 `GetInventoryItemLink`）。
3. 悬停物品图标：`GameTooltip:SetInventoryItem("player", slotId)`（`pcall` 包裹）；悬停附魔图标：静态数据 tooltip（名称、ID、可附部位、描述）。
4. 点击行 → 右侧显示该部位；空槽时按钮禁用，tooltip「该部位没有装备」。
5. 「添加/更换附魔」→ 展开可用附魔列表（`WGA.ENCHANT_DATA.bySlot[slot]`），顶部 `Widgets:Input` 实时过滤（名称/ID 子串）。
6. **点击一条附魔即生成订单**（不再二次确认），使用底部「☑ 我自带材料」当前值；生成后：
   - 写入 `orders`（`mine = true`, `status = "draft"`）；
   - 聊天框提示「已生成订单 `<id>`，到「订单」页广播」；
   - 订单页签角标 +1；
   - 右侧对应附魔行显示「已生成」chip，防连点重复创建（同一槽位+附魔 60 秒内重复点击只提示，不再新建）。
7. 已是当前附魔的行显示「当前」chip，点击只提示「该部位已是此附魔」，不建单。
8. 当前附魔读取：`GetInventoryItemLink("player", slotId)` 第 2 段（`item:<itemId>:<enchantId>:...`），`0`/空视为无；物品数据未加载时显示「读取中」，监听 `GET_ITEM_INFO_RECEIVED` 重试一次。

数据来源全部走**实时 API**，不依赖快照，因此无需等待自动快照、也不会显示过期装备。

### 9.3 附魔选择器细节

- 每行高 28：图标 24×24、名称（超长截断）、右侧 chip（`当前` / `2H` 提示）。
- 搜索框 `Widgets:Input`，输入即过滤；清空恢复全量。
- 列表为空显示「该部位暂无可用附魔数据」。
- 2H 武器附魔（`w == "2H"`）在 `MAINHAND` 列表内加「双手」chip；若当前副手有物品，生成订单时提示「双手附魔会覆盖副手」但不阻断。
- 排序：`bySlot` 数组顺序（按 ID 升序），保证稳定；不做拼音排序（Lua 5.1 无 locale 支持）。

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
| `addon/WGA/WGA.toc` | 文件列表 | 在 `ArmoryUI.lua` 之后、`ActivityUI.lua` 之前插入 `EnchantData.lua`、`EnchantOrders.lua`、`EnchantCharUI.lua`、`EnchantUI.lua` | 数据最先，UI 最后；`EnchantCharUI` 依赖 `WGA.SLOT_LABEL`（`ArmoryUI.lua` 定义） |
| `addon/WGA/WGA.lua` | `PLAYER_LOGIN` 分支 | `if WGA.InitEnchantOrders then pcall(WGA.InitEnchantOrders) end` | 与 `InitChatStore` 并列 |
| `addon/WGA/WGA.lua` | `SLASH_WGA1` 处理 | 新增 `enchant` / `orders` 子命令；`help` 增两行 | 不加新顶层 local |
| `addon/WGA/ActivityUI.lua` | `C.MAIN_TABS` | `公会活动` 之后插入 `{ id = "orders", label = "订单" }` | 7 个页签，宽度仍够（`TabBar:Layout` 自适应） |
| `addon/WGA/ActivityUI.lua` | `loadLastMainTab` | 白名单加 `orders` | 否则重启回落到 `lfg` |
| `addon/WGA/ActivityUI.lua` | `WGA.SetMainTab` | 白名单加 `orders`；新增分支 `elseif tabId == "orders" then if WGA.ShowEnchantOrdersPanel then WGA.ShowEnchantOrdersPanel(f) end`；若当前是小窗，先按 `WGA.OpenActivitySettings` 的方式切大窗 | 不新增 `ordersPanel` local；切窗逻辑放在 `SetMainTab` 内，避免 EnchantUI 触碰 ActivityUI 私有状态 |
| `addon/WGA/ActivityUI.lua` | `hideAllContent` | 加 `if WGA.HideEnchantOrdersPanel then WGA.HideEnchantOrdersPanel() end` | 切页签时隐藏 |
| `addon/WGA/ActivityUI.lua` | 新增全局函数 | `function WGA.SetMainTabLabel(id, label)` | 订单角标，复用 `mainTabBar`/`layoutHeaderTabs`/`syncMainTabs` |
| `addon/WGA/Snapshot.lua` | `collectEquipment`（可选，P4） | 从 `link` 第 2 段填 `enchant_id` | 不填也不影响本功能；填了可让桌面端日后展示 |
| `addon/WGA/ChatStore.lua` | 不改 | 现只处理密语/自建频道，不复用 | 附魔订单独立监听公会事件 |
| `addon/WGA/ActivityChannel.lua` | 不改 | 复制 `isSecretValue/plainString` | 避免改动活动频道逻辑 |
| `addon/WGA/Theme.lua` / `Widgets.lua` | 不改 | 只用现有 API 与颜色角色 | 新 UI 自动跟随皮肤 |
| `addon/WGA_Bridge` | 不改 | 不新增字段 | 保持插件↔桌面契约不变 |

### 10.1 战斗中的发送

`SendChatMessage` 在战斗/受保护状态下可能被拒绝或静默失败，订单无法即时传播。处理：

1. 点击广播时检测 `InCombatLockdown()` 或 `UnitAffectingCombat("player")`：
   - 不调用 `SendChatMessage`；
   - 订单 `status` 保持 `draft`，`last_result = "combat"`；
   - 推入 `outbox`（持久化），最多 10 条；
   - 按钮置灰 + 倒计时/提示「战斗中无法发送，脱战后自动发送」。
2. 注册一次 `PLAYER_REGEN_ENABLED`；脱战后 `C_Timer.After(1.5, flush)`，逐条发送（间隔 ≥2 秒），成功则出队并更新状态。
3. 发送失败（`pcall` 返回 false 或返回错误）最多重试 2 次（10s / 30s 退避），仍失败则 `status = "failed"`、`last_result = "error:<msg>"`，UI 显示可手动重试。
4. 影响说明：
   - 战斗中生成的订单在脱战前**不会**出现在公会频道；
   - 若战斗队列期间 `/reload` 或掉线，`outbox` 已持久化，下次登录尝试发送一次（`attempts` 上限 3，防刷屏）；
   - 无法检测「客户端静默丢弃」，因此只按调用是否报错判断成功；可在 debug 模式打印实际发送文本供人工核对。

### 10.2 命令

| 命令 | 行为 |
|------|------|
| `/wga enchant` | 打开/关闭角色面板 |
| `/wga orders` | 打开订单页签 |
| `/wga enchant debug` | 切换解析日志 |
| `/wga enchant dump` | 打印最近 10 条订单（id/附魔/作者/状态） |
| `/wga enchant clear` | 清理过期记录（不发消息） |

`/wga help` 只加两行，不堆砌调试命令（调试命令在 `dump` 里说明）。

---

## 11. 实现边界与明确不做的事

| 边界 | 说明 |
|------|------|
| 无服务端、无历史 | 订单只在广播瞬间对在线公会成员可见；离线成员永远收不到，除非上线后有人再次广播（同 id 会刷新） |
| 无送达确认 | 无法知道谁收到、谁接单；「完成」只是本地标记 |
| 无身份认证 | 任何人可手打或伪造 `WGAE1` 消息、复用/伪造 ID；本地仅做「同 id 不同作者丢弃」 |
| 不自动交易 | 不密语、不邀请、不组队、不发起交易、不施放附魔；一切线下确认 |
| 不做能力匹配 | 不读专业/配方，不判断「谁会附魔」，不做推荐排序 |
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

1. 写 `scripts/gen-enchant-data.mjs`，产出 `EnchantData.lua`（先跑一次，核对 20 个常见附魔的名称/图标/槽位）。
2. 新建 `EnchantOrders.lua`：`EnchantEnsureDB`、`Format/Parse`、`NewOrderId`、debug 命令。
3. 验收：
   - `/run print(WGA.EnchantFormatOrder({id="1a2b3c4d5e6f7081", enchant_id=3693, mats=true, slot="BACK"}))` 输出 ≤41 字符；
   - 对 15 组非法样例（§3.7）返回 nil + 正确原因；
   - 生成 1000 个 ID 无重复，长度恒 16。

### P1 监听、存储、备注与过期

1. `InitEnchantOrders`：注册 `CHAT_MSG_GUILD`、60s ticker、`PLAYER_REGEN_ENABLED`。
2. 备注环形缓冲与「前后各 2 条」窗口。
3. 去重、限流、容量清理、`/wga enchant dump`。
4. 验收：
   - 两端同公会互发，A 广播后 B 在 1 秒内入库；
   - 重复消息不重复插入；伪造作者冲突被丢弃；
   - 2 条前置留言 + 2 条后置留言正确入库，他人留言不入；
   - `/reload` 后订单与备注仍在；过期标记正确。

### P2 订单页签

1. `EnchantUI.lua`：`Mount/Show/Hide/Refresh`、角标。
2. 按 §10 完成 `ActivityUI` 接入（页签、白名单、切窗、隐藏、角标）。
3. 广播按钮 + 战斗队列 + 倒计时 + 完成/删除/清理。
4. 验收：
   - 页签切换、小窗模式、皮肤切换正常；
   - 广播文本与公会频道显示一致且 ≤255；
   - 战斗中按钮禁用，脱战自动发送且只发一次；
   - 角标数字随新订单变化。

### P3 角色面板与下单

1. `EnchantCharUI.lua`：19 槽位、实时物品/附魔、可用附魔选择器、搜索、材料勾选。
2. 生成订单与「60 秒防连点」。
3. 验收：
   - 已附魔装备正确显示当前附魔图标/名称；
   - 选附魔即生成 `draft` 订单并出现在订单页；
   - 空槽/无数据部位按钮禁用且提示正确；
   - 2H 提示出现，不影响生成。

### P4 打磨（可选）

- 页签内搜索/只看未过期/只看某作者；
- `Snapshot.lua` 填 `enchant_id`，供桌面端后续展示；
- 角色面板位置持久化；
- 附魔数据版本展示与更新提示；
- 更新 `CHANGELOG.md` / `history.md` 与本文状态。

---

## 14. 验收清单（整体）

- [ ] 订单格式在公会频道可复制、可手打，长度 ≤255。
- [ ] 非法消息全部静默丢弃，登录期间不产生 Lua 错误。
- [ ] 自己的订单可广播/重新广播，次数与间隔受限。
- [ ] 收到的订单显示作者、部位、附魔、材料、备注。
- [ ] 备注只含同作者前后各 2 条，超长截断。
- [ ] 2 小时过期、48 小时清理、200 条上限生效。
- [ ] 战斗中广播进入队列，脱战后自动发送；`/reload` 不丢队列。
- [ ] 角色面板显示实时装备与当前附魔；选附魔即生成订单。
- [ ] 页签/角标/主题正常；小窗仍只含寻求组队，订单入口先切大窗或提示；默认窗口配置未改（§1.4）。
- [ ] 快照 JSON、`WGA_Bridge`、活动频道逻辑零改动。
- [ ] `ActivityUI.lua` 顶层 local 仍为 194（不新增）。
