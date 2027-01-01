--[[ 服务：密语排队、预计等待、自建频道心跳。数据只留在本机。 ]]

WGA = WGA or {}

local PREFIX = "WGAC1"
local CHANNEL = "WGA服务"
local CHANNEL_LEGACY = "WGA公益"
local HEARTBEAT = 30
local OFFLINE_AFTER = 120

local SERVICES = {
  buff = { label = "Buff", words = { "buff", "增益", "智慧", "耐力", "真言" }, slow = false },
  portal = { label = "开门", words = { "开门", "传送门", "portal" }, slow = false },
  teleport = { label = "传送", words = { "传送", "teleport" }, slow = false },
  lockbox = { label = "开箱子", words = { "开锁", "开箱子", "箱子", "lock" }, slow = true },
  layer = { label = "切位面", words = { "位面", "切位面", "layer" }, slow = true },
}

local queue = {} -- { name, service, at }
local peers = {} -- key -> { name, zone, duty, services, guild, seen }
local durations = {} -- service -> { seconds, ... }
local eventFrame
local ticker
local lastBeat = 0
local WHO_COOLDOWN = 6
local whoState = {
  busy = false,
  gen = 0,
  zone = "",
  rows = {},
  shown = 0,
  total = 0,
  asked = {},
  status = "",
  nextWhoAt = 0,
}
local whoHostsHeld = {}
local whoHostHooked = {}

local CLASS_SERVICES = {
  MAGE = { buff = true, portal = true, teleport = true, layer = true },
  PRIEST = { buff = true, layer = true },
  DRUID = { buff = true, layer = true },
  PALADIN = { buff = true, layer = true },
  ROGUE = { lockbox = true, layer = true },
}

local SERVICE_ORDER = { "buff", "portal", "teleport", "lockbox", "layer" }
local GUILD_SCOPE = false
local ADDON_LIMIT = 255
local NOTE_BYTES = 90
local LAYER_WHISPER = "我想请你邀请我，方便切到你所在的位面。"
local QUEST_WHISPER = "我也在{区域},要不要一起做任务: {任务}"

local function playerClass()
  local _, classFile = UnitClass("player")
  return classFile or ""
end

local function classAllows(id)
  local allowed = CLASS_SERVICES[playerClass()]
  if not allowed then return id == "layer" end
  return allowed[id] == true
end

local function charKey()
  local name = (UnitName and UnitName("player")) or ""
  local realm = ""
  if GetRealmName then realm = GetRealmName() or "" end
  if name == "" then return "unknown" end
  return string.lower(name .. "@" .. realm)
end

local function isSecret(v)
  if v == nil then return false end
  if type(issecretvalue) == "function" then
    local ok, yes = pcall(issecretvalue, v)
    if ok and yes then return true end
  end
  if type(canaccessvalue) == "function" then
    local ok, yes = pcall(canaccessvalue, v)
    if ok and not yes then return true end
  end
  return false
end

local function trim(s)
  if isSecret(s) then return "" end
  local ok, text = pcall(tostring, s or "")
  if not ok or isSecret(text) then return "" end
  return (text:match("^%s*(.-)%s*$")) or ""
end

local function normalize(c)
  if c.enabled == nil then c.enabled = false end
  if type(c.services) ~= "table" then
    c.services = { buff = false, portal = false, teleport = false, lockbox = false, layer = false }
  end
  for _, id in ipairs(SERVICE_ORDER) do
    if c.services[id] == nil then c.services[id] = false end
    if not classAllows(id) then c.services[id] = false end
  end
  if c.scope ~= "guild" and c.scope ~= "all" then c.scope = "all" end
  if c.public_duty == nil then c.public_duty = false end
  if c.show_overlay == nil then c.show_overlay = true end
  if type(c.syntax) ~= "string" or c.syntax == "" or c.syntax == "公益" then c.syntax = "服务" end
  if type(c.note) ~= "string" then c.note = "" end
  if type(c.layer_whisper) ~= "string" or trim(c.layer_whisper) == "" then
    c.layer_whisper = LAYER_WHISPER
  end
  if type(c.quest_whisper) ~= "string" or trim(c.quest_whisper) == "" then
    c.quest_whisper = QUEST_WHISPER
  end
  c.quest_id = tonumber(c.quest_id) or 0
  if type(c.overlay) ~= "table" then c.overlay = {} end
  return c
end

local function db()
  WGADB = WGADB or {}
  if type(WGADB.charity_chars) ~= "table" then WGADB.charity_chars = {} end
  local key = charKey()
  local c = WGADB.charity_chars[key]
  if type(c) ~= "table" then
    -- 旧版服务设置是账号共用的，只迁给升级后第一个登录的角色
    if type(WGADB.charity) == "table" and not WGADB.charity_migrated then
      c = WGADB.charity
      WGADB.charity_migrated = true
    else
      c = {}
    end
    WGADB.charity_chars[key] = c
  end
  return normalize(c)
end

local function keyOf(name)
  local n = trim(name)
  n = n:match("^([^%-]+)") or n
  return string.lower(n)
end

local function playerName()
  return (UnitName and UnitName("player")) or ""
end

local function now()
  return (GetTime and GetTime()) or 0
end

local function zoneName()
  if GetRealZoneText then
    local z = GetRealZoneText()
    if type(z) == "string" and z ~= "" then return z end
  end
  if GetZoneText then return GetZoneText() or "" end
  return ""
end

local function whoMaxLevel()
  if type(GetMaxPlayerLevel) == "function" then
    local ok, n = pcall(GetMaxPlayerLevel)
    n = ok and tonumber(n) or nil
    if n and n > 0 then return n end
  end
  if type(MAX_PLAYER_LEVEL) == "number" and MAX_PLAYER_LEVEL > 0 then
    return MAX_PLAYER_LEVEL
  end
  return 60
