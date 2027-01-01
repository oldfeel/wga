--[[ 战士战斗怒吼监控。只在战斗中显示在个人头像下方。
     脱战时先记下剩余时间；战斗中增益读不到时，沿用记下的时间，并用自己的施法重新计时。 ]]

local SHOUT_IDS = {
  [6673] = true, [5242] = true, [6192] = true, [11549] = true,
  [11550] = true, [11551] = true, [25289] = true, [27578] = true,
}
local SHOUT_LIST = { 6673, 5242, 6192, 11549, 11550, 11551, 25289, 27578 }
local SHOUT_NAMES = { ["战斗怒吼"] = true, ["Battle Shout"] = true }
local BASE_DURATION = 180
local WARN_LEFT = 30
local CAST_GRACE = 1.2
local ICON_NORMAL = 24
local ICON_ALERT = 40
local VALID_POINTS = {
  CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
  TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local frame
local icon
local glow
local timeText
local subText
local highlight = false
local events
local hooksReady = false
local elapsed = 0
local castAt = 0
local shout = {
  up = false,
  known = false,
  expires = nil,
  duration = BASE_DURATION,
  icon = nil,
  missing = nil,
  missingNames = nil,
  scanned = false,
}

local function secret(v)
  if type(v) == "nil" then return false end
  if type(issecretvalue) == "function" then
    local ok, yes = pcall(issecretvalue, v)
    if ok and yes then return true end
  end
  if type(canaccessvalue) == "function" then
    local ok, can = pcall(canaccessvalue, v)
    if ok and not can then return true end
  end
  return false
end

local function plain(v, kind)
  return type(v) == kind and not secret(v)
end

local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d = pcall(fn, ...)
  if ok then return a, b, c, d end
end

local function field(tbl, key)
  if type(tbl) ~= "table" or secret(tbl) then return nil end
  local ok, v = pcall(function() return tbl[key] end)
  if not ok or secret(v) then return nil end
  return v
end

local function ensureDB()
  WGADB = WGADB or {}
  if type(WGADB.battle_shout) ~= "table" then WGADB.battle_shout = {} end
  local db = WGADB.battle_shout
  if db.enabled == nil then db.enabled = true end
  return db
end

function WGA.BattleShoutOn()
  return ensureDB().enabled and true or false
end

local function playerIsWarrior()
  local _, classFile = call(UnitClass, "player")
  return plain(classFile, "string") and classFile == "WARRIOR"
end

local function aurasBlocked()
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then
    local yes = call(C_Secrets.ShouldAurasBeSecret)
    if yes == true then return true end
  end
  return false
end

local function spellAuraReadable(spellId)
  if aurasBlocked() then
    if C_Secrets and C_Secrets.GetSpellAuraSecrecy then
      local level = call(C_Secrets.GetSpellAuraSecrecy, spellId)
      if plain(level, "number") and level == 0 then return true end
    end
    return false
  end
  if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
    local yes = call(C_Secrets.ShouldSpellAuraBeSecret, spellId)
    if yes == true then return false end
  end
  return true
end

local function auraIsShout(aura)
  local spellId = field(aura, "spellId")
  if plain(spellId, "number") and SHOUT_IDS[spellId] then return true end
  local name = field(aura, "name")
  return plain(name, "string") and SHOUT_NAMES[name] and true or false
end

local function readAuraTime(aura)
  local expires = field(aura, "expirationTime")
  local duration = field(aura, "duration")
  local iconId = field(aura, "icon")
  if plain(duration, "number") and duration > 0 then shout.duration = duration end
  if plain(iconId, "number") and iconId > 0 then shout.icon = iconId end
  if plain(expires, "number") and expires > 0 then
    return true, expires
  end
  return true, nil
end

-- 返回 found, expires, readable
-- readable 为假时，这次没读到不能当成增益已经消失
local function readUnitShout(unit)
  if unit == "player" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    local anyReadable = false
    for i = 1, #SHOUT_LIST do
      local spellId = SHOUT_LIST[i]
      if spellAuraReadable(spellId) then
        anyReadable = true
        local aura = call(C_UnitAuras.GetPlayerAuraBySpellID, spellId)
        if secret(aura) then return false, nil, false end
        if type(aura) == "table" then
          local up, expires = readAuraTime(aura)
          return up, expires, true
        end
      end
    end
    if anyReadable and not aurasBlocked() then return false, nil, true end
  end

  if aurasBlocked() then return false, nil, false end
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return false, nil, false end
  local saw = false
  for i = 1, 40 do
    local aura = call(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
    if aura == nil then break end
    if type(aura) ~= "table" or secret(aura) then return false, nil, false end
    saw = true
    if auraIsShout(aura) then
      local up, expires = readAuraTime(aura)
      return up, expires, true
    end
  end
  if saw or not aurasBlocked() then return false, nil, true end
  return false, nil, false
end

local function groupUnits()
  local units = { "player" }
  local raid = call(IsInRaid)
  if raid == true then
    local n = call(GetNumGroupMembers) or 0
    if plain(n, "number") then
      for i = 1, n do units[#units + 1] = "raid" .. i end
    end
    return units
  end
  local party = call(IsInGroup)
  if party == true then
    local n = call(GetNumSubgroupMembers) or 0
    if plain(n, "number") then
      for i = 1, n do units[#units + 1] = "party" .. i end
    end
  end
  return units
end

local function unitLabel(unit)
  local name = call(UnitName, unit)
  if plain(name, "string") and name ~= "" then return name end
  return unit
end

local function scanGroup()
  shout.missing = nil
  shout.missingNames = nil
  shout.scanned = false
  if aurasBlocked() then return end
  local units = groupUnits()
  if #units <= 1 then
    shout.scanned = true
    shout.missing = 0
    return
  end
  local missing, names = 0, {}
  for i = 1, #units do
    local unit = units[i]
    local exists = call(UnitExists, unit)
    if exists == true then
      local dead = call(UnitIsDeadOrGhost, unit)
      if dead ~= true then
        local up, _, readable = readUnitShout(unit)
        if not readable then return end
        if not up then
          missing = missing + 1
          names[#names + 1] = unitLabel(unit)
        end
      end
    end
  end
  shout.scanned = true
  shout.missing = missing
  shout.missingNames = names
end

local function applyRead(up, expires, readable)
  if not readable then return end
  -- 施法成功早于增益落地，这一小段时间里读不到不能当成已经消失
  if not up and castAt > 0 and (GetTime() - castAt) < CAST_GRACE then return end
  if up then
    shout.up = true
    shout.known = true
    if expires then shout.expires = expires end
  else
    shout.up = false
    shout.known = true
    shout.expires = nil
  end
end

local function refreshShout()
  local up, expires, readable = readUnitShout("player")
  applyRead(up, expires, readable)
  if shout.known and shout.up and shout.expires and shout.expires <= GetTime() then
    shout.up = false
    shout.expires = nil
  end
  scanGroup()
end

local function formatLeft(left)
  if left < 0 then left = 0 end
  if left >= 60 then
    return string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60))
  end
  return string.format("%d", math.ceil(left))
end

local function shoutIcon()
  if shout.icon then return shout.icon end
  local tex = call(C_Spell and C_Spell.GetSpellTexture, 6673)
  if plain(tex, "number") or plain(tex, "string") then return tex end
  return "Interface\\Icons\\Ability_Warrior_BattleShout"
end

local function setAlertSize(alert)
  if not frame or frame.alertSize == alert then return end
  frame.alertSize = alert
  if alert then
    frame:SetSize(100, 46)
    icon:SetSize(ICON_ALERT, ICON_ALERT)
    if glow then glow:SetSize(ICON_ALERT * 1.85, ICON_ALERT * 1.85) end
    timeText:ClearAllPoints()
    timeText:SetPoint("LEFT", icon, "RIGHT", 5, 7)
    subText:ClearAllPoints()
    subText:SetPoint("LEFT", icon, "RIGHT", 5, -9)
  else
    frame:SetSize(78, 30)
    icon:SetSize(ICON_NORMAL, ICON_NORMAL)
    if glow then glow:SetSize(ICON_NORMAL * 1.85, ICON_NORMAL * 1.85) end
    timeText:ClearAllPoints()
    timeText:SetPoint("LEFT", icon, "RIGHT", 4, 5)
    subText:ClearAllPoints()
    subText:SetPoint("LEFT", icon, "RIGHT", 4, -7)
  end
end

local function paint()
  if not frame then return end
  icon:SetTexture(shoutIcon())
  local left = shout.expires and (shout.expires - GetTime()) or nil
  local function shade(on)
    if icon.SetDesaturated then icon:SetDesaturated(on) end
  end
  local alert = false
  highlight = false
  if shout.known and shout.up and left and left > 0 then
    shade(false)
    timeText:SetText(formatLeft(left))
    if left <= WARN_LEFT then
      alert = true
      highlight = "warn"
      timeText:SetTextColor(1, 0.82, 0.2)
    else
      timeText:SetTextColor(0.95, 0.95, 0.9)
    end
  elseif shout.known and shout.up then
    shade(false)
    timeText:SetText("有")
    timeText:SetTextColor(0.95, 0.95, 0.9)
  elseif shout.known and not shout.up then
    alert = true
    highlight = "missing"
    shade(false)
    timeText:SetText("无")
    timeText:SetTextColor(1, 0.35, 0.25)
  else
    shade(true)
    timeText:SetText("--")
    timeText:SetTextColor(0.7, 0.7, 0.7)
  end
  setAlertSize(alert)
  if glow then
    if highlight == "warn" then
      glow:SetVertexColor(1, 0.82, 0.15)
      glow:Show()
      if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(1, 0.78, 0.18, 1) end
      if frame.SetBackdropColor then frame:SetBackdropColor(0.18, 0.1, 0.02, 0.9) end
    elseif highlight == "missing" then
      glow:SetVertexColor(1, 0.18, 0.12)
      glow:Show()
      if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(1, 0.22, 0.16, 1) end
      if frame.SetBackdropColor then frame:SetBackdropColor(0.2, 0.04, 0.03, 0.9) end
    else
      glow:Hide()
      if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(0.35, 0.28, 0.12, 0.9) end
      if frame.SetBackdropColor then frame:SetBackdropColor(0.05, 0.05, 0.06, 0.82) end
    end
  end
  if shout.scanned and shout.missing and shout.missing > 0 then
    subText:SetText("缺" .. tostring(shout.missing))
    subText:SetTextColor(1, 0.45, 0.25)
    subText:Show()
  else
    subText:Hide()
  end
end

local function savedPosition()
  local p = ensureDB().position
  if type(p) ~= "table" then return nil end
  if not VALID_POINTS[p.point] or not VALID_POINTS[p.relativePoint] then return nil end
  if not plain(p.x, "number") or not plain(p.y, "number") then return nil end
  return p
end

local function placeFrame()
  if not frame or frame.isMoving then return end
  frame:ClearAllPoints()
  local saved = savedPosition()
  if saved then
    frame:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
  elseif PlayerFrame then
    frame:SetPoint("TOPLEFT", PlayerFrame, "BOTTOMLEFT", 4, -2)
  else
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -92)
  end
  if PlayerFrame and PlayerFrame.GetFrameStrata then
    frame:SetFrameStrata(PlayerFrame:GetFrameStrata() or "MEDIUM")
  end
  if PlayerFrame and PlayerFrame.GetFrameLevel then
    frame:SetFrameLevel((PlayerFrame:GetFrameLevel() or 1) + 6)
  end
end

local function savePosition(self)
  local left, bottom = self:GetLeft(), self:GetBottom()
  if not plain(left, "number") or not plain(bottom, "number") then return end
  ensureDB().position = {
    point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = left, y = bottom,
  }
end

local function playerInCombat()
  if type(InCombatLockdown) == "function" then
    local yes = call(InCombatLockdown)
    if yes == true then return true end
    if yes == false then return false end
  end
  return call(UnitAffectingCombat, "player") == true
end

local function shouldShow()
  if not playerIsWarrior() or not WGA.BattleShoutOn() then return false end
  if not playerInCombat() then return false end
  if PlayerFrame and PlayerFrame.IsShown and not PlayerFrame:IsShown() then return false end
  return true
end

function WGA.RefreshBattleShout()
  if not playerIsWarrior() or not WGA.BattleShoutOn() then
    if frame then frame:Hide() end
    return
  end
  if not frame then return end
  -- 脱战也要记下增益，进战后读不到时才能显示剩余时间
  refreshShout()
  if not shouldShow() then
    frame:Hide()
    return
  end
  placeFrame()
  paint()
  frame:Show()
end

function WGA.SetBattleShout(on)
  ensureDB().enabled = on and true or false
  WGA.RefreshBattleShout()
  return WGADB.battle_shout.enabled
end

local function createFrame()
  if frame then return end
  frame = CreateFrame("Frame", "WGABattleShout", UIParent, "BackdropTemplate")
  frame:SetSize(78, 30)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  if frame.SetBackdrop then
    frame:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
    })
    frame:SetBackdropColor(0.05, 0.05, 0.06, 0.82)
    frame:SetBackdropBorderColor(0.35, 0.28, 0.12, 0.9)
  end
  icon = frame:CreateTexture(nil, "ARTWORK")
  icon:SetSize(ICON_NORMAL, ICON_NORMAL)
  icon:SetPoint("LEFT", 3, 0)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  glow = frame:CreateTexture(nil, "OVERLAY")
  glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  glow:SetBlendMode("ADD")
  glow:SetPoint("CENTER", icon, "CENTER")
  glow:SetSize(ICON_NORMAL * 1.85, ICON_NORMAL * 1.85)
  glow:Hide()
  timeText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  timeText:SetPoint("LEFT", icon, "RIGHT", 4, 5)
  timeText:SetJustifyH("LEFT")
  subText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  subText:SetPoint("LEFT", icon, "RIGHT", 4, -7)
  subText:SetJustifyH("LEFT")
  subText:Hide()
  frame:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("战斗怒吼", 1, 0.82, 0)
    if shout.known and shout.up and shout.expires then
      local left = shout.expires - GetTime()
      if left < 0 then left = 0 end
      GameTooltip:AddLine("剩余 " .. formatLeft(left), 0.9, 0.9, 0.85)
    elseif shout.known and not shout.up then
      GameTooltip:AddLine("当前没有战斗怒吼", 1, 0.35, 0.3)
    else
      GameTooltip:AddLine("暂时读不到战斗怒吼", 0.75, 0.78, 0.82)
    end
    if shout.scanned and shout.missingNames and #shout.missingNames > 0 then
      GameTooltip:AddLine("缺少战斗怒吼：", 1, 0.55, 0.3)
      for i = 1, #shout.missingNames do
        GameTooltip:AddLine(shout.missingNames[i], 0.9, 0.9, 0.85)
      end
    elseif shout.scanned and shout.missing == 0 and (call(IsInGroup) == true) then
      GameTooltip:AddLine("队伍里都有战斗怒吼", 0.4, 0.85, 0.45)
    end
    GameTooltip:AddLine("按住拖动可以移动位置", 0.6, 0.66, 0.72)
    GameTooltip:Show()
  end)
  frame:SetScript("OnDragStart", function(self)
    self.isMoving = true
    if GameTooltip then GameTooltip:Hide() end
    self:StartMoving()
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self.isMoving = false
    savePosition(self)
    placeFrame()
  end)
  frame:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  frame:Hide()
  placeFrame()
