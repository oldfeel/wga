--[[ 公会 scope 就绪：g:公会名-规范化服务器（对齐 Snapshot 采集路径）]]

WGA = WGA or {}

local currentScope = nil
local lastReason = nil
local listeners = {}

local function normalizeRealm(realm)
  if type(realm) ~= "string" or realm == "" then return nil end
  local n = realm:gsub("[%s%-]", "")
  if n == "" then return nil end
  return n
end

local function nonEmptyRealm(r)
  if type(r) ~= "string" then return nil end
  local t = r:match("^%s*(.-)%s*$") or ""
  if t == "" then return nil end
  -- 仅空白/连字符的无效名
  if normalizeRealm(t) == nil then return nil end
  return t
end

--- Forever 上 GetRealmName / GetNormalizedRealmName 常为空；多路兜底
local function playerRealmFallback()
  if type(GetNormalizedRealmName) == "function" then
    local ok, r = pcall(GetNormalizedRealmName)
    if ok then
      r = nonEmptyRealm(r)
      if r then return r end
    end
  end
  if type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok then
      r = nonEmptyRealm(r)
      if r then return r end
    end
  end
  if type(UnitFullName) == "function" then
    local ok, _, realm = pcall(UnitFullName, "player")
    if ok then
      realm = nonEmptyRealm(realm)
      if realm then return realm end
    end
  end
  if type(UnitName) == "function" then
    local ok, _, realm = pcall(UnitName, "player")
    if ok then
      realm = nonEmptyRealm(realm)
      if realm then return realm end
    end
  end
  -- 最近快照 / 名册
  if WGADB and type(WGADB.last) == "table" then
    local c = WGADB.last.character
    if type(c) == "table" then
      local r = nonEmptyRealm(c.realm)
      if r then return r end
    end
    local g = WGADB.last.guild
    if type(g) == "table" then
      local r = nonEmptyRealm(g.realm_name)
      if r then return r end
    end
  end
  if WGADB and type(WGADB.guild_roster) == "table" then
    local r = nonEmptyRealm(WGADB.guild_roster.realm_name)
    if r then return r end
  end
  -- 无限服单服体验：客户端常不提供 realm 字符串，用稳定占位以便 scope / 主持人解析
  return "Forever"
end

--- 供活动创建等复用
function WGA.ResolvePlayerRealm()
  return playerRealmFallback()
end

local function tipScanGuildName()
  local tipName = "WGAGuildScopeTip"
  local tip = _G[tipName]
  if not tip then
    local ok, frame = pcall(CreateFrame, "GameTooltip", tipName, UIParent, "GameTooltipTemplate")
    if ok then tip = frame end
  end
  if not tip then return nil end
  tip:SetOwner(UIParent, "ANCHOR_NONE")
  tip:ClearLines()
  local setOk = pcall(function() tip:SetUnit("player") end)
  local gname = nil
  if setOk then
    local n = tip:NumLines() or 0
    for i = 1, n do
      local fs = _G[tipName .. "TextLeft" .. i]
      local text = fs and fs:GetText()
      if type(text) == "string" then
        local m = text:match("^%s*<([^>]+)>")
        if m and m ~= "" then
          gname = m
          break
        end
      end
    end
  end
  tip:Hide()
  return gname
end

local function readGuildNameAndRealm()
  local gname, guildRealm

  if type(GetGuildInfo) == "function" then
    local ok, a, b, c, d = pcall(GetGuildInfo, "player")
    if ok and type(a) == "string" and a ~= "" then
      gname, guildRealm = a, d
      -- 有的客户端第 4 返回不是 realm（可能是数字）
      if type(guildRealm) ~= "string" then
        guildRealm = nil
      end
    end
    if not gname or gname == "" then
      ok, a, b, c, d = pcall(GetGuildInfo)
      if ok and type(a) == "string" and a ~= "" then
        gname, guildRealm = a, d
        if type(guildRealm) ~= "string" then
          guildRealm = nil
        end
      end
    end
  end

  if (not gname or gname == "") then
    gname = tipScanGuildName()
  end

  if (not gname or gname == "") and type(GetGuildName) == "function" then
    local ok, a = pcall(GetGuildName)
    if ok and type(a) == "string" and a ~= "" then
      gname = a
    end
  end

  -- 快照里已有公会名时兜底（桌面/上次采集）
  if (not gname or gname == "") and WGADB and type(WGADB.last) == "table" then
    local g = WGADB.last.guild
    if type(g) == "table" and type(g.name) == "string" and g.name ~= "" then
      gname = g.name
      if type(g.realm_name) == "string" and g.realm_name ~= "" then
        guildRealm = guildRealm or g.realm_name
      end
    end
  end

  if not gname or gname == "" then
    return nil, nil, "guild_not_ready"
  end

  -- 无效/空白服务器名（含快照里的 "-"）一律走多路兜底，最终可为 Forever
  local realm = nonEmptyRealm(guildRealm) or playerRealmFallback()
  return gname, realm, nil
end

local function requestRoster()
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    pcall(C_GuildInfo.GuildRoster)
  elseif GuildRoster then
    pcall(GuildRoster)
  end
end

local function fire(scope)
  for _, fn in ipairs(listeners) do
    pcall(fn, scope)
  end
end

