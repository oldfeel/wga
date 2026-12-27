--[[ 频道净化：按档次过滤公共频道里的重复发言、刷屏广告、自设关键词和已屏蔽玩家。
  规则由 WGA 自行编写。关键词默认为空，只使用设置里添加的词。 ]]

WGA = WGA or {}

local CHANNEL_NAMES = {
  "大脚世界频道",
  "综合",
  "交易",
  "本地交易",
  "寻求组队",
  "本地防务",
}

local LEVELS = {
  light = {
    id = "light",
    label = "轻度",
    compact = false,
    dedup_sec = 60,
    author_sec = 0,
    spam = false,
    spam_same = 0,
    spam_window = 0,
    spam_burst = 0,
    spam_burst_sec = 0,
  },
  normal = {
    id = "normal",
    label = "标准",
    compact = true,
    dedup_sec = 60,
    author_sec = 180,
    spam = true,
    spam_same = 3,
    spam_window = 180,
    spam_burst = 0,
    spam_burst_sec = 0,
  },
  strict = {
    id = "strict",
    label = "严格",
    compact = true,
    dedup_sec = 300,
    author_sec = 300,
    spam = true,
    spam_same = 2,
    spam_window = 180,
    spam_burst = 6,
    spam_burst_sec = 60,
  },
}

local LEVEL_ORDER = { "light", "normal", "strict" }

local recent = {}
local recentAt = {}
local recentN = 0
local speakers = {}
local speakerN = 0
local SAME_DELIVERY = 0.2
local installed = false
local filterFn
local otherFilterAt = 0
local otherFilterCached = false
local lastFilterKey = ""
local lastFilterAt = 0
local lastFilterHide = false
local dbCache
local cachedLevel
local cachedLevelId = ""
local cachedLevelRow
local selfLower
local selfCompact
local bubbleFrame
local hiddenSpeech = {}
local fadedBubbles = {}
local bubbleScanUntil = 0
local bubbleScanAt = 0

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

local function db()
  WGADB = WGADB or {}
  if dbCache and WGADB.chat_filter == dbCache then return dbCache end
  if type(WGADB.chat_filter) ~= "table" then WGADB.chat_filter = {} end
  local st = WGADB.chat_filter
  if st.enabled == nil then st.enabled = true end
  if st.dedup == nil then st.dedup = true end
  if st.keywords_on == nil then st.keywords_on = true end
  if st.mute_on == nil then st.mute_on = false end
  if st.mute_default_off == nil then
    st.mute_on = false
    st.auto_mute = {}
    st.mute_default_off = true
  end
  if st.say == nil then st.say = true end
  if st.yell == nil then st.yell = true end
  if not LEVELS[st.level] then st.level = "normal" end
  if type(st.channels) ~= "table" then
    st.channels = {}
    for i = 1, #CHANNEL_NAMES do st.channels[CHANNEL_NAMES[i]] = true end
  end
  if type(st.keywords) ~= "table" then st.keywords = {} end
  if type(st.mute) ~= "table" then st.mute = {} end
  if type(st.auto_mute) ~= "table" then st.auto_mute = {} end
  if type(st.levels) ~= "table" then st.levels = {} end
  for i = 1, #LEVEL_ORDER do
    local id = LEVEL_ORDER[i]
    local def = LEVELS[id]
    local row = st.levels[id]
    if type(row) ~= "table" then
      row = {}
      st.levels[id] = row
    end
    if row.compact == nil then row.compact = def.compact end
    if row.spam == nil then row.spam = def.spam end
    if tonumber(row.dedup_sec) == nil then row.dedup_sec = def.dedup_sec end
    if tonumber(row.author_sec) == nil then row.author_sec = def.author_sec end
    if tonumber(row.spam_same) == nil then row.spam_same = def.spam_same end
    if tonumber(row.spam_window) == nil then row.spam_window = def.spam_window end
    if tonumber(row.spam_burst) == nil then row.spam_burst = def.spam_burst end
    if tonumber(row.spam_burst_sec) == nil then row.spam_burst_sec = def.spam_burst_sec end
  end
  dbCache = st
  return st
