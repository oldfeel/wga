--[[ 本会活动：outbox / cache（无网络；桌面托盘同步）]]

WGA = WGA or {}

-- Forever 地下城等级段对齐游戏「寻求组队」展示（翅膀合并）
WGA.ACTIVITY_DUNGEONS = {
  { id = "ragefire-chasm", name = "怒焰裂谷", level = "13-18" },
  { id = "halls-of-thane", name = "领主大厅", level = "13-20" },
  { id = "ruins-of-lordaeron", name = "洛丹伦废墟", level = "15-22" },
  { id = "wailing-caverns", name = "哀嚎洞穴", level = "15-24" },
  { id = "the-deadmines", name = "死亡矿井", level = "17-26" },
  { id = "shadowfang-keep", name = "影牙城堡", level = "20-30" },
  { id = "blackfathom-deeps", name = "黑暗深渊", level = "24-32" },
  { id = "the-stockade", name = "暴风城监狱", level = "24-32" },
  { id = "wetlands-excavation", name = "挖掘场", level = "26-33" },
  -- 血色与寻求组队一致：四翼分列（等级不够时大教堂不会出现在适龄列表）
  { id = "scarlet-monastery-graveyard", name = "血色·墓地", level = "30-38" },
  { id = "scarlet-monastery-library", name = "血色·图书馆", level = "33-41" },
  { id = "scarlet-monastery-armory", name = "血色·军械库", level = "36-44" },
  { id = "scarlet-monastery-cathedral", name = "血色·大教堂", level = "38-46" },
  { id = "city-of-dalaran", name = "达拉然城", level = "28-35" },
  { id = "gnomeregan", name = "诺莫瑞根", level = "29-38" },
  { id = "razorfen-kraul", name = "剃刀沼泽", level = "29-38" },
  { id = "the-sunken-city", name = "沉没之城", level = "35-42" },
  { id = "razorfen-downs", name = "剃刀高地", level = "37-46" },
  { id = "crodok-hold", name = "克罗多克要塞", level = "40-47" },
  { id = "uldaman", name = "奥达曼", level = "41-51" },
  { id = "zul-farrak", name = "祖尔法拉克", level = "44-54" },
  { id = "maraudon", name = "玛拉顿", level = "46-55" },
  { id = "alcaz-island-prison", name = "奥卡兹监狱", level = "48-55" },
  { id = "sunken-temple", name = "沉没的神庙", level = "50-60" },
  { id = "blackrock-depths", name = "黑石深渊", level = "52-60" },
  { id = "dire-maul", name = "厄运之槌", level = "54-60" },
  { id = "blackthroat-keep", name = "黑喉要塞", level = "55-60" },
  { id = "lower-blackrock-spire", name = "黑石塔下层", level = "55-60" },
  { id = "upper-blackrock-spire", name = "黑石塔上层", level = "59-60" },
  { id = "scholomance", name = "通灵学院", level = "58-60" },
  { id = "stratholme", name = "斯坦索姆", level = "58-60" },
  { id = "the-shapers-terrace", name = "塑造者之台", level = "58-60" },
}

-- Forever 团队副本目录（60 级团本，首批开放）
WGA.ACTIVITY_RAIDS = {
  { id = "barrow-deeps", name = "深穴", level = "60-60" },
  { id = "hyjal-summit", name = "海加尔峰", level = "60-60" },
  { id = "onyxias-lair", name = "奥妮克希亚的巢穴", level = "60-60" },
}

