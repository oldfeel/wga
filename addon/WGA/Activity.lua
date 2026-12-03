--[[ 本会活动：outbox / cache（无网络；桌面托盘同步）]]

WGA = WGA or {}

-- Forever 地下城 id（与 server / @wga/ui 对齐，精简名）
WGA.ACTIVITY_DUNGEONS = {
  { id = "ragefire-chasm", name = "怒焰裂谷" },
  { id = "halls-of-thane", name = "领主大厅" },
  { id = "ruins-of-lordaeron", name = "洛丹伦废墟" },
  { id = "wailing-caverns", name = "哀嚎洞穴" },
  { id = "the-deadmines", name = "死亡矿井" },
  { id = "shadowfang-keep", name = "影牙城堡" },
  { id = "blackfathom-deeps", name = "黑暗深渊" },
  { id = "the-stockade", name = "暴风城监狱" },
  { id = "wetlands-excavation", name = "挖掘场" },
  { id = "scarlet-monastery", name = "血色修道院" },
  { id = "city-of-dalaran", name = "达拉然城" },
  { id = "gnomeregan", name = "诺莫瑞根" },
  { id = "razorfen-kraul", name = "剃刀沼泽" },
  { id = "the-sunken-city", name = "沉没之城" },
  { id = "razorfen-downs", name = "剃刀高地" },
  { id = "crodok-hold", name = "克罗多克要塞" },
  { id = "uldaman", name = "奥达曼" },
  { id = "zul-farrak", name = "祖尔法拉克" },
  { id = "maraudon", name = "玛拉顿" },
  { id = "alcaz-island-prison", name = "奥卡兹监狱" },
  { id = "sunken-temple", name = "沉没的神庙" },
  { id = "blackrock-depths", name = "黑石深渊" },
  { id = "dire-maul", name = "厄运之槌" },
  { id = "blackthroat-keep", name = "黑喉要塞" },
  { id = "lower-blackrock-spire", name = "黑石塔下层" },
  { id = "upper-blackrock-spire", name = "黑石塔上层" },
  { id = "scholomance", name = "通灵学院" },
  { id = "stratholme", name = "斯坦索姆" },
  { id = "the-shapers-terrace", name = "塑造者之台" },
}

local function defaults()
  WGADB = WGADB or {}
  WGADB.activity_outbox = WGADB.activity_outbox or {}
  WGADB.activity_cache = WGADB.activity_cache or {}
  WGADB.activity_meta = WGADB.activity_meta or {}
end

