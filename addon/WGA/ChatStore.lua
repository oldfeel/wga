--[[ 聊天持久化：私聊 / 活动频道写入 WGADB.chat，Reload 后仍在 ]]

WGA = WGA or {}

local MAX_MSGS = 200
local MAX_CONVS = 40
local MAX_LEFT_CHANNELS = 10 -- 最近退出的频道保留上限
local listeners = {}
local eventFrame
local recentOut = {} -- peerKey -> { t, text } 用于 WHISPER_INFORM 去重
local emitPending = false
local cachedCharKey
local cachedCharKeyAt = 0

local function trim(s)
  return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

local function nowT()
  return (GetTime and GetTime()) or 0
end

local function bareName(s)
  s = trim(s)
  return (s:match("^([^%-]+)")) or s
end

-- WoW 11.x：受保护环境下 author / 单位名等可能是 secret value，不能比较、拼接或作表键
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

--- 仅返回可安全使用的普通字符串；secret 值返回 nil
local function plainString(v)
  if v == nil or isSecretValue(v) then return nil end
  local ok, s = pcall(tostring, v)
  if not ok or type(s) ~= "string" or s == "" or isSecretValue(s) then return nil end
  return s
end

local function peerKeyOf(name)
  local s = plainString(name)
  if not s then return "" end
  return string.lower(bareName(s))
end

local function channelKeyOf(name)
  local k = string.lower(trim(name)):gsub("^%d+%.%s*", "")
  if k == "" then return "" end
  return "ch:" .. k
end

local function currentCharKey()
  local t = nowT()
  if cachedCharKey and (t - cachedCharKeyAt) < 30 then
    return cachedCharKey
  end
  local name = nil
  if type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    if ok then name = n end
  end
  name = trim(name)
  if name == "" then return "unknown" end
  local realm = ""
  if type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok and type(r) == "string" then realm = trim(r) end
  end
  if realm ~= "" then
    cachedCharKey = string.lower(name .. "-" .. realm)
  else
    cachedCharKey = string.lower(name)
  end
  cachedCharKeyAt = t
  return cachedCharKey
end

function WGA.ChatEnsureDefaults()
  WGADB = WGADB or {}
  if type(WGADB.chat) ~= "table" then
    WGADB.chat = {}
  end
end

local function bucketFor(charKey)
  WGA.ChatEnsureDefaults()
  local b = WGADB.chat[charKey]
  if type(b) ~= "table" then
    b = { convs = {}, order = {}, listening = {}, left_order = {} }
    WGADB.chat[charKey] = b
  end
  b.convs = b.convs or {}
  b.order = b.order or {}
  b.listening = b.listening or {}
  b.left_order = b.left_order or {}
  return b
end

local function removeFromOrderList(order, key)
  for i = #order, 1, -1 do
    if order[i] == key then
      table.remove(order, i)
    end
  end
end

local function dropConv(b, key)
  if not key then return end
  b.convs[key] = nil
  b.listening[key] = nil
  removeFromOrderList(b.order, key)
  removeFromOrderList(b.left_order, key)
end

local function touchOrder(b, key)
  local order = b.order
  if order[1] == key then
    return
  end
  for i = 2, #order do
    if order[i] == key then
      table.remove(order, i)
      break
    end
  end
  table.insert(order, 1, key)
  while #order > MAX_CONVS do
    local drop = table.remove(order)
    -- 已退出频道由 left_order 管理，勿在此误删
    if drop and b.convs[drop] and not b.convs[drop].left then
      b.convs[drop] = nil
      b.listening[drop] = nil
    end
  end
end

local function touchLeftOrder(b, key)
  local order = b.left_order
  removeFromOrderList(order, key)
  table.insert(order, 1, key)
  while #order > MAX_LEFT_CHANNELS do
    local drop = table.remove(order)
    if drop and b.convs[drop] and b.convs[drop].left then
      dropConv(b, drop)
    end
  end
end

--- 合并同一帧内多次写入，避免每条消息全量刷 UI
local function emit()
  if emitPending then return end
  emitPending = true
  local function flush()
    emitPending = false
    for _, fn in ipairs(listeners) do
      pcall(fn)
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, flush)
  else
    flush()
  end
end

