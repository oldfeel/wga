--[[ 寻求组队：挂 Forever C_LFGList 浏览/筛选/密语（不替代系统挂牌文案）]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local lfgPanel
local resultLines = {}
local selectedResultId
local searching = false
local selectedCategoryId
local selectedActivities = {} -- [activityID] = true
local selectedActivityNames = {}
local levelOnly = true -- 默认只列当前等级可进的活动

local function lfgLog(msg)
  msg = tostring(msg or "")
  if WGA.ChatAppendDebug then
    WGA.ChatAppendDebug(msg)
  else
    print("|cff88ccffWGA-LFG|r " .. msg)
  end
end
local filterOpen = false
-- 窗口化小窗：只留 LFG 工具栏与列表
local compactMode = false
local lfgFilter = {
  sort = "members_desc",
  -- 职责：0=不限；1=勾选。「缺 X」要求至少缺 1 个，「有 X」要求至少有 1 个
  needTank = 0,
  needHealer = 0,
  needDps = 0,
  hasTank = 0,
  hasHealer = 0,
  excludeClasses = {}, -- CLASS_FILE -> 人数达到该值即排除（0/缺省不排除）
  minMemberLevel = 0, -- 0=不限；>0 时踢掉含更低等级队员的队伍
  maxMemberLevel = 0, -- 0=不限；>0 时踢掉含更高等级队员的队伍
  minMembers = 0, -- 0=不限；>0 时踢掉人数不足的队伍
  maxMembers = 0, -- 0=不限；>0 时踢掉人数超出的队伍
  exactMatch = false, -- 只保留活动与已选活动完全一致的队伍（不多不少）
  localMembers = false, -- 只保留队长在副本内 / 副本所在地图的队伍
}
-- 自动接受密语申请窗口内（设置可调，默认 10 分钟）的队长发来的入队邀请
local autoAcceptInvite = false
local FOREVER_FILTER_CLASSES = {
  { file = "WARRIOR", label = "战", name = "战士" },
  { file = "PALADIN", label = "骑", name = "圣骑士" },
  { file = "HUNTER", label = "猎", name = "猎人" },
  { file = "ROGUE", label = "贼", name = "潜行者" },
  { file = "PRIEST", label = "牧", name = "牧师" },
  { file = "SHAMAN", label = "萨", name = "萨满" },
  { file = "MAGE", label = "法", name = "法师" },
  { file = "WARLOCK", label = "术", name = "术士" },
  { file = "DRUID", label = "德", name = "德鲁伊" },
}
local CLASS_FILE_CN = {
  ["战士"] = "WARRIOR",
  ["圣骑士"] = "PALADIN",
  ["猎人"] = "HUNTER",
  ["潜行者"] = "ROGUE",
  ["盗贼"] = "ROGUE",
  ["牧师"] = "PRIEST",
  ["萨满祭司"] = "SHAMAN",
  ["萨满"] = "SHAMAN",
  ["法师"] = "MAGE",
  ["术士"] = "WARLOCK",
  ["德鲁伊"] = "DRUID",
}
local CLASS_ICON_COORDS = {
  WARRIOR = { 0, 0.25, 0, 0.25 },
  MAGE = { 0.25, 0.49609375, 0, 0.25 },
  ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
  DRUID = { 0.7421875, 0.98828125, 0, 0.25 },
  HUNTER = { 0, 0.25, 0.25, 0.5 },
  SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 },
  WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
  PALADIN = { 0, 0.25, 0.5, 0.75 },
}
local eventFrame
local paintPending = false
local paintBatchToken = 0
local categoryMenu
local activityMenu
local MAX_RESULT_ROWS = 40 -- 列表最多保留条数
local PAINT_BATCH_SIZE = 10 -- 每帧只画 10 条，避免一次卡死
local PAINT_BATCH_GAP = 0.02
local RESULT_ROW_H = 72
local RESULT_ROW_H_SINGLE = 50 -- 无说明时：图标下还有等级
local RESULT_ROW_GAP = 4
local TOOL_H = 26
-- 选择地下城 / 地图按钮宽度。调试时直接改这个数。
local ACT_BTN_W = 180
local TOOL_ROW = 40
local FILTER_W = 268
local ACTIVITY_MENU_ROW_H = 28
local ACTIVITY_MENU_VISIBLE = 12 -- 默认一次能看见 12 个地下城（50+ 共 12 本）
-- 搜索等待状态：searching 只表示「还在等服务器返回」。
-- 高峰期服务器返回很慢、客户端节流时事件可能迟迟不来，必须能超时提示并允许重新刷新，
-- 同时把「等待中」和「确实没有结果」在界面上区分开。
local searchWait = {
  timeout = 8, -- 秒：等这么久还没事件就先解锁刷新按钮，允许再点
  retryGap = 3, -- 秒：搜索中重复点刷新的最小间隔（超过则允许重发）
  window = 20, -- 秒：搜索后多久内仍把逐条结果当作本轮返回
  seq = 0,
  startedAt = 0,
  stalled = false,
  finished = false,
}
local slowResultPaint = { gap = 0.8, queued = false, at = 0 } -- gap：逐条结果重绘的节流间隔
-- 前向声明：collectResults / 绘制会用到
local isQuestOrZoneCategory
local levelBandText
local collectListingMembers
local currentCategory
local listingStats
local rowPassesAdvancedFilter
local rowMatchesLocalLeader
local rowShownText
local paintResults
local doSearch
local cancelPaintBatch

cancelPaintBatch = function()
  paintBatchToken = paintBatchToken + 1
end

local function nowSeconds()
  if type(GetTime) == "function" then return tonumber(GetTime()) or 0 end
  return 0
end

--- 等待中 / 超时等待 的文案；两者都要和「确实没结果」区分开
local function searchStatusText()
  if searchWait.stalled then
    return "等待服务器返回…（可再次刷新）"
  end
  return "搜索中…"
end

local PLAYSTYLE = {
  [0] = "未指定",
  [1] = "学习",
  [2] = "休闲",
  [3] = "认真",
  [4] = "专家",
}

local function setButtonLabel(btn, text)
  if not btn then return end
  if btn.label and btn.label.SetText then
    btn.label:SetText(text or "")
  elseif btn.SetLabel then
    btn:SetLabel(text or "")
  elseif btn.SetText then
    btn:SetText(text or "")
  end
end

local function bareName(name)
  name = type(name) == "string" and name or ""
  return (name:match("^([^%-]+)") or name):gsub("%s+", "")
end

-- 密语文本：唯一来源就是输入框里的模板；{duty} 由「个人职责」多选填进来
local DEFAULT_WHISPER_TEMPLATE = "{class} {duty} {level}级."
-- 旧版默认句，启动时强制迁到新模板
local LEGACY_WHISPER_TEMPLATES = {
  ["你好，我是 {class} {level} 级，能打 {role}，想加入你们的 {activity}"] = true,
  ["你好，我是 {class} {level}级，能打 {role}，想加入你们的 {activity}"] = true,
  -- 旧默认（不含 {duty}）：用户没改过时，迁到带职责的新默认
  ["{class} {level}级."] = true,
}

local function stripLocalPrefix(text)
  text = tostring(text or "")
  return (text:match("^本地(.*)$")) or text
end

-- 勾选本地时模板前加「本地」（无空格）；取消则去掉前缀
local function applyLocalPrefix(text, on)
  text = stripLocalPrefix(text)
  if on then
    return "本地" .. text
  end
  return text
end

local function currentCharKey()
  local name = ""
  if type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    if ok and type(n) == "string" then name = n end
  end
  name = (name:match("^([^%-]+)") or name):gsub("%s+", "")
  if name == "" then return "unknown" end
  local realm = ""
  if type(GetNormalizedRealmName) == "function" then
    local ok, r = pcall(GetNormalizedRealmName)
    if ok and type(r) == "string" then realm = r end
  end
  if realm == "" and type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok and type(r) == "string" then realm = r end
  end
  realm = tostring(realm or ""):gsub("%s+", "")
  if realm ~= "" then
    return string.lower(name .. "-" .. realm)
  end
  return string.lower(name)
end

local BUILTIN_AD_WORDS = {
  "金团", "G团", "g团", "找老板", "老板来",
  "装备不分", "不分装备", "工资团", "包车", "躺尸",
}
-- 自定义正则默认示例（首次 / 空列表时写入，可移除）
local DEFAULT_AD_PATTERNS = {
  "躺尸",
  "老板",
  "[Gg]团",
}
local AD_PATTERNS_SEED_VER = 4

local function isLegacyDefaultAdPatterns(src)
  return src == ""
    or src == "装备.-不分"
    or src == "装备.-不分\n找老板\n[Gg]团"
    or src == "躺尸\n老板\n[Gg]团"
end

local cachedAdPatterns
local cachedAdPatternsSrc

local function ensureDb()
  WGADB = type(WGADB) == "table" and WGADB or {}
  WGADB.lfg = type(WGADB.lfg) == "table" and WGADB.lfg or {}
  WGADB.lfg.contacted = type(WGADB.lfg.contacted) == "table" and WGADB.lfg.contacted or {}
  WGADB.lfg.by_char = type(WGADB.lfg.by_char) == "table" and WGADB.lfg.by_char or {}
  WGADB.lfg.activities = type(WGADB.lfg.activities) == "table" and WGADB.lfg.activities or {}
  WGADB.lfg.activity_names = type(WGADB.lfg.activity_names) == "table" and WGADB.lfg.activity_names or {}
  WGADB.lfg.filter = type(WGADB.lfg.filter) == "table" and WGADB.lfg.filter or {}
  -- 「屏蔽广告」暂时停用：本客户端说明是 Kstring，读不到正文，关键词过滤无效。
  -- 先强制关闭，避免隐藏的设置继续在后台过滤；重新启用时再恢复读取 WGADB。
  WGADB.lfg.block_ads = false
  if type(WGADB.lfg.ad_patterns) ~= "string" then
    WGADB.lfg.ad_patterns = ""
  end
  -- 空列表 / 旧默认时写入示例（用户自改内容不覆盖）
  if WGADB.lfg.ad_patterns_seed_v ~= AD_PATTERNS_SEED_VER then
    WGADB.lfg.ad_patterns_seed_v = AD_PATTERNS_SEED_VER
    WGADB.lfg.ad_patterns_inited = true
    if isLegacyDefaultAdPatterns(WGADB.lfg.ad_patterns) then
      WGADB.lfg.ad_patterns = table.concat(DEFAULT_AD_PATTERNS, "\n")
    end
  end
  WGADB.lfg.blacklist = type(WGADB.lfg.blacklist) == "table" and WGADB.lfg.blacklist or {}
  if type(WGADB.lfg.skip_hours) ~= "number" then
    WGADB.lfg.skip_hours = 4
  end
  -- 自动刷新已移除，清掉旧存档残留
  WGADB.lfg.auto_refresh = nil
  WGADB.lfg.auto_refresh_minutes = nil
  if WGADB.lfg.filter_tab == "settings" then
    WGADB.lfg.filter_tab = "filter"
  end
  return WGADB.lfg
end