end

local function inGuildName(name)
  if type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" then return false end
  local want = keyOf(name)
  local total = tonumber(GetNumGuildMembers()) or 0
  for i = 1, total do
    local full = GetGuildRosterInfo(i)
    if type(full) == "string" and keyOf(full) == want then return true end
  end
  return false
end

local function serviceOn(id)
  local c = db()
  return c.enabled and classAllows(id) and c.services[id] == true
end

function WGA.CharityDB()
  return db()
end

function WGA.CharityChannelName()
  return CHANNEL
end

function WGA.CharityServices()
  return SERVICES
end

function WGA.CharityServiceAllowed(id)
  return classAllows(id)
end

function WGA.CharityClassServiceIds()
  local out = {}
  for _, id in ipairs(SERVICE_ORDER) do
    if classAllows(id) then out[#out + 1] = id end
  end
  return out
end

local function channelBase(name)
  name = trim(name)
  name = name:gsub("%s*%-%s*.+$", "")
  name = name:gsub("%s+%d+$", "")
  return name
end

local function findChannelId(want)
  want = channelBase(want)
  if type(GetChannelList) ~= "function" then return nil, nil end
  local ok, pack = pcall(function() return { GetChannelList() } end)
  if not ok or type(pack) ~= "table" then return nil, nil end
  local i = 1
  while i + 1 <= #pack do
    local a, b = pack[i], pack[i + 1]
    if type(a) == "number" and type(b) == "string" then
      if channelBase(b) == want then return b, a end
      i = i + 3
    else
      i = i + 1
    end
  end
  if type(GetChannelName) == "function" then
    local okId, id = pcall(GetChannelName, want)
    if okId and type(id) == "number" and id > 0 then return want, id end
  end
  return nil, nil
end

function WGA.CharityJoinChannel()
  if not WGA.JoinChatChannel then
    return false, "no_join"
  end
  local ok, reason = WGA.JoinChatChannel(CHANNEL)
  pcall(WGA.JoinChatChannel, CHANNEL_LEGACY)
  return ok, reason
end

local function sendAddonTo(channel, msg)
  local _, id = findChannelId(channel)
  if not id then return false end
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then
    local ok = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "CHANNEL", id)
    return ok
  end
  if SendAddonMessage then
    local ok = pcall(SendAddonMessage, PREFIX, msg, "CHANNEL", id)
    return ok
  end
  return false
end

local function sendAddon(msg)
  local sent = sendAddonTo(CHANNEL, msg)
  local legacy = sendAddonTo(CHANNEL_LEGACY, msg)
  return sent or legacy
end