function WGA.OnGuildScopeChanged(fn)
  if type(fn) == "function" then
    listeners[#listeners + 1] = fn
  end
end

function WGA.CurrentGuildScope()
  return currentScope
end

function WGA.GuildScopeReady()
  return currentScope ~= nil
end

function WGA.GuildScopeReason()
  return lastReason
end

--- 从 scope 取公会名（g:名-服务器）
function WGA.GuildNameFromScope(scope)
  if type(scope) ~= "string" or scope == "" then return nil end
  local rest = scope:match("^g:(.+)$") or scope
  local name = rest:match("^(.-)%-") or rest
  name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
  if name == "" then return nil end
  return name
end

function WGA.CurrentGuildName()
  return WGA.GuildNameFromScope(currentScope)
end

--- 活动列表「正在查看」的公会（可与当前登录角色公会不同）
function WGA.GetActivityViewGuild()
  WGADB = WGADB or {}
  local v = WGADB.activity_view_guild
  if type(v) == "string" then
    v = v:match("^%s*(.-)%s*$") or ""
    if v ~= "" then return v end
  end
  return WGA.CurrentGuildName()
end

function WGA.SetActivityViewGuild(name)
  WGADB = WGADB or {}
  if type(name) == "string" then
    name = name:match("^%s*(.-)%s*$") or ""
  else
    name = ""
  end
  if name == "" then
    WGADB.activity_view_guild = nil
  else
    WGADB.activity_view_guild = name
  end
  fire(currentScope)
  if WGA.RefreshActivityUI then
    pcall(WGA.RefreshActivityUI)
  end
  return WGA.GetActivityViewGuild()
end

--- 收集已知公会：当前角色 + 多会缓存 + 各角色快照
function WGA.ListKnownGuilds()
  local byLower = {}
  local function add(name, scope, tag)
    if type(name) ~= "string" then return end
    name = name:match("^%s*(.-)%s*$") or ""
    if name == "" then return end
    local key = string.lower(name)
    local e = byLower[key]
    if not e then
      byLower[key] = {
        name = name,
        scope = type(scope) == "string" and scope or nil,
        is_current = false,
        tags = {},
      }
      e = byLower[key]
    end
    if type(scope) == "string" and scope ~= "" and (not e.scope or e.scope == "") then
      e.scope = scope
    end
    if tag then e.tags[tag] = true end
  end

  local curName = WGA.CurrentGuildName()
  if curName then
    add(curName, currentScope, "current")
  end

  if WGADB and type(WGADB.activity_meta) == "table" then
    local meta = WGADB.activity_meta
    if type(meta.guild_name) == "string" then
      add(meta.guild_name, meta.guild_scope, "meta")
    end
    if type(meta.guilds) == "table" then
      for _, g in ipairs(meta.guilds) do
        if type(g) == "string" then
          add(g, nil, "meta")
        elseif type(g) == "table" and type(g.name) == "string" then
          add(g.name, g.scope or g.guild_scope, "meta")
        end
      end
    end
  end

  if WGADB and type(WGADB.activity_cache) == "table" then
    for _, a in ipairs(WGADB.activity_cache) do
      if type(a) == "table" then
        if type(a.guild_name) == "string" then
          add(a.guild_name, a.guild_scope, "cache")
        elseif type(a.guild_scope) == "string" then
          add(WGA.GuildNameFromScope(a.guild_scope), a.guild_scope, "cache")
        end
      end
    end
  end

  if WGADB and type(WGADB.chars) == "table" then
    for _, snap in pairs(WGADB.chars) do
      if type(snap) == "table" and type(snap.guild) == "table" then
        local g = snap.guild
        if type(g.name) == "string" and g.name ~= "" then
          local sc = nil
          if type(g.realm_name) == "string" and g.realm_name ~= "" then
            local nr = normalizeRealm(g.realm_name) or g.realm_name
            sc = "g:" .. g.name .. "-" .. nr
          end
          add(g.name, sc, "char")
        end
      end
    end
  end

  if curName and byLower[string.lower(curName)] then
    byLower[string.lower(curName)].is_current = true
  end

  local list = {}
  for _, e in pairs(byLower) do
    list[#list + 1] = e
  end
  table.sort(list, function(a, b)
    if a.is_current ~= b.is_current then
      return a.is_current
    end
    return tostring(a.name) < tostring(b.name)
  end)
  return list
end

--- 强制重读；返回 scope 或 nil, reason
function WGA.CheckGuildScope()
  -- 不因 IsInGuild()==false 直接放弃：Forever 上偶发滞后，仍尝试 GetGuildInfo / tip
  requestRoster()
  local gname, realm, reason = readGuildNameAndRealm()
  lastReason = reason
  local scope = nil
  if gname then
    local nr = normalizeRealm(realm) or "Forever"
    scope = "g:" .. gname .. "-" .. nr
    lastReason = nil
  elseif reason == nil then
    lastReason = "guild_not_ready"
  end

  if scope ~= currentScope then
    currentScope = scope
    fire(currentScope)
  end
  return currentScope, lastReason
end

function WGA.NormalizeRealmName(realm)
  return normalizeRealm(realm)
end

function WGA.InitGuildScope()
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:RegisterEvent("PLAYER_GUILD_UPDATE")
  pcall(function() f:RegisterEvent("GUILD_ROSTER_UPDATE") end)
  f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
      requestRoster()
    end
    WGA.CheckGuildScope()
    -- 登录后名册常滞后，短延迟再试几次
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
      if C_Timer and C_Timer.After then
        C_Timer.After(1, function() WGA.CheckGuildScope() end)
        C_Timer.After(3, function() WGA.CheckGuildScope() end)
        C_Timer.After(8, function() WGA.CheckGuildScope() end)
      end
    end
  end)
  requestRoster()
  WGA.CheckGuildScope()
end
