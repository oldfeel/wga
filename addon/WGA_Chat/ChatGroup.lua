--[[ 聊天分组：按关键字收录公共频道消息，供聊天页分组查看。 ]]

WGA = WGA or {}

local MAX_MSGS = 200
local SAME_DELIVERY = 0.2
local GROUPS = {
  { id = "enchant", name = "附魔", defaults = { "附魔", "秘药", "FM", "十字军", "烈焰", "专业+10" } },
  { id = "quest", name = "任务", defaults = { "任务", "周常" } },
  { id = "dungeon", name = "地下城", defaults = {
    "地下城", "副本",
    "领主大厅", "怒焰裂谷", "怒焰", "哀嚎洞穴", "哀嚎", "洛丹伦废墟",
    "死亡矿井", "死矿", "暴风城监狱", "监狱", "影牙城堡", "影牙", "黑暗深渊",
    "挖掘场", "达拉然城",
    "血色修道院", "血色区", "血色·墓地", "血色·图书馆", "血色·军械库", "血色·大教堂",
    "血色墓地", "血色图书馆", "血色军械库", "血色大教堂",
    "诺莫瑞根", "诺莫", "矮子本",
    "剃刀沼泽", "剃刀高地", "剃刀", "沉没之城", "克罗多克要塞", "克罗多克",
    "奥达曼", "祖尔法拉克", "祖尔", "玛拉顿", "奥卡兹监狱", "奥卡兹",
    "沉没的神庙", "神庙",
    "黑石深渊", "黑石", "黑喉要塞", "黑喉", "黑石塔下层", "黑石塔上层", "黑石塔", "黑上", "黑下",
    "厄运之槌", "厄运", "斯坦索姆", "STSM", "DK区",
    "塑造者之台", "塑造者平台", "塑造者", "通灵学院", "通灵",
    "周常",
  } },
  { id = "raid", name = "团本", defaults = {
    "团本", "团队",
    "深穴", "海加尔峰", "海山",
    "奥妮克希亚的巢穴", "奥妮克希亚",
  } },
  { id = "battleground", name = "战场", defaults = {
    "战场",
    "战歌峡谷", "战歌",
    "阿拉希盆地",
    "暗矛群岛", "暗矛",
    "奥特兰克山谷", "奥山",
  } },
  { id = "other", name = "其他", defaults = {}, catchAll = true },
}
local CHANNELS = {
  "大脚世界频道",
  "综合",
  "交易",
  "本地交易",
  "寻求组队",
  "本地防务",
}

local eventFrame
local recentKey
local recentAt = 0
local listeners = {}
local zoneState = {
  cache = {},
  info = {},
  miss = {},
  queried = {},
  guid = {},
  queue = {},
  queued = {},
  pending = nil,
  pendingAt = 0,
  whoBusy = false,
  nextWhoAt = 0,
  pumpScheduled = false,
  paintRev = 0,
}
local lookState = {
  at = 0,
  visible = {},
  guild = {},
  friends = {},
}
local emitPending = false
local skipPrunedAt = 0
local pausedGroups = {}
local bucketCache
local bucketKey
local fold
local forgetFoldedWords
local foldedWords = {}
local previewCache = {}

local secretCheck = issecretvalue
local accessCheck = canaccessvalue

local function isSecret(v)
  if v == nil then return false end
  if secretCheck and secretCheck(v) then return true end
  if accessCheck and not accessCheck(v) then return true end
  return false
end

local function plain(v)
  if v == nil or isSecret(v) then return nil end
  if type(v) == "string" then
    if v == "" then return nil end
    return v
  end
  local s = tostring(v)
  if type(s) ~= "string" or s == "" or isSecret(s) then return nil end
  return s
end

local function now()
  if GetTime then
    local t = GetTime()
    if type(t) == "number" then return t end
  end
  return 0
end

local function charKey()
  if WGA.ChatCurrentCharKey then
    local ok, key = pcall(WGA.ChatCurrentCharKey)
    if ok and type(key) == "string" and key ~= "" then return key end
  end
  return "unknown"
end