end

local function onShoutCast(spellId)
  if not plain(spellId, "number") then return end
  local matched = SHOUT_IDS[spellId] and true or false
  if not matched then
    local name = call(C_Spell and C_Spell.GetSpellName, spellId) or call(GetSpellInfo, spellId)
    matched = plain(name, "string") and SHOUT_NAMES[name] and true or false
  end
  if not matched then return end
  local duration = shout.duration
  if not plain(duration, "number") or duration <= 0 then duration = BASE_DURATION end
  shout.up = true
  shout.known = true
  shout.expires = GetTime() + duration
  castAt = GetTime()
  paint()
end

local function onUpdate(_, dt)
  if frame and frame:IsShown() and highlight and glow then
    local wave = 0.5 + 0.5 * math.sin(GetTime() * 6)
    glow:SetAlpha(0.4 + 0.6 * wave)
  end
  elapsed = elapsed + (dt or 0)
  if elapsed < 0.2 then return end
  elapsed = 0
  if not frame or not frame:IsShown() then return end
  if shout.known and shout.up and shout.expires and shout.expires <= GetTime() then
    local up, expires, readable = readUnitShout("player")
    if readable then
      applyRead(up, expires, readable)
    else
      shout.up = false
      shout.expires = nil
    end
  end
  paint()
