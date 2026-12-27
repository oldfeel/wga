--[[ 活动自定义聊天频道：命名 / 加入退出 / 收消息缓冲 ]]

WGA = WGA or {}

local PREFIX = "wga"
local MAX_HISTORY = 180
local history = {} -- channelNameLower -> { { t, author, text, channel }, ... }
local listeners = {}
local eventFrame
local activeListen -- 当前详情页关注的频道名（小写）
local leftUntil = {} -- channelKey -> GetTime 过期；退出后客户端列表可能延迟刷新

local function trim(s)
  return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

-- WoW 11.x：战场等受保护环境下，CHAT_MSG_CHANNEL 的 author / guid 等是 secret value，
-- 不能比较、拼接、索引或用字符函数处理（type() 仍返回 "string"），否则每条消息都抛错。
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

--- 仅返回插件能安全使用的普通字符串；secret 值返回 nil，由调用方降级或跳过
local function plainString(v)
  if v == nil or isSecretValue(v) then return nil end
  local ok, s = pcall(tostring, v)
  if not ok or type(s) ~= "string" or s == "" or isSecretValue(s) then return nil end
  return s
end

local function keyOf(name)
  return string.lower(trim(name))
end

--- 玩家本人是否正在战场实例里
local function inBattlegroundInstance()
  if type(IsInInstance) ~= "function" then return false end
  local ok, inInstance, instanceType = pcall(IsInInstance)
  if not ok or not inInstance then return false end
  return instanceType == "pvp"
end

local function nowTime()
  return (GetTime and GetTime()) or 0
end

local function isMarkedLeft(name)
  local k = keyOf(name)
  local untilT = leftUntil[k]
  if not untilT then return false end
  if nowTime() > untilT then
    leftUntil[k] = nil
    return false
  end
  return true
end

function WGA.MarkChannelLeft(name)
  local k = keyOf(name)
  if k ~= "" then leftUntil[k] = nowTime() + 45 end
end

function WGA.ClearChannelLeftMark(name)
  local k = keyOf(name)
  if k ~= "" then leftUntil[k] = nil end
end

--- 由活动 ID 生成可加入的短频道名（去掉非字母数字，避免「-」等限制）
function WGA.ActivityChannelName(activityId)
  local raw = tostring(activityId or ""):gsub("[^%w]", "")
  if raw == "" then return nil end
  return PREFIX .. string.lower(raw:sub(1, 10))
end

function WGA.SetActivityListenChannel(name)
  activeListen = name and keyOf(name) or nil
end

function WGA.GetActivityListenChannel()
  return activeListen
end

function WGA.GetChannelHistory(name)
  local k = keyOf(name)
  if k == "" then return {} end
  -- 优先持久化存储；内存缓冲仅作本会话加速
  if WGA.ChatGetChannelMessages then
    local persisted = WGA.ChatGetChannelMessages(name)
    if type(persisted) == "table" and #persisted > 0 then
      return persisted
    end
  end
  return history[k] or {}
end

function WGA.ClearChannelHistory(name)
  local k = keyOf(name)
  if k ~= "" then history[k] = {} end
end