end

local function clampNum(v, lo, hi, fallback)
  v = tonumber(v)
  if not v then return fallback end
  if v < lo then return lo end
  if v > hi then return hi end
  return math.floor(v + 0.5)
end

local function levelConfig(st, id)
  if not LEVELS[id] then id = "normal" end
  local def = LEVELS[id]
  local row = st.levels[id] or def
  return {
    id = id,
    label = def.label,
    compact = row.compact and true or false,
    spam = row.spam and true or false,
    dedup_sec = clampNum(row.dedup_sec, 5, 600, def.dedup_sec),
    author_sec = clampNum(row.author_sec, 0, 600, def.author_sec),
    spam_same = clampNum(row.spam_same, 0, 20, def.spam_same),
    spam_window = clampNum(row.spam_window, 0, 600, def.spam_window),
    spam_burst = clampNum(row.spam_burst, 0, 30, def.spam_burst),
    spam_burst_sec = clampNum(row.spam_burst_sec, 0, 300, def.spam_burst_sec),
  }
end

local function levelOf(st)
  local id = st.level
  if not LEVELS[id] then id = "normal" end
  local row = st.levels and st.levels[id]
  if cachedLevel and cachedLevelId == id and cachedLevelRow == row and type(row) == "table"
    and cachedLevel.compact == (row.compact and true or false)
    and cachedLevel.spam == (row.spam and true or false)
    and cachedLevel.dedup_sec == clampNum(row.dedup_sec, 5, 600, LEVELS[id].dedup_sec)
    and cachedLevel.author_sec == clampNum(row.author_sec, 0, 600, LEVELS[id].author_sec)
    and cachedLevel.spam_same == clampNum(row.spam_same, 0, 20, LEVELS[id].spam_same)
    and cachedLevel.spam_window == clampNum(row.spam_window, 0, 600, LEVELS[id].spam_window)
    and cachedLevel.spam_burst == clampNum(row.spam_burst, 0, 30, LEVELS[id].spam_burst)
    and cachedLevel.spam_burst_sec == clampNum(row.spam_burst_sec, 0, 300, LEVELS[id].spam_burst_sec) then
    return cachedLevel
  end
  cachedLevel = levelConfig(st, id)
  cachedLevelId = id
  cachedLevelRow = row
  return cachedLevel
end

local function bareName(name)
  name = plain(name)
  if not name then return nil end
  name = name:match("^%s*(.-)%s*$") or name
  name = name:match("^([^%-]+)") or name
  name = name:gsub("%s+", " ")
  if name == "" then return nil end
  return name
end

local function nameKey(name)
  local bare = bareName(name)
  if not bare then return nil end
  return bare:lower()
end

local function playerBare()
  if type(UnitName) ~= "function" then return nil end
  local ok, first, second = pcall(UnitName, "player")
  if not ok then return nil end
  first = plain(first)
  second = plain(second)
  if first and second and second ~= "" then
    return bareName(first .. " " .. second) or bareName(first)
  end
  return bareName(first)
end

local function rememberSelf()
  local selfWho = playerBare()
  if not selfWho then
    selfLower = nil
    selfCompact = nil
    return
  end
  selfLower = selfWho:lower()
  selfCompact = selfWho:gsub("%s+", ""):lower()
end

local function isSelf(author)
  if not selfLower then rememberSelf() end
  local who = bareName(author)
  if not selfLower or not who then return false end
  local lower = who:lower()
  if selfLower == lower then return true end
  return selfCompact == who:gsub("%s+", ""):lower()
end

local function stripMarkup(text)
  text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
  text = text:gsub("|H.-|h%[(.-)%]|h", "%1")
  text = text:gsub("|r", "")
  text = text:gsub("|T.-|t", "")
  text = text:gsub("|A.-|a", "")
  text = text:gsub("{rt%d+}", "")
  text = text:gsub("[ \t\r\n]+", " ")
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  return text
end

local function fold(text)
  if text:find("|", 1, true) then
    text = stripMarkup(text)
  end
  if text:find("%u") then
    text = text:lower()
  end
  return text
