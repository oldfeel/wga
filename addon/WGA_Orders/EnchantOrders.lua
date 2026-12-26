--[[ 附魔订单：频道协议编解码 / 订单 ID / 存档 / 公会监听 / 广播队列 / 备注（P1）
  协议（只走公会频道，空格分隔；放在消息末尾，人话在前）：
    WGAE1 <订单ID> <附魔ID> <材料> <部位>          -- 附魔订单（5 段，兼容旧版）
    WGAE2 <订单ID> <类型> <强化ID> <材料> <部位>    -- 类型 I = 物品强化（护甲片/磨刀石/瞄准镜等），E = 附魔
      - 订单 ID：16 位十六进制（内部恒为小写）
      - 材料：1 = 发布者自带材料；0 = 需要制作者提供
      - 部位：HEAD/NECK/…/RELIC（见 SLOT_ORDER）
  传播：公会、说、喊、交易、大脚、自建订单频道。公开频道只解析带订单协议的消息。
]]

WGA = WGA or {}

local PREFIX = "WGAE1"
local PREFIX2 = "WGAE2"
local PREFIX_LEN = 5
local MAX_TEXT = 255
local MAX_ENCHANT_ID = 9999999
local SCHEMA = 1

local MAX_OUTBOX = 10
local RING_SIZE = 12
local DEFAULT_TTL_MINUTES = 120

local SLOT_ORDER = {
  "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "SHIRT", "TABARD", "WRIST", "HANDS",
  "WAIST", "LEGS", "FEET", "FINGER1", "FINGER2", "TRINKET1", "TRINKET2",
  "MAINHAND", "OFFHAND", "SHIELD", "HOLDABLE", "RELIC",
}

local SLOT_SET = {}
for _, code in ipairs(SLOT_ORDER) do SLOT_SET[code] = true end

local seq = 0
local seqSeeded = false

local ring = {} -- 公会普通留言环形缓冲：{ t, key, author, text }
local afterCtx -- 接收订单后的「之后备注」窗口：{ id, key, deadline, left }
local rateByAuthor = {}
local rateAll = {}
local listenerFrame
local sayProbe -- 刚发出的 SAY 文本：监听 CHAT_MSG_SAY 判断客户端是否回显
local flushing = false
local lastDropReason, lastDropAt

local DEFAULT_SETTINGS = {
  ttl_minutes = DEFAULT_TTL_MINUTES,
  send_cooldown_sec = 2,
  capture_notes = true,
  note_before_sec = 90,
  note_after_sec = 60,
  note_max_before = 2,
  note_max_after = 2,
  note_line_chars = 120,
  max_records = 200,
  prune_after_hours = 48,
  debug = false,
  test_mode = false,
}

local DEFAULT_UI = {
  last_slot = "HEAD",
  mats = true,
  show_expired = false,
}

local STATUS_RANK = { draft = 1, open = 1, sent = 1, failed = 2, expired = 3, done = 3 }

local function now()
  if WGA.NowEpoch then return WGA.NowEpoch() end
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and tonumber(t) then return tonumber(t) end
  end
  return 0
end

local function trim(s)
  return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

-- WoW 11.x：受保护环境下聊天文本 / 作者可能是 secret value，比较或处理会抛错
local function isSecretValue(v)
  if v == nil then return false end
  if type(issecretvalue) == "function" then
    local ok, sec = pcall(issecretvalue, v)
    if ok and sec then return true end
  end
  if type(canaccessvalue) == "function" then
    local ok, yes = pcall(canaccessvalue, v)
    if ok and not yes then return true end
  end
  return false
end

local function plainString(v)
  if v == nil or isSecretValue(v) then return nil end
  local ok, s = pcall(tostring, v)
  if not ok or type(s) ~= "string" or s == "" or isSecretValue(s) then return nil end
  return s
end

--- 服务器键（小写；取不到时返回空串）
local function realmKey()
  local realm = plainString((GetRealmName and GetRealmName()) or nil)
  realm = realm and string.lower(trim(realm)) or ""
  return realm
end

--- 角色名键（小写、不含服务器）：订单/聊天里的作者名只有角色名，回环与作者比对用它
local function playerNameKey()
  local name = plainString((UnitName and UnitName("player")) or nil)
  name = name and string.lower(trim(name)) or ""
  if name == "" then return nil end
  return name
end

--- 聊天作者名键：去掉可能附带的服务器后缀（跨服显示为「名字-服务器」），用于回环与作者比对
local function baseNameKey(name)
  local s = string.lower(trim(tostring(name or "")))
  return (s:gsub("%s*%-.*$", ""))
end

--- 角色键 = 小写角色名@服务器：隐藏配方等「按角色」的存档用它，跨服同名不串
local function playerKey()
  local name = playerNameKey()
  if not name then return nil end
  local realm = realmKey()
  if realm ~= "" then return name .. "@" .. realm end
  return name
end

local function hex4(n)
  return string.format("%04x", n % 65536)
end

-- 多项式滚动哈希（乘数 131、模 65536）：全程整数 < 2^53，Lua 5.1 精确
local function hash16(s)
  local h = 5381
  for i = 1, #s do
    h = (h * 131 + string.byte(s, i)) % 65536
  end
  return h
end

local function isSlot(code)
  return type(code) == "string" and SLOT_SET[code] == true
end

local function isOrderId(id)
  return type(id) == "string" and #id == 16 and id:match("^%x+$") ~= nil
end

local function normalizeEnchantId(value)
  if type(value) == "string" then
    if not value:match("^%d+$") then return nil end
    value = tonumber(value)
  end
  if type(value) ~= "number" then return nil end
  if value ~= math.floor(value) or value < 1 or value > MAX_ENCHANT_ID then return nil end
  return value
end

local function normalizeMats(value)
  if value == true or value == 1 or value == "1" then return true end
  if value == false or value == 0 or value == "0" then return false end
  return nil
end

--- 会话内订单序号：登录时播种，之后每生成一单 +1（模 65536）
--- 本客户端移除了 math.randomseed / math.random（调用即报 attempt to call a nil value），
--- 因此改为「时间 + 角色名 + 服务器 + GetTime 小数」做整数哈希，不再依赖随机数
function WGA.EnchantInitOrderSeq()
  local name = plainString((UnitName and UnitName("player")) or nil) or "?"
  local extra = ""
  if type(GetTime) == "function" then
    local ok, value = pcall(GetTime)
    if ok and tonumber(value) then extra = string.format("%.3f", tonumber(value)) end
  end
  local seed = table.concat({ tostring(now()), name, realmKey(), extra }, "|")
  seq = hash16(seed) % 4096
  seqSeeded = true
end

--- 生成 16 位小写十六进制订单 ID：[时间 32 位][会话序号 16 位][名称哈希 16 位]
--- @param salt any 可选扰动，用于冲突重试
--- @param orders table|nil 已有订单表；传入时自动避开同 ID 冲突（最多重试 5 次）
function WGA.EnchantNewOrderId(salt, orders)
  if not seqSeeded then WGA.EnchantInitOrderSeq() end
  local name = (UnitName and UnitName("player")) or "?"
  local realm = (GetRealmName and GetRealmName()) or ""
  local t = now()
  local base = string.lower(name) .. "|" .. realm .. "|" .. t .. "|" .. tostring(salt or "")
  for attempt = 0, 4 do
    local mix = hash16(base .. "|" .. seq .. "|" .. attempt)
    local id = hex4(math.floor(t / 65536)) .. hex4(t) .. hex4(seq) .. hex4(mix)
    seq = (seq + 1) % 65536
    if type(orders) ~= "table" or orders[id] == nil then return id end
  end
  return nil, "conflict"
end

--- 编码订单消息；失败返回 nil + 原因（id/enchant/mats/slot/too_long）
function WGA.EnchantFormatOrder(order)
  if type(order) ~= "table" then return nil, "order" end
  if not isOrderId(order.id) then return nil, "id" end
  local mats = normalizeMats(order.mats)
  if mats == nil then return nil, "mats" end
  if not isSlot(order.slot) then return nil, "slot" end
  local text
  if order.kind == "item" then
    local item = normalizeEnchantId(order.item_id or order.enchant_id)
    if not item then return nil, "enchant" end
    text = string.format("%s %s I %d %d %s", PREFIX2, string.lower(order.id), item, mats and 1 or 0, order.slot)
  else
    local enchant = normalizeEnchantId(order.enchant_id)
    if not enchant then return nil, "enchant" end
    text = string.format("%s %s %d %d %s", PREFIX, string.lower(order.id), enchant, mats and 1 or 0, order.slot)
  end
  if #text > MAX_TEXT then return nil, "too_long" end
  return text
end