local function offeredServices()
  local bits = {}
  for id, def in pairs(SERVICES) do
    if serviceOn(id) then bits[#bits + 1] = id end
  end
  table.sort(bits)
  return table.concat(bits, ",")
end

local function clipUtf8(s, maxBytes)
  s = tostring(s or "")
  maxBytes = tonumber(maxBytes) or 0
  if maxBytes <= 0 then return "" end
  if #s <= maxBytes then return s end
  local cut = maxBytes
  while cut > 0 do
    local b = string.byte(s, cut)
    if not b then
      cut = cut - 1
    elseif b < 128 or b >= 192 then
      if b >= 192 then
        local need = 2
        if b >= 240 then need = 4 elseif b >= 224 then need = 3 end
        if cut + need - 1 <= maxBytes and cut + need - 1 <= #s then
          return s:sub(1, cut + need - 1)
        end
        cut = cut - 1
      else
        return s:sub(1, cut)
      end
    else
      cut = cut - 1
    end
  end
  return ""
end

local function cleanNote(s)
  s = trim(s):gsub("[\t\r\n]", " "):gsub("%s+", " ")
  return clipUtf8(s, NOTE_BYTES)
end

local function heartbeatMessage(note)
  local head = table.concat({
    "H",
    playerName(),
    zoneName(),
    "1",
    offeredServices(),
  }, "\t")
  note = cleanNote(note)
  if note == "" then return head end
  local budget = ADDON_LIMIT - #head - 1
  if budget <= 0 then return head end
  note = clipUtf8(note, budget)
  if note == "" then return head end
  return head .. "\t" .. note
end

function WGA.CharityNote()
  return cleanNote(db().note)
end

function WGA.CharitySetNote(text)
  local c = db()
  c.note = cleanNote(text)
  if c.enabled and c.public_duty then
    WGA.CharityHeartbeat()
  end
  return c.note
end

function WGA.CharityHeartbeat()
  local c = db()
  if not c.enabled or not c.public_duty then return end
  if offeredServices() == "" then return end
  sendAddon(heartbeatMessage(c.note))
  lastBeat = now()
end

local function whisper(name, text)
  if type(SendChatMessage) ~= "function" then return end
  pcall(SendChatMessage, text, "WHISPER", nil, name)
end

local function avgSeconds(service)
  local list = durations[service]
  if type(list) == "table" and #list > 0 then
    local sum = 0
    for _, n in ipairs(list) do sum = sum + n end
    return sum / #list
  end
  local def = SERVICES[service]
  return (def and def.slow) and 60 or 15
end

local function formatWait(ahead, service)
  if ahead <= 0 then
    return "前面没有人，预计马上处理。"
  end
  local sec = math.floor(ahead * avgSeconds(service) + 0.5)
  if sec < 60 then
    return string.format("前面还有 %d 人，预计约 %d 秒。", ahead, math.max(1, sec))
  end
  local mins = math.max(1, math.floor((sec + 30) / 60))
  return string.format("前面还有 %d 人，预计约 %d 分钟。", ahead, mins)
end

local function queueIndex(name, service)
  local want = keyOf(name)
  for i, item in ipairs(queue) do
    if keyOf(item.name) == want and (not service or item.service == service) then
      return i, item
    end
  end
  return nil
end

local function parseService(text)
  local low = string.lower(text)
  local best, bestLen = nil, 0
  for id, def in pairs(SERVICES) do
    for _, word in ipairs(def.words) do
      local hit = low:find(string.lower(word), 1, true) or text:find(word, 1, true)
      if hit and #word > bestLen then
        best, bestLen = id, #word
      end
    end
  end
  return best
end

local function allowedRequester(name)
  local c = db()
  -- 前期本会限制先停用。scope 仍保存在设置里，恢复入口后再判断。
  if GUILD_SCOPE and c.scope == "guild" then
    return inGuildName(name)
  end
  return true
end

local function enqueue(name, service)
  if not serviceOn(service) then
    whisper(name, "这项服务现在没有开放。")
    return
  end
  if service == "layer" and WGA.CharityLayerBlocked and WGA.CharityLayerBlocked() then
    whisper(name, "现在不能接切位面：战斗中、死亡、副本内或排队中。")
    return
  end
  if not allowedRequester(name) then
    whisper(name, "这项服务目前只对本会开放。")
    return
  end
  local idx = queueIndex(name)
  if idx then
    whisper(name, formatWait(idx - 1, queue[idx].service))
    return
  end
  local item = { name = name, service = service, at = now() }
  queue[#queue + 1] = item
  if #queue == 1 then item.readyAt = now() end
  local pos = #queue
  whisper(name, formatWait(pos - 1, service))
  if WGA.RefreshCharityOverlay then WGA.RefreshCharityOverlay() end
  if WGA.RefreshCharityPanel then WGA.RefreshCharityPanel() end
end

function WGA.CharityQueue()
  return queue
end

function WGA.CharityHandleCurrent()
  local item = queue[1]
  if not item then return false, "empty" end
  local started = item.readyAt or item.at or now()
  table.remove(queue, 1)
  local spent = math.max(1, now() - started)
  if queue[1] then queue[1].readyAt = now() end
  durations[item.service] = durations[item.service] or {}
  local list = durations[item.service]
  list[#list + 1] = spent
  while #list > 5 do table.remove(list, 1) end
  if item.service == "layer" then
    if C_PartyInfo and C_PartyInfo.InviteUnit then
      pcall(C_PartyInfo.InviteUnit, item.name)
    elseif InviteUnit then
      pcall(InviteUnit, item.name)
    end
  elseif WGA.CharityPerform then
    WGA.CharityPerform(item)
  end
  if queue[1] then
    whisper(queue[1].name, "轮到你了。")
  end
  if WGA.RefreshCharityOverlay then WGA.RefreshCharityOverlay() end
  return true, item
end

local BUFF_SPELLS = {
  MAGE = { "奥术智慧", "Arcane Intellect" },
  PRIEST = { "真言术：韧", "Power Word: Fortitude", "神圣之灵", "Divine Spirit" },
  DRUID = { "野性印记", "Mark of the Wild" },
  PALADIN = { "王者祝福", "Blessing of Kings", "力量祝福", "Blessing of Might" },
}

local PORTAL_SPELLS = {
  "传送门：暴风城", "传送门：铁炉堡", "传送门：达纳苏斯", "传送门：奥格瑞玛",
  "传送门：幽暗城", "传送门：雷霆崖", "Portal: Stormwind", "Portal: Ironforge",
}

local TELEPORT_SPELLS = {
  "传送：暴风城", "传送：铁炉堡", "传送：达纳苏斯", "传送：奥格瑞玛",
  "传送：幽暗城", "传送：雷霆崖", "Teleport: Stormwind", "Teleport: Ironforge",
}

local function knownSpell(names)
  for _, spell in ipairs(names) do
    if IsSpellKnown then
      -- 经典客户端没有统一的 known 接口时，后面直接尝试施放
    end
    if GetSpellInfo then
      local n = GetSpellInfo(spell)
      if n then return spell end
    end
  end
  return names[1]
end

function WGA.CharityPerform(item)
  if type(item) ~= "table" then return end
  if item.name and TargetUnit then
    pcall(TargetUnit, item.name)
  end
  local _, classFile = UnitClass("player")
  if item.service == "buff" then
    local spell = knownSpell(BUFF_SPELLS[classFile or ""] or { "奥术智慧" })
    if CastSpellByName then pcall(CastSpellByName, spell, item.name) end
    print("|cff33ff99WGA|r 已处理 " .. tostring(item.name) .. " 的 Buff。")
  elseif item.service == "portal" then
    local spell = knownSpell(PORTAL_SPELLS)
    if CastSpellByName then pcall(CastSpellByName, spell) end
    print("|cff33ff99WGA|r 已处理 " .. tostring(item.name) .. " 的开门。")
  elseif item.service == "teleport" then
    local spell = knownSpell(TELEPORT_SPELLS)
    if CastSpellByName then pcall(CastSpellByName, spell) end
    print("|cff33ff99WGA|r 已处理 " .. tostring(item.name) .. " 的传送。")
  elseif item.service == "lockbox" then
    print("|cff33ff99WGA|r 请让对方把箱子放进交易窗「不会被交易」的格子，然后开锁。当前开锁后物品会进入你的背包，需要当面退还。")
  end
end

function WGA.CharityLockpickingRank()
  if not GetProfessions or not GetProfessionInfo then return 0 end
  local p1, p2, _, _, _, cooking = GetProfessions()
  for _, idx in ipairs({ p1, p2, cooking }) do
    if idx then
      local name, _, rank = GetProfessionInfo(idx)
      if name == "开锁" or name == "Lockpicking" then
        return tonumber(rank) or 0
      end
    end
  end
  -- 潜行者开锁也可能不在专业栏，退回技能书
  if GetSpellInfo and GetSpellInfo("开锁") then
    return 1
  end
  return 0
end

function WGA.CharityLayerBlocked()
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
  if InCombatLockdown and InCombatLockdown() then return true end
  if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  if IsInInstance then
    local inside, kind = IsInInstance()
    if inside and kind ~= "none" then return true end
  end
  if C_LFGList and C_LFGList.GetActiveEntryInfo then
    local ok, info = pcall(C_LFGList.GetActiveEntryInfo)
    if ok and info then return true end
  end
  return false
end

function WGA.CharityLayerWhisper()
  local text = trim(db().layer_whisper)
  if text == "" then return LAYER_WHISPER end
  return text
end

function WGA.CharitySetLayerWhisper(text)
  local c = db()
  text = trim(text):gsub("[\r\n]", " ")
  if text == "" then text = LAYER_WHISPER end
  text = clipUtf8(text, 255)
  c.layer_whisper = text
  return text
end

function WGA.CharityRequestLayer(name)
  if not name or name == "" then return end
  local msg = "L\t" .. playerName() .. "\t" .. zoneName()
  -- 点名请求走密语旁的插件消息；对方不在同频道时退回密语提示
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "WHISPER", name)
  elseif SendAddonMessage then
    pcall(SendAddonMessage, PREFIX, msg, "WHISPER", name)
  end
  whisper(name, WGA.CharityLayerWhisper())
end

local function playerMapXY(mapID)
  if not (mapID and C_Map and C_Map.GetPlayerMapPosition) then return nil end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
  if not ok or not pos then return nil end
  if pos.GetXY then
    local x, y = pos:GetXY()
    return tonumber(x), tonumber(y)
  end
  return tonumber(pos.x), tonumber(pos.y)
end

local function mapDistanceYards(mapID, x, y)
  local px, py = playerMapXY(mapID)
  x, y = tonumber(x), tonumber(y)
  if not (px and py and x and y) then return nil end
  local dx, dy = x - px, y - py
  if C_Map and C_Map.GetMapWorldSize then
    local ok, width, height = pcall(C_Map.GetMapWorldSize, mapID)
    width, height = tonumber(width), tonumber(height)
    if ok and width and height and width > 0 and height > 0 then
      dx, dy = dx * width, dy * height
      return math.sqrt(dx * dx + dy * dy)
    end
  end
  return math.sqrt(dx * dx + dy * dy)
end

local function questDistance(questID)
  questID = tonumber(questID) or 0
  if questID <= 0 then return nil, nil end
  local getter = (C_QuestLog and C_QuestLog.GetDistanceSqToQuest) or GetDistanceSqToQuest
  if type(getter) == "function" then
    local ok, distSq, onContinent = pcall(getter, questID)
    distSq = tonumber(distSq)
    if ok and distSq and distSq >= 0 then
      if onContinent == false then return math.sqrt(distSq), false end
      return math.sqrt(distSq), true
    end
  end
  if C_QuestLog and C_QuestLog.GetNextWaypoint then
    local ok, mapID, x, y = pcall(C_QuestLog.GetNextWaypoint, questID)
    mapID = tonumber(mapID)
    if ok and mapID and mapID > 0 then
      local playerMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
      local yards = mapDistanceYards(mapID, x, y)
      if yards then
        return yards, (not playerMap) or playerMap == mapID
      end
    end
  end
  if type(QuestPOIGetIconInfo) == "function" then
    local ok, _, qx, qy = pcall(QuestPOIGetIconInfo, questID)
    if ok and tonumber(qx) and tonumber(qy) then
      local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
      local yards = mapID and mapDistanceYards(mapID, qx, qy)
      if yards then return yards, true end
      if GetPlayerMapPosition then
        local px, py = GetPlayerMapPosition("player")
        px, py = tonumber(px), tonumber(py)
        if px and py then
          local dx, dy = qx - px, qy - py
          return math.sqrt(dx * dx + dy * dy), true
        end
      end
    end
  end
  return nil, nil
end

local function sortQuestsByDistance(list)
  local hasNative = (C_QuestLog and C_QuestLog.GetDistanceSqToQuest) or GetDistanceSqToQuest
  if not hasNative and QuestMapUpdateAllQuests then
    pcall(QuestMapUpdateAllQuests)
  end
  for i, q in ipairs(list) do
    q.order = i
    q.distance, q.onContinent = questDistance(q.id)
  end
  table.sort(list, function(a, b)
    local aNear = a.distance ~= nil and a.onContinent ~= false
    local bNear = b.distance ~= nil and b.onContinent ~= false
    if aNear ~= bNear then return aNear end
    if aNear and bNear and a.distance ~= b.distance then
      return a.distance < b.distance
    end
    if (a.onContinent == false) ~= (b.onContinent == false) then
      return a.onContinent ~= false
    end
    return (a.order or 0) < (b.order or 0)
  end)
  return list
end

function WGA.CharityQuestList()
  local list = {}
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
    local num = C_QuestLog.GetNumQuestLogEntries() or 0
    for i = 1, num do
      local info = C_QuestLog.GetInfo and C_QuestLog.GetInfo(i)
      if info and not info.isHeader and info.questID and info.questID > 0 then
        local title = trim(info.title)
        if title ~= "" then
          list[#list + 1] = { id = info.questID, title = title }
        end
      end
    end
    return sortQuestsByDistance(list)
  end
  if not GetNumQuestLogEntries or not GetQuestLogTitle then return list end
  local num = GetNumQuestLogEntries() or 0
  for i = 1, num do
    local title, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
    if not isHeader then
      title = trim(title)
      questID = tonumber(questID) or 0
      if title ~= "" and questID > 0 then
        list[#list + 1] = { id = questID, title = title }
      end
    end
  end
  return sortQuestsByDistance(list)
end

function WGA.CharityQuestRowLabel(q)
  if type(q) ~= "table" then return "" end
  local title = tostring(q.title or "")
  if q.distance then
    local d = math.floor(q.distance + 0.5)
    if d >= 1000 then
      return title .. "  " .. string.format("%.1f千码", d / 1000)
    end
    return title .. "  " .. tostring(d) .. "码"
  end
  if q.onContinent == false then
    return title .. "  其他大陆"
  end
  return title
end

function WGA.CharityQuestWhisper()
  local text = trim(db().quest_whisper)
  if text == "" then return QUEST_WHISPER end
  return text
end

function WGA.CharitySetQuestWhisper(text)
  local c = db()
  text = trim(text):gsub("[\r\n]", " ")
  if text == "" then text = QUEST_WHISPER end
  text = clipUtf8(text, 255)
  c.quest_whisper = text
  return text
end

function WGA.CharityQuestId()
  return tonumber(db().quest_id) or 0
end

function WGA.CharitySetQuestId(id)
  local c = db()
  c.quest_id = tonumber(id) or 0
  return c.quest_id
end

function WGA.CharitySelectedQuest()
  local want = WGA.CharityQuestId()
  if want <= 0 then return nil end
  for _, q in ipairs(WGA.CharityQuestList()) do
    if q.id == want then return q end
  end
  return nil
end

local function questPlaceName()
  local queried = trim(whoState.queryName or "")
  if queried ~= "" then return queried end
  local zone = zoneName()
  if zone == "" and GetZoneText then zone = trim(GetZoneText()) end
  return zone
end

function WGA.CharityQuestMessage()
  local quest = WGA.CharitySelectedQuest()
  local title = quest and quest.title or ""
  local zone = questPlaceName()
  local text = WGA.CharityQuestWhisper()
  local zoneText = zone ~= "" and zone or "这里"
  local questText = title ~= "" and title or "任务"
  text = text:gsub("{区域}", function() return zoneText end)
  text = text:gsub("{任务}", function() return questText end)
  return clipUtf8(text, 255)
end

function WGA.CharityRequestQuest(name)
  if not name or name == "" then return false end
  if not WGA.CharitySelectedQuest() then return false end
  whisper(name, WGA.CharityQuestMessage())
  return true
end

local function peerHasService(peer, service)
  if not service or service == "" or service == "all" or service == "guild" then return true end
  local csv = "," .. tostring(peer.services or "") .. ","
  return csv:find("," .. service .. ",", 1, true) ~= nil
end

function WGA.CharityPeers(filter)
  local out = {}
  local t = now()
  for _, peer in pairs(peers) do
    if t - (peer.seen or 0) <= OFFLINE_AFTER then
      local ok = peer.duty and true or false
      if filter == "guild" then
        ok = ok and inGuildName(peer.name)
      elseif filter and filter ~= "all" then
        ok = ok and peerHasService(peer, filter)
      end
      if ok then out[#out + 1] = peer end
    end
  end
  table.sort(out, function(a, b) return tostring(a.name) < tostring(b.name) end)
  return out
end

local function onAddon(prefix, text, channel, sender)
  if prefix ~= PREFIX then return end
  text = trim(text)
  sender = trim(sender)
  if text == "" or sender == "" then return end
  if keyOf(sender) == keyOf(playerName()) then return end
  local kind, a, b, c, d = text:match("^(%S+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t?(.*)$")
  if kind == "H" then
    local services, note = tostring(d or ""):match("^([^\t]*)\t?(.*)$")
    peers[keyOf(a ~= "" and a or sender)] = {
      name = a ~= "" and a or sender,
      zone = b,
      duty = c == "1",
      services = services or "",
      note = cleanNote(note),
      seen = now(),
    }
    if WGA.RefreshCharityPanel then WGA.RefreshCharityPanel() end
  elseif kind == "L" then
    local myZone = zoneName()
    if b ~= "" and myZone ~= "" and b ~= myZone then
      whisper(sender, "我们不在同一区域，没法帮你切位面。")
    elseif serviceOn("layer") and not WGA.CharityLayerBlocked() then
      enqueue(sender, "layer")
    end
  end
end

local function onWhisper(text, author)
  local c = db()
  if not c.enabled then return end
  text = trim(text)
  author = trim(author)
  if text == "" or author == "" then return end
  local syntax = c.syntax or "服务"
  local hit = text:sub(1, #syntax) == syntax or text:find(syntax, 1, true)
  if not hit and syntax == "服务" then
    hit = text:sub(1, #"公益") == "公益" or text:find("公益", 1, true)
  end
  if not hit then
    -- 也接受直接说服务名，但必须带语法前缀，避免误收普通密语
    return
  end
  local service = parseService(text)
  if not service then
    local examples = {}
    local words = { buff = "buff", portal = "开门", teleport = "传送", lockbox = "开锁", layer = "位面" }
    for _, id in ipairs(SERVICE_ORDER) do
      if classAllows(id) then examples[#examples + 1] = syntax .. " " .. words[id] end
    end
    whisper(author, "请按语法密语，例如：" .. table.concat(examples, " / "))
    return
  end
  enqueue(author, service)
end

local function bareName(name)
  local n = trim(name)
  local first, second = n:match("^([^%-]+)%-(.+)$")
  if first and second and second ~= "" then
    n = first .. " " .. second
  end
  n = n:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  return n
end

local function joinName(first, second)
  first = trim(first)
  second = trim(second)
  if first ~= "" and second ~= "" and not first:find(second, 1, true) then
    return bareName(first .. " " .. second)
  end
  return bareName(first)
end

local function readablePart(v)
  if v == nil or isSecret(v) then return "" end
  return trim(v)
end

local function stripColors(text)
  text = trim(text)
  if text == "" then return "" end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  return trim(text)
end

local function nameFromGuid(unit)
  if type(UnitGUID) ~= "function" or type(UnitNameFromGUID) ~= "function" then return "" end
  local ok, guid = pcall(UnitGUID, unit)
  if not ok or type(guid) ~= "string" or guid == "" or isSecret(guid) then return "" end
  local okName, first, second = pcall(UnitNameFromGUID, guid)
  if not okName then return "" end
  return joinName(readablePart(first), readablePart(second))
end

local function nameFromPlate(unit)
  if not (C_NamePlate and type(C_NamePlate.GetNamePlateForUnit) == "function") then return "" end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or plate == nil then return "" end
  local okText, text = pcall(function()
    local unitFrame = plate.UnitFrame
    local font = unitFrame and (unitFrame.name or unitFrame.Name or unitFrame.unitName)
    if font and font.GetText then return font:GetText() end
    if plate.name and plate.name.GetText then return plate.name:GetText() end
    return nil
  end)
  if not okText or isSecret(text) then return "" end
  return bareName(stripColors(text))
end

local function unitFullName(unit)
  if type(unit) ~= "string" or unit == "" then return "" end
  if type(UnitFullName) == "function" then
    local ok, first, second = pcall(UnitFullName, unit)
    if ok then
      local name = joinName(readablePart(first), readablePart(second))
      if name ~= "" then return name end
    end
  end
  if type(UnitName) == "function" then
    local ok, first, second = pcall(UnitName, unit)
    if ok then
      local name = joinName(readablePart(first), readablePart(second))
      if name ~= "" then return name end
    end
  end
  local fromGuid = nameFromGuid(unit)
  if fromGuid ~= "" then return fromGuid end
  return nameFromPlate(unit)
end

local function samePerson(a, b)
  a, b = bareName(a), bareName(b)
  if a == "" or b == "" then return false end
  local la, lb = string.lower(a), string.lower(b)
  if la == lb then return true end
  local fa = la:match("^(%S+)") or la
  local fb = lb:match("^(%S+)") or lb
  if fa == lb or fb == la then return true end
  return false
end

local function inInstance()
  if type(IsInInstance) ~= "function" then return false end
  local inside, kind = IsInInstance()
  return inside and kind ~= "none"
end

local function whoCounts()
  local shown, total = 0, 0
  if C_FriendList and type(C_FriendList.GetNumWhoResults) == "function" then
    local ok, a, b = pcall(C_FriendList.GetNumWhoResults)
    if ok then
      shown = tonumber(a) or 0
      total = tonumber(b) or shown
    end
  elseif type(GetNumWhoResults) == "function" then
    local ok, a, b = pcall(GetNumWhoResults)
    if ok then
      shown = tonumber(a) or 0
      total = tonumber(b) or shown
    end
  end
  if total < shown then total = shown end
  return shown, total
end

local function whoInfo(index)
  if C_FriendList and type(C_FriendList.GetWhoInfo) == "function" then
    local ok, info = pcall(C_FriendList.GetWhoInfo, index)
    if ok and type(info) == "table" then
      local level = info.level
      if isSecret(level) then level = nil end
      return joinName(info.fullName or info.name, info.surname or info.lastName),
        trim(info.area),
        trim(info.classStr or info.className),
        tonumber(level)
    end
  end
  if type(GetWhoInfo) == "function" then
    local ok, fullName, _, level, _, className, area = pcall(GetWhoInfo, index)
    if ok then
      if isSecret(level) then level = nil end
      return joinName(fullName), trim(area), trim(className), tonumber(level)
    end
  end
  return "", "", "", nil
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

local function setWhoToUi(on)
  if C_FriendList and type(C_FriendList.SetWhoToUi) == "function" then
    pcall(C_FriendList.SetWhoToUi, on and true or false)
    return
  end
  if type(SetWhoToUI) == "function" then
    pcall(SetWhoToUI, on and 1 or 0)
  end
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
        if event == "WHO_LIST_UPDATE" and whoState.busy and not whoListVisible() then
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
  holdWhoHost(WhoFrame)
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

local function refreshWhoPanel()
  if WGA.RefreshCharityPanel then WGA.RefreshCharityPanel() end
end

local function clearWhoMarks()
  whoState.asked = {}
end

local function noteWhoZone()
  local zone = zoneName()
  if whoState.zone ~= "" and zone ~= whoState.zone then
    whoState.busy = false
    whoState.rows = {}
    whoState.shown = 0
    whoState.total = 0
    whoState.zone = ""
    whoState.queryName = ""
    clearWhoMarks()
    whoState.status = "已换区域，请重新点区域按钮查询。"
    releaseWhoHosts()
    return true
  end
  return false
end

local function plateUnitToken(plate)
  if plate == nil then return nil end
  local ok, token = pcall(function()
    local found = plate.unitToken or plate.namePlateUnitToken
    if type(found) ~= "string" or found == "" then
      local unitFrame = plate.UnitFrame
      found = unitFrame and (unitFrame.unit or unitFrame.unitToken)
    end
    return found
  end)
  if ok and type(token) == "string" and token ~= "" and not isSecret(token) then
    return token
  end
  return nil
end

local PLAYER_CLASS = {
  WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true,
  SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true,
}

local function unitLooksLikePlayer(unit)
  if type(UnitClass) ~= "function" then return false end
  local ok, _, classFile = pcall(UnitClass, unit)
  return ok and type(classFile) == "string" and not isSecret(classFile) and PLAYER_CLASS[classFile] == true
end

local function eachVisibleUnit(callback)
  local function consider(unit)
    if type(unit) ~= "string" or unit == "" then return end
    if type(UnitExists) == "function" then
      local ok, exists = pcall(UnitExists, unit)
      if ok and not isSecret(exists) and not exists then return end
    end
    local isPlayer = false
    if type(UnitIsPlayer) == "function" then
      local ok, value = pcall(UnitIsPlayer, unit)
      if ok and not isSecret(value) then
        isPlayer = value and true or false
      else
        isPlayer = unitLooksLikePlayer(unit)
      end
    else
      isPlayer = unitLooksLikePlayer(unit)
    end
    if not isPlayer then return end
    callback(unit)
  end
  consider("target")
  consider("mouseover")
  consider("focus")
  for i = 1, 4 do consider("party" .. i) end
  for i = 1, 40 do consider("raid" .. i) end
  for i = 1, 40 do consider("nameplate" .. i) end
  if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
      for _, plate in pairs(plates) do
        local token = plateUnitToken(plate)
        if token then consider(token) end
      end
    end
  end
end

local function visibleNames()
  local seen = {}
  eachVisibleUnit(function(unit)
    local name = unitFullName(unit)
    if name ~= "" then seen[string.lower(name)] = true end
  end)
  return seen
end

local function nameVisible(seen, name)
  name = bareName(name)
  if name == "" then return false end
  if seen[string.lower(name)] then return true end
  local first = string.lower(name:match("^(%S+)") or name)
  for other in pairs(seen) do
    if other == first or other:match("^(%S+)") == first then return true end
  end
  return false
end

local function peerNoteFor(name)
  local t = now()
  for _, peer in pairs(peers) do
    if peer.duty and t - (peer.seen or 0) <= OFFLINE_AFTER and samePerson(peer.name, name) then
      return cleanNote(peer.note)
    end
  end
  return ""
end

local function finishWhoQuery(gen)
  if gen ~= whoState.gen or not whoState.busy then return end
  local shown, total = whoCounts()
  local selfName = unitFullName("player")
  if selfName == "" then selfName = playerName() end
  local rows = {}
  for i = 1, shown do
    local fullName, area, className, level = whoInfo(i)
    if fullName ~= "" and not samePerson(fullName, selfName) then
      rows[#rows + 1] = {
        name = fullName,
        key = string.lower(fullName),
        zone = area,
        parent = whoState.zone,
        className = className,
        level = level,
      }
    end
  end
  table.sort(rows, function(a, b)
    return tostring(a.name) < tostring(b.name)
  end)
  whoState.busy = false
  whoState.rows = rows
  whoState.shown = #rows
  whoState.total = total or shown
  if whoState.total < #rows then whoState.total = #rows end
  local bits = { (whoState.queryName or whoState.zone) .. "：显示 " .. tostring(#rows) .. " 人" }
  if (total or 0) > shown then
    bits[#bits + 1] = "本区共 " .. tostring(total) .. " 人"
  end
  bits[#bits + 1] = "查询 1-" .. tostring(whoMaxLevel()) .. " 级"
  bits[#bits + 1] = "本区查询最多显示 50 人"
  if #rows == 0 then
    whoState.status = (whoState.queryName or whoState.zone) .. "：没有查到其他玩家。查询 1-" .. tostring(whoMaxLevel()) .. " 级，本区查询最多显示 50 人。"
  else
    whoState.status = table.concat(bits, "，") .. "。"
  end
  releaseWhoHosts()
  refreshWhoPanel()
end

local function scheduleWhoRead(gen, delay)
  if not (C_Timer and C_Timer.After) then return end
  C_Timer.After(delay, function()
    if gen ~= whoState.gen or not whoState.busy then return end
    local shown = whoCounts()
    if shown > 0 or delay >= 8 then
      if shown > 0 then
        finishWhoQuery(gen)
      else
        whoState.busy = false
        whoState.rows = {}
        whoState.shown = 0
        whoState.total = 0
        whoState.status = "查询没有返回结果，请冷却后再点区域按钮。"
        releaseWhoHosts()
        refreshWhoPanel()
      end
      return
    end
    scheduleWhoRead(gen, math.min(8, delay + 1))
  end)
end

function WGA.CharityWhoBusy()
  return whoState.busy and true or false
end

function WGA.CharityWhoCooldown()
  local t = (GetTime and GetTime()) or 0
  local wait = (whoState.nextWhoAt or 0) - t
  if wait < 0 then wait = 0 end
  if WGA.ChatWhoCooldown then
    local chatWait = tonumber(WGA.ChatWhoCooldown()) or 0
    if chatWait > wait then wait = chatWait end
  end
  return wait
end

function WGA.CharityWhoStatus()
  noteWhoZone()
  return whoState.status or ""
end

local function unitClassName(unit)
  if type(UnitClass) ~= "function" then return "" end
  local ok, className = pcall(UnitClass, unit)
  if ok and type(className) == "string" and not isSecret(className) then return trim(className) end
  return ""
end

local function unitLevelOf(unit)
  if type(UnitLevel) ~= "function" then return nil end
  local ok, level = pcall(UnitLevel, unit)
  if ok and not isSecret(level) then return tonumber(level) end
  return nil
end

local function eachVisiblePlayer(callback)
  eachVisibleUnit(callback)
end

function WGA.CharityWhoRows()
  if noteWhoZone() then return whoState.rows end
  local seen = visibleNames()
  local rows = {}
  local have = {}
  for _, row in ipairs(whoState.rows) do
    have[row.key] = true
    rows[#rows + 1] = {
      name = row.name,
      zone = row.zone,
      parent = row.parent or whoState.zone,
      className = row.className,
      level = row.level,
      nearby = nameVisible(seen, row.name),
      asked = whoState.asked[row.key] and true or false,
      note = peerNoteFor(row.name),
    }
  end
  if whoState.zone ~= "" then
    local selfName = unitFullName("player")
    if selfName == "" then selfName = playerName() end
    local zone = whoState.queryName or whoState.zone
    eachVisiblePlayer(function(unit)
      local fullName = unitFullName(unit)
      if fullName == "" or samePerson(fullName, selfName) then return end
      local key = string.lower(fullName)
      if have[key] then return end
      have[key] = true
      rows[#rows + 1] = {
        name = fullName,
        zone = zone,
        parent = whoState.zone,
        className = unitClassName(unit),
        level = unitLevelOf(unit),
        nearby = true,
        asked = whoState.asked[key] and true or false,
        note = peerNoteFor(fullName),
      }
    end)
  end
  table.sort(rows, function(a, b)
    if a.nearby ~= b.nearby then return not a.nearby end
    return tostring(a.name) < tostring(b.name)
  end)
  return rows
end

function WGA.CharityMarkWhoAsked(name)
  name = bareName(name)
  if name == "" then return end
  whoState.asked[string.lower(name)] = true
end

function WGA.CharityQueryZone(filterZone)
  -- SendWho 只能在点击当下调用，打开页面或计时器里不能查
  if inInstance() then
    whoState.status = "副本内不能查询区域玩家。"
    refreshWhoPanel()
    return false
  end
  local zone = zoneName()
  if zone == "" then
    whoState.status = "当前区域不明，不能查询。"
    refreshWhoPanel()
    return false
  end
  filterZone = trim(filterZone)
  if filterZone == "" then filterZone = zone end
  if WGA.ChatWhoBusy and WGA.ChatWhoBusy() then
    whoState.status = "聊天正在查询玩家，请稍后再点区域按钮。"
    refreshWhoPanel()
    return false
  end
  if whoState.busy then
    whoState.status = "正在查询，请稍候。"
    refreshWhoPanel()
    return false
  end
  local cool = WGA.CharityWhoCooldown and WGA.CharityWhoCooldown() or 0
  if cool > 0 then
    whoState.status = "查询冷却中，请稍后再点区域按钮。"
    refreshWhoPanel()
    return false
  end
  zone = zone:gsub('"', "")
  filterZone = filterZone:gsub('"', "")
  whoState.gen = (whoState.gen or 0) + 1
  local gen = whoState.gen
  whoState.zone = zone
  whoState.queryName = filterZone
  whoState.rows = {}
  whoState.shown = 0
  whoState.total = 0
  clearWhoMarks()
  whoState.status = "正在查询 " .. filterZone .. "…"
  whoState.busy = true
  -- 结果少于 4 条时，默认可能只进系统消息，不触发 WHO_LIST_UPDATE
  -- Forever 的查询结果由寻求组队的查询页接收，收到后会打开该窗口
  setWhoToUi(true)
  holdWhoHosts()
  -- 只写区域时，客户端可能只查接近自己等级的人。60 级去查就会漏掉 40 级玩家。
  local filter = 'z-"' .. filterZone .. '" 1-' .. tostring(whoMaxLevel())
  local sent = false
  if C_FriendList and type(C_FriendList.SendWho) == "function" then
    local ok = pcall(C_FriendList.SendWho, filter)
    sent = ok and true or false
  elseif type(SendWho) == "function" then
    local ok = pcall(SendWho, filter)
    sent = ok and true or false
  end
  if not sent then
    whoState.busy = false
    whoState.status = "这次没有发出区域查询。"
    releaseWhoHosts()
    refreshWhoPanel()
    return false
  end
  whoState.nextWhoAt = ((GetTime and GetTime()) or 0) + WHO_COOLDOWN
  if C_Timer and C_Timer.After then
    C_Timer.After(WHO_COOLDOWN, function()
      if WGA.RefreshCharityPanel then pcall(WGA.RefreshCharityPanel) end
    end)
  end
  scheduleWhoRead(gen, 1)
  refreshWhoPanel()
  return true
end

local function onWhoList()
  if not whoState.busy then return end
  finishWhoQuery(whoState.gen)
end

function WGA.InitCharity()
  db()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
  elseif RegisterAddonMessagePrefix then
    pcall(RegisterAddonMessagePrefix, PREFIX)
  end
  if eventFrame or not CreateFrame then return end
  eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("CHAT_MSG_WHISPER")
  eventFrame:RegisterEvent("CHAT_MSG_ADDON")
  eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  eventFrame:RegisterEvent("WHO_LIST_UPDATE")
  eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  eventFrame:RegisterEvent("ZONE_CHANGED")
  eventFrame:RegisterEvent("QUEST_LOG_UPDATE")
  eventFrame:RegisterEvent("ADDON_LOADED")
  eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
  eventFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  eventFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
  eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "CHAT_MSG_WHISPER" then
      pcall(onWhisper, arg1, arg2)
    elseif event == "CHAT_MSG_ADDON" then
      pcall(onAddon, arg1, arg2, arg3, arg4)
    elseif event == "WHO_LIST_UPDATE" then
      pcall(onWhoList)
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" then
      if noteWhoZone() then refreshWhoPanel() end
    elseif event == "QUEST_LOG_UPDATE" then
      if WGA.RefreshCharityPanel then pcall(WGA.RefreshCharityPanel) end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "NAME_PLATE_UNIT_ADDED"
      or event == "NAME_PLATE_UNIT_REMOVED" then
      if whoState.zone ~= "" and WGA.RefreshCharityPanel then pcall(WGA.RefreshCharityPanel) end
    elseif event == "ADDON_LOADED" then
      if whoState.busy then holdWhoHosts() end
    end
  end)
  if C_Timer and C_Timer.NewTicker then
    ticker = C_Timer.NewTicker(HEARTBEAT, function()
      local c = db()
      if not c.enabled then return end
      pcall(WGA.CharityHeartbeat)
      if WGA.RefreshCharityPanel then pcall(WGA.RefreshCharityPanel) end
    end)
  end
  if WGA.RefreshCharityOverlay then pcall(WGA.RefreshCharityOverlay) end
end