end

local function compactFolded(text)
  text = text:gsub("{.-}", "")
  text = text:gsub("[~!@#$%^&%*%(%)%-%_=%+|,%.%?/:;\"'%[%]<>]+", "")
  text = text:gsub("。", ""):gsub("，", ""):gsub("、", ""):gsub("！", ""):gsub("？", "")
  text = text:gsub("；", ""):gsub("：", ""):gsub("·", ""):gsub("…", ""):gsub("～", "")
  text = text:gsub("%s+", "")
  return text
end

local function compactText(text)
  return compactFolded(fold(text))
end

local function adLikely(folded)
  if folded == "" or #folded < 10 then return false end
  if folded:find("附魔", 1, true) or folded:find("fm", 1, true) then return true end
  if folded:find("十字军", 1, true) or folded:find("灼热", 1, true) then return true end
  if folded:find("海山", 1, true) or folded:find("g团", 1, true) or folded:find("团本", 1, true) then return true end
  if folded:find("开荒", 1, true) or folded:find("宝箱", 1, true) or folded:find("大水", 1, true) then return true end
  if folded:find("开门", 1, true) and (folded:find("面包", 1, true) or folded:find("%d+%s*[gG金]")) then return true end
  if folded:find("%d+%s*[gG金]") and #folded >= 18 then return true end
  local slashes = 0
  for _ in folded:gmatch("/") do slashes = slashes + 1 end
  if slashes >= 3 and #folded >= 24 then return true end
  return false
end

local function channelTitle(raw)
  raw = plain(raw)
  if not raw then return nil end
  raw = raw:gsub("^%d+%.%s*", "")
  raw = raw:gsub("%s+$", "")
  if raw == "" then return nil end
  return raw
end

local function matchWatched(raw, channels)
  local title = channelTitle(raw)
  if not title then return nil end
  local best
  for i = 1, #CHANNEL_NAMES do
    local name = CHANNEL_NAMES[i]
    if channels[name] and (title == name or title:find(name, 1, true)) then
      if not best or #name > #best then best = name end
    end
  end
  return best
end

local function watchedChannel(...)
  local st = db()
  local channels = st.channels
  local best = matchWatched(select(7, ...), channels) or matchWatched(select(2, ...), channels)
  if best then return best end
  for i = 1, select("#", ...) do
    local hit = matchWatched(select(i, ...), channels)
    if hit and (not best or #hit > #best) then best = hit end
  end
  return best
end

local function otherFilterOn()
  local t = now()
  if otherFilterAt > 0 and (t - otherFilterAt) < 2 then
    return otherFilterCached
  end
  otherFilterAt = t
  otherFilterCached = false
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "AizelasJH")
    if ok and loaded then
      otherFilterCached = true
      return true
    end
  end
  if IsAddOnLoaded then
    local ok, loaded = pcall(IsAddOnLoaded, "AizelasJH")
    if ok and loaded then
      otherFilterCached = true
      return true
    end
  end
  return false
end

local function pruneRecent(t)
  if recentN < 400 then return end
  local kept, n = {}, 0
  for key, exp in pairs(recent) do
    if exp > t then
      n = n + 1
      kept[key] = exp
    end
  end
  recent = kept
  recentN = n
  local keptAt = {}
  for key in pairs(kept) do
    keptAt[key] = recentAt[key]
  end
  recentAt = keptAt
end

local function pruneSpeakers(t)
  if speakerN < 200 then return end
  local kept, n = {}, 0
  for key, row in pairs(speakers) do
    if row and row.last and (t - row.last) <= 600 then
      n = n + 1
      kept[key] = row
    end
  end
  speakers = kept
  speakerN = n
end

local function keywordHit(text, list)
  local folded = fold(text)
  if folded == "" then return nil end
  for i = 1, #list do
    local word = list[i]
    if type(word) == "string" and word ~= "" then
      local needle = fold(word)
      if needle ~= "" and folded:find(needle, 1, true) then
        return word
      end
    end
  end
  return nil
end