function WGA.ChatRegisterListener(fn)
  if type(fn) == "function" then
    listeners[#listeners + 1] = fn
  end
end

local function appendMsg(convKey, displayName, kind, dir, text, author)
  text = trim(text)
  if convKey == "" or text == "" then return nil end
  local b = bucketFor(currentCharKey())
  local conv = b.convs[convKey]
  if not conv then
    conv = {
      name = displayName or convKey,
      kind = kind or "whisper",
      last_t = 0,
      unread = 0,
      msgs = {},
    }
    b.convs[convKey] = conv
  end
  if displayName and displayName ~= "" then
    conv.name = displayName
  end
  conv.kind = kind or conv.kind or "whisper"
  local t = nowT()
  local entry = {
    t = t,
    dir = dir or "in",
    text = text,
    author = author and (plainString(author) or "?") or nil,
  }
  conv.msgs = conv.msgs or {}
  conv.msgs[#conv.msgs + 1] = entry
  while #conv.msgs > MAX_MSGS do
    table.remove(conv.msgs, 1)
  end
  conv.last_t = t
  conv.rev = (tonumber(conv.rev) or 0) + 1 -- UI 增量判断用
  if dir == "in" then
    -- 当前正看该会话则不加未读（由 UI 调 MarkRead）
    local viewing = WGA.ChatGetActiveKey and WGA.ChatGetActiveKey()
    if viewing ~= convKey then
      conv.unread = (tonumber(conv.unread) or 0) + 1
    end
  end
  touchOrder(b, convKey)
  emit()
  return entry
end

local DEBUG_KEY = "debug:wga"

function WGA.ChatAppendDebug(text)
  text = trim(tostring(text or ""))
  if text == "" then return nil end
  return appendMsg(DEBUG_KEY, "调试日志", "debug", "note", text, "WGA")
end

function WGA.ChatAppendWhisper(peerName, dir, text)
  local key = peerKeyOf(peerName)
  if key == "" then return end
  local display = bareName(peerName)
  if display == "" then display = peerName end
  return appendMsg(key, display, "whisper", dir, text, nil)
end

--- 确保私聊会话壳存在（可不带消息）
function WGA.ChatEnsureWhisperConv(peerName)
  local key = peerKeyOf(peerName)
  if key == "" then return nil end
  local display = bareName(peerName)
  if display == "" then display = peerName end
  local b = bucketFor(currentCharKey())
  if not b.convs[key] then
    b.convs[key] = {
      name = display,
      kind = "whisper",
      last_t = nowT(),
      unread = 0,
      msgs = {},
    }
    touchOrder(b, key)
    emit()
  elseif display and display ~= "" then
    b.convs[key].name = display
  end
  return key
end

--- 确保频道会话壳；quiet=true 时不 emit（批量同步用）
function WGA.ChatEnsureChannelConv(channelName, quiet)
  local raw = trim(channelName):gsub("^%d+%.%s*", "")
  if raw == "" then return nil end
  local key = channelKeyOf(raw)
  if key == "" then return nil end
  local b = bucketFor(currentCharKey())
  local created = false
  if not b.convs[key] then
    b.convs[key] = {
      name = raw,
      kind = "channel",
      last_t = nowT(),
      unread = 0,
      msgs = {},
      left = false,
    }
    touchOrder(b, key)
    created = true
    -- 新频道默认开启监听
    if b.listening[key] == nil then
      b.listening[key] = true
    end
  else
    b.convs[key].name = raw
    b.convs[key].kind = "channel"
  end
  if created and not quiet then emit() end
  return key
end

function WGA.ChatChannelKey(channelName)
  return channelKeyOf(channelName)
end

--- 是否监听该频道（写入聊天页）；默认 true；已退出视为未监听
function WGA.ChatIsListening(channelName)
  local key = channelKeyOf(channelName)
  if key == "" then return false end
  local b = bucketFor(currentCharKey())
  local c = b.convs[key]
  if c and c.left then return false end
  local v = b.listening[key]
  if v == nil then return true end
  return v and true or false
end

function WGA.ChatSetListening(channelName, on)
  local key = channelKeyOf(channelName)
  if key == "" then return end
  WGA.ChatEnsureChannelConv(channelName, true)
  local b = bucketFor(currentCharKey())
  local c = b.convs[key]
  if c and c.left and on then
    -- 已退出时不允许仅开监听，需先重新加入
    return
  end
  local want = on and true or false
  if b.listening[key] == want then return end
  b.listening[key] = want
  emit()
end

function WGA.ChatIsChannelLeft(channelName)
  local key = channelKeyOf(channelName)
  if key == "" then return false end
  local b = bucketFor(currentCharKey())
  local c = b.convs[key]
  return c and c.left and true or false
end

--- 退出频道：标为已退出，并保留最近 MAX_LEFT_CHANNELS 个
function WGA.ChatOnChannelLeft(channelName)
  local raw = trim(channelName):gsub("^%d+%.%s*", "")
  local key = channelKeyOf(raw)
  if key == "" then return end
  local b = bucketFor(currentCharKey())
  local conv = b.convs[key]
  if not conv then
    WGA.ChatEnsureChannelConv(raw, true)
    conv = b.convs[key]
  end
  if not conv then return end
  conv.kind = "channel"
  conv.name = raw
  conv.left = true
  conv.left_t = nowT()
  conv.unread = 0
  b.listening[key] = false
  touchLeftOrder(b, key)
  -- 退出频道仍留在会话 order 里，便于点开看历史；超额由 left_order 淘汰
  touchOrder(b, key)
  emit()
end

--- 重新加入 / 同步发现仍在频道：清除「已退出」
function WGA.ChatOnChannelJoined(channelName)
  local raw = trim(channelName):gsub("^%d+%.%s*", "")
  local key = channelKeyOf(raw)
  if key == "" then return end
  local b = bucketFor(currentCharKey())
  WGA.ChatEnsureChannelConv(raw, true)
  local conv = b.convs[key]
  if not conv then return end
  local changed = false
  if conv.left then
    conv.left = false
    conv.left_t = nil
    changed = true
  end
  removeFromOrderList(b.left_order, key)
  if b.listening[key] == false or b.listening[key] == nil then
    b.listening[key] = true
    changed = true
  end
  touchOrder(b, key)
  if changed then emit() end
end

--- 把已加入的 wga* 频道同步进会话列表；清理超额已退出项
function WGA.ChatSyncJoinedChannels()
  local b = bucketFor(currentCharKey())
  local list = (WGA.ListChatChannels and WGA.ListChatChannels()) or {}
  local joinedKeys = {}
  local any = false
  for _, ch in ipairs(list) do
    if ch and ch.is_wga and ch.name then
      local key = channelKeyOf(ch.name)
      joinedKeys[key] = true
      local before = b.convs[key]
      local wasLeft = before and before.left
      WGA.ChatEnsureChannelConv(ch.name, true)
      -- 仍在频道内：清掉「已退出」；OnChannelJoined 仅在有变化时 emit
      WGA.ChatOnChannelJoined(ch.name)
      if not before or wasLeft then any = true end
    end
  end
  -- 标记：仍在 store、不在已加入、且不在 left_order 的频道 → 纳入最近退出（兼容旧数据）
  for key, c in pairs(b.convs) do
    if type(c) == "table" and (c.kind or "") == "channel" and not joinedKeys[key] then
      local inLeft = false
      for _, k in ipairs(b.left_order) do
        if k == key then inLeft = true break end
      end
      if not c.left then
        c.left = true
        c.left_t = c.left_t or nowT()
        b.listening[key] = false
        any = true
      end
      if not inLeft then
        touchLeftOrder(b, key)
        any = true
      end
    end
  end
  -- 确保 left_order 上限
  while #b.left_order > MAX_LEFT_CHANNELS do
    local drop = table.remove(b.left_order)
    if drop and b.convs[drop] and b.convs[drop].left and not joinedKeys[drop] then
      dropConv(b, drop)
      any = true
    end
  end
  -- 已退出但不在 left_order 的（被挤出）删除
  for key, c in pairs(b.convs) do
    if type(c) == "table" and c.left and (c.kind or "") == "channel" and not joinedKeys[key] then
      local keep = false
      for _, k in ipairs(b.left_order) do
        if k == key then keep = true break end
      end
      if not keep then
        dropConv(b, key)
        any = true
      end
    end
  end
  if any then emit() end
end

function WGA.ChatAppendChannel(channelName, author, text)
  local raw = trim(channelName):gsub("^%d+%.%s*", "")
  -- 只持久化 wga* 活动频道
  if string.lower(raw):sub(1, 3) ~= "wga" then
    return nil
  end
  -- 停止监听时不写入聊天页
  if not WGA.ChatIsListening(raw) then
    return nil
  end
  local key = channelKeyOf(channelName)
  if key == "" then return end
  local ch = raw
  local me = ""
  if type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    if ok then me = bareName(n):lower() end
  end
  local dir = "in"
  if me ~= "" and peerKeyOf(author) == me then
    dir = "out"
  end
  -- 本地回显 + CHAT_MSG_CHANNEL 去重
  local b = bucketFor(currentCharKey())
  local conv = b.convs[key]
  if conv and type(conv.msgs) == "table" and #conv.msgs > 0 then
    local last = conv.msgs[#conv.msgs]
    local sameAuthor = peerKeyOf(last.author or "") == peerKeyOf(author)
      or (dir == "out" and last.dir == "out")
    if sameAuthor and tostring(last.text) == tostring(text) and math.abs((last.t or 0) - nowT()) < 2 then
      return last
    end
  end
  return appendMsg(key, ch, "channel", dir, text, author)
end

function WGA.ChatGetChannelMessages(channelName)
  local key = channelKeyOf(channelName)
  if key == "" then return {} end
  local b = bucketFor(currentCharKey())
  local conv = b.convs[key]
  if not conv or type(conv.msgs) ~= "table" then return {} end
  local meName = (UnitName and UnitName("player")) or "我"
  local out = {}
  for _, m in ipairs(conv.msgs) do
    out[#out + 1] = {
      t = m.t,
      author = m.author or (m.dir == "out" and meName) or "?",
      text = m.text,
      channel = channelName,
    }
  end
  return out
end

function WGA.ChatListConversations()
  local b = bucketFor(currentCharKey())
  local list = {}
  local seen = {}
  local function pushKey(key)
    if seen[key] then return end
    local c = b.convs[key]
    if not c then return end
    -- 已退出但不在最近 10 个：不展示
    if (c.kind or "") == "channel" and c.left then
      local keep = false
      for _, k in ipairs(b.left_order) do
        if k == key then keep = true break end
      end
      if not keep then return end
    end
    seen[key] = true
      local preview = ""
    if type(c.msgs) == "table" and #c.msgs > 0 then
      preview = tostring(c.msgs[#c.msgs].text or "")
      -- 左侧预览按字截断（非正文）；正文在右侧完整显示
      local chars, i, n, maxChars = {}, 1, 0, 36
      while i <= #preview and n < maxChars do
        local b = string.byte(preview, i)
        local len = 1
        if b >= 0xF0 then len = 4
        elseif b >= 0xE0 then len = 3
        elseif b >= 0xC0 then len = 2
        end
        chars[#chars + 1] = preview:sub(i, i + len - 1)
        i = i + len
        n = n + 1
      end
      if i <= #preview then
        preview = table.concat(chars) .. "…"
      else
        preview = table.concat(chars)
      end
    end
    local listening = true
    local left = false
    if (c.kind or "") == "channel" then
      left = c.left and true or false
      if left then
        listening = false
        preview = preview ~= "" and ("已退出 · " .. preview) or "已退出 · 可重新加入"
      else
        local v = b.listening[key]
        if v == nil then listening = true else listening = v and true or false end
        if (not preview or preview == "") and listening then
          preview = "监听中 · 暂无消息"
        elseif not listening then
          preview = preview ~= "" and ("已停听 · " .. preview) or "已停止监听"
        end
      end
    end
    list[#list + 1] = {
      key = key,
      name = c.name or key,
      kind = c.kind or "whisper",
      last_t = tonumber(c.last_t) or 0,
      unread = left and 0 or (tonumber(c.unread) or 0),
      preview = preview,
      listening = listening,
      left = left,
    }
  end
  -- 先活跃会话 order，再补最近退出（可能不在 order 前部）
  for _, key in ipairs(b.order) do
    pushKey(key)
  end
  for _, key in ipairs(b.left_order) do
    pushKey(key)
  end
  -- 会话列表按最后一条消息时间倒序（最新在最上）；时间相同按 key 稳定排序
  table.sort(list, function(a, b)
    local ta = tonumber(a.last_t) or 0
    local tb = tonumber(b.last_t) or 0
    if ta ~= tb then return ta > tb end
    return tostring(a.key) < tostring(b.key)
  end)
  -- 调试日志固定在会话列表最前
  local pinned, rest = nil, {}
  for _, item in ipairs(list) do
    if item.kind == "debug" or item.key == DEBUG_KEY then
      pinned = item
    else
      rest[#rest + 1] = item
    end
  end
  if not pinned then
    pinned = {
      key = DEBUG_KEY,
      name = "调试日志",
      kind = "debug",
      last_t = 0,
      unread = 0,
      preview = "插件调试输出",
      listening = true,
      left = false,
    }
  end
  table.insert(rest, 1, pinned)
  return rest
end

--- 取会话消息（时间正序）。limit>0 时只返回最近 limit 条，避免 UI 拿到整表
function WGA.ChatGetMessages(convKey, limit)
  local b = bucketFor(currentCharKey())
  local c = b.convs[convKey]
  if not c or type(c.msgs) ~= "table" then return {} end
  local msgs = c.msgs
  limit = tonumber(limit)
  if limit and limit > 0 and #msgs > limit then
    local out = {}
    local start = #msgs - limit + 1
    for i = start, #msgs do
      out[#out + 1] = msgs[i]
    end
    return out
  end
  return msgs
end

function WGA.ChatGetConv(convKey)
  local b = bucketFor(currentCharKey())
  return b.convs[convKey]
end

function WGA.ChatMarkRead(convKey)
  local b = bucketFor(currentCharKey())
  local c = b.convs[convKey]
  if not c then return end
  local prev = tonumber(c.unread) or 0
  if prev == 0 then return end -- 无变化不 emit，避免刷新死循环
  c.unread = 0
  emit()
end

function WGA.ChatTotalUnread()
  local b = bucketFor(currentCharKey())
  local n = 0
  for _, c in pairs(b.convs) do
    n = n + (tonumber(c.unread) or 0)
  end
  return n
end

function WGA.ChatSendWhisper(peerName, text)
  text = trim(text)
  peerName = trim(peerName)
  if peerName == "" then return false, "empty_peer" end
  if text == "" then return false, "empty_text" end
  if type(SendChatMessage) ~= "function" then
    return false, "no_SendChatMessage"
  end
  local ok, err = pcall(SendChatMessage, text, "WHISPER", nil, peerName)
  if not ok then
    return false, err
  end
  local key = peerKeyOf(peerName)
  recentOut[key] = { t = nowT(), text = text }
  WGA.ChatAppendWhisper(peerName, "out", text)
  return true
end

function WGA.ApplyWhisperListen()
  if not eventFrame then return end
  local live = true
  if WGA.BgLive then live = WGA.BgLive("whisper") and true or false end
  if live then
    pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_WHISPER")
    pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_WHISPER_INFORM")
  else
    pcall(eventFrame.UnregisterEvent, eventFrame, "CHAT_MSG_WHISPER")
    pcall(eventFrame.UnregisterEvent, eventFrame, "CHAT_MSG_WHISPER_INFORM")
  end
end

local function onWhisper(_, event, text, author)
  if WGA.BgLive and not WGA.BgLive("whisper") then return end
  if event == "CHAT_MSG_WHISPER" then
    WGA.ChatAppendWhisper(author, "in", text)
    return
  end
  if event == "CHAT_MSG_WHISPER_INFORM" then
    local key = peerKeyOf(author)
    local rec = recentOut[key]
    local t = nowT()
    if rec and rec.text == tostring(text) and math.abs((rec.t or 0) - t) < 2 then
      recentOut[key] = nil
      return
    end
    WGA.ChatAppendWhisper(author, "out", text)
  end
end

--- 职业色缓存：nameKey -> CLASS_FILE
local classFileCache = {}

function WGA.ChatRememberClass(name, classFile)
  local key = peerKeyOf(name)
  if key == "" then return end
  classFile = type(classFile) == "string" and classFile:upper() or ""
  if classFile == "" then return end
  classFileCache[key] = classFile
end

function WGA.ChatResolveClassFile(name)
  local key = peerKeyOf(name)
  if key == "" then return nil end
  if classFileCache[key] then return classFileCache[key] end

  local function fromUnit(unit)
    if type(UnitExists) ~= "function" or not UnitExists(unit) then return nil end
    if type(UnitName) ~= "function" then return nil end
    local ok, n = pcall(UnitName, unit)
    if not ok or peerKeyOf(n) ~= key then return nil end
    if type(UnitClass) ~= "function" then return nil end
    local ok2, _, file = pcall(UnitClass, unit)
    if ok2 and type(file) == "string" and file ~= "" then
      classFileCache[key] = file:upper()
      return classFileCache[key]
    end
    return nil
  end

  local hit = fromUnit("player") or fromUnit("target") or fromUnit("mouseover") or fromUnit("focus")
  if hit then return hit end
  if type(IsInRaid) == "function" and IsInRaid() then
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    for i = 1, n do
      hit = fromUnit("raid" .. i)
      if hit then return hit end
    end
  elseif type(IsInGroup) == "function" and IsInGroup() then
    local n = 0
    if type(GetNumSubgroupMembers) == "function" then
      n = GetNumSubgroupMembers() or 0
    elseif type(GetNumPartyMembers) == "function" then
      n = GetNumPartyMembers() or 0
    end
    for i = 1, n do
      hit = fromUnit("party" .. i)
      if hit then return hit end
    end
  end

  if type(WGADB) == "table" and type(WGADB.chars) == "table" then
    for _, snap in pairs(WGADB.chars) do
      local c = type(snap) == "table" and snap.character or snap
      if type(c) == "table" and peerKeyOf(c.name) == key then
        local file = c.class_file or c.classFile
        if type(file) == "string" and file ~= "" then
          classFileCache[key] = file:upper()
          return classFileCache[key]
        end
      end
    end
  end
  return nil
end

-- 未知职业用中性灰，避开牧师白 / 盗贼黄等职业色
local CHAT_NAME_FALLBACK_HEX = "b0b0b0"

function WGA.ChatClassColorHex(classFile)
  if type(classFile) ~= "string" or classFile == "" then
    return CHAT_NAME_FALLBACK_HEX
  end
  classFile = classFile:upper()
  local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if type(c) == "table" then
    if type(c.colorStr) == "string" and #c.colorStr >= 6 then
      return c.colorStr:sub(-6)
    end
    local r = math.floor((c.r or 1) * 255 + 0.5)
    local g = math.floor((c.g or 1) * 255 + 0.5)
    local b = math.floor((c.b or 1) * 255 + 0.5)
    return string.format("%02x%02x%02x", r, g, b)
  end
  return CHAT_NAME_FALLBACK_HEX
end

local function enableFontHyperlinks(fs)
  if not fs then return end
  if type(fs.EnableHyperlinks) == "function" then
    pcall(fs.EnableHyperlinks, fs)
  elseif type(fs.SetHyperlinksEnabled) == "function" then
    pcall(fs.SetHyperlinksEnabled, fs, true)
  end
end

--- 默认聊天样式：[名字]: 内容（职业色；名字做成可右键的 player 链接）
function WGA.FormatChatLine(author, text, classFile)
  local raw = plainString(author)
  local name = raw and bareName(raw) or ""
  if name == "" then name = "?" end
  classFile = classFile or WGA.ChatResolveClassFile(name)
  local hex = WGA.ChatClassColorHex(classFile)
  if name ~= "?" then
    return string.format("|cff%s|Hplayer:%s|h[%s]|h|r: %s", hex, name, name, tostring(text or ""))
  end
  return string.format("|cff%s[%s]|r: %s", hex, name, tostring(text or ""))
end

--- 让行内 |H 链接可点、可悬停（挂在 Frame 上）
function WGA.BindChatHyperlinks(frame)
  if not frame then return end
  if frame.EnableMouse then frame:EnableMouse(true) end
  if frame.SetHyperlinksEnabled then
    pcall(frame.SetHyperlinksEnabled, frame, true)
  end
  enableFontHyperlinks(frame.msg)
  enableFontHyperlinks(frame)
  if frame._wgaHyperBound then return end
  frame._wgaHyperBound = true
  if type(frame.SetScript) ~= "function" then return end
  pcall(frame.SetScript, frame, "OnHyperlinkClick", function(self, link, text, button)
    if type(SetItemRef) == "function" then
      pcall(SetItemRef, link, text, button or "LeftButton", self)
    end
  end)
  pcall(frame.SetScript, frame, "OnHyperlinkEnter", function(self, link)
    if not GameTooltip or type(GameTooltip.SetHyperlink) ~= "function" then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    if ok then GameTooltip:Show() else GameTooltip:Hide() end
  end)
  pcall(frame.SetScript, frame, "OnHyperlinkLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
end

function WGA.InitChatStore()
  WGA.ChatEnsureDefaults()
  if eventFrame then return end
  eventFrame = CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", onWhisper)
  if WGA.ApplyWhisperListen then WGA.ApplyWhisperListen() end
  -- 缓存自己职业色
  if type(UnitClass) == "function" and type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    local ok2, _, file = pcall(UnitClass, "player")
    if ok and ok2 then WGA.ChatRememberClass(n, file) end
  end
end