local function refreshAdPatternsCache(force)
  local db = ensureDb()
  local src = type(db.ad_patterns) == "string" and db.ad_patterns or ""
  if not force and cachedAdPatterns and cachedAdPatternsSrc == src then
    return cachedAdPatterns
  end
  local list = {}
  for line in (src .. "\n"):gmatch("(.-)\n") do
    local pat = (line:match("^%s*(.-)%s*$")) or ""
    if pat ~= "" then
      list[#list + 1] = pat
    end
  end
  cachedAdPatterns = list
  cachedAdPatternsSrc = src
  return list
end

local function setAdPatternsList(list)
  local lines = {}
  if type(list) == "table" then
    for _, pat in ipairs(list) do
      pat = tostring(pat or ""):match("^%s*(.-)%s*$") or ""
      if pat ~= "" then
        lines[#lines + 1] = pat
      end
    end
  end
  ensureDb().ad_patterns = table.concat(lines, "\n")
  refreshAdPatternsCache(true)
  return lines
end

local function addAdPattern(pat)
  pat = tostring(pat or ""):match("^%s*(.-)%s*$") or ""
  if pat == "" then return false, "empty" end
  local list = {}
  for _, p in ipairs(refreshAdPatternsCache()) do
    if p == pat then return false, "dup" end
    list[#list + 1] = p
  end
  list[#list + 1] = pat
  setAdPatternsList(list)
  return true
end

local function removeAdPattern(pat)
  pat = tostring(pat or ""):match("^%s*(.-)%s*$") or ""
  if pat == "" then return false end
  local list, hit = {}, false
  for _, p in ipairs(refreshAdPatternsCache()) do
    if p == pat and not hit then
      hit = true
    else
      list[#list + 1] = p
    end
  end
  if not hit then return false end
  setAdPatternsList(list)
  return true
end

local function blacklistAddedAt(v)
  if type(v) == "number" then return v end
  if v then return 0 end
  return nil
end

local function isBlacklisted(leader)
  local key = bareName(leader):lower()
  if key == "" then return false end
  local bl = ensureDb().blacklist
  return type(bl) == "table" and blacklistAddedAt(bl[key]) ~= nil
end

local function blacklistCount()
  local n = 0
  local bl = ensureDb().blacklist
  if type(bl) == "table" then
    for _, v in pairs(bl) do
      if blacklistAddedAt(v) ~= nil then n = n + 1 end
    end
  end
  return n
end

local function sortedBlacklistNames()
  local entries = {}
  local bl = ensureDb().blacklist
  if type(bl) == "table" then
    for k, v in pairs(bl) do
      local t = blacklistAddedAt(v)
      if t ~= nil and type(k) == "string" and k ~= "" then
        entries[#entries + 1] = { name = k, t = t }
      end
    end
  end
  table.sort(entries, function(a, b)
    if a.t ~= b.t then return a.t > b.t end
    return a.name < b.name
  end)
  local names = {}
  for i = 1, #entries do
    names[i] = entries[i].name
  end
  return names
end

local function addBlacklist(leader)
  local key = bareName(leader):lower()
  if key == "" then return false, "" end
  local now = (type(time) == "function" and time()) or 0
  ensureDb().blacklist[key] = now
  return true, key
end

local function removeBlacklist(name)
  local key = bareName(name):lower()
  if key == "" then return false, "" end
  local bl = ensureDb().blacklist
  if blacklistAddedAt(bl[key]) ~= nil then
    bl[key] = nil
    return true, key
  end
  return false, key
end

local function clearBlacklist()
  ensureDb().blacklist = {}
end

-- 临时跳过：按角色保存队长和到期时间。新函数都放这张表，避免再增加文件级 local。
local lfgSkip = {}

function lfgSkip.clampHours(v)
  local n = math.floor(tonumber(v) or 4)
  if n < 1 then n = 1 end
  if n > 72 then n = 72 end
  return n
end

function lfgSkip.hours()
  local n = lfgSkip.clampHours(ensureDb().skip_hours)
  ensureDb().skip_hours = n
  return n
end

function lfgSkip.setHours(v)
  local n = lfgSkip.clampHours(v)
  ensureDb().skip_hours = n
  return n
end

function lfgSkip.leaderKey(leader)
  local key = bareName(leader):lower()
  return key
end

function lfgSkip.store()
  local root = ensureDb()
  local key = currentCharKey()
  local c = root.by_char[key]
  if type(c) ~= "table" then
    c = {}
    root.by_char[key] = c
  end
  if type(c.skipped) ~= "table" then c.skipped = {} end
  return c.skipped
end

function lfgSkip.expireOf(v)
  if type(v) == "number" then return v end
  if type(v) == "table" then return tonumber(v.expire) end
  return nil
end

function lfgSkip.prune()
  local store = lfgSkip.store()
  local now = (type(time) == "function" and time()) or 0
  for key, v in pairs(store) do
    local exp = lfgSkip.expireOf(v)
    if type(key) ~= "string" or key == "" or not exp or exp <= now then
      store[key] = nil
    end
  end
  return store
end

function lfgSkip.isSkipped(leader)
  local key = lfgSkip.leaderKey(leader)
  if key == "" then return false end
  local store = lfgSkip.prune()
  return lfgSkip.expireOf(store[key]) ~= nil
end

function lfgSkip.add(leader)
  local key = lfgSkip.leaderKey(leader)
  if key == "" then return false, "" end
  local now = (type(time) == "function" and time()) or 0
  local name = bareName(leader)
  if name == "" then name = key end
  lfgSkip.store()[key] = {
    expire = now + lfgSkip.hours() * 3600,
    name = name,
  }
  return true, name
end

function lfgSkip.remove(name)
  local key = lfgSkip.leaderKey(name)
  if key == "" then return false, "" end
  local store = lfgSkip.store()
  if store[key] ~= nil then
    store[key] = nil
    return true, key
  end
  return false, key
end

function lfgSkip.clear()
  local root = ensureDb()
  local key = currentCharKey()
  local c = root.by_char[key]
  if type(c) == "table" then c.skipped = {} end
end

function lfgSkip.remainText(expire)
  local now = (type(time) == "function" and time()) or 0
  local left = math.max(0, (tonumber(expire) or 0) - now)
  local hours = math.floor(left / 3600)
  local mins = math.floor((left % 3600) / 60)
  if hours > 0 then
    return string.format("还剩 %d 小时 %d 分", hours, mins)
  end
  if mins > 0 then
    return string.format("还剩 %d 分", mins)
  end
  return "还剩不到 1 分"
end

function lfgSkip.list()
  local store = lfgSkip.prune()
  local entries = {}
  for key, v in pairs(store) do
    local exp = lfgSkip.expireOf(v)
    if exp then
      local name = key
      if type(v) == "table" and type(v.name) == "string" and v.name ~= "" then
        name = v.name
      end
      entries[#entries + 1] = { key = key, name = name, expire = exp }
    end
  end
  table.sort(entries, function(a, b)
    if a.expire ~= b.expire then return a.expire > b.expire end
    return a.name < b.name
  end)
  return entries
end

function lfgSkip.hintLine()
  return string.format(
    "右键点击跳过这支队伍，%d 小时内不再显示，可在设置-寻求组队配置时间",
    lfgSkip.hours()
  )
end

function lfgSkip.skipRow(row, p)
  if not row or row.selfParty == 1 then return end
  local leader = row.leader
  if type(leader) ~= "string" or leader == "" then
    print("|cffff6666WGA|r 无法跳过：队长名为空")
    return
  end
  local ok, name = lfgSkip.add(leader)
  if not ok then
    print("|cffff6666WGA|r 无法跳过：队长名为空")
    return
  end
  print("|cff33ff99WGA|r 已跳过 " .. tostring(name) .. "，" .. tostring(lfgSkip.hours()) .. " 小时内不再显示")
  if p and p.filterPanel and p.filterPanel.refreshSkipList then
    p.filterPanel.refreshSkipList()
  end
  if p and paintResults then paintResults(p, { immediate = true }) end
end

function WGA.GetLfgSkipHours()
  return lfgSkip.hours()
end

function WGA.SetLfgSkipHours(hours)
  return lfgSkip.setHours(hours)
end

--- 原生「举报广告」：预填理由并跳过对话框（与预组队右键菜单一致）
local function reportAdViaNativeFrame(rid, leader)
  if type(ReportInfo) ~= "table" or type(ReportFrame) ~= "table" then
    error("当前客户端无举报广告入口")
  end
  ReportFrame:Hide()
  local info = ReportInfo:CreateReportInfoFromType(Enum.ReportType.GroupFinderPosting)
  info:SetGroupFinderSearchResultID(rid)
  ReportFrame:SetMinorCategoryFlag(Enum.ReportMinorCategory.Advertisement, true)
  ReportFrame:SetMajorType(Enum.ReportMajorCategory.InappropriateCommunication)
  ReportFrame:InitiateReport(info, leader, nil, nil, true)
end

--- 举报广告：提交后不弹理由框；是否写本地黑名单由调用方决定
local function reportListingAd(rid, leader)
  if not rid then return false, "无 resultID" end
  if type(C_LFGList) == "table" and type(C_LFGList.ReportGroupAsAdvertisement) == "function" then
    local ok, err = pcall(C_LFGList.ReportGroupAsAdvertisement, rid)
    if ok then return true end
    local ok2, err2 = pcall(reportAdViaNativeFrame, rid, leader)
    if ok2 then return true end
    return false, tostring(err) .. " / " .. tostring(err2)
  end
  local ok, err = pcall(reportAdViaNativeFrame, rid, leader)
  if ok then return true end
  return false, tostring(err)
end

local function matchesAdFilter(row)
  local blob = ""
  if rowShownText then
    blob = rowShownText(row) or ""
  end
  if type(blob) ~= "string" or blob == "" then
    blob = tostring((row and row.leader) or "")
  end
  for _, word in ipairs(BUILTIN_AD_WORDS) do
    if blob:find(word, 1, true) then
      return true
    end
  end
  for _, pat in ipairs(refreshAdPatternsCache()) do
    local ok, found = pcall(string.find, blob, pat)
    if ok and found then
      return true
    end
  end
  return false
end

local function rowPassesAllFilters(row)
  if row.selfParty == 1 then return true end
  if isBlacklisted(row.leader) then return false end
  if lfgSkip.isSkipped(row.leader) then return false end
  -- 广告关键词过滤暂时停用（说明是 Kstring，读不到正文）；广告改用行内「举报」
  return rowPassesAdvancedFilter(row)
end

-- 密语模板 / 本地 / 职责：按角色分开存
local function ensureWhisperDb()
  local root = ensureDb()
  local key = currentCharKey()
  local c = root.by_char[key]
  if type(c) ~= "table" then
    c = {}
    -- 账号级旧字段迁入当前角色（仅首次）
    if type(root.whisper_template) == "string" and root.whisper_template ~= "" then
      c.whisper_template = root.whisper_template
    end
    if root.whisper_local ~= nil then
      c.whisper_local = root.whisper_local and true or false
    end
    if type(root.whisper_duties) == "table" then
      local duties = {}
      for k, v in pairs(root.whisper_duties) do
        if type(k) == "string" and v then
          duties[k] = true
        elseif type(v) == "string" then
          duties[v] = true
        end
      end
      c.whisper_duties = duties
    end
    root.by_char[key] = c
  end
  local tpl = c.whisper_template
  if type(tpl) ~= "string" or tpl == "" or LEGACY_WHISPER_TEMPLATES[tpl] then
    c.whisper_template = DEFAULT_WHISPER_TEMPLATE
  end
  if c.whisper_local == nil then
    c.whisper_local = false
  else
    c.whisper_local = c.whisper_local and true or false
  end
  c.whisper_duties = type(c.whisper_duties) == "table" and c.whisper_duties or {}
  return c
end

local picksLoaded = false

local function saveLfgPicks()
  local db = ensureDb()
  db.category_id = selectedCategoryId
  db.level_only = levelOnly and true or false
  db.filter_open = filterOpen and true or false
  db.auto_accept_invite = autoAcceptInvite and true or false
  if db.filter_tab ~= "filter" and db.filter_tab ~= "blacklist" and db.filter_tab ~= "skip" then
    db.filter_tab = "filter"
  end
  local acts, names = {}, {}
  for id, on in pairs(selectedActivities) do
    if on then
      local key = tostring(id)
      acts[key] = true
      local nm = selectedActivityNames[id]
      if type(nm) == "string" and nm ~= "" then
        names[key] = nm
      end
    end
  end
  db.activities = acts
  db.activity_names = names
  local function countOf(v)
    if type(v) == "boolean" then return v and 1 or 0 end
    local n = math.floor(tonumber(v) or 0)
    if n < 0 then n = 0 end
    if n > 99 then n = 99 end
    return n
  end
  local excl = {}
  if type(lfgFilter.excludeClasses) == "table" then
    for file, on in pairs(lfgFilter.excludeClasses) do
      local n = countOf(on)
      if n > 0 then excl[tostring(file)] = n end
    end
  end
  db.filter = {
    sort = lfgFilter.sort or "members_desc",
    needTank = countOf(lfgFilter.needTank) > 0 and 1 or 0,
    needHealer = countOf(lfgFilter.needHealer) > 0 and 1 or 0,
    needDps = countOf(lfgFilter.needDps) > 0 and 1 or 0,
    hasTank = countOf(lfgFilter.hasTank) > 0 and 1 or 0,
    hasHealer = countOf(lfgFilter.hasHealer) > 0 and 1 or 0,
    excludeClasses = excl,
    minMemberLevel = tonumber(lfgFilter.minMemberLevel) or 0,
    maxMemberLevel = tonumber(lfgFilter.maxMemberLevel) or 0,
    minMembers = tonumber(lfgFilter.minMembers) or 0,
    maxMembers = tonumber(lfgFilter.maxMembers) or 0,
    exactMatch = lfgFilter.exactMatch and true or false,
    localMembers = lfgFilter.localMembers and true or false,
  }
  -- 广告过滤 / 黑名单（账号级）
  db.block_ads = db.block_ads and true or false
  if type(db.ad_patterns) ~= "string" then
    db.ad_patterns = ""
  end
  local bl = {}
  if type(db.blacklist) == "table" then
    for k, v in pairs(db.blacklist) do
      if type(k) == "string" and k ~= "" then
        local t = blacklistAddedAt(v)
        if t ~= nil then
          bl[bareName(k):lower()] = t
        end
      end
    end
  end
  db.blacklist = bl
  refreshAdPatternsCache(true)
  -- 密语设置按角色存
  local wdb = ensureWhisperDb()
  wdb.whisper_local = wdb.whisper_local and true or false
  local duties = {}
  if type(wdb.whisper_duties) == "table" then
    for k, v in pairs(wdb.whisper_duties) do
      if type(k) == "string" and v then
        duties[k] = true
      elseif type(v) == "string" then
        duties[v] = true
      end
    end
  end
  wdb.whisper_duties = duties
end

local function loadLfgPicks()
  if picksLoaded then return end
  picksLoaded = true
  local db = ensureDb()
  if db.category_id ~= nil then
    selectedCategoryId = tonumber(db.category_id) or db.category_id
  end
  if db.level_only ~= nil then
    levelOnly = db.level_only and true or false
  end
  if db.filter_open ~= nil then
    filterOpen = db.filter_open and true or false
  end
  if db.auto_accept_invite ~= nil then
    autoAcceptInvite = db.auto_accept_invite and true or false
  end
  selectedActivities = {}
  selectedActivityNames = {}
  if type(db.activities) == "table" then
    local nameMap = type(db.activity_names) == "table" and db.activity_names or {}
    for k, v in pairs(db.activities) do
      if v then
        local id = tonumber(k) or k
        selectedActivities[id] = true
        local nm = nameMap[k] or nameMap[tostring(id)] or nameMap[id]
        if type(nm) == "string" and nm ~= "" then
          selectedActivityNames[id] = nm
        end
      end
    end
  end
  local f = db.filter
  -- 仅当确有保存过的筛选项时才覆盖内存默认值
  if type(f) == "table" and (f.sort ~= nil or f.needTank ~= nil or f.excludeClasses ~= nil or f.minMemberLevel ~= nil or f.minMembers ~= nil or f.exactMatch ~= nil or f.localMembers ~= nil) then
    if type(f.sort) == "string" and f.sort ~= "" then
      lfgFilter.sort = f.sort
    end
    -- 旧存档里的 true/false 也按 1/0 读，兼容职责人数阈值
    local function countOf(v)
      if type(v) == "boolean" then return v and 1 or 0 end
      local n = math.floor(tonumber(v) or 0)
      if n < 0 then n = 0 end
      if n > 99 then n = 99 end
      return n
    end
    local function onOff(v)
      return countOf(v) > 0 and 1 or 0
    end
    if f.needTank ~= nil then lfgFilter.needTank = onOff(f.needTank) end
    if f.needHealer ~= nil then lfgFilter.needHealer = onOff(f.needHealer) end
    if f.needDps ~= nil then lfgFilter.needDps = onOff(f.needDps) end
    if f.hasTank ~= nil then lfgFilter.hasTank = onOff(f.hasTank) end
    if f.hasHealer ~= nil then lfgFilter.hasHealer = onOff(f.hasHealer) end
    if type(f.excludeClasses) == "table" then
      lfgFilter.excludeClasses = {}
      for file, on in pairs(f.excludeClasses) do
        local n = countOf(on)
        if n > 0 then lfgFilter.excludeClasses[tostring(file)] = n end
      end
    end
    if f.minMemberLevel ~= nil then
      lfgFilter.minMemberLevel = math.max(0, math.floor(tonumber(f.minMemberLevel) or 0))
    end
    if f.maxMemberLevel ~= nil then
      lfgFilter.maxMemberLevel = math.max(0, math.floor(tonumber(f.maxMemberLevel) or 0))
    end
    if f.minMembers ~= nil then
      lfgFilter.minMembers = math.max(0, math.floor(tonumber(f.minMembers) or 0))
    end
    if f.maxMembers ~= nil then
      lfgFilter.maxMembers = math.max(0, math.floor(tonumber(f.maxMembers) or 0))
    end
    if f.exactMatch ~= nil then
      lfgFilter.exactMatch = f.exactMatch and true or false
    end
    if f.localMembers ~= nil then
      lfgFilter.localMembers = f.localMembers and true or false
    end
  end
  ensureWhisperDb()
end

local function syncFilterPanelUI(fp)
  if not fp then return end
  if fp.sortButtons then
    for id, b in pairs(fp.sortButtons) do
      if b.SetSelected then b:SetSelected(id == lfgFilter.sort) end
    end
  end
  if fp.roleDropdown and fp.roleDropdown.Refresh then fp.roleDropdown:Refresh() end
  if fp.classDropdown and fp.classDropdown.Refresh then fp.classDropdown:Refresh() end
  if fp.localLeaderCheck and fp.localLeaderCheck.SetChecked then
    fp.localLeaderCheck:SetChecked(lfgFilter.localMembers and true or false)
  end
  if fp.dutyButtons then
    local duties = ensureWhisperDb().whisper_duties
    for label, b in pairs(fp.dutyButtons) do
      if b.SetSelected then
        b:SetSelected(type(duties) == "table" and duties[label] and true or false)
      end
    end
  end
  if fp.localCheck and fp.localCheck.SetChecked then
    fp.localCheck:SetChecked(ensureWhisperDb().whisper_local and true or false)
  end
  if fp.whisperBox then
    local wdb = ensureWhisperDb()
    local tpl = wdb.whisper_template
    if type(tpl) ~= "string" or tpl == "" then tpl = DEFAULT_WHISPER_TEMPLATE end
    tpl = applyLocalPrefix(tpl, wdb.whisper_local)
    wdb.whisper_template = tpl
    fp.whisperBox:SetText(tpl)
  end
  if fp.minLevelBox then
    local v = tonumber(lfgFilter.minMemberLevel) or 0
    fp.minLevelBox:SetText(v > 0 and tostring(v) or "")
  end
  if fp.maxLevelBox then
    local v = tonumber(lfgFilter.maxMemberLevel) or 0
    fp.maxLevelBox:SetText(v > 0 and tostring(v) or "")
  end
  if fp.minMembersBox then
    local v = tonumber(lfgFilter.minMembers) or 0
    fp.minMembersBox:SetText(v > 0 and tostring(v) or "")
  end
  if fp.maxMembersBox then
    local v = tonumber(lfgFilter.maxMembers) or 0
    fp.maxMembersBox:SetText(v > 0 and tostring(v) or "")
  end
  if fp.blockAdsCheck and fp.blockAdsCheck.SetChecked then
    fp.blockAdsCheck:SetChecked(ensureDb().block_ads and true or false)
  end
  if fp.refreshAdPatternsList then
    fp.refreshAdPatternsList()
  end
  if fp.refreshBlacklistList then
    fp.refreshBlacklistList()
  elseif fp.blacklistCount then
    fp.blacklistCount:SetText("黑名单 " .. tostring(blacklistCount()) .. " 人")
  end
  if fp.refreshSkipList then
    fp.refreshSkipList()
  end
end

-- 密语用的个人职责（按职业；可多选）
local WHISPER_DUTY_BY_CLASS = {
  WARRIOR = { "防战", "怒战", "武器" },
  PALADIN = { "防骑", "奶骑", "惩戒" },
  HUNTER = { "射击", "生存", "兽王" },
  ROGUE = { "战斗", "敏锐", "刺杀" },
  PRIEST = { "神牧", "暗牧" },
  SHAMAN = { "奶萨", "增强", "元素" },
  MAGE = { "火法", "冰法", "奥法" },
  WARLOCK = { "恶术", "毁术", "痛术" },
  DRUID = { "熊T", "猫德", "奶德", "鸟德" },
}

local function myClassFile()
  if type(UnitClass) ~= "function" then return nil end
  local ok, _, file = pcall(UnitClass, "player")
  if ok and type(file) == "string" and file ~= "" then return file end
  return nil
end

local function whisperDutyOptions()
  local file = myClassFile()
  if file and WHISPER_DUTY_BY_CLASS[file] then
    return WHISPER_DUTY_BY_CLASS[file]
  end
  return {}
end

local function selectedWhisperDuties()
  local selected = ensureWhisperDb().whisper_duties
  local set = {}
  if type(selected) == "table" then
    for k, v in pairs(selected) do
      if type(k) == "string" and v then
        set[k] = true
      elseif type(v) == "string" then
        set[v] = true
      end
    end
  end
  local out = {}
  for _, label in ipairs(whisperDutyOptions()) do
    if set[label] then out[#out + 1] = label end
  end
  return out
end

local function setWhisperDuty(label, on)
  local wdb = ensureWhisperDb()
  wdb.whisper_duties[label] = on and true or nil
end

local function apiReady()
  return type(C_LFGList) == "table"
    and type(C_LFGList.Search) == "function"
    and type(C_LFGList.GetFilteredSearchResults) == "function"
end

-- 原生 Browse 悬停提示没做判空：C_LFGList.GetSearchResultInfo(resultID) 返回 nil 时
-- 会直接索引 searchResultInfo 报错。WGA 自己发起搜索会顶掉当前搜索结果，
-- 系统寻求组队窗口里残留的旧行仍带着旧 resultID，鼠标移上去就必报。
-- 只包一层：resultID 已失效就安静收起提示框，有效时原样调用原生实现。
local browseTooltipGuarded = false
local function guardBlizzardBrowseTooltip()
  if browseTooltipGuarded then return end
  local orig = LFGBrowseSearchEntryTooltip_UpdateAndShow
  if type(orig) ~= "function" then return end
  browseTooltipGuarded = true
  LFGBrowseSearchEntryTooltip_UpdateAndShow = function(self, resultID)
    local valid = false
    if resultID ~= nil and type(C_LFGList) == "table" then
      if type(C_LFGList.HasSearchResultInfo) == "function" then
        local ok, has = pcall(function()
          return C_LFGList.HasSearchResultInfo(resultID) and true or false
        end)
        valid = ok and has == true
      elseif type(C_LFGList.GetSearchResultInfo) == "function" then
        local ok, info = pcall(C_LFGList.GetSearchResultInfo, resultID)
        valid = ok and type(info) == "table"
      end
    end
    if not valid then
      if self and self.Hide then pcall(self.Hide, self) end
      return
    end
    return orig(self, resultID)
  end
end

local function loadGroupFinder()
  if type(C_AddOns) == "table" and C_AddOns.LoadAddOn then
    pcall(C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
  elseif LoadAddOn then
    pcall(LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
  end
  guardBlizzardBrowseTooltip()
end

local function openSystemListing()
  loadGroupFinder()
  if type(LFGParentFrame_ShowListing) == "function" then
    pcall(LFGParentFrame_ShowListing)
    return true
  end
  if type(LFGListingFrame) == "table" and LFGListingFrame.Show then
    if type(ShowUIPanel) == "function" and LFGParentFrame then
      pcall(ShowUIPanel, LFGParentFrame)
    end
    pcall(function() LFGListingFrame:Show() end)
    if LFGBrowseFrame and LFGBrowseFrame.Hide then pcall(function() LFGBrowseFrame:Hide() end) end
    return true
  end
  if type(ToggleLFGParentFrame) == "function" then
    pcall(ToggleLFGParentFrame)
    return true
  end
  if type(PVEFrame_ToggleFrame) == "function" then
    pcall(PVEFrame_ToggleFrame, "GroupFinderFrame")
    return true
  end
  return false
end

local function listCategories()
  local out = {}
  if not apiReady() or type(C_LFGList.GetAvailableCategories) ~= "function" then
    return out
  end
  local cats = C_LFGList.GetAvailableCategories()
  if type(cats) ~= "table" then return out end
  for _, id in ipairs(cats) do
    local name = tostring(id)
    if type(C_LFGList.GetLfgCategoryInfo) == "function" then
      local info = C_LFGList.GetLfgCategoryInfo(id)
      if type(info) == "table" and info.name and info.name ~= "" then
        name = tostring(info.name)
      end
    end
    out[#out + 1] = { id = id, name = name }
  end
  table.sort(out, function(a, b) return (a.id or 0) < (b.id or 0) end)
  return out
end

local function activityNameById(id)
  local label = tostring(id or "")
  if type(C_LFGList.GetActivityInfoTable) == "function" then
    local info = C_LFGList.GetActivityInfoTable(id)
    if type(info) == "table" then
      label = info.fullName or info.shortName or label
    end
  elseif type(C_LFGList.GetActivityFullName) == "function" then
    local full = C_LFGList.GetActivityFullName(id)
    if full and full ~= "" then label = full end
  end
  return label
end

local function activityNamesList(activityIDs)
  local names = {}
  if type(activityIDs) ~= "table" then return names end
  for i = 1, #activityIDs do
    local label = activityNameById(activityIDs[i])
    if label and label ~= "" then
      names[#names + 1] = label
    end
  end
  return names
end

-- 列表行用：最多 3 个，其余缩写
local function activityLabel(activityIDs)
  if type(activityIDs) ~= "table" or #activityIDs == 0 then return "自定义" end
  local names = activityNamesList(activityIDs)
  if #names == 0 then return "自定义" end
  if #names <= 3 then
    return table.concat(names, " / ")
  end
  return table.concat({ names[1], names[2], names[3] }, " / ") .. " +" .. tostring(#names - 3)
end

-- 提示框用：全部地下城名
local function activityLabelFull(activityIDs)
  local names = activityNamesList(activityIDs)
  if #names == 0 then return "自定义" end
  return table.concat(names, " / ")
end

local function playstyleLabel(result)
  if not result then return "" end
  local gp = result.generalPlaystyle
  if gp ~= nil and PLAYSTYLE[tonumber(gp) or gp] then
    return PLAYSTYLE[tonumber(gp) or gp]
  end
  local p = result.playstyle
  if p ~= nil and PLAYSTYLE[tonumber(p) or p] then
    return PLAYSTYLE[tonumber(p) or p]
  end
  return ""
end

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

--- 只返回插件能搜索的普通字符串。说明经常是 secret，读出来也不能 :find
local function publicString(v)
  if v == nil or isSecret(v) then return "" end
  local ok, s = pcall(tostring, v)
  if not ok or isSecret(s) or type(s) ~= "string" or s == "" then return "" end
  return s
end

--- 把已经画到字体上的文字取成普通字符串，供本地过滤
local function plainText(v)
  return publicString(v)
end

local function revealListing(rid, info)
  if not rid or type(info) ~= "table" then return info end
  if info.censored and type(C_LFGList.RevealCensoredSearchResult) == "function" then
    pcall(C_LFGList.RevealCensoredSearchResult, rid)
    local ok, info2 = pcall(C_LFGList.GetSearchResultInfo, rid)
    if ok and type(info2) == "table" then return info2 end
  end
  return info
end

local function listingNameComment(rid, info)
  info = revealListing(rid, info)
  local name = plainText(info and info.name)
  local comment = plainText(info and info.comment)
  return name, comment, info
end

local function safeComment(result, rid)
  if not result then return "" end
  local name, comment = listingNameComment(rid, result)
  if comment == "" then comment = name end
  if comment == "" then return "" end
  if #comment > 80 then return comment:sub(1, 80) .. "…" end
  return comment
end

-- 提示框用：完整说明，不截断（标题名 + 说明都保留）
local function fullComment(result, rid)
  if not result then return "" end
  local name, comment = listingNameComment(rid, result)
  if name ~= "" and comment ~= "" and name ~= comment then
    return name .. "\n" .. comment
  end
  if comment ~= "" then return comment end
  if name ~= "" then return name end
  return ""
end

--- 与列表上实际画出的文字一致，只在这份明文里过滤
rowShownText = function(row)
  if not row then return "" end
  local info = revealListing(row.id, row.info)
  if info then row.info = info end
  local name, comment = listingNameComment(row.id, info)
  local parts = {
    activityLabel(info and info.activityIDs),
    tostring(row.leader or ""),
    playstyleLabel(info),
    name,
    comment,
    publicString(info and info.voiceChat),
  }
  if type(info and info.activityIDs) == "table" then
    for i = 1, math.min(8, #info.activityIDs) do
      local id = info.activityIDs[i]
      if type(C_LFGList.GetActivityInfoTable) == "function" then
        local ainfo = C_LFGList.GetActivityInfoTable(id)
        if type(ainfo) == "table" then
          if ainfo.fullName and ainfo.fullName ~= "" then parts[#parts + 1] = tostring(ainfo.fullName) end
          if ainfo.shortName and ainfo.shortName ~= "" then parts[#parts + 1] = tostring(ainfo.shortName) end
        end
      end
      if type(C_LFGList.GetActivityFullName) == "function" then
        local full = C_LFGList.GetActivityFullName(id)
        local s = publicString(full)
        if s ~= "" then parts[#parts + 1] = s end
      end
    end
  end
  local members = collectListingMembers and collectListingMembers(row.id, info) or {}
  for _, m in ipairs(members) do
    local nm = m.namePlain or publicString(m.name)
    if nm ~= "" then parts[#parts + 1] = nm end
    local cls = m.classPlain or publicString(m.class)
    if cls ~= "" then parts[#parts + 1] = cls end
    if m.level then parts[#parts + 1] = tostring(m.level) end
  end
  local blob = table.concat(parts, " ")
  row._shown = blob
  return blob
end

local function guildNameSet()
  local set = {}
  if type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" then
    return set
  end
  local n = GetNumGuildMembers() or 0
  for i = 1, n do
    local name = GetGuildRosterInfo(i)
    local key = bareName(name):lower()
    if key ~= "" then set[key] = true end
  end
  return set
end

local function myClassRoleLevel()
  local class = UnitClass and select(1, UnitClass("player")) or ""
  local level = UnitLevel and UnitLevel("player") or 0
  local role = "输出"
  if type(UnitGroupRolesAssigned) == "function" then
    local r = UnitGroupRolesAssigned("player")
    if r == "TANK" then role = "坦克"
    elseif r == "HEALER" then role = "治疗"
    elseif r == "DAMAGER" then role = "输出"
    end
  end
  if GetSpecializationRoleByID and GetSpecialization and GetSpecializationInfo then
    local ok, specIndex = pcall(GetSpecialization)
    if ok and specIndex then
      local id = select(1, GetSpecializationInfo(specIndex))
      if id and GetSpecializationRoleByID then
        local rr = GetSpecializationRoleByID(id)
        if rr == "TANK" then role = "坦克"
        elseif rr == "HEALER" then role = "治疗"
        elseif rr == "DAMAGER" then role = "输出"
        end
      end
    end
  end
  return class, role, level
end

local function myItemLevel()
  local function oneDecimal(v)
    local n = tonumber(v)
    if not n or n <= 0 then return nil end
    n = tonumber(string.format("%.1f", n))
    if not n then return nil end
    if math.floor(n) == n then return math.floor(n) end
    return n
  end
  if type(GetAverageItemLevel) == "function" then
    local ok, overall, equipped = pcall(GetAverageItemLevel)
    if ok then
      -- 第二个返回值是当前穿戴装等；客户端没给时才退回综合装等
      local il = oneDecimal(equipped)
      if not il and equipped == nil then il = oneDecimal(overall) end
      if il then return il end
    end
  end
  if type(WGADB) == "table" and type(WGADB.characters) == "table" then
    local me = UnitName and UnitName("player")
    if me then
      for _, c in pairs(WGADB.characters) do
        if type(c) == "table" and bareName(c.name or ""):lower() == bareName(me):lower() then
          local il = oneDecimal(c.item_level or c.ilvl)
          if il then return il end
        end
      end
    end
  end
  return 0
end

local function partyRoleCounts()
  local tank, heal, dps, total = 0, 0, 0, 0
  local function addUnit(unit)
    if not UnitExists or not UnitExists(unit) then return end
    total = total + 1
    local role
    if type(UnitGroupRolesAssigned) == "function" then
      role = UnitGroupRolesAssigned(unit)
    end
    if role == "TANK" then tank = tank + 1
    elseif role == "HEALER" then heal = heal + 1
    else dps = dps + 1
    end
  end
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do addUnit("raid" .. i) end
  elseif IsInGroup and IsInGroup() then
    addUnit("player")
    for i = 1, 4 do addUnit("party" .. i) end
  else
    addUnit("player")
  end
  return tank, heal, dps, total
end

-- 密语申请时刻落库（db.contacted）；判断是否仍在有效期统一走 appliedAt 的可配置窗口
local function markContacted(leaderName)
  local db = ensureDb()
  local key = bareName(leaderName):lower()
  if key == "" then return end
  db.contacted[key] = time()
end

local function buildWhisper(result)
  local wdb = ensureWhisperDb()
  local class, role, level = myClassRoleLevel()
  level = tonumber(level) or 0
  class = tostring(class or "")
  -- 密语文本始终以输入框模板为准；个人职责只通过 {duty} 占位符代入，
  -- 不再像旧版那样「有职责就整段覆盖用户文本」
  local duties = selectedWhisperDuties()
  local tpl = wdb.whisper_template
  if type(tpl) ~= "string" or tpl == "" then
    tpl = DEFAULT_WHISPER_TEMPLATE
  end
  tpl = applyLocalPrefix(tpl, wdb.whisper_local)
  local activity = activityLabel(result and result.activityIDs)
  local map = {
    class = class,
    duty = table.concat(duties, " "),
    role = role,
    level = tostring(level),
    activity = activity,
    ilvl = tostring(myItemLevel()),
  }
  local msg = tpl:gsub("{(%w+)}", function(k)
    return map[k] or ""
  end)
  -- 空占位符会留下连续空格；只压缩空格/制表符和行首行尾，保留用户自己敲的换行
  msg = msg:gsub("[ \t]+", " ")
  msg = msg:gsub("[ \t]*\n[ \t]*", "\n")
  msg = msg:gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "" then
    msg = class ~= "" and (class .. " " .. tostring(level) .. "级.") or (tostring(level) .. "级.")
  end
  return msg
end

local function nameKey(v)
  local s = publicString(v)
  if s == "" then
    local ok, t = pcall(tostring, v)
    s = (ok and t) or ""
  end
  return bareName(s):lower()
end

-- 「申请过」的有效窗口：设置 → 寻求组队 可调（分钟），默认 10 分钟。
-- 列表行变色与自动接受都只读这一个值，改完立即生效
local DEFAULT_APPLY_WINDOW_MIN = 10

local function clampApplyWindowMin(v)
  local n = math.floor(tonumber(v) or DEFAULT_APPLY_WINDOW_MIN)
  if n < 1 then n = 1 end
  if n > 120 then n = 120 end
  return n
end

local function applyWindowSeconds()
  return clampApplyWindowMin(ensureDb().apply_window_minutes) * 60
end

function WGA.GetLfgApplyWindowMinutes()
  return clampApplyWindowMin(ensureDb().apply_window_minutes)
end

function WGA.SetLfgApplyWindowMinutes(minutes)
  local n = clampApplyWindowMin(minutes)
  ensureDb().apply_window_minutes = n
  -- 立即生效：在期面板重画一次，「已密语」行按新窗口复算
  if lfgPanel and lfgPanel:IsShown() and paintResults then
    paintResults(lfgPanel, { immediate = true })
  end
  return n
end

-- 本次登录内密语过的队长（只记内存，不落库）：值 = 密语时刻
local whisperedLeaders = {}

-- 队长名可能是 secret value：只取 publicString 的成功结果做键，读不到就不记不染色
local function whisperedKey(leaderName)
  return bareName(publicString(leaderName)):lower()
end

--- 申请时刻：本次登录密语过、或落库的 db.contacted 里记过；超出窗口返回 nil
local function appliedAt(leaderName)
  local key = whisperedKey(leaderName)
  if key == "" then return nil end
  local now = time()
  local window = applyWindowSeconds()
  local last = whisperedLeaders[key]
  if type(last) == "number" then
    if now - last < window then return last end
    return nil
  end
  local t = tonumber(ensureDb().contacted[key]) or 0
  if t > 0 and (now - t) < window then return t end
  return nil
end

local function isWhispered(leaderName)
  return appliedAt(leaderName) ~= nil
end

local function markWhispered(leaderName)
  local key = whisperedKey(leaderName)
  if key == "" then return end
  whisperedLeaders[key] = time()
end

-- 邀请确认框：自动接受「本人申请过」的队长发来的邀请 + 把邀请框抬到 WGA 之上。
-- WGA 主窗是 DIALOG + Toplevel，会把暴雪的入队确认框压到后面；原生 StaticPopup（PARTY_INVITE）
-- 与 Group Finder 的 LFGInvitePopup 都要抬层，页面开着时才看得见、点得到。
-- 本文件已贴着 Lua 5.1 的 200 局部变量上限，这里统一收进一个表，只占一个 local。
local inviteGate = { strata = "FULLSCREEN_DIALOG", level = 800 }

function inviteGate.raiseFrame(f)
  if type(f) ~= "table" or not f.SetFrameStrata then return end
  pcall(f.SetFrameStrata, f, inviteGate.strata)
  if f.SetFrameLevel then pcall(f.SetFrameLevel, f, inviteGate.level) end
end

function inviteGate.hidePopups()
  if type(StaticPopup_Hide) == "function" then pcall(StaticPopup_Hide, "PARTY_INVITE") end
  local f = _G.LFGInvitePopup
  if f and f.IsShown and f:IsShown() and type(StaticPopupSpecial_Hide) == "function" then
    pcall(StaticPopupSpecial_Hide, f)
  end
end

function inviteGate.visible(which)
  if type(StaticPopup_FindVisible) ~= "function" then return nil end
  local ok, dlg = pcall(StaticPopup_FindVisible, which)
  return (ok and dlg) or nil
end

function inviteGate.raiseAll()
  local f = _G.LFGInvitePopup
  if f and f.IsShown and f:IsShown() then inviteGate.raiseFrame(f) end
  for _, which in ipairs({ "PARTY_INVITE", "PARTY_INVITE_X" }) do
    inviteGate.raiseFrame(inviteGate.visible(which))
  end
end

-- Group Finder 的邀请框是 StaticPopupSpecial 且按需加载：弹出前拿不到句柄，
-- 所以在显示接口上挂一层，之后每次弹出（StaticPopupSpecial_Show / OnShow / 事件后重试）都会抬层
function inviteGate.hook()
  if inviteGate.hooked then return end
  inviteGate.hooked = true
  local f = _G.LFGInvitePopup
  if f and f.HookScript then
    pcall(f.HookScript, f, "OnShow", function(self) inviteGate.raiseFrame(self) end)
  end
  if type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, "StaticPopupSpecial_Show", function(frame) inviteGate.raiseFrame(frame) end)
    pcall(hooksecurefunc, "StaticPopup_Show", function(which)
      if type(which) ~= "string" or which:find("PARTY_INVITE", 1, true) ~= 1 then return end
      inviteGate.raiseFrame(inviteGate.visible(which))
    end)
  end
end

-- 「申请过」= 密语申请窗口内联系过该队长（与列表行变色同一份判断，窗口可在设置里调）
function inviteGate.hasAppliedTo(leaderName)
  return appliedAt(leaderName) ~= nil
end

function inviteGate.tryAutoAccept(inviter)
  if not autoAcceptInvite then return false end
  if not inviteGate.hasAppliedTo(inviter) then return false end
  -- 已在队伍里 / 战斗中交给玩家自己处理，避免顶掉现有队伍或失败后弹框消失
  if IsInGroup and IsInGroup() then return false end
  if InCombatLockdown and InCombatLockdown() then return false end
  if type(AcceptGroup) ~= "function" then return false end
  if not pcall(AcceptGroup) then return false end
  inviteGate.hidePopups()
  if C_Timer and C_Timer.After then C_Timer.After(0, inviteGate.hidePopups) end
  local who = publicString(inviter)
  print("|cff33ff99WGA|r 已自动接受" .. (who ~= "" and (" " .. who) or "") .. " 的组队邀请")
  -- 等同手动关闭：直接隐藏 WGA 主窗（触发它自己的 OnHide：存尺寸、收菜单）；
  -- 不走 HideLfgPanel，寻求组队页状态原样保留，重开窗口即恢复
  local main = _G.WGAActivityFrame
  if main and main.IsShown and main:IsShown() then pcall(main.Hide, main) end
  return true
end

function inviteGate.bind()
  if inviteGate.watcher then return end
  local watcher = CreateFrame("Frame")
  inviteGate.watcher = watcher
  watcher:RegisterEvent("PARTY_INVITE_REQUEST")
  watcher:RegisterEvent("ADDON_LOADED")
  watcher:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
      if type(arg1) == "string" and arg1:find("Blizzard_GroupFinder", 1, true) then
        inviteGate.hook()
        inviteGate.raiseAll()
      end
      return
    end
    if event ~= "PARTY_INVITE_REQUEST" then return end
    inviteGate.hook()
    loadLfgPicks()
    -- 弹框通常比事件晚一帧出现，自动接受之外都再抬一次，保证不被 WGA 挡住
    if not inviteGate.tryAutoAccept(arg1) then
      inviteGate.raiseAll()
      if C_Timer and C_Timer.After then C_Timer.After(0, inviteGate.raiseAll) end
    end
  end)
end
inviteGate.bind()

local function isSelfListing(info, rid)
  if type(info) ~= "table" then return false end
  if info.hasSelf then return true end
  local me = UnitName and UnitName("player")
  local meKey = nameKey(me)
  if meKey == "" then return false end
  if info.leaderName and nameKey(info.leaderName) == meKey then return true end
  local n = tonumber(info.numMembers) or 0
  if n < 1 then n = 1 end
  if n > 40 then n = 40 end
  if type(C_LFGList.GetSearchResultPlayerInfo) == "function" then
    for i = 1, n do
      local ok, pi = pcall(C_LFGList.GetSearchResultPlayerInfo, rid, i)
      if ok and type(pi) == "table" and pi.name and nameKey(pi.name) == meKey then
        return true
      end
    end
  end
  return false
end

local function collectResults()
  local rows = {}
  if not apiReady() then return rows, 0 end
  local total, ids = 0, {}
  if type(C_LFGList.GetFilteredSearchResults) == "function" then
    total, ids = C_LFGList.GetFilteredSearchResults()
  elseif type(C_LFGList.GetSearchResults) == "function" then
    total, ids = C_LFGList.GetSearchResults()
  end
  ids = type(ids) == "table" and ids or {}
  local scanned = 0
  for _, rid in ipairs(ids) do
    scanned = scanned + 1
    -- 先扫够用于排序的一批，防止全服超大结果集卡死
    if scanned > 200 then break end
    local has = true
    if type(C_LFGList.HasSearchResultInfo) == "function" then
      has = C_LFGList.HasSearchResultInfo(rid) and true or false
    end
    if has then
      local ok, info = pcall(C_LFGList.GetSearchResultInfo, rid)
      if ok and type(info) == "table" then
        -- 战场等受保护环境下 info 字段可能是 secret value（如 isDelisted/leaderName），
        -- 不能直接做布尔判断或当表键：整条解析放进 pcall，异常时跳过该条，不影响整页刷新
        local rowOk, row = pcall(function()
          if info.isDelisted then return nil end
          local leader = info.leaderName or ""
          local actLevel = 0
          if type(info.activityIDs) == "table" and info.activityIDs[1]
            and type(C_LFGList.GetActivityInfoTable) == "function" then
            local ainfo = C_LFGList.GetActivityInfoTable(info.activityIDs[1])
            local _, lo = levelBandText(ainfo)
            actLevel = tonumber(lo) or 0
          end
          return {
            id = rid,
            info = info,
            leader = leader,
            age = tonumber(info.age) or 0,
            contacted = isWhispered(leader),
            actLevel = actLevel,
            selfParty = isSelfListing(info, rid) and 1 or 0,
          }
        end)
        if rowOk and row then rows[#rows + 1] = row end
      end
    end
  end
  local kept = {}
  for _, row in ipairs(rows) do
    -- 自己的队伍始终保留；其余走黑名单 / 广告 / 高级筛选
    if rowPassesAllFilters(row) then
      kept[#kept + 1] = row
    end
  end
  rows = kept
  local mode = lfgFilter.sort or "members_desc"
  table.sort(rows, function(a, b)
    if (a.selfParty or 0) ~= (b.selfParty or 0) then
      return (a.selfParty or 0) > (b.selfParty or 0)
    end
    local sa = listingStats(a).total
    local sb = listingStats(b).total
    if mode == "members_asc" then
      if sa ~= sb then return sa < sb end
    elseif mode == "members_desc" then
      if sa ~= sb then return sa > sb end
    elseif mode == "newest" then
      if (a.age or 0) ~= (b.age or 0) then return (a.age or 0) < (b.age or 0) end
    end
    if a.contacted ~= b.contacted then return (not a.contacted) and b.contacted end
    return (a.age or 0) < (b.age or 0)
  end)
  -- 黑名单 / 广告 / 高级筛选后直接截断到上限
  if #rows > MAX_RESULT_ROWS then
    local trimmed = {}
    for i = 1, MAX_RESULT_ROWS do trimmed[i] = rows[i] end
    rows = trimmed
  end
  return rows, total
end

local function categoryRank(name)
  local n = tostring(name or "")
  if n:find("地下城", 1, true) then return 1 end
  if n:find("团队副本", 1, true) or n:find("团本", 1, true) then return 2 end
  if n:find("任务", 1, true) or n:find("地图", 1, true) then return 3 end
  if n:find("战场", 1, true) then return 4 end
  if n:find("自定义", 1, true) then return 5 end
  return 50
end

local function wantedCategory(name)
  return categoryRank(name) < 50
end

local function visibleCategories()
  local all = listCategories()
  local picked = {}
  for _, c in ipairs(all) do
    if wantedCategory(c.name) then picked[#picked + 1] = c end
  end
  if #picked == 0 then picked = all end
  table.sort(picked, function(a, b)
    local ra, rb = categoryRank(a.name), categoryRank(b.name)
    if ra ~= rb then return ra < rb end
    return (a.id or 0) < (b.id or 0)
  end)
  return picked
end

currentCategory = function()
  local cats = visibleCategories()
  for _, c in ipairs(cats) do
    if c.id == selectedCategoryId then return c, cats end
  end
  if cats[1] then
    selectedCategoryId = cats[1].id
    return cats[1], cats
  end
  return nil, cats
end

local function activityPrompt(catName)
  local n = tostring(catName or "")
  if n:find("战场", 1, true) then return "选择战场" end
  if n:find("任务", 1, true) or n:find("地图", 1, true) then return "选择地图" end
  if n:find("自定义", 1, true) then return nil end
  if n:find("地下城", 1, true) then return "选择地下城" end
  if n:find("团队副本", 1, true) or n:find("团本", 1, true) then return "选择团队副本" end
  return "选择活动"
end

local function nonzeroLevel(...)
  for i = 1, select("#", ...) do
    local n = tonumber((select(i, ...)))
    if n and n > 0 then return n end
  end
  return nil
end

--- 「仅当前等级」：落在推荐等级区间内。0 / nil 当缺失，优先 suggestion
local function activityFitsLevel(info)
  if not levelOnly then return true end
  if type(info) ~= "table" then return true end
  local lv = (UnitLevel and UnitLevel("player")) or 1
  if lv < 1 then lv = 1 end
  local lo = nonzeroLevel(info.minLevelSuggestion, info.minLevel)
  local hi = nonzeroLevel(info.maxLevelSuggestion, info.maxLevel)
  if not lo and not hi then return true end
  lo = lo or hi
  hi = hi or lo
  if lv < lo then return false end
  if lv > hi then return false end
  return true
end

isQuestOrZoneCategory = function()
  local cat = currentCategory()
  local n = cat and tostring(cat.name or "") or ""
  return n:find("任务", 1, true) ~= nil or n:find("地图", 1, true) ~= nil
end

levelBandText = function(info)
  if type(info) ~= "table" then return nil, 0, 0 end
  local lo = nonzeroLevel(info.minLevelSuggestion, info.minLevel)
  local hi = nonzeroLevel(info.maxLevelSuggestion, info.maxLevel)
  if not lo and not hi then return nil, 0, 0 end
  lo = lo or hi or 0
  hi = hi or lo or 0
  if lo > 0 and hi > 0 and lo ~= hi then
    return string.format("%d-%d", math.floor(lo), math.floor(hi)), lo, hi
  end
  if lo > 0 then
    return tostring(math.floor(lo)), lo, hi
  end
  return nil, lo, hi
end

local function listSelectableActivities()
  local out = {}
  if not selectedCategoryId or not apiReady() then return out end
  if type(C_LFGList.GetAvailableActivities) ~= "function" then return out end
  local ids = C_LFGList.GetAvailableActivities(selectedCategoryId)
  if type(ids) ~= "table" then return out end
  for _, id in ipairs(ids) do
    local info
    if type(C_LFGList.GetActivityInfoTable) == "function" then
      info = C_LFGList.GetActivityInfoTable(id)
    end
    info = type(info) == "table" and info or {}
    if activityFitsLevel(info) then
      local name = info.fullName or info.shortName
      if (not name or name == "") and type(C_LFGList.GetActivityFullName) == "function" then
        name = C_LFGList.GetActivityFullName(id)
      end
      name = (name and name ~= "") and tostring(name) or tostring(id)
      local band, lo, hi = levelBandText(info)
      local label = name
      if band then
        label = string.format("%s（%s）", name, band)
      end
      out[#out + 1] = {
        id = id,
        name = label,
        rawName = name,
        band = band or "",
        order = tonumber(info.orderIndex) or 0,
        minLevel = lo or 0,
        maxLevel = hi or 0,
      }
    end
  end
  table.sort(out, function(a, b)
    -- 地下城 / 任务地图都按推荐等级倒序
    if (a.minLevel or 0) ~= (b.minLevel or 0) then
      return (a.minLevel or 0) > (b.minLevel or 0)
    end
    if (a.maxLevel or 0) ~= (b.maxLevel or 0) then
      return (a.maxLevel or 0) > (b.maxLevel or 0)
    end
    return tostring(a.rawName or a.name) < tostring(b.rawName or b.name)
  end)
  return out
end

local function classFileToken(className, classFile)
  if type(classFile) == "string" and classFile ~= "" then
    local upper = classFile:upper()
    if CLASS_ICON_COORDS[upper] then return upper end
  end
  if type(className) ~= "string" or className == "" then return nil end
  if CLASS_FILE_CN[className] then return CLASS_FILE_CN[className] end
  local upper = className:upper()
  if CLASS_ICON_COORDS[upper] then return upper end
  return nil
end

listingStats = function(row)
  if row._stats then return row._stats end
  local members = collectListingMembers and collectListingMembers(row.id, row.info) or {}
  local tank, healer, dps = 0, 0, 0
  local classes, classCount = {}, {}
  local minLv, maxLv
  for _, m in ipairs(members) do
    local role = tostring(m.role or "")
    if role == "tank" then
      tank = tank + 1
    elseif role == "healer" then
      healer = healer + 1
    else
      dps = dps + 1
    end
    local cf = classFileToken(m.class, m.class_file)
    if cf then
      classes[cf] = true
      classCount[cf] = (classCount[cf] or 0) + 1
    end
    local lv = tonumber(m.level)
    if lv then
      if not minLv or lv < minLv then minLv = lv end
      if not maxLv or lv > maxLv then maxLv = lv end
    end
  end
  local remTank, remHeal, remDps
  if type(C_LFGList.GetSearchResultMemberCounts) == "function" then
    local ok, mc = pcall(C_LFGList.GetSearchResultMemberCounts, row.id)
    if ok and type(mc) == "table" then
      remTank = tonumber(mc.TANK_REMAINING)
      remHeal = tonumber(mc.HEALER_REMAINING)
      remDps = tonumber(mc.DAMAGER_REMAINING)
    end
  end
  local st = {
    tank = tank,
    healer = healer,
    dps = dps,
    total = #members,
    -- 队伍人数：读到的成员数与挂牌声明人数取大
    memberCount = math.max(#members, tonumber(row.info and row.info.numMembers) or 0),
    classes = classes,
    classCount = classCount,
    remTank = remTank,
    remHeal = remHeal,
    remDps = remDps,
    minLevel = minLv,
    maxLevel = maxLv,
  }
  row._stats = st
  return st
end

-- 按活动人数推职责编制：5 人 1/1/3，10 人（黑石塔上层等）2/2/6
local function expectedRoleSlots(row)
  local wantT, wantH, wantD = 1, 1, 3
  local maxP = 5
  local ids = row and row.info and row.info.activityIDs
  if type(ids) == "table" and ids[1] and type(C_LFGList.GetActivityInfoTable) == "function" then
    local ok, ainfo = pcall(C_LFGList.GetActivityInfoTable, ids[1])
    if ok and type(ainfo) == "table" then
      maxP = tonumber(ainfo.maxNumPlayers) or maxP
      local nm = tostring(ainfo.fullName or ainfo.shortName or "")
      if nm:find("黑石塔上层", 1, true) or nm:find("Upper Blackrock", 1, true) then
        maxP = math.max(maxP, 10)
      end
    end
  end
  if maxP >= 10 then
    wantT, wantH, wantD = 2, 2, math.max(1, maxP - 4)
    if maxP == 10 then wantD = 6 end
  end
  return wantT, wantH, wantD, maxP
end

-- 活动 ID 统一成字符串键，避免数字 / 字符串混用
local function normalizeActivityId(id)
  local n = tonumber(id)
  if n then return tostring(math.floor(n)) end
  if type(id) == "string" and id ~= "" then return id end
  return nil
end

--- 当前勾选的活动集合
local function selectedActivitySet()
  local set, count = {}, 0
  for id, on in pairs(selectedActivities) do
    if on then
      local key = normalizeActivityId(id)
      if key and not set[key] then
        set[key] = true
        count = count + 1
      end
    end
  end
  return set, count
end

--- 挂牌实际活动的集合（任务地图等可能一次挂多个活动）
local function rowActivitySet(row)
  local info = row and row.info
  local set = {}
  if type(info) ~= "table" then return set end
  local raw = info.activityIDs
  if type(raw) == "table" then
    for i = 1, #raw do
      local key = normalizeActivityId(raw[i])
      if key then set[key] = true end
    end
  end
  if next(set) == nil then
    local key = normalizeActivityId(info.activityID)
    if key then set[key] = true end
  end
  return set
end

--- 地图/区域名归一：去空白、忽略大小写、去掉括注与撇号，便于和队长 areaName 比对
local function areaKey(v)
  local s = publicString(v)
  if s == "" then return nil end
  s = s:gsub("%s+", ""):lower()
  s = s:gsub("'", ""):gsub("’", "") -- 撇号：Zul'Farrak / Onyxia's Lair
  s = s:gsub("[（(].-[）)]", "")
  if s == "" then return nil end
  return s
end

-- 活动 ID → 地图名集合（副本自身 + 副本所在地图）；按活动缓存，读不到时为 false
local activityAreaCache = {}

-- 一个副本对应多张地图的例外表（match 为归一后的活动名片段，areas 为归一后的地图名）
-- 归一规则见 areaKey：去空白、转小写、去掉括注，因此英文 key 就是地图名去空格小写。
-- 副本自身的名字 / mapID 地图名已由 activityMapNames 自动收入，这里只补「副本入口所在地图」：
-- 队长站在副本外、但在这张地图里，同样算「本地队长」。中英文各一条，兼容两种客户端。
local EXTRA_ACTIVITY_AREAS = {
  -- 怒焰裂谷：入口在奥格瑞玛城内
  { match = "怒焰裂谷", areas = { "奥格瑞玛" } },
  { match = "ragefirechasm", areas = { "orgrimmar" } },
  -- 哀嚎洞穴位于贫瘠之地
  { match = "哀嚎洞穴", areas = { "贫瘠之地" } },
  { match = "wailingcaverns", areas = { "thebarrens" } },
  -- 死亡矿井位于西部荒野
  { match = "死亡矿井", areas = { "西部荒野" } },
  { match = "thedeadmines", areas = { "westfall" } },
  -- 影牙城堡位于银松森林
  { match = "影牙城堡", areas = { "银松森林" } },
  { match = "shadowfangkeep", areas = { "silverpineforest" } },
  -- 黑暗深渊位于灰谷
  { match = "黑暗深渊", areas = { "灰谷" } },
  { match = "blackfathomdeeps", areas = { "ashenvale" } },
  -- 暴风城监狱：入口在暴风城内
  { match = "暴风城监狱", areas = { "暴风城" } },
  { match = "thestockade", areas = { "stormwindcity" } },
  -- 挖掘场：入口在湿地
  { match = "挖掘场", areas = { "湿地" } },
  { match = "wetlandsexcavation", areas = { "wetlands" } },
  -- 血色修道院四翼位于提瑞斯法林地
  { match = "血色修道院", areas = { "提瑞斯法林地" } },
  { match = "scarletmonastery", areas = { "tirisfalglades" } },
  -- 洛丹伦废墟位于提瑞斯法林地
  { match = "洛丹伦废墟", areas = { "提瑞斯法林地" } },
  { match = "ruinsoflordaeron", areas = { "tirisfalglades" } },
  -- 达拉然城：入口在奥特兰克山脉；队长在希尔斯布莱德丘陵、银松森林、达拉然也算本地
  { match = "达拉然城", areas = { "奥特兰克山脉", "希尔斯布莱德丘陵", "银松森林", "达拉然" } },
  { match = "cityofdalaran", areas = { "alteracmountains", "hillsbradfoothills", "silverpineforest", "dalaran" } },
  -- 诺莫瑞根位于丹莫罗
  { match = "诺莫瑞根", areas = { "丹莫罗" } },
  { match = "gnomeregan", areas = { "dunmorogh" } },
  -- 剃刀沼泽位于贫瘠之地
  { match = "剃刀沼泽", areas = { "贫瘠之地" } },
  { match = "razorfenkraul", areas = { "thebarrens" } },
  -- 剃刀高地位于贫瘠之地
  { match = "剃刀高地", areas = { "贫瘠之地" } },
  { match = "razorfendowns", areas = { "thebarrens" } },
  -- 奥达曼位于荒芜之地
  { match = "奥达曼", areas = { "荒芜之地" } },
  { match = "uldaman", areas = { "badlands" } },
  -- 祖尔法拉克位于塔纳利斯
  { match = "祖尔法拉克", areas = { "塔纳利斯" } },
  { match = "zulfarrak", areas = { "tanaris" } },
  -- 玛拉顿位于凄凉之地
  { match = "玛拉顿", areas = { "凄凉之地" } },
  { match = "maraudon", areas = { "desolace" } },
  -- 奥卡兹监狱：奥卡兹岛在尘泥沼泽
  { match = "奥卡兹监狱", areas = { "尘泥沼泽" } },
  { match = "alcazislandprison", areas = { "dustwallowmarsh" } },
  -- 沉没的神庙位于悲伤沼泽
  { match = "沉没的神庙", areas = { "悲伤沼泽" } },
  { match = "sunkentemple", areas = { "swampofsorrows" } },
  -- 黑石塔（上下层）横跨两张地图：队长在燃烧平原或灼热峡谷都算「在副本所在地图」
  { match = "黑石塔", areas = { "燃烧平原", "灼热峡谷" } },
  { match = "blackrockspire", areas = { "burningsteppes", "searinggorge" } },
  -- 黑石深渊同样横跨燃烧平原与灼热峡谷
  { match = "黑石深渊", areas = { "燃烧平原", "灼热峡谷" } },
  { match = "blackrockdepths", areas = { "burningsteppes", "searinggorge" } },
  -- 厄运之槌位于菲拉斯
  { match = "厄运之槌", areas = { "菲拉斯" } },
  { match = "diremaul", areas = { "feralas" } },
  -- 通灵学院位于西瘟疫之地
  { match = "通灵学院", areas = { "西瘟疫之地" } },
  { match = "scholomance", areas = { "westernplaguelands" } },
  -- 斯坦索姆位于东瘟疫之地
  { match = "斯坦索姆", areas = { "东瘟疫之地" } },
  { match = "stratholme", areas = { "easternplaguelands" } },
  -- 黑喉要塞位于艾萨拉；须排在深穴规则之前，否则会被深穴收进来的「黑喉要塞」区域名误命中
  { match = "黑喉要塞", areas = { "艾萨拉" } },
  { match = "blackthroatkeep", areas = { "azshara" } },
  -- 深穴（团本）：入口在冬泉谷，副本群另覆盖海加尔山、黑喉要塞
  { match = "深穴", areas = { "冬泉谷", "海加尔山", "黑喉要塞" } },
  { match = "barrowdeeps", areas = { "winterspring", "mounthyal", "blackthroatkeep" } },
  -- 海加尔峰位于海加尔山
  { match = "海加尔峰", areas = { "海加尔山" } },
  { match = "hyjalsummit", areas = { "mounthyal" } },
  -- 奥妮克希亚的巢穴位于尘泥沼泽
  { match = "奥妮克希亚的巢穴", areas = { "尘泥沼泽" } },
  { match = "onyxiaslair", areas = { "dustwallowmarsh" } },
  -- 领主大厅：入口在铁炉堡城内
  { match = "领主大厅", areas = { "铁炉堡" } },
  { match = "hallsofthane", areas = { "ironforge" } },
  -- 沉没之城位于荆棘谷
  { match = "沉没之城", areas = { "荆棘谷" } },
  { match = "thesunkencity", areas = { "stranglethornvale" } },
  -- 克罗多克要塞位于河林
  { match = "克罗多克要塞", areas = { "河林" } },
  { match = "crodokhold", areas = { "riverglades" } },
  -- 塑造者之台位于安戈洛环形山
  { match = "塑造者之台", areas = { "安戈洛环形山" } },
  { match = "theshapersterrace", areas = { "ungorocrater" } },
}

local function addExtraActivityAreas(names)
  for _, rule in ipairs(EXTRA_ACTIVITY_AREAS) do
    local hit = false
    for name in pairs(names) do
      if name:find(rule.match, 1, true) then
        hit = true
        break
      end
    end
    if hit then
      for _, area in ipairs(rule.areas) do
        local key = areaKey(area)
        if key then names[key] = true end
      end
    end
  end
end

--- 把 mapID 自身及其上级地图名收进集合：最多上溯 3 层，跳过世界 / 大陆地图，
--- 避免「整块大陆都算本地」；客户端不给 mapType 时只按原来的「一层上级」处理。
local function addMapAreaNames(names, mapID)
  if type(C_Map) ~= "table" or type(C_Map.GetMapInfo) ~= "function" then return end
  local id = tonumber(mapID)
  local depth = 0
  local seen = {}
  while id and id > 0 and depth < 3 and not seen[id] do
    seen[id] = true
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if not ok or type(info) ~= "table" then return end
    local mapType = tonumber(info.mapType)
    if mapType == 1 or mapType == 2 then return end -- 世界 / 大陆：不收，也不再上溯
    local key = areaKey(info.name)
    if key then names[key] = true end
    if not mapType then return end
    id = tonumber(info.parentMapID)
    depth = depth + 1
  end
end

local function activityMapNames(activityID)
  local key = normalizeActivityId(activityID)
  if not key then return nil end
  local cached = activityAreaCache[key]
  if cached == false then return nil end
  if cached then return cached end
  local names = {}
  if type(C_LFGList) == "table" and type(C_LFGList.GetActivityInfoTable) == "function" then
    local ok, ainfo = pcall(C_LFGList.GetActivityInfoTable, activityID)
    if ok and type(ainfo) == "table" then
      local fs = areaKey(ainfo.fullName)
      if fs then names[fs] = true end
      local ss = areaKey(ainfo.shortName)
      if ss then names[ss] = true end
      addMapAreaNames(names, ainfo.mapID)
    end
  end
  addExtraActivityAreas(names)
  if next(names) == nil then
    activityAreaCache[key] = false
    return nil
  end
  activityAreaCache[key] = names
  return names
end

--- 精确匹配：挂牌活动必须与勾选活动完全一致，不多不少
local function rowMatchesExactActivities(row)
  if not lfgFilter.exactMatch then return true end
  local want, wantN = selectedActivitySet()
  if wantN == 0 then return true end
  local have = rowActivitySet(row)
  local haveN = 0
  for id in pairs(have) do
    if not want[id] then return false end
    haveN = haveN + 1
  end
  return haveN == wantN
end

rowPassesAdvancedFilter = function(row)
  local f = lfgFilter
  local st = listingStats(row)
  local wantT, wantH, wantD, maxP = expectedRoleSlots(row)
  local function countOf(v)
    if type(v) == "boolean" then return v and 1 or 0 end
    local n = math.floor(tonumber(v) or 0)
    if n < 0 then n = 0 end
    if n > 99 then n = 99 end
    return n
  end
  -- 缺 X：还需多少个（10 人本按编制；5 人本优先 API 剩余槽，否则按 1/1/3）
  local missTank, missHeal, missDps = wantT - st.tank, wantH - st.healer, wantD - st.dps
  if maxP < 10 and (st.remTank ~= nil or st.remHeal ~= nil or st.remDps ~= nil) then
    if st.remTank ~= nil then missTank = st.remTank end
    if st.remHeal ~= nil then missHeal = st.remHeal end
    if st.remDps ~= nil then missDps = st.remDps end
  end
  local reqTank = countOf(f.needTank)
  if reqTank > 0 and missTank < reqTank then return false end
  local reqHeal = countOf(f.needHealer)
  if reqHeal > 0 and missHeal < reqHeal then return false end
  local reqDps = countOf(f.needDps)
  if reqDps > 0 and missDps < reqDps then return false end
  local hasTankReq = countOf(f.hasTank)
  if hasTankReq > 0 and st.tank < hasTankReq then return false end
  local hasHealReq = countOf(f.hasHealer)
  if hasHealReq > 0 and st.healer < hasHealReq then return false end
  for file, v in pairs(f.excludeClasses) do
    local req = countOf(v)
    if req > 0 and (st.classCount[file] or 0) >= req then return false end
  end
  local minNeed = tonumber(f.minMemberLevel) or 0
  local maxNeed = tonumber(f.maxMemberLevel) or 0
  -- 读得到等级的队员里：有人低于最低 / 高于最高则过滤；读不到等级的不据此踢
  if minNeed > 0 and st.minLevel and st.minLevel < minNeed then
    return false
  end
  if maxNeed > 0 and st.maxLevel and st.maxLevel > maxNeed then
    return false
  end
  local minMembers = tonumber(f.minMembers) or 0
  local maxMembers = tonumber(f.maxMembers) or 0
  local memberCount = tonumber(st.memberCount) or 0
  -- 人数读不到（0）时不据此踢，与等级筛选一致
  if memberCount > 0 then
    if minMembers > 0 and memberCount < minMembers then return false end
    if maxMembers > 0 and memberCount > maxMembers then return false end
  end
  if not rowMatchesExactActivities(row) then return false end
  if not rowMatchesLocalLeader(row) then return false end
  return true
end

local function blizzRoleToLocal(role)
  local r = tostring(role or ""):upper()
  if r == "TANK" then return "tank" end
  if r == "HEALER" then return "healer" end
  if r == "DAMAGER" or r == "DPS" then return "dps" end
  return "dps"
end

local function readPlayerInfo(searchResultID, index)
  if type(C_LFGList.GetSearchResultPlayerInfo) == "function" then
    local ok, pi = pcall(C_LFGList.GetSearchResultPlayerInfo, searchResultID, index)
    if ok and type(pi) == "table" then return pi, "player" end
  end
  if index == 1 and type(C_LFGList.GetSearchResultLeaderInfo) == "function" then
    local ok, pi = pcall(C_LFGList.GetSearchResultLeaderInfo, searchResultID)
    if ok and type(pi) == "table" then return pi, "leader" end
  end
  if type(C_LFGList.GetSearchResultMemberInfo) == "function" then
    local ok, a, b, c, d, e5, e6, e7, e8, e9 = pcall(C_LFGList.GetSearchResultMemberInfo, searchResultID, index)
    if ok then
      -- 经典：名字, 职责, 职业file, 职业名, 等级, 地区, 单人坦/奶/输出
      local role = tostring(b or ""):upper()
      if role == "NONE" or role == "TANK" or role == "HEALER" or role == "DAMAGER" or role == "DPS" then
        return {
          name = nil,
          assignedRole = (role ~= "NONE" and role) or nil,
          classFilename = c,
          className = d,
          level = e5,
          areaName = e6,
          soloRoleTank = e7,
          soloRoleHealer = e8,
          soloRoleDPS = e9,
        }, "member"
      end
      return {
        name = a,
        assignedRole = b,
        classFilename = c,
        className = d,
        level = e5,
        areaName = e6,
        soloRoleTank = e7,
        soloRoleHealer = e8,
        soloRoleDPS = e9,
      }, "member"
    end
  end
  return nil, nil
end

local function memberFromPlayerInfo(pi, fallbackLeader)
  pi = type(pi) == "table" and pi or {}
  -- 与原版一致：名字原样留给 FontString/Tooltip:SetText（保密值也能画出来）
  local rawName = pi.name
  if rawName == nil or rawName == "" then rawName = pi.leaderName end
  if rawName == nil or rawName == "" then rawName = fallbackLeader end
  local namePlain = publicString(rawName)
  local className = pi.className or pi.localizedClass
  local classPlain = publicString(className)
  local classFile = publicString(pi.classFilename)
  if classFile == "" then classFile = publicString(pi.classFileName) end
  if classFile ~= "" then classFile = classFile:upper() end
  local role = blizzRoleToLocal(pi.assignedRole)
  if role == "dps" then
    local lr = pi.lfgRoles
    if type(lr) == "table" then
      if lr.tank then role = "tank"
      elseif lr.healer then role = "healer"
      elseif lr.dps or lr.damager then role = "dps"
      end
    elseif pi.soloRoleTank then role = "tank"
    elseif pi.soloRoleHealer then role = "healer"
    elseif pi.soloRoleDPS then role = "dps"
    end
  end
  local level = tonumber(pi.level)
  if not level and not isSecret(pi.level) then
    level = tonumber(publicString(pi.level))
  end
  if not level and isSecret(pi.level) then
    level = pi.level
  end
  local area = publicString(pi.areaName)
  return {
    name = rawName,
    namePlain = namePlain,
    class = className,
    classPlain = classPlain,
    class_file = classFile,
    level = level,
    area = area,
    role = role,
    isHost = pi.isLeader and true or false,
    inParty = true,
  }
end

local function sameLeaderName(a, b)
  local sa = publicString(a)
  if sa == "" then
    local ok, s = pcall(tostring, a)
    sa = (ok and s) or ""
  end
  local sb = publicString(b)
  if sb == "" then
    local ok, s = pcall(tostring, b)
    sb = (ok and s) or ""
  end
  sa = bareName(sa):lower()
  sb = bareName(sb):lower()
  return sa ~= "" and sa == sb
end

collectListingMembers = function(searchResultID, info)
  local out = {}
  local leaderName = info and info.leaderName
  local n = tonumber(info and info.numMembers) or 0
  if n < 1 then n = 1 end
  if n > 40 then n = 40 end
  for i = 1, n do
    local pi = readPlayerInfo(searchResultID, i)
    if pi then
      local m = memberFromPlayerInfo(pi, nil)
      if (m.name == "" or m.name == nil) and i == 1 and leaderName then
        m.name = leaderName
      end
      -- 先不标；下面统一只选一个队长。第 1 槽 / isGuide 向导都不能直接当队长
      m.isHost = false
      m._apiLeader = (pi.isLeader and not pi.isGuide) and true or false
      out[#out + 1] = m
    end
  end
  if #out == 0 and leaderName then
    out[1] = {
      name = leaderName,
      isHost = true,
      inParty = true,
      role = "dps",
      class = "",
      class_file = "",
    }
  else
    local hostIdx
    if leaderName then
      for i, m in ipairs(out) do
        if sameLeaderName(m.name, leaderName) then
          hostIdx = i
          break
        end
      end
    end
    if not hostIdx then
      for i, m in ipairs(out) do
        if m._apiLeader then
          hostIdx = i
          break
        end
      end
    end
    if hostIdx then out[hostIdx].isHost = true end
    for _, m in ipairs(out) do m._apiLeader = nil end
  end
  table.sort(out, function(a, b)
    if a.isHost ~= b.isHost then return a.isHost end
    return tostring(publicString(a.name) or a.name or "") < tostring(publicString(b.name) or b.name or "")
  end)
  return out
end

--- 队长的所在地图名。来自 GetSearchResultPlayerInfo 的 areaName（服务端随挂牌下发，
--- 队长不在本队也能读到）；读不到时返回空串，不臆造。
local function leaderAreaOf(members)
  for _, m in ipairs(members or {}) do
    if m.isHost then
      local area = publicString(m.area)
      return area or ""
    end
  end
  return ""
end

--- 本地队长：只保留队长在副本内 / 副本所在地图（副本的上级地图）的挂牌。
--- 队长位置读不到、或副本地图读不到时放行，避免误杀。
rowMatchesLocalLeader = function(row)
  if not lfgFilter.localMembers then return true end
  if type(row) ~= "table" or not row.id then return true end
  local members = collectListingMembers and collectListingMembers(row.id, row.info) or {}
  local area = areaKey(leaderAreaOf(members))
  if not area then return true end
  local info = row.info
  local ids = type(info) == "table" and info.activityIDs or nil
  local names
  if type(ids) == "table" then
    names = {}
    for i = 1, #ids do
      local set = activityMapNames(ids[i])
      if set then
        for k in pairs(set) do names[k] = true end
      end
    end
    if next(names) == nil then names = nil end
  elseif type(info) == "table" and info.activityID then
    names = activityMapNames(info.activityID)
  end
  if not names then return true end
  if names[area] then return true end
  -- 名称带括注/上下层后缀时也认（如 黑石塔 ⊂ 黑石塔上层）
  for name in pairs(names) do
    local short, long = area, name
    if #short > #long then short, long = long, short end
    if #short >= 3 and long:find(short, 1, true) then return true end
  end
  return false
end

local function selectedActivityIdList()
  local visible = {}
  for _, a in ipairs(listSelectableActivities()) do
    visible[a.id] = true
  end
  local ids = {}
  for id, on in pairs(selectedActivities) do
    if on and (not levelOnly or visible[id]) then
      ids[#ids + 1] = id
    end
  end
  if #ids > 16 then
    local cut = {}
    for i = 1, 16 do cut[i] = ids[i] end
    ids = cut
  end
  return ids
end

local function selectedCount()
  local n = 0
  for _, on in pairs(selectedActivities) do
    if on then n = n + 1 end
  end
  return n
end

local function hideLfgMenus()
  if categoryMenu then categoryMenu:Hide() end
  if activityMenu then activityMenu:Hide() end
end

function WGA.HideLfgMenus()
  hideLfgMenus()
end

local function attachLfgTooltip(frame, title, text)
  if not frame then return end
  local function show(owner)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(title, 1, 1, 1)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
  end
  frame:SetScript("OnEnter", function(self) show(self) end)
  frame:SetScript("OnLeave", function(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
end

local function lfgToolbarWidth(p)
  local w = (p.GetWidth and p:GetWidth()) or 0
  if w < 1 then
    local host = p.GetParent and p:GetParent()
    w = ((host and host.GetWidth and host:GetWidth()) or Theme.sizes.frameWidth)
      - Theme.sizes.inset * 2
  end
  return w
end

--- 勾选框实际需要的宽度：方框 + 间距 + 文字 + 右侧留白（小窗行内更紧凑）
local function lfgActionWidth(btn, minW)
  local textW = 0
  if btn and btn.label and btn.label.GetStringWidth then
    textW = btn.label:GetStringWidth() or 0
  end
  local w = math.ceil(textW + 20)
  if w < (minW or 48) then w = minW or 48 end
  return w
end

local function lfgCheckWidth(check, minW)
  if not check then return minW end
  local w = ((check.box and check.box:GetWidth()) or 26) + 6
  if check.label and check.label.GetStringWidth then
    w = w + (check.label:GetStringWidth() or 0)
  end
  w = math.ceil(w + 6)
  if w < minW then w = minW end
  return w
end

local function layoutLfgToolbar(p)
  if not p or not p.catBtn then return end
  local compact = compactMode and true or false
  -- 小窗一行要同时放两枚勾选框 + 活动按钮 + 刷新/筛选，勾选框按文字收紧、间距也收小
  local checkGap = compact and 6 or 8
  if p.exactMatchCheck then
    p.exactMatchCheck:SetWidth(compact and lfgCheckWidth(p.exactMatchCheck, 74) or 96)
  end
  if p.autoAcceptCheck then
    p.autoAcceptCheck:SetWidth(compact and lfgCheckWidth(p.autoAcceptCheck, 92) or 116)
  end
  local exactW = (p.exactMatchCheck and p.exactMatchCheck:GetWidth()) or 0
  local autoW = (p.autoAcceptCheck and p.autoAcceptCheck:GetWidth()) or 0

  -- 基准宽度只取一次，之后按当前窗口宽度重算，窗口放大时还能长回来
  if not p.catBtn._baseW then p.catBtn._baseW = p.catBtn:GetWidth() or 120 end
  if p.actBtn and not p.actBtn._baseW then p.actBtn._baseW = p.actBtn:GetWidth() or 160 end

  local actShown = p.actBtn ~= nil and p.actBtn:IsShown()
  local exactShown = p.exactMatchCheck ~= nil and p.exactMatchCheck:IsShown()
  local autoShown = p.autoAcceptCheck ~= nil and p.autoAcceptCheck:IsShown()
  local filterShown = p.filterBtn ~= nil and p.filterBtn:IsShown()
  local refreshShown = p.refreshBtn ~= nil and p.refreshBtn:IsShown()
  local createShown = p.createBtn ~= nil and p.createBtn:IsShown()

  local catW = p.catBtn._baseW or 120
  local actW = (p.actBtn and p.actBtn._baseW) or 160
  -- 创建 / 刷新 / 筛选按文字收紧，不再用多余宽度把按钮拉宽
  local filterW = lfgActionWidth(p.filterBtn, 48)
  local refreshW = lfgActionWidth(p.refreshBtn, 48)
  local createW = lfgActionWidth(p.createBtn, 96)

  local CAT_MIN = 88
  local ACT_MIN = compact and 80 or 120
  local GROUP_GAP = 8

  -- 左组：类别 / 活动 / 精确匹配 / 自动接受
  local gaps = 0
  local total = catW
  if actShown then gaps = gaps + 6; total = total + actW end
  if exactShown then gaps = gaps + checkGap; total = total + exactW end
  if autoShown then gaps = gaps + checkGap; total = total + autoW end
  -- 右组：创建 / 刷新 / 筛选（从右往左锚定）
  total = total + GROUP_GAP
  if refreshShown then total = total + refreshW end
  if createShown then
    total = total + createW
    if refreshShown then gaps = gaps + 8 end
  end
  if filterShown then
    total = total + filterW
    if refreshShown then
      gaps = gaps + 6
    elseif createShown then
      gaps = gaps + 8
    end
  end
  total = total + gaps

  local slack = lfgToolbarWidth(p) - total
  -- 放不下：先收活动按钮，再收类别按钮，保证左右两组不重叠
  if slack < 0 and actShown then
    local give = math.min(actW - ACT_MIN, -slack)
    if give > 0 then
      actW = actW - give
      slack = slack + give
    end
  end
  if slack < 0 then
    local give = math.min(catW - CAT_MIN, -slack)
    if give > 0 then
      catW = catW - give
      slack = slack + give
    end
  end
  -- 活动按钮保持文字宽度，多余空间留在左右两组之间

  if math.abs((p.catBtn:GetWidth() or 0) - catW) > 0.5 then p.catBtn:SetWidth(catW) end
  if p.actBtn and math.abs((p.actBtn:GetWidth() or 0) - actW) > 0.5 then p.actBtn:SetWidth(actW) end
  if p.filterBtn and math.abs((p.filterBtn:GetWidth() or 0) - filterW) > 0.5 then p.filterBtn:SetWidth(filterW) end
  if p.refreshBtn and math.abs((p.refreshBtn:GetWidth() or 0) - refreshW) > 0.5 then p.refreshBtn:SetWidth(refreshW) end
  if p.createBtn and math.abs((p.createBtn:GetWidth() or 0) - createW) > 0.5 then p.createBtn:SetWidth(createW) end
  p.catBtn:SetHeight(TOOL_H)
  p.catBtn:ClearAllPoints()
  p.catBtn:SetPoint("TOPLEFT", 0, 0)
  local prev = p.catBtn
  if p.actBtn then
    p.actBtn:SetHeight(TOOL_H)
    p.actBtn:ClearAllPoints()
    if p.actBtn:IsShown() then
      p.actBtn:SetPoint("LEFT", prev, "RIGHT", 6, 0)
      prev = p.actBtn
    end
  end
  if p.exactMatchCheck then
    p.exactMatchCheck:SetHeight(TOOL_H)
    p.exactMatchCheck:ClearAllPoints()
    if p.exactMatchCheck:IsShown() then
      p.exactMatchCheck:SetPoint("LEFT", prev, "RIGHT", checkGap, 0)
      prev = p.exactMatchCheck
    end
  end
  if p.autoAcceptCheck then
    p.autoAcceptCheck:SetHeight(TOOL_H)
    p.autoAcceptCheck:ClearAllPoints()
    if p.autoAcceptCheck:IsShown() then
      p.autoAcceptCheck:SetPoint("LEFT", prev, "RIGHT", checkGap, 0)
      prev = p.autoAcceptCheck
    end
  end
  if p.filterBtn then
    p.filterBtn:SetHeight(TOOL_H)
    p.filterBtn:ClearAllPoints()
    p.filterBtn:SetPoint("TOPRIGHT", 0, 0)
  end
  if p.refreshBtn then
    p.refreshBtn:SetHeight(TOOL_H)
    p.refreshBtn:ClearAllPoints()
    if p.filterBtn and p.filterBtn:IsShown() then
      p.refreshBtn:SetPoint("RIGHT", p.filterBtn, "LEFT", -6, 0)
    else
      p.refreshBtn:SetPoint("TOPRIGHT", 0, 0)
    end
  end
  if p.createBtn then
    p.createBtn:SetHeight(TOOL_H)
    p.createBtn:ClearAllPoints()
    if p.refreshBtn and p.refreshBtn:IsShown() then
      p.createBtn:SetPoint("RIGHT", p.refreshBtn, "LEFT", -8, 0)
    else
      p.createBtn:SetPoint("TOPRIGHT", 0, 0)
    end
  end
end

-- 筛选面板摆放：大窗嵌入列表右侧；小窗脱离主窗口，浮在主窗口右侧外部
local function placeFilterPanel(p)
  local fp = p and p.filterPanel
  if not fp then return end
  local floating = compactMode and true or false
  local hostFrame = p:GetParent() or p
  local host = floating and UIParent or p
  if fp:GetParent() ~= host then
    fp:SetParent(host)
  end
  fp:ClearAllPoints()
  fp:SetWidth(FILTER_W)
  if floating then
    fp:SetFrameStrata("FULLSCREEN_DIALOG")
    fp:SetFrameLevel((hostFrame:GetFrameLevel() or 1) + 20)
    -- 默认贴主窗口右侧；右侧放不下（窗口靠屏幕右边 / 缩放变宽后）就翻到左侧
    local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 0
    local hostRight = hostFrame.GetRight and hostFrame:GetRight()
    local hostLeft = hostFrame.GetLeft and hostFrame:GetLeft()
    local roomRight = (uiW > 0 and hostRight) and (uiW - hostRight) or (FILTER_W + 8)
    local roomLeft = (uiW > 0 and hostLeft) and hostLeft or (FILTER_W + 8)
    local onRight = roomRight >= (FILTER_W + 8) or roomRight >= roomLeft
    if onRight then
      fp:SetPoint("TOPLEFT", hostFrame, "TOPRIGHT", 8, 0)
      fp:SetPoint("BOTTOMLEFT", hostFrame, "BOTTOMRIGHT", 8, 0)
    else
      fp:SetPoint("TOPRIGHT", hostFrame, "TOPLEFT", -8, 0)
      fp:SetPoint("BOTTOMRIGHT", hostFrame, "BOTTOMLEFT", -8, 0)
    end
  else
    fp:SetFrameStrata(hostFrame:GetFrameStrata() or "MEDIUM")
    fp:SetFrameLevel((p:GetFrameLevel() or 1) + 10)
    fp:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -TOOL_ROW)
    fp:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  end
end

-- 筛选浮层显隐与「筛选」按钮按下态的唯一依据都是 filterOpen，两者必须一起同步：
-- 只要在面板隐藏时同步过一次（挂载、布局、切页签都会发生），按钮就会被置为按下，
-- 所以每一次显示 / 隐藏 / 切换都必须再同步一次，不能只依赖某一个入口
local function syncFilterVisibility(p)
  if not p then return end
  if p.filterPanel then
    -- 大窗时浮层是面板自己的子级，显隐直接跟随 filterOpen（面板隐藏时它自己也看不见，
    -- 面板再显示时会自动复原，不需要在隐藏期间把它 Hide 掉）。
    -- 小窗浮层挂在 UIParent 下，不随面板显隐，只能在面板可见时手动显示。
    if filterOpen and (not compactMode or p:IsShown()) then
      p.filterPanel:Show()
    else
      p.filterPanel:Hide()
    end
  end
  if p.filterBtn and p.filterBtn.SetSelected then
    p.filterBtn:SetSelected(filterOpen)
  end
end

-- 摆放 + 显隐一起做：重开窗口 / 切换大小窗 / 切换页签后都按 filterOpen 复原一次
local function refreshFilterOverlay(p)
  if not p then return end
  placeFilterPanel(p)
  syncFilterVisibility(p)
end

local function layoutLfgBody(p)
  if not p or not p.list then return end
  -- 小窗筛选是独立浮层，不挤占列表宽度
  local right = (filterOpen and not compactMode) and (FILTER_W + 8) or 0
  p.list:ClearAllPoints()
  p.list:SetPoint("TOPLEFT", 0, -TOOL_ROW)
  p.list:SetPoint("BOTTOMRIGHT", -right, 0)
  refreshFilterOverlay(p)
  -- 筛选显隐后立刻同步内容宽度并重画行，否则列表会停在旧宽度
  if p.list.SyncChildWidth then
    p.list:SyncChildWidth()
  end
  if p:IsShown() then
    paintResults(p)
  end
end

local function fitActBtnLabel(btn, text)
  if not btn then return end
  setButtonLabel(btn, text)
  if btn.label then
    if btn.label.SetWordWrap then btn.label:SetWordWrap(false) end
    if btn.label.SetNonSpaceWrap then btn.label:SetNonSpaceWrap(false) end
    if btn.label.SetMaxLines then pcall(btn.label.SetMaxLines, btn.label, 1) end
    btn.label:SetJustifyH("LEFT")
    btn.label:SetJustifyV("MIDDLE")
    btn.label:SetHeight(TOOL_H - 4)
  end
  btn:SetWidth(ACT_BTN_W)
  btn._baseW = ACT_BTN_W
end

local function syncLfgPickers(p)
  if not p or not p.catBtn then return end
  if p.exactMatchCheck and p.exactMatchCheck.SetChecked then
    p.exactMatchCheck:SetChecked(lfgFilter.exactMatch and true or false)
  end
  if p.autoAcceptCheck and p.autoAcceptCheck.SetChecked then
    p.autoAcceptCheck:SetChecked(autoAcceptInvite and true or false)
  end
  local cat = currentCategory()
  setButtonLabel(p.catBtn, cat and cat.name or "选择类别")
  local prompt = cat and activityPrompt(cat.name) or nil
  if p.actBtn then
    if not prompt then
      p.actBtn:Hide()
    else
      p.actBtn:Show()
      local n = selectedCount()
      local label = prompt
      if n == 1 then
        for id, on in pairs(selectedActivities) do
          if on then
            -- 工具栏只显示副本名，不带等级，避免换行
            label = selectedActivityNames[id] or tostring(id)
            break
          end
        end
      elseif n > 1 then
        label = prompt .. " · " .. tostring(n)
      end
      fitActBtnLabel(p.actBtn, label)
    end
  end
  layoutLfgToolbar(p)
end

-- 小窗：保留「类型 / 类型子菜单 / 精确匹配 / 刷新 / 筛选」和队伍列表；筛选面板浮在窗口外
local function applyLfgCompact()
  local p = lfgPanel
  if not p then return end
  local compact = compactMode and true or false
  if compact and activityMenu and activityMenu:IsShown() then activityMenu:Hide() end
  if compact and categoryMenu and categoryMenu:IsShown() then categoryMenu:Hide() end
  -- 精确匹配小窗也显示
  if p.exactMatchCheck then p.exactMatchCheck:SetShown(true) end
  if p.autoAcceptCheck then p.autoAcceptCheck:SetShown(true) end
  if p.createBtn then p.createBtn:SetShown(not compact) end
  -- 筛选按钮大小窗都显示：小窗点开后是窗口右侧的独立浮层
  if p.filterBtn then p.filterBtn:SetShown(true) end
  -- 切换模式先复位类别按钮宽度，再由 layoutLfgToolbar 按当前模式重新收紧
  if p.catBtn then
    p.catBtn._baseW = p.catBtn._baseW or p.catBtn:GetWidth() or 120
    p.catBtn:SetWidth(p.catBtn._baseW)
  end
  syncLfgPickers(p)
  layoutLfgBody(p)
end

function WGA.SetLfgCompactMode(on)
  compactMode = on and true or false
  applyLfgCompact()
end

local function ensureCategoryMenu()
  if categoryMenu then return categoryMenu end
  local menu = Widgets:Panel(UIParent, "WGALfgCategoryMenu")
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetFrameLevel(600)
  menu:EnableMouse(true)
  menu:Hide()
  menu.buttons = {}
  categoryMenu = menu
  return menu
end

local function openCategoryMenu(p)
  if activityMenu then activityMenu:Hide() end
  local menu = ensureCategoryMenu()
  local _, cats = currentCategory()
  if #cats == 0 then
    print("|cffff6666WGA|r 读不到寻求组队类别")
    return
  end
  local y = -8
  for i, cat in ipairs(cats) do
    local btn = menu.buttons[i]
    if not btn then
      btn = Widgets:Button(menu, "", 160, 26)
      menu.buttons[i] = btn
    end
    setButtonLabel(btn, cat.name)
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", 8, y)
    btn:SetWidth(160)
    if btn.SetSelected then btn:SetSelected(cat.id == selectedCategoryId) end
    btn._catId = cat.id
    btn:SetScript("OnClick", function(self)
      if selectedCategoryId ~= self._catId then
        selectedCategoryId = self._catId
        selectedActivities = {}
        selectedActivityNames = {}
        saveLfgPicks()
      end
      menu:Hide()
      syncLfgPickers(p)
    end)
    btn:Show()
    y = y - 30
  end
  for i = #cats + 1, #menu.buttons do menu.buttons[i]:Hide() end
  menu:SetSize(176, math.max(40, 16 + #cats * 30))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", p.catBtn, "BOTTOMLEFT", 0, -4)
  menu:Show()
end

local openActivityMenu

local function activityMenuHeight(visibleRows)
  local rows = math.max(1, tonumber(visibleRows) or ACTIVITY_MENU_VISIBLE)
  -- 顶栏约 40 + 滚动区内边距 8 + 底边 8
  return 40 + rows * ACTIVITY_MENU_ROW_H + 16
end

local function ensureActivityMenu()
  if activityMenu then return activityMenu end
  local menu = Widgets:Panel(UIParent, "WGALfgActivityMenu")
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetFrameLevel(600)
  menu:SetSize(280, activityMenuHeight(ACTIVITY_MENU_VISIBLE))
  menu:EnableMouse(true)
  menu:Hide()
  menu.rows = {}
  local doneBtn = Widgets:Button(menu, "完成", 52, 24)
  doneBtn:SetContained(true)
  doneBtn:SetPoint("TOPRIGHT", -8, -8)
  doneBtn:SetScript("OnClick", function()
    menu:Hide()
    saveLfgPicks()
    if lfgPanel then
      syncLfgPickers(lfgPanel)
      if doSearch then doSearch(lfgPanel) end
    end
  end)
  menu.doneBtn = doneBtn
  local levelBtn = Widgets:Button(menu, "仅当前等级", 120, 24)
  levelBtn:SetPoint("TOPLEFT", 8, -8)
  levelBtn:SetScript("OnClick", function(self)
    levelOnly = not levelOnly
    if self.SetSelected then self:SetSelected(levelOnly) end
    saveLfgPicks()
    if lfgPanel then openActivityMenu(lfgPanel) end
  end)
  menu.levelBtn = levelBtn
  local clearBtn = Widgets:Button(menu, "清空", 52, 24)
  clearBtn:SetPoint("LEFT", levelBtn, "RIGHT", 6, 0)
  clearBtn:SetScript("OnClick", function()
    selectedActivities = {}
    selectedActivityNames = {}
    saveLfgPicks()
    if lfgPanel then
      syncLfgPickers(lfgPanel)
      openActivityMenu(lfgPanel)
    end
  end)
  local scrollH = ACTIVITY_MENU_VISIBLE * ACTIVITY_MENU_ROW_H + 8
  menu.scroll = Widgets:ScrollArea(menu, 260, scrollH)
  menu.scroll:SetPoint("TOPLEFT", 8, -40)
  menu.scroll:SetPoint("BOTTOMRIGHT", -8, 8)
  menu._measure = menu:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  menu._measure:Hide()
  activityMenu = menu
  return menu
end

local function activityLabelWidth(menu, text)
  local fs = menu and menu._measure
  if not fs then return 180 end
  if Theme and Theme.fonts and Theme.fonts.body then
    fs:SetFontObject(Theme.fonts.body)
  end
  fs:SetText(tostring(text or ""))
  local w = 0
  if fs.GetUnboundedStringWidth then
    w = fs:GetUnboundedStringWidth() or 0
  elseif fs.GetStringWidth then
    w = fs:GetStringWidth() or 0
  end
  return w
end

openActivityMenu = function(p)
  local cat = currentCategory()
  if not cat or not activityPrompt(cat.name) then return end
  if categoryMenu then categoryMenu:Hide() end
  local menu = ensureActivityMenu()
  if menu.levelBtn and menu.levelBtn.SetSelected then
    menu.levelBtn:SetSelected(levelOnly)
  end
  local acts = listSelectableActivities()
  local child = menu.scroll and menu.scroll.child
  if not child then return end
  local maxNeed = 220
  for _, act in ipairs(acts) do
    local nameW = activityLabelWidth(menu, act.rawName or act.name)
    local bandW = activityLabelWidth(menu, act.band ~= "" and ("（" .. act.band .. "）") or "")
    local need = nameW + bandW + 56
    if need > maxNeed then maxNeed = need end
  end
  local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1024
  local menuW = math.max(280, math.min(math.floor(uiW - 80), math.ceil(maxNeed) + 28))
  menu:SetWidth(menuW)
  local scrollW = menuW - 16
  local rowW = scrollW - 16
  if menu.scroll.SetWidth then menu.scroll:SetWidth(scrollW) end
  if child.SetWidth then child:SetWidth(rowW + 8) end
  if menu.scroll.SyncChildWidth then menu.scroll:SyncChildWidth() end
  for i, act in ipairs(acts) do
    local row = menu.rows[i]
    if not row then
      row = Widgets:Button(child, "", rowW, 24)
      menu.rows[i] = row
    end
    -- 名字与等级左右分开，避免长串挤在一起换行
    setButtonLabel(row, act.rawName or act.name)
    if row.label then
      if row.label.SetWordWrap then row.label:SetWordWrap(false) end
      if row.label.SetNonSpaceWrap then row.label:SetNonSpaceWrap(false) end
      if row.label.SetMaxLines then pcall(row.label.SetMaxLines, row.label, 1) end
      row.label:ClearAllPoints()
      row.label:SetPoint("LEFT", 10, 0)
      row.label:SetJustifyH("LEFT")
      row.label:SetJustifyV("MIDDLE")
      row.label:SetHeight(24)
    end
    if not row.levelFs and Widgets then
      row.levelFs = Widgets:Text(row, "small", "", "muted")
    end
    if row.levelFs then
      local band = act.band
      if band and band ~= "" then
        row.levelFs:SetText("（" .. band .. "）")
        row.levelFs:ClearAllPoints()
        row.levelFs:SetPoint("RIGHT", -10, 0)
        row.levelFs:Show()
        if row.label then
          row.label:SetPoint("RIGHT", row.levelFs, "LEFT", -6, 0)
        end
      else
        row.levelFs:SetText("")
        row.levelFs:Hide()
        if row.label then
          row.label:SetPoint("RIGHT", -10, 0)
        end
      end
    elseif row.label then
      row.label:SetPoint("RIGHT", -10, 0)
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 4, -((i - 1) * ACTIVITY_MENU_ROW_H))
    row:SetWidth(rowW)
    row:SetHeight(24)
    row._actId = act.id
    row._actName = act.name
    row._actRawName = act.rawName or act.name
    if row.SetSelected then row:SetSelected(selectedActivities[act.id] and true or false) end
    row:SetScript("OnClick", function(self)
      local id = self._actId
      if selectedActivities[id] then
        selectedActivities[id] = nil
        selectedActivityNames[id] = nil
      else
        selectedActivities[id] = true
        -- 工具栏展示用短名；完整带等级名只留在弹层里
        selectedActivityNames[id] = self._actRawName or self._actName
      end
      if self.SetSelected then self:SetSelected(selectedActivities[id] and true or false) end
      saveLfgPicks()
      syncLfgPickers(p)
    end)
    row:Show()
  end
  for i = #acts + 1, #menu.rows do menu.rows[i]:Hide() end
  local visibleRows = math.min(ACTIVITY_MENU_VISIBLE, math.max(1, #acts))
  menu:SetHeight(activityMenuHeight(visibleRows))
  if menu.scroll.SetContentHeight then
    menu.scroll:SetContentHeight(math.max(ACTIVITY_MENU_ROW_H, #acts * ACTIVITY_MENU_ROW_H))
  end
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", p.actBtn, "BOTTOMLEFT", 0, -4)
  menu:Show()
end

local function paintPartyBar(p)
  if not p or not p.partyText then return end
  local tank, heal, dps, total = partyRoleCounts()
  p.partyText:SetText(string.format(
    "当前队伍 %d 人 · 坦 %d · 疗 %d · 伤 %d",
    total, tank, heal, dps
  ))
end

local function ensureLfgLoading(p)
  if not p then return nil end
  if p.loading then return p.loading end
  local parent = p.list or p
  local overlay = CreateFrame("Frame", nil, parent)
  overlay:EnableMouse(true)
  overlay:Hide()
  local bg = overlay:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  local c = Theme and Theme:Color("background") or { 0.08, 0.1, 0.12, 1 }
  bg:SetColorTexture(c[1], c[2], c[3], 0.82)
  local spinner = overlay:CreateTexture(nil, "ARTWORK")
  spinner:SetSize(36, 36)
  spinner:SetPoint("CENTER", 0, 12)
  spinner:SetTexture("Interface\\Buttons\\UI-RefreshButton")
  local ag = spinner:CreateAnimationGroup()
  local rot = ag:CreateAnimation("Rotation")
  rot:SetDegrees(-360)
  rot:SetDuration(0.85)
  ag:SetLooping("REPEAT")
  overlay.spinner = spinner
  overlay.spinAnim = ag
  local tip = Widgets:Text(overlay, "body", "正在搜索队伍…", "text")
  tip:SetPoint("TOP", spinner, "BOTTOM", 0, -10)
  tip:SetJustifyH("CENTER")
  overlay.tip = tip
  p.loading = overlay
  return overlay
end

local function setLfgLoading(p, on)
  if not p then return end
  local overlay = ensureLfgLoading(p)
  if not overlay then return end
  if on then
    local host = p.list or p
    if overlay:GetParent() ~= host then
      overlay:SetParent(host)
    end
    overlay:ClearAllPoints()
    overlay:SetAllPoints(host)
    overlay:SetFrameStrata(host:GetFrameStrata() or "MEDIUM")
    overlay:SetFrameLevel((host:GetFrameLevel() or 1) + 50)
    overlay:Show()
    overlay:Raise()
    if overlay.spinAnim then
      overlay.spinAnim:Stop()
      overlay.spinAnim:Play()
    end
    if overlay.tip then
      overlay.tip:SetText(searchWait.stalled and "服务器响应较慢，仍在等待…" or "正在搜索队伍…")
    end
    if p.status then p.status:SetText(searchStatusText()) end
  else
    if overlay.spinAnim then overlay.spinAnim:Stop() end
    overlay:Hide()
  end
end

local function showLfgRowTooltip(owner, row)
  if not owner or not row then return end
  local members = collectListingMembers(row.id, row.info)
  -- 再标一次队长，避免悬停时漏掉队长图标
  local leaderKey = bareName(row.leader or (row.info and row.info.leaderName) or ""):lower()
  if leaderKey ~= "" then
    local marked = false
    for _, m in ipairs(members) do
      local key = bareName(publicString(m.namePlain or m.name) or ""):lower()
      if key ~= "" and key == leaderKey then
        m.isHost = true
        marked = true
      end
    end
    if not marked then
      for _, m in ipairs(members) do
        if m.isHost then
          marked = true
          break
        end
      end
    end
    if not marked and #members > 0 then
      members[1].isHost = true
    end
  end
  local info = row.info
  local n = math.max(#members, tonumber(info and info.numMembers) or 0)
  local actNames = activityNamesList(info and info.activityIDs)
  local head = string.format("队伍 · %d 人", n)
  local preLines = {}
  if #actNames > 0 then
    preLines[#preLines + 1] = { text = "活动", r = 0.7, g = 0.75, b = 0.8 }
    for i = 1, #actNames do
      preLines[#preLines + 1] = { text = "· " .. actNames[i], r = 1, g = 0.92, b = 0.7, wrap = true }
    end
  else
    preLines[#preLines + 1] = { text = activityLabelFull(info and info.activityIDs), r = 1, g = 0.92, b = 0.7, wrap = true }
  end
  local ps = playstyleLabel(info)
  if ps ~= "" then
    preLines[#preLines + 1] = { text = "风格：" .. ps, r = 0.75, g = 0.8, b = 0.85 }
  end
  local req = tonumber(info and info.requiredItemLevel) or 0
  if req > 0 then
    preLines[#preLines + 1] = { text = "装等≥" .. tostring(math.floor(req)), r = 0.75, g = 0.8, b = 0.85 }
  end
  local leaderArea = leaderAreaOf(members)
  if leaderArea ~= "" then
    preLines[#preLines + 1] = { text = leaderArea, r = 0.75, g = 0.8, b = 0.85 }
  end
  local note = fullComment(info, row.id)
  local rawNote = info and info.comment
  local hasSecretNote = rawNote and rawNote ~= "" and publicString(rawNote) == ""
  if note ~= "" then
    preLines[#preLines + 1] = { text = "说明", r = 0.7, g = 0.75, b = 0.8 }
    preLines[#preLines + 1] = { text = note, r = 0.9, g = 0.9, b = 0.9, wrap = true }
  elseif hasSecretNote then
    preLines[#preLines + 1] = { text = "说明", r = 0.7, g = 0.75, b = 0.8 }
    preLines[#preLines + 1] = { text = rawNote, secret = true, wrap = true }
  end
  if row.selfParty ~= 1 and row.leader and row.leader ~= "" then
    preLines[#preLines + 1] = { text = lfgSkip.hintLine(), r = 1, g = 0.25, b = 0.25, wrap = true }
  end
  if WGA.MemberPaint and WGA.MemberPaint.showDualListingTooltip then
    WGA.MemberPaint.showDualListingTooltip(owner, {
      title = head,
      leftLines = preLines,
      members = members,
    })
    return
  end
  if WGA.MemberPaint and WGA.MemberPaint.showMembersListTooltip then
    WGA.MemberPaint.showMembersListTooltip(owner, members, head, "ANCHOR_CURSOR", { preLines = preLines })
    return
  end
end

local function ensureResultLine(p, i, listW)
  local line = resultLines[i]
  if line then return line end
  line = Widgets:Row(p.list.child, listW, RESULT_ROW_H)
  line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  line:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      lfgSkip.skipRow(self._row, p)
      return
    end
    selectedResultId = self._rid
    paintResults(p, { immediate = true })
  end)
  -- 弹框由 MemberPaint 双列 tip 的 OnUpdate 在移出/关面板时关闭，避免 OnLeave 抢跑闪退
  if line.HookScript then
    line:HookScript("OnEnter", function(self)
      if self._row then showLfgRowTooltip(self, self._row) end
    end)
  else
    local prevEnter = line:GetScript("OnEnter")
    line:SetScript("OnEnter", function(self, ...)
      if prevEnter then prevEnter(self, ...) end
      if self._row then showLfgRowTooltip(self, self._row) end
    end)
  end
  line.whisperBtn = Widgets:Button(line, "密语", 48, 22)
  line.whisperBtn:SetContained(true)
  line.whisperBtn:SetPoint("RIGHT", -8, 0)
  line.whisperBtn:SetScript("OnClick", function(self)
    local parent = self:GetParent()
    local r = parent and parent._row
    if not r or not r.leader or r.leader == "" then
      print("|cffff6666WGA|r 无法密语：队长名为空")
      return
    end
    local msg = buildWhisper(r.info)
    if type(SendChatMessage) == "function" then
      pcall(SendChatMessage, msg, "WHISPER", nil, r.leader)
      markContacted(r.leader)
      markWhispered(r.leader)
      print("|cff33ff99WGA|r 已密语 " .. tostring(r.leader))
      paintResults(p, { immediate = true })
    end
  end)
  -- 举报广告：提交给客户端，同时写入本地黑名单（持久隐藏）
  line.reportBtn = Widgets:Button(line, "举报", 48, 22)
  line.reportBtn:SetPoint("RIGHT", line.whisperBtn, "LEFT", -4, 0)
  line.reportBtn:Hide()
  line.reportBtn:SetScript("OnClick", function(self)
    local parent = self:GetParent()
    local r = parent and parent._row
    if not r or not r.id then
      print("|cffff6666WGA|r 无法举报：缺少挂牌 ID")
      return
    end
    local ok, err = reportListingAd(r.id, r.leader)
    local name = r.leader or ""
    local blocked = false
    if name ~= "" then
      local okB = addBlacklist(name)
      if okB then
        blocked = true
        saveLfgPicks()
      end
    end
    if ok then
      print("|cff33ff99WGA|r 已举报广告" .. (blocked and ("，并拉黑 " .. tostring(name)) or "")
        .. "（客户端会立即屏蔽该队伍）")
    else
      print("|cffff6666WGA|r 举报失败：" .. tostring(err)
        .. (blocked and ("；已仅本地拉黑 " .. tostring(name)) or ""))
    end
    if p.filterPanel then syncFilterPanelUI(p.filterPanel) end
    paintResults(p, { immediate = true })
  end)
  line.inviteBtn = Widgets:Button(line, "邀请", 48, 22)
  line.inviteBtn:SetContained(true)
  line.inviteBtn:SetPoint("RIGHT", line.reportBtn, "LEFT", -4, 0)
  line.inviteBtn:Hide()
  line.inviteBtn:SetScript("OnClick", function(self)
    local parent = self:GetParent()
    local r = parent and parent._row
    local name = r and r.leader
    if not name or name == "" then
      print("|cffff6666WGA|r 无法邀请：队长名为空")
      return
    end
    local ok, err = pcall(function()
      if type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" then
        C_PartyInfo.InviteUnit(name)
      elseif type(InviteUnit) == "function" then
        InviteUnit(name)
      else
        error("当前客户端无邀请 API")
      end
    end)
    if ok then
      print("|cff33ff99WGA|r 已邀请 " .. tostring(name))
    else
      print("|cffff6666WGA|r 邀请失败：" .. tostring(err))
    end
  end)
  resultLines[i] = line
  return line
end

local function rowHasListingNote(row)
  if not row then return false, "" end
  local info = row.info
  local name, comment = listingNameComment(row.id, info)
  local note = comment
  if note == "" then note = name end
  if note ~= "" then return true, note end
  local raw = info and info.comment
  if raw and raw ~= "" and publicString(raw) == "" then
    return true, raw
  end
  return false, ""
end

-- 返回本行占用高度（含间距），yTop 为当前顶部偏移（负数坐标系）
local function paintOneResultRow(p, row, i, listW, yTop)
  local line = ensureResultLine(p, i, listW)
  local hasNote, noteText = rowHasListingNote(row)
  local rowH = hasNote and RESULT_ROW_H or RESULT_ROW_H_SINGLE
  yTop = yTop or 0
  line:SetHeight(rowH)
  line._rid = row.id
  line._row = row
  line._rowH = rowH
  line:ClearAllPoints()
  line:SetPoint("TOPLEFT", 0, yTop)
  line:SetWidth(listW)
  if line.SetWhispered then line:SetWhispered(isWhispered(row.leader)) end
  local info = row.info
  local title = activityLabel(info.activityIDs)
  if type(info.activityIDs) == "table" and info.activityIDs[1] and type(C_LFGList.GetActivityInfoTable) == "function" then
    local ainfo = C_LFGList.GetActivityInfoTable(info.activityIDs[1])
    local band = levelBandText(ainfo)
    if band and not tostring(title):find(band, 1, true) then
      title = title .. "（" .. band .. "）"
    end
  end
  local members = collectListingMembers(row.id, info)
  local bits = {}
  local leaderArea = leaderAreaOf(members)
  if leaderArea ~= "" then bits[#bits + 1] = leaderArea end
  local req = tonumber(info.requiredItemLevel) or 0
  if req > 0 then bits[#bits + 1] = "装等≥" .. tostring(math.floor(req)) end
  if row.selfParty == 1 then bits[#bits + 1] = "自己" end
  if row.contacted then bits[#bits + 1] = "已联系" end
  if #bits > 0 then
    line.title:SetText(tostring(title) .. " · " .. table.concat(bits, " · "))
  else
    line.title:SetText(tostring(title))
  end
  local nMembers = tonumber(info and info.numMembers)
  if not nMembers or nMembers < 1 then nMembers = #members end
  local showWhisper = row.leader ~= ""
  local showReport = showWhisper and row.selfParty ~= 1
  -- 仅单人挂牌显示邀请（方便直接拉进自己队）
  local showInvite = showWhisper and row.selfParty ~= 1 and nMembers == 1
  -- 按钮 / 职责图标与标题同一行置顶；有说明时另起一行
  local btnTopY = hasNote and -7 or -9
  local rightPad = 8
  if line.whisperBtn then
    if showWhisper then
      line.whisperBtn:ClearAllPoints()
      line.whisperBtn:SetPoint("TOPRIGHT", -8, btnTopY)
      line.whisperBtn:Show()
      rightPad = rightPad + 56
    else
      line.whisperBtn:Hide()
    end
  end
  if line.reportBtn then
    if showReport then
      line.reportBtn:ClearAllPoints()
      if showWhisper and line.whisperBtn then
        line.reportBtn:SetPoint("TOPRIGHT", line.whisperBtn, "TOPLEFT", -4, 0)
      else
        line.reportBtn:SetPoint("TOPRIGHT", -8, btnTopY)
      end
      line.reportBtn:Show()
      rightPad = rightPad + 52
    else
      line.reportBtn:Hide()
    end
  end
  if line.inviteBtn then
    if showInvite then
      line.inviteBtn:ClearAllPoints()
      if showReport and line.reportBtn then
        line.inviteBtn:SetPoint("TOPRIGHT", line.reportBtn, "TOPLEFT", -4, 0)
      elseif showWhisper and line.whisperBtn then
        line.inviteBtn:SetPoint("TOPRIGHT", line.whisperBtn, "TOPLEFT", -4, 0)
      else
        line.inviteBtn:SetPoint("TOPRIGHT", -8, btnTopY)
      end
      line.inviteBtn:Show()
      rightPad = rightPad + 52
    else
      line.inviteBtn:Hide()
    end
  end
  local btnPad = rightPad
  local titleReserve = btnPad
  if WGA.MemberPaint and WGA.MemberPaint.paintRowMembers then
    titleReserve = WGA.MemberPaint.paintRowMembers(line, members, btnPad, {
      noBg = true,
      noMeta = true,
      showLevel = true,
      alignTop = true,
    }) or btnPad
  end
  if line.title then
    line.title:ClearAllPoints()
    line.title:SetPoint("TOPLEFT", 12, -8)
    line.title:SetPoint("TOPRIGHT", -titleReserve, -8)
    line.title:SetHeight(16)
    line.title:Show()
  end
  if line.sub then
    if hasNote then
      local plain = type(noteText) == "string" and noteText or ""
      if plain ~= "" and publicString(plain) ~= "" then
        line.sub:SetText(safeComment(info, row.id))
      else
        line.sub:SetText(" ")
      end
      line.sub:ClearAllPoints()
      line.sub:SetPoint("BOTTOMLEFT", 12, 8)
      line.sub:SetPoint("BOTTOMRIGHT", -btnPad, 8)
      line.sub:SetHeight(14)
      line.sub:Show()
      local rawNote = info and info.comment
      if rawNote and rawNote ~= "" and publicString(rawNote) == "" and line.sub.SetFormattedText then
        pcall(line.sub.SetFormattedText, line.sub, "%s", rawNote)
      end
    else
      line.sub:SetText("")
      line.sub:Hide()
    end
  end
  if line.SetSelected then line:SetSelected(row.id == selectedResultId) end
  line:Show()
  return rowH + RESULT_ROW_GAP
end

local function updateResultStatus(p, rows, totalFound, shown)
  if not p or not p.status then return end
  if searching then
    p.status:SetText(searchStatusText())
    return
  end
  local more = ""
  if tonumber(totalFound) and tonumber(totalFound) > #rows then
    more = string.format(" / 共 %d", tonumber(totalFound))
  end
  if shown and shown < #rows then
    p.status:SetText(string.format("加载 %d/%d%s · 类别 %s", shown, #rows, more, tostring(selectedCategoryId or "-")))
  else
    p.status:SetText(string.format("显示 %d%s · 类别 %s", #rows, more, tostring(selectedCategoryId or "-")))
  end
end

-- 列表滚动位置：刷新（手动刷新 / 搜索结果返回）后回到顶部；
-- 其余就地重画（选中行、标已联系等）沿用当前滚动位置
local function listScrollOf(p)
  local scroll = p and p.list and p.list.scroll
  if not scroll or not scroll.GetVerticalScroll then return nil end
  return scroll:GetVerticalScroll() or 0
end

local function restoreListScroll(p, want)
  local scroll = p and p.list and p.list.scroll
  if not scroll or want == nil or not scroll.SetVerticalScroll then return end
  if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
  local maxY = (scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange()) or 0
  scroll:SetVerticalScroll(math.max(0, math.min(maxY, want)))
end

local function paintResultBatches(p, rows, totalFound, startIdx, token)
  if token ~= paintBatchToken then return end
  if not p or not p.list or not p:IsShown() then
    setLfgLoading(p, false)
    return
  end
  local listW = (p.list.child and p.list.child:GetWidth()) or 700
  local stop = math.min(#rows, startIdx + PAINT_BATCH_SIZE - 1)
  local yTop = p._paintYTop or 0
  for i = startIdx, stop do
    yTop = yTop - paintOneResultRow(p, rows[i], i, listW, yTop)
  end
  p._paintYTop = yTop
  p.list:SetContentHeight(math.max(RESULT_ROW_H_SINGLE, -yTop))
  -- 分批绘制期间沿用同一个目标位置（刷新后为 0：顶部），避免中途位置跳动
  restoreListScroll(p, p._keepScroll)
  updateResultStatus(p, rows, totalFound, stop)
  -- 第一批出来就关转圈，后面几批后台继续补
  if startIdx == 1 then
    setLfgLoading(p, false)
  end
  if stop >= #rows then
    for i = #rows + 1, #resultLines do resultLines[i]:Hide() end
    updateResultStatus(p, rows, totalFound, #rows)
    return
  end
  local function nextBatch()
    paintResultBatches(p, rows, totalFound, stop + 1, token)
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(PAINT_BATCH_GAP, nextBatch)
  else
    nextBatch()
  end
end

-- 仅按当前筛选重画已有搜索结果，不重新向服务器拉取
local function refilterLocalResults(p)
  if not p or not p.list or not p:IsShown() then return end
  paintResults(p, { immediate = true })
end

paintResults = function(p, opts)
  if not p or not p.list then return end
  opts = opts or {}
  cancelPaintBatch()
  local token = paintBatchToken
  -- 刷新（手动刷新 / 搜索结果返回）由 doSearch 标记回到顶部；
  -- 其余就地重画沿用当前位置，避免点选行时列表跳回顶部
  local scrollTop = opts.scrollTop
  if scrollTop == nil then scrollTop = p._scrollTopNextPaint end
  -- 搜索中只是抬遮罩、不画行，标记留到结果返回那次重画再用
  if not searching then p._scrollTopNextPaint = nil end
  local keepScroll
  if scrollTop then
    keepScroll = 0
  else
    keepScroll = opts.keepScroll
    if keepScroll == nil then keepScroll = listScrollOf(p) end
  end
  p._keepScroll = keepScroll
  for _, line in ipairs(resultLines) do line:Hide() end
  local rows, totalFound = collectResults()
  local listW = (p.list.child and p.list.child:GetWidth()) or 700
  if #rows == 0 then
    if p.empty then
      local tip = "暂无列表"
      if not apiReady() then
        tip = "当前客户端未开放寻求组队 API"
      elseif searching then
        if searchWait.stalled then
          tip = "服务器还没返回结果，仍在等待…\n可以再点一次「刷新」重试。"
        else
          tip = "正在搜索…"
        end
      else
        if searchWait.finished then
          tip = "本次搜索没有符合条件的队伍\n可以放宽筛选条件后重新刷新。"
        elseif searchWait.stalled then
          tip = "上次搜索没等到服务器返回结果\n可以再点一次「刷新」重试。"
        else
          tip = "选好类别和活动后点右侧「刷新」"
        end
      end
      p.empty:SetText(tip)
      p.empty:Show()
    end
    p.list:SetContentHeight(40)
    restoreListScroll(p, keepScroll)
    if p.status then
      if searching then
        p.status:SetText(searchStatusText())
      elseif searchWait.finished then
        p.status:SetText("0 条结果")
      elseif searchWait.stalled then
        p.status:SetText("未收到服务器结果")
      else
        p.status:SetText("尚未搜索")
      end
    end
    if not searching then setLfgLoading(p, false) end
    return
  end
  if p.empty then p.empty:Hide() end
  -- 搜索中只抬遮罩，不在旧数据上全量重绘
  if searching then
    setLfgLoading(p, true)
    updateResultStatus(p, rows, totalFound, 0)
    return
  end
  local immediate = opts.immediate or #rows <= PAINT_BATCH_SIZE
  if immediate then
    local yTop = 0
    for i, row in ipairs(rows) do
      yTop = yTop - paintOneResultRow(p, row, i, listW, yTop)
    end
    for i = #rows + 1, #resultLines do resultLines[i]:Hide() end
    p.list:SetContentHeight(math.max(RESULT_ROW_H_SINGLE, -yTop))
    restoreListScroll(p, keepScroll)
    updateResultStatus(p, rows, totalFound, #rows)
    setLfgLoading(p, false)
    return
  end
  p._paintYTop = 0
  paintResultBatches(p, rows, totalFound, 1, token)
end

local function setRefreshEnabled(on)
  if lfgPanel and lfgPanel.refreshBtn and lfgPanel.refreshBtn.SetEnabled then
    lfgPanel.refreshBtn:SetEnabled(on and true or false)
  end
end

--- 等待超时：不再死等事件。解锁刷新按钮并给用户「仍在等待」的提示，
--- 结果真回来时 event 仍会照常结束等待并绘制。
local function armSearchTimeout(p, seq)
  if not (C_Timer and C_Timer.After) then return end
  C_Timer.After(searchWait.timeout, function()
    if seq ~= searchWait.seq or not searching then return end
    searchWait.stalled = true
    setRefreshEnabled(true)
    if not lfgPanel or not lfgPanel:IsShown() then return end
    if lfgPanel.status then lfgPanel.status:SetText(searchStatusText()) end
    if lfgPanel.loading and lfgPanel.loading.tip then
      lfgPanel.loading.tip:SetText("服务器响应较慢，仍在等待…")
    end
    if lfgPanel.empty and lfgPanel.empty:IsShown() then
      lfgPanel.empty:SetText("服务器还没返回结果，仍在等待…\n可以再点一次「刷新」重试。")
    end
  end)
end

doSearch = function(p)
  -- 上一次刷新结果出来前，重复刷新一律忽略，避免叠搜把界面卡死；
  -- 但等太久（可能被客户端节流 / 事件丢失）时必须允许重新发起，否则会一直「点刷新没反应」
  local startedNow = nowSeconds()
  if searching then
    local waited = startedNow - (searchWait.startedAt or 0)
    if not searchWait.stalled and waited < searchWait.retryGap then
      return
    end
  end
  if paintPending then
    return
  end
  -- 刷新后列表回到顶部
  if p then p._scrollTopNextPaint = true end
  if not apiReady() then
    print("|cffff6666WGA|r 寻求组队 API 不可用")
    paintResults(p, { immediate = true })
    return
  end
  if not selectedCategoryId then
    currentCategory()
    if p then syncLfgPickers(p) end
  end
  if not selectedCategoryId then
    print("|cffff6666WGA|r 无可用类别")
    if p then p._scrollTopNextPaint = nil end
    return
  end
  cancelPaintBatch()
  paintPending = false
  searching = true
  searchWait.seq = searchWait.seq + 1
  searchWait.startedAt = startedNow
  searchWait.stalled = false
  searchWait.finished = false
  local seq = searchWait.seq
  setLfgLoading(p, true)
  if p and p.status then p.status:SetText(searchStatusText()) end
  setRefreshEnabled(false)
  -- 搜索前不重绘旧列表（否则转圈会先被全量绘制卡死几秒）
  local actIds = selectedActivityIdList()
  -- 必须在硬件事件（按钮点击）内调用；禁止定时器搜
  local ok, canSearch = pcall(function()
    if #actIds > 0 then
      return C_LFGList.Search(selectedCategoryId, 0, 0, nil, false, nil, actIds)
    end
    return C_LFGList.Search(selectedCategoryId)
  end)
  if not ok then
    searching = false
    setLfgLoading(p, false)
    setRefreshEnabled(true)
    print("|cffff6666WGA|r 搜索失败：" .. tostring(canSearch))
    paintResults(p, { immediate = true })
    return
  end
  -- 有些客户端在搜索被节流时直接返回 false，且不发任何事件：
  -- 不能一直挂着「搜索中」，否则后续刷新永远被忽略
  if canSearch == false then
    searching = false
    searchWait.finished = true
    setLfgLoading(p, false)
    setRefreshEnabled(true)
    if p and p.status then p.status:SetText("客户端限制了搜索频率，请稍后再试") end
    print("|cffff6666WGA|r 搜索被客户端限制，请稍后再点「刷新」")
    return
  end
  armSearchTimeout(p, seq)
end

local function schedulePaint()
  if not lfgPanel or not lfgPanel:IsShown() then return end
  if paintPending then return end
  paintPending = true
  local function run()
    paintPending = false
    searching = false
    searchWait.stalled = false
    searchWait.finished = true
    setRefreshEnabled(true)
    if lfgPanel and lfgPanel:IsShown() then
      -- 分批绘制：第 1 批 10 条画完再关转圈，其余 3 批随后补上
      setLfgLoading(lfgPanel, true)
      paintResults(lfgPanel)
    else
      setLfgLoading(lfgPanel, false)
    end
  end
  -- 合并同一帧内多次结果事件，避免逐条重绘把客户端卡死
  if C_Timer and C_Timer.After then
    C_Timer.After(0.15, run)
  else
    run()
  end
end

-- 高峰期服务器会逐条慢慢回结果（不等到整轮结束）。自带界面此时已经能看到队伍，
-- 所以收到逐条结果就结束「等待中」状态，并按节流重绘，不再一直转圈。
local function onSearchResultUpdated()
  local now = nowSeconds()
  if searching then
    searching = false
    searchWait.stalled = false
    searchWait.finished = true
    setRefreshEnabled(true)
    if lfgPanel and lfgPanel:IsShown() then setLfgLoading(lfgPanel, false) end
  end
  -- 只在本轮搜索附近重绘，避免系统自带界面刷新时也连带重画
  if now - (searchWait.startedAt or 0) > searchWait.window then return end
  if paintPending or slowResultPaint.queued then return end
  slowResultPaint.queued = true
  local wait = slowResultPaint.gap - (now - (slowResultPaint.at or 0))
  if wait < 0 then wait = 0 end
  local function run()
    slowResultPaint.queued = false
    slowResultPaint.at = nowSeconds()
    if paintPending then return end
    if not lfgPanel or not lfgPanel:IsShown() then return end
    paintResults(lfgPanel)
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(wait, run)
  else
    run()
  end
end

local function bindEvents()
  if eventFrame then return end
  eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
  -- 逐条结果事件：只做节流重绘（见 onSearchResultUpdated），避免每条都全量重绘把客户端卡死；
  -- 老客户端没有这个事件，注册失败就跳过（其余路径仍靠 RESULTS_RECEIVED）
  pcall(eventFrame.RegisterEvent, eventFrame, "LFG_LIST_SEARCH_RESULT_UPDATED")
  eventFrame:RegisterEvent("LFG_LIST_SEARCH_FAILED")
  eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
  eventFrame:SetScript("OnEvent", function(_, event)
    if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
      schedulePaint()
    elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
      onSearchResultUpdated()
    elseif event == "LFG_LIST_SEARCH_FAILED" then
      searching = false
      paintPending = false
      searchWait.stalled = false
      searchWait.finished = true
      setRefreshEnabled(true)
      if lfgPanel and lfgPanel:IsShown() then
        setLfgLoading(lfgPanel, false)
        if lfgPanel.status then lfgPanel.status:SetText("搜索失败") end
        paintResults(lfgPanel)
      end
      print("|cffff6666WGA|r 寻求组队搜索失败")
    elseif event == "GROUP_ROSTER_UPDATE" then
      if lfgPanel and lfgPanel:IsShown() then paintPartyBar(lfgPanel) end
    end
  end)
end

function WGA.HideLfgPanel()
  paintPending = false
  searching = false
  -- 保留 searchWait.finished / stalled：重开后空列表的提示要能说清「确实没结果」还是「上次没等到返回」
  cancelPaintBatch()
  hideLfgMenus()
  if WGA.MemberPaint and WGA.MemberPaint.hideMemberTooltip then
    WGA.MemberPaint.hideMemberTooltip()
  end
  if lfgPanel then
    setRefreshEnabled(true)
    setLfgLoading(lfgPanel, false)
    lfgPanel:Hide()
  end
end

function WGA.GetLfgPanel()
  return lfgPanel
end

function WGA.RefreshLfgPanel()
  if not lfgPanel or not lfgPanel:IsShown() then return end
  syncLfgPickers(lfgPanel)
  layoutLfgBody(lfgPanel)
  paintPartyBar(lfgPanel)
  paintResults(lfgPanel)
end

--- 窗口移动 / 缩放 / 关窗重开后重摆筛选浮层，并按 filterOpen 同步浮层与按钮状态
function WGA.RefreshLfgFilterPosition()
  if not lfgPanel then return end
  refreshFilterOverlay(lfgPanel)
end

function WGA.MountLfgPanel(parent)
  if lfgPanel then return lfgPanel end
  if not Widgets or not Theme then return nil end
  ensureDb()
  loadLfgPicks()
  bindEvents()
  loadGroupFinder()

  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()
  p:HookScript("OnHide", function()
    if WGA.MemberPaint and WGA.MemberPaint.hideMemberTooltip then
      WGA.MemberPaint.hideMemberTooltip()
    end
    -- 只有小窗浮层（挂在 UIParent 下）需要手动收起；大窗浮层是 p 的子级，
    -- 会随面板一起隐藏并保留自身显示状态，重开时自动复原
    if compactMode and p.filterPanel then p.filterPanel:Hide() end
  end)
  -- 面板的显示入口不止一处（切页签、切大小窗、关窗重开、父框重新显示），
  -- 显示后统一按 filterOpen 复原浮层，避免「按钮按下但浮层不显示」
  p:HookScript("OnShow", function()
    refreshFilterOverlay(p)
    if C_Timer and C_Timer.After then
      C_Timer.After(0, function()
        if p:IsShown() then refreshFilterOverlay(p) end
      end)
    end
  end)

  p.catBtn = Widgets:Button(p, "地下城", 120, TOOL_H)
  Widgets:AttachCaret(p.catBtn, 12)
  p.catBtn:SetScript("OnClick", function()
    if categoryMenu and categoryMenu:IsShown() then
      categoryMenu:Hide()
      return
    end
    openCategoryMenu(p)
  end)

  p.actBtn = Widgets:Button(p, "选择地下城", ACT_BTN_W, TOOL_H)
  Widgets:AttachCaret(p.actBtn, 12)
  p.actBtn:SetScript("OnClick", function()
    if activityMenu and activityMenu:IsShown() then
      activityMenu:Hide()
      return
    end
    openActivityMenu(p)
  end)

  -- 搜索区域左侧：精确匹配（结果中的活动必须与已选活动完全一致）
  p.exactMatchCheck = Widgets:Check(p, "精确匹配")
  p.exactMatchCheck:SetSize(96, TOOL_H)
  p.exactMatchCheck:EnableMouse(true)
  p.exactMatchCheck:SetChecked(lfgFilter.exactMatch and true or false)
  p.exactMatchCheck:SetOnClick(function()
    lfgFilter.exactMatch = p.exactMatchCheck:GetChecked() and true or false
    saveLfgPicks()
    paintResults(p, { immediate = true })
  end)
  local exactTip = "只显示活动与已勾选项目完全一致的队伍（不多不少）。\n勾选多个活动时，队伍必须同时包含全部所选活动。"
  attachLfgTooltip(p.exactMatchCheck, "精确匹配", exactTip)
  attachLfgTooltip(p.exactMatchCheck.box, "精确匹配", exactTip)

  -- 精确匹配右侧：自动接受密语申请窗口内（设置可调）的队长发来的邀请
  p.autoAcceptCheck = Widgets:Check(p, "自动接受邀请")
  p.autoAcceptCheck:SetSize(116, TOOL_H)
  p.autoAcceptCheck:EnableMouse(true)
  p.autoAcceptCheck:SetChecked(autoAcceptInvite and true or false)
  p.autoAcceptCheck:SetOnClick(function()
    autoAcceptInvite = p.autoAcceptCheck:GetChecked() and true or false
    saveLfgPicks()
  end)
  local autoAcceptTip = "你申请过的队长邀请你时,自动接受邀请"
  attachLfgTooltip(p.autoAcceptCheck, "自动接受邀请", autoAcceptTip)
  attachLfgTooltip(p.autoAcceptCheck.box, "自动接受邀请", autoAcceptTip)

  p.filterBtn = Widgets:Button(p, "筛选", 64, TOOL_H)
  p.filterBtn:SetScript("OnClick", function()
    hideLfgMenus()
    filterOpen = not filterOpen
    if filterOpen then
      local fp = p.filterPanel
      if fp and fp.showFilterTab then
        fp.showFilterTab((ensureDb().filter_tab) or "filter")
      else
        syncFilterPanelUI(fp)
      end
    end
    saveLfgPicks()
    layoutLfgBody(p)
  end)

  p.refreshBtn = Widgets:Button(p, "刷新", 64, TOOL_H)
  p.refreshBtn:SetContained(true)
  p.refreshBtn:SetScript("OnClick", function()
    hideLfgMenus()
    doSearch(p)
  end)

  p.createBtn = Widgets:Button(p, "创建寻求组队", 112, TOOL_H)
  p.createBtn:SetContained(true)
  p.createBtn:SetScript("OnClick", function()
    hideLfgMenus()
    if not openSystemListing() then
      print("|cffff6666WGA|r 无法打开系统预创建队伍面板")
    end
  end)

  p.list = Widgets:ScrollArea(p, 700, 400)
  p.empty = Widgets:Text(p, "small", "", "muted")
  p.empty:SetPoint("TOPLEFT", p.list, "TOPLEFT", 12, -12)
  p.empty:SetPoint("RIGHT", p.list, "RIGHT", -12, 0)
  p.empty:SetJustifyH("LEFT")
  if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end
  ensureLfgLoading(p)

  p.filterPanel = Widgets:Panel(p)
  p.filterPanel:SetWidth(FILTER_W)
  p.filterPanel:SetPoint("TOPRIGHT", 0, -TOOL_ROW)
  p.filterPanel:SetPoint("BOTTOMRIGHT", 0, 0)
  p.filterPanel:Hide()

  local fp = p.filterPanel
  local bodyW = FILTER_W - 16
  local LABEL_LINE, LABEL_GAP, CONTENT_PAD = 14, 10, 8
  -- Widgets:Input 纸面高度 = h+6；固定行高与按钮行一致，避免顶满挤掉边距
  local INPUT_H, INPUT_PAPER_EXTRA, INPUT_ROW = 22, 6, 28
  local INPUT_PAPER_H = INPUT_H + INPUT_PAPER_EXTRA
  local filterTabId = "filter"
  do
    local saved = ensureDb().filter_tab
    if saved == "blacklist" or saved == "skip" then
      filterTabId = saved
    end
  end

  -- 「屏蔽广告」暂时隐藏：本客户端说明是 Kstring，关键词过滤不可用，广告改用行内「举报」
  local tabBar = Widgets:TabBar(fp, {
    { id = "filter", label = "筛选" },
    { id = "blacklist", label = "黑名单" },
    { id = "skip", label = "跳过" },
  })
  tabBar:SetPoint("TOPLEFT", 8, -6)
  fp.filterTabBar = tabBar

  local function makeScrollPage()
    local page = CreateFrame("Frame", nil, fp)
    page:SetPoint("TOPLEFT", 4, -48)
    page:SetPoint("BOTTOMRIGHT", -4, 44)
    page:Hide()
    local hold = CreateFrame("Frame", nil, page)
    hold:SetAllPoints()
    hold:EnableMouse(true)
    local scroll = CreateFrame("ScrollFrame", nil, hold)
    scroll:SetAllPoints()
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(bodyW, 1)
    scroll:SetScrollChild(body)
    local function onWheel(_, delta)
      local cur = scroll:GetVerticalScroll() or 0
      local max = scroll:GetVerticalScrollRange() or 0
      scroll:SetVerticalScroll(math.max(0, math.min(max, cur - delta * 40)))
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", onWheel)
    hold:EnableMouseWheel(true)
    hold:SetScript("OnMouseWheel", onWheel)
    body:EnableMouse(true)
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", onWheel)
    local st = { y = -8, body = body, scroll = scroll, page = page }
    function st:sep()
      self.y = self.y - 6
      local sep = body:CreateTexture(nil, "ARTWORK")
      if Theme and Theme.SetColorTexture then
        Theme:SetColorTexture(sep, "border")
      else
        sep:SetColorTexture(0.45, 0.45, 0.48, 0.45)
      end
      sep:SetHeight(1)
      sep:SetPoint("TOPLEFT", 8, self.y)
      sep:SetPoint("TOPRIGHT", -8, self.y)
      self.y = self.y - 12
      return sep
    end
    function st:label(text)
      local fs = Widgets:Text(body, "small", text, "muted")
      fs:SetPoint("TOPLEFT", 8, self.y)
      self.y = self.y - (LABEL_LINE + LABEL_GAP)
      return fs
    end
    function st:toggle(label, w, onClick)
      local btn = Widgets:Button(body, label, w or 78, 24)
      btn:SetScript("OnClick", onClick)
      return btn
    end
    function st:finish()
      body:SetHeight(math.max(1, -self.y + 12))
      if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
      scroll:SetVerticalScroll(0)
    end
    return st
  end

  local pageFilter = makeScrollPage()
  local pageAds = makeScrollPage()
  local pageBlacklist = makeScrollPage()
  local pageSkip = makeScrollPage()
  fp.pages = { filter = pageFilter.page, ads = pageAds.page, blacklist = pageBlacklist.page, skip = pageSkip.page }
  fp._pageBuilt = {}

  local function buildFilterPage()
    local st, body = pageFilter, pageFilter.body
    local function sectionLabel(text) return st:label(text) end
    local function makeToggle(label, w, onClick) return st:toggle(label, w, onClick) end

    sectionLabel("排序")
    local sortOpts = {
      { id = "members_desc", label = "人数↓" },
      { id = "members_asc", label = "人数↑" },
      { id = "newest", label = "最新" },
    }
    fp.sortButtons = {}
    local sortPrev = nil
    for _, opt in ipairs(sortOpts) do
      local btn = makeToggle(opt.label, 72, function(self)
        lfgFilter.sort = opt.id
        for _, b in pairs(fp.sortButtons) do
          b:SetSelected(b == self)
        end
        saveLfgPicks()
        paintResults(p)
      end)
      if sortPrev then
        btn:SetPoint("LEFT", sortPrev, "RIGHT", 6, 0)
      else
        btn:SetPoint("TOPLEFT", 8, st.y)
      end
      btn:SetSelected(lfgFilter.sort == opt.id)
      fp.sortButtons[opt.id] = btn
      sortPrev = btn
    end
    st.y = st.y - (24 + CONTENT_PAD)

    local roleOpts = {
      { key = "needTank", label = "缺坦克", role = "tank" },
      { key = "needHealer", label = "缺治疗", role = "healer" },
      { key = "needDps", label = "缺伤害", role = "dps" },
      { key = "hasTank", label = "有坦克", role = "tank" },
      { key = "hasHealer", label = "有治疗", role = "healer" },
    }
    local filterDropdowns = {}
    local function applyRoleFilterIcon(tex, role)
      local mp = WGA.MemberPaint
      if mp and mp.applyRoleIcon then mp.applyRoleIcon(tex, role) end
    end
    local function applyClassFilterIcon(tex, file)
      local mp = WGA.MemberPaint
      if mp and mp.applyClassIcon then mp.applyClassIcon(tex, nil, file) end
    end
    local function dropdownCountOf(v)
      if type(v) == "boolean" then return v and 1 or 0 end
      local n = math.floor(tonumber(v) or 0)
      if n < 0 then n = 0 end
      if n > 99 then n = 99 end
      return n
    end
    local function closeAllFilterDropdowns()
      for _, dd in ipairs(filterDropdowns) do
        if dd.CloseMenu then dd:CloseMenu() end
      end
    end
    -- 下拉筛选：按钮 + 弹出列表。职责只勾选；排除职业仍可用数字表示人数。
    local function makeFilterDropdown(title, width, defs, withCount)
      local holder = CreateFrame("Frame", nil, body)
      holder:SetSize(bodyW - 16, 26)
      local lab = Widgets:Text(holder, "small", title, "muted")
      lab:SetPoint("LEFT", 0, 0)
      local btn = Widgets:Button(holder, "不限", width, 24)
      Widgets:AttachCaret(btn, 11)
      btn:SetPoint("RIGHT", 0, 0)

      local menuW = 214
      local menu = Widgets:Panel(UIParent)
      menu:SetFrameStrata("TOOLTIP")
      menu:SetClampedToScreen(true)
      menu:SetWidth(menuW)
      menu:EnableMouse(true)
      menu:Hide()

      local catcher = CreateFrame("Button", nil, UIParent)
      catcher:SetAllPoints(UIParent)
      catcher:SetFrameStrata("FULLSCREEN_DIALOG")
      catcher:EnableMouse(true)
      catcher:Hide()

      local rowH = 28
      local rows = {}
      local refreshSummary
      for i, def in ipairs(defs) do
        local row = CreateFrame("Frame", nil, menu)
        row:SetSize(menuW - 12, 26)
        row:SetPoint("TOPLEFT", 6, -4 - (i - 1) * rowH)
        local chk = Widgets:Check(row, def.label)
        chk:SetSize(withCount and (menuW - 12 - 56) or (menuW - 12), 26)
        chk:SetPoint("LEFT", 0, 0)
        if def.applyIcon then
          local icon = row:CreateTexture(nil, "ARTWORK")
          icon:SetSize(16, 16)
          icon:SetPoint("LEFT", chk.box, "RIGHT", 5, 0)
          if chk.label then
            chk.label:ClearAllPoints()
            chk.label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
          end
          def.applyIcon(icon)
        end
        local box
        if withCount then
          box = Widgets:Input(row, 40, 20)
          box:SetPoint("TOPRIGHT", 2, 0)
          if box.SetNumeric then box:SetNumeric(true) end
          if box.SetMaxLetters then box:SetMaxLetters(2) end
        end
        rows[i] = { def = def, chk = chk, box = box }

        chk:SetOnClick(function(self)
          local on = self:GetChecked() and true or false
          def.setOn(on)
          if on and def.getCount() <= 0 then def.setCount(1) end
          if box then box:SetText(on and tostring(def.getCount()) or "") end
          saveLfgPicks()
          paintResults(p)
          if refreshSummary then refreshSummary() end
        end)
        if box then
          local function applyBox()
            local t = tostring(box:GetText() or ""):match("^%s*(.-)%s*$") or ""
            local n = dropdownCountOf(t)
            def.setCount(n)
            def.setOn(n > 0)
            chk:SetChecked(n > 0)
            box:SetText(n > 0 and tostring(n) or "")
            saveLfgPicks()
            paintResults(p)
            if refreshSummary then refreshSummary() end
          end
          box:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            applyBox()
          end)
          box:SetScript("OnEditFocusLost", applyBox)
        end
      end

      refreshSummary = function()
        local n = 0
        for _, r in ipairs(rows) do
          if r.def.getCount() > 0 then n = n + 1 end
        end
        btn:SetLabel(n > 0 and string.format("已选 %d 项", n) or "不限")
      end
      local function refreshRows()
        for _, r in ipairs(rows) do
          local n = r.def.getCount()
          r.chk:SetChecked(n > 0)
          if r.box then r.box:SetText(n > 0 and tostring(n) or "") end
        end
        refreshSummary()
      end

      local function closeMenu()
        menu:Hide()
        catcher:Hide()
      end
      local function openMenu()
        if menu:IsShown() then
          closeMenu()
          return
        end
        for _, dd in ipairs(filterDropdowns) do
          if dd ~= holder and dd.CloseMenu then dd:CloseMenu() end
        end
        refreshRows()
        menu:SetHeight(#defs * rowH + 8)
        menu:ClearAllPoints()
        menu:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -2)
        menu:SetFrameLevel((UIParent:GetFrameLevel() or 1) + 50)
        catcher:SetFrameLevel(menu:GetFrameLevel() - 1)
        catcher:Show()
        menu:Show()
      end
      catcher:SetScript("OnMouseDown", closeMenu)
      btn:SetScript("OnClick", openMenu)

      holder.Refresh = refreshRows
      holder.CloseMenu = closeMenu
      filterDropdowns[#filterDropdowns + 1] = holder
      return holder
    end

    local roleDefs = {}
    for _, opt in ipairs(roleOpts) do
      local role = opt.role
      roleDefs[#roleDefs + 1] = {
        label = opt.label,
        applyIcon = function(tex) applyRoleFilterIcon(tex, role) end,
        getCount = function() return dropdownCountOf(lfgFilter[opt.key]) > 0 and 1 or 0 end,
        setOn = function(on)
          lfgFilter[opt.key] = on and 1 or 0
        end,
        setCount = function(n) lfgFilter[opt.key] = dropdownCountOf(n) > 0 and 1 or 0 end,
      }
    end
    local roleDD = makeFilterDropdown("职责与成员", 150, roleDefs, false)
    roleDD:SetPoint("TOPLEFT", 8, st.y)
    fp.roleDropdown = roleDD
    st.y = st.y - (26 + CONTENT_PAD)

    local classDefs = {}
    for _, opt in ipairs(FOREVER_FILTER_CLASSES) do
      local classFile = opt.file
      classDefs[#classDefs + 1] = {
        label = opt.name or opt.label,
        applyIcon = function(tex) applyClassFilterIcon(tex, classFile) end,
        getCount = function() return dropdownCountOf(lfgFilter.excludeClasses[opt.file]) end,
        setOn = function(on)
          if on then
            if dropdownCountOf(lfgFilter.excludeClasses[opt.file]) <= 0 then
              lfgFilter.excludeClasses[opt.file] = 1
            end
          else
            lfgFilter.excludeClasses[opt.file] = nil
          end
        end,
        setCount = function(n)
          n = dropdownCountOf(n)
          lfgFilter.excludeClasses[opt.file] = n > 0 and n or nil
        end,
      }
    end
    local classDD = makeFilterDropdown("排除职业", 150, classDefs, true)
    classDD:SetPoint("TOPLEFT", 8, st.y)
    fp.classDropdown = classDD
    st.y = st.y - (26 + CONTENT_PAD)

    local localLeaderCheck = Widgets:Check(body, "本地队长")
    localLeaderCheck:SetSize(bodyW - 16, 26)
    localLeaderCheck:SetPoint("TOPLEFT", 8, st.y)
    localLeaderCheck:SetChecked(lfgFilter.localMembers and true or false)
    localLeaderCheck:SetOnClick(function(self)
      lfgFilter.localMembers = self:GetChecked() and true or false
      saveLfgPicks()
      paintResults(p, { immediate = true })
    end)
    local localLeaderTip = "仅列出「队长在副本内、或队长在副本所在地图」的挂牌。\n读不到队长位置时不过滤，避免误杀。"
    attachLfgTooltip(localLeaderCheck, "本地队长", localLeaderTip)
    attachLfgTooltip(localLeaderCheck.box, "本地队长", localLeaderTip)
    fp.localLeaderCheck = localLeaderCheck
    st.y = st.y - (26 + CONTENT_PAD)

    -- 下拉菜单挂在 UIParent 下，页面或面板隐藏时要手动收起
    pageFilter.page:HookScript("OnHide", closeAllFilterDropdowns)
    fp:HookScript("OnHide", closeAllFilterDropdowns)

    sectionLabel("成员等级")
    local function clampFilterLevel(n)
      n = math.floor(tonumber(n) or 0)
      if n < 0 then n = 0 end
      if n > 60 then n = 60 end
      return n
    end
    local function readLevelBox(box)
      local t = tostring(box:GetText() or ""):match("^%s*(.-)%s*$") or ""
      if t == "" then return 0 end
      return clampFilterLevel(t)
    end
    local function applyLevelRange()
      lfgFilter.minMemberLevel = readLevelBox(fp.minLevelBox)
      lfgFilter.maxMemberLevel = readLevelBox(fp.maxLevelBox)
      if fp.minLevelBox then
        local v = lfgFilter.minMemberLevel
        fp.minLevelBox:SetText(v > 0 and tostring(v) or "")
      end
      if fp.maxLevelBox then
        local v = lfgFilter.maxMemberLevel
        fp.maxLevelBox:SetText(v > 0 and tostring(v) or "")
      end
      saveLfgPicks()
      paintResults(p)
    end
    local rowY = st.y
    local labPad = math.floor((INPUT_PAPER_H - LABEL_LINE) / 2)
    local minLab = Widgets:Text(body, "small", "最低", "text")
    minLab:SetPoint("TOPLEFT", 8, rowY - labPad)
    local minBox = Widgets:Input(body, 44, INPUT_H)
    if minBox.SetNumeric then minBox:SetNumeric(true) end
    minBox:SetMaxLetters(2)
    minBox:SetPoint("TOPLEFT", minLab, "TOPRIGHT", 6, labPad)
    minBox:SetText((tonumber(lfgFilter.minMemberLevel) or 0) > 0 and tostring(lfgFilter.minMemberLevel) or "")
    minBox:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      applyLevelRange()
    end)
    minBox:SetScript("OnEditFocusLost", function()
      applyLevelRange()
    end)
    fp.minLevelBox = minBox
    local maxLab = Widgets:Text(body, "small", "最高", "text")
    maxLab:SetPoint("TOPLEFT", minBox._paper or minBox, "TOPRIGHT", 12, -labPad)
    local maxBox = Widgets:Input(body, 44, INPUT_H)
    if maxBox.SetNumeric then maxBox:SetNumeric(true) end
    maxBox:SetMaxLetters(2)
    maxBox:SetPoint("TOPLEFT", maxLab, "TOPRIGHT", 6, labPad)
    maxBox:SetText((tonumber(lfgFilter.maxMemberLevel) or 0) > 0 and tostring(lfgFilter.maxMemberLevel) or "")
    maxBox:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      applyLevelRange()
    end)
    maxBox:SetScript("OnEditFocusLost", function()
      applyLevelRange()
    end)
    fp.maxLevelBox = maxBox
    local lvTip = Widgets:Text(body, "small", "空=不限", "muted")
    lvTip:SetPoint("TOPLEFT", maxBox._paper or maxBox, "TOPRIGHT", 8, -labPad)
    if Widgets.LinkTabOrder then
      Widgets:LinkTabOrder({ minBox, maxBox })
    end
    st.y = st.y - (INPUT_ROW + CONTENT_PAD)

    sectionLabel("队伍人数")
    local function clampFilterMembers(n)
      n = math.floor(tonumber(n) or 0)
      if n < 0 then n = 0 end
      if n > 40 then n = 40 end
      return n
    end
    local function readMembersBox(box)
      local t = tostring(box:GetText() or ""):match("^%s*(.-)%s*$") or ""
      if t == "" then return 0 end
      return clampFilterMembers(t)
    end
    local function applyMembersRange()
      lfgFilter.minMembers = readMembersBox(fp.minMembersBox)
      lfgFilter.maxMembers = readMembersBox(fp.maxMembersBox)
      if fp.minMembersBox then
        local v = lfgFilter.minMembers
        fp.minMembersBox:SetText(v > 0 and tostring(v) or "")
      end
      if fp.maxMembersBox then
        local v = lfgFilter.maxMembers
        fp.maxMembersBox:SetText(v > 0 and tostring(v) or "")
      end
      saveLfgPicks()
      paintResults(p)
    end
    local memRowY = st.y
    local memMinLab = Widgets:Text(body, "small", "最低", "text")
    memMinLab:SetPoint("TOPLEFT", 8, memRowY - labPad)
    local memMinBox = Widgets:Input(body, 44, INPUT_H)
    if memMinBox.SetNumeric then memMinBox:SetNumeric(true) end
    memMinBox:SetMaxLetters(2)
    memMinBox:SetPoint("TOPLEFT", memMinLab, "TOPRIGHT", 6, labPad)
    memMinBox:SetText((tonumber(lfgFilter.minMembers) or 0) > 0 and tostring(lfgFilter.minMembers) or "")
    memMinBox:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      applyMembersRange()
    end)
    memMinBox:SetScript("OnEditFocusLost", function()
      applyMembersRange()
    end)
    fp.minMembersBox = memMinBox
    local memMaxLab = Widgets:Text(body, "small", "最高", "text")
    memMaxLab:SetPoint("TOPLEFT", memMinBox._paper or memMinBox, "TOPRIGHT", 12, -labPad)
    local memMaxBox = Widgets:Input(body, 44, INPUT_H)
    if memMaxBox.SetNumeric then memMaxBox:SetNumeric(true) end
    memMaxBox:SetMaxLetters(2)
    memMaxBox:SetPoint("TOPLEFT", memMaxLab, "TOPRIGHT", 6, labPad)
    memMaxBox:SetText((tonumber(lfgFilter.maxMembers) or 0) > 0 and tostring(lfgFilter.maxMembers) or "")
    memMaxBox:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      applyMembersRange()
    end)
    memMaxBox:SetScript("OnEditFocusLost", function()
      applyMembersRange()
    end)
    fp.maxMembersBox = memMaxBox
    local memTip = Widgets:Text(body, "small", "空=不限", "muted")
    memTip:SetPoint("TOPLEFT", memMaxBox._paper or memMaxBox, "TOPRIGHT", 8, -labPad)
    if Widgets.LinkTabOrder then
      Widgets:LinkTabOrder({ memMinBox, memMaxBox })
    end
    st.y = st.y - (INPUT_ROW + CONTENT_PAD)

    local whisperLabel = sectionLabel("密语")
    local whisperBoxH = 44
    local whisperBox = Widgets:Input(body, bodyW - 16, whisperBoxH)
    whisperBox:SetPoint("TOPLEFT", 8, st.y)
    if whisperBox.SetMultiLine then whisperBox:SetMultiLine(true) end
    if whisperBox.SetMaxLetters then whisperBox:SetMaxLetters(180) end
    if whisperBox.SetJustifyH then whisperBox:SetJustifyH("LEFT") end
    if whisperBox.SetJustifyV then whisperBox:SetJustifyV("TOP") end
    do
      local wdb = ensureWhisperDb()
      local tpl = wdb.whisper_template
      if type(tpl) ~= "string" or tpl == "" then tpl = DEFAULT_WHISPER_TEMPLATE end
      tpl = applyLocalPrefix(tpl, wdb.whisper_local)
      wdb.whisper_template = tpl
      whisperBox:SetText(tpl)
    end
    fp.whisperBox = whisperBox
    local function applyWhisperTemplateFromBox()
      local wdb = ensureWhisperDb()
      local text = tostring(whisperBox:GetText() or ""):match("^%s*(.-)%s*$") or ""
      if text == "" then text = DEFAULT_WHISPER_TEMPLATE end
      text = applyLocalPrefix(text, wdb.whisper_local)
      wdb.whisper_template = text
      whisperBox:SetText(text)
      saveLfgPicks()
    end
    whisperBox:SetScript("OnEnterPressed", function(self)
      if self.IsMultiLine and self:IsMultiLine() and IsShiftKeyDown and IsShiftKeyDown() then
        self:Insert("\n")
        return
      end
      self:ClearFocus()
      applyWhisperTemplateFromBox()
    end)
    whisperBox:SetScript("OnEditFocusLost", function()
      applyWhisperTemplateFromBox()
    end)
    whisperBox:SetScript("OnTextChanged", function(self, userInput)
      if userInput == false then return end
      local wdb = ensureWhisperDb()
      local text = tostring(self:GetText() or ""):match("^%s*(.-)%s*$") or ""
      -- 改完即存：输入时就把文本写进存档，不等失焦；空内容回落默认模板
      wdb.whisper_template = text ~= "" and text or DEFAULT_WHISPER_TEMPLATE
      saveLfgPicks()
    end)
    do
      local tip1 = Widgets:Text(body, "small", "占位符：{class} {duty} {level}", "muted")
      tip1:SetPoint("TOPLEFT", 8, st.y - (whisperBoxH + INPUT_PAPER_EXTRA))
      local tip2 = Widgets:Text(body, "small", "{role} {activity} {ilvl}", "muted")
      tip2:SetPoint("TOPLEFT", 8, st.y - (whisperBoxH + INPUT_PAPER_EXTRA + LABEL_LINE))
    end
    st.y = st.y - (whisperBoxH + INPUT_PAPER_EXTRA + LABEL_LINE * 2 + CONTENT_PAD)

    sectionLabel("个人职责")
    local dutyOpts = whisperDutyOptions()
    local dutyCols = 3
    local dutyRows = math.max(1, math.ceil(math.max(#dutyOpts, 1) / dutyCols))
    fp.dutyButtons = {}
    if #dutyOpts == 0 then
      local tip = Widgets:Text(body, "small", "当前职业无可选项", "muted")
      tip:SetPoint("TOPLEFT", 8, st.y)
    else
      for i, label in ipairs(dutyOpts) do
        local c = (i - 1) % dutyCols
        local r = math.floor((i - 1) / dutyCols)
        local btn = makeToggle(label, 78, function(self)
          local on = not ensureWhisperDb().whisper_duties[label]
          setWhisperDuty(label, on)
          self:SetSelected(on)
          saveLfgPicks()
        end)
        btn:SetPoint("TOPLEFT", 8 + c * 84, st.y - r * 28)
        btn:SetSelected(ensureWhisperDb().whisper_duties[label] and true or false)
        fp.dutyButtons[label] = btn
      end
    end
    st.y = st.y - (dutyRows * 28 + CONTENT_PAD)

    local localRow = Widgets:Check(body, "本地")
    localRow:SetSize(lfgCheckWidth(localRow, 52), 24)
    localRow:SetPoint("LEFT", whisperLabel, "RIGHT", 8, 0)
    localRow:SetChecked(ensureWhisperDb().whisper_local)
    local varBtn = CreateFrame("Button", nil, body)
    varBtn:SetSize(20, 20)
    varBtn:SetPoint("RIGHT", body, "RIGHT", -8, 0)
    varBtn:SetPoint("TOP", localRow, "TOP", 0, -2)
    local varIcon = varBtn:CreateTexture(nil, "ARTWORK")
    varIcon:SetAllPoints()
    varIcon:SetTexture("Interface\\FriendsFrame\\InformationIcon")
    varBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    varBtn:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      local class, role, level = myClassRoleLevel()
      local duties = selectedWhisperDuties()
      local dutyText = table.concat(duties, " ")
      if dutyText == "" then dutyText = "未选择" end
      local activityText = "密语时取该队伍的活动"
      if selectedResultId and C_LFGList and C_LFGList.GetSearchResultInfo then
        local ok, info = pcall(C_LFGList.GetSearchResultInfo, selectedResultId)
        if ok and type(info) == "table" then
          activityText = activityLabel(info.activityIDs)
        end
      end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
      GameTooltip:SetText("密语变量", 1, 0.82, 0.35)
      GameTooltip:AddLine("写在密语里，发送时换成下面的当前值。", 0.85, 0.85, 0.85, true)
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine("{class}  职业", tostring(class or ""), 1, 1, 1, 1, 0.92, 0.7)
      GameTooltip:AddDoubleLine("{duty}  个人职责", dutyText, 1, 1, 1, 1, 0.92, 0.7)
      GameTooltip:AddDoubleLine("{level}  等级", tostring(tonumber(level) or 0), 1, 1, 1, 1, 0.92, 0.7)
      GameTooltip:AddDoubleLine("{role}  职责", tostring(role or ""), 1, 1, 1, 1, 0.92, 0.7)
      GameTooltip:AddDoubleLine("{activity}  活动", tostring(activityText), 1, 1, 1, 1, 0.92, 0.7)
      GameTooltip:AddDoubleLine("{ilvl}  装等", tostring(myItemLevel()), 1, 1, 1, 1, 0.92, 0.7)
      GameTooltip:Show()
    end)
    varBtn:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    fp.whisperVarBtn = varBtn
    localRow:SetOnClick(function(self)
      local on = self:GetChecked() and true or false
      local wdb = ensureWhisperDb()
      wdb.whisper_local = on
      if fp.whisperBox then
        local text = tostring(fp.whisperBox:GetText() or ""):match("^%s*(.-)%s*$") or ""
        if text == "" then text = DEFAULT_WHISPER_TEMPLATE end
        text = applyLocalPrefix(text, on)
        fp.whisperBox:SetText(text)
        wdb.whisper_template = text
      end
      saveLfgPicks()
    end)
    fp.localCheck = localRow
    st:finish()
  end

  local function buildAdsPage()
    local st, body = pageAds, pageAds.body
    local PAT_ROW_H = 24
    st:label("屏蔽广告")
    local blockAdsRow = Widgets:Check(body, "开启后过滤金团等广告挂牌")
    blockAdsRow:SetSize(bodyW - 16, 26)
    blockAdsRow:SetPoint("TOPLEFT", 8, st.y)
    blockAdsRow:SetChecked(ensureDb().block_ads and true or false)
    blockAdsRow:SetOnClick(function(self)
      ensureDb().block_ads = self:GetChecked() and true or false
      saveLfgPicks()
      refilterLocalResults(p)
    end)
    fp.blockAdsCheck = blockAdsRow
    st.y = st.y - (26 + CONTENT_PAD)
    st:sep()

    st:label("自定义正则（Lua）")
    local tip = Widgets:Text(body, "small", "回车或点添加；列表项可移除", "muted")
    tip:SetPoint("TOPLEFT", 8, st.y)
    st.y = st.y - (LABEL_LINE + LABEL_GAP)

    local adAddBox = Widgets:Input(body, bodyW - 16 - 56, INPUT_H)
    adAddBox:SetPoint("TOPLEFT", 8, st.y)
    if adAddBox.SetMaxLetters then adAddBox:SetMaxLetters(80) end
    fp.adPatternsBox = adAddBox
    local adAddBtn = Widgets:Button(body, "添加", 48, INPUT_H)
    adAddBtn:SetContained(true)
    adAddBtn:SetPoint("LEFT", adAddBox._paper or adAddBox, "RIGHT", 6, 0)
    st.y = st.y - (INPUT_ROW + CONTENT_PAD)

    local listTop = st.y
    fp._adPatternsListTop = listTop
    fp._adPatternsBaseH = math.max(1, -listTop + 12)
    fp.adPatternRows = fp.adPatternRows or {}

    local function refreshAdsContentHeight(listH)
      local h = fp._adPatternsBaseH + math.max(listH or 0, PAT_ROW_H) + 8
      body:SetHeight(h)
      if pageAds.scroll.UpdateScrollChildRect then
        pageAds.scroll:UpdateScrollChildRect()
      end
    end

    local function refreshAdPatternsList()
      local list = refreshAdPatternsCache(true)
      if #list == 0 then
        local empty = fp.adPatternsEmpty
        if not empty then
          empty = Widgets:Text(body, "small", "（空）可添加如 装备.-不分", "muted")
          fp.adPatternsEmpty = empty
        end
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT", 8, listTop)
        empty:Show()
        for _, row in ipairs(fp.adPatternRows) do
          row:Hide()
        end
        refreshAdsContentHeight(PAT_ROW_H)
        return
      end
      if fp.adPatternsEmpty then fp.adPatternsEmpty:Hide() end
      for i, pat in ipairs(list) do
        local row = fp.adPatternRows[i]
        if not row then
          row = CreateFrame("Frame", nil, body)
          row:SetSize(bodyW - 16, PAT_ROW_H - 2)
          local fs = Widgets:Text(row, "small", "", "text")
          fs:SetPoint("LEFT", 0, 0)
          fs:SetJustifyH("LEFT")
          local rm = Widgets:Button(row, "移除", 40, 20)
          rm:SetPoint("RIGHT", 0, 0)
          row.patFs = fs
          row.rmBtn = rm
          fp.adPatternRows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, listTop - (i - 1) * PAT_ROW_H)
        row:SetWidth(bodyW - 16)
        row.patFs:SetText(pat)
        if row.patFs.ClearAllPoints then
          row.patFs:ClearAllPoints()
          row.patFs:SetPoint("LEFT", 0, 0)
          row.patFs:SetPoint("RIGHT", row.rmBtn, "LEFT", -6, 0)
        end
        row._pat = pat
        row.rmBtn:SetScript("OnClick", function()
          if removeAdPattern(row._pat) then
            saveLfgPicks()
            refreshAdPatternsList()
            refilterLocalResults(p)
          end
        end)
        row:Show()
      end
      for i = #list + 1, #fp.adPatternRows do
        fp.adPatternRows[i]:Hide()
      end
      refreshAdsContentHeight(#list * PAT_ROW_H)
    end
    fp.refreshAdPatternsList = refreshAdPatternsList

    local function tryAddPattern(keepFocus)
      local text = tostring(adAddBox:GetText() or "")
      local ok, why = addAdPattern(text)
      if ok then
        adAddBox:SetText("")
        saveLfgPicks()
        refreshAdPatternsList()
        refilterLocalResults(p)
        if keepFocus and adAddBox.SetFocus then
          adAddBox:SetFocus()
        end
      elseif why == "dup" then
        print("|cffff6666WGA|r 该正则已在列表中")
        if keepFocus and adAddBox.SetFocus then
          adAddBox:SetFocus()
        end
      else
        print("|cffff6666WGA|r 请输入正则后再添加")
        if keepFocus and adAddBox.SetFocus then
          adAddBox:SetFocus()
        end
      end
    end
    adAddBtn:SetScript("OnClick", function()
      tryAddPattern(true)
    end)
    adAddBox:SetScript("OnEnterPressed", function()
      tryAddPattern(true)
    end)

    refreshAdPatternsList()
  end

  local function buildBlacklistPage()
    local st, body = pageBlacklist, pageBlacklist.body
    local blCount = st:label("黑名单 " .. tostring(blacklistCount()) .. " 人")
    fp.blacklistCount = blCount

    local blListTop = st.y
    fp._blacklistListTop = blListTop
    fp._filterBaseContentH = math.max(1, -blListTop + 12)
    fp.blacklistRows = fp.blacklistRows or {}
    local BL_ROW_H = 24

    local function refreshFilterContentHeight(listH)
      local h = fp._filterBaseContentH + math.max(listH or 0, BL_ROW_H) + 8
      body:SetHeight(h)
      if pageBlacklist.scroll.UpdateScrollChildRect then
        pageBlacklist.scroll:UpdateScrollChildRect()
      end
      fp._filterContentH = h
    end

    local function refreshBlacklistList()
      local names = sortedBlacklistNames()
      blCount:SetText("黑名单 " .. tostring(#names) .. " 人")
      if #names == 0 then
        local empty = fp.blacklistEmpty
        if not empty then
          empty = Widgets:Text(body, "small", "（空）举报广告时会自动加入", "muted")
          fp.blacklistEmpty = empty
        end
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT", 8, blListTop)
        empty:SetPoint("TOPRIGHT", -8, blListTop)
        if empty.SetWordWrap then empty:SetWordWrap(true) end
        empty:Show()
        for _, row in ipairs(fp.blacklistRows) do
          row:Hide()
        end
        refreshFilterContentHeight(BL_ROW_H + 8)
        return
      end
      if fp.blacklistEmpty then fp.blacklistEmpty:Hide() end
      for i, name in ipairs(names) do
        local row = fp.blacklistRows[i]
        if not row then
          row = CreateFrame("Frame", nil, body)
          row:SetSize(bodyW - 16, BL_ROW_H - 2)
          local fs = Widgets:Text(row, "small", "", "text")
          fs:SetPoint("LEFT", 0, 0)
          fs:SetJustifyH("LEFT")
          local rm = Widgets:Button(row, "移除", 40, 20)
          rm:SetPoint("RIGHT", 0, 0)
          row.nameFs = fs
          row.rmBtn = rm
          fp.blacklistRows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, blListTop - (i - 1) * BL_ROW_H)
        row:SetWidth(bodyW - 16)
        row.nameFs:SetText(name)
        if row.nameFs.ClearAllPoints then
          row.nameFs:ClearAllPoints()
          row.nameFs:SetPoint("LEFT", 0, 0)
          row.nameFs:SetPoint("RIGHT", row.rmBtn, "LEFT", -6, 0)
        end
        row._blName = name
        row.rmBtn:SetScript("OnClick", function()
          local ok, key = removeBlacklist(row._blName)
          if ok then
            saveLfgPicks()
            print("|cff33ff99WGA|r 已移除黑名单 " .. tostring(key))
            refreshBlacklistList()
            refilterLocalResults(p)
          end
        end)
        row:Show()
      end
      for i = #names + 1, #fp.blacklistRows do
        fp.blacklistRows[i]:Hide()
      end
      refreshFilterContentHeight(#names * BL_ROW_H)
    end
    fp.refreshBlacklistList = refreshBlacklistList

    refreshBlacklistList()
  end

  local function buildSkipPage()
    local st, body = pageSkip, pageSkip.body
    local skipCount = st:label("跳过 0 人")
    fp.skipCount = skipCount

    local skipListTop = st.y
    fp.skipRows = fp.skipRows or {}
    local SKIP_ROW_H = 36

    local function refreshSkipContentHeight(listH)
      local h = math.max(1, -skipListTop + 12) + math.max(listH or 0, SKIP_ROW_H) + 8
      body:SetHeight(h)
      if pageSkip.scroll.UpdateScrollChildRect then
        pageSkip.scroll:UpdateScrollChildRect()
      end
    end

    local function refreshSkipList()
      local entries = lfgSkip.list()
      skipCount:SetText("跳过 " .. tostring(#entries) .. " 人")
      if #entries == 0 then
        local empty = fp.skipEmpty
        if not empty then
          empty = Widgets:Text(body, "small", "（空）右键队伍可跳过", "muted")
          fp.skipEmpty = empty
        end
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT", 8, skipListTop)
        empty:SetPoint("TOPRIGHT", -8, skipListTop)
        if empty.SetWordWrap then empty:SetWordWrap(true) end
        empty:Show()
        for _, row in ipairs(fp.skipRows) do
          row:Hide()
        end
        refreshSkipContentHeight(SKIP_ROW_H + 8)
        return
      end
      if fp.skipEmpty then fp.skipEmpty:Hide() end
      for i, entry in ipairs(entries) do
        local row = fp.skipRows[i]
        if not row then
          row = CreateFrame("Frame", nil, body)
          local fs = Widgets:Text(row, "small", "", "text")
          fs:SetJustifyH("LEFT")
          local remain = Widgets:Text(row, "small", "", "muted")
          remain:SetJustifyH("LEFT")
          local rm = Widgets:Button(row, "移除", 40, 20)
          row.nameFs = fs
          row.remainFs = remain
          row.rmBtn = rm
          fp.skipRows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, skipListTop - (i - 1) * SKIP_ROW_H)
        row:SetSize(bodyW - 16, SKIP_ROW_H - 2)
        row.rmBtn:ClearAllPoints()
        row.rmBtn:SetPoint("RIGHT", 0, 0)
        row.nameFs:ClearAllPoints()
        row.nameFs:SetPoint("TOPLEFT", 0, -1)
        row.nameFs:SetPoint("RIGHT", row.rmBtn, "LEFT", -6, 0)
        row.nameFs:SetJustifyH("LEFT")
        if row.nameFs.SetWordWrap then row.nameFs:SetWordWrap(false) end
        if row.nameFs.SetNonSpaceWrap then row.nameFs:SetNonSpaceWrap(false) end
        if row.nameFs.SetMaxLines then row.nameFs:SetMaxLines(1) end
        row.remainFs:ClearAllPoints()
        row.remainFs:SetPoint("TOPLEFT", row.nameFs, "BOTTOMLEFT", 0, -1)
        row.remainFs:SetPoint("RIGHT", row.rmBtn, "LEFT", -6, 0)
        row.remainFs:SetJustifyH("LEFT")
        if row.remainFs.SetWordWrap then row.remainFs:SetWordWrap(false) end
        row.nameFs:SetText(entry.name)
        row.remainFs:SetText(lfgSkip.remainText(entry.expire))
        row._skipKey = entry.key
        row.rmBtn:SetScript("OnClick", function()
          local ok, key = lfgSkip.remove(row._skipKey)
          if ok then
            print("|cff33ff99WGA|r 已取消跳过 " .. tostring(key))
            refreshSkipList()
            refilterLocalResults(p)
          end
        end)
        row:Show()
      end
      for i = #entries + 1, #fp.skipRows do
        fp.skipRows[i]:Hide()
      end
      refreshSkipContentHeight(#entries * SKIP_ROW_H)
    end
    fp.refreshSkipList = refreshSkipList

    refreshSkipList()
  end

  local function showFilterTab(id)
    if id ~= "filter" and id ~= "blacklist" and id ~= "skip" then
      id = "filter"
    end
    filterTabId = id
    ensureDb().filter_tab = id
    for key, page in pairs(fp.pages) do
      if key == id then page:Show() else page:Hide() end
    end
    if not fp._pageBuilt[id] then
      fp._pageBuilt[id] = true
      if id == "filter" then
        buildFilterPage()
      elseif id == "skip" then
        buildSkipPage()
      else
        buildBlacklistPage()
      end
      syncFilterPanelUI(fp)
    elseif id == "blacklist" and fp.refreshBlacklistList then
      fp.refreshBlacklistList()
    elseif id == "skip" and fp.refreshSkipList then
      fp.refreshSkipList()
    end
    if tabBar and tabBar.SetSelected then
      tabBar:SetSelected(id)
    end
  end
  fp.showFilterTab = showFilterTab

  tabBar:OnChange(function(id)
    showFilterTab(id)
  end)
  showFilterTab(filterTabId)

  local clearBtn = Widgets:Button(fp, "清空", 72, 26)
  clearBtn:SetPoint("BOTTOMLEFT", 12, 12)
  clearBtn:SetScript("OnClick", function()
    if filterTabId == "ads" then
      ensureDb().block_ads = true
      setAdPatternsList({})
      if fp.blockAdsCheck then fp.blockAdsCheck:SetChecked(true) end
      if fp.adPatternsBox then fp.adPatternsBox:SetText("") end
      if fp.refreshAdPatternsList then fp.refreshAdPatternsList() end
      saveLfgPicks()
      refilterLocalResults(p)
      return
    end
    if filterTabId == "blacklist" then
      clearBlacklist()
      saveLfgPicks()
      if fp.refreshBlacklistList then fp.refreshBlacklistList() end
      refilterLocalResults(p)
      return
    end
    if filterTabId == "skip" then
      lfgSkip.clear()
      if fp.refreshSkipList then fp.refreshSkipList() end
      refilterLocalResults(p)
      return
    end
    lfgFilter.sort = "members_desc"
    lfgFilter.needTank = 0
    lfgFilter.needHealer = 0
    lfgFilter.needDps = 0
    lfgFilter.hasTank = 0
    lfgFilter.hasHealer = 0
    lfgFilter.excludeClasses = {}
    lfgFilter.minMemberLevel = 0
    lfgFilter.maxMemberLevel = 0
    lfgFilter.minMembers = 0
    lfgFilter.maxMembers = 0
    if fp.sortButtons then
      for id, b in pairs(fp.sortButtons) do
        b:SetSelected(id == "members_desc")
      end
    end
    if fp.roleDropdown and fp.roleDropdown.Refresh then fp.roleDropdown:Refresh() end
    if fp.classDropdown and fp.classDropdown.Refresh then fp.classDropdown:Refresh() end
    if fp.minLevelBox then fp.minLevelBox:SetText("") end
    if fp.maxLevelBox then fp.maxLevelBox:SetText("") end
    if fp.minMembersBox then fp.minMembersBox:SetText("") end
    if fp.maxMembersBox then fp.maxMembersBox:SetText("") end
    saveLfgPicks()
    refilterLocalResults(p)
  end)

  local doneBtn = Widgets:Button(fp, "完成", 72, 26)
  doneBtn:SetContained(true)
  doneBtn:SetPoint("BOTTOMRIGHT", -12, 12)
  doneBtn:SetScript("OnClick", function()
    if fp.whisperBox then
      local wdb = ensureWhisperDb()
      local text = tostring(fp.whisperBox:GetText() or ""):match("^%s*(.-)%s*$") or ""
      if text == "" then text = DEFAULT_WHISPER_TEMPLATE end
      text = applyLocalPrefix(text, wdb.whisper_local)
      wdb.whisper_template = text
      fp.whisperBox:SetText(text)
    end
    -- 自定义正则 / 黑名单已在添加/移除时本地重滤，完成只关面板，不再重新拉取
    filterOpen = false
    saveLfgPicks()
    layoutLfgBody(p)
    refilterLocalResults(p)
  end)

  syncLfgPickers(p)
  layoutLfgBody(p)
  paintPartyBar(p)
  paintResults(p)

  lfgPanel = p
  applyLfgCompact()
  return p
end

function WGA.InitLfgUI()
  ensureDb()
  loadLfgPicks()
  bindEvents()
end

function WGA.SaveLfgPicks()
  saveLfgPicks()
end