local function seenRecently(key, t, window)
  local exp = recent[key]
  if not exp or exp <= t then return false end
  local seenAt = recentAt[key]
  -- 同一条消息会送到多个聊天窗口；极短时间内的再次回调是同一次送达，不能当成重复发言藏掉
  if seenAt and (t - seenAt) <= SAME_DELIVERY then
    return false
  end
  if window and seenAt and (t - seenAt) > window then
    return false
  end
  return true
end

local function remember(key, t, window)
  if not recent[key] then recentN = recentN + 1 end
  recent[key] = t + window
  recentAt[key] = t
  pruneRecent(t)
end

local function noteSpeaker(who, skel, ad, t, lv)
  local row = speakers[who]
  if not row then
    row = { hits = {} }
    speakers[who] = row
    speakerN = speakerN + 1
  end
  if row.last and row.lastSkel == skel and (t - row.last) <= SAME_DELIVERY then
    return false
  end
  row.last = t
  row.lastSkel = skel
  local hits = row.hits
  hits[#hits + 1] = { t = t, skel = skel, ad = ad and true or false }
  local keepFrom = t - math.max(300, lv.spam_window or 0, lv.spam_burst_sec or 0)
  local kept = {}
  for i = 1, #hits do
    if hits[i].t >= keepFrom then kept[#kept + 1] = hits[i] end
  end
  row.hits = kept
  pruneSpeakers(t)
  if not lv.spam or not ad then return false end

  local same, burst, adBurst = 0, 0, 0
  for i = 1, #kept do
    local hit = kept[i]
    if lv.spam_window > 0 and (t - hit.t) <= lv.spam_window and hit.skel == skel then
      same = same + 1
    end
    if lv.spam_burst > 0 and lv.spam_burst_sec > 0 and (t - hit.t) <= lv.spam_burst_sec then
      burst = burst + 1
      if hit.ad then adBurst = adBurst + 1 end
    end
  end
  if lv.spam_same > 0 and same >= lv.spam_same then return true end
  if lv.spam_burst > 0 and burst >= lv.spam_burst and adBurst >= 2 then return true end
  return false
end

local function decide(event, msg, author, ...)
  local st = db()
  if st.enabled == false then return false end
  if otherFilterOn() then return false end

  local text = plain(msg)
  if not text then return false end

  local scope
  if event == "CHAT_MSG_CHANNEL" then
    scope = watchedChannel(...)
    if not scope then return false end
  elseif event == "CHAT_MSG_SAY" then
    if st.say == false then return false end
    scope = "说"
  elseif event == "CHAT_MSG_YELL" then
    if st.yell == false then return false end
    scope = "喊"
  else
    return false
  end

  if isSelf(author) then return false end

  local who = nameKey(author)
  if st.mute_on ~= false and who and (st.mute[who] or st.auto_mute[who]) then
    return true
  end

  if st.keywords_on ~= false and type(st.keywords) == "table" and #st.keywords > 0 and keywordHit(text, st.keywords) then
    return true
  end

  local lv = levelOf(st)
  local folded = fold(text)
  local keyText = lv.compact and compactFolded(folded) or folded
  local t = now()

  -- 刷屏判定只在开启屏蔽时才会藏消息；屏蔽关着时不必给每个发言人记账
  if st.mute_on ~= false and lv.spam and who and keyText ~= "" then
    local skel = lv.compact and keyText or compactFolded(folded)
    local judged = noteSpeaker(who, skel, adLikely(folded), t, lv)
    if judged then
      st.auto_mute[who] = true
      return true
    end
  end

  if st.dedup ~= false and keyText ~= "" then
    local key = scope .. "\1" .. keyText
    if seenRecently(key, t, lv.dedup_sec) then
      return true
    end
    remember(key, t, lv.dedup_sec)
    if who and lv.author_sec > 0 then
      local authorKey = "a\1" .. who .. "\1" .. keyText
      if seenRecently(authorKey, t, lv.author_sec) then
        return true
      end
      remember(authorKey, t, lv.author_sec)
    end
  end

  return false
end

local function runFilter(event, msg, author, ...)
  local text = plain(msg) or ""
  local who = plain(author) or ""
  local channel = ""
  if event == "CHAT_MSG_CHANNEL" then
    channel = plain(select(9, ...)) or plain(select(4, ...)) or ""
  end
  local key = tostring(event or "") .. "\1" .. who .. "\1" .. channel .. "\1" .. text
  local t = now()
  if key == lastFilterKey and (t - lastFilterAt) <= SAME_DELIVERY then
    return lastFilterHide
  end
  local ok, hide = pcall(decide, event, msg, author, ...)
  if not ok then return false end
  lastFilterKey = key
  lastFilterAt = t
  lastFilterHide = hide and true or false
  return lastFilterHide
end

local function fontPlain(fs)
  if not fs or type(fs.GetText) ~= "function" then return nil end
  if type(fs.IsForbidden) == "function" then
    local ok, forbidden = pcall(fs.IsForbidden, fs)
    if ok and forbidden then return nil end
  end
  local ok, text = pcall(fs.GetText, fs)
  if not ok then return nil end
  return plain(text)
end

local function takeLonger(best, text)
  if not text then return best end
  if not best or #text > #best then return text end
  return best
end

local function frameText(frame, depth)
  if not frame or depth > 3 then return nil end
  if type(frame.IsForbidden) == "function" then
    local ok, forbidden = pcall(frame.IsForbidden, frame)
    if ok and forbidden then return nil end
  end
  local best = fontPlain(frame.String)
  if type(frame.GetRegions) == "function" then
    local ok, n = pcall(frame.GetNumRegions, frame)
    if ok and type(n) == "number" then
      for i = 1, n do
        local region = select(i, frame:GetRegions())
        local okType, kind = false, nil
        if region and region.GetObjectType then
          okType, kind = pcall(region.GetObjectType, region)
        end
        if okType and kind == "FontString" then
          best = takeLonger(best, fontPlain(region))
        end
      end
    end
  end
  if type(frame.GetNumChildren) == "function" and type(frame.GetChildren) == "function" then
    local ok, n = pcall(frame.GetNumChildren, frame)
    if ok and type(n) == "number" then
      for i = 1, n do
        best = takeLonger(best, frameText(select(i, frame:GetChildren()), depth + 1))
      end
    end
  end
  return best
end

-- 气泡会把 {rt1} 画成图标，长句还会折行。比较前去掉图标和空白。
local function speechKey(text)
  text = plain(text)
  if not text then return nil end
  text = stripMarkup(text)
  text = text:gsub("%s+", "")
  if text:find("%u") then text = text:lower() end
  if text == "" then return nil end
  return text
end

local function speechHidden(bubbleText, t)
  local rawExpire = hiddenSpeech[bubbleText]
  if rawExpire and rawExpire > t then return true end
  local folded = speechKey(bubbleText)
  if not folded then return false end
  for msg, expire in pairs(hiddenSpeech) do
    if expire <= t then
      hiddenSpeech[msg] = nil
    elseif folded == msg then
      return true
    elseif #folded >= 12 and msg:sub(1, #folded) == folded then
      return true
    elseif #msg >= 12 and folded:sub(1, #msg) == msg then
      return true
    elseif #folded >= 12 and msg:find(folded, 1, true) then
      return true
    elseif #msg >= 12 and folded:find(msg, 1, true) then
      return true
    end
  end
  return false
end

-- Forever 的气泡文字在子框的 String 上。副本里的气泡是保护框，插件改不了。
local function frameForbidden(frame)
  if not frame or type(frame.IsForbidden) ~= "function" then return false end
  local ok, forbidden = pcall(frame.IsForbidden, frame)
  return ok and forbidden and true or false
end

local function bubbleHolder(bubble)
  if not bubble or frameForbidden(bubble) then return nil end
  if bubble.String then return bubble end
  if type(bubble.GetNumChildren) == "function" and type(bubble.GetChildren) == "function" then
    local ok, n = pcall(bubble.GetNumChildren, bubble)
    if ok and type(n) == "number" then
      for i = 1, n do
        local child = select(i, bubble:GetChildren())
        if child and child.String and not frameForbidden(child) then return child end
      end
    end
  end
  return bubble
end

local function fadeFrame(frame, alpha, depth)
  if not frame or depth > 4 or frameForbidden(frame) then return end
  if frame.SetAlpha then pcall(frame.SetAlpha, frame, alpha) end
  if type(frame.GetNumChildren) ~= "function" or type(frame.GetChildren) ~= "function" then return end
  local ok, n = pcall(frame.GetNumChildren, frame)
  if not ok or type(n) ~= "number" then return end
  for i = 1, n do
    fadeFrame(select(i, frame:GetChildren()), alpha, depth + 1)
  end
end

local function holderText(holder)
  if not holder then return nil end
  if holder.String then
    local text = fontPlain(holder.String)
    if text then return text end
  end
  return frameText(holder, 0)
end

local function bubbleShouldHide(text, t)
  if not text then return false end
  if speechHidden(text, t) then return true end
  if WGA.ChatGroupHidesSpeech then
    local ok, hide = pcall(WGA.ChatGroupHidesSpeech, text, nil)
    if ok and hide then return true end
  end
  local st = db()
  if st.enabled ~= false and st.keywords_on ~= false and type(st.keywords) == "table" and #st.keywords > 0 then
    if keywordHit(text, st.keywords) then return true end
  end
  return false
end

local function eachBubble(fn)
  if C_ChatBubbles and type(C_ChatBubbles.GetAllChatBubbles) == "function" then
    local ok, bubbles = pcall(C_ChatBubbles.GetAllChatBubbles, false)
    if ok and type(bubbles) == "table" then
      local n = 0
      for _, bubble in pairs(bubbles) do
        n = n + 1
        fn(bubble)
      end
      if n > 0 then return end
    end
  end
  if not WorldFrame or type(WorldFrame.GetNumChildren) ~= "function" then return end
  local ok, n = pcall(WorldFrame.GetNumChildren, WorldFrame)
  if not ok or type(n) ~= "number" then return end
  for i = 1, n do
    local child = select(i, WorldFrame:GetChildren())
    if child then
      local holder = bubbleHolder(child)
      if holder and (holder.String or child.String) then fn(child) end
    end
  end
end

local blindHideUntil = 0

local function scanBubbles()
  local t = now()
  local blind = t < blindHideUntil
  eachBubble(function(bubble)
    local holder = bubbleHolder(bubble)
    if not holder then return end
    local text = holderText(holder)
    local hide = bubbleShouldHide(text, t)
    -- 读不到气泡文字时，说或喊刚被过滤的这一小段里先把气泡收起。
    if not hide and not text and blind then hide = true end
    if hide then
      fadeFrame(bubble, 0, 0)
      if holder ~= bubble then fadeFrame(holder, 0, 0) end
      fadedBubbles[bubble] = true
    elseif fadedBubbles[bubble] then
      local keep = (not text) and blind
      if not keep then
        fadeFrame(bubble, 1, 0)
        if holder ~= bubble then fadeFrame(holder, 1, 0) end
        fadedBubbles[bubble] = nil
      end
    end
  end)
end

local function noteHiddenSpeech(msg, blind)
  local text = plain(msg)
  if text then hiddenSpeech[text] = now() + 30 end
  local folded = speechKey(msg)
  if folded then hiddenSpeech[folded] = now() + 30 end
  if blind then
    blindHideUntil = now() + 1.2
  end
  bubbleScanUntil = now() + 30
  if bubbleFrame then
    bubbleFrame:Show()
    pcall(scanBubbles)
  end
end

local function onBubbleUpdate(_, elapsed)
  bubbleScanAt = bubbleScanAt + (tonumber(elapsed) or 0)
  if bubbleScanAt < 0.05 then return end
  bubbleScanAt = 0
  pcall(scanBubbles)
end

local function pauseHides(event, msg, author, ...)
  if event == "CHAT_MSG_CHANNEL" and WGA.ChatGroupHidesChannel then
    local ok, hide = pcall(WGA.ChatGroupHidesChannel, msg, author, ...)
    return ok and hide and true or false
  end
  if (event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL") and WGA.ChatGroupHidesSpeech then
    local ok, hide = pcall(WGA.ChatGroupHidesSpeech, msg, author)
    return ok and hide and true or false
  end
  return false
end

local function onFilter(_, event, msg, author, ...)
  -- 暂停分组只藏聊天框，不走收录判定，未暂停的分组仍能收到同时对上的消息
  local hide = pauseHides(event, msg, author, ...)
  if not hide then hide = runFilter(event, msg, author, ...) end
  -- 频道消息本身通常不冒泡；同一句若被说或喊出来，气泡文字仍按这段原文对上。
  if hide and (event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" or event == "CHAT_MSG_CHANNEL") then
    local blind = event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL"
    pcall(noteHiddenSpeech, msg, blind)
  end
  return hide and true or false
end

-- 分组入库和聊天框过滤共用同一次判定，避免同一条消息算两遍
function WGA.ChatFilterHidesChannel(text, author, ...)
  return runFilter("CHAT_MSG_CHANNEL", text, author, ...)
end

function WGA.ChatFilterDB()
  return db()
end

function WGA.ChatFilterOtherOn()
  return otherFilterOn()
end

function WGA.ChatFilterChannels()
  return CHANNEL_NAMES
end

function WGA.ChatFilterLevels()
  local out = {}
  for i = 1, #LEVEL_ORDER do
    local lv = LEVELS[LEVEL_ORDER[i]]
    out[#out + 1] = { id = lv.id, label = lv.label }
  end
  return out
end

function WGA.ChatFilterLevel()
  return levelOf(db())
end

function WGA.ChatFilterLevelConfig(id)
  local st = db()
  if type(id) ~= "string" or not LEVELS[id] then id = st.level end
  return levelConfig(st, id)
end

function WGA.ChatFilterLevelTip(id)
  local lv = WGA.ChatFilterLevelConfig(id)
  local lines = {
    lv.label .. "档当前规则",
    "去掉标点后再比较：" .. (lv.compact and "开" or "关"),
    "同一范围重复窗口：" .. tostring(lv.dedup_sec) .. " 秒",
  }
  if lv.author_sec > 0 then
    lines[#lines + 1] = "同一人重复窗口：" .. tostring(lv.author_sec) .. " 秒"
  else
    lines[#lines + 1] = "同一人重复窗口：关"
  end
  if lv.spam then
    lines[#lines + 1] = "刷屏判定：开"
    if lv.spam_same > 0 then
      lines[#lines + 1] = "同一句广告 " .. tostring(lv.spam_window) .. " 秒内重复 " .. tostring(lv.spam_same) .. " 次，严格屏蔽"
    else
      lines[#lines + 1] = "同一句广告重复判定：关"
    end
    if lv.spam_burst > 0 then
      lines[#lines + 1] = tostring(lv.spam_burst_sec) .. " 秒内连发 " .. tostring(lv.spam_burst) .. " 条且含广告，严格屏蔽"
    else
      lines[#lines + 1] = "连发判定：关"
    end
  else
    lines[#lines + 1] = "刷屏判定：关"
  end
  return table.concat(lines, "\n")
end

function WGA.SetChatFilterLevel(id)
  if type(id) ~= "string" or not LEVELS[id] then return false end
  db().level = id
  return true
end

function WGA.SetChatFilterLevelField(id, key, value)
  if type(id) ~= "string" or not LEVELS[id] then return false end
  local st = db()
  local row = st.levels[id]
  if key == "compact" or key == "spam" then
    row[key] = value and true or false
    return true
  end
  local limits = {
    dedup_sec = { 5, 600 },
    author_sec = { 0, 600 },
    spam_same = { 0, 20 },
    spam_window = { 0, 600 },
    spam_burst = { 0, 30 },
    spam_burst_sec = { 0, 300 },
  }
  local lim = limits[key]
  if not lim then return false end
  row[key] = clampNum(value, lim[1], lim[2], LEVELS[id][key])
  return true
end

function WGA.ResetChatFilterLevel(id)
  if type(id) ~= "string" or not LEVELS[id] then return false end
  local def = LEVELS[id]
  db().levels[id] = {
    compact = def.compact,
    spam = def.spam,
    dedup_sec = def.dedup_sec,
    author_sec = def.author_sec,
    spam_same = def.spam_same,
    spam_window = def.spam_window,
    spam_burst = def.spam_burst,
    spam_burst_sec = def.spam_burst_sec,
  }
  return true
end

function WGA.ChatFilterDedupSteps()
  return { 15, 30, 60, 120, 300 }
end

function WGA.SetChatFilterFlag(key, value)
  local st = db()
  if key == "enabled" or key == "dedup" or key == "keywords_on" or key == "mute_on" or key == "say" or key == "yell" then
    st[key] = value and true or false
  end
end

function WGA.SetChatFilterChannel(name, on)
  name = plain(name)
  if not name then return end
  db().channels[name] = on and true or false
end

function WGA.SetChatFilterDedupSec(sec)
  -- 去重窗口改由档次决定；保留接口以免旧调用报错
  return levelOf(db()).dedup_sec
end

function WGA.AddChatFilterKeyword(word)
  word = plain(word)
  if not word then return false end
  word = word:gsub("^%s+", ""):gsub("%s+$", "")
  if word == "" then return false end
  local list = db().keywords
  local folded = fold(word)
  for i = 1, #list do
    if type(list[i]) == "string" and fold(list[i]) == folded then
      return false
    end
  end
  list[#list + 1] = word
  return true
end

function WGA.RemoveChatFilterKeyword(word)
  word = plain(word)
  if not word then return end
  local list = db().keywords
  for i = #list, 1, -1 do
    if list[i] == word then table.remove(list, i) end
  end
end

function WGA.ClearChatFilterKeywords()
  db().keywords = {}
end

function WGA.ChatFilterMuted(name)
  local key = nameKey(name)
  if not key then return false end
  local st = db()
  return (st.mute[key] or st.auto_mute[key]) and true or false
end

function WGA.ChatFilterMuteKind(name)
  local key = nameKey(name)
  if not key then return nil end
  local st = db()
  if st.mute[key] then return "manual" end
  if st.auto_mute[key] then return "auto" end
  return nil
end

function WGA.ToggleChatFilterMute(name)
  local key = nameKey(name)
  if not key then return false end
  local st = db()
  if st.mute[key] or st.auto_mute[key] then
    st.mute[key] = nil
    st.auto_mute[key] = nil
    return false
  end
  st.mute[key] = true
  return true
end

function WGA.AddChatFilterMute(name)
  local key = nameKey(name)
  if not key then return false end
  local st = db()
  st.mute[key] = true
  st.auto_mute[key] = nil
  return true
end

function WGA.RemoveChatFilterMute(name)
  local key = nameKey(name)
  if not key then return end
  local st = db()
  st.mute[key] = nil
  st.auto_mute[key] = nil
end

function WGA.ChatFilterMuteNames()
  local out, seen = {}, {}
  local st = db()
  for key in pairs(st.mute) do
    if type(key) == "string" and key ~= "" and not seen[key] then
      seen[key] = true
      out[#out + 1] = key
    end
  end
  for key in pairs(st.auto_mute) do
    if type(key) == "string" and key ~= "" and not seen[key] then
      seen[key] = true
      out[#out + 1] = key
    end
  end
  table.sort(out)
  return out
end

function WGA.ClearChatFilterAutoMute()
  db().auto_mute = {}
end

function WGA.InitChatFilter()
  db()
  rememberSelf()
  if installed then return end
  if type(ChatFrame_AddMessageEventFilter) ~= "function" then return end
  filterFn = onFilter
  ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL", filterFn)
  ChatFrame_AddMessageEventFilter("CHAT_MSG_SAY", filterFn)
  ChatFrame_AddMessageEventFilter("CHAT_MSG_YELL", filterFn)
  if not bubbleFrame and type(CreateFrame) == "function" then
    bubbleFrame = CreateFrame("Frame")
    bubbleFrame:SetScript("OnUpdate", onBubbleUpdate)
    bubbleFrame:Show()
  end
  installed = true
end