-- Forever 任务地图（对齐寻求组队·任务和地图；含无限新增区）
WGA.ACTIVITY_ZONES = {
  { id = "zephyr-isle", name = "泽风岛", level = "1-12" },
  { id = "durotar", name = "杜隆塔尔", level = "1-10" },
  { id = "mulgore", name = "莫高雷", level = "1-10" },
  { id = "tirisfal-glades", name = "提瑞斯法林地", level = "1-10" },
  { id = "elwynn-forest", name = "艾尔文森林", level = "1-10" },
  { id = "dun-morogh", name = "丹莫罗", level = "1-10" },
  { id = "teldrassil", name = "泰达希尔", level = "1-10" },
  { id = "loch-modan", name = "洛克莫丹", level = "10-20" },
  { id = "westfall", name = "西部荒野", level = "10-20" },
  { id = "darkshore", name = "黑海岸", level = "10-20" },
  { id = "the-barrens", name = "贫瘠之地", level = "10-25" },
  { id = "redridge-mountains", name = "赤脊山", level = "15-25" },
  { id = "stonetalon-mountains", name = "石爪山脉", level = "15-27" },
  { id = "ashenvale", name = "灰谷", level = "18-30" },
  { id = "wetlands", name = "湿地", level = "20-30" },
  { id = "duskwood", name = "暮色森林", level = "20-30" },
  { id = "hillsbrad-foothills", name = "希尔斯布莱德丘陵", level = "20-30" },
  { id = "thousand-needles", name = "千针石林", level = "25-35" },
  { id = "arathi-highlands", name = "阿拉希高地", level = "30-40" },
  { id = "desolace", name = "凄凉之地", level = "30-40" },
  { id = "stranglethorn-vale", name = "荆棘谷", level = "30-45" },
  { id = "alterac-mountains", name = "奥特兰克山脉", level = "30-40" },
  { id = "dustwallow-marsh", name = "尘泥沼泽", level = "35-45" },
  { id = "badlands", name = "荒芜之地", level = "35-45" },
  { id = "swamp-of-sorrows", name = "悲伤沼泽", level = "35-45" },
  { id = "riverglades", name = "河林", level = "35-45" },
  { id = "feralas", name = "菲拉斯", level = "40-50" },
  { id = "tanaris", name = "塔纳利斯", level = "40-50" },
  { id = "the-hinterlands", name = "辛特兰", level = "40-50" },
  { id = "deadwind-pass", name = "逆风小径", level = "50-60" },
  { id = "searing-gorge", name = "灼热峡谷", level = "45-50" },
  { id = "azshara", name = "艾萨拉", level = "45-55" },
  { id = "blasted-lands", name = "诅咒之地", level = "45-55" },
  { id = "felwood", name = "费伍德森林", level = "48-55" },
  { id = "ungoro-crater", name = "安戈洛环形山", level = "48-55" },
  { id = "burning-steppes", name = "燃烧平原", level = "50-60" },
  { id = "western-plaguelands", name = "西瘟疫之地", level = "51-58" },
  { id = "eastern-plaguelands", name = "东瘟疫之地", level = "53-60" },
  { id = "winterspring", name = "冬泉谷", level = "53-60" },
  { id = "silithus", name = "希利苏斯", level = "55-60" },
  { id = "mount-hyjal", name = "海加尔山", level = "58-60" },
}

-- Forever 战场（当前 4 张，等级为可报名下限–60）
WGA.ACTIVITY_BATTLEGROUNDS = {
  { id = "warsong-gulch", name = "战歌峡谷", level = "10-60", size = "10v10" },
  { id = "arathi-basin", name = "阿拉希盆地", level = "20-60", size = "15v15" },
  { id = "darkspear-islands", name = "暗矛群岛", level = "30-60", size = "15v15" },
  { id = "alterac-valley", name = "奥特兰克山谷", level = "51-60", size = "40v40" },
}