--- 定位消息里的订单协议段（协议段固定放在消息末尾）
local function findProtocolStart(text)
  if type(text) ~= "string" then return nil end
  local lower = string.lower(text)
  local s1 = lower:find("wgae1 ", 1, true)
  local s2 = lower:find("wgae2 ", 1, true)
  if s2 and (not s1 or s2 < s1) then return s2 end
  return s1
end

--- 默认的人话说明（用户没改过自定义内容时使用，不落盘；随附魔名/部位/自带材料变化）
--- 默认的人话说明：名称（效果）· 部位 · 材料归属（用户没改过时显示并发送这句，不落盘）
function WGA.EnchantDefaultMessage(order)
  if type(order) ~= "table" then return "" end
  local display = WGA.EnchantOrderDisplay and WGA.EnchantOrderDisplay(order) or nil
  local slot = (WGA.SLOT_LABEL and WGA.SLOT_LABEL[order.slot]) or tostring(order.slot or "?")
  local name = (type(display) == "table" and display.name) or order.name or ""
  name = tostring(name):gsub("[\r\n]+", " ")
  local effect = WGA.EnchantEffectText and WGA.EnchantEffectText(display, order.slot, order.kind) or nil
  effect = effect and tostring(effect):gsub("[\r\n]+", " ") or ""
  local core
  if name ~= "" then
    core = name
    if effect ~= "" then core = core .. "（" .. effect .. "）" end
  elseif effect ~= "" then
    core = effect
  else
    core = order.kind == "item" and "物品强化" or "附魔"
  end
  return string.format("有没有人帮我 %s · %s · %s，谢谢", core, slot,
    order.mats and "自带材料" or "需要制作者提供材料")
end

--- 实际发送文本：自定义说明（未改过时用默认文案）+ 协议段固定在末尾（保证人话在前）
--- 总长超过 255 字符返回 nil, "too_long"
function WGA.EnchantOrderMessage(order)
  local protocol, why = WGA.EnchantFormatOrder(order)
  if not protocol then return nil, why or "format" end
  local custom = type(order and order.message) == "string" and order.message or ""
  -- 用户粘进来的协议段一律剥掉，由这里统一重建，避免重复/被改坏
  local start = findProtocolStart(custom)
  if start then custom = custom:sub(1, start - 1) end
  custom = trim(custom)
  if custom == "" then custom = WGA.EnchantDefaultMessage(order) end
  local text = custom ~= "" and (custom .. " " .. protocol) or protocol
  if #text > MAX_TEXT then return nil, "too_long" end
  return text
end