-- 极简 JSON 解码（仅本桥接字段）
local function decodeJson(str)
  if type(str) ~= "string" or str == "" then return nil end
  local i, n = 1, #str
  local parseValue

  local function skipWs()
    while i <= n do
      local c = str:sub(i, i)
      if c == " " or c == "\t" or c == "\n" or c == "\r" then
        i = i + 1
      else
        break
      end
    end
  end

  local function parseString()
    i = i + 1
    local out = {}
    while i <= n do
      local c = str:sub(i, i)
      if c == '"' then
        i = i + 1
        return table.concat(out)
      end
      if c == "\\" then
        i = i + 1
        local e = str:sub(i, i)
        if e == "n" then out[#out + 1] = "\n"
        elseif e == "r" then out[#out + 1] = "\r"
        elseif e == "t" then out[#out + 1] = "\t"
        else out[#out + 1] = e end
        i = i + 1
      else
        out[#out + 1] = c
        i = i + 1
      end
    end
    return nil
  end

  local function parseNumber()
    local s = i
    if str:sub(i, i) == "-" then i = i + 1 end
    while i <= n and str:sub(i, i):match("[%d%.eE%+%]") do
      i = i + 1
    end
    return tonumber(str:sub(s, i - 1))
  end

  local function parseArray()
    i = i + 1
    local arr = {}
    skipWs()
    if str:sub(i, i) == "]" then
      i = i + 1
      return arr
    end
    while i <= n do
      arr[#arr + 1] = parseValue()
      skipWs()
      local c = str:sub(i, i)
      if c == "]" then
        i = i + 1
        return arr
      end
      if c ~= "," then return arr end
      i = i + 1
      skipWs()
    end
    return arr
  end

  local function parseObject()
    i = i + 1
    local obj = {}
    skipWs()
    if str:sub(i, i) == "}" then
      i = i + 1
      return obj
    end
    while i <= n do
      skipWs()
      if str:sub(i, i) ~= '"' then return obj end
      local key = parseString()
      skipWs()
      if str:sub(i, i) ~= ":" then return obj end
      i = i + 1
      obj[key] = parseValue()
      skipWs()
      local c = str:sub(i, i)
      if c == "}" then
        i = i + 1
        return obj
      end
      if c ~= "," then return obj end
      i = i + 1
    end
    return obj
  end

  parseValue = function()
    skipWs()
    local c = str:sub(i, i)
    if c == '"' then return parseString() end
    if c == "{" then return parseObject() end
    if c == "[" then return parseArray() end
    if c == "t" and str:sub(i, i + 3) == "true" then
      i = i + 4
      return true
    end
    if c == "f" and str:sub(i, i + 4) == "false" then
      i = i + 5
      return false
    end
    if c == "n" and str:sub(i, i + 3) == "null" then
      i = i + 4
      return nil
    end
    return parseNumber()
  end

  local ok, val = pcall(parseValue)
  if ok then return val end
  return nil
end

WGA.DecodeJson = decodeJson

local function isoNow()
  if WGA and WGA._ActivityIsoNow then
    return WGA._ActivityIsoNow()
  end
  local d = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
  if d and d.year then
    return string.format("%04d-%02d-%02dT%02d:%02d:%02dZ", d.year, d.month, d.monthDay, d.hour or 0, d.minute or 0, 0)
  end
  return tostring((GetServerTime and GetServerTime()) or time())
end

local function newClientId()
  local t = (GetTime and GetTime()) or 0
  local r = math.random(1000, 9999)
  return string.format("c%.0f-%d", t * 1000, r)
end

local function playerHost()
  local name = UnitName and UnitName("player") or nil
  local realm = GetRealmName and GetRealmName() or nil
  return name, realm
end

function WGA.ActivityPersistJson()
  defaults()
  if WGA.EncodeJson then
    WGADB.activity_outbox_json = WGA.EncodeJson(WGADB.activity_outbox)
    WGADB.activity_cache_json = WGA.EncodeJson(WGADB.activity_cache)
    WGADB.activity_meta_json = WGA.EncodeJson(WGADB.activity_meta)
  end
end

local function preferBridgeJson()
  -- 桌面写在 WGABridgeDB，避免主 SV Reload 冲掉 ack/cache
  local bridge = rawget(_G, "WGABridgeDB")
  if type(bridge) ~= "table" then return end
  if type(bridge.activity_outbox_json) == "string" and bridge.activity_outbox_json ~= "" then
    WGADB.activity_outbox_json = bridge.activity_outbox_json
  end
  if type(bridge.activity_cache_json) == "string" and bridge.activity_cache_json ~= "" then
    WGADB.activity_cache_json = bridge.activity_cache_json
  end
  if type(bridge.activity_meta_json) == "string" and bridge.activity_meta_json ~= "" then
    WGADB.activity_meta_json = bridge.activity_meta_json
  end
end

local function mergeOutboxPreferAcked(localBox, bridgeBox)
  if type(bridgeBox) ~= "table" then return localBox end
  if type(localBox) ~= "table" then return bridgeBox end
  local byId = {}
  for _, e in ipairs(bridgeBox) do
    if type(e) == "table" and e.client_id then
      byId[e.client_id] = e
    end
  end
  local out = {}
  local seen = {}
  for _, e in ipairs(localBox) do
    if type(e) == "table" and e.client_id then
      local b = byId[e.client_id]
      if b and (b.status == "acked" or b.status == "error") then
        out[#out + 1] = b
      else
        out[#out + 1] = e
      end
      seen[e.client_id] = true
    end
  end
  for _, e in ipairs(bridgeBox) do
    if type(e) == "table" and e.client_id and not seen[e.client_id] then
      out[#out + 1] = e
    end
  end
  return out
end

function WGA.ActivityLoadFromJsonStrings()
  defaults()
  preferBridgeJson()
  local localOutbox = WGADB.activity_outbox
  if type(WGADB.activity_outbox_json) == "string" and WGADB.activity_outbox_json ~= "" then
    local decoded = decodeJson(WGADB.activity_outbox_json)
    if type(decoded) == "table" then
      WGADB.activity_outbox = mergeOutboxPreferAcked(localOutbox, decoded)
    end
  end
  if type(WGADB.activity_cache_json) == "string" and WGADB.activity_cache_json ~= "" then
    local decoded = decodeJson(WGADB.activity_cache_json)
    if type(decoded) == "table" then
      WGADB.activity_cache = decoded
    end
  end
  if type(WGADB.activity_meta_json) == "string" and WGADB.activity_meta_json ~= "" then
    local decoded = decodeJson(WGADB.activity_meta_json)
    if type(decoded) == "table" then
      WGADB.activity_meta = decoded
    end
  end
end

function WGA.ActivityPendingCount()
  defaults()
  local n = 0
  for _, e in ipairs(WGADB.activity_outbox) do
    if type(e) == "table" and e.status == "pending" then
      n = n + 1
    end
  end
  return n
end

function WGA.ActivityEnqueue(op, payload)
  defaults()
  if WGA.CheckGuildScope then WGA.CheckGuildScope() end
  local scope = WGA.CurrentGuildScope and WGA.CurrentGuildScope() or nil
  if not scope then
    return nil, "公会信息尚未载入"
  end
  local entry = {
    client_id = newClientId(),
    op = op,
    scope_key = scope,
    status = "pending",
    error = nil,
    server_activity_id = nil,
    payload = payload or {},
    created_at = isoNow(),
  }
  WGADB.activity_outbox[#WGADB.activity_outbox + 1] = entry
  WGA.ActivityPersistJson()
  return entry
end

function WGA.ActivityCreate(fields)
  fields = fields or {}
  local title = fields.title and tostring(fields.title):match("^%s*(.-)%s*$") or ""
  if title == "" then
    return nil, "需要标题"
  end
  if WGA.CheckGuildScope then WGA.CheckGuildScope() end
  local scope = WGA.CurrentGuildScope and WGA.CurrentGuildScope() or nil
  if not scope then
    return nil, "公会信息尚未载入"
  end
  local hostName, hostRealm = playerHost()
  if not hostName then
    return nil, "角色信息未就绪"
  end
  if not hostRealm or hostRealm == "" then
    hostRealm = (GetNormalizedRealmName and GetNormalizedRealmName())
      or (GetRealmName and GetRealmName())
      or ""
  end
  if hostRealm == "" then
    return nil, "服务器名未就绪"
  end
  local scheduleMode = fields.schedule_mode == "scheduled" and "scheduled" or "fill"
  local category = fields.category or "custom"
  local slots = fields.slots or { tank = 1, healer = 1, dps = 3 }
  local payload = {
    title = title,
    description = fields.description or "",
    starts_at = fields.starts_at or "",
    schedule_mode = scheduleMode,
    category = category,
    instances = fields.instances or {},
    slots = slots,
    host_name = hostName,
    host_realm = hostRealm,
  }
  if scheduleMode == "scheduled" and (payload.starts_at == nil or payload.starts_at == "") then
    return nil, "预约活动需要开始时间"
  end
  if category == "dungeon" and #(payload.instances) == 0 then
    return nil, "地下城活动请选择副本"
  end
  return WGA.ActivityEnqueue("create", payload)
end

function WGA.ActivitySignup(activityId, role, status, note)
  if type(activityId) ~= "string" or activityId == "" then
    return nil, "无效活动"
  end
  status = status or "signed"
  role = role or "dps"
  return WGA.ActivityEnqueue("signup", {
    activity_id = activityId,
    status = status,
    role = role,
    note = note or "",
  })
end

function WGA.ActivityCheckIn(activityId)
  if type(activityId) ~= "string" or activityId == "" then
    return nil, "无效活动"
  end
  return WGA.ActivityEnqueue("check_in", { activity_id = activityId })
end

--- 合并 cache + 本人 pending create，供列表展示
function WGA.ActivityListRows(filter)
  defaults()
  filter = filter or "open"
  local rows = {}
  local scope = WGA.CurrentGuildScope and WGA.CurrentGuildScope() or nil
  local metaScope = WGADB.activity_meta and WGADB.activity_meta.guild_scope

  for _, a in ipairs(WGADB.activity_cache) do
    if type(a) == "table" and a.id then
      if not scope or not metaScope or metaScope == scope then
        local st = a.status or "open"
        local mine = a.my_host == true
        local include = true
        if filter == "open" then
          include = st == "open" or st == "draft" or st == "locked"
        elseif filter == "mine" then
          include = mine == true
        elseif filter == "all" then
          include = true
        end
        if include then
          rows[#rows + 1] = {
            id = a.id,
            title = a.title or "?",
            starts_at = a.starts_at,
            status = st,
            category = a.category,
            instances = a.instances,
            schedule_mode = a.schedule_mode,
            slots = a.slots,
            host = a.host_character,
            sync = "synced",
            my_signup = a.my_signup,
            pending = false,
          }
        end
      end
    end
  end

  for _, e in ipairs(WGADB.activity_outbox) do
    if type(e) == "table" and e.op == "create" and e.status == "pending" then
      local p = e.payload or {}
      if filter ~= "open" or true then
        if filter == "mine" or filter == "all" or filter == "open" then
          rows[#rows + 1] = {
            id = e.client_id,
            title = p.title or "?",
            starts_at = p.starts_at,
            status = "pending",
            category = p.category,
            instances = p.instances,
            schedule_mode = p.schedule_mode,
            slots = p.slots,
            host = { name = p.host_name },
            sync = e.status == "error" and "error" or "pending",
            error = e.error,
            pending = true,
            client_id = e.client_id,
          }
        end
      end
    end
  end

  return rows
end

function WGA.ActivityMetaLine()
  defaults()
  local pending = WGA.ActivityPendingCount()
  local fetched = WGADB.activity_meta and WGADB.activity_meta.cache_fetched_at
  local scopeOk = WGA.GuildScopeReady and WGA.GuildScopeReady()
  local parts = {}
  if not scopeOk then
    parts[#parts + 1] = "公会信息尚未载入"
  else
    parts[#parts + 1] = "本会"
  end
  parts[#parts + 1] = string.format("待上传 %d", pending)
  if fetched then
    parts[#parts + 1] = "缓存 " .. tostring(fetched):sub(1, 19)
  else
    parts[#parts + 1] = "尚无服务器缓存"
  end
  return table.concat(parts, " · ")
end

function WGA.InitActivity()
  defaults()
  WGA.ActivityLoadFromJsonStrings()
  WGA.ActivityPersistJson()
end