local function bucket()
  WGA.ChatEnsureDefaults()
  local key = charKey()
  if bucketCache and bucketKey == key and WGADB.chat[key] and WGADB.chat[key].groups == bucketCache then
    return bucketCache
  end
  local b = WGADB.chat[key]
  if type(b) ~= "table" then
    b = { convs = {}, order = {}, listening = {}, left_order = {} }
    WGADB.chat[key] = b
  end
  if type(b.groups) ~= "table" then b.groups = {} end
  local g = b.groups
  if type(g.rules) ~= "table" then g.rules = {} end
  if type(g.msgs) ~= "table" then g.msgs = {} end
  if type(g.unread) ~= "table" then g.unread = {} end
  if type(g.rev) ~= "table" then g.rev = {} end
  if type(g.skipped) ~= "table" then g.skipped = {} end
  if type(g.followed) ~= "table" then g.followed = {} end
  if type(g.paused) ~= "table" then g.paused = {} end
  for id in pairs(pausedGroups) do pausedGroups[id] = nil end
  for id, on in pairs(g.paused) do
    if on then
      for i = 1, #GROUPS do
        if GROUPS[i].id == id then
          pausedGroups[id] = true
          break
        end
      end
    end
  end
  for i = 1, #GROUPS do
    local id = GROUPS[i].id
    if type(g.rules[id]) ~= "table" then
      local copy = {}
      for j = 1, #GROUPS[i].defaults do copy[j] = GROUPS[i].defaults[j] end
      g.rules[id] = copy
    end
    if type(g.msgs[id]) ~= "table" then g.msgs[id] = {} end
    if g.unread[id] == nil then g.unread[id] = 0 end
    if g.rev[id] == nil then g.rev[id] = 0 end
  end
  -- 已有角色的附魔分组补上喊话里不写「附魔」的关键字，只补一次
  if g.enchant_kw_rev ~= 1 then
    local list = g.rules.enchant
    local extras = GROUPS[1].defaults
    for j = 2, #extras do
      local word = extras[j]
      local folded = fold(word)
      local found = false
      for k = 1, #list do
        if type(list[k]) == "string" and fold(list[k]) == folded then
          found = true
          break
        end
      end
      if not found then list[#list + 1] = word end
    end
    g.enchant_kw_rev = 1
    forgetFoldedWords()
  end
  -- 已有角色的地下城分组补上副本全名和聊天里的简称，只补一次
  if g.dungeon_kw_rev ~= 1 then
    local list = g.rules.dungeon
    local extras = GROUPS[3].defaults
    for j = 3, #extras do
      local word = extras[j]
      local folded = fold(word)
      local found = false
      for k = 1, #list do
        if type(list[k]) == "string" and fold(list[k]) == folded then
          found = true
          break
        end
      end
      if not found then list[#list + 1] = word end
    end
    -- 已存消息按新关键字补进地下城；原先只因没对上关键字才进「其他」的，从其他里拿掉
    local words = g.rules.dungeon
    local function dungeonHit(text)
      if type(text) ~= "string" or text == "" then return false end
      local folded = fold(text)
      for j = 1, #words do
        local word = words[j]
        if type(word) == "string" and word ~= "" then
          local needle = fold(word)
          if needle ~= "" and folded:find(needle, 1, true) then return true end
        end
      end
      return false
    end
    local dest = g.msgs.dungeon
    local seen = {}
    for i = 1, #dest do
      local m = dest[i]
      if type(m) == "table" then
        seen[(m.author or "") .. "\1" .. (m.text or "") .. "\1" .. tostring(m.t or "")] = true
      end
    end
    for gi = 1, #GROUPS do
      local id = GROUPS[gi].id
      if id ~= "dungeon" then
        local src = g.msgs[id]
        for i = 1, #src do
          local m = src[i]
          if type(m) == "table" and dungeonHit(m.text) then
            local msgKey = (m.author or "") .. "\1" .. (m.text or "") .. "\1" .. tostring(m.t or "")
            if not seen[msgKey] then
              seen[msgKey] = true
              dest[#dest + 1] = {
                t = m.t, at = m.at, dir = m.dir, author = m.author, channel = m.channel,
                text = m.text, guid = m.guid, lineID = m.lineID,
              }
            end
          end
        end
      end
    end
    table.sort(dest, function(a, b) return (tonumber(a.t) or 0) < (tonumber(b.t) or 0) end)
    if #dest > MAX_MSGS then
      local drop = #dest - MAX_MSGS
      for i = 1, MAX_MSGS do dest[i] = dest[i + drop] end
      for i = MAX_MSGS + 1, #dest do dest[i] = nil end
    end
    local other = g.msgs.other
    local kept = {}
    for i = 1, #other do
      local m = other[i]
      if not (type(m) == "table" and dungeonHit(m.text)) then
        kept[#kept + 1] = m
      end
    end
    g.msgs.other = kept
    g.rev.dungeon = (tonumber(g.rev.dungeon) or 0) + 1
    g.rev.other = (tonumber(g.rev.other) or 0) + 1
    g.dungeon_kw_rev = 1
    forgetFoldedWords()
  end
  -- 当前周常是打三个地下城，同时进任务和地下城
  if g.weekly_kw_rev ~= 2 then
    local extras = { "周常" }
    local function ensureWords(list)
      for j = 1, #extras do
        local word = extras[j]
        local folded = fold(word)
        local found = false
        for k = 1, #list do
          if type(list[k]) == "string" and fold(list[k]) == folded then
            found = true
            break
          end
        end
        if not found then list[#list + 1] = word end
      end
    end
    ensureWords(g.rules.quest)
    ensureWords(g.rules.dungeon)
    local function weeklyHit(text)
      if type(text) ~= "string" or text == "" then return false end
      local folded = fold(text)
      return folded:find("周常", 1, true) ~= nil
    end
    local function adopt(destId)
      local dest = g.msgs[destId]
      local seen = {}
      for i = 1, #dest do
        local m = dest[i]
        if type(m) == "table" then
          seen[(m.author or "") .. "\1" .. (m.text or "") .. "\1" .. tostring(m.t or "")] = true
        end
      end
      for gi = 1, #GROUPS do
        local id = GROUPS[gi].id
        if id ~= destId then
          local src = g.msgs[id]
          for i = 1, #src do
            local m = src[i]
            if type(m) == "table" and weeklyHit(m.text) then
              local msgKey = (m.author or "") .. "\1" .. (m.text or "") .. "\1" .. tostring(m.t or "")
              if not seen[msgKey] then
                seen[msgKey] = true
                dest[#dest + 1] = {
                  t = m.t, at = m.at, dir = m.dir, author = m.author, channel = m.channel,
                  text = m.text, guid = m.guid, lineID = m.lineID,
                }
              end
            end
          end
        end
      end
      table.sort(dest, function(a, b) return (tonumber(a.t) or 0) < (tonumber(b.t) or 0) end)
      if #dest > MAX_MSGS then
        local drop = #dest - MAX_MSGS
        for i = 1, MAX_MSGS do dest[i] = dest[i + drop] end
        for i = MAX_MSGS + 1, #dest do dest[i] = nil end
      end
    end
    adopt("quest")
    adopt("dungeon")
    local other = g.msgs.other
    local kept = {}
    for i = 1, #other do
      local m = other[i]
      if not (type(m) == "table" and weeklyHit(m.text)) then
        kept[#kept + 1] = m
      end
    end
    g.msgs.other = kept
    g.rev.quest = (tonumber(g.rev.quest) or 0) + 1
    g.rev.dungeon = (tonumber(g.rev.dungeon) or 0) + 1
    g.rev.other = (tonumber(g.rev.other) or 0) + 1
    local function dropTypo(list)
      for i = #list, 1, -1 do
        if list[i] == "周长" then table.remove(list, i) end
      end
    end
    dropTypo(g.rules.quest)
    dropTypo(g.rules.dungeon)
    g.weekly_kw_rev = 2
    forgetFoldedWords()
  end
  -- 已有角色的团本、战场分组补上副本和战场名，只补一次
  if g.raid_bg_kw_rev ~= 1 then
    local function ensureWords(list, extras, from)
      for j = from, #extras do
        local word = extras[j]
        local folded = fold(word)
        local found = false
        for k = 1, #list do
          if type(list[k]) == "string" and fold(list[k]) == folded then
            found = true
            break
          end
        end
        if not found then list[#list + 1] = word end
      end
    end
    ensureWords(g.rules.raid, GROUPS[4].defaults, 3)
    ensureWords(g.rules.battleground, GROUPS[5].defaults, 2)
    local function groupHit(text, words)
      if type(text) ~= "string" or text == "" then return false end
      local folded = fold(text)
      for j = 1, #words do
        local word = words[j]
        if type(word) == "string" and word ~= "" then
          local needle = fold(word)
          if needle ~= "" and folded:find(needle, 1, true) then return true end
        end
      end
      return false
    end
    local function adopt(destId)
      local dest = g.msgs[destId]
      local words = g.rules[destId]
      local seen = {}
      for i = 1, #dest do
        local m = dest[i]
        if type(m) == "table" then
          seen[(m.author or "") .. "\1" .. (m.text or "") .. "\1" .. tostring(m.t or "")] = true
        end
      end
      for gi = 1, #GROUPS do
        local id = GROUPS[gi].id
        if id ~= destId then
          local src = g.msgs[id]
          for i = 1, #src do
            local m = src[i]
            if type(m) == "table" and groupHit(m.text, words) then
              local msgKey = (m.author or "") .. "\1" .. (m.text or "") .. "\1" .. tostring(m.t or "")
              if not seen[msgKey] then
                seen[msgKey] = true
                dest[#dest + 1] = {
                  t = m.t, at = m.at, dir = m.dir, author = m.author, channel = m.channel,
                  text = m.text, guid = m.guid, lineID = m.lineID,
                }
              end
            end
          end
        end
      end
      table.sort(dest, function(a, b) return (tonumber(a.t) or 0) < (tonumber(b.t) or 0) end)
      if #dest > MAX_MSGS then
        local drop = #dest - MAX_MSGS
        for i = 1, MAX_MSGS do dest[i] = dest[i + drop] end
        for i = MAX_MSGS + 1, #dest do dest[i] = nil end
      end
    end
    adopt("raid")
    adopt("battleground")
    local other = g.msgs.other
    local kept = {}
    for i = 1, #other do
      local m = other[i]
      local text = type(m) == "table" and m.text or nil
      if not (groupHit(text, g.rules.raid) or groupHit(text, g.rules.battleground)) then
        kept[#kept + 1] = m
      end
    end
    g.msgs.other = kept
    g.rev.raid = (tonumber(g.rev.raid) or 0) + 1
    g.rev.battleground = (tonumber(g.rev.battleground) or 0) + 1
    g.rev.other = (tonumber(g.rev.other) or 0) + 1
    g.raid_bg_kw_rev = 1
    forgetFoldedWords()
  end
  bucketCache = g
  bucketKey = key
  return g
end

local function groupDef(id)
  for i = 1, #GROUPS do
    if GROUPS[i].id == id then return GROUPS[i] end
  end
  return nil
end

fold = function(text)
  if text:find("|", 1, true) then
    text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    text = text:gsub("|H.-|h%[(.-)%]|h", "%1")
    text = text:gsub("|r", "")
    text = text:gsub("|T.-|t", "")
  end
  if text:find("%u") then
    text = text:lower()
  end
  return text
end

local function foldedWord(word)
  local hit = foldedWords[word]
  if hit ~= nil then return hit end
  hit = fold(word)
  foldedWords[word] = hit
  return hit
end

forgetFoldedWords = function()
  foldedWords = {}
end

local function matchChannel(raw)
  raw = plain(raw)
  if not raw then return nil end
  raw = raw:gsub("^%d+%.%s*", ""):gsub("%s+$", "")
  local best
  for c = 1, #CHANNELS do
    local name = CHANNELS[c]
    if raw == name or raw:find(name, 1, true) then
      if not best or #name > #best then best = name end
    end
  end
  return best
end

local function channelTitle(...)
  local best = matchChannel(select(7, ...)) or matchChannel(select(2, ...))
  if best then return best end
  for i = 1, select("#", ...) do
    local hit = matchChannel(select(i, ...))
    if hit and (not best or #hit > #best) then best = hit end
  end
  return best
end

local function emitNow()
  emitPending = false
  zoneState.paintRev = (zoneState.paintRev or 0) + 1
  for i = 1, #listeners do
    pcall(listeners[i])
  end
  -- 聊天页没打开时，分组消息只记账，不重绘界面
  if WGA.ChatHubShown and not WGA.ChatHubShown() then
    return
  end
  if WGA.RefreshChatHub then
    pcall(WGA.RefreshChatHub)
  end
end

local function emit()
  if emitPending then return end
  emitPending = true
  if C_Timer and C_Timer.After then
    C_Timer.After(0.4, emitNow)
  else
    emitNow()
  end
end

function WGA.ChatGroupPaintRev()
  return tonumber(zoneState.paintRev) or 0
end

local function bumpAction()
  zoneState.actionRev = (zoneState.actionRev or 0) + 1
end

function WGA.ChatGroupActionRev()
  return tonumber(zoneState.actionRev) or 0
end

local function bareAuthor(name)
  name = plain(name)
  if not name then return nil end
  -- 无限服名字是「名 姓」。聊天里用空格，少数接口用连字符，两段都要留下。
  local first, second = name:match("^([^%-]+)%-(.+)$")
  if first and second and second ~= "" then
    name = first .. " " .. second
  end
  name = name:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return nil end
  return name
end

local function joinPlayerName(first, second)
  first = plain(first)
  second = plain(second)
  if first and second and second ~= "" and not first:find(second, 1, true) then
    return bareAuthor(first .. " " .. second)
  end
  return bareAuthor(first)
end

local function unitFullName(unit)
  if type(unit) ~= "string" or unit == "" or type(UnitName) ~= "function" then return nil end
  local ok, first, second = pcall(UnitName, unit)
  if not ok then return nil end
  return joinPlayerName(first, second)
end

local function plainNumber(v)
  if v == nil or isSecret(v) then return nil end
  if type(v) ~= "number" and type(v) ~= "string" then return nil end
  local ok, n = pcall(tonumber, v)
  if not ok or type(n) ~= "number" or n ~= n or n <= 0 then return nil end
  return math.floor(n)
end

local function rememberWho(name, zone, className, classFile, level)
  name = bareAuthor(name)
  if not name then return false end
  local row = zoneState.info[name]
  if type(row) ~= "table" then
    row = {}
    zoneState.info[name] = row
  end
  local changed = false
  zone = plain(zone)
  className = plain(className)
  classFile = plain(classFile)
  level = plainNumber(level)
  if zone and row.zone ~= zone then
    row.zone = zone
    changed = true
  end
  if className and row.class ~= className then
    row.class = className
    changed = true
  end
  if classFile and row.classFile ~= classFile then
    row.classFile = classFile
    changed = true
  end
  if level and row.level ~= level then
    row.level = level
    changed = true
  end
  if zone then
    local old = zoneState.cache[name]
    zoneState.cache[name] = zone
    if old ~= zone then changed = true end
    zoneState.miss[name] = nil
  end
  return changed
end

local function rememberZone(name, zone)
  return rememberWho(name, zone)
end

local function zoneFromUnit(unit)
  if type(unit) ~= "string" or unit == "" then return nil end
  if type(UnitExists) == "function" then
    local ok, exists = pcall(UnitExists, unit)
    if not ok or not exists then return nil end
  end
  if C_Map and type(C_Map.GetBestMapForUnit) == "function" and type(C_Map.GetMapInfo) == "function" then
    local ok, mapId = pcall(C_Map.GetBestMapForUnit, unit)
    if ok and type(mapId) == "number" and mapId > 0 then
      local okInfo, info = pcall(C_Map.GetMapInfo, mapId)
      if okInfo and type(info) == "table" then
        local zone = plain(info.name)
        if zone then return zone end
      end
    end
  end
  return nil
end

local function rememberUnit(name, unit)
  local zone = zoneFromUnit(unit)
  local className, classFile, level
  if type(UnitClass) == "function" then
    local ok, loc, file = pcall(UnitClass, unit)
    if ok then
      className = loc
      classFile = file
    end
  end
  if type(UnitLevel) == "function" then
    local ok, lv = pcall(UnitLevel, unit)
    if ok then level = lv end
  end
  rememberWho(name, zone, className, classFile, level)
  return plain(zone)
end

local function noteVisible(unit)
  if type(unit) ~= "string" or unit == "" or type(UnitName) ~= "function" then return end
  local name = unitFullName(unit)
  if not name or lookState.visible[name] then return end
  local zone = zoneFromUnit(unit)
  local className, classFile, level
  if type(UnitClass) == "function" then
    local okClass, loc, file = pcall(UnitClass, unit)
    if okClass then
      className = plain(loc)
      classFile = plain(file)
    end
  end
  if type(UnitLevel) == "function" then
    local okLevel, lv = pcall(UnitLevel, unit)
    if okLevel then level = plainNumber(lv) end
  end
  lookState.visible[name] = {
    zone = zone,
    class = className,
    classFile = classFile,
    level = level,
  }
end

local function refreshLookups()
  local t = now()
  if lookState.at > 0 and (t - lookState.at) < 2 then return end
  lookState.at = t
  lookState.visible = {}
  lookState.guild = {}
  lookState.friends = {}

  noteVisible("target")
  noteVisible("mouseover")
  noteVisible("focus")
  for i = 1, 4 do noteVisible("party" .. i) end
  for i = 1, 40 do noteVisible("raid" .. i) end
  if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
      for i = 1, #plates do
        local plate = plates[i]
        local token = plate and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
        if type(token) == "string" then noteVisible(token) end
      end
    end
  end

  if type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
    local ok, n = pcall(GetNumGuildMembers)
    n = ok and tonumber(n) or 0
    for i = 1, n do
      local okRow, fullName, _, _, level, className, zone, _, _, _, _, classFile = pcall(GetGuildRosterInfo, i)
      local name = okRow and bareAuthor(fullName) or nil
      if name then
        lookState.guild[name] = {
          zone = plain(zone),
          class = plain(className),
          classFile = plain(classFile),
          level = plainNumber(level),
        }
      end
    end
  end

  if C_FriendList and type(C_FriendList.GetNumFriends) == "function" and type(C_FriendList.GetFriendInfoByIndex) == "function" then
    local ok, n = pcall(C_FriendList.GetNumFriends)
    n = ok and tonumber(n) or 0
    for i = 1, n do
      local okInfo, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
      local name = okInfo and type(info) == "table" and bareAuthor(info.name) or nil
      if name then
        lookState.friends[name] = {
          zone = plain(info.area or info.zone),
          class = plain(info.className or info.class),
          classFile = plain(info.classFilename or info.classFile),
          level = plainNumber(info.level),
        }
      end
    end
  elseif type(GetNumFriends) == "function" and type(GetFriendInfo) == "function" then
    local ok, n = pcall(GetNumFriends)
    n = ok and tonumber(n) or 0
    for i = 1, n do
      local okInfo, friendName, level, className, area = pcall(GetFriendInfo, i)
      local name = okInfo and bareAuthor(friendName) or nil
      if name then
        lookState.friends[name] = {
          zone = plain(area),
          class = plain(className),
          level = plainNumber(level),
        }
      end
    end
  end
end

local function applyLookup(name, row)
  if type(row) ~= "table" then return nil end
  rememberWho(name, row.zone, row.class, row.classFile, row.level)
  return row.zone
end

local function zoneFromVisible(name, guid)
  name = bareAuthor(name)
  guid = plain(guid)
  if guid and type(UnitTokenFromGUID) == "function" then
    local ok, token = pcall(UnitTokenFromGUID, guid)
    token = ok and plain(token) or nil
    local zone = token and rememberUnit(name, token)
    if zone then return zone end
  end
  refreshLookups()
  return applyLookup(name, lookState.visible[name])
end

local function zoneFromGuild(name)
  name = bareAuthor(name)
  if not name then return nil end
  refreshLookups()
  return applyLookup(name, lookState.guild[name])
end

local function zoneFromFriends(name)
  name = bareAuthor(name)
  if not name then return nil end
  refreshLookups()
  return applyLookup(name, lookState.friends[name])
end

local function whoCount()
  if C_FriendList and type(C_FriendList.GetNumWhoResults) == "function" then
    local ok, n = pcall(C_FriendList.GetNumWhoResults)
    if ok and tonumber(n) then return tonumber(n) end
  end
  if type(GetNumWhoResults) == "function" then
    local ok, n = pcall(GetNumWhoResults)
    if ok and tonumber(n) then return tonumber(n) end
  end
  return 0
end

local function whoInfo(index)
  if C_FriendList and type(C_FriendList.GetWhoInfo) == "function" then
    local ok, info = pcall(C_FriendList.GetWhoInfo, index)
    if ok and type(info) == "table" then
      local fullName = joinPlayerName(info.fullName or info.name, info.surname or info.lastName)
      return fullName, plain(info.area), plain(info.classStr or info.className), plain(info.filename or info.classFile), plainNumber(info.level)
    end
  end
  if type(GetWhoInfo) == "function" then
    local ok, fullName, _, level, _, className, area, classFile = pcall(GetWhoInfo, index)
    if ok then return joinPlayerName(fullName), plain(area), plain(className), plain(classFile), plainNumber(level) end
  end
  return nil, nil, nil, nil, nil
end

local whoHostsHeld = {}
local whoHostHooked = {}

local function setWhoToUi(on)
  if C_FriendList and type(C_FriendList.SetWhoToUi) == "function" then
    pcall(C_FriendList.SetWhoToUi, on and true or false)
    return
  end
  if type(SetWhoToUI) == "function" then
    pcall(SetWhoToUI, on and 1 or 0)
  end
end

local function whoListVisible()
  if LFGWhoListFrame and LFGWhoListFrame.IsVisible and LFGWhoListFrame:IsVisible() then
    return true
  end
  if WhoFrame and WhoFrame.IsVisible and WhoFrame:IsVisible() then
    return true
  end
  return false
end

local function releaseWhoHost(frame)
  if not frame or not whoHostsHeld[frame] then return end
  whoHostsHeld[frame] = nil
  if frame.RegisterEvent then
    pcall(frame.RegisterEvent, frame, "WHO_LIST_UPDATE")
  end
end

local function holdWhoHost(frame)
  if not frame or not frame.UnregisterEvent then return end
  if whoListVisible() then return end
  if not whoHostHooked[frame] then
    whoHostHooked[frame] = true
    if frame.HookScript then
      pcall(frame.HookScript, frame, "OnShow", function(self)
        releaseWhoHost(self)
      end)
    end
    if type(hooksecurefunc) == "function" then
      pcall(hooksecurefunc, frame, "RegisterEvent", function(self, event)
        if event == "WHO_LIST_UPDATE" and (zoneState.whoBusy or (WGA.CharityWhoBusy and WGA.CharityWhoBusy())) and not whoListVisible() then
          pcall(self.UnregisterEvent, self, "WHO_LIST_UPDATE")
          whoHostsHeld[self] = true
        end
      end)
    end
  end
  local listening = true
  if frame.IsEventRegistered then
    local ok, yes = pcall(frame.IsEventRegistered, frame, "WHO_LIST_UPDATE")
    listening = ok and yes and true or false
  end
  if listening then
    pcall(frame.UnregisterEvent, frame, "WHO_LIST_UPDATE")
    whoHostsHeld[frame] = true
  end
end

local function holdWhoHosts()
  holdWhoHost(LFGWhoListFrame)
  holdWhoHost(FriendsFrame)
end

local function releaseWhoHosts()
  local held = {}
  for frame in pairs(whoHostsHeld) do
    held[#held + 1] = frame
  end
  for i = 1, #held do
    releaseWhoHost(held[i])
  end
  if not whoListVisible() then
    setWhoToUi(false)
  end
end

local function sendWho(name)
  name = bareAuthor(name)
  if not name then return false end
  -- 结果少于 4 条时，默认可能只进系统消息，不触发 WHO_LIST_UPDATE
  -- Forever 的查询结果由寻求组队的查询页接收，收到后会打开该窗口
  -- SendWho 只能在点击当下调用，计时器里再发会被客户端拦截
  setWhoToUi(true)
  holdWhoHosts()
  local filter = 'n-"' .. name .. '"'
  if C_FriendList and type(C_FriendList.SendWho) == "function" then
    local ok = pcall(C_FriendList.SendWho, filter)
    return ok and true or false
  end
  if type(SendWho) == "function" then
    local ok = pcall(SendWho, filter)
    return ok and true or false
  end
  return false
end

local WHO_COOLDOWN = 6

local pumpWho

local function scheduleWho(delay)
  if not (C_Timer and C_Timer.After) then
    pumpWho()
    return
  end
  zoneState.pumpGen = (zoneState.pumpGen or 0) + 1
  local gen = zoneState.pumpGen
  C_Timer.After(delay or 0, function()
    if gen ~= zoneState.pumpGen then return end
    pumpWho()
  end)
end

local onWhoList

local function whoResultHas(name)
  name = bareAuthor(name)
  if not name then return false end
  local n = whoCount()
  for i = 1, n do
    local fullName = whoInfo(i)
    if bareAuthor(fullName) == name then return true end
  end
  return false
end

local function finishWhoWait()
  if not zoneState.pending and not zoneState.whoBusy then
    if #zoneState.queue == 0 then releaseWhoHosts() end
    return
  end
  onWhoList()
end

pumpWho = function()
  if zoneState.pending then
    local elapsed = now() - (zoneState.pendingAt or 0)
    if elapsed < 8 then
      if elapsed >= 1 and whoResultHas(zoneState.pending) then
        finishWhoWait()
        return
      end
      scheduleWho(math.max(0.2, 8 - elapsed))
      return
    end
    local missed = zoneState.pending
    zoneState.pending = nil
    zoneState.whoBusy = false
    if missed and not zoneState.cache[missed] then
      local row = zoneState.info[missed]
      if not (row and (row.class or row.level)) then
        zoneState.miss[missed] = true
      end
    end
    bumpAction()
    emitNow()
    releaseWhoHosts()
  end
  local wait = (zoneState.nextWhoAt or 0) - now()
  if wait > 0 then
    scheduleWho(wait)
    return
  end
  if zoneState.coolPaint then
    zoneState.coolPaint = nil
    bumpAction()
    emitNow()
  end
end

function WGA.ChatWhoBusy()
  return (zoneState.whoBusy or zoneState.pending) and true or false
end

function WGA.ChatWhoCooldown()
  local wait = (zoneState.nextWhoAt or 0) - now()
  if wait < 0 then wait = 0 end
  return wait
end

local function beginWho(name)
  name = bareAuthor(name)
  if not name then return false end
  if WGA.CharityWhoBusy and WGA.CharityWhoBusy() then
    scheduleWho(1)
    return false
  end
  if zoneState.pending or zoneState.whoBusy then return false end
  local wait = (zoneState.nextWhoAt or 0) - now()
  if wait > 0 then return false end
  if WGA.CharityWhoCooldown and WGA.CharityWhoCooldown() > 0 then return false end
  if zoneState.cache[name] then return true end
  zoneState.queued[name] = nil
  if sendWho(name) then
    zoneState.pending = name
    zoneState.pendingAt = now()
    zoneState.whoBusy = true
    zoneState.whoTries = 0
    -- 计时从发出查询开始，结果回来后也继续走完这段冷却
    zoneState.nextWhoAt = now() + WHO_COOLDOWN
    zoneState.coolPaint = true
    scheduleWho(1)
    return true
  end
  releaseWhoHosts()
  return false
end

local function fillKnownWho(name, guid)
  guid = plain(guid) or zoneState.guid[name]
  local zone = zoneState.cache[name]
  if zone then return zone end
  zone = zoneFromVisible(name, guid) or zoneFromGuild(name) or zoneFromFriends(name)
  if zone then rememberZone(name, zone) end
  return zone
end

function WGA.ChatPlayerInfo(name, guid)
  name = bareAuthor(name)
  if not name then return nil end
  if zoneState.pending and (now() - (zoneState.pendingAt or 0)) >= 8 then
    pumpWho()
  end
  fillKnownWho(name, guid)
  local row = zoneState.info[name] or {}
  local state = "unknown"
  local wait = (zoneState.nextWhoAt or 0) - now()
  local cooling = wait > 0 or zoneState.pending ~= nil
  if zoneState.pending == name then
    state = "pending"
  elseif cooling then
    state = "cool"
  elseif zoneState.cache[name] then
    state = "ready"
  elseif zoneState.miss[name] then
    state = "miss"
  end
  local lock = cooling
  return {
    zone = zoneState.cache[name] or row.zone,
    class = row.class,
    classFile = row.classFile,
    level = row.level,
    state = state,
    lock = lock,
  }
end

function WGA.ChatPlayerZone(name, guid)
  local info = WGA.ChatPlayerInfo(name, guid)
  return info and info.zone or nil
end

local function followKey(name)
  name = bareAuthor(name)
  if not name then return nil end
  return name:lower()
end

local function followStore()
  local g = bucket()
  if type(g.followed) ~= "table" then g.followed = {} end
  return g.followed
end

function WGA.ChatGroupIsFollowed(name)
  local key = followKey(name)
  if not key then return false end
  return followStore()[key] ~= nil
end

function WGA.ChatGroupToggleFollow(name)
  local key = followKey(name)
  if not key then return false end
  local store = followStore()
  if store[key] then
    store[key] = nil
  else
    store[key] = {
      name = bareAuthor(name) or name,
      at = (type(time) == "function" and time()) or 0,
    }
  end
  zoneState.paintRev = (zoneState.paintRev or 0) + 1
  bumpAction()
  return store[key] ~= nil
end

function WGA.ChatQueryPlayer(name, guid)
  name = bareAuthor(name)
  if not name then return false end
  zoneState.queried[name] = now()
  zoneState.paintRev = (zoneState.paintRev or 0) + 1
  bumpAction()
  if zoneState.cache[name] then
    emitNow()
    return true
  end
  if zoneState.pending == name then
    pumpWho()
    emitNow()
    return true
  end
  local wait = (zoneState.nextWhoAt or 0) - now()
  if zoneState.pending or wait > 0 then
    emitNow()
    return true
  end
  guid = plain(guid)
  if guid then zoneState.guid[name] = guid end
  lookState.at = 0
  if fillKnownWho(name, guid) then
    emitNow()
    return true
  end
  zoneState.miss[name] = nil
  beginWho(name)
  emitNow()
  return true
end

onWhoList = function()
  if WGA.CharityWhoBusy and WGA.CharityWhoBusy() then
    return
  end
  local want = zoneState.pending
  zoneState.whoBusy = false
  zoneState.pending = nil
  local n = whoCount()
  for i = 1, n do
    local fullName, area, className, classFile, level = whoInfo(i)
    if fullName then
      rememberWho(fullName, area, className, classFile, level)
    end
  end
  if want and not zoneState.cache[want] then
    local row = zoneState.info[want]
    if not (row and (row.class or row.level)) then
      zoneState.miss[want] = true
    end
  end
  bumpAction()
  emitNow()
  if not zoneState.whoBusy then
    releaseWhoHosts()
  end
  local wait = (zoneState.nextWhoAt or 0) - now()
  if wait > 0 then scheduleWho(wait) end
end

local function clampSkipHours(v)
  local n = math.floor(tonumber(v) or 4)
  if n < 1 then n = 1 end
  if n > 72 then n = 72 end
  return n
end

local function skipHours()
  WGADB = WGADB or {}
  local n = clampSkipHours(WGADB.chat_skip_hours)
  WGADB.chat_skip_hours = n
  return n
end

local function skipKey(name)
  name = bareAuthor(name)
  if not name then return nil end
  return name:lower()
end

local function skipStore()
  local g = bucket()
  if type(g.skipped) ~= "table" then g.skipped = {} end
  local t = now()
  if skipPrunedAt > 0 and (t - skipPrunedAt) < 1 then
    return g.skipped
  end
  skipPrunedAt = t
  local nowEpoch = (type(time) == "function" and time()) or 0
  for key, v in pairs(g.skipped) do
    local exp = type(v) == "table" and tonumber(v.expire) or tonumber(v)
    if not exp or exp <= nowEpoch then
      g.skipped[key] = nil
    end
  end
  return g.skipped
end

function WGA.ChatGroupSkipHours()
  return skipHours()
end

function WGA.SetChatGroupSkipHours(hours)
  WGADB = WGADB or {}
  WGADB.chat_skip_hours = clampSkipHours(hours)
  return WGADB.chat_skip_hours
end

function WGA.ChatGroupIsSkipped(name)
  local key = skipKey(name)
  if not key then return false end
  return skipStore()[key] ~= nil
end

function WGA.ChatGroupSkipPlayer(name)
  local key = skipKey(name)
  if not key then return false end
  local nowEpoch = (type(time) == "function" and time()) or 0
  skipStore()[key] = {
    name = bareAuthor(name) or name,
    expire = nowEpoch + skipHours() * 3600,
  }
  zoneState.paintRev = (zoneState.paintRev or 0) + 1
  bumpAction()
  return true
end

local function push(id, author, channel, text, guid, lineID)
  local g = bucket()
  local list = g.msgs[id]
  local entry = {
    t = now(),
    at = (type(time) == "function" and time()) or 0,
    dir = "in",
    author = author,
    channel = channel,
    text = text,
    guid = guid,
    lineID = lineID,
  }
  list[#list + 1] = entry
  if #list > MAX_MSGS + 32 then
    local drop = #list - MAX_MSGS
    for i = 1, MAX_MSGS do
      list[i] = list[i + drop]
    end
    for i = MAX_MSGS + 1, #list do
      list[i] = nil
    end
  end
  g.rev[id] = (tonumber(g.rev[id]) or 0) + 1
  local viewing = WGA.ChatGetActiveKey and WGA.ChatGetActiveKey()
  if viewing ~= ("group:" .. id) then
    g.unread[id] = (tonumber(g.unread[id]) or 0) + 1
  end
end

local function chatGuid(...)
  local guid = plain(select(10, ...))
  if guid and guid:find("Player%-", 1) then return guid end
  for i = 1, select("#", ...) do
    local raw = plain(select(i, ...))
    if raw and raw:find("^Player%-") then return raw end
  end
  return nil
end

local function onChannel(_, _, text, author, ...)
  text = plain(text)
  author = plain(author) or "?"
  if not text then return end
  local channel = channelTitle(...)
  if not channel then return end
  local t = now()
  local key = author .. "\1" .. channel .. "\1" .. text
  if recentKey == key and (t - recentAt) <= SAME_DELIVERY then return end
  recentKey = key
  recentAt = t

  -- 聊天框已经藏掉的重复/屏蔽消息，分组也不再入库和刷新
  if WGA.ChatFilterHidesChannel and WGA.ChatFilterHidesChannel(text, author, ...) then
    return
  end

  local folded = fold(text)
  if folded == "" then return end
  local guid = chatGuid(...)
  local lineID = plain(select(9, ...))
  if lineID and not tonumber(lineID) then lineID = nil end
  if guid then zoneState.guid[bareAuthor(author) or author] = guid end
  local g = bucket()
  local hit = false
  local otherId
  for i = 1, #GROUPS do
    local def = GROUPS[i]
    local id = def.id
    if def.catchAll then
      otherId = id
    else
      local words = g.rules[id]
      for j = 1, #words do
        local word = words[j]
        if type(word) == "string" and word ~= "" then
          local needle = foldedWord(word)
          if needle ~= "" and folded:find(needle, 1, true) then
            -- 暂停的分组不再收录，也不改投到「其他」
            if not pausedGroups[id] then
              push(id, author, channel, text, guid, lineID)
            end
            hit = true
            break
          end
        end
      end
    end
  end
  if not hit and otherId then
    if not pausedGroups[otherId] then
      push(otherId, author, channel, text, guid, lineID)
    end
    hit = true
  end
  if hit then emit() end
end

--- 暂停某个分组后，只有该组不再收录新消息。
function WGA.ChatGroupSetPaused(id, on)
  if type(id) ~= "string" or not groupDef(id) then return end
  local g = bucket()
  if type(g.paused) ~= "table" then g.paused = {} end
  if on then
    pausedGroups[id] = true
    g.paused[id] = true
  else
    pausedGroups[id] = nil
    g.paused[id] = nil
  end
end

function WGA.ChatGroupIsPaused(id)
  bucket()
  return type(id) == "string" and pausedGroups[id] and true or false
end

--- 暂停分组后，对上该组关键字的消息从聊天框藏掉。自己的发言仍显示。
--- catchAll 只用于公共频道：没进前面分组的频道消息会进「其他」。
--- 说和喊不进分组，所以不按「其他」整组隐藏。
--- 分组收录另走 ChatFilterHidesChannel，这里不拦截，避免别的未暂停分组漏收。
local function pausedGroupHit(text, author, catchAll)
  text = plain(text)
  if not text then return false end
  local who = bareAuthor(author)
  if who and UnitName then
    local ok, me, realm = pcall(UnitName, "player")
    if ok then
      local selfName = bareAuthor(me)
      if selfName and who == selfName then return false end
      if plain(realm) and realm ~= "" and who == (selfName .. " " .. realm) then return false end
    end
  end
  local g = bucket()
  local anyPaused = false
  for id, on in pairs(pausedGroups) do
    if on then
      anyPaused = true
      break
    end
  end
  if not anyPaused then return false end
  local folded = fold(text)
  if folded == "" then return false end
  local hit = false
  local otherId
  for i = 1, #GROUPS do
    local def = GROUPS[i]
    local id = def.id
    if def.catchAll then
      otherId = id
    else
      local words = g.rules[id]
      local matched = false
      if type(words) == "table" then
        for j = 1, #words do
          local word = words[j]
          if type(word) == "string" and word ~= "" then
            local needle = foldedWord(word)
            if needle ~= "" and folded:find(needle, 1, true) then
              matched = true
              break
            end
          end
        end
      end
      if matched then
        hit = true
        if pausedGroups[id] then return true end
      end
    end
  end
  if catchAll and not hit and otherId and pausedGroups[otherId] then return true end
  return false
end

function WGA.ChatGroupHidesChannel(text, author, ...)
  text = plain(text)
  if not text then return false end
  local channel = channelTitle(...)
  if not channel then return false end
  return pausedGroupHit(text, author, true)
end

--- 暂停分组后，说和喊里对上该组关键字的内容也藏掉。
function WGA.ChatGroupHidesSpeech(text, author)
  return pausedGroupHit(text, author, false)
end

function WGA.ChatGroupDefs()
  return GROUPS
end

function WGA.ChatGroupKey(id)
  if not groupDef(id) then return nil end
  return "group:" .. id
end

function WGA.ChatGroupIdFromKey(key)
  if type(key) ~= "string" then return nil end
  local id = key:match("^group:(.+)$")
  if id and groupDef(id) then return id end
  return nil
end

function WGA.ChatGroupList()
  local g = bucket()
  local out = {}
  for i = 1, #GROUPS do
    local def = GROUPS[i]
    local msgs = g.msgs[def.id]
    local rev = tonumber(g.rev[def.id]) or 0
    local preview = ""
    local cached = previewCache[def.id]
    if cached and cached.rev == rev and cached.n == #msgs then
      preview = cached.preview
    elseif #msgs > 0 then
      preview = WGA.ChatReadableText and WGA.ChatReadableText(msgs[#msgs].text) or tostring(msgs[#msgs].text or "")
      previewCache[def.id] = { rev = rev, n = #msgs, preview = preview }
    else
      previewCache[def.id] = { rev = rev, n = 0, preview = "" }
    end
    out[#out + 1] = {
      key = "group:" .. def.id,
      id = def.id,
      name = def.name,
      kind = "group",
      unread = tonumber(g.unread[def.id]) or 0,
      preview = preview,
      rev = tonumber(g.rev[def.id]) or 0,
    }
  end
  return out
end

function WGA.ChatReadableText(text)
  text = plain(text)
  if not text then return "" end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
  text = text:gsub("|H.-|h%[(.-)%]|h", "%1")
  text = text:gsub("|H.-|h(.-)|h", "%1")
  text = text:gsub("|r", "")
  text = text:gsub("|T.-|t", "")
  text = text:gsub("{[rR][tT]%d}", " · ")
  text = text:gsub("{star}", " · "):gsub("{circle}", " · "):gsub("{diamond}", " · ")
  text = text:gsub("{triangle}", " · "):gsub("{moon}", " · "):gsub("{square}", " · ")
  text = text:gsub("{cross}", " · "):gsub("{skull}", " · ")
  text = text:gsub("\r", " "):gsub("\n", " ")
  text = text:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  local slashes = 0
  for _ in text:gmatch("/") do slashes = slashes + 1 end
  if slashes >= 2 then
    text = text:gsub("%s*/%s*", " · ")
  end
  text = text:gsub("%s*｜%s*", " · ")
  text = text:gsub("%s*·%s*·+%s*", " · ")
  text = text:gsub("^%s*·%s*", ""):gsub("%s*·%s*$", "")
  text = text:gsub("[%s;；,，。.!！]+$", "")
  text = text:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")

  local compact = text:gsub("%s+", " ")
  local n = #compact
  if n >= 24 then
    local half = math.floor(n / 2)
    for cut = half + 2, half - 2, -1 do
      if cut > 12 and cut < n - 8 then
        local left = compact:sub(1, cut):gsub("%s+$", "")
        local right = compact:sub(cut + 1):gsub("^%s+", "")
        if left ~= "" and left == right then
          text = left
          break
        end
      end
    end
  end
  text = text:gsub("[%s;；,，。.!！]+$", "")
  text = text:gsub("%s*·%s*", " · ")
  text = text:gsub("^%s*·%s*", ""):gsub("%s*·%s*$", "")
  text = text:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  return text
end

function WGA.ChatGroupMessages(id, limit)
  if not groupDef(id) then return {} end
  local msgs = bucket().msgs[id]
  limit = tonumber(limit)
  if limit and limit > 0 and #msgs > limit then
    local out = {}
    for i = #msgs - limit + 1, #msgs do out[#out + 1] = msgs[i] end
    return out
  end
  return msgs
end

function WGA.ChatGroupPlayers(id, limit)
  if not groupDef(id) then return {} end
  local msgs = bucket().msgs[id]
  local last, order = {}, {}
  for i = 1, #msgs do
    local m = msgs[i]
    local who = plain(m and m.author) or "?"
    if not WGA.ChatGroupIsSkipped(who) then
      if not last[who] then order[#order + 1] = who end
      last[who] = m
    end
  end
  local out = {}
  for i = 1, #order do
    local m = last[order[i]]
    out[#out + 1] = {
      t = m.t,
      at = m.at,
      dir = "in",
      author = order[i],
      channel = m.channel,
      text = m.text,
      guid = m.guid,
      lineID = m.lineID,
      zone = nil,
    }
    local bare = bareAuthor(order[i]) or order[i]
    out[#out].followed = WGA.ChatGroupIsFollowed(order[i]) and true or false
    out[#out].queriedAt = bare and zoneState.queried[bare] or nil
    out[#out].queried = out[#out].queriedAt ~= nil
  end
  table.sort(out, function(a, b)
    local function pin(row)
      if row.followed then return 2 end
      if row.queried then return 1 end
      return 0
    end
    local pa, pb = pin(a), pin(b)
    if pa ~= pb then return pa > pb end
    if pa == 1 then
      local qa, qb = tonumber(a.queriedAt) or 0, tonumber(b.queriedAt) or 0
      if qa ~= qb then return qa > qb end
    end
    return (tonumber(a.t) or 0) > (tonumber(b.t) or 0)
  end)
  limit = tonumber(limit)
  if limit and limit > 0 and #out > limit then
    local cut = {}
    for i = 1, limit do cut[i] = out[i] end
    out = cut
  end
  -- 只给即将显示的玩家查区域，避免每次刷新扫完整份名单
  for i = 1, #out do
    local info = WGA.ChatPlayerInfo and WGA.ChatPlayerInfo(out[i].author, out[i].guid)
    if info then
      out[i].zone = info.zone
      out[i].class = info.class
      out[i].classFile = info.classFile
      out[i].level = info.level
      out[i].whoState = info.state
      out[i].whoLock = info.lock and true or false
    end
  end
  return out
end

function WGA.ChatGroupPlayerMessages(id, author, limit)
  if not groupDef(id) then return {} end
  author = plain(author)
  if not author then return {} end
  local want = bareAuthor(author) or author
  limit = tonumber(limit) or 5
  if limit < 1 then limit = 5 end
  local msgs = bucket().msgs[id]
  local out = {}
  for i = #msgs, 1, -1 do
    local m = msgs[i]
    local who = plain(m and m.author)
    if who and (who == author or bareAuthor(who) == want) then
      out[#out + 1] = m
      if #out >= limit then break end
    end
  end
  return out
end

function WGA.ChatGroupRev(id)
  if not groupDef(id) then return 0 end
  return tonumber(bucket().rev[id]) or 0
end

function WGA.ChatGroupMarkRead(id)
  if not groupDef(id) then return end
  bucket().unread[id] = 0
end

function WGA.ChatGroupKeywords(id)
  if not groupDef(id) then return {} end
  return bucket().rules[id]
end

function WGA.ChatGroupAddKeyword(id, word)
  if not groupDef(id) then return false end
  word = plain(word)
  if not word then return false end
  word = word:gsub("^%s+", ""):gsub("%s+$", "")
  if word == "" then return false end
  local list = bucket().rules[id]
  local folded = fold(word)
  for i = 1, #list do
    if type(list[i]) == "string" and fold(list[i]) == folded then return false end
  end
  list[#list + 1] = word
  forgetFoldedWords()
  return true
end

function WGA.ChatGroupRemoveKeyword(id, word)
  if not groupDef(id) or type(word) ~= "string" then return end
  local list = bucket().rules[id]
  for i = #list, 1, -1 do
    if list[i] == word then table.remove(list, i) end
  end
  forgetFoldedWords()
end

function WGA.ChatGroupClearKeywords(id)
  if not groupDef(id) then return end
  bucket().rules[id] = {}
  forgetFoldedWords()
end

function WGA.ChatGroupResetKeywords(id)
  local def = groupDef(id)
  if not def then return end
  local copy = {}
  for i = 1, #def.defaults do copy[i] = def.defaults[i] end
  bucket().rules[id] = copy
  forgetFoldedWords()
end

function WGA.ChatGroupRegisterListener(fn)
  if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

function WGA.InitChatGroup()
  bucket()
  if eventFrame then return end
  eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("CHAT_MSG_CHANNEL")
  eventFrame:RegisterEvent("WHO_LIST_UPDATE")
  eventFrame:RegisterEvent("ADDON_LOADED")
  eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_CHANNEL" then
      pcall(onChannel, nil, event, ...)
    elseif event == "WHO_LIST_UPDATE" then
      pcall(onWhoList)
    elseif event == "ADDON_LOADED" then
      local addon = ...
      if zoneState.whoBusy and (addon == "Blizzard_GroupFinder_VanillaStyle" or addon == "Blizzard_FriendsFrame" or addon == "Blizzard_SocialUI") then
        holdWhoHosts()
      end
    end
  end)
end
