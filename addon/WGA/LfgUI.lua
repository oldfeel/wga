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
local searchQuery = ""
local listedText = {} -- [resultId] = 列表上已经画出的明文
local lastDumpSig

local function lfgLog(msg)
  msg = tostring(msg or "")
  if WGA.ChatAppendDebug then
    WGA.ChatAppendDebug(msg)
  else
    print("|cff88ccffWGA-LFG|r " .. msg)
  end
end
local filterOpen = false
local lfgFilter = {
  sort = "members_desc",
  needTank = false,
  needHealer = false,
  needDps = false,
  hasTank = false,
  hasHealer = false,
  excludeClasses = {},
}
local FOREVER_FILTER_CLASSES = {
  { file = "WARRIOR", label = "战" },
  { file = "PALADIN", label = "骑" },
  { file = "HUNTER", label = "猎" },
  { file = "ROGUE", label = "贼" },
  { file = "PRIEST", label = "牧" },
  { file = "SHAMAN", label = "萨" },
  { file = "MAGE", label = "法" },
  { file = "WARLOCK", label = "术" },
  { file = "DRUID", label = "德" },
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
local categoryMenu
local activityMenu
local MAX_RESULT_ROWS = 40 -- 单次绘制上限，避免脚本超时
local TOOL_H = 26
local TOOL_ROW = 40
local FILTER_W = 268
-- 前向声明：collectResults / 绘制会用到
local isQuestOrZoneCategory
local levelBandText
local collectListingMembers
local currentCategory
local listingStats
local rowPassesAdvancedFilter
local paintResults
local doSearch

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

local function ensureDb()
  WGADB = type(WGADB) == "table" and WGADB or {}
  WGADB.lfg = type(WGADB.lfg) == "table" and WGADB.lfg or {}
  WGADB.lfg.contacted = type(WGADB.lfg.contacted) == "table" and WGADB.lfg.contacted or {}
  WGADB.lfg.whisper_template = type(WGADB.lfg.whisper_template) == "string"
    and WGADB.lfg.whisper_template
    or "你好，我是 {class} {level} 级，能打 {role}，想加入你们的 {activity}"
  return WGADB.lfg
end

local function apiReady()
  return type(C_LFGList) == "table"
    and type(C_LFGList.Search) == "function"
    and type(C_LFGList.GetFilteredSearchResults) == "function"
end

local function loadGroupFinder()
  if type(C_AddOns) == "table" and C_AddOns.LoadAddOn then
    pcall(C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
  elseif LoadAddOn then
    pcall(LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
  end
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

local function activityLabel(activityIDs)
  if type(activityIDs) ~= "table" or #activityIDs == 0 then return "自定义" end
  local names = {}
  for i = 1, math.min(3, #activityIDs) do
    local id = activityIDs[i]
    local label = tostring(id)
    if type(C_LFGList.GetActivityInfoTable) == "function" then
      local info = C_LFGList.GetActivityInfoTable(id)
      if type(info) == "table" then
        label = info.fullName or info.shortName or label
      end
    elseif type(C_LFGList.GetActivityFullName) == "function" then
      local full = C_LFGList.GetActivityFullName(id)
      if full and full ~= "" then label = full end
    end
    names[#names + 1] = label
  end
  local s = table.concat(names, " / ")
  if #activityIDs > 3 then s = s .. " +" .. tostring(#activityIDs - 3) end
  return s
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

--- 与列表上实际画出的文字一致，只在这份明文里过滤
local function rowShownText(row)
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

local function clipPlain(v, n)
  local s = publicString(v)
  if s == "" then return "" end
  n = n or 48
  if #s > n then return s:sub(1, n) end
  return s
end

--- 调试用：原样描述一个值（类型 / 是否保密 / 明文预览）
local function dumpValue(v, n)
  if v == nil then return "nil" end
  local t = type(v)
  if isSecret(v) then
    local preview = ""
    local ok, s = pcall(tostring, v)
    if ok and type(s) == "string" then
      preview = s
      if #preview > (n or 24) then preview = preview:sub(1, n or 24) end
      preview = string.format(" raw=%q", preview)
    end
    return "secret<" .. t .. ">" .. preview
  end
  if t == "boolean" then return v and "true" or "false" end
  if t == "number" then return tostring(v) end
  if t == "string" then
    local s = v
    if #s > (n or 40) then s = s:sub(1, n or 40) end
    return string.format("string(%d)=%q", #v, s)
  end
  if t == "table" then
    local keys = {}
    for k in pairs(v) do
      keys[#keys + 1] = tostring(k)
      if #keys >= 12 then break end
    end
    table.sort(keys)
    local nArr = 0
    if #v > 0 then nArr = #v end
    return string.format("table{n=%d keys=%s}", nArr, table.concat(keys, ","))
  end
  return t
end

local function dumpInfoField(info, key)
  return key .. "=" .. dumpValue(info and info[key], 48)
end

--- 同一批结果只打一次，避免每敲一个字都刷 27 行
local function dumpListedRows(rows)
  local sigParts = {}
  for i = 1, #rows do sigParts[i] = tostring(rows[i].id) end
  local sig = table.concat(sigParts, ",")
  if sig == lastDumpSig then return end
  lastDumpSig = sig
  lfgLog(string.format("列表数据 %d 条（原始+解析）", #rows))
  for i, row in ipairs(rows) do
    local info = row.info
    lfgLog(string.format("======== #%d resultId=%s ========", i, tostring(row.id)))

    -- 原始 GetSearchResultInfo
    local rawKeys = {
      "searchResultID", "leaderName", "name", "comment", "voiceChat",
      "activityIDs", "activityID", "numMembers", "numGuildMates", "age",
      "requiredItemLevel", "isDelisted", "hasSelf", "autoAccept", "isCrossFaction",
      "playstyle", "generalPlaystyle", "partyGUID", "leaderOverallDungeonScore",
      "leaderDungeonScoreInfo", "questID", "newPlayerFriendly", "isWarMode",
      "iLvl", "honorLevel", "leaderFactionGroup", "crossFactionListing",
      "hasCrossFactionTeammate", "isSoloQueue", "censored",
    }
    local rawBits = {}
    for _, k in ipairs(rawKeys) do
      if info and info[k] ~= nil then
        rawBits[#rawBits + 1] = dumpInfoField(info, k)
      end
    end
    -- 未列入白名单、但表里还有的键
    if type(info) == "table" then
      local known = {}
      for _, k in ipairs(rawKeys) do known[k] = true end
      for k, v in pairs(info) do
        if not known[k] then
          rawBits[#rawBits + 1] = tostring(k) .. "=" .. dumpValue(v, 32)
        end
      end
    end
    lfgLog("原始 info: " .. (#rawBits > 0 and table.concat(rawBits, " | ") or "空"))

    -- 解析：活动
    local actParsed = {}
    if type(info and info.activityIDs) == "table" then
      for j = 1, math.min(8, #info.activityIDs) do
        local id = info.activityIDs[j]
        local piece = "id=" .. tostring(id)
        if type(C_LFGList.GetActivityInfoTable) == "function" then
          local okA, ainfo = pcall(C_LFGList.GetActivityInfoTable, id)
          if okA and type(ainfo) == "table" then
            piece = piece .. string.format(
              " full=%q short=%q minLv=%s sug=%s-%s maxPlayers=%s",
              clipPlain(ainfo.fullName, 40),
              clipPlain(ainfo.shortName, 24),
              tostring(ainfo.minLevel),
              tostring(ainfo.minLevelSuggestion),
              tostring(ainfo.maxLevelSuggestion),
              tostring(ainfo.maxNumPlayers)
            )
          else
            piece = piece .. " GetActivityInfoTable失败"
          end
        end
        if type(C_LFGList.GetActivityFullName) == "function" then
          local okF, full = pcall(C_LFGList.GetActivityFullName, id)
          piece = piece .. " GetActivityFullName=" .. dumpValue(okF and full or nil, 40)
        end
        actParsed[#actParsed + 1] = piece
      end
    end
    lfgLog("解析活动: " .. (#actParsed > 0 and table.concat(actParsed, " || ") or "无"))

    -- 解析：挂牌常用字段
    local nameP, commentP = listingNameComment(row.id, info)
    lfgLog(string.format(
      "解析挂牌: leader=%q name明文=%q comment明文=%q playstyle=%s age=%s reqIlvl=%s contacted=%s",
      tostring(row.leader or ""),
      nameP,
      commentP,
      playstyleLabel(info),
      tostring(row.age or (info and info.age) or ""),
      tostring(info and info.requiredItemLevel or ""),
      tostring(row.contacted and true or false)
    ))

    -- 原始 + 解析：人数统计
    if type(C_LFGList.GetSearchResultMemberCounts) == "function" then
      local okM, mc = pcall(C_LFGList.GetSearchResultMemberCounts, row.id)
      if okM and type(mc) == "table" then
        local mcBits = {}
        for _, k in ipairs({
          "TANK", "HEALER", "DAMAGER", "NOROLE",
          "TANK_REMAINING", "HEALER_REMAINING", "DAMAGER_REMAINING",
        }) do
          if mc[k] ~= nil then mcBits[#mcBits + 1] = k .. "=" .. dumpValue(mc[k], 16) end
        end
        for k, v in pairs(mc) do
          local hit = false
          for _, kk in ipairs({
            "TANK", "HEALER", "DAMAGER", "NOROLE",
            "TANK_REMAINING", "HEALER_REMAINING", "DAMAGER_REMAINING",
          }) do
            if kk == k then hit = true break end
          end
          if not hit then mcBits[#mcBits + 1] = tostring(k) .. "=" .. dumpValue(v, 16) end
        end
        lfgLog("原始 MemberCounts: " .. table.concat(mcBits, " | "))
      else
        lfgLog("原始 MemberCounts: 读失败/" .. tostring(mc))
      end
    else
      lfgLog("原始 MemberCounts: API不存在")
    end
    local st = listingStats(row)
    lfgLog(string.format(
      "解析人数: total=%d tank=%d heal=%d dps=%d remTank=%s remHeal=%s remDps=%s",
      st.total or 0, st.tank or 0, st.healer or 0, st.dps or 0,
      tostring(st.remTank), tostring(st.remHeal), tostring(st.remDps)
    ))

    -- 原始 + 解析：每个队员
    local nMem = tonumber(info and info.numMembers) or 0
    if nMem < 1 then nMem = 1 end
    if nMem > 40 then nMem = 40 end
    if type(C_LFGList.GetSearchResultPlayerInfo) == "function" then
      for mi = 1, nMem do
        local okP, pi = pcall(C_LFGList.GetSearchResultPlayerInfo, row.id, mi)
        if okP and type(pi) == "table" then
          local pBits = {}
          for _, k in ipairs({
            "name", "className", "classFilename", "classFileName", "level",
            "assignedRole", "isLeader", "areaName", "lfgRoles",
            "soloRoleTank", "soloRoleHealer", "soloRoleDPS",
          }) do
            if pi[k] ~= nil then
              pBits[#pBits + 1] = k .. "=" .. dumpValue(pi[k], 32)
            end
          end
          for k, v in pairs(pi) do
            local known = ({
              name=true, className=true, classFilename=true, classFileName=true,
              level=true, assignedRole=true, isLeader=true, areaName=true,
              lfgRoles=true, soloRoleTank=true, soloRoleHealer=true, soloRoleDPS=true,
            })[k]
            if not known then
              pBits[#pBits + 1] = tostring(k) .. "=" .. dumpValue(v, 24)
            end
          end
          lfgLog(string.format("原始队员[%d]: %s", mi, table.concat(pBits, " | ")))
        else
          lfgLog(string.format("原始队员[%d]: 读失败/%s", mi, tostring(pi)))
        end
      end
    else
      lfgLog("原始队员: GetSearchResultPlayerInfo 不存在")
    end
    local members = collectListingMembers and collectListingMembers(row.id, info) or {}
    for mi, m in ipairs(members) do
      lfgLog(string.format(
        "解析队员[%d]: name=%q class=%q class_file=%q level=%s role=%s isHost=%s",
        mi,
        tostring(m.name or ""),
        tostring(m.class or ""),
        tostring(m.class_file or ""),
        tostring(m.level),
        tostring(m.role),
        tostring(m.isHost and true or false)
      ))
    end
    if #members == 0 then
      lfgLog("解析队员: 无")
    end

    local blob = rowShownText(row)
    lfgLog(string.format("解析搜索串(%d字节): %q", #blob, #blob > 160 and blob:sub(1, 160) or blob))
  end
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
  if type(GetAverageItemLevel) == "function" then
    local ok, avg = pcall(GetAverageItemLevel)
    if ok and tonumber(avg) then return math.floor(tonumber(avg)) end
  end
  if type(WGADB) == "table" and type(WGADB.characters) == "table" then
    local me = UnitName and UnitName("player")
    if me then
      for _, c in pairs(WGADB.characters) do
        if type(c) == "table" and bareName(c.name or ""):lower() == bareName(me):lower() then
          local il = tonumber(c.item_level or c.ilvl)
          if il then return math.floor(il) end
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

local function isContacted(leaderName)
  local db = ensureDb()
  local key = bareName(leaderName):lower()
  if key == "" then return false end
  local t = db.contacted[key]
  if not t then return false end
  -- 2 小时内算已联系
  return (time() - (tonumber(t) or 0)) < 7200
end

local function markContacted(leaderName)
  local db = ensureDb()
  local key = bareName(leaderName):lower()
  if key == "" then return end
  db.contacted[key] = time()
end

local function buildWhisper(result)
  local db = ensureDb()
  local tpl = db.whisper_template or ""
  local class, role, level = myClassRoleLevel()
  local activity = activityLabel(result and result.activityIDs)
  local map = {
    class = class,
    role = role,
    level = tostring(level or ""),
    activity = activity,
    ilvl = tostring(myItemLevel()),
  }
  local msg = tpl:gsub("{(%w+)}", function(k)
    return map[k] or ""
  end)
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
      if ok and type(info) == "table" and not info.isDelisted then
        local leader = info.leaderName or ""
        local actLevel = 0
        if type(info.activityIDs) == "table" and info.activityIDs[1]
          and type(C_LFGList.GetActivityInfoTable) == "function" then
          local ainfo = C_LFGList.GetActivityInfoTable(info.activityIDs[1])
          local _, lo = levelBandText(ainfo)
          actLevel = tonumber(lo) or 0
        end
        rows[#rows + 1] = {
          id = rid,
          info = info,
          leader = leader,
          age = tonumber(info.age) or 0,
          contacted = isContacted(leader),
          actLevel = actLevel,
          selfParty = isSelfListing(info, rid) and 1 or 0,
        }
      end
    end
  end
  local kept = {}
  for _, row in ipairs(rows) do
    -- 自己的队伍不过滤掉，始终留在列表里
    if row.selfParty == 1 or rowPassesAdvancedFilter(row) then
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
  -- 本地过滤：优先用上一帧已经画在列表上的文字（含说明）
  local beforeN = #rows
  dumpListedRows(rows)
  local q = tostring(searchQuery or ""):match("^%s*(.-)%s*$") or ""
  q = q:lower()
  if q ~= "" then
    local filtered = {}
    local hitListed, hitShown, emptyBlob = 0, 0, 0
    for _, row in ipairs(rows) do
      -- 每次用当前说明/活动名重新拼，不用旧缓存（旧缓存里没有说明）
      local blob = rowShownText(row)
      hitShown = hitShown + 1
      if listedText[row.id] then hitListed = hitListed + 1 end
      if type(blob) ~= "string" or blob == "" then
        emptyBlob = emptyBlob + 1
        blob = ""
      end
      local matched = false
      if not isSecret(blob) then
        local okFind, hit = pcall(function()
          return blob:lower():find(q, 1, true) ~= nil
        end)
        matched = okFind and hit or false
      end
      if matched then
        filtered[#filtered + 1] = row
      end
    end
    local sample, cType, cLen, nameLen = "", "nil", 0, 0
    local info0 = rows[1] and rows[1].info
    if info0 then
      local c = info0.comment
      cType = type(c)
      if type(issecretvalue) == "function" and c ~= nil then
        local okS, sec = pcall(issecretvalue, c)
        if okS and sec then cType = "secret" end
      end
      local plainC = plainText(c)
      cLen = #plainC
      nameLen = #plainText(info0.name)
      sample = plainC ~= "" and plainC:sub(1, 24) or (listedText[rows[1].id] or ""):sub(1, 40)
    end
    lfgLog(string.format(
      "过滤 q=%q 前%d 后%d 已画文本%d 现场生成%d 空文本%d | 首条comment=%s plain=%d name=%d 样例=%q",
      q, beforeN, #filtered, hitListed, hitShown, emptyBlob, cType, cLen, nameLen, sample
    ))
    rows = filtered
  end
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
  if n:find("任务", 1, true) or n:find("地图", 1, true) then return 2 end
  if n:find("战场", 1, true) then return 3 end
  if n:find("自定义", 1, true) then return 4 end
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
    -- 地下城 / 任务地图都按推荐等级升序
    if (a.minLevel or 0) ~= (b.minLevel or 0) then
      return (a.minLevel or 0) < (b.minLevel or 0)
    end
    if (a.maxLevel or 0) ~= (b.maxLevel or 0) then
      return (a.maxLevel or 0) < (b.maxLevel or 0)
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

local function classIconCoords(file)
  return file and CLASS_ICON_COORDS[file] or nil
end

listingStats = function(row)
  if row._stats then return row._stats end
  local members = collectListingMembers and collectListingMembers(row.id, row.info) or {}
  local tank, healer, dps = 0, 0, 0
  local classes = {}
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
    if cf then classes[cf] = true end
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
    classes = classes,
    remTank = remTank,
    remHeal = remHeal,
    remDps = remDps,
  }
  row._stats = st
  return st
end

rowPassesAdvancedFilter = function(row)
  local f = lfgFilter
  local st = listingStats(row)
  local needTank = st.remTank ~= nil and st.remTank > 0 or (st.remTank == nil and st.tank < 1)
  local needHeal = st.remHeal ~= nil and st.remHeal > 0 or (st.remHeal == nil and st.healer < 1)
  local needDps = st.remDps ~= nil and st.remDps > 0 or (st.remDps == nil and true)
  if f.needTank and not needTank then return false end
  if f.needHealer and not needHeal then return false end
  if f.needDps and not needDps then return false end
  if f.hasTank and st.tank < 1 then return false end
  if f.hasHealer and st.healer < 1 then return false end
  for file, on in pairs(f.excludeClasses) do
    if on and st.classes[file] then return false end
  end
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
  return {
    name = rawName,
    namePlain = namePlain,
    class = className,
    classPlain = classPlain,
    class_file = classFile,
    level = level,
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

local function layoutLfgToolbar(p)
  if not p or not p.catBtn then return end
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
  if p.filterBtn then
    p.filterBtn:SetHeight(TOOL_H)
    p.filterBtn:ClearAllPoints()
    p.filterBtn:SetPoint("TOPRIGHT", 0, 0)
  end
  if p.refreshBtn then
    p.refreshBtn:SetHeight(TOOL_H)
    p.refreshBtn:ClearAllPoints()
    if p.filterBtn then
      p.refreshBtn:SetPoint("RIGHT", p.filterBtn, "LEFT", -6, 0)
    else
      p.refreshBtn:SetPoint("TOPRIGHT", 0, 0)
    end
  end
  if p.searchBox then
    local box = p.searchBox._paper or p.searchBox
    box:SetHeight(TOOL_H)
    if p.searchBox.SetHeight and p.searchBox ~= box then
      p.searchBox:SetHeight(TOOL_H - 4)
    end
    box:ClearAllPoints()
    box:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    if p.refreshBtn then
      box:SetPoint("RIGHT", p.refreshBtn, "LEFT", -8, 0)
    end
  end
end

local function layoutLfgBody(p)
  if not p or not p.list then return end
  local right = filterOpen and (FILTER_W + 8) or 0
  p.list:ClearAllPoints()
  p.list:SetPoint("TOPLEFT", 0, -TOOL_ROW)
  p.list:SetPoint("BOTTOMRIGHT", -right, 0)
  if p.filterPanel then
    if filterOpen then p.filterPanel:Show() else p.filterPanel:Hide() end
  end
  if p.filterBtn and p.filterBtn.SetSelected then
    p.filterBtn:SetSelected(filterOpen)
  end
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
  local caret = (btn.caretIcon and (btn.caretIcon:GetWidth() or 12) + 10) or 16
  local textW = 80
  if btn.label and btn.label.GetStringWidth then
    textW = btn.label:GetStringWidth() or textW
  end
  -- 工具栏上自适应，但留给搜索框足够空间
  local w = math.max(120, math.min(320, math.ceil(textW) + caret + 20))
  btn:SetWidth(w)
end

local function syncLfgPickers(p)
  if not p or not p.catBtn then return end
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

local function ensureActivityMenu()
  if activityMenu then return activityMenu end
  local menu = Widgets:Panel(UIParent, "WGALfgActivityMenu")
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetFrameLevel(600)
  menu:SetSize(280, 360)
  menu:EnableMouse(true)
  menu:Hide()
  menu.rows = {}
  local doneBtn = Widgets:Button(menu, "完成", 52, 24)
  doneBtn:SetContained(true)
  doneBtn:SetPoint("TOPRIGHT", -8, -8)
  doneBtn:SetScript("OnClick", function()
    menu:Hide()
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
    if lfgPanel then openActivityMenu(lfgPanel) end
  end)
  menu.levelBtn = levelBtn
  local clearBtn = Widgets:Button(menu, "清空", 52, 24)
  clearBtn:SetPoint("LEFT", levelBtn, "RIGHT", 6, 0)
  clearBtn:SetScript("OnClick", function()
    selectedActivities = {}
    selectedActivityNames = {}
    if lfgPanel then
      syncLfgPickers(lfgPanel)
      openActivityMenu(lfgPanel)
    end
  end)
  menu.scroll = Widgets:ScrollArea(menu, 260, 300)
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
    row:SetPoint("TOPLEFT", 4, -((i - 1) * 28))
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
      syncLfgPickers(p)
    end)
    row:Show()
  end
  for i = #acts + 1, #menu.rows do menu.rows[i]:Hide() end
  if menu.scroll.SetContentHeight then
    menu.scroll:SetContentHeight(math.max(28, #acts * 28))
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

paintResults = function(p)
  if not p or not p.list then return end
  for _, line in ipairs(resultLines) do line:Hide() end
  local rows, totalFound = collectResults()
  local listW = (p.list.child and p.list.child:GetWidth()) or 700
  if #rows == 0 then
    if p.empty then
      local tip = "暂无列表"
      if not apiReady() then
        tip = "当前客户端未开放寻求组队 API"
      elseif searching then
        tip = "正在搜索…"
      else
        local q = tostring(searchQuery or ""):match("^%s*(.-)%s*$") or ""
        if q ~= "" then
          tip = "无匹配「" .. q .. "」\n可以搜索活动名/队长/职业，说明搜不到。"
        else
          tip = "选好类别和活动后点右侧「刷新」\n可以搜索活动名/队长/职业，说明搜不到。"
        end
      end
      p.empty:SetText(tip)
      p.empty:Show()
    end
    p.list:SetContentHeight(40)
    if p.status then p.status:SetText(searching and "搜索中…" or "0 条结果") end
    return
  end
  if p.empty then p.empty:Hide() end
  local ROW_H = 64
  for i, row in ipairs(rows) do
    local line = resultLines[i]
    if not line then
      line = Widgets:Row(p.list.child, listW, ROW_H)
      line:SetScript("OnClick", function(self)
        selectedResultId = self._rid
        paintResults(p)
      end)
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
          print("|cff33ff99WGA|r 已密语 " .. tostring(r.leader))
          paintResults(p)
        end
      end)
      resultLines[i] = line
    end
    line:SetHeight(ROW_H)
    line._rid = row.id
    line._row = row
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * (ROW_H + 4)))
    line:SetWidth(listW)
    local info = row.info
    local title = activityLabel(info.activityIDs)
    -- 任务/地图结果标题补推荐等级
    if type(info.activityIDs) == "table" and info.activityIDs[1] and type(C_LFGList.GetActivityInfoTable) == "function" then
      local ainfo = C_LFGList.GetActivityInfoTable(info.activityIDs[1])
      local band = levelBandText(ainfo)
      if band and not tostring(title):find(band, 1, true) then
        title = title .. "（" .. band .. "）"
      end
    end
    local bits = {}
    local ps = playstyleLabel(info)
    if ps ~= "" then bits[#bits + 1] = ps end
    local req = tonumber(info.requiredItemLevel) or 0
    if req > 0 then bits[#bits + 1] = "装等≥" .. tostring(math.floor(req)) end
    if row.selfParty == 1 then bits[#bits + 1] = "自己" end
    if row.contacted then bits[#bits + 1] = "已联系" end
    local comment = safeComment(info, row.id)
    if comment ~= "" then bits[#bits + 1] = comment end
    line.title:SetText(title)
    line.sub:SetText(#bits > 0 and table.concat(bits, " · ") or " ")
    local rightPad = 8
    if line.whisperBtn then
      if row.leader ~= "" then
        line.whisperBtn:Show()
        rightPad = 64
      else
        line.whisperBtn:Hide()
      end
    end
    local members = collectListingMembers(row.id, info)
    local reserve = rightPad
    if WGA.MemberPaint and WGA.MemberPaint.paintRowMembers then
      reserve = WGA.MemberPaint.paintRowMembers(line, members, rightPad, { noBg = true }) or rightPad
    else
      lfgLog(string.format("#%s 队员槽未挂载 MemberPaint，members=%d", tostring(row.id), #members))
    end
    if line.title then
      line.title:ClearAllPoints()
      line.title:SetPoint("TOPLEFT", 12, -8)
      line.title:SetPoint("TOPRIGHT", -reserve, -8)
    end
    if line.sub then
      line.sub:ClearAllPoints()
      line.sub:SetPoint("BOTTOMLEFT", 12, 8)
      line.sub:SetPoint("BOTTOMRIGHT", -reserve, 8)
    end
    if line.SetSelected then line:SetSelected(row.id == selectedResultId) end
    -- 只缓存可搜索的明文。说明若是 secret，GetText 读回后 :find 会直接报错，过滤就失效
    local listed = rowShownText(row)
    if listed ~= "" then
      row._listed = listed
      listedText[row.id] = listed
    end
    local rawNote = info and info.comment
    if rawNote and rawNote ~= "" and publicString(rawNote) == "" and line.sub and line.sub.SetFormattedText then
      local base = publicString(line.sub:GetText())
      if base == "" then base = title end
      pcall(line.sub.SetFormattedText, line.sub, "%s · %s", base, rawNote)
    end
    line:Show()
  end
  for i = #rows + 1, #resultLines do resultLines[i]:Hide() end
  p.list:SetContentHeight(math.max(ROW_H, #rows * (ROW_H + 4)))
  if p.status then
    local more = ""
    if tonumber(totalFound) and tonumber(totalFound) > #rows then
      more = string.format(" / 共 %d", tonumber(totalFound))
    end
    p.status:SetText(string.format("显示 %d%s · 类别 %s", #rows, more, tostring(selectedCategoryId or "-")))
  end
end

doSearch = function(p)
  if not apiReady() then
    print("|cffff6666WGA|r 寻求组队 API 不可用")
    paintResults(p)
    return
  end
  if not selectedCategoryId then
    currentCategory()
    if p then syncLfgPickers(p) end
  end
  if not selectedCategoryId then
    print("|cffff6666WGA|r 无可用类别")
    return
  end
  searching = true
  if p and p.status then p.status:SetText("搜索中…") end
  paintResults(p)
  local actIds = selectedActivityIdList()
  -- 必须在硬件事件（按钮点击）内调用；禁止定时器搜
  local ok, err = pcall(function()
    if #actIds > 0 then
      C_LFGList.Search(selectedCategoryId, 0, 0, nil, false, nil, actIds)
    else
      C_LFGList.Search(selectedCategoryId)
    end
  end)
  if not ok then
    searching = false
    print("|cffff6666WGA|r 搜索失败：" .. tostring(err))
    paintResults(p)
  end
end

local function schedulePaint()
  if not lfgPanel or not lfgPanel:IsShown() then return end
  if paintPending then return end
  paintPending = true
  local function run()
    paintPending = false
    searching = false
    if lfgPanel and lfgPanel:IsShown() then
      paintResults(lfgPanel)
    end
  end
  -- 合并同一帧内多次结果事件，避免逐条重绘把客户端卡死
  if C_Timer and C_Timer.After then
    C_Timer.After(0.15, run)
  else
    run()
  end
end

local function bindEvents()
  if eventFrame then return end
  eventFrame = CreateFrame("Frame")
  -- 不监听 LFG_LIST_SEARCH_RESULT_UPDATED：每条结果都会触发，全量重绘会脚本超时
  eventFrame:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
  eventFrame:RegisterEvent("LFG_LIST_SEARCH_FAILED")
  eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
  eventFrame:SetScript("OnEvent", function(_, event)
    if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
      schedulePaint()
    elseif event == "LFG_LIST_SEARCH_FAILED" then
      searching = false
      paintPending = false
      if lfgPanel and lfgPanel:IsShown() then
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
  hideLfgMenus()
  if lfgPanel then lfgPanel:Hide() end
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

function WGA.MountLfgPanel(parent)
  if lfgPanel then return lfgPanel end
  if not Widgets or not Theme then return nil end
  ensureDb()
  bindEvents()
  loadGroupFinder()

  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()

  p.catBtn = Widgets:Button(p, "地下城", 120, TOOL_H)
  Widgets:AttachCaret(p.catBtn, 12)
  p.catBtn:SetScript("OnClick", function()
    if categoryMenu and categoryMenu:IsShown() then
      categoryMenu:Hide()
      return
    end
    openCategoryMenu(p)
  end)

  p.actBtn = Widgets:Button(p, "选择地下城", 160, TOOL_H)
  Widgets:AttachCaret(p.actBtn, 12)
  p.actBtn:SetScript("OnClick", function()
    if activityMenu and activityMenu:IsShown() then
      activityMenu:Hide()
      return
    end
    openActivityMenu(p)
  end)

  p.filterBtn = Widgets:Button(p, "筛选", 64, TOOL_H)
  p.filterBtn:SetScript("OnClick", function()
    hideLfgMenus()
    filterOpen = not filterOpen
    layoutLfgBody(p)
  end)

  p.refreshBtn = Widgets:Button(p, "刷新", 64, TOOL_H)
  p.refreshBtn:SetContained(true)
  p.refreshBtn:SetScript("OnClick", function()
    hideLfgMenus()
    doSearch(p)
  end)

  p.searchBox = Widgets:Input(p, 180, TOOL_H)
  p.searchBox:SetText("")
  p.searchBox._hint = p.searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  p.searchBox._hint:SetPoint("LEFT", 0, 0)
  p.searchBox._hint:SetPoint("RIGHT", -2, 0)
  p.searchBox._hint:SetJustifyH("LEFT")
  p.searchBox._hint:SetWordWrap(false)
  p.searchBox._hint:SetText("可以搜索活动名/队长/职业，说明搜不到。")
  do
    local mc = Theme:Color("muted")
    p.searchBox._hint:SetTextColor(mc[1], mc[2], mc[3], 0.9)
  end
  p.searchBox:SetScript("OnTextChanged", function(self, userInput)
    local okT, text = pcall(self.GetText, self)
    searchQuery = okT and tostring(text or "") or ""
    if self._hint then
      if searchQuery:match("%S") then self._hint:Hide() else self._hint:Show() end
    end
    lfgLog(string.format(
      "输入 q=%q user=%s searching=%s shown=%s",
      searchQuery, tostring(userInput), tostring(searching), tostring(p:IsShown())
    ))
    -- searching 只表示服务器刷新中；本地过滤不能被它挡住
    if p:IsShown() then
      paintResults(p)
    else
      lfgLog("输入被跳过：面板未显示")
    end
  end)
  p.searchBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    searchQuery = tostring(self:GetText() or "")
    doSearch(p)
  end)

  p.list = Widgets:ScrollArea(p, 700, 400)
  p.empty = Widgets:Text(p, "small", "", "muted")
  p.empty:SetPoint("TOPLEFT", p.list, "TOPLEFT", 12, -12)
  p.empty:SetPoint("RIGHT", p.list, "RIGHT", -12, 0)
  p.empty:SetJustifyH("LEFT")
  if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end

  p.filterPanel = Widgets:Panel(p)
  p.filterPanel:SetWidth(FILTER_W)
  p.filterPanel:SetPoint("TOPRIGHT", 0, -TOOL_ROW)
  p.filterPanel:SetPoint("BOTTOMRIGHT", 0, 0)
  p.filterPanel:Hide()

  local fp = p.filterPanel
  local title = Widgets:Text(fp, "body", "筛选", "text")
  title:SetPoint("TOPLEFT", 12, -12)

  local y = -36
  local function sectionLabel(text)
    local fs = Widgets:Text(fp, "small", text, "muted")
    fs:SetPoint("TOPLEFT", 12, y)
    y = y - 18
    return fs
  end
  local function makeToggle(label, w, onClick)
    local btn = Widgets:Button(fp, label, w or 78, 24)
    btn:SetScript("OnClick", onClick)
    return btn
  end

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
      paintResults(p)
    end)
    if sortPrev then
      btn:SetPoint("LEFT", sortPrev, "RIGHT", 6, 0)
    else
      btn:SetPoint("TOPLEFT", 12, y)
    end
    btn:SetSelected(lfgFilter.sort == opt.id)
    fp.sortButtons[opt.id] = btn
    sortPrev = btn
  end
  y = y - 32

  sectionLabel("职责与成员")
  local roleOpts = {
    { key = "needTank", label = "缺坦克" },
    { key = "needHealer", label = "缺治疗" },
    { key = "needDps", label = "缺伤害" },
    { key = "hasTank", label = "有坦克" },
    { key = "hasHealer", label = "有治疗" },
  }
  fp.roleButtons = {}
  local col, rowIdx = 0, 0
  for _, opt in ipairs(roleOpts) do
    local btn = makeToggle(opt.label, 78, function(self)
      lfgFilter[opt.key] = not lfgFilter[opt.key]
      self:SetSelected(lfgFilter[opt.key])
      paintResults(p)
    end)
    btn:SetPoint("TOPLEFT", 12 + col * 84, y - rowIdx * 28)
    btn:SetSelected(lfgFilter[opt.key])
    fp.roleButtons[opt.key] = btn
    col = col + 1
    if col >= 3 then
      col = 0
      rowIdx = rowIdx + 1
    end
  end
  y = y - (math.ceil(#roleOpts / 3) * 28) - 8

  sectionLabel("排除职业")
  fp.classButtons = {}
  col, rowIdx = 0, 0
  for _, opt in ipairs(FOREVER_FILTER_CLASSES) do
    local btn = makeToggle(opt.label, 36, function(self)
      local on = not lfgFilter.excludeClasses[opt.file]
      lfgFilter.excludeClasses[opt.file] = on or nil
      self:SetSelected(on)
      paintResults(p)
    end)
    local coords = classIconCoords(opt.file)
    if coords then
      local tex = btn:CreateTexture(nil, "ARTWORK")
      tex:SetSize(16, 16)
      tex:SetPoint("LEFT", 6, 0)
      tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
      tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
      if btn.label then
        btn.label:ClearAllPoints()
        btn.label:SetPoint("LEFT", tex, "RIGHT", 4, 0)
        btn.label:SetPoint("RIGHT", -4, 0)
      end
      btn:SetWidth(52)
    end
    btn:SetPoint("TOPLEFT", 12 + col * 56, y - rowIdx * 28)
    btn:SetSelected(lfgFilter.excludeClasses[opt.file] and true or false)
    fp.classButtons[opt.file] = btn
    col = col + 1
    if col >= 4 then
      col = 0
      rowIdx = rowIdx + 1
    end
  end

  local clearBtn = Widgets:Button(fp, "清空", 72, 26)
  clearBtn:SetPoint("BOTTOMLEFT", 12, 12)
  clearBtn:SetScript("OnClick", function()
    lfgFilter.sort = "members_desc"
    lfgFilter.needTank = false
    lfgFilter.needHealer = false
    lfgFilter.needDps = false
    lfgFilter.hasTank = false
    lfgFilter.hasHealer = false
    lfgFilter.excludeClasses = {}
    for id, b in pairs(fp.sortButtons) do
      b:SetSelected(id == "members_desc")
    end
    for _, b in pairs(fp.roleButtons) do
      b:SetSelected(false)
    end
    for _, b in pairs(fp.classButtons) do
      b:SetSelected(false)
    end
    paintResults(p)
  end)

  local doneBtn = Widgets:Button(fp, "完成", 72, 26)
  doneBtn:SetContained(true)
  doneBtn:SetPoint("BOTTOMRIGHT", -12, 12)
  doneBtn:SetScript("OnClick", function()
    filterOpen = false
    layoutLfgBody(p)
  end)

  syncLfgPickers(p)
  layoutLfgBody(p)
  paintPartyBar(p)
  paintResults(p)

  lfgPanel = p
  return p
end

function WGA.InitLfgUI()
  ensureDb()
  bindEvents()
end
