--[[ 爆本记录：记下自己最近 24 小时进入的普通副本和团本，以及系统的爆本提示。
     同一副本进度的跑尸、重新进入不重复记。头像下图标可拖动，点击查看记录。 ]]

WGA = WGA or {}

local KEEP_SEC = 24 * 3600
local LOCK_MARK_SEC = 3600
local LOCK_GAP_SEC = 8
local ICON_SIZE = 28
local VALID_POINTS = {
  CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
  TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local icon
local panel
local events
local ready = false
local pruneAt = 0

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
  local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
  if ok then return a, b, c, d, e, f, g, h end
end

local function now()
  if WGA.NowEpoch then return WGA.NowEpoch() end
  return 0
end

local function charKey()
  if WGA.CharStorageKey then
    local key = WGA.CharStorageKey()
    if type(key) == "string" and key ~= "" then return key end
  end
  local guid = call(UnitGUID, "player")
  if plain(guid, "string") and guid ~= "" then return guid end
  return nil
end

local function ensureDB()
  WGADB = WGADB or {}
  if type(WGADB.instance_lock) ~= "table" then WGADB.instance_lock = {} end
  local db = WGADB.instance_lock
  if type(db.chars) ~= "table" then db.chars = {} end
  return db
end

local function charStore()
  local key = charKey()
  if not key then return nil end
  local db = ensureDB()
  local row = db.chars[key]
  if type(row) ~= "table" then
    row = { entries = {}, locks = {} }
    db.chars[key] = row
  end
  if type(row.entries) ~= "table" then row.entries = {} end
  if type(row.locks) ~= "table" then row.locks = {} end
  return row
end

local function pruneList(list, cutoff)
  local kept = {}
  for i = 1, #list do
    local row = list[i]
    if type(row) == "table" and (tonumber(row.t) or 0) >= cutoff then
      kept[#kept + 1] = row
    end
  end
  return kept
end

local function prune(row)
  if not row then return end
  local cutoff = now() - KEEP_SEC
  row.entries = pruneList(row.entries, cutoff)
  row.locks = pruneList(row.locks, cutoff)
end

local function instanceInfo()
  local name, kind, _, _, _, _, _, instanceID = call(GetInstanceInfo)
  if not plain(kind, "string") then return nil end
  if kind ~= "party" and kind ~= "raid" then return nil end
  if not plain(name, "string") or name == "" then name = "副本" end
  if not plain(instanceID, "number") then instanceID = nil end
  return name, kind, instanceID
end

local function zoneName()
  local name = call(GetRealZoneText) or call(GetZoneText)
  if plain(name, "string") and name ~= "" then return name end
  return "副本"
end

local function lastEntry(row)
  local list = row and row.entries
  if type(list) ~= "table" or #list == 0 then return nil end
  return list[#list]
end

local function recordEntry()
  local row = charStore()
  if not row then return end
  prune(row)
  local name, kind, instanceID = instanceInfo()
  if not name then return end
  local prev = lastEntry(row)
  if prev and instanceID and prev.instanceID == instanceID then
    return
  end
  -- 读不到进度编号时，同一次进本的连续事件只记一条
  if not instanceID and prev and prev.name == name and (now() - (tonumber(prev.t) or 0)) < 3 then
    return
  end
  row.entries[#row.entries + 1] = {
    t = now(),
    name = name,
    kind = kind,
    instanceID = instanceID,
    fresh = true,
  }
end

local function lockText(msg)
  if not plain(msg, "string") or msg == "" then return false end
  if msg:find("短时间内进入", 1, true) then return true end
  if msg:find("次数过多", 1, true) then return true end
  local lower = msg:lower()
  if lower:find("too many instances", 1, true) then return true end
  return false
end

local function recordLock(msg)
  if not lockText(msg) then return end
  local row = charStore()
  if not row then return end
  prune(row)
  local t = now()
  local prev = row.locks[#row.locks]
  if prev and (t - (tonumber(prev.t) or 0)) < LOCK_GAP_SEC then return end
  local name = instanceInfo() or zoneName()
  row.locks[#row.locks + 1] = {
    t = t,
    name = name,
    text = msg,
  }
end

local function hasRecent(row)
  if not row then return false end
  return #row.entries > 0 or #row.locks > 0
end

local function recentLock(row)
  if not row or #row.locks == 0 then return false end
  local last = row.locks[#row.locks]
  return (now() - (tonumber(last.t) or 0)) <= LOCK_MARK_SEC
end

local function savedPoint(key)
  local p = ensureDB()[key]
  if type(p) ~= "table" then return nil end
  if not VALID_POINTS[p.point] or not VALID_POINTS[p.relativePoint] then return nil end
  if not plain(p.x, "number") or not plain(p.y, "number") then return nil end
  return p
end

local function savePoint(frame, key)
  local left, bottom = frame:GetLeft(), frame:GetBottom()
  if not plain(left, "number") or not plain(bottom, "number") then return end
  ensureDB()[key] = {
    point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = left, y = bottom,
  }
end

local function placeIcon()
  if not icon or icon.isMoving then return end
  icon:ClearAllPoints()
  local saved = savedPoint("position")
  if saved then
    icon:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
  elseif PlayerFrame then
    -- 战士战斗怒吼默认在头像正下方，爆本图标放在它右侧
    icon:SetPoint("TOPLEFT", PlayerFrame, "BOTTOMLEFT", 90, -2)
  else
    icon:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 110, -92)
  end
end

local function placePanel()
  if not panel or panel.isMoving then return end
  panel:ClearAllPoints()
  local saved = savedPoint("panel")
  if saved then
    panel:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
  elseif icon then
    panel:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -6)
  else
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

local function kindLabel(kind)
  if kind == "raid" then return "团本" end
  return "副本"
end

local function formatWhen(t)
  if WGA.FormatTime then return WGA.FormatTime("%m-%d %H:%M", t) end
  return tostring(t or "")
end

local function paintPanel()
  if not panel or not panel:IsShown() then return end
  local row = charStore()
  prune(row)
  local lines = {}
  if row then
    for i = 1, #row.entries do
      local e = row.entries[i]
      lines[#lines + 1] = {
        t = tonumber(e.t) or 0,
        text = string.format("%s  %s  %s", formatWhen(e.t), kindLabel(e.kind), tostring(e.name or "副本")),
        lock = false,
      }
    end
    for i = 1, #row.locks do
      local e = row.locks[i]
      lines[#lines + 1] = {
        t = tonumber(e.t) or 0,
        text = string.format("%s  爆本  %s", formatWhen(e.t), tostring(e.name or "副本")),
        lock = true,
      }
    end
  end
  table.sort(lines, function(a, b) return a.t > b.t end)
  local child = panel.list and panel.list.child
  if not child then return end
  panel.rows = panel.rows or {}
  local y = -4
  if #lines == 0 then
    local fs = panel.rows[1]
    if not fs then
      fs = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      panel.rows[1] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", 6, y)
    fs:SetPoint("TOPRIGHT", -6, y)
    fs:SetJustifyH("LEFT")
    fs:SetText("最近 24 小时没有进本记录")
    fs:SetTextColor(0.7, 0.74, 0.78)
    fs:Show()
    y = y - 22
    for i = 2, #panel.rows do panel.rows[i]:Hide() end
  else
    for i = 1, #lines do
      local fs = panel.rows[i]
      if not fs then
        fs = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        panel.rows[i] = fs
      end
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", 6, y)
      fs:SetPoint("TOPRIGHT", -6, y)
      fs:SetJustifyH("LEFT")
      fs:SetText(lines[i].text)
      if lines[i].lock then
        fs:SetTextColor(1, 0.45, 0.35)
      else
        fs:SetTextColor(0.92, 0.94, 0.96)
      end
      fs:Show()
      y = y - 18
    end
    for i = #lines + 1, #panel.rows do panel.rows[i]:Hide() end
  end
  if panel.list.SetContentHeight then
    panel.list:SetContentHeight(math.max(40, -y + 8))
  end
end

local function refreshIcon()
  if not icon then return end
  local row = charStore()
  prune(row)
  if not hasRecent(row) then
    icon:Hide()
    if panel then panel:Hide() end
    return
  end
  placeIcon()
  icon:Show()
  if recentLock(row) then
    icon.border:SetVertexColor(1, 0.28, 0.22)
  else
    icon.border:SetVertexColor(0.85, 0.7, 0.25)
  end
  paintPanel()
end

local function togglePanel()
  if not panel then return end
  if panel:IsShown() then
    panel:Hide()
    return
  end
  placePanel()
  panel:Show()
  paintPanel()
end

local function createIcon()
  if icon then return end
  icon = CreateFrame("Button", "WGAInstanceLockIcon", UIParent)
  icon:SetSize(ICON_SIZE, ICON_SIZE)
  icon:SetClampedToScreen(true)
  icon:SetMovable(true)
  icon:RegisterForDrag("LeftButton")
  icon:RegisterForClicks("LeftButtonUp")
  local tex = icon:CreateTexture(nil, "ARTWORK")
  tex:SetPoint("TOPLEFT", 2, -2)
  tex:SetPoint("BOTTOMRIGHT", -2, 2)
  tex:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon.tex = tex
  local border = icon:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Buttons\\UI-Debuff-Overlays")
  border:SetTexCoord(0.296875, 0.5703125, 0, 0.515625)
  border:SetAllPoints()
  border:SetVertexColor(0.85, 0.7, 0.25)
  icon.border = border
  icon:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("爆本记录", 1, 0.82, 0.35)
    GameTooltip:AddLine("点击查看最近 24 小时的进本和爆本记录", 0.9, 0.9, 0.85, true)
    GameTooltip:AddLine("按住拖动可以移动位置", 0.6, 0.66, 0.72)
    GameTooltip:Show()
  end)
  icon:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  icon:SetScript("OnDragStart", function(self)
    self.isMoving = true
    self.dragged = true
    if GameTooltip then GameTooltip:Hide() end
    self:StartMoving()
  end)
  icon:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self.isMoving = false
    savePoint(self, "position")
    placeIcon()
    if C_Timer and C_Timer.After then
      C_Timer.After(0, function() self.dragged = false end)
    else
      self.dragged = false
    end
  end)
  icon:SetScript("OnClick", function(self)
    if self.dragged then return end
    togglePanel()
  end)
  icon:Hide()
  placeIcon()
end

local function createPanel()
  if panel then return end
  local Widgets = WGA.Widgets
  if Widgets and Widgets.Panel then
    panel = Widgets:Panel(UIParent, "WGAInstanceLockPanel")
  else
    panel = CreateFrame("Frame", "WGAInstanceLockPanel", UIParent, "BackdropTemplate")
  end
  panel:SetSize(280, 240)
  panel:SetClampedToScreen(true)
  panel:SetMovable(true)
  panel:EnableMouse(true)
  panel:SetFrameStrata("DIALOG")
  local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, -8)
  title:SetText("爆本记录")
  local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 10, -28)
  hint:SetText("最近 24 小时，普通副本和团本")
  local close = CreateFrame("Button", nil, panel)
  close:SetSize(18, 18)
  close:SetPoint("TOPRIGHT", -6, -6)
  close:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
  close:SetScript("OnClick", function() panel:Hide() end)
  local drag = CreateFrame("Frame", nil, panel)
  drag:SetPoint("TOPLEFT", 0, 0)
  drag:SetPoint("TOPRIGHT", -28, 0)
  drag:SetHeight(44)
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function()
    panel.isMoving = true
    panel:StartMoving()
  end)
  drag:SetScript("OnDragStop", function()
    panel:StopMovingOrSizing()
    panel.isMoving = false
    savePoint(panel, "panel")
    placePanel()
  end)
  if Widgets and Widgets.ScrollArea then
    panel.list = Widgets:ScrollArea(panel, 260, 180)
  else
    panel.list = CreateFrame("Frame", nil, panel)
    panel.list.child = panel.list
  end
  panel.list:SetPoint("TOPLEFT", 8, -48)
  panel.list:SetPoint("BOTTOMRIGHT", -8, 8)
  panel:Hide()
  placePanel()
end

function WGA.InitInstanceLock()
  ensureDB()
  createIcon()
  createPanel()
  if ready then
    recordEntry()
    refreshIcon()
    return
  end
  ready = true
  events = CreateFrame("Frame")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  events:RegisterEvent("CHAT_MSG_SYSTEM")
  pcall(events.RegisterEvent, events, "UI_ERROR_MESSAGE")
  events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "CHAT_MSG_SYSTEM" then
      recordLock(arg1)
      refreshIcon()
      return
    end
    if event == "UI_ERROR_MESSAGE" then
      local msg = arg2
      if not plain(msg, "string") then msg = arg1 end
      recordLock(msg)
      refreshIcon()
      return
    end
    recordEntry()
    refreshIcon()
  end)
  events:SetScript("OnUpdate", function(_, dt)
    pruneAt = pruneAt + (dt or 0)
    if pruneAt < 15 then return end
    pruneAt = 0
    refreshIcon()
  end)
  recordEntry()
  refreshIcon()
end
