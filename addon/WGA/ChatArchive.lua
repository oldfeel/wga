--[[ 频道、说话、喊话原文存档：只记录，不改过滤规则。最多保留最近 10000 条。 ]]

WGA = WGA or {}

local MAX_MSGS = 10000
local SAME_DELIVERY = 0.2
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
  if WGA.NowEpoch then
    local ok, t = pcall(WGA.NowEpoch)
    if ok and type(t) == "number" and t > 0 then return t end
  end
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and type(t) == "number" then return t end
  end
  return 0
end

local function clock()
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
  WGADB = WGADB or {}
  if type(WGADB.chat_archive) ~= "table" then WGADB.chat_archive = {} end
  local key = charKey()
  local b = WGADB.chat_archive[key]
  if type(b) ~= "table" then
    b = { msgs = {} }
    WGADB.chat_archive[key] = b
  end
  if type(b.msgs) ~= "table" then b.msgs = {} end
  return b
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

local function remember(author, channel, text)
  local t = clock()
  local key = author .. "\1" .. channel .. "\1" .. text
  if recentKey == key and (t - recentAt) <= SAME_DELIVERY then return end
  recentKey = key
  recentAt = t

  local msgs = bucket().msgs
  msgs[#msgs + 1] = {
    t = now(),
    author = author,
    channel = channel,
    text = text,
  }
  while #msgs > MAX_MSGS do
    table.remove(msgs, 1)
  end
end

local function onChat(_, event, text, author, ...)
  text = plain(text)
  author = plain(author)
  if not text or not author then return end
  local channel
  if event == "CHAT_MSG_CHANNEL" then
    channel = channelTitle(...)
  elseif event == "CHAT_MSG_SAY" then
    channel = "说"
  elseif event == "CHAT_MSG_YELL" then
    channel = "喊"
  end
  if not channel then return end
  remember(author, channel, text)
end

function WGA.InitChatArchive()
  bucket()
  if eventFrame then return end
  eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("CHAT_MSG_CHANNEL")
  eventFrame:RegisterEvent("CHAT_MSG_SAY")
  eventFrame:RegisterEvent("CHAT_MSG_YELL")
  eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" then
      pcall(onChat, nil, event, ...)
    end
  end)
end