end

function WGA.InitBattleShout()
  ensureDB()
  if playerIsWarrior() then createFrame() end
  if hooksReady then
    WGA.RefreshBattleShout()
    return
  end
  hooksReady = true
  events = CreateFrame("Frame")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("PLAYER_REGEN_ENABLED")
  events:RegisterEvent("PLAYER_REGEN_DISABLED")
  events:RegisterEvent("UNIT_AURA")
  events:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
  events:RegisterEvent("GROUP_ROSTER_UPDATE")
  events:RegisterEvent("SPELLS_CHANGED")
  events:RegisterEvent("PLAYER_DEAD")
  events:RegisterEvent("PLAYER_UNGHOST")
  events:SetScript("OnEvent", function(_, event, unit, _, spellId)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
      if secret(unit) or unit ~= "player" then return end
      if playerIsWarrior() and WGA.BattleShoutOn() then
        onShoutCast(spellId)
        WGA.RefreshBattleShout()
      end
      return
    end
    if event == "UNIT_AURA" then
      if secret(unit) or type(unit) ~= "string" then return end
      if unit ~= "player" and unit ~= "party1" and unit ~= "party2" and unit ~= "party3" and unit ~= "party4" then
        if type(unit) ~= "string" or not unit:find("^raid%d+$") then return end
      end
    end
    if not playerIsWarrior() then
      if frame then frame:Hide() end
      return
    end
    if not frame then createFrame() end
    WGA.RefreshBattleShout()
  end)
  events:SetScript("OnUpdate", onUpdate)
  WGA.RefreshBattleShout()
end
