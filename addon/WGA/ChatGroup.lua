--[[ 聊天分组：按关键字收录公共频道消息，供聊天页分组查看。 ]]

WGA = WGA or {}

local MAX_MSGS = 200
local SAME_DELIVERY = 0.2
local GROUPS = {
  { id = "enchant", name = "附魔", defaults = { "附魔" } },
  { id = "quest", name = "任务", defaults = { "任务" } },
  { id = "dungeon", name = "地下城", defaults = { "地下城", "副本" } },
  { id = "raid", name = "团本", defaults = { "团本", "团队" } },
  { id = "battleground", name = "战场", defaults = { "战场" } },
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
  guid = {},
  queue = {},
  queued = {},
  pending = nil,
  pendingAt = 0,
  whoBusy = false,
}

local function isSecret(v)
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

local function plain(v)
  if v == nil or isSecret(v) then return nil end
  local ok, s = pcall(tostring, v)
  if not ok or type(s) ~= "string" or s == "" or isSecret(s) then return nil end
  return s
end

local function now()
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and type(t) == "number" then return t end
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
  return g
end

local function groupDef(id)
  for i = 1, #GROUPS do
    if GROUPS[i].id == id then return GROUPS[i] end
  end
  return nil
end

local function fold(text)
  text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
  text = text:gsub("|H.-|h%[(.-)%]|h", "%1")
  text = text:gsub("|r", "")
  text = text:gsub("|T.-|t", "")
  text = text:gsub("[A-Z]", function(ch) return ch:lower() end)
  return text
end

local function channelTitle(...)
  local best
  for i = 1, select("#", ...) do
    local raw = plain(select(i, ...))
    if raw then
      raw = raw:gsub("^%d+%.%s*", ""):gsub("%s+$", "")
      for c = 1, #CHANNELS do
        local name = CHANNELS[c]
        if raw == name or raw:find(name, 1, true) then
          if not best or #name > #best then best = name end
        end
      end
    end
  end
  return best
end

local function emit()
  for i = 1, #listeners do
    pcall(listeners[i])
  end
  if WGA.RefreshChatHub then
    pcall(WGA.RefreshChatHub)
  end
end

local function bareAuthor(name)
  name = plain(name)
  if not name then return nil end
  name = name:match("^([^%-]+)") or name
  name = name:gsub("%s+", " ")
  if name == "" then return nil end
  return name
end

local function rememberZone(name, zone)
  name = bareAuthor(name)
  zone = plain(zone)
  if not name or not zone then return false end
  local old = zoneState.cache[name]
  zoneState.cache[name] = zone
  return old ~= zone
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