-- 寻求组队活动名 → WGA id（含翅膀/别名；按长名优先匹配）
local LFG_NAME_TO_ID = {
  ["怒焰裂谷"] = "ragefire-chasm",
  ["领主大厅"] = "halls-of-thane",
  ["洛丹伦废墟"] = "ruins-of-lordaeron",
  ["哀嚎洞穴"] = "wailing-caverns",
  ["死亡矿井"] = "the-deadmines",
  ["影牙城堡"] = "shadowfang-keep",
  ["黑暗深渊"] = "blackfathom-deeps",
  ["暴风城监狱"] = "the-stockade",
  ["挖掘场：湿地"] = "wetlands-excavation",
  ["挖掘场"] = "wetlands-excavation",
  ["血色修道院 - 墓地"] = "scarlet-monastery-graveyard",
  ["血色修道院：墓地"] = "scarlet-monastery-graveyard",
  ["血色修道院 - 图书馆"] = "scarlet-monastery-library",
  ["血色修道院：图书馆"] = "scarlet-monastery-library",
  ["血色修道院 - 军械库"] = "scarlet-monastery-armory",
  ["血色修道院：军械库"] = "scarlet-monastery-armory",
  ["血色修道院 - 教堂"] = "scarlet-monastery-cathedral",
  ["血色修道院 - 大教堂"] = "scarlet-monastery-cathedral",
  ["血色修道院：大教堂"] = "scarlet-monastery-cathedral",
  ["血色修道院：教堂"] = "scarlet-monastery-cathedral",
  ["达拉然城"] = "city-of-dalaran",
  ["诺莫瑞根"] = "gnomeregan",
  ["剃刀沼泽"] = "razorfen-kraul",
  ["沉没之城"] = "the-sunken-city",
  ["剃刀高地"] = "razorfen-downs",
  ["克罗多克要塞"] = "crodok-hold",
  ["奥达曼"] = "uldaman",
  ["祖尔法拉克"] = "zul-farrak",
  ["玛拉顿"] = "maraudon",
  ["奥卡兹监狱"] = "alcaz-island-prison",
  ["沉没的神庙"] = "sunken-temple",
  ["阿塔哈卡神庙"] = "sunken-temple",
  ["黑石深渊"] = "blackrock-depths",
  ["厄运之槌"] = "dire-maul",
  ["黑喉要塞"] = "blackthroat-keep",
  ["黑石塔下层"] = "lower-blackrock-spire",
  ["黑石塔上层"] = "upper-blackrock-spire",
  ["通灵学院"] = "scholomance",
  ["斯坦索姆"] = "stratholme",
  ["塑造者之台"] = "the-shapers-terrace",
  ["造物者之台"] = "the-shapers-terrace",
}

