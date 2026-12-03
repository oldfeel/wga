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

local function playerRealmFallback()
  if type(GetNormalizedRealmName) == "function" then
    local ok, r = pcall(GetNormalizedRealmName)
    if ok and type(r) == "string" and r ~= "" then return r end
  end
  if type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok and type(r) == "string" and r ~= "" then return r end
  end
  -- UnitName 第二返回偶发带服务器
  if type(UnitName) == "function" then
    local ok, _, realm = pcall(UnitName, "player")
    if ok and type(realm) == "string" and realm ~= "" then return realm end
  end
  if type(UnitFullName) == "function" then
    local ok, _, realm = pcall(UnitFullName, "player")
    if ok and type(realm) == "string" and realm ~= "" then return realm end
  end
  return nil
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

  local realm = guildRealm
  if type(realm) ~= "string" or realm == "" then
    realm = playerRealmFallback()
  end
  if type(realm) ~= "string" or realm == "" then
    return gname, nil, "realm_not_ready"
  end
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

--- 强制重读；返回 scope 或 nil, reason
function WGA.CheckGuildScope()
  -- 不因 IsInGuild()==false 直接放弃：Forever 上偶发滞后，仍尝试 GetGuildInfo / tip
  requestRoster()
  local gname, realm, reason = readGuildNameAndRealm()
  lastReason = reason
  local scope = nil
  if gname and realm then
    local nr = normalizeRealm(realm)
    if nr then
      scope = "g:" .. gname .. "-" .. nr
      lastReason = nil
    else
      lastReason = "realm_not_ready"
    end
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