local function zoneFromVisible(name, guid)
  name = bareAuthor(name)
  guid = plain(guid)
  if guid and type(UnitTokenFromGUID) == "function" then
    local ok, token = pcall(UnitTokenFromGUID, guid)
    token = ok and plain(token) or nil
    local zone = token and zoneFromUnit(token)
    if zone then return zone end
  end
  local units = { "target", "mouseover", "focus" }
  for i = 1, 4 do units[#units + 1] = "party" .. i end
  for i = 1, 40 do units[#units + 1] = "raid" .. i end
  if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
      for i = 1, #plates do
        local plate = plates[i]
        local token = plate and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
        if type(token) == "string" then units[#units + 1] = token end
      end
    end
  end
  for i = 1, #units do
    local unit = units[i]
    if type(UnitName) == "function" then
      local ok, unitName = pcall(UnitName, unit)
      if ok and bareAuthor(unitName) == name then
        local zone = zoneFromUnit(unit)
        if zone then return zone end
      end
    end
  end
  return nil
end

local function zoneFromGuild(name)
  name = bareAuthor(name)
  if not name or type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" then
    return nil
  end
  local ok, n = pcall(GetNumGuildMembers)
  n = ok and tonumber(n) or 0
  for i = 1, n do
    local okRow, fullName, _, _, _, _, zone = pcall(GetGuildRosterInfo, i)
    if okRow and bareAuthor(fullName) == name then
      return plain(zone)
    end
  end
  return nil
end

local function zoneFromFriends(name)
  name = bareAuthor(name)
  if not name then return nil end
  if C_FriendList and type(C_FriendList.GetNumFriends) == "function" and type(C_FriendList.GetFriendInfoByIndex) == "function" then
    local ok, n = pcall(C_FriendList.GetNumFriends)
    n = ok and tonumber(n) or 0
    for i = 1, n do
      local okInfo, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
      if okInfo and type(info) == "table" and bareAuthor(info.name) == name then
        return plain(info.area or info.zone)
      end
    end
  end
  if type(GetNumFriends) == "function" and type(GetFriendInfo) == "function" then
    local ok, n = pcall(GetNumFriends)
    n = ok and tonumber(n) or 0
    for i = 1, n do
      local okInfo, friendName, _, _, area = pcall(GetFriendInfo, i)
      if okInfo and bareAuthor(friendName) == name then
        return plain(area)
      end
    end
  end
  return nil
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
      return plain(info.fullName or info.name), plain(info.area)
    end
  end
  if type(GetWhoInfo) == "function" then
    local ok, fullName, _, _, _, _, area = pcall(GetWhoInfo, index)
    if ok then return plain(fullName), plain(area) end
  end
  return nil, nil
end

local function sendWho(name)
  name = bareAuthor(name)
  if not name then return false end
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

local function pumpWho()
  if zoneState.pending then
    if (now() - (zoneState.pendingAt or 0)) < 8 then return end
    zoneState.pending = nil
  end
  if zoneState.whoBusy then return end
  local name = table.remove(zoneState.queue, 1)
  if not name then return end
  zoneState.queued[name] = nil
  if zoneState.cache[name] then
    pumpWho()
    return
  end
  if type(SetWhoToUI) == "function" then pcall(SetWhoToUI, 1) end
  if sendWho(name) then
    zoneState.pending = name
    zoneState.pendingAt = now()
    zoneState.whoBusy = true
  elseif C_Timer and C_Timer.After then
    zoneState.queue[#zoneState.queue + 1] = name
    zoneState.queued[name] = true
    C_Timer.After(6, pumpWho)
  end
end

local function requestZone(name, guid)
  name = bareAuthor(name)
  if not name or zoneState.cache[name] or zoneState.queued[name] or zoneState.pending == name then return end
  if guid then zoneState.guid[name] = guid end
  zoneState.queue[#zoneState.queue + 1] = name
  zoneState.queued[name] = true
  pumpWho()
end

function WGA.ChatPlayerZone(name, guid)
  name = bareAuthor(name)
  if not name then return nil end
  if zoneState.cache[name] then return zoneState.cache[name] end
  guid = plain(guid) or zoneState.guid[name]
  local zone = zoneFromVisible(name, guid) or zoneFromGuild(name) or zoneFromFriends(name)
  if zone then
    rememberZone(name, zone)
    return zone
  end
  requestZone(name, guid)
  return nil
end

local function onWhoList()
  local want = zoneState.pending
  zoneState.whoBusy = false
  zoneState.pending = nil
  local changed = false
  local n = whoCount()
  for i = 1, n do
    local fullName, area = whoInfo(i)
    if fullName and area and rememberZone(fullName, area) then
      changed = true
    end
  end
  if want and not zoneState.cache[want] then
    -- 这次没查到，稍后再试，避免一直占着队列
  end
  if changed then emit() end
  if C_Timer and C_Timer.After then
    C_Timer.After(6, pumpWho)
  else
    pumpWho()
  end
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
  return true
end

local function push(id, author, channel, text, guid, lineID)
  local g = bucket()
  local list = g.msgs[id]
  local entry = {
    t = now(),
    dir = "in",
    author = author,
    channel = channel,
    text = text,
    guid = guid,
    lineID = lineID,
  }
  list[#list + 1] = entry
  while #list > MAX_MSGS do table.remove(list, 1) end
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

  local folded = fold(text)
  if folded == "" then return end
  local guid = chatGuid(...)
  local lineID = plain(select(9, ...))
  if lineID and not tonumber(lineID) then lineID = nil end
  if guid then zoneState.guid[bareAuthor(author) or author] = guid end
  local g = bucket()
  local hit = false
  for i = 1, #GROUPS do
    local id = GROUPS[i].id
    local words = g.rules[id]
    for j = 1, #words do
      local word = words[j]
      if type(word) == "string" and word ~= "" then
        local needle = fold(word)
        if needle ~= "" and folded:find(needle, 1, true) then
          push(id, author, channel, text, guid, lineID)
          hit = true
          break
        end
      end
    end
  end
  if hit then emit() end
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
    local preview = ""
    if #msgs > 0 then
      preview = WGA.ChatReadableText and WGA.ChatReadableText(msgs[#msgs].text) or tostring(msgs[#msgs].text or "")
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
      dir = "in",
      author = order[i],
      channel = m.channel,
      text = m.text,
      guid = m.guid,
      lineID = m.lineID,
      zone = WGA.ChatPlayerZone and WGA.ChatPlayerZone(order[i], m.guid) or nil,
    }
  end
  table.sort(out, function(a, b)
    return (tonumber(a.t) or 0) > (tonumber(b.t) or 0)
  end)
  limit = tonumber(limit)
  if limit and limit > 0 and #out > limit then
    local cut = {}
    for i = 1, limit do cut[i] = out[i] end
    return cut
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
  return true
end

function WGA.ChatGroupRemoveKeyword(id, word)
  if not groupDef(id) or type(word) ~= "string" then return end
  local list = bucket().rules[id]
  for i = #list, 1, -1 do
    if list[i] == word then table.remove(list, i) end
  end
end

function WGA.ChatGroupClearKeywords(id)
  if not groupDef(id) then return end
  bucket().rules[id] = {}
end

function WGA.ChatGroupResetKeywords(id)
  local def = groupDef(id)
  if not def then return end
  local copy = {}
  for i = 1, #def.defaults do copy[i] = def.defaults[i] end
  bucket().rules[id] = copy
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
  eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_CHANNEL" then
      pcall(onChannel, nil, event, ...)
    elseif event == "WHO_LIST_UPDATE" then
      pcall(onWhoList)
    end
  end)
end