local LFG_NAME_KEYS = {}
for name in pairs(LFG_NAME_TO_ID) do
  LFG_NAME_KEYS[#LFG_NAME_KEYS + 1] = name
end
table.sort(LFG_NAME_KEYS, function(a, b)
  return #a > #b
end)

local function lfgNameToId(fullName)
  if type(fullName) ~= "string" or fullName == "" then return nil end
  if LFG_NAME_TO_ID[fullName] then return LFG_NAME_TO_ID[fullName] end
  for _, name in ipairs(LFG_NAME_KEYS) do
    if fullName:find(name, 1, true) then return LFG_NAME_TO_ID[name] end
  end
  return nil
end

local function parseLevelRange(level)
  if type(level) ~= "string" then return nil, nil end
  -- WoW Lua 5.1 按字节匹配，UTF-8 破折号不能放进 []；先归一成 ASCII -
  level = level
    :gsub("\226\128\147", "-") -- U+2013 -
    :gsub("\226\128\148", "-") -- U+2014 -
    :gsub("～", "-")
    :gsub("~", "-")
  local a, b = level:match("(%d+)%s*%-%s*(%d+)")
  if not a then
    local n = level:match("(%d+)")
    if n then
      local v = tonumber(n)
      return v, v
    end
    return nil, nil
  end
  return tonumber(a), tonumber(b)
end

--- 角色等级是否落在推荐段内（与寻求组队一致：不到最低级不显示）
local function levelFitsBand(lv, lo, hi)
  if not lo or not hi then return true end
  if lo > hi then lo, hi = hi, lo end
  return lv >= lo and lv <= hi
end

local function sortByLevel(list)
  local out = {}
  for i, d in ipairs(list or {}) do
    out[i] = d
  end
  table.sort(out, function(a, b)
    local alo = parseLevelRange(a and a.level)
    local blo = parseLevelRange(b and b.level)
    alo = alo or 999
    blo = blo or 999
    if alo ~= blo then return alo < blo end
    local _, ahi = parseLevelRange(a and a.level)
    local _, bhi = parseLevelRange(b and b.level)
    ahi, bhi = ahi or alo, bhi or blo
    if ahi ~= bhi then return ahi < bhi end
    return tostring(a and a.name or "") < tostring(b and b.name or "")
  end)
  return out
end

local function visibleCatalog(all, showAll)
  if showAll then return sortByLevel(all), "all" end
  local lv = (UnitLevel and tonumber(UnitLevel("player"))) or 1
  local out = {}
  for _, d in ipairs(all or {}) do
    local lo, hi = parseLevelRange(d.level)
    if levelFitsBand(lv, lo, hi) then
      out[#out + 1] = d
    end
  end
  return sortByLevel(out), "level"
end

--- 创建页地下城列表（不用 C_LFGList，避免 Request/UPDATE 死循环）
function WGA.VisibleActivityDungeons(showAll)
  return visibleCatalog(WGA.ACTIVITY_DUNGEONS, showAll)
end

--- 创建页团队副本列表
function WGA.VisibleActivityRaids(showAll)
  return visibleCatalog(WGA.ACTIVITY_RAIDS, showAll)
end

--- 创建页任务地图列表
function WGA.VisibleActivityZones(showAll)
  return visibleCatalog(WGA.ACTIVITY_ZONES, showAll)
end

--- 创建页战场列表
function WGA.VisibleActivityBattlegrounds(showAll)
  return visibleCatalog(WGA.ACTIVITY_BATTLEGROUNDS, showAll)
end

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

--- 插件侧生成的活动 ID（UUID v4 形态），创建与后续更新都用它；服务器原样落库
--- 纯算术生成，不依赖 math.random / randomseed / bit 库
local activityIdSeq = 0
local function newActivityId()
  activityIdSeq = activityIdSeq + 1
  local t = math.floor(((GetTime and GetTime()) or 0) * 1000)
  local s = (GetServerTime and GetServerTime()) or 0
  local g = 0
  if UnitGUID then
    local guid = UnitGUID("player") or ""
    for i = 1, #guid do
      g = (g * 33 + string.byte(guid, i)) % 2147483647
    end
  end
  local state = (t + s * 1009 + g + activityIdSeq * 7919) % 2147483647
  if state < 1 then state = 1 end
  local function nextByte()
    state = (state * 1103515245 + 12345) % 2147483647
    return state % 256
  end
  local b = {}
  for i = 1, 16 do
    b[i] = nextByte()
  end
  b[7] = (b[7] % 16) + 64   -- version 4
  b[9] = (b[9] % 64) + 128  -- variant 10xx
  return string.format(
    "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
    b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8],
    b[9], b[10], b[11], b[12], b[13], b[14], b[15], b[16]
  )
end

local function isActivityUuid(s)
  if type(s) ~= "string" then return false end
  return s:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil
end

local function playerHost()
  local name = UnitName and UnitName("player") or nil
  if (not name or name == "") and type(UnitFullName) == "function" then
    local ok, n = pcall(UnitFullName, "player")
    if ok and type(n) == "string" and n ~= "" then name = n end
  end
  local realm = nil
  if WGA.ResolvePlayerRealm then
    realm = WGA.ResolvePlayerRealm()
  end
  if not realm or realm == "" then
    realm = (GetNormalizedRealmName and GetNormalizedRealmName())
      or (GetRealmName and GetRealmName())
      or "Forever"
  end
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

local function jsonLooksNonEmptyArray(s)
  if type(s) ~= "string" then return false end
  s = s:match("^%s*(.-)%s*$") or ""
  if s == "" or s == "[]" or s == "{}" then return false end
  return true
end

local function preferBridgeJson()
  -- 桌面写在 WGABridgeDB，避免主 SV Reload 冲掉 ack/cache
  local bridge = rawget(_G, "WGABridgeDB")
  if type(bridge) ~= "table" then return end
  -- 空数组 "[]" 不覆盖：否则会冲掉插件刚入队、尚未被桌面 ack 的 outbox
  if type(bridge.activity_outbox_json) == "string"
      and bridge.activity_outbox_json ~= ""
      and bridge.activity_outbox_json ~= "[]" then
    WGADB.activity_outbox_json = bridge.activity_outbox_json
  end
  -- 主 SV 常被写成 []，桥接文件才有桌面拉回的列表：非空桥接优先，空桥接不覆盖非空主缓存
  if jsonLooksNonEmptyArray(bridge.activity_cache_json) then
    WGADB.activity_cache_json = bridge.activity_cache_json
  elseif jsonLooksNonEmptyArray(WGADB.activity_cache_json) then
    -- keep main
  elseif type(bridge.activity_cache_json) == "string" and bridge.activity_cache_json ~= "" then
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

function WGA.ActivityEnqueue(op, payload, opts)
  defaults()
  opts = opts or {}
  if WGA.CheckGuildScope then WGA.CheckGuildScope() end
  local scope = opts.scope_key
  if type(scope) ~= "string" or scope == "" then
    scope = WGA.CurrentGuildScope and WGA.CurrentGuildScope() or nil
  end
  if not scope then
    return nil, "公会信息尚未载入"
  end
  payload = payload or {}
  local activityId = opts.activity_id or payload.activity_id
  local clientId
  if op == "create" then
    -- 创建：插件生成的 UUID 同时作为本地 client_id 与服务器活动 id
    if not isActivityUuid(activityId) then
      activityId = newActivityId()
    end
    clientId = activityId
    payload.activity_id = activityId
  else
    if not activityId or activityId == "" then
      return nil, "需要 activity_id"
    end
    payload.activity_id = activityId
    -- 报名/更新等：outbox 行用新 id，活动本体 id 在 payload
    clientId = newActivityId()
  end
  local entry = {
    client_id = clientId,
    op = op,
    scope_key = scope,
    status = "pending",
    error = nil,
    server_activity_id = nil,
    payload = payload,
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
  local scope = fields.scope_key
  if type(scope) ~= "string" or scope == "" then
    scope = WGA.CurrentGuildScope and WGA.CurrentGuildScope() or nil
  end
  if not scope then
    return nil, "请选择公会"
  end
  local hostName = type(fields.host_name) == "string" and fields.host_name:match("^%s*(.-)%s*$") or ""
  local hostRealm = type(fields.host_realm) == "string" and fields.host_realm:match("^%s*(.-)%s*$") or ""
  if hostName == "" then
    hostName, hostRealm = playerHost()
  end
  if not hostName or hostName == "" then
    return nil, "请选择主持角色"
  end
  if not hostRealm or hostRealm == "" then
    hostRealm = "Forever"
  end
  local scheduleMode = fields.schedule_mode == "scheduled" and "scheduled" or "fill"
  local category = fields.category or "custom"
  local slots = fields.slots or { tank = 1, healer = 1, dps = 3 }
  local activityId = fields.activity_id
  if not isActivityUuid(activityId) then
    activityId = newActivityId()
  end
  local payload = {
    activity_id = activityId,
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
  if (category == "dungeon" or category == "raid") and #(payload.instances) == 0 then
    return nil, category == "raid" and "团队副本活动请选择副本" or "地下城活动请选择副本"
  end
  return WGA.ActivityEnqueue("create", payload, { activity_id = activityId, scope_key = scope })
end

--- 按插件生成的活动 ID 更新（桌面桥接 PATCH）
--- 若仍是本地待上传的 create，则直接改 outbox 载荷，避免 PATCH 打到还不存在的活动
function WGA.ActivityUpdate(activityId, fields)
  if not isActivityUuid(activityId) then
    return nil, "无效活动 ID"
  end
  fields = fields or {}
  local title = fields.title and tostring(fields.title):match("^%s*(.-)%s*$") or nil
  if title == "" then
    return nil, "需要标题"
  end
  defaults()
  for _, e in ipairs(WGADB.activity_outbox) do
    if type(e) == "table" and e.op == "create"
        and (e.status == "pending" or e.status == "error")
        and (e.client_id == activityId or (e.payload and e.payload.activity_id == activityId)) then
      local p = e.payload or {}
      if title then p.title = title end
      if fields.description ~= nil then p.description = fields.description end
      if fields.starts_at ~= nil then p.starts_at = fields.starts_at end
      if fields.ends_at ~= nil then p.ends_at = fields.ends_at end
      if fields.category ~= nil then p.category = fields.category end
      if fields.schedule_mode ~= nil then p.schedule_mode = fields.schedule_mode end
      if fields.instances ~= nil then p.instances = fields.instances end
      if fields.slots ~= nil then p.slots = fields.slots end
      p.activity_id = activityId
      e.payload = p
      e.status = "pending"
      e.error = nil
      WGA.ActivityPersistJson()
      return e
    end
  end
  local payload = {
    activity_id = activityId,
    title = title,
    description = fields.description,
    starts_at = fields.starts_at,
    ends_at = fields.ends_at,
    status = fields.status,
    category = fields.category,
    schedule_mode = fields.schedule_mode,
    instances = fields.instances,
    slots = fields.slots,
    host_name = fields.host_name,
    host_realm = fields.host_realm,
  }
  if (payload.category == "dungeon" or payload.category == "raid")
      and type(payload.instances) == "table" and #payload.instances == 0 then
    return nil, payload.category == "raid" and "团队副本活动请选择副本" or "地下城活动请选择副本"
  end
  if payload.schedule_mode == "scheduled" and (payload.starts_at == nil or payload.starts_at == "") then
    return nil, "预约活动需要开始时间"
  end
  return WGA.ActivityEnqueue("update", payload, { activity_id = activityId })
end

--- 移除活动：未上传的 create 直接丢弃；已同步的本地立刻隐藏并 enqueue status=cancelled
function WGA.ActivityRemove(activityId)
  if not isActivityUuid(activityId) then
    return nil, "无效活动 ID"
  end
  defaults()
  local droppedPendingCreate = false
  local outbox = WGADB.activity_outbox
  for i = #outbox, 1, -1 do
    local e = outbox[i]
    if type(e) == "table" then
      local pid = e.payload and e.payload.activity_id
      local same = e.client_id == activityId or pid == activityId
        or e.server_activity_id == activityId
      if same and e.op == "create" and (e.status == "pending" or e.status == "error") then
        table.remove(outbox, i)
        droppedPendingCreate = true
      elseif same and e.op ~= "create" and (e.status == "pending" or e.status == "error") then
        -- 顺带清掉同活动未上传的报名/更新，避免对着已移除目标重试
        table.remove(outbox, i)
      end
    end
  end

  local cache = WGADB.activity_cache
  if type(cache) == "table" then
    for i = #cache, 1, -1 do
      local a = cache[i]
      if type(a) == "table" and a.id == activityId then
        table.remove(cache, i)
      end
    end
  end

  if droppedPendingCreate then
    WGA.ActivityPersistJson()
    return { local_only = true, activity_id = activityId }
  end

  local entry, err = WGA.ActivityEnqueue("update", {
    activity_id = activityId,
    status = "cancelled",
  }, { activity_id = activityId })
  if not entry then
    return nil, err
  end
  return entry
end

function WGA.ActivitySignup(activityId, role, status, note)
  if type(activityId) ~= "string" or activityId == "" then
    return nil, "无效活动"
  end
  status = status or "signed"
  local r = tostring(role or "dps"):lower()
  if role == "坦克" or r == "tank" then
    role = "tank"
  elseif role == "治疗" or r == "healer" or r == "heal" then
    role = "healer"
  elseif role == "伤害" or role == "输出" or r == "dps" or r == "damage" then
    role = "dps"
  else
    role = "dps"
  end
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

local function parseGuildScope(s)
  s = tostring(s or "")
  local rest = s:match("^g:(.+)$") or s
  local name, realm = rest:match("^(.-)%-(.*)$")
  if not name then
    return rest, ""
  end
  return name, realm or ""
end

--- 桌面 meta 常写 g:公会名-（无服务器），插件 scope 为 g:公会名-服务器 → 按公会名软匹配
local function activityScopeCompatible(metaScope, currentScope)
  if not metaScope or metaScope == "" or not currentScope or currentScope == "" then
    return true
  end
  if metaScope == currentScope then
    return true
  end
  local mn = select(1, parseGuildScope(metaScope))
  local cn = select(1, parseGuildScope(currentScope))
  if mn == "" or cn == "" then
    return false
  end
  return string.lower(mn) == string.lower(cn)
end

function WGA.ActivityCacheGuildName()
  defaults()
  local meta = WGADB.activity_meta
  if type(meta) == "table" then
    if type(meta.guild_name) == "string" and meta.guild_name ~= "" then
      return meta.guild_name
    end
    if type(meta.guild_scope) == "string" and meta.guild_scope ~= "" then
      return (select(1, parseGuildScope(meta.guild_scope)))
    end
  end
  return nil
end

local function viewGuildName()
  if WGA.GetActivityViewGuild then
    return WGA.GetActivityViewGuild()
  end
  if WGA.CurrentGuildName then
    return WGA.CurrentGuildName()
  end
  local scope = WGA.CurrentGuildScope and WGA.CurrentGuildScope() or nil
  return scope and select(1, parseGuildScope(scope)) or nil
end

local function rowMatchesViewGuild(rowGuildName, rowScope, viewName)
  if not viewName or viewName == "" then
    return true
  end
  local vn = string.lower(viewName)
  if type(rowGuildName) == "string" and rowGuildName ~= "" then
    return string.lower(rowGuildName) == vn
  end
  if type(rowScope) == "string" and rowScope ~= "" then
    local rn = select(1, parseGuildScope(rowScope))
    return rn ~= "" and string.lower(rn) == vn
  end
  -- 无公会标签的旧缓存：仅在查看「当前角色公会」时显示
  local cur = WGA.CurrentGuildName and WGA.CurrentGuildName() or nil
  return cur and string.lower(cur) == vn
end

local function buildActivityRowFromCache(a, metaScope, viewName)
  local rowScope = a.guild_scope or metaScope
  local st = a.status or "open"
  return {
    id = a.id,
    title = a.title or "?",
    description = a.description,
    starts_at = a.starts_at,
    status = st,
    category = a.category,
    instances = a.instances,
    schedule_mode = a.schedule_mode,
    slots = a.slots,
    host = a.host_character,
    signups = a.signups,
    sync = "synced",
    my_signup = a.my_signup,
    my_host = a.my_host == true,
    pending = false,
    guild_name = a.guild_name or (rowScope and select(1, parseGuildScope(rowScope))) or viewName,
  }
end

local function statusPassesFilter(st, mine, filter)
  if filter == "open" then
    return st == "open" or st == "draft" or st == "locked"
  elseif filter == "mine" then
    return mine == true
  end
  return true
end

--- 合并 cache + 本人 pending create，供列表展示
function WGA.ActivityListRows(filter)
  defaults()
  -- 打开列表前尽量从 Bridge JSON 再读一次，避免隔夜 cache 表空、只剩 json
  if WGA.ActivityLoadFromJsonStrings then
    pcall(WGA.ActivityLoadFromJsonStrings)
  end
  filter = filter or "open"
  local rows = {}
  local viewName = viewGuildName()
  local metaScope = WGADB.activity_meta and WGADB.activity_meta.guild_scope
  local cache = WGADB.activity_cache
  if type(cache) ~= "table" then cache = {} end
  -- 兼容误解码成 map
  if #cache == 0 then
    local arr = {}
    for _, a in pairs(cache) do
      if type(a) == "table" and a.id then arr[#arr + 1] = a end
    end
    cache = arr
  end

  local matchedGuild = 0
  for _, a in ipairs(cache) do
    if type(a) == "table" and a.id then
      local rowScope = a.guild_scope or metaScope
      local okGuild = rowMatchesViewGuild(a.guild_name, rowScope, viewName)
      local st = a.status or "open"
      local mine = a.my_host == true
      if okGuild then
        matchedGuild = matchedGuild + 1
        if statusPassesFilter(st, mine, filter) then
          rows[#rows + 1] = buildActivityRowFromCache(a, metaScope, viewName)
        end
      end
    end
  end

  -- 当前查看公会筛空，但缓存里另有活动：回退展示全部，避免「有缓存却空白」
  local fellBack = false
  if #rows == 0 and matchedGuild == 0 and #cache > 0 then
    fellBack = true
    for _, a in ipairs(cache) do
      if type(a) == "table" and a.id then
        local st = a.status or "open"
        local mine = a.my_host == true
        if statusPassesFilter(st, mine, filter) then
          rows[#rows + 1] = buildActivityRowFromCache(a, metaScope, viewName)
        end
      end
    end
  end
  if fellBack then
    WGA._activityListFellBack = true
  else
    WGA._activityListFellBack = false
  end

  for _, e in ipairs(WGADB.activity_outbox) do
    if type(e) == "table" and e.op == "create" and (e.status == "pending" or e.status == "error") then
      local p = e.payload or {}
      local scopeOk
      if type(e.scope_key) == "string" and e.scope_key ~= "" then
        scopeOk = rowMatchesViewGuild(nil, e.scope_key, viewName) or fellBack
      else
        local cur = WGA.CurrentGuildName and WGA.CurrentGuildName() or nil
        scopeOk = (cur and viewName and string.lower(cur) == string.lower(viewName)) or fellBack
      end
      if scopeOk and (filter == "mine" or filter == "all" or filter == "open") then
        rows[#rows + 1] = {
          id = e.client_id,
          title = p.title or "?",
          description = p.description,
          starts_at = p.starts_at,
          status = e.status == "error" and "error" or "pending",
          category = p.category,
          instances = p.instances,
          schedule_mode = p.schedule_mode,
          slots = p.slots,
          host = { name = p.host_name },
          sync = e.status == "error" and "error" or "pending",
          error = e.error,
          pending = true,
          my_host = true,
          client_id = e.client_id,
          guild_name = e.scope_key and select(1, parseGuildScope(e.scope_key)) or viewName,
        }
      end
    end
  end

  return rows
end

function WGA.ActivityMetaLine()
  defaults()
  if WGA.ActivityLoadFromJsonStrings then
    pcall(WGA.ActivityLoadFromJsonStrings)
  end
  local pending = WGA.ActivityPendingCount()
  local fetched = WGADB.activity_meta and WGADB.activity_meta.cache_fetched_at
  local viewName = viewGuildName()
  local curName = WGA.CurrentGuildName and WGA.CurrentGuildName() or nil
  local parts = {}
  if viewName then
    if curName and string.lower(viewName) ~= string.lower(curName) then
      parts[#parts + 1] = "查看 " .. viewName .. "（非本角色）"
    else
      parts[#parts + 1] = "本会 " .. viewName
    end
  elseif not (WGA.GuildScopeReady and WGA.GuildScopeReady()) then
    parts[#parts + 1] = "公会信息尚未载入"
  else
    parts[#parts + 1] = "本会"
  end
  local meta = WGADB.activity_meta
  if type(meta) == "table" and meta.multi_guild then
    parts[#parts + 1] = "多公会缓存"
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