function WGA.RegisterChannelListener(fn)
  if type(fn) == "function" then
    listeners[#listeners + 1] = fn
  end
end

local function emit(entry)
  for _, fn in ipairs(listeners) do
    pcall(fn, entry)
  end
end

local function pushHistory(channel, author, text)
  if isSecretValue(channel) then return end
  local k = keyOf(channel)
  local body = plainString(text)
  if k == "" or not body then return end
  -- 战场里的频道消息不入库：避免战场消息写进频道历史 / 聊天页（本插件活动频道除外）
  if k:sub(1, #PREFIX) ~= PREFIX and inBattlegroundInstance() then return end
  -- 作者是 secret 时不参与比较/存储，降级为「?」
  local safeAuthor = plainString(author) or "?"
  local bucket = history[k]
  if not bucket then
    bucket = {}
    history[k] = bucket
  end
  local entry = {
    t = (GetTime and GetTime()) or 0,
    at = (type(time) == "function" and time()) or 0,
    author = safeAuthor,
    text = body,
    channel = channel,
  }
  bucket[#bucket + 1] = entry
  while #bucket > MAX_HISTORY do
    table.remove(bucket, 1)
  end
  -- 仅 WGA 活动频道写入持久化；尊重聊天页「监听」开关
  if k:sub(1, #PREFIX) == PREFIX and WGA.ChatAppendChannel then
    local listening = true
    if WGA.ChatIsListening then
      listening = WGA.ChatIsListening(channel) and true or false
    end
    if listening then
      pcall(WGA.ChatAppendChannel, channel, safeAuthor, body)
    end
  end
  emit(entry)
end

--- 列出当前已加入频道 { { id, name, is_wga }, ... }
function WGA.ListChatChannels()
  local out = {}
  if type(GetChannelList) ~= "function" then return out end
  local ok, pack = pcall(function()
    return { GetChannelList() }
  end)
  if not ok or type(pack) ~= "table" then return out end
  -- 常见：channelNumber, channelName, disabled, ...
  local i = 1
  while i + 1 <= #pack do
    local a, b = pack[i], pack[i + 1]
    if type(a) == "number" and type(b) == "string" and b ~= "" then
      out[#out + 1] = {
        id = a,
        name = b,
        is_wga = string.lower(b):sub(1, #PREFIX) == PREFIX,
      }
      i = i + 3 -- 跳过 disabled
    else
      i = i + 1
    end
  end
  local seen, uniq = {}, {}
  for _, ch in ipairs(out) do
    local k = keyOf(ch.name)
    if k ~= "" and not seen[k] and not isMarkedLeft(ch.name) then
      seen[k] = true
      uniq[#uniq + 1] = ch
    end
  end
  table.sort(uniq, function(a, b)
    if a.is_wga ~= b.is_wga then return a.is_wga end
    return tostring(a.name) < tostring(b.name)
  end)
  return uniq
end

local function lookupChannelId(name)
  local want = keyOf(name)
  if want == "" or type(GetChannelList) ~= "function" then return nil end
  local ok, pack = pcall(function() return { GetChannelList() } end)
  if not ok or type(pack) ~= "table" then return nil end
  local i = 1
  while i + 1 <= #pack do
    local a, b = pack[i], pack[i + 1]
    if type(a) == "number" and type(b) == "string" then
      if keyOf(b) == want then return a end
      i = i + 3
    else
      i = i + 1
    end
  end
  return nil
end

function WGA.IsInChatChannel(name)
  local want = keyOf(name)
  if want == "" then return false, nil end
  if isMarkedLeft(name) then return false, nil end
  for _, ch in ipairs(WGA.ListChatChannels()) do
    if keyOf(ch.name) == want then
      return true, ch.id
    end
  end
  -- GetChannelName(name) 兜底（忽略已标记退出）
  if type(GetChannelName) == "function" then
    local ok, a, b = pcall(GetChannelName, name)
    if ok then
      if type(a) == "number" and a > 0 then return true, a end
      if type(b) == "number" and b > 0 then return true, b end
      if type(a) == "string" and a ~= "" then return true, b end
    end
  end
  return false, nil
end

function WGA.JoinChatChannel(name, password)
  name = trim(name)
  if name == "" then return false, "empty_name" end
  WGA.ClearChannelLeftMark(name)
  if WGA.IsInChatChannel(name) then return true, "already" end
  local err
  if type(JoinPermanentChannel) == "function" then
    local ok, a = pcall(JoinPermanentChannel, name, password or nil)
    if not ok then err = a end
  elseif type(JoinChannelByName) == "function" then
    local ok, a = pcall(JoinChannelByName, name, password or nil)
    if not ok then err = a end
  elseif type(JoinTemporaryChannel) == "function" then
    local ok, a = pcall(JoinTemporaryChannel, name, password or nil)
    if not ok then err = a end
  else
    return false, "no_join_api"
  end
  -- Forever / 部分端 Join 无明确返回值：延后查列表
  local joinedNow = WGA.IsInChatChannel(name)
  if joinedNow or not err then
    if string.lower(name):sub(1, #PREFIX) == PREFIX then
      if WGA.ChatEnsureChannelConv then
        pcall(WGA.ChatEnsureChannelConv, name)
      end
      if WGA.ChatOnChannelJoined then
        pcall(WGA.ChatOnChannelJoined, name)
      elseif WGA.ChatSetListening then
        pcall(WGA.ChatSetListening, name, true)
      end
    end
    if joinedNow then return true, "joined" end
    return true, "joined_pending"
  end
  return false, err
end

function WGA.LeaveChatChannel(name)
  name = trim(name)
  if name == "" then return false, "empty_name" end
  local id = lookupChannelId(name)
  local called = false
  if type(LeaveChannelByName) == "function" then
    called = pcall(LeaveChannelByName, name) or called
  end
  if type(LeaveChannelByNumber) == "function" and type(id) == "number" then
    called = pcall(LeaveChannelByNumber, id) or called
  end
  -- 客户端列表刷新有延迟：本地先标记已退，立刻反映到 UI
  WGA.MarkChannelLeft(name)
  if string.lower(name):sub(1, #PREFIX) == PREFIX and WGA.ChatOnChannelLeft then
    pcall(WGA.ChatOnChannelLeft, name)
  end
  return true, called and "left" or "left_pending"
end

function WGA.SendChannelChat(name, text)
  name = trim(name)
  text = trim(text)
  if name == "" then return false, "empty_channel" end
  if text == "" then return false, "empty_text" end
  if type(SendChatMessage) ~= "function" then
    return false, "no_SendChatMessage"
  end
  local inCh, id = WGA.IsInChatChannel(name)
  if not inCh then
    local jOk = WGA.JoinChatChannel(name)
    if not jOk then return false, "not_in_channel" end
    inCh, id = WGA.IsInChatChannel(name)
  end
  local target = id
  if type(target) ~= "number" or target <= 0 then
    target = name
  end
  local ok, err = pcall(SendChatMessage, text, "CHANNEL", nil, target)
  if not ok then
    -- 有的端第二个参数要频道名
    ok, err = pcall(SendChatMessage, text, "CHANNEL", nil, name)
  end
  if not ok then return false, err end
  -- 本地回显（有的端自己的 CHANNEL 消息会延迟或不回投）
  local me = (UnitName and UnitName("player")) or "我"
  pushHistory(name, me, text)
  return true
end

local function rememberAuthorClass(author, guid)
  if not WGA.ChatRememberClass then return end
  -- secret 值不能比较/作为表键：直接跳过职业记录，不影响消息入库
  local guidStr = plainString(guid)
  local authorStr = plainString(author)
  if not guidStr or not authorStr then return end
  if type(GetPlayerInfoByGUID) ~= "function" then return end
  local ok, _, englishClass = pcall(GetPlayerInfoByGUID, guidStr)
  if ok and type(englishClass) == "string" and englishClass ~= "" then
    WGA.ChatRememberClass(authorStr, englishClass)
  end
end

function WGA.ApplyActivityListen()
  if not eventFrame then return end
  local live = true
  if WGA.BgLive then live = WGA.BgLive("activity") and true or false end
  if live then
    pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_CHANNEL")
  else
    pcall(eventFrame.UnregisterEvent, eventFrame, "CHAT_MSG_CHANNEL")
  end
end

local function onChannelMessage(_, event, text, author, _, _, _, _, _, channelNum, channelName, _, _, guid)
  if WGA.BgLive and not WGA.BgLive("activity") then return end
  -- CHAT_MSG_CHANNEL：第 9 参常为频道名；第 12 参常为 GUID
  -- 受保护环境下 channelName / author / guid 可能是 secret value，只能探测后降级
  local ch = plainString(channelName)
  if not ch then
    ch = plainString(channelNum) or ""
  end
  -- 去掉 "1. wgaxxxx" 前缀数字
  ch = ch:gsub("^%d+%.%s*", "")
  if ch == "" then return end
  rememberAuthorClass(author, guid)
  pushHistory(ch, author, text)
end

local function ensureEvents()
  if eventFrame then return end
  eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
  eventFrame:RegisterEvent("CHANNEL_UI_UPDATE")
  if WGA.ApplyActivityListen then WGA.ApplyActivityListen() end
  eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "CHAT_MSG_CHANNEL" then
      -- 兜底：残余的 secret value 异常只丢当前这条消息，不逐条刷错误
      pcall(onChannelMessage, self, event, ...)
    else
      emit({ t = (GetTime and GetTime()) or 0, kind = "notice", event = event })
    end
  end)
  -- 尽量不刷默认聊天框（若 API 存在）
  if type(ChatFrame_AddMessageEventFilter) == "function" then
    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_CHANNEL", function(_, _, _, _, _, _, _, _, _, channelName)
      local ch = plainString(channelName)
      if not ch then return false end
      ch = ch:gsub("^%d+%.%s*", "")
      if string.lower(ch):sub(1, #PREFIX) == PREFIX then
        return true
      end
    end)
  end
end

ensureEvents()