--- 解析订单消息（只支持「人话在前、协议段在末尾」这一种格式）
--- 失败返回 nil + 原因（text/too_long/prefix/field_count/kind/id/enchant/mats/slot）
function WGA.EnchantParseOrder(text)
  if type(text) ~= "string" or text == "" then return nil, "text" end
  if #text > MAX_TEXT then return nil, "too_long" end
  local body = text:match("^%s*(.-)%s*$") or ""
  if body == "" then return nil, "text" end
  -- 协议段在末尾：从协议段开始必须正好是完整的订单字段，后面不允许再跟内容
  local start = findProtocolStart(body)
  if not start then return nil, "prefix" end
  local tail = body:sub(start)
  local fields = {}
  for part in tail:gmatch("%S+") do fields[#fields + 1] = part end
  local prefix = string.upper(fields[1] or "")
  if prefix ~= PREFIX and prefix ~= PREFIX2 then return nil, "prefix" end
  local want = (prefix == PREFIX) and 5 or 6
  if #fields ~= want then return nil, "field_count" end

  local kind, idField, matsField, slotField
  if prefix == PREFIX then
    kind = "enchant"
    idField, matsField, slotField = fields[3], fields[4], fields[5]
  else
    local token = string.upper(tostring(fields[3] or ""))
    if token == "I" then
      kind = "item"
    elseif token == "E" then
      kind = "enchant"
    else
      return nil, "kind"
    end
    idField, matsField, slotField = fields[4], fields[5], fields[6]
  end
  if not isOrderId(fields[2]) then return nil, "id" end
  local idValue = normalizeEnchantId(idField)
  if not idValue then return nil, "enchant" end
  local mats = normalizeMats(matsField)
  if mats == nil then return nil, "mats" end
  if not isSlot(slotField) then return nil, "slot" end
  return {
    id = string.lower(fields[2]),
    kind = kind,
    enchant_id = kind == "enchant" and idValue or nil,
    item_id = kind == "item" and idValue or nil,
    mats = mats,
    slot = slotField,
    text = body,
    custom_text = start > 1 and trim(body:sub(1, start - 1)) or "",
  }
end

--- 快速判断公会消息是否带订单口令（大小写不敏感；不校验其余字段）
function WGA.EnchantIsOrderText(text)
  if type(text) ~= "string" or #text < PREFIX_LEN then return false end
  return findProtocolStart(text) ~= nil
end

--- 补齐 WGADB.enchant_orders；存档 schema 比本版新时返回 nil, "newer_schema"
function WGA.EnchantEnsureDB()
  WGADB = WGADB or {}
  local db = WGADB.enchant_orders
  if type(db) ~= "table" then
    db = {}
    WGADB.enchant_orders = db
  end
  if type(db.schema) ~= "number" then db.schema = SCHEMA end
  if db.schema > SCHEMA then return nil, "newer_schema" end

  db.settings = type(db.settings) == "table" and db.settings or {}
  for key, value in pairs(DEFAULT_SETTINGS) do
    if db.settings[key] == nil then db.settings[key] = value end
  end

  db.ui = type(db.ui) == "table" and db.ui or {}
  for key, value in pairs(DEFAULT_UI) do
    if db.ui[key] == nil then db.ui[key] = value end
  end

  db.orders = type(db.orders) == "table" and db.orders or {}
  for id, order in pairs(db.orders) do
    if type(order) ~= "table" then
      db.orders[id] = nil
    else
      if order.id == nil then order.id = id end
      if order.status == "new" then order.status = "open" end
      if order.mats == nil then order.mats = true end
      if type(order.note) ~= "table" then order.note = {} end
    end
  end

  db.outbox = type(db.outbox) == "table" and db.outbox or {}
  while #db.outbox > MAX_OUTBOX do
    table.remove(db.outbox, 1)
  end

  -- 每个角色隐藏 / 收藏的配方（键 = "e:<附魔ID>" / "i:<物品强化ID>"，按「角色名@服务器」分组）
  db.hidden = type(db.hidden) == "table" and db.hidden or {}
  db.favorite = type(db.favorite) == "table" and db.favorite or {}
  -- 旧存档只有角色名（无服务器后缀）：补上后缀，保证切角色/跨服同名不串
  local realm = realmKey()
  if realm ~= "" then
    for _, group in ipairs({ db.hidden, db.favorite }) do
      local legacy = {}
      for key, store in pairs(group) do
        if type(key) == "string" and not key:find("@", 1, true) then
          legacy[key] = store
          group[key] = nil
        end
      end
      for key, store in pairs(legacy) do
        local target = key .. "@" .. realm
        local merged = type(group[target]) == "table" and group[target] or {}
        if type(store) == "table" then
          for recipeKey, value in pairs(store) do merged[recipeKey] = value end
        end
        group[target] = merged
      end
    end
  end

  if type(db.stats) ~= "table" then
    db.stats = { accepted_total = 0, dropped = {} }
  end
  if type(db.stats.accepted_total) ~= "number" then db.stats.accepted_total = 0 end
  if type(db.stats.dropped) ~= "table" then db.stats.dropped = {} end

  return db
end

--- 取存档；schema 更新时返回 nil（调用方静默跳过）
local function getDB()
  local db = type(WGADB) == "table" and WGADB.enchant_orders or nil
  if type(db) == "table" and type(db.settings) == "table" and type(db.orders) == "table" then
    return db
  end
  local ok, ensured = pcall(WGA.EnchantEnsureDB)
  if ok and type(ensured) == "table" then return ensured end
  return nil
end

function WGA.EnchantGetDB()
  return getDB()
end

local function ttlSeconds()
  local db = getDB()
  local minutes = db and tonumber(db.settings.ttl_minutes) or DEFAULT_TTL_MINUTES
  if not minutes or minutes < 1 then minutes = DEFAULT_TTL_MINUTES end
  return math.floor(minutes) * 60
end

local function settingsOf(db)
  return (db and db.settings) or DEFAULT_SETTINGS
end

local function notifyRefresh()
  if WGA.RefreshEnchantOrders then pcall(WGA.RefreshEnchantOrders) end
  if WGA.RefreshEnchantTabBadge then pcall(WGA.RefreshEnchantTabBadge) end
end

local function drop(reason)
  reason = tostring(reason or "unknown")
  local db = getDB()
  if db then
    db.stats.dropped[reason] = (db.stats.dropped[reason] or 0) + 1
    if settingsOf(db).debug then
      local t = now()
      if lastDropReason ~= reason or t - (lastDropAt or 0) >= 60 then
        lastDropReason, lastDropAt = reason, t
        print("|cff33ff99WGA|r 附魔订单丢弃: " .. reason)
      end
    end
  end
end

local function orderAgeTime(order)
  return order.created_at or order.received_at or 0
end

local function truncateNote(order, text, limit)
  if type(text) ~= "string" then return "" end
  if #text > limit then
    order.note_truncated = true
    return text:sub(1, limit)
  end
  return text
end

--- 收下订单时回捞同作者「之前」的留言（最多 2 条、90 秒内；测试模式的 SAY 与公会留言互不串）
local function collectBefore(key, t, limit, isTest)
  local notes = {}
  local wantTest = isTest and true or false
  for i = #ring, 1, -1 do
    local entry = ring[i]
    if entry.key == key and t - entry.t <= 90 and (entry.test and true or false) == wantTest then
      table.insert(notes, 1, entry)
      if #notes >= limit then break end
    end
  end
  return notes
end

local function rememberAfter(order, key, text, t, limit)
  order.note = order.note or {}
  order.note[#order.note + 1] = { t = t, text = truncateNote(order, text, limit) }
  return true
end

local function pushRing(key, author, text, t, isTest)
  ring[#ring + 1] = { t = t, key = key, author = author, text = text, test = isTest and true or false }
  while #ring > RING_SIZE do
    table.remove(ring, 1)
  end
  if not afterCtx then return end
  if t > afterCtx.deadline or key ~= afterCtx.key then return end
  if (afterCtx.test and true or false) ~= (isTest and true or false) then return end
  local db = getDB()
  local order = db and db.orders[afterCtx.id]
  if order then
    local limit = tonumber(settingsOf(db).note_line_chars) or 120
    if rememberAfter(order, key, text, t, limit) then
      afterCtx.left = afterCtx.left - 1
    end
  end
  if afterCtx and afterCtx.left <= 0 then afterCtx = nil end
end

local function rateOK(list, limit, window)
  local t = now()
  local i = 1
  while i <= #list do
    if t - list[i] > window then
      table.remove(list, i)
    else
      i = i + 1
    end
  end
  return #list < limit
end

local function pruneOrders(db)
  local t = now()
  local settings = settingsOf(db)
  local pruneAfter = (tonumber(settings.prune_after_hours) or 48) * 3600
  local maxRecords = tonumber(settings.max_records) or 200
  local count = 0
  local alive = {}
  for id, order in pairs(db.orders) do
    local expires = tonumber(order.expires_at) or 0
    if order.status == "expired" and expires > 0 and t - expires >= pruneAfter then
      db.orders[id] = nil
    else
      count = count + 1
      alive[#alive + 1] = order
    end
  end
  if count <= maxRecords then return end
  table.sort(alive, function(a, b)
    local ae = a.status == "expired" and 1 or 0
    local be = b.status == "expired" and 1 or 0
    if ae ~= be then return ae > be end
    return orderAgeTime(a) < orderAgeTime(b)
  end)
  local excess = count - maxRecords
  for i = 1, math.min(excess, #alive) do
    db.orders[alive[i].id] = nil
  end
end

--- 60 秒 ticker：标记过期 + 容量清理（不立刻删数据）
function WGA.EnchantTick()
  local db = getDB()
  if not db then return end
  local t = now()
  local changed = false
  for _, order in pairs(db.orders) do
    local expires = tonumber(order.expires_at) or 0
    if order.status ~= "done" and order.status ~= "expired" and expires > 0 and expires <= t then
      order.status = "expired"
      changed = true
    end
  end
  pruneOrders(db)
  if changed then notifyRefresh() end
end

--- 自己发到公会的订单：按「我发起的」收下（公会订单列表只放别人的单，自己的不会重复出现）
local function acceptOwnOrder(db, parsed, who, key, t, body)
  local existing = db.orders[parsed.id]
  if existing then
    if not existing.mine then
      drop("author_conflict")
      return
    end
    if existing.status ~= "done" and existing.status ~= "expired" then
      existing.status = "sent"
      existing.last_send_at = existing.last_send_at or t
      existing.broadcasts = math.max(tonumber(existing.broadcasts) or 0, 1)
    end
    existing.received_at = t
    existing.expires_at = t + ttlSeconds()
    db.stats.accepted_total = (db.stats.accepted_total or 0) + 1
    if WGA.EnchantUiLog then
      WGA.EnchantUiLog("chat-order", "own id=" .. tostring(parsed.id) .. " merged=yes")
    end
    notifyRefresh()
    return
  end
  local settings = settingsOf(db)
  local order = {
    id = parsed.id,
    kind = parsed.kind,
    enchant_id = parsed.enchant_id,
    item_id = parsed.item_id,
    slot = parsed.slot,
    mats = parsed.mats,
    mine = true,
    author = who,
    author_key = key,
    received_at = t,
    created_at = t,
    expires_at = t + ttlSeconds(),
    status = "sent",
    broadcasts = 1,
    last_send_at = t,
    last_result = "ok",
    test = settings.test_mode == true,
    note = {},
    note_truncated = false,
  }
  -- 手工在公会里发的订单：把当次说的人话存为自定义发送内容（与默认文案相同则不存）
  local custom = type(parsed.custom_text) == "string" and parsed.custom_text or ""
  if custom ~= "" and custom ~= WGA.EnchantDefaultMessage(order) then
    order.message = custom
  end
  db.orders[order.id] = order
  db.stats.accepted_total = (db.stats.accepted_total or 0) + 1
  pruneOrders(db)
  if WGA.EnchantUiLog then
    WGA.EnchantUiLog("chat-order", string.format("own id=%s merged=no text=%s",
      tostring(order.id), body:sub(1, 120)))
  end
  notifyRefresh()
end

local function addOrderSource(order, source)
  if type(order) ~= "table" or type(source) ~= "string" or source == "" then return end
  order.sources = type(order.sources) == "table" and order.sources or {}
  order.sources[source] = true
end

function WGA.EnchantOrderSourceText(order)
  if type(order) ~= "table" or type(order.sources) ~= "table" then
    return order and order.test and "测试" or "公会"
  end
  local names = {}
  for name in pairs(order.sources) do names[#names + 1] = name end
  table.sort(names)
  if #names == 0 then return "公会" end
  return table.concat(names, "、")
end

--- 处理一条聊天消息：订单入库。公开频道不把前后闲聊收成备注。
--- @param isTest boolean 是否来自测试模式（SAY）
--- @param source string 来源频道显示名
--- @param public boolean 是否来自公开频道
local function processChat(text, author, isTest, source, public)
  if WGA.BgLive and not WGA.BgLive("orders") then return end
  local body = plainString(text)
  if public and (not body or not WGA.EnchantIsOrderText(body)) then return end
  local who = plainString(author)
  if not body or not who then
    if WGA.EnchantUiLog then WGA.EnchantUiLog("chat-drop", "reason=secret") end
    drop("secret")
    return
  end
  body = trim(body)
  if body == "" then return end
  local key = baseNameKey(who)
  if key == "" or key == "?" then
    if WGA.EnchantUiLog then WGA.EnchantUiLog("chat-drop", "reason=author who=" .. tostring(who)) end
    drop("author")
    return
  end

  local t = now()
  if WGA.EnchantUiLog then
    WGA.EnchantUiLog("chat-guild", string.format("from=%s len=%d text=%s",
      tostring(who), #body, body:sub(1, 200)))
  end
  if not WGA.EnchantIsOrderText(body) then
    if public then return end
    pushRing(key, who, body, t, isTest)
    return
  end

  local parsed, why = WGA.EnchantParseOrder(body)
  if not parsed then
    if WGA.EnchantUiLog then
      WGA.EnchantUiLog("chat-drop", string.format("reason=%s text=%s",
        tostring(why or "parse"), body:sub(1, 200)))
    end
    drop(why or "parse")
    return
  end

  local db = getDB()
  if not db then return end

  -- 自己发的公会消息也要入库：按「我发起的」处理（此前直接丢 self_echo，导致手工发的单查无此单）
  local mine = playerNameKey()
  if not isTest and mine and key == mine then
    acceptOwnOrder(db, parsed, who, key, t, body)
    addOrderSource(db.orders[parsed.id], source or "公会")
    return
  end

  local existing = db.orders[parsed.id]
  if existing then
    if existing.author_key ~= key then
      drop("author_conflict")
      return
    end
    if (existing.test and true or false) ~= (isTest and true or false) then
      drop("test_conflict")
      return
    end
    addOrderSource(existing, source or (public and "频道" or "公会"))
    if t - (tonumber(existing.received_at) or 0) < 30 then
      notifyRefresh()
      return
    end
    existing.received_at = t
    existing.expires_at = t + ttlSeconds()
    if existing.status ~= "done" then existing.status = "open" end
    db.stats.accepted_total = (db.stats.accepted_total or 0) + 1
    notifyRefresh()
    return
  end

  local authorList = rateByAuthor[key]
  if not authorList then
    authorList = {}
    rateByAuthor[key] = authorList
  end
  if not rateOK(authorList, 5, 600) or not rateOK(rateAll, 60, 600) then
    drop("rate_limited")
    return
  end
  authorList[#authorList + 1] = t
  rateAll[#rateAll + 1] = t

  local settings = settingsOf(db)
  local limit = tonumber(settings.note_line_chars) or 120
  local notes = {}
  local noteTruncated = false
  if settings.capture_notes ~= false then
    local before = collectBefore(key, t, tonumber(settings.note_max_before) or 2, isTest)
    for _, entry in ipairs(before) do
      local line = entry.text
      if #line > limit then
        line = line:sub(1, limit)
        noteTruncated = true
      end
      notes[#notes + 1] = { t = entry.t, text = line }
    end
  end

  local order = {
    id = parsed.id,
    kind = parsed.kind,
    enchant_id = parsed.enchant_id,
    item_id = parsed.item_id,
    slot = parsed.slot,
    mats = parsed.mats,
    mine = false,
    author = who,
    author_key = key,
    received_at = t,
    created_at = t,
    expires_at = t + ttlSeconds(),
    status = "open",
    broadcasts = 0,
    test = isTest and true or false,
    note = public and {} or notes,
    note_truncated = public and false or noteTruncated,
    sources = { [source or (public and "频道" or "公会")] = true },
  }

  db.orders[parsed.id] = order
  db.stats.accepted_total = (db.stats.accepted_total or 0) + 1
  if WGA.EnchantUiLog then
    WGA.EnchantUiLog("chat-order", string.format("id=%s mine=no author=%s", tostring(order.id), tostring(who)))
  end
  if not public and settings.capture_notes ~= false then
    afterCtx = {
      id = parsed.id,
      key = key,
      test = isTest and true or false,
      deadline = t + (tonumber(settings.note_after_sec) or 60),
      left = tonumber(settings.note_max_after) or 2,
    }
  end
  pruneOrders(db)
  notifyRefresh()
end

local function enqueueOutbox(db, id, text, reason, chatType, channelName, statusName)
  local list = db.outbox
  for i = #list, 1, -1 do
    if list[i].id == id then table.remove(list, i) end
  end
  list[#list + 1] = {
    id = id,
    text = text,
    queued_at = now(),
    reason = reason or "combat",
    channel = chatType or "GUILD",
    channel_name = channelName,
    status_name = statusName,
    attempts = 0,
  }
  while #list > MAX_OUTBOX do
    table.remove(list, 1)
  end
end

-- 订单发送频道：按钮「说/喊/公会/交易/大脚」对应的聊天类型与状态显示名
local CHANNELS = {
  SAY = { label = "说", status = "本地说话", chatType = "SAY" },
  YELL = { label = "喊", status = "本地喊话", chatType = "YELL" },
  GUILD = { label = "公会", status = "公会频道", chatType = "GUILD" },
  TRADE = { label = "交易", status = "交易频道", names = { "交易", "Trade" } },
  DAJIAO = { label = "大脚", status = "大脚频道", names = { "大脚", "大脚世界频道", "DaJiao" } },
  ORDER = { label = "订单", status = "订单频道", names = { "WGA订单" } },
}

--- 按频道名查找已加入的频道（交易频道名可能带「 - 城市」后缀），返回 频道名, 频道索引
local function resolveChannel(names)
  if type(GetChannelList) == "function" then
    local ok, list = pcall(function() return { GetChannelList() } end)
    if ok and type(list) == "table" then
      for _, raw in ipairs(list) do
        local name = tostring(raw or "")
        local base = ((name:match("^(.-)%s*%-%s*") or name):gsub("%s+$", ""))
        base = (base:gsub("%s+%d+$", ""))
        for _, want in ipairs(names) do
          if base == want then
            local id
            if type(GetChannelName) == "function" then
              local okId, found = pcall(GetChannelName, name)
              if okId and type(found) == "number" then id = found end
            end
            if id and id > 0 then return name, id end
          end
        end
      end
    end
  end
  if type(GetChannelName) == "function" then
    for _, want in ipairs(names) do
      local ok, id = pcall(GetChannelName, want)
      if ok and type(id) == "number" and id > 0 then return want, id end
    end
  end
  return nil
end

--- 把订单文本发到指定频道（SAY / YELL / GUILD / TRADE / DAJIAO）
--- 战斗中排队（保持原 outbox 逻辑）；连点按 settings.send_cooldown_sec 限速
--- 返回 ok, 结果码, 频道显示名
function WGA.EnchantSay(orderId, channelKey)
  local db = getDB()
  if not db then return false, "db" end
  local order = db.orders[orderId]
  if type(order) ~= "table" then return false, "missing" end
  if not order.mine then return false, "not_mine" end
  if order.status == "done" then return false, "done" end
  local def = CHANNELS[channelKey]
  if not def then return false, "bad_channel" end

  local t = now()
  local settings = settingsOf(db)
  local cooldown = tonumber(settings.send_cooldown_sec) or 2
  local lastSend = tonumber(order.last_send_at) or 0
  if lastSend > 0 and t - lastSend < cooldown then
    return false, "cooldown", def.status
  end

  local text, why = WGA.EnchantOrderMessage(order)
  if not text then return false, why or "format", def.status end

  -- 解析实际聊天类型：交易/大脚要按频道名找到已加入的频道索引
  local chatType, channelName, channelId = def.chatType, nil, nil
  if channelKey == "TRADE" or channelKey == "DAJIAO" or channelKey == "ORDER" then
    if channelKey == "ORDER" and WGA.EnchantJoinOrderChannel then
      WGA.EnchantJoinOrderChannel()
    end
    channelName, channelId = resolveChannel(def.names)
    if not channelId then
      local miss = "no_dajiao"
      if channelKey == "TRADE" then miss = "no_trade" end
      if channelKey == "ORDER" then miss = "no_order" end
      return false, miss, def.status
    end
    chatType = "CHANNEL"
  elseif channelKey == "GUILD" and type(IsInGuild) == "function" then
    local okGuild, inGuild = pcall(IsInGuild)
    if okGuild and not inGuild then return false, "no_guild", def.status end
  end

  if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then
    order.last_result = "combat"
    order.test = db.settings.test_mode == true
    order.last_channel = def.status
    enqueueOutbox(db, order.id, text, "combat", chatType, channelName, def.status)
    notifyRefresh()
    return false, "combat", def.status
  end

  if type(SendChatMessage) ~= "function" then
    order.status = "failed"
    order.last_result = "error:no_SendChatMessage"
    notifyRefresh()
    return false, "error", def.status
  end

  local ok, err
  if chatType == "CHANNEL" then
    ok, err = pcall(SendChatMessage, text, "CHANNEL", nil, channelId)
  else
    ok, err = pcall(SendChatMessage, text, chatType)
  end
  if not ok then
    order.status = "failed"
    order.last_result = "error:" .. tostring(err)
    notifyRefresh()
    return false, "error", def.status
  end

  order.status = "sent"
  order.test = db.settings.test_mode == true
  order.broadcasts = (tonumber(order.broadcasts) or 0) + 1
  order.last_send_at = t
  order.last_channel = def.status
  order.last_result = "ok"
  order.created_at = order.created_at or t
  order.expires_at = t + ttlSeconds()
  if WGA.EnchantUiLog then
    WGA.EnchantUiLog("send", string.format("channel=%s chat=%s len=%d text=%s",
      def.status, tostring(chatType), #text, text))
  end
  if chatType == "SAY" then
    -- 记录待确认的 SAY 文本：监听 CHAT_MSG_SAY 看客户端是否回显（排查“发了但看不到”）
    sayProbe = { text = text, at = t }
  end
  notifyRefresh()
  return true, "ok", def.status
end

local function markSent(db, entry)
  local order = db.orders[entry.id]
  local t = now()
  if order then
    order.status = "sent"
    order.broadcasts = (tonumber(order.broadcasts) or 0) + 1
    order.last_send_at = t
    order.last_channel = entry.status_name or "公会频道"
    order.last_result = "ok"
    order.created_at = order.created_at or t
    order.expires_at = t + ttlSeconds()
  end
end

--- 脱战后补发 outbox（每条间隔 2 秒，失败最多重试 3 次）
function WGA.EnchantFlushOutbox()
  local db = getDB()
  if not db then return end
  if flushing then return end
  if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then return end
  if #db.outbox == 0 then
    notifyRefresh()
    return
  end
  local needGuild = false
  for _, entry in ipairs(db.outbox) do
    if (entry.channel or "GUILD") == "GUILD" then
      needGuild = true
      break
    end
  end
  if needGuild and type(IsInGuild) == "function" then
    local okGuild, inGuild = pcall(IsInGuild)
    if okGuild and not inGuild then return end
  end

  flushing = true
  local function step()
    local list = db.outbox
    if #list == 0 then
      flushing = false
      notifyRefresh()
      return
    end
    local entry = list[1]
    local order = db.orders[entry.id]
    local chatType = entry.channel or "GUILD"
    local channelId
    local dropped = false
    if chatType == "CHANNEL" then
      local _, id = resolveChannel(entry.channel_name and { entry.channel_name } or {})
      channelId = id
      if not channelId then
        -- 排队期间频道被退出：明确提示，不静默丢消息
        print(string.format("|cffff6666WGA|r 未找到频道「%s」，排队中的订单未发送", tostring(entry.channel_name or "")))
        if order then
          order.status = "failed"
          order.last_result = "error:no_channel"
        end
        table.remove(list, 1)
        dropped = true
      end
    end
    local ok = false
    if not dropped and type(SendChatMessage) == "function" then
      local res, err
      if chatType == "CHANNEL" then
        res, err = pcall(SendChatMessage, entry.text, "CHANNEL", nil, channelId)
      else
        res, err = pcall(SendChatMessage, entry.text, chatType)
      end
      ok = res and true or false
      if not ok and order then order.last_result = "error:" .. tostring(err) end
    end
    if dropped then
      -- 已移除，继续下一条
    elseif ok then
      markSent(db, entry)
      table.remove(list, 1)
    else
      entry.attempts = (tonumber(entry.attempts) or 0) + 1
      if entry.attempts >= 3 then
        if order then
          order.status = "failed"
          order.last_result = "error:max_attempts"
        end
        table.remove(list, 1)
      end
    end
    notifyRefresh()
    if #list == 0 then
      flushing = false
      return
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(2, function() pcall(step) end)
    else
      flushing = false
    end
  end
  step()
end

--- 标记完成（仅本地状态，不发任何消息）
function WGA.EnchantMarkDone(orderId)
  local db = getDB()
  if not db then return false end
  local order = db.orders[orderId]
  if type(order) ~= "table" then return false end
  order.status = "done"
  notifyRefresh()
  return true
end

--- 删除订单（仅本地记录）
function WGA.EnchantRemove(orderId)
  local db = getDB()
  if not db or type(db.orders[orderId]) ~= "table" then return false end
  db.orders[orderId] = nil
  if afterCtx and afterCtx.id == orderId then afterCtx = nil end
  for i = #db.outbox, 1, -1 do
    if db.outbox[i].id == orderId then table.remove(db.outbox, i) end
  end
  notifyRefresh()
  return true
end

--- 清理所有已过期记录，返回删除条数
function WGA.EnchantCleanupExpired()
  local db = getDB()
  if not db then return 0 end
  local removed = 0
  for id, order in pairs(db.orders) do
    if order.status == "expired" then
      db.orders[id] = nil
      removed = removed + 1
    end
  end
  if afterCtx and not db.orders[afterCtx.id] then afterCtx = nil end
  if removed > 0 then notifyRefresh() end
  return removed
end

--- 进行中数量（角标用；已完成/已过期不计，测试订单只在测试模式计入）
function WGA.EnchantActiveCount()
  local db = getDB()
  if not db then return 0 end
  local testMode = settingsOf(db).test_mode == true
  local n = 0
  for _, order in pairs(db.orders) do
    local status = order.status
    if status ~= "expired" and status ~= "done" and (testMode or not order.test) then n = n + 1 end
  end
  return n
end

--- 排序后的订单数组（mine=true 只返回自己发起的；已完成的订单不再返回）
local function orderHeardOn(order, want)
  local sources = type(order.sources) == "table" and order.sources or nil
  if want == "guild" then
    if not sources then return true end
    return sources["公会"] or sources["公会频道"]
  end
  if not sources then return false end
  for name in pairs(sources) do
    if name ~= "公会" and name ~= "公会频道" and name ~= "测试" then return true end
  end
  return false
end

function WGA.EnchantListOrders(mine)
  local db = getDB()
  if not db then return {} end
  local testMode = settingsOf(db).test_mode == true
  local scope = mine
  if mine == true then scope = "mine" end
  if mine == false then scope = "guild" end
  local list = {}
  for _, order in pairs(db.orders) do
    local keep = false
    if scope == "mine" then
      keep = order.mine and true or false
    elseif scope == "channel" then
      keep = not order.mine and orderHeardOn(order, "channel")
    else
      keep = not order.mine and orderHeardOn(order, "guild")
    end
    if keep and order.status ~= "done" and (testMode or not order.test) then
      list[#list + 1] = order
    end
  end
  table.sort(list, function(a, b)
    local ra = STATUS_RANK[a.status] or 1
    local rb = STATUS_RANK[b.status] or 1
    if ra ~= rb then return ra < rb end
    local ta, tb = orderAgeTime(a), orderAgeTime(b)
    if ta ~= tb then return ta > tb end
    return tostring(a.id) < tostring(b.id)
  end)
  return list
end

local function spellInfo(spellId)
  if type(spellId) ~= "number" then return nil, nil end
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, spellId)
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
      return info.name, info.iconID
    end
  end
  if type(GetSpellInfo) == "function" then
    local ok, name, _, icon = pcall(GetSpellInfo, spellId)
    if ok and type(name) == "string" and name ~= "" then return name, icon end
  end
  return nil, nil
end

local function spellIcon(spellId)
  if type(spellId) ~= "number" then return nil end
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, tex = pcall(C_Spell.GetSpellTexture, spellId)
    if ok and tex then return tex end
  end
  if type(GetSpellTexture) == "function" then
    local ok, tex = pcall(GetSpellTexture, spellId)
    if ok and tex then return tex end
  end
  return nil
end

--- 物品名称 / 图标（运行时取；未缓存时返回 nil 并请求客户端异步加载）
local function itemNameIcon(itemId)
  local id = tonumber(itemId)
  if not id then return nil, nil end
  local name, icon
  if C_Item then
    if C_Item.GetItemNameByID then
      local ok, n = pcall(C_Item.GetItemNameByID, id)
      if ok and type(n) == "string" and n ~= "" then name = n end
    end
    if C_Item.GetItemInfo then
      local ok, info = pcall(C_Item.GetItemInfo, id)
      if ok and type(info) == "table" then
        if not name and type(info.itemName) == "string" and info.itemName ~= "" then
          name = info.itemName
        end
        if info.iconFileID then icon = info.iconFileID end
      end
    end
    if not icon and C_Item.GetItemIconByID then
      local ok, tex = pcall(C_Item.GetItemIconByID, id)
      if ok and tex then icon = tex end
    end
  end
  if not name and type(GetItemInfo) == "function" then
    local ok, n, _, _, _, _, _, _, _, _, tex = pcall(GetItemInfo, id)
    if ok then
      if type(n) == "string" and n ~= "" then name = n end
      if not icon and tex then icon = tex end
    end
  end
  -- 物品数据异步加载：未缓存时主动请求，收到 GET_ITEM_INFO_RECEIVED 后界面再刷新
  if not name and C_Item and C_Item.RequestLoadItemData then
    pcall(C_Item.RequestLoadItemData, id)
  end
  return name, icon
end

--- 附魔显示信息：名称 / 图标运行时取（静态表只存 ID 与数值）
--- @return table { kind, name, icon, entry, recipe }
function WGA.EnchantGetDisplay(enchantId, slot, kind)
  local data = WGA.ENCHANT_DATA
  if kind == "item" then
    local items = type(data) == "table" and type(data.items) == "table" and data.items or nil
    local item = items and items[enchantId] or nil
    local resolvedId = enchantId
    if type(item) ~= "table" and items then
      -- 容错：调用方误传了附魔 ID（物品强化的 ench，如 8489）时，
      -- 按 items[].ench 反查真实物品 ID，避免把附魔 ID 当物品 ID 取名字
      for itemId, candidate in pairs(items) do
        if type(candidate) == "table" and tonumber(candidate.ench) == tonumber(enchantId) then
          item, resolvedId = candidate, itemId
          break
        end
      end
    end
    local name, icon = itemNameIcon(resolvedId)
    -- 自建 / 未缓存物品：名称与图标回退到配方法术，避免「物品强化 #id」和空图标
    local spellId = type(item) == "table" and tonumber(item.spell) or nil
    local spellName
    if spellId then
      spellName = spellInfo(spellId)
      if not icon then icon = spellIcon(spellId) end
    end
    return {
      kind = "item",
      id = resolvedId,
      item_id = resolvedId,
      name = name or spellName or ("物品强化 #" .. tostring(resolvedId)),
      icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
      entry = item,
      recipe = item,
      known = item ~= nil and (name ~= nil or spellName ~= nil),
      item_name_loaded = name ~= nil,
    }
  end
  local entry = type(data) == "table" and type(data.byId) == "table" and data.byId[enchantId] or nil
  local recipe = type(entry) == "table" and type(entry.recipes) == "table" and entry.recipes[slot] or nil
  -- 旧订单把盾牌 / 副手物品记成 OFFHAND：部位已拆分，按现部位回查，避免历史订单丢名称和材料
  if not recipe then
    local recipes = type(entry) == "table" and entry.recipes or nil
    if type(recipes) == "table" then
      if slot == "OFFHAND" then
        recipe = recipes.SHIELD or recipes.HOLDABLE
      elseif slot == "SHIELD" or slot == "HOLDABLE" then
        recipe = recipes.OFFHAND
      end
    end
  end
  local spellId = type(recipe) == "table" and recipe.spell or nil
  local name = spellId and spellInfo(spellId) or nil
  local icon = (spellId and spellIcon(spellId)) or nil
  return {
    kind = "enchant",
    name = name or ("附魔 #" .. tostring(enchantId)),
    icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
    entry = entry,
    recipe = recipe,
    known = name ~= nil,
  }
end

--- 按订单取显示信息（自动区分附魔 / 物品强化）
function WGA.EnchantOrderDisplay(order)
  if type(order) ~= "table" then return nil end
  local kind = order.kind == "item" and "item" or "enchant"
  local id = kind == "item" and (order.item_id or order.enchant_id) or order.enchant_id
  return WGA.EnchantGetDisplay(id, order.slot, kind)
end

--- 材料物品名（用于 tooltip；未缓存时返回 nil）
function WGA.EnchantItemName(itemId)
  local id = tonumber(itemId)
  if not id then return nil end
  if C_Item and C_Item.GetItemInfo then
    local ok, name = pcall(C_Item.GetItemInfo, id)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  if type(GetItemInfo) == "function" then
    local ok, name = pcall(GetItemInfo, id)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  return nil
end

--- 我发起的「进行中」订单的材料合并清单（排除测试订单）
--- @return table list { { id, count }, ... }, number 参与汇总的订单数
function WGA.EnchantMaterialSummary()
  local db = getDB()
  local out, index, orders = {}, {}, 0
  if not db then return out, 0 end
  for _, order in pairs(db.orders) do
    if order.mine and not order.test and (order.status == "draft" or order.status == "sent") then
      local display = WGA.EnchantOrderDisplay(order)
      local mats = type(display.recipe) == "table" and display.recipe.mats or nil
      if type(mats) == "table" and #mats > 0 then
        orders = orders + 1
        for _, m in ipairs(mats) do
          local id, count = tonumber(m[1]), tonumber(m[2]) or 1
          if id then
            local row = index[id]
            if not row then
              row = { id = id, count = 0 }
              index[id] = row
              out[#out + 1] = row
            end
            row.count = row.count + count
          end
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.id < b.id
  end)
  return out, orders
end

--- 材料清单纯文本（一键复制）
function WGA.EnchantMaterialText()
  local list, orders = WGA.EnchantMaterialSummary()
  local lines = { string.format("附魔材料汇总（%d 单 / %d 种）", orders, #list) }
  for _, row in ipairs(list) do
    local name = WGA.EnchantItemName(row.id) or ("物品 #" .. tostring(row.id))
    lines[#lines + 1] = string.format("%s ×%d", name, row.count)
  end
  return table.concat(lines, "\n"), #list
end

--- 公会名册里该发起人是否在线且同服（用于「密语发起人」）
--- 名册扫描结果缓存 30 秒，避免订单列表逐行刷新时反复遍历千人名册
local rosterCache = { at = 0, map = nil }

function WGA.EnchantCanWhisper(name)
  if type(name) ~= "string" or name == "" then return false end
  if type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" then return false end
  local t = now()
  local cache = rosterCache
  if not cache.map or t - cache.at > 30 then
    local map = {}
    local total = tonumber(GetNumGuildMembers()) or 0
    local realm = (GetRealmName and GetRealmName()) or ""
    for i = 1, total do
      local r = { pcall(GetGuildRosterInfo, i) }
      if r[1] and type(r[2]) == "string" then
        local short, suffix = r[2]:match("^([^%-]+)%-(.+)$")
        local nm = short or r[2]
        local sameRealm = (not suffix or suffix == "" or realm == "" or suffix == realm)
        if sameRealm and r[10] then map[nm] = true end
      end
    end
    cache.at = t
    cache.map = map
  end
  return cache.map[name] == true
end

local function channelSourceName(channelName)
  local name = tostring(channelName or "")
  name = (name:match("^(.-)%s*%-%s*") or name):gsub("%s+$", "")
  name = name:gsub("%s+%d+$", "")
  if name == "交易" or name == "Trade" then return "交易" end
  if name == "大脚" or name == "大脚世界频道" or name == "DaJiao" then return "大脚" end
  if name == "WGA订单" then return "WGA订单" end
  return nil
end

function WGA.EnchantJoinOrderChannel()
  if WGA.JoinChatChannel then
    return WGA.JoinChatChannel("WGA订单")
  end
  return false, "no_join"
end

local function ensureListener()  if listenerFrame then return end
  if type(CreateFrame) ~= "function" then return end
  listenerFrame = CreateFrame("Frame")
  listenerFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  if WGA.ApplyEnchantListen then WGA.ApplyEnchantListen() end
  listenerFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "CHAT_MSG_GUILD" then
      local ok, err = pcall(processChat, arg1, arg2, false, "公会", false)
      if not ok then
        drop("error")
        local db = getDB()
        if db and settingsOf(db).debug then
          print("|cffff6666WGA|r 附魔订单解析异常: " .. tostring(err))
        end
      end
    elseif event == "CHAT_MSG_YELL" then
      pcall(processChat, arg1, arg2, false, "喊", true)
    elseif event == "CHAT_MSG_CHANNEL" then
      local source = channelSourceName(arg4)
      if source then pcall(processChat, arg1, arg2, false, source, true) end
    elseif event == "CHAT_MSG_SAY" then
      if sayProbe and (now() - (sayProbe.at or 0)) <= 10 then
        local echoed = plainString(arg1)
        local hit = false
        if echoed and echoed ~= "" then
          hit = echoed:find(sayProbe.text, 1, true) ~= nil
            or sayProbe.text:find(echoed, 1, true) ~= nil
        end
        if WGA.EnchantUiLog then
          WGA.EnchantUiLog("send-echo", string.format("matched=%s from=%s text=%s",
            hit and "yes" or "no", tostring(plainString(arg2) or "?"), tostring(echoed or "")))
        end
        sayProbe = nil
      end
      local db = getDB()
      if not (db and settingsOf(db).test_mode == true) then
        pcall(processChat, arg1, arg2, false, "说", true)
      end
      if db and settingsOf(db).test_mode == true then
        local ok, err = pcall(processChat, arg1, arg2, true, "测试", false)
        if not ok then
          drop("error")
          if settingsOf(db).debug then
            print("|cffff6666WGA|r 附魔订单测试解析异常: " .. tostring(err))
          end
        end
      end
    elseif event == "PLAYER_REGEN_ENABLED" then
      if C_Timer and C_Timer.After then
        C_Timer.After(1.5, function() pcall(WGA.EnchantFlushOutbox) end)
      else
        pcall(WGA.EnchantFlushOutbox)
      end
    end
  end)
  if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(60, function() pcall(WGA.EnchantTick) end)
  end
end

function WGA.ApplyEnchantListen()
  if not listenerFrame then return end
  local live = true
  if WGA.BgLive then live = WGA.BgLive("orders") and true or false end
  local events = { "CHAT_MSG_GUILD", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL" }
  for i = 1, #events do
    if live then
      pcall(listenerFrame.RegisterEvent, listenerFrame, events[i])
    else
      pcall(listenerFrame.UnregisterEvent, listenerFrame, events[i])
    end
  end
end

function WGA.InitEnchantOrders()
  WGA.EnchantEnsureDB()
  WGA.EnchantInitOrderSeq()
  ensureListener()
  if WGA.ApplyEnchantListen then WGA.ApplyEnchantListen() end
  WGA.EnchantTick()
  notifyRefresh()
  if C_Timer and C_Timer.After then
    C_Timer.After(3, function() pcall(WGA.EnchantFlushOutbox) end)
  end
end

--- 当前是否测试模式（广播走 SAY、监听 SAY 订单）
function WGA.EnchantIsTestMode()
  local db = getDB()
  return db ~= nil and settingsOf(db).test_mode == true
end

-- ---------------------------------------------------------------- 隐藏配方

--- 配方键：kind = "enchant" / "item"
function WGA.EnchantRecipeKey(kind, id)
  return (kind == "item" and "i:" or "e:") .. tostring(tonumber(id) or id)
end

--- 按角色存取的配方集合（field = "hidden" / "favorite"；键 = 角色名@服务器）
local function recipeStore(field, create)
  local db = getDB()
  if not db then return nil end
  if type(db[field]) ~= "table" then
    if not create then return nil end
    db[field] = {}
  end
  local key = playerKey()
  if not key then return nil end
  local perChar = db[field][key]
  if type(perChar) ~= "table" then
    if not create then return nil end
    perChar = {}
    db[field][key] = perChar
  end
  return perChar
end

local function hiddenStore(create) return recipeStore("hidden", create) end

-- 聊天附魔喊话里反复出现的配方。每个角色只预填一次，之后以手动收藏/取消为准。
local DEFAULT_FAVORITES = {
  { "enchant", 1900 }, -- 十字军
  { "enchant", 803 },  -- 烈焰 / 灼热
  { "enchant", 8217 }, -- 启示
  { "enchant", 8721 }, -- 恢复
  { "enchant", 8216 }, -- 洞察
  { "enchant", 1894 }, -- 寒冰
  { "enchant", 8212 }, -- 双手 100 治疗
  { "enchant", 8211 }, -- 双手 55 法伤
  { "enchant", 7662 }, -- 双手 65 法伤
  { "enchant", 2646 }, -- 双手 25 敏捷
  { "enchant", 2564 }, -- 15 敏捷
  { "enchant", 2563 }, -- 15 力量
  { "enchant", 856 },  -- 项链 / 护腕 力量
  { "enchant", 904 },  -- 项链 / 护腕 / 鞋 敏捷
  { "enchant", 925 },  -- 项链 / 护腕 防御
  { "enchant", 8218 }, -- 项链 法术强度
  { "enchant", 8219 }, -- 项链 治疗
  { "enchant", 1891 }, -- 胸 全属性+4
  { "enchant", 928 },  -- 胸 全属性+3
  { "enchant", 1892 }, -- 胸 耐力+10
  { "enchant", 1893 }, -- 胸 智力+10
  { "enchant", 7665 }, -- 护腕 法术强度+16
  { "enchant", 2566 }, -- 护腕 治疗
  { "enchant", 1885 }, -- 护腕 力量+9
  { "enchant", 7656 }, -- 护腕 敏捷+9
  { "enchant", 1886 }, -- 护腕 / 盾 耐力+9
  { "enchant", 1901 }, -- 护腕 智力+9
  { "enchant", 8214 }, -- 护腕 防御+9
  { "enchant", 8206 }, -- 手套 敏捷+10
  { "enchant", 8207 }, -- 手套 力量+10
  { "enchant", 8210 }, -- 手套 剥皮
  { "enchant", 909 },  -- 手套 采药
  { "enchant", 930 },  -- 手套 骑乘
  { "enchant", 931 },  -- 手套 加速
  { "enchant", 7647 }, -- 手套 奥术
  { "enchant", 7646 }, -- 手套 神圣
  { "enchant", 8737 }, -- 鞋 移动速度+8%
  { "enchant", 929 },  -- 鞋 耐力+7
  { "enchant", 1887 }, -- 鞋 敏捷+7
  { "enchant", 911 },  -- 鞋 移动速度+4%
  { "enchant", 7667 }, -- 披风 敏捷+5
  { "enchant", 1888 }, -- 披风 全抗性+5
  { "enchant", 1889 }, -- 披风 护甲+70
  { "enchant", 7663 }, -- 盾 耐力+12
  { "enchant", 7661 }, -- 副手 智力+6 精神+5
  { "item", 11645 },
  { "item", 11646 },
  { "item", 11647 },
  { "item", 11648 },
  { "item", 11649 },
  { "item", 11642 },
  { "item", 11622 },
  -- 最高一档护甲片：毛皮护甲片，以及同档的秘法 / 力效毛皮护甲片
  { "item", 15564 },
  { "item", 252487 },
  { "item", 252488 },
}

-- 已经预填过的角色，只补最高一档护甲片
local ARMOR_KIT_FAVORITES = { 15564, 252487, 252488 }

-- 上一版默认收藏过的低档护甲片，改成只留最高档时取消
local LOWER_ARMOR_KITS = {
  2304, 2313, 4265, 8173,
  252436, 252437, 252452, 252453, 252462, 252463,
}

local function ensureDefaultFavorites()
  local db = getDB()
  if not db then return end
  local key = playerKey()
  if not key then return end
  if type(db.favorite_seeded) ~= "table" then db.favorite_seeded = {} end
  local seeded = db.favorite_seeded[key]
  if seeded == 3 then return end
  local store = recipeStore("favorite", true)
  if not store then return end
  if not seeded then
    for i = 1, #DEFAULT_FAVORITES do
      local row = DEFAULT_FAVORITES[i]
      store[WGA.EnchantRecipeKey(row[1], row[2])] = true
    end
  else
    for i = 1, #ARMOR_KIT_FAVORITES do
      store[WGA.EnchantRecipeKey("item", ARMOR_KIT_FAVORITES[i])] = true
    end
    for i = 1, #LOWER_ARMOR_KITS do
      store[WGA.EnchantRecipeKey("item", LOWER_ARMOR_KITS[i])] = nil
    end
  end
  db.favorite_seeded[key] = 3
end

--- 切换集合里的配方，返回切换后的布尔值（true = 已在集合里）
local function toggleRecipe(field, kind, id)
  local store = recipeStore(field, true)
  if not store then return false end
  local key = WGA.EnchantRecipeKey(kind, id)
  if store[key] then
    store[key] = nil
    return false
  end
  store[key] = true
  return true
end

local function countRecipes(field)
  local store = recipeStore(field, false)
  local n = 0
  if store then for _ in pairs(store) do n = n + 1 end end
  return n
end

--- 该角色是否隐藏了这条配方
function WGA.EnchantIsHidden(kind, id)
  local store = hiddenStore(false)
  return store ~= nil and store[WGA.EnchantRecipeKey(kind, id)] == true
end

--- 切换隐藏状态，返回切换后的布尔值（true = 已隐藏）
function WGA.EnchantToggleHidden(kind, id)
  return toggleRecipe("hidden", kind, id)
end

--- 当前角色隐藏的配方数量
function WGA.EnchantHiddenCount()
  return countRecipes("hidden")
end

--- 该角色是否收藏了这条配方
function WGA.EnchantIsFavorite(kind, id)
  ensureDefaultFavorites()
  local store = recipeStore("favorite", false)
  return store ~= nil and store[WGA.EnchantRecipeKey(kind, id)] == true
end

--- 切换收藏状态，返回切换后的布尔值（true = 已收藏）
function WGA.EnchantToggleFavorite(kind, id)
  ensureDefaultFavorites()
  return toggleRecipe("favorite", kind, id)
end

--- 当前角色收藏的配方数量
function WGA.EnchantFavoriteCount()
  ensureDefaultFavorites()
  return countRecipes("favorite")
end

-- ---------------------------------------------------------------- 界面事件日志

local UI_LOG_MAX = 40

--- 界面事件日志（写入 WGADB.debug.ui_log，保留最近 40 条，重载后可在 SavedVariables 读）
function WGA.EnchantUiLog(kind, text)
  WGADB = WGADB or {}
  if type(WGADB.debug) ~= "table" then WGADB.debug = {} end
  local log = WGADB.debug.ui_log
  if type(log) ~= "table" then
    log = {}
    WGADB.debug.ui_log = log
  end
  log[#log + 1] = { at = now(), kind = tostring(kind or "info"), text = tostring(text or "") }
  while #log > UI_LOG_MAX do table.remove(log, 1) end
end

--- 打印最近界面事件（/wga enchant uilog）
function WGA.EnchantUiLogDump(limit)
  local log = type(WGADB) == "table" and type(WGADB.debug) == "table" and WGADB.debug.ui_log or nil
  if type(log) ~= "table" or #log == 0 then
    print("|cff33ff99WGA|r 界面事件日志为空：打开附魔浮框并点一次「下单」/「隐藏」后重试")
    return
  end
  limit = math.min(tonumber(limit) or UI_LOG_MAX, #log)
  print(string.format("|cff33ff99WGA|r 界面事件日志（最近 %d 条）", limit))
  for i = #log - limit + 1, #log do
    local e = log[i]
    local stamp = WGA.FormatTime and WGA.FormatTime(e.at) or tostring(e.at)
    print(string.format("  %s [%s] %s", tostring(stamp), tostring(e.kind), tostring(e.text)))
  end
end

--- 生成草稿订单（角色面板与 /wga enchant new 共用）
--- kind = "enchant"（默认）或 "item"（物品强化）
--- 同附魔/同强化同部位已有未完成的自己订单时直接复用，避免连点造重复
--- @return table|nil order, string|nil err, boolean|nil existed
function WGA.EnchantCreateDraft(enhanceId, slot, mats, kind)
  local db = getDB()
  if not db then return nil, "db" end
  kind = kind == "item" and "item" or "enchant"
  local value = normalizeEnchantId(enhanceId)
  slot = string.upper(trim(tostring(slot or "")))
  if not value then return nil, kind == "item" and "item" or "enchant" end
  if not isSlot(slot) then return nil, "slot" end

  local isTest = db.settings.test_mode == true
  for _, order in pairs(db.orders) do
    local sameKind = (order.kind or "enchant") == kind
    local sameId = kind == "item" and order.item_id == value or kind == "enchant" and order.enchant_id == value
    if order.mine and sameKind and sameId and order.slot == slot
      and order.status ~= "done" and order.status ~= "expired"
      and (order.test == true) == isTest then
      order.mats = mats ~= false
      notifyRefresh()
      return order, nil, true
    end
  end

  local t = now()
  local id, idErr = WGA.EnchantNewOrderId(nil, db.orders)
  if not id then return nil, idErr or "id" end
  local order = {
    id = id,
    kind = kind,
    enchant_id = kind == "enchant" and value or nil,
    item_id = kind == "item" and value or nil,
    slot = slot,
    mats = mats ~= false,
    mine = true,
    author = (UnitName and UnitName("player")) or "?",
    author_key = playerNameKey(),
    created_at = t,
    received_at = t,
    expires_at = t + ttlSeconds(),
    status = "draft",
    broadcasts = 0,
    test = db.settings.test_mode == true,
    note = {},
    note_truncated = false,
  }
  db.orders[id] = order
  notifyRefresh()
  return order
end

--- 查找同附魔/同强化、同部位、同模式下未完成的自己订单（供浮框按钮判断）
--- @return table|nil
function WGA.EnchantFindDraft(enhanceId, slot, kind)
  local db = getDB()
  if not db then return nil end
  kind = kind == "item" and "item" or "enchant"
  local value = normalizeEnchantId(enhanceId)
  slot = string.upper(trim(tostring(slot or "")))
  if not value or not isSlot(slot) then return nil end
  local isTest = db.settings.test_mode == true
  for _, order in pairs(db.orders) do
    local sameKind = (order.kind or "enchant") == kind
    local sameId = kind == "item" and order.item_id == value or kind == "enchant" and order.enchant_id == value
    if order.mine and sameKind and sameId and order.slot == slot
      and order.status ~= "done" and order.status ~= "expired"
      and (order.test == true) == isTest then
      return order
    end
  end
  return nil
end

--- 聊天命令：/wga enchant [debug|test|dump|clear|help|new <附魔ID> <部位> [0|1]]
function WGA.EnchantCommand(arg)
  local db = getDB()
  if not db then
    print("|cffff6666WGA|r 附魔订单存档来自更新版本，暂不写入")
    return
  end
  arg = trim(arg)
  local priceDump = arg:match("^[Pp][Rr][Ii][Cc][Ee]%s+[Dd][Uu][Mm][Pp]$")
  if priceDump then
    if WGA.EnchantPriceDump then
      WGA.EnchantPriceDump()
      print("|cff33ff99WGA|r 已写入 WGADB.debug.price_log，重载后可读 SavedVariables")
    else
      print("|cffff6666WGA|r 价格模块未加载")
    end
    return
  end
  local priceId = arg:match("^[Pp][Rr][Ii][Cc][Ee]%s+(%d+)$")
  if priceId then
    if WGA.EnchantPriceDebug then
      WGA.EnchantPriceDebug(tonumber(priceId))
    else
      print("|cffff6666WGA|r 价格模块未加载")
    end
    return
  end
  if arg:match("^[Uu][Ii][Ll][Oo][Gg]$") or arg:match("^[Uu][Ii][Ll][Oo][Gg]%s+%d+$") then
    WGA.EnchantUiLogDump(tonumber(arg:match("(%d+)$")))
    return
  end
  local cmd = string.lower(arg)

  if cmd == "" then
    if WGA.OpenEnchantMarks then
      WGA.OpenEnchantMarks()
    elseif WGA.SetMainTab then
      WGA.SetMainTab("chars")
    else
      print("|cffff6666WGA|r 附魔标记未加载，可用 /wga enchant help 查看命令")
    end
    return
  end

  if cmd == "help" then
    print("|cff33ff99WGA|r /wga enchant — 切到「角色」页签并高亮装备格附魔标记")
    print("|cff33ff99WGA|r /wga orders — 打开订单页签")
    print("|cff33ff99WGA|r /wga enchant debug — 切换解析日志")
    print("|cff33ff99WGA|r /wga enchant test — 切换测试模式（广播走 SAY，只监听 SAY）")
    print("|cff33ff99WGA|r /wga enchant dump — 打印最近 10 条订单")
    print("|cff33ff99WGA|r /wga enchant price <物品ID> — 逐层打印拍卖行取价结果")
    print("|cff33ff99WGA|r /wga enchant price dump — 把当前价格缓存写入 WGADB.debug.price_log")
    print("|cff33ff99WGA|r /wga enchant uilog [条数] — 打印最近界面事件（点击/隐藏）日志")
    print("|cff33ff99WGA|r /wga enchant clear — 清理已过期订单")
    print("|cff33ff99WGA|r /wga enchant new <附魔ID> <部位> [0|1] — 生成草稿订单")
    return
  end

  if cmd == "debug" then
    db.settings.debug = not (db.settings.debug == true)
    print(string.format("|cff33ff99WGA|r 附魔订单解析日志：%s", db.settings.debug and "开" or "关"))
    return
  end

  if cmd == "test" then
    local on = not (db.settings.test_mode == true)
    db.settings.test_mode = on
    if on then
      print("|cff33ff99WGA|r 已开启测试模式：广播走 SAY（只发给自己附近），监听 SAY 里的订单；测试订单在列表标「测试」")
    else
      -- 退出测试模式：清掉还没发出去的 SAY 队列，避免之后误发
      for i = #db.outbox, 1, -1 do
        if (db.outbox[i].channel or "GUILD") == "SAY" then table.remove(db.outbox, i) end
      end
      print("|cff33ff99WGA|r 已关闭测试模式：恢复公会频道；测试订单已从列表/角标隐藏（数据保留）")
    end
    notifyRefresh()
    return
  end

  if cmd == "dump" then
    local list = WGA.EnchantListOrders(false)
    local own = WGA.EnchantListOrders(true)
    for _, order in ipairs(own) do list[#list + 1] = order end
    if #list == 0 then
      print("|cff33ff99WGA|r 暂无附魔订单")
      return
    end
    local shown = 0
    for _, order in ipairs(list) do
      shown = shown + 1
      if shown > 10 then break end
      print(string.format("|cff33ff99WGA|r %s · 附魔 %s · %s · %s · %s%s",
        tostring(order.id), tostring(order.kind == "item" and order.item_id or order.enchant_id), tostring(order.slot),
        tostring(order.author or "我"), tostring(order.status), order.test and " · 测试" or ""))
    end
    print(string.format("|cff33ff99WGA|r 共 %d 条（进行中 %d）", #list, WGA.EnchantActiveCount()))
    return
  end

  if cmd == "clear" then
    local removed = WGA.EnchantCleanupExpired()
    print(string.format("|cff33ff99WGA|r 已清理 %d 条过期订单", removed))
    return
  end

  -- 聊天命令被 /wga 统一转小写，部位码需要还原成大写
  local subCmd, enchantId, slot, matsFlag = arg:match("^(%a+)%s+(%d+)%s+(%w+)%s*([01]?)")
  if string.lower(subCmd or "") == "new" and enchantId then
    local order, err, existed = WGA.EnchantCreateDraft(enchantId, slot, matsFlag ~= "0")
    if not order then
      if err == "enchant" or err == "slot" then
        print("|cff33ff99WGA|r 用法：/wga enchant new <附魔ID> <部位> [0|1]")
      else
        print("|cffff6666WGA|r 生成订单 ID 失败: " .. tostring(err))
      end
      return
    end
    if existed then
      print(string.format("|cff33ff99WGA|r 已有同附魔订单 %s（未完成），无需重复生成", tostring(order.id)))
    else
      print(string.format("|cff33ff99WGA|r 已生成订单 %s（到「订单」页广播）", tostring(order.id)))
    end
    return
  end

  print("|cff33ff99WGA|r 未知子命令。直接输入 /wga enchant 查看用法")
end
