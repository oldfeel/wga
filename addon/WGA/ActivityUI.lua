--[[ 本会活动 UI：自研 Theme/Widgets（观感参考 DF LibHUI）]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets
local C = {}

local frame
local listHost
local filterMode = "all"
local searchQuery = ""
local searchBox
local selectedId
local createOpen = false
local createPanel
local charsPanel
local guildPanel
local chatPanel
local detailPanel
local activityDetailOpen = false
local editReturnRow -- 从详情进编辑时，返回/保存后回到该活动详情
local leaveActivityForm
local openActivityDetail
local syncMainTabs
local filterButtons = {}
local rowButtons = {}
local selectedRow
local toolbarFrames = {}
local mainTabButtons = {}
local mainTabBar
local activeTab = "lfg"
local charsWindowOpening = false
-- 窗口化：小窗口只展示寻求组队
local compactWindow = false
local windowToggleBtn
local applyCompactLayout
local updateCompactResizeHint
C.COMPACT_W = 620
C.COMPACT_H = 540

local function loadCompactWindow()
  local v = type(WGADB) == "table" and type(WGADB.ui) == "table" and WGADB.ui.compact_window
  -- 默认小窗：没有存档（首次使用）也按小窗打开；只有明确存成大窗(false)时才用大窗
  return v ~= false
end

local function rememberCompactWindow(on)
  if type(WGADB) ~= "table" then return end
  WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
  WGADB.ui.compact_window = on and true or false
end

-- 大窗 / 小窗尺寸分别存档：拖拽缩放结束后写入，重开时按当前模式还原
local applyingWindowSize = false
local rememberWindowSize
local applyWindowSize

local function minWindowSize(compact)
  local s = Theme.sizes
  if compact then
    return s.minCompactWidth or 560, s.minCompactHeight or 420
  end
  return s.minFrameWidth or 900, s.minFrameHeight or 600
end

local function savedWindowSize(compact)
  if type(WGADB) ~= "table" or type(WGADB.ui) ~= "table" then return nil end
  local key = compact and "compact_window_size" or "window_size"
  local v = WGADB.ui[key]
  if type(v) ~= "table" then return nil end
  local w, h = tonumber(v.w), tonumber(v.h)
  if not w or not h or w ~= w or h ~= h or w < 1 or h < 1 then return nil end
  return w, h
end

local function clampWindowSize(w, h, compact)
  local minW, minH = minWindowSize(compact)
  local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 0
  local uiH = (UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 0
  if uiW < 1 then uiW = 1920 end
  if uiH < 1 then uiH = 1080 end
  local maxW = math.max(minW, uiW)
  local maxH = math.max(minH, uiH)
  w = tonumber(w) or (compact and C.COMPACT_W or Theme.sizes.frameWidth)
  h = tonumber(h) or (compact and C.COMPACT_H or Theme.sizes.frameHeight)
  w = math.max(minW, math.min(w, maxW))
  h = math.max(minH, math.min(h, maxH))
  return math.floor(w + 0.5), math.floor(h + 0.5), minW, minH, maxW, maxH
end

applyWindowSize = function(f, compact)
  if not f then return end
  local savedW, savedH = savedWindowSize(compact)
  local w, h, minW, minH, maxW, maxH = clampWindowSize(savedW, savedH, compact)
  if f.SetSizeBounds then
    f:SetSizeBounds(minW, minH, maxW, maxH)
  end
  applyingWindowSize = true
  f:SetSize(w, h)
  applyingWindowSize = false
end

rememberWindowSize = function(f)
  f = f or frame
  if not f or type(WGADB) ~= "table" then return end
  local w, h = f:GetWidth(), f:GetHeight()
  if not w or not h or w < 1 or h < 1 then return end
  WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
  local key = compactWindow and "compact_window_size" or "window_size"
  WGADB.ui[key] = { w = math.floor(w + 0.5), h = math.floor(h + 0.5) }
end

local function loadLastMainTab()
  local t = type(WGADB) == "table" and type(WGADB.ui) == "table" and WGADB.ui.last_main_tab
  -- 旧记忆里的「公会活动」改到公会页的公会活动
  if t == "activity" then
    if type(WGADB) == "table" then
      WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
      WGADB.ui.guild_inner_tab = "activity"
    end
    return "guild"
  end
  if t == "lfg" or t == "charity" or t == "orders" or t == "chat" or t == "chars" or t == "guild" or t == "settings" then
    return t
  end
  return "lfg"
end

local function rememberMainTab(tabId)
  if type(WGADB) ~= "table" then return end
  WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
  WGADB.ui.last_main_tab = tabId
end
local createFrame
local listActionBar
local layoutCreatePanel
local raiseActivityFrames
local filterPanel
local filterPanelOpen = false
C.FILTER_PANEL_W = 268
C.MAX_LIST_MEMBER_ICONS = 8
local guildMenu
local guildPickerBtn
local syncGuildPicker
local categoryMenu
local categoryPickerBtn
local syncCategoryPicker
local layoutActivityToolbar
local activityEmbedded = false
local activityViewOpen = false
local categoryFilter = "all" -- all | dungeon | raid | quest | battleground | custom
local partyBar
local partyBarLines = {}
C.PARTY_BAR_H = 34
local refreshPartyBar
local applyClassIcon
local applyRoleIcon
local groupEventFrame
local shareMenu
local hideShareMenu
local listEmptyText
local createGuildMenu
local createCharMenu
local hideCreateHostMenus
-- 与活动详情「返回活动」顶栏对齐：上内边距 8 + 控件 26 → 行高 40
C.ACTIVITY_TOOL_PAD = 8
C.ACTIVITY_TOOL_BTN_H = 26
C.ACTIVITY_TOOL_ROW_H = 40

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

local function truncateGuildLabel(name, maxLen)
  name = tostring(name or "")
  maxLen = maxLen or 10
  if #name <= maxLen then return name end
  -- 按 UTF-8 粗截断：优先字数而非字节
  local chars, i = {}, 1
  while i <= #name and #chars < maxLen do
    local c = string.byte(name, i)
    local n = 1
    if c >= 0xF0 then n = 4
    elseif c >= 0xE0 then n = 3
    elseif c >= 0xC0 then n = 2
    end
    chars[#chars + 1] = name:sub(i, i + n - 1)
    i = i + n
  end
  if i <= #name then
    return table.concat(chars) .. "…"
  end
  return table.concat(chars)
end

local function hideGuildMenu()
  if guildMenu then guildMenu:Hide() end
end

local function hideCategoryMenu()
  if categoryMenu then categoryMenu:Hide() end
end

local function hideCreateHostMenus()
  if createGuildMenu then createGuildMenu:Hide() end
  if createCharMenu then createCharMenu:Hide() end
end

local function hideActivityMenus()
  hideGuildMenu()
  hideCategoryMenu()
  hideCreateHostMenus()
  if hideShareMenu then hideShareMenu() end
end

local function guildNameKeyLocal(name)
  if type(name) ~= "string" then return "" end
  return string.lower(name:match("^%s*(.-)%s*$") or "")
end

local function scopeForGuildName(name)
  name = type(name) == "string" and (name:match("^%s*(.-)%s*$") or "") or ""
  if name == "" then return nil end
  local list = WGA.ListKnownGuilds and WGA.ListKnownGuilds() or {}
  local want = string.lower(name)
  for _, g in ipairs(list) do
    if type(g) == "table" and type(g.name) == "string" and string.lower(g.name) == want then
      if type(g.scope) == "string" and g.scope ~= "" then
        return g.scope, g.name
      end
    end
  end
  local realm = nil
  if WGA.ResolvePlayerRealm then realm = WGA.ResolvePlayerRealm() end
  if not realm or realm == "" then
    realm = (GetNormalizedRealmName and GetNormalizedRealmName())
      or (GetRealmName and GetRealmName())
      or "Forever"
  end
  return "g:" .. name .. "-" .. realm, name
end

local function listLocalCharsForGuild(guildName)
  local key = guildNameKeyLocal(guildName)
  local out = {}
  if key == "" or type(WGADB) ~= "table" or type(WGADB.chars) ~= "table" then
    return out
  end
  local seen = {}
  for _, snap in pairs(WGADB.chars) do
    if type(snap) == "table" then
      local g = snap.guild
      local c = snap.character
      if type(g) == "table" and guildNameKeyLocal(g.name) == key and type(c) == "table" then
        local nm = tostring(c.name or ""):match("^%s*(.-)%s*$") or ""
        if nm ~= "" then
          local realm = c.realm or g.realm_name or ""
          local sk = string.lower(nm .. "\0" .. tostring(realm))
          if not seen[sk] then
            seen[sk] = true
            out[#out + 1] = {
              name = nm,
              realm = realm,
              class = c.class or "",
              level = c.level,
            }
          end
        end
      end
    end
  end
  table.sort(out, function(a, b)
    return tostring(a.name) < tostring(b.name)
  end)
  return out
end

local function currentPlayerHost()
  local name = UnitName and UnitName("player") or nil
  local realm = nil
  if WGA.ResolvePlayerRealm then realm = WGA.ResolvePlayerRealm() end
  if not realm or realm == "" then
    realm = (GetNormalizedRealmName and GetNormalizedRealmName())
      or (GetRealmName and GetRealmName())
      or "Forever"
  end
  return name, realm
end

local function ensureGuildMenu(parent)
  if guildMenu then return guildMenu end
  local menu = Widgets:Panel(parent or UIParent, "WGAGuildMenu")
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetFrameLevel(600)
  menu:SetSize(300, 40)
  menu:EnableMouse(true)
  menu:Hide()
  menu.buttons = {}
  guildMenu = menu
  return menu
end

local function ensureCategoryMenu(parent)
  if categoryMenu then return categoryMenu end
  local menu = Widgets:Panel(parent or UIParent, "WGACategoryMenu")
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetFrameLevel(600)
  menu:SetSize(140, 40)
  menu:EnableMouse(true)
  menu:Hide()
  menu.buttons = {}
  categoryMenu = menu
  return menu
end

local function openGuildMenu()
  if not guildPickerBtn then return end
  hideCategoryMenu()
  local menu = ensureGuildMenu(UIParent)
  local list = WGA.ListKnownGuilds and WGA.ListKnownGuilds() or {}
  if #list == 0 then
    print("|cffff6666WGA|r 尚无已知公会。请先用各角色做快照，或等桌面同步活动缓存。")
    return
  end
  local viewName = WGA.GetActivityViewGuild and WGA.GetActivityViewGuild() or nil
  local y = -8
  local rowH = 28
  local menuInnerW = 260
  for i, g in ipairs(list) do
    local btn = menu.buttons[i]
    if not btn then
      btn = Widgets:Button(menu, "", 260, 26)
      menu.buttons[i] = btn
    end
    local label = g.name
    if g.is_current then
      label = label .. "（本角色）"
    end
    setButtonLabel(btn, label)
    local rowW = 260
    if btn.label and btn.label.GetStringWidth then
      rowW = math.max(180, math.min(320, (btn.label:GetStringWidth() or 120) + 28))
    end
    if rowW > menuInnerW then menuInnerW = rowW end
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", 10, y)
    btn:SetWidth(rowW)
    btn:SetSelected(viewName and string.lower(viewName) == string.lower(g.name))
    btn._guildName = g.name
    btn:SetScript("OnClick", function(self)
      if WGA.SetActivityViewGuild then
        WGA.SetActivityViewGuild(self._guildName)
      end
      hideGuildMenu()
      if syncGuildPicker then syncGuildPicker() end
      if layoutActivityToolbar then layoutActivityToolbar() end
      if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
      print("|cff33ff99WGA|r 正在查看公会：" .. tostring(self._guildName))
    end)
    btn:Show()
    y = y - (rowH + 4)
  end
  for i = #list + 1, #menu.buttons do
    menu.buttons[i]:Hide()
  end
  for i = 1, #list do
    if menu.buttons[i] then menu.buttons[i]:SetWidth(menuInnerW) end
  end
  menu:SetWidth(menuInnerW + 20)
  menu:SetHeight(math.max(40, 16 + #list * (rowH + 4)))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", guildPickerBtn, "BOTTOMLEFT", 0, -4)
  menu:Show()
end

C.CATEGORY_FILTER_OPTS = {
  { id = "all", label = "全部类型" },
  { id = "dungeon", label = "地下城" },
  { id = "raid", label = "团队副本" },
  { id = "quest", label = "任务" },
  { id = "battleground", label = "战场" },
  { id = "custom", label = "自定义" },
}

local function categoryFilterLabel(id)
  for _, opt in ipairs(C.CATEGORY_FILTER_OPTS) do
    if opt.id == id then return opt.label end
  end
  return "全部类型"
end

local function openCategoryMenu()
  if not categoryPickerBtn then return end
  hideGuildMenu()
  local menu = ensureCategoryMenu(UIParent)
  local y = -8
  local rowH = 28
  for i, opt in ipairs(C.CATEGORY_FILTER_OPTS) do
    local btn = menu.buttons[i]
    if not btn then
      btn = Widgets:Button(menu, opt.label, 120, 26)
      menu.buttons[i] = btn
    end
    setButtonLabel(btn, opt.label)
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", 10, y)
    btn:SetWidth(120)
    btn:SetSelected(categoryFilter == opt.id)
    btn._catId = opt.id
    btn:SetScript("OnClick", function(self)
      categoryFilter = self._catId or "all"
      hideCategoryMenu()
      if syncCategoryPicker then syncCategoryPicker() end
      if layoutActivityToolbar then layoutActivityToolbar() end
      if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
    end)
    btn:Show()
    y = y - (rowH + 4)
  end
  for i = #C.CATEGORY_FILTER_OPTS + 1, #menu.buttons do
    menu.buttons[i]:Hide()
  end
  menu:SetWidth(140)
  menu:SetHeight(math.max(40, 16 + #C.CATEGORY_FILTER_OPTS * (rowH + 4)))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", categoryPickerBtn, "BOTTOMLEFT", 0, -4)
  menu:Show()
end

local function layoutHeaderTabs(host)
  host = host or frame
  if not host or not host.title or not mainTabBar then return end
  if compactWindow then
    mainTabBar:Hide()
    return
  end
  mainTabBar:ClearAllPoints()
  mainTabBar:SetPoint("LEFT", host.title, "RIGHT", 16, 0)
  if host.header then
    mainTabBar:SetFrameLevel((host.header:GetFrameLevel() or 1) + 6)
  end
  if mainTabBar.Layout then mainTabBar:Layout() end
  mainTabBar:Show()
end

local lastChatBadgeKey

function WGA.RefreshChatTabBadge()
  local n = (WGA.ChatTotalUnread and WGA.ChatTotalUnread()) or 0
  local label
  if n > 0 then
    label = "聊天·" .. tostring(math.min(n, 99))
  else
    label = "聊天"
  end
  if label == lastChatBadgeKey then
    if syncMainTabs then syncMainTabs() end
    return
  end
  lastChatBadgeKey = label
  if mainTabBar and mainTabBar.SetTabLabel then
    mainTabBar:SetTabLabel("chat", label)
  elseif mainTabButtons.chat then
    setButtonLabel(mainTabButtons.chat, label)
  end
  layoutHeaderTabs(frame)
  if syncMainTabs then syncMainTabs() end
end

--- 通用页签文案（角标）：其它面板（订单等）改标签用，不新增本文件顶层 local
function WGA.SetMainTabLabel(id, label)
  if type(id) ~= "string" or label == nil then return end
  if mainTabBar and mainTabBar.SetTabLabel then
    mainTabBar:SetTabLabel(id, label)
  elseif mainTabButtons[id] then
    setButtonLabel(mainTabButtons[id], label)
  end
  layoutHeaderTabs(frame)
  if syncMainTabs then syncMainTabs() end
end

local function sizePickerBtn(btn, label, minW, maxW)
  if not btn then return end
  setButtonLabel(btn, label)
  if Widgets and Widgets.AttachCaret then
    Widgets:AttachCaret(btn, 12)
  end
  local pad = 8 + 4 + 12 + 6
  local w = minW or 88
  if btn.label and btn.label.GetStringWidth then
    local need = (btn.label:GetStringWidth() or 72) + pad
    w = math.max(minW or 88, math.min(maxW or 200, need))
  end
  btn:SetWidth(w)
end

syncGuildPicker = function()
  if not guildPickerBtn then return end
  local viewName = WGA.GetActivityViewGuild and WGA.GetActivityViewGuild() or nil
  local label
  if viewName and viewName ~= "" then
    label = viewName
    local maxW = 160
    sizePickerBtn(guildPickerBtn, label, 88, maxW)
    if guildPickerBtn.label and guildPickerBtn.label.GetStringWidth then
      local pad = 8 + 4 + 12 + 6
      if (guildPickerBtn.label:GetStringWidth() or 0) + pad > maxW then
        label = truncateGuildLabel(viewName, 10)
        sizePickerBtn(guildPickerBtn, label, 88, maxW)
      end
    end
  else
    sizePickerBtn(guildPickerBtn, "选择公会", 88, 140)
  end
end

syncCategoryPicker = function()
  if not categoryPickerBtn then return end
  sizePickerBtn(categoryPickerBtn, categoryFilterLabel(categoryFilter), 88, 120)
end

local function activityLeft()
  if activityEmbedded then
    return Theme.sizes.inset + 8 + 220 + 10
  end
  return Theme.sizes.inset
end

local function activityToolTop()
  if activityEmbedded then
    return Theme.sizes.headerHeight + 8 + 44
  end
  return Theme.sizes.headerHeight + C.ACTIVITY_TOOL_PAD
end

local function activityContentTop()
  return activityToolTop() + C.ACTIVITY_TOOL_ROW_H
end

layoutActivityToolbar = function()
  if not frame then return end
  local filterY = -activityToolTop()
  local prev = nil
  if guildPickerBtn then
    if activityEmbedded then
      guildPickerBtn:Hide()
    else
      guildPickerBtn:Show()
      guildPickerBtn:SetHeight(C.ACTIVITY_TOOL_BTN_H)
      guildPickerBtn:ClearAllPoints()
      guildPickerBtn:SetPoint("TOPLEFT", activityLeft(), filterY)
      prev = guildPickerBtn
    end
  end
  if categoryPickerBtn then
    categoryPickerBtn:SetHeight(C.ACTIVITY_TOOL_BTN_H)
    categoryPickerBtn:ClearAllPoints()
    if prev then
      categoryPickerBtn:SetPoint("LEFT", prev, "RIGHT", 6, 0)
    else
      categoryPickerBtn:SetPoint("TOPLEFT", activityLeft(), filterY)
    end
    prev = categoryPickerBtn
  end
  if searchBox then
    local box = searchBox._paper or searchBox
    box:SetHeight(C.ACTIVITY_TOOL_BTN_H)
    if searchBox.SetHeight and searchBox ~= box then
      searchBox:SetHeight(C.ACTIVITY_TOOL_BTN_H - 4)
    end
    box:ClearAllPoints()
    if prev then
      box:SetPoint("LEFT", prev, "RIGHT", 6, 0)
    else
      box:SetPoint("TOPLEFT", activityLeft(), filterY)
    end
    if frame.createActBtn then
      box:SetPoint("RIGHT", frame.createActBtn, "LEFT", -8, 0)
    elseif frame.refreshBtn then
      box:SetPoint("RIGHT", frame.refreshBtn, "LEFT", -8, 0)
    end
  end
  if frame.filterToggleBtn then
    frame.filterToggleBtn:SetHeight(C.ACTIVITY_TOOL_BTN_H)
    frame.filterToggleBtn:ClearAllPoints()
    frame.filterToggleBtn:SetPoint("TOPRIGHT", -Theme.sizes.inset, filterY)
  end
  if frame.refreshBtn then
    frame.refreshBtn:SetHeight(C.ACTIVITY_TOOL_BTN_H)
    frame.refreshBtn:ClearAllPoints()
    if frame.filterToggleBtn then
      frame.refreshBtn:SetPoint("RIGHT", frame.filterToggleBtn, "LEFT", -6, 0)
    else
      frame.refreshBtn:SetPoint("TOPRIGHT", -Theme.sizes.inset, filterY)
    end
  end
  if frame.createActBtn then
    frame.createActBtn:SetHeight(C.ACTIVITY_TOOL_BTN_H)
    frame.createActBtn:ClearAllPoints()
    if frame.refreshBtn then
      frame.createActBtn:SetPoint("RIGHT", frame.refreshBtn, "LEFT", -8, 0)
    elseif frame.filterToggleBtn then
      frame.createActBtn:SetPoint("RIGHT", frame.filterToggleBtn, "LEFT", -8, 0)
    else
      frame.createActBtn:SetPoint("TOPRIGHT", -Theme.sizes.inset, filterY)
    end
  end
end

-- 右侧筛选面板状态（集合石式）
local activityFilter = {
  sort = "members_desc",
  needTank = false,
  needHealer = false,
  needDps = false,
  hasTank = false,
  hasHealer = false,
  excludeClasses = {}, -- CLASS_FILE -> true
}

C.FOREVER_FILTER_CLASSES = {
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

C.CLASS_FILE_CN = {
  ["战士"] = "WARRIOR",
  ["圣骑士"] = "PALADIN",
  ["猎人"] = "HUNTER",
  ["潜行者"] = "ROGUE",
  ["盗贼"] = "ROGUE",
  ["牧师"] = "PRIEST",
  ["死亡骑士"] = "DEATHKNIGHT",
  ["萨满祭司"] = "SHAMAN",
  ["萨满"] = "SHAMAN",
  ["法师"] = "MAGE",
  ["术士"] = "WARLOCK",
  ["武僧"] = "MONK",
  ["德鲁伊"] = "DRUID",
  ["恶魔猎手"] = "DEMONHUNTER",
  ["唤魔师"] = "EVOKER",
}

-- Forever 可能没有 CLASS_ICON_TCOORDS；自备标准 4x4 图集坐标
C.CLASS_ICON_COORDS = {
  WARRIOR     = { 0, 0.25, 0, 0.25 },
  MAGE        = { 0.25, 0.49609375, 0, 0.25 },
  ROGUE       = { 0.49609375, 0.7421875, 0, 0.25 },
  DRUID       = { 0.7421875, 0.98828125, 0, 0.25 },
  HUNTER      = { 0, 0.25, 0.25, 0.5 },
  SHAMAN      = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST      = { 0.49609375, 0.7421875, 0.25, 0.5 },
  WARLOCK     = { 0.7421875, 0.98828125, 0.25, 0.5 },
  PALADIN     = { 0, 0.25, 0.5, 0.75 },
  DEATHKNIGHT = { 0.25, 0.49609375, 0.5, 0.75 },
  MONK        = { 0.49609375, 0.7421875, 0.5, 0.75 },
  DEMONHUNTER = { 0.7421875, 0.98828125, 0.5, 0.75 },
  EVOKER      = { 0, 0.25, 0.75, 1 },
}

local function classFileToken(className)
  if type(className) ~= "string" or className == "" then return nil end
  if C.CLASS_FILE_CN[className] then return C.CLASS_FILE_CN[className] end
  local upper = className:upper()
  if C.CLASS_ICON_COORDS[upper] then return upper end
  if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[upper] then return upper end
  return nil
end

local function classIconCoords(file)
  if not file then return nil end
  if C.CLASS_ICON_COORDS[file] then return C.CLASS_ICON_COORDS[file] end
  if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file] then return CLASS_ICON_TCOORDS[file] end
  return nil
end

local function bareName(s)
  s = tostring(s or ""):match("^%s*(.-)%s*$") or ""
  return (s:match("^([^%-]+)")) or s
end

--- 当前队伍/团队成员（游戏内 Unit*，仅本机可见）
local groupCache
local groupCacheAt = 0

local function collectGroupMembers()
  local t = (GetTime and GetTime()) or 0
  if groupCache and (t - groupCacheAt) < 0.4 then
    return groupCache
  end
  local out = {}
  local function addUnit(unit)
    if type(UnitExists) ~= "function" or not UnitExists(unit) then return end
    local name
    if type(UnitName) == "function" then
      local ok, n = pcall(UnitName, unit)
      if ok then name = n end
    end
    -- 战场等受保护环境下 UnitName 可能是 secret value：无法安全转成普通字符串时跳过该单位
    local nameOk, safeName = pcall(function()
      return tostring(name or ""):match("^%s*(.-)%s*$") or ""
    end)
    if not nameOk or type(safeName) ~= "string" or safeName == "" then return end
    name = safeName
    local className, classFile
    if type(UnitClass) == "function" then
      local ok, a, b = pcall(UnitClass, unit)
      if ok then className, classFile = a, b end
    end
    local level
    if type(UnitLevel) == "function" then
      local ok, lv = pcall(UnitLevel, unit)
      if ok then level = tonumber(lv) end
    end
    local isPlayer = false
    if type(UnitIsUnit) == "function" then
      local ok, yes = pcall(UnitIsUnit, unit, "player")
      if ok and yes then isPlayer = true end
    end
    local role
    if type(UnitGroupRolesAssigned) == "function" then
      local ok, r = pcall(UnitGroupRolesAssigned, unit)
      if ok and type(r) == "string" and r ~= "" and r ~= "NONE" then
        role = r
      end
    end
    local itemLevel
    if isPlayer and type(GetAverageItemLevel) == "function" then
      local ok, overall, equipped = pcall(GetAverageItemLevel)
      if ok then
        -- 第二个返回值是当前穿戴装等；客户端没给时才退回综合装等
        itemLevel = tonumber(equipped)
        if itemLevel == nil then itemLevel = tonumber(overall) end
      end
    end
    out[#out + 1] = {
      name = name,
      unit = unit,
      class = className or "",
      class_file = classFile or "",
      level = level,
      item_level = itemLevel,
      role = role,
      isPlayer = isPlayer,
    }
  end
  local inRaid = type(IsInRaid) == "function" and IsInRaid()
  local inGroup = type(IsInGroup) == "function" and IsInGroup()
  if inRaid then
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    for i = 1, n do addUnit("raid" .. i) end
  elseif inGroup then
    addUnit("player")
    local n = 0
    if type(GetNumSubgroupMembers) == "function" then
      n = GetNumSubgroupMembers() or 0
    elseif type(GetNumPartyMembers) == "function" then
      n = GetNumPartyMembers() or 0
    end
    for i = 1, n do addUnit("party" .. i) end
  end
  groupCache = out
  groupCacheAt = t
  return out
end

--- 玩家本人是否正在战场实例里
local function playerInBattleground()
  if type(IsInInstance) ~= "function" then return false end
  local ok, inInstance, instanceType = pcall(IsInInstance)
  if not ok or not inInstance then return false end
  return instanceType == "pvp"
end

--- 非战场活动遇到人在战场：暂时不读取队伍信息，避免把战场团队当成活动队伍
local function collectGroupForRow(row)
  if (not row or row.category ~= "battleground") and playerInBattleground() then
    return {}
  end
  return collectGroupMembers()
end

local function groupMemberMap()
  local map = {}
  for _, m in ipairs(collectGroupMembers()) do
    local key = bareName(m.name):lower()
    if key ~= "" then map[key] = m end
  end
  return map
end

--- 同 collectGroupForRow：非战场活动期间身处战场时不参与队伍比对
local function groupMemberMapForRow(row)
  if (not row or row.category ~= "battleground") and playerInBattleground() then
    return {}
  end
  return groupMemberMap()
end

local function enrichMemberFromGroup(m, gmap)
  if type(m) ~= "table" or not m.name then return m end
  gmap = gmap or groupMemberMap()
  local g = gmap[bareName(m.name):lower()]
  if not g then
    m.inParty = false
    return m
  end
  m.inParty = true
  if g.class and g.class ~= "" then m.class = g.class end
  if g.class_file and g.class_file ~= "" then m.class_file = g.class_file end
  if g.level ~= nil then m.level = g.level end
  return m
end

--- 从本机快照补职业/等级/装等/服务器（服务端列表暂缺时仍能画对）
local function lookupLocalCharMeta(name)
  if not name or name == "" or type(WGADB) ~= "table" then
    return nil
  end
  local want = bareName(name):lower()
  if want == "" then return nil end
  local function fromChar(c, snap)
    if type(c) ~= "table" then return nil end
    if bareName(c.name):lower() ~= want then return nil end
    local realm = c.realm
    if (not realm or realm == "") and type(snap) == "table" and type(snap.guild) == "table" then
      realm = snap.guild.realm_name
    end
    return {
      class = c.class,
      spec = c.spec,
      level = c.level,
      item_level = c.item_level,
      class_file = c.class_file,
      realm = realm,
    }
  end
  if type(WGADB.chars) == "table" then
    for _, snap in pairs(WGADB.chars) do
      if type(snap) == "table" then
        local hit = fromChar(snap.character, snap)
        if hit then return hit end
      end
    end
  end
  if type(WGADB.last) == "table" then
    local hit = fromChar(WGADB.last.character, WGADB.last)
    if hit then return hit end
  end
  return nil
end

local function openActivityCharacter(name, realm, meta)
  if type(name) ~= "string" or name == "" then return end
  if WGA.OpenCharacterFromActivity then
    WGA.OpenCharacterFromActivity(name, realm, meta)
  end
end

local function normalizeRoleId(role)
  local r = tostring(role or ""):match("^%s*(.-)%s*$") or ""
  local low = r:lower()
  if low == "tank" or r == "坦克" then return "tank" end
  if low == "healer" or low == "heal" or r == "治疗" then return "healer" end
  if low == "dps" or low == "damage" or low == "damager" or r == "伤害" or r == "输出" then
    return "dps"
  end
  if low == "host" or r == "主持" then return "host" end
  return nil
end

C.MAIN_TABS = {
  { id = "lfg", label = "寻求组队" },
  { id = "charity", label = "公益" },
  { id = "chars", label = "角色" },
  { id = "orders", label = "订单" },
  { id = "chat", label = "聊天" },
  { id = "guild", label = "公会" },
  { id = "settings", label = "设置" },
}

local function categoryLabel(c)
  if c == "dungeon" then return "地下城" end
  if c == "raid" then return "团队副本" end
  if c == "quest" then return "任务" end
  if c == "battleground" then return "战场" end
  return "自定义"
end

C.LEGACY_INSTANCE_NAMES = {
  ["scarlet-monastery"] = "血色修道院",
}

local function catalogNameMap()
  local map = {}
  for _, d in ipairs(WGA.ACTIVITY_DUNGEONS or {}) do
    map[d.id] = d.name
  end
  for _, d in ipairs(WGA.ACTIVITY_RAIDS or {}) do
    map[d.id] = d.name
  end
  for _, z in ipairs(WGA.ACTIVITY_ZONES or {}) do
    map[z.id] = z.name
  end
  for _, b in ipairs(WGA.ACTIVITY_BATTLEGROUNDS or {}) do
    map[b.id] = b.name
  end
  for id, name in pairs(C.LEGACY_INSTANCE_NAMES) do
    map[id] = name
  end
  return map
end

local function instanceNames(ids)
  if type(ids) ~= "table" or #ids == 0 then return "" end
  local map = catalogNameMap()
  local names = {}
  for _, id in ipairs(ids) do
    names[#names + 1] = map[id] or id
  end
  return table.concat(names, "、")
end

local function categoryUsesPickGrid(cat)
  return cat == "dungeon" or cat == "raid" or cat == "quest" or cat == "battleground"
end

local function pickKindLabel(cat)
  if cat == "raid" then return "团队副本" end
  if cat == "quest" then return "地图" end
  if cat == "battleground" then return "战场" end
  return "地下城"
end

local function syncPlain(row)
  if row.pending or row.sync == "pending" then return "待上传" end
  if row.sync == "error" then return "失败" end
  return "已同步"
end

--- 列表用：已报名通过成员（职业 + 职责 + 等级/装等）
local function listSignedMembers(row)
  local out = {}
  local seen = {}
  local function push(name, className, role, isHost, level, itemLevel, classFile, realm)
    if type(name) ~= "string" or name == "" then return end
    local key = bareName(name):lower()
    local loc = lookupLocalCharMeta(name)
    if loc then
      if (not className or className == "") then className = loc.class end
      if (not classFile or classFile == "") then classFile = loc.class_file end
      if level == nil then level = loc.level end
      if itemLevel == nil then itemLevel = loc.item_level end
      if (not realm or realm == "") then realm = loc.realm end
    end
    local roleId = normalizeRoleId(role) or role or ""
    if seen[key] then
      local prev = seen[key]
      if isHost then prev.isHost = true end
      if roleId ~= "" and (prev.role == "host" or prev.role == "" or not prev.role) then
        prev.role = roleId
      elseif roleId ~= "" and roleId ~= "host" then
        prev.role = roleId
      end
      if className and className ~= "" and (not prev.class or prev.class == "") then
        prev.class = className
      end
      if classFile and classFile ~= "" and (not prev.class_file or prev.class_file == "") then
        prev.class_file = classFile
      end
      if prev.level == nil and level ~= nil then prev.level = level end
      if prev.item_level == nil and itemLevel ~= nil then prev.item_level = itemLevel end
      if (not prev.realm or prev.realm == "") and realm and realm ~= "" then
        prev.realm = realm
      end
      return
    end
    local item = {
      name = name,
      realm = realm or "",
      class = className or "",
      class_file = classFile or "",
      role = roleId,
      level = level,
      item_level = itemLevel,
      isHost = isHost and true or false,
    }
    seen[key] = item
    out[#out + 1] = item
  end
  if type(row) ~= "table" then return out end
  local playerName = nil
  if type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    if ok then playerName = n end
  end
  if type(row.host) == "table" and row.host.name then
    -- 主持也要有坦克/治疗/伤害职责，供图标显示（不是只显示「主持」）
    local hostRole = normalizeRoleId(row.host.role)
      or normalizeRoleId(row.host.signup_role)
      or normalizeRoleId(row.host.preferred_role)
    if not hostRole and type(row.my_signup) == "table" then
      local mr = normalizeRoleId(row.my_signup.role)
      if playerName and bareName(row.host.name):lower() == bareName(playerName):lower() and mr then
        hostRole = mr
      end
    end
    if not hostRole and type(row.signups) == "table" then
      local want = bareName(row.host.name):lower()
      for _, s in ipairs(row.signups) do
        if type(s) == "table" then
          local nm = s.character_name or s.name or s.display_name
          if nm and bareName(nm):lower() == want then
            hostRole = normalizeRoleId(s.role)
            if hostRole then break end
          end
        end
      end
    end
    if not hostRole or hostRole == "host" then hostRole = "dps" end
    push(
      row.host.name,
      row.host.class,
      hostRole,
      true,
      row.host.level,
      row.host.item_level,
      row.host.class_file,
      row.host.realm
    )
  end
  if type(row.signups) == "table" then
    for _, s in ipairs(row.signups) do
      if type(s) == "table" then
        local st = tostring(s.status or "")
        if st == "signed" or st == "checked_in" then
          local role = s.role
          local rid = normalizeRoleId(role)
          if not rid or rid == "host" then rid = "dps" end
          local isHost = false
          if type(row.host) == "table" and row.host.name then
            local nm = s.character_name or s.name or s.display_name
            if nm and bareName(nm):lower() == bareName(row.host.name):lower() then
              isHost = true
            end
          end
          push(
            s.character_name or s.name or s.display_name,
            s.character_class or s.class,
            rid,
            isHost,
            s.character_level or s.level,
            s.character_item_level or s.item_level,
            s.character_class_file or s.class_file,
            s.character_realm or s.realm
          )
        end
      end
    end
  end
  local gmap = groupMemberMapForRow(row)
  for _, m in ipairs(out) do
    enrichMemberFromGroup(m, gmap)
  end
  return out
end

local function blizzRoleToId(role)
  local r = tostring(role or ""):upper()
  if r == "TANK" then return "tank" end
  if r == "HEALER" then return "healer" end
  if r == "DAMAGER" or r == "DPS" then return "dps" end
  return normalizeRoleId(role) or "dps"
end

--- 列表活动项展示：当前队伍成员优先，再拼已报名（队中未报名的也显示）
local function listMembersForActivityRow(row)
  local signed = listSignedMembers(row)
  local party = collectGroupForRow(row)
  if type(party) ~= "table" or #party == 0 then
    return signed
  end
  local byKey = {}
  for _, m in ipairs(signed) do
    local key = bareName(m.name):lower()
    if key ~= "" then byKey[key] = m end
  end
  local out = {}
  local seen = {}
  for _, g in ipairs(party) do
    local key = bareName(g.name):lower()
    if key ~= "" and not seen[key] then
      seen[key] = true
      local hit = byKey[key]
      if hit then
        hit.inParty = true
        if g.class and g.class ~= "" then hit.class = g.class end
        if g.class_file and g.class_file ~= "" then hit.class_file = g.class_file end
        if g.level ~= nil then hit.level = g.level end
        if (not hit.role or hit.role == "" or hit.role == "host" or hit.role == "dps") and g.role then
          local rid = blizzRoleToId(g.role)
          if rid then hit.role = rid end
        end
        out[#out + 1] = hit
      else
        out[#out + 1] = {
          name = g.name,
          realm = "",
          class = g.class or "",
          class_file = g.class_file or "",
          role = blizzRoleToId(g.role),
          level = g.level,
          item_level = g.item_level,
          isHost = false,
          inParty = true,
          partyOnly = true,
        }
      end
    end
  end
  for _, m in ipairs(signed) do
    local key = bareName(m.name):lower()
    if key ~= "" and not seen[key] then
      seen[key] = true
      out[#out + 1] = m
    end
  end
  return out
end

local function syncColor(row)
  if row.pending or row.sync == "pending" then return "warning" end
  if row.sync == "error" then return "danger" end
  return "success"
end

local function clearRows()
  for _, b in ipairs(rowButtons) do
    b:Hide()
    b:SetSelected(false)
  end
  selectedRow = nil
end

local function rosterStats(row)
  local tank, healer, dps = 0, 0, 0
  local classes = {}
  local members = listSignedMembers(row)
  for _, m in ipairs(members) do
    local role = tostring(m.role or "")
    if role == "tank" then
      tank = tank + 1
    elseif role == "healer" then
      healer = healer + 1
    else
      -- host / dps / 未知职责按伤害计
      dps = dps + 1
    end
    local cf = classFileToken(m.class)
    if cf then classes[cf] = true end
  end
  return {
    tank = tank,
    healer = healer,
    dps = dps,
    total = #members,
    classes = classes,
  }
end

local function rowPassesAdvancedFilter(row)
  local f = activityFilter
  local st = rosterStats(row)
  local slots = type(row.slots) == "table" and row.slots or {}
  local needT = tonumber(slots.tank) or 0
  local needH = tonumber(slots.healer) or 0
  local needD = tonumber(slots.dps) or 0
  if f.needTank and st.tank >= needT then return false end
  if f.needHealer and st.healer >= needH then return false end
  if f.needDps and st.dps >= needD then return false end
  if f.hasTank and st.tank < 1 then return false end
  if f.hasHealer and st.healer < 1 then return false end
  for file, on in pairs(f.excludeClasses) do
    if on and st.classes[file] then return false end
  end
  return true
end

local function sortActivityRows(rows)
  local mode = activityFilter.sort or "members_desc"
  table.sort(rows, function(a, b)
    local sa = rosterStats(a).total
    local sb = rosterStats(b).total
    if mode == "members_asc" then
      if sa ~= sb then return sa < sb end
    elseif mode == "members_desc" then
      if sa ~= sb then return sa > sb end
    end
    -- newest: 组满开的靠前，否则按 starts_at 字符串倒序兜底
    local ta = tostring(a.starts_at or "")
    local tb = tostring(b.starts_at or "")
    if mode == "newest" then
      if ta ~= tb then return ta > tb end
    end
    return tostring(a.title or "") < tostring(b.title or "")
  end)
end

-- 当前队伍不再单独占列表上方条，只在活动项成员图标上标「队」
refreshPartyBar = function()
  if partyBar then partyBar:Hide() end
  for _, line in ipairs(partyBarLines) do
    line:Hide()
  end
end

local function layoutActivityPanels()
  if detailPanel then
    detailPanel:ClearAllPoints()
    detailPanel:SetPoint("TOPLEFT", activityLeft(), -activityToolTop())
    detailPanel:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  end
  if filterPanel then
    filterPanel:ClearAllPoints()
    filterPanel:SetPoint("TOPRIGHT", -Theme.sizes.inset, -activityContentTop())
    filterPanel:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset + 36)
  end
  if layoutCreatePanel then layoutCreatePanel() end
  if layoutActivityToolbar then layoutActivityToolbar() end
end

local function layoutListArea()
  if not listHost then return end
  if refreshPartyBar then refreshPartyBar() end
  listHost:ClearAllPoints()
  listHost:SetPoint("TOPLEFT", activityLeft(), -activityContentTop())
  local right = Theme.sizes.inset
  if filterPanelOpen then
    right = Theme.sizes.inset + C.FILTER_PANEL_W + 8
  end
  listHost:SetPoint("BOTTOMRIGHT", -right, Theme.sizes.inset + 36)
end

local function setFilterPanelOpen(open)
  filterPanelOpen = open and true or false
  if filterPanel then
    if filterPanelOpen then filterPanel:Show() else filterPanel:Hide() end
  end
  layoutListArea()
  if frame and frame.filterToggleBtn then
    frame.filterToggleBtn:SetSelected(filterPanelOpen)
  end
  WGA.RefreshActivityUI()
end

local function ensureFilterPanel(parent)
  if filterPanel then return filterPanel end
  local p = Widgets:Panel(parent)
  p:SetWidth(C.FILTER_PANEL_W)
  p:SetPoint("TOPRIGHT", -Theme.sizes.inset, -activityContentTop())
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset + 36)
  p:Hide()
  filterPanel = p

  local title = Widgets:Text(p, "body", "筛选", "text")
  title:SetPoint("TOPLEFT", 12, -12)

  local y = -36
  local function sectionLabel(text)
    local fs = Widgets:Text(p, "small", text, "muted")
    fs:SetPoint("TOPLEFT", 12, y)
    y = y - 18
    return fs
  end

  local function makeToggle(label, w, onClick)
    local btn = Widgets:Button(p, label, w or 78, 24)
    btn:SetScript("OnClick", onClick)
    return btn
  end

  -- 排序
  sectionLabel("排序")
  local sortOpts = {
    { id = "members_desc", label = "人数↓" },
    { id = "members_asc", label = "人数↑" },
    { id = "newest", label = "最新" },
  }
  p.sortButtons = {}
  local sortPrev = nil
  for _, opt in ipairs(sortOpts) do
    local btn = makeToggle(opt.label, 72, function(self)
      activityFilter.sort = opt.id
      for _, b in pairs(p.sortButtons) do
        b:SetSelected(b == self)
      end
      WGA.RefreshActivityUI()
    end)
    if sortPrev then
      btn:SetPoint("LEFT", sortPrev, "RIGHT", 6, 0)
    else
      btn:SetPoint("TOPLEFT", 12, y)
    end
    btn:SetSelected(activityFilter.sort == opt.id)
    p.sortButtons[opt.id] = btn
    sortPrev = btn
  end
  y = y - 32

  -- 职责与成员（集合石：缺 X / 有 X）
  sectionLabel("职责与成员")
  local roleOpts = {
    { key = "needTank", label = "缺坦克" },
    { key = "needHealer", label = "缺治疗" },
    { key = "needDps", label = "缺伤害" },
    { key = "hasTank", label = "有坦克" },
    { key = "hasHealer", label = "有治疗" },
  }
  p.roleButtons = {}
  local col, rowIdx = 0, 0
  for _, opt in ipairs(roleOpts) do
    local btn = makeToggle(opt.label, 78, function(self)
      activityFilter[opt.key] = not activityFilter[opt.key]
      self:SetSelected(activityFilter[opt.key])
      WGA.RefreshActivityUI()
    end)
    local x = 12 + col * 84
    local yy = y - rowIdx * 28
    btn:SetPoint("TOPLEFT", x, yy)
    btn:SetSelected(activityFilter[opt.key])
    p.roleButtons[opt.key] = btn
    col = col + 1
    if col >= 3 then
      col = 0
      rowIdx = rowIdx + 1
    end
  end
  y = y - (math.ceil(#roleOpts / 3) * 28) - 8

  -- 排除职业
  sectionLabel("排除职业")
  p.classButtons = {}
  col, rowIdx = 0, 0
  for _, opt in ipairs(C.FOREVER_FILTER_CLASSES) do
    local btn = makeToggle(opt.label, 36, function(self)
      local on = not activityFilter.excludeClasses[opt.file]
      activityFilter.excludeClasses[opt.file] = on or nil
      self:SetSelected(on)
      WGA.RefreshActivityUI()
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
    local x = 12 + col * 56
    local yy = y - rowIdx * 28
    btn:SetPoint("TOPLEFT", x, yy)
    btn:SetSelected(activityFilter.excludeClasses[opt.file] and true or false)
    p.classButtons[opt.file] = btn
    col = col + 1
    if col >= 4 then
      col = 0
      rowIdx = rowIdx + 1
    end
  end
  y = y - (math.ceil(#C.FOREVER_FILTER_CLASSES / 4) * 28) - 12

  local clearBtn = Widgets:Button(p, "清空", 72, 26)
  clearBtn:SetPoint("BOTTOMLEFT", 12, 12)
  clearBtn:SetScript("OnClick", function()
    activityFilter.sort = "members_desc"
    activityFilter.needTank = false
    activityFilter.needHealer = false
    activityFilter.needDps = false
    activityFilter.hasTank = false
    activityFilter.hasHealer = false
    activityFilter.excludeClasses = {}
    for id, b in pairs(p.sortButtons) do
      b:SetSelected(id == "members_desc")
    end
    for _, b in pairs(p.roleButtons) do
      b:SetSelected(false)
    end
    for _, b in pairs(p.classButtons) do
      b:SetSelected(false)
    end
    WGA.RefreshActivityUI()
  end)

  local doneBtn = Widgets:Button(p, "完成", 72, 26)
  doneBtn:SetContained(true)
  doneBtn:SetPoint("BOTTOMRIGHT", -12, 12)
  doneBtn:SetScript("OnClick", function()
    setFilterPanelOpen(false)
  end)

  return p
end

C.CATEGORY_OPTS = {
  { id = "dungeon", label = "地下城" },
  { id = "raid", label = "团队副本" },
  { id = "quest", label = "任务" },
  { id = "battleground", label = "战场" },
  { id = "custom", label = "自定义" },
}

C.MODE_OPTS = {
  { id = "fill", label = "组满开" },
  { id = "scheduled", label = "预约时间" },
}

C.CHIP_W, C.CHIP_H, C.CHIP_GAP_X, C.CHIP_GAP_Y, C.CHIP_COLS = 136, 40, 8, 8, 5

local function calendarNow()
  if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
    return C_DateAndTime.GetCurrentCalendarTime()
  end
  return nil
end

local function buildStartsAt(month, day, hour, minute)
  local d = calendarNow()
  local year = d and d.year or 2026
  month = math.max(1, math.min(12, math.floor(tonumber(month) or (d and d.month) or 1)))
  day = math.max(1, math.min(31, math.floor(tonumber(day) or (d and d.monthDay) or 1)))
  hour = math.max(0, math.min(23, math.floor(tonumber(hour) or 20)))
  minute = math.max(0, math.min(59, math.floor(tonumber(minute) or 0)))
  return string.format("%04d-%02d-%02dT%02d:%02d:00Z", year, month, day, hour, minute)
end

local function parseStartsAt(s)
  if type(s) ~= "string" or s == "" then return nil end
  local m, d, h, mi = s:match("^%d%d%d%d%-(%d%d)%-(%d%d)T(%d%d):(%d%d)")
  if not m then return nil end
  return {
    month = tonumber(m),
    day = tonumber(d),
    hour = tonumber(h),
    minute = tonumber(mi),
  }
end

local function canEditActivity(row)
  if not row or not row.id then return false end
  return row.pending == true or row.my_host == true
end

local function canRemoveActivity(row)
  return canEditActivity(row)
end

local function canSignupActivity(row)
  return row and row.id and not row.pending and tostring(row.sync or "") ~= "error"
end

local function canMessageActivity(row)
  -- 自己发起的活动不显示发消息（没必要密语自己）
  if not row or row.my_host or row.pending then return false end
  return row.host and type(row.host.name) == "string" and row.host.name ~= ""
end

function WGA._DoRemoveActivity(activityId, title)
  if not activityId or not WGA.ActivityRemove then return end
  local entry, err = WGA.ActivityRemove(activityId)
  if not entry then
    print("|cffff6666WGA|r 取消失败: " .. tostring(err or "?"))
    return
  end
  print("|cff33ff99WGA|r 已取消活动「" .. tostring(title or activityId) .. "」")
  activityDetailOpen = false
  if detailPanel then detailPanel:Hide() end
  if WGA.ShowActivityList then WGA.ShowActivityList() end
  if WGA.RequestFlush then
    WGA.RequestFlush("取消活动")
  elseif WGA.FlushToDisk then
    WGA.FlushToDisk("取消活动")
  end
end

local function requestRemoveActivity(row)
  if not canRemoveActivity(row) then
    print("|cffff6666WGA|r 只能取消自己发起的活动")
    return
  end
  local title = tostring(row.title or "活动")
  local activityId = row.id
  if Widgets and Widgets.Confirm then
    Widgets:Confirm({
      parent = frame or UIParent,
      title = "取消活动",
      message = "确定取消活动「" .. title .. "」？\n列表会立刻消失；已同步的会标记取消并上传。",
      confirmText = "取消活动",
      cancelText = "返回",
      onConfirm = function()
        WGA._DoRemoveActivity(activityId, title)
      end,
    })
    return
  end
  WGA._DoRemoveActivity(activityId, title)
end

local listSignupRole = "dps"
C.LIST_ROLE_ORDER = { "tank", "healer", "dps" }
C.LIST_ROLE_SHORT = { tank = "坦", healer = "疗", dps = "伤" }

local function cycleListSignupRole()
  for i, r in ipairs(C.LIST_ROLE_ORDER) do
    if r == listSignupRole then
      listSignupRole = C.LIST_ROLE_ORDER[(i % #C.LIST_ROLE_ORDER) + 1]
      return listSignupRole
    end
  end
  listSignupRole = "dps"
  return listSignupRole
end

local function refreshRowSignLabel(btn)
  setButtonLabel(btn, "报·" .. (C.LIST_ROLE_SHORT[listSignupRole] or "伤"))
end

local doSignupForRow
local doMessageForRow

local function selectedInstanceNames(ids)
  local map = catalogNameMap()
  local names = {}
  for _, id in ipairs(ids) do
    names[#names + 1] = map[id] or id
  end
  return names
end

local function visiblePicks(cat, showAll)
  if cat == "quest" then
    if WGA.VisibleActivityZones then
      return WGA.VisibleActivityZones(showAll)
    end
    return WGA.ACTIVITY_ZONES or {}, "all"
  end
  if cat == "battleground" then
    if WGA.VisibleActivityBattlegrounds then
      return WGA.VisibleActivityBattlegrounds(showAll)
    end
    return WGA.ACTIVITY_BATTLEGROUNDS or {}, "all"
  end
  if cat == "raid" then
    if WGA.VisibleActivityRaids then
      return WGA.VisibleActivityRaids(showAll)
    end
    return WGA.ACTIVITY_RAIDS or {}, "all"
  end
  if WGA.VisibleActivityDungeons then
    return WGA.VisibleActivityDungeons(showAll)
  end
  return WGA.ACTIVITY_DUNGEONS or {}, "all"
end

local function playerLevel()
  if UnitLevel then
    return tonumber(UnitLevel("player")) or 1
  end
  return 1
end

layoutCreatePanel = function()
  if not createPanel or not frame then return end
  -- 顶到工具行高度：公会/角色占用原「工具条」空档，不再空出一整行上边距
  createPanel:ClearAllPoints()
  createPanel:SetPoint("TOPLEFT", activityLeft(), -activityToolTop())
  createPanel:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
end

local function ensureCreatePanel(parent)
  -- 旧版创建页内部锚点不同：丢弃重建，避免公会/角色仍挤在大上边距下方
  if createPanel and not createPanel._hostOnToolRow then
    createPanel:Hide()
    createPanel = nil
  end
  if createPanel then
    layoutCreatePanel()
    return createPanel
  end
  local p = Widgets:Panel(parent)
  p._hostOnToolRow = true
  p:Hide()

  p.state = {
    category = "dungeon",
    scheduleMode = "fill",
    instances = {},
    titleTouched = false,
    showAllPicks = false, -- 地下城/地图：适龄 or 全部
    guildName = nil,
    scopeKey = nil,
    hostName = nil,
    hostRealm = nil,
  }

  p.editId = nil

  -- 顶行：公会 / 角色（对齐列表页工具条高度）
  local hostLb = Widgets:Text(p, "small", "公会", "muted")
  hostLb:SetPoint("TOPLEFT", 14, -8)
  local createGuildBtn = Widgets:Button(p, "选择公会", 140, C.ACTIVITY_TOOL_BTN_H)
  createGuildBtn:SetPoint("LEFT", hostLb, "RIGHT", 8, 0)
  Widgets:AttachCaret(createGuildBtn, 12)
  p.createGuildBtn = createGuildBtn

  local hostCharLb = Widgets:Text(p, "small", "角色", "muted")
  hostCharLb:SetPoint("LEFT", createGuildBtn, "RIGHT", 14, 0)
  local createCharBtn = Widgets:Button(p, "选择角色", 140, C.ACTIVITY_TOOL_BTN_H)
  createCharBtn:SetPoint("LEFT", hostCharLb, "RIGHT", 8, 0)
  Widgets:AttachCaret(createCharBtn, 12)
  p.createCharBtn = createCharBtn

  local heading = Widgets:Text(p, "title", "创建本会活动", "text")
  heading:SetPoint("TOPLEFT", 14, -40)
  p.headingFs = heading

  local summary = Widgets:Text(p, "small", "未选择副本", "muted")
  summary:SetPoint("LEFT", heading, "RIGHT", 12, 0)
  summary:SetPoint("RIGHT", -14, 0)
  summary:SetJustifyH("RIGHT")
  p.summaryFs = summary

  local function syncCreateHostButtons()
    -- 完整公会名，按文字自适应宽度（上限避免撑破面板）
    local gLabel = p.state.guildName or "选择公会"
    sizePickerBtn(createGuildBtn, gLabel, 88, 360)
    local cLabel = p.state.hostName or "选择角色"
    sizePickerBtn(createCharBtn, cLabel, 88, 220)
    hostCharLb:ClearAllPoints()
    hostCharLb:SetPoint("LEFT", createGuildBtn, "RIGHT", 14, 0)
    createCharBtn:ClearAllPoints()
    createCharBtn:SetPoint("LEFT", hostCharLb, "RIGHT", 8, 0)
  end

  local function pickCreateHostChar(name, realm)
    p.state.hostName = name
    p.state.hostRealm = realm or ""
    syncCreateHostButtons()
  end

  local function ensureCreateGuildMenu()
    if createGuildMenu then return createGuildMenu end
    local menu = Widgets:Panel(UIParent, "WGACreateGuildMenu")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(620)
    menu:SetSize(280, 40)
    menu:EnableMouse(true)
    menu:Hide()
    menu.buttons = {}
    createGuildMenu = menu
    return menu
  end

  local function ensureCreateCharMenu()
    if createCharMenu then return createCharMenu end
    local menu = Widgets:Panel(UIParent, "WGACreateCharMenu")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(620)
    menu:SetSize(240, 40)
    menu:EnableMouse(true)
    menu:Hide()
    menu.buttons = {}
    createCharMenu = menu
    return menu
  end

  local function openCreateCharMenu()
    hideGuildMenu()
    hideCategoryMenu()
    if createGuildMenu then createGuildMenu:Hide() end
    local menu = ensureCreateCharMenu()
    local chars = listLocalCharsForGuild(p.state.guildName)
    local curName, curRealm = currentPlayerHost()
    -- 当前角色若不在快照列表里，仍放进可选项
    if curName and curName ~= "" then
      local inList = false
      local ck = guildNameKeyLocal(curName)
      for _, c in ipairs(chars) do
        if guildNameKeyLocal(c.name) == ck then
          inList = true
          break
        end
      end
      if not inList then
        table.insert(chars, 1, { name = curName, realm = curRealm or "", class = "", level = nil })
      end
    end
    if #chars == 0 then
      print("|cffff6666WGA|r 该公会暂无本地角色快照，将使用当前登录角色")
      if curName then pickCreateHostChar(curName, curRealm) end
      return
    end
    local y = -8
    local rowH = 28
    local menuInnerW = 200
    for i, c in ipairs(chars) do
      local btn = menu.buttons[i]
      if not btn then
        btn = Widgets:Button(menu, "", 200, 26)
        menu.buttons[i] = btn
      end
      local label = c.name
      if c.class and c.class ~= "" then label = label .. " · " .. c.class end
      if tonumber(c.level) then label = label .. " Lv" .. tostring(math.floor(c.level)) end
      setButtonLabel(btn, label)
      local rowW = 200
      if btn.label and btn.label.GetStringWidth then
        rowW = math.max(160, math.min(280, (btn.label:GetStringWidth() or 100) + 28))
      end
      if rowW > menuInnerW then menuInnerW = rowW end
      btn:ClearAllPoints()
      btn:SetPoint("TOPLEFT", 10, y)
      btn:SetWidth(rowW)
      local selected = p.state.hostName
        and guildNameKeyLocal(p.state.hostName) == guildNameKeyLocal(c.name)
      btn:SetSelected(selected and true or false)
      btn._charName = c.name
      btn._charRealm = c.realm
      btn:SetScript("OnClick", function(self)
        pickCreateHostChar(self._charName, self._charRealm)
        hideCreateHostMenus()
      end)
      btn:Show()
      y = y - (rowH + 4)
    end
    for i = #chars + 1, #menu.buttons do
      menu.buttons[i]:Hide()
    end
    for i = 1, #chars do
      if menu.buttons[i] then menu.buttons[i]:SetWidth(menuInnerW) end
    end
    menu:SetWidth(menuInnerW + 20)
    menu:SetHeight(math.max(40, 16 + #chars * (rowH + 4)))
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", createCharBtn, "BOTTOMLEFT", 0, -4)
    menu:Show()
  end

  local function defaultHostForGuild(guildName)
    local chars = listLocalCharsForGuild(guildName)
    local curName, curRealm = currentPlayerHost()
    if curName and curName ~= "" then
      local ck = guildNameKeyLocal(curName)
      for _, c in ipairs(chars) do
        if guildNameKeyLocal(c.name) == ck then
          return c.name, c.realm or curRealm
        end
      end
      -- 当前角色不在该会快照：仍默认当前角色（可再改）
      local curGuild = WGA.CurrentGuildName and WGA.CurrentGuildName() or nil
      if curGuild and guildNameKeyLocal(curGuild) == guildNameKeyLocal(guildName) then
        return curName, curRealm
      end
    end
    if chars[1] then
      return chars[1].name, chars[1].realm
    end
    return curName, curRealm
  end

  local function setCreateGuild(guildName)
    local scope, name = scopeForGuildName(guildName)
    p.state.guildName = name or guildName
    p.state.scopeKey = scope
    local hn, hr = defaultHostForGuild(p.state.guildName)
    pickCreateHostChar(hn, hr)
    syncCreateHostButtons()
  end

  local function openCreateGuildMenu()
    hideGuildMenu()
    hideCategoryMenu()
    if createCharMenu then createCharMenu:Hide() end
    local menu = ensureCreateGuildMenu()
    local list = WGA.ListKnownGuilds and WGA.ListKnownGuilds() or {}
    if #list == 0 then
      print("|cffff6666WGA|r 尚无已知公会，请先用角色做快照")
      return
    end
    local y = -8
    local rowH = 28
    local menuInnerW = 240
    for i, g in ipairs(list) do
      local btn = menu.buttons[i]
      if not btn then
        btn = Widgets:Button(menu, "", 240, 26)
        menu.buttons[i] = btn
      end
      local label = g.name
      if g.is_current then label = label .. "（本角色）" end
      setButtonLabel(btn, label)
      local rowW = 240
      if btn.label and btn.label.GetStringWidth then
        rowW = math.max(180, math.min(320, (btn.label:GetStringWidth() or 120) + 28))
      end
      if rowW > menuInnerW then menuInnerW = rowW end
      btn:ClearAllPoints()
      btn:SetPoint("TOPLEFT", 10, y)
      btn:SetWidth(rowW)
      btn:SetSelected(
        p.state.guildName and guildNameKeyLocal(p.state.guildName) == guildNameKeyLocal(g.name)
      )
      btn._guildName = g.name
      btn:SetScript("OnClick", function(self)
        setCreateGuild(self._guildName)
        hideCreateHostMenus()
      end)
      btn:Show()
      y = y - (rowH + 4)
    end
    for i = #list + 1, #menu.buttons do
      menu.buttons[i]:Hide()
    end
    for i = 1, #list do
      if menu.buttons[i] then menu.buttons[i]:SetWidth(menuInnerW) end
    end
    menu:SetWidth(menuInnerW + 20)
    menu:SetHeight(math.max(40, 16 + #list * (rowH + 4)))
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", createGuildBtn, "BOTTOMLEFT", 0, -4)
    menu:Show()
  end

  createGuildBtn:SetScript("OnClick", function()
    if createGuildMenu and createGuildMenu:IsShown() then
      hideCreateHostMenus()
    else
      openCreateGuildMenu()
    end
  end)
  createCharBtn:SetScript("OnClick", function()
    if createCharMenu and createCharMenu:IsShown() then
      hideCreateHostMenus()
    else
      openCreateCharMenu()
    end
  end)

  local function initCreateHostDefaults()
    local gname = (WGA.GetActivityViewGuild and WGA.GetActivityViewGuild())
      or (WGA.CurrentGuildName and WGA.CurrentGuildName())
      or nil
    if gname and gname ~= "" then
      setCreateGuild(gname)
    else
      local hn, hr = currentPlayerHost()
      pickCreateHostChar(hn, hr)
      syncCreateHostButtons()
    end
  end
  p.initCreateHostDefaults = initCreateHostDefaults

  -- 类别（集合石式芯片栏）
  local catLb = Widgets:Text(p, "small", "类别", "muted")
  catLb:SetPoint("TOPLEFT", 14, -68)
  p.catButtons = {}
  local catPrev
  for i, opt in ipairs(C.CATEGORY_OPTS) do
    local btn = Widgets:Button(p, opt.label, 72, 24)
    if i == 1 then
      btn:SetPoint("LEFT", catLb, "RIGHT", 10, 0)
    else
      btn:SetPoint("LEFT", catPrev, "RIGHT", 6, 0)
    end
    btn._catId = opt.id
    p.catButtons[opt.id] = btn
    catPrev = btn
  end

  -- 开组模式
  local modeLb = Widgets:Text(p, "small", "开组", "muted")
  modeLb:SetPoint("TOPLEFT", 14, -98)
  p.modeButtons = {}
  local modePrev
  for i, opt in ipairs(C.MODE_OPTS) do
    local btn = Widgets:Button(p, opt.label, 80, 24)
    if i == 1 then
      btn:SetPoint("LEFT", modeLb, "RIGHT", 10, 0)
    else
      btn:SetPoint("LEFT", modePrev, "RIGHT", 6, 0)
    end
    btn._modeId = opt.id
    p.modeButtons[opt.id] = btn
    modePrev = btn
  end

  -- 预约时间：[输入]月 [输入]日 [输入]时 [输入]分
  p.timeRow = CreateFrame("Frame", nil, p)
  p.timeRow:SetSize(420, 28)
  p.timeRow:SetPoint("TOPLEFT", 14, -126)
  local timePrev = Widgets:Text(p.timeRow, "small", "预约", "muted")
  timePrev:SetPoint("LEFT", 0, 0)
  local function addTimeField(label)
    local box = Widgets:Input(p.timeRow, 40, 20)
    box:SetPoint("LEFT", timePrev, "RIGHT", 10, 0)
    local lb = Widgets:Text(p.timeRow, "small", label, "muted")
    lb:SetPoint("LEFT", box._paper or box, "RIGHT", 4, 0)
    timePrev = lb
    return box
  end
  p.monthBox = addTimeField("月")
  p.dayBox = addTimeField("日")
  p.hourBox = addTimeField("时")
  p.minBox = addTimeField("分")
  p.timeRow:Hide()

  -- 副本/地图/战场选择区（预约行下方）；相对原布局整体下移一档（公会/角色行）
  local pickTop = -156
  local gridTop = -180
  local pickHead = Widgets:Text(p, "small", "地下城（可多选）", "muted")
  pickHead:SetPoint("TOPLEFT", 14, pickTop)
  p.pickHead = pickHead

  local selectAll = Widgets:Button(p, "全选", 52, 22)
  selectAll:SetPoint("TOPRIGHT", -70, pickTop + 2)
  local clearAll = Widgets:Button(p, "清空", 52, 22)
  clearAll:SetPoint("LEFT", selectAll, "RIGHT", 6, 0)
  p.selectAllBtn = selectAll
  p.clearAllBtn = clearAll

  local showAllRow = Widgets:Check(p, "显示全部地下城")
  showAllRow:SetSize(150, 24)
  showAllRow:SetPoint("RIGHT", selectAll, "LEFT", -10, 0)
  showAllRow:SetChecked(false)
  p.showAllRow = showAllRow
  function showAllRow:SetCheckLabel(text)
    if self.label then self.label:SetText(text or "") end
  end

  local frameW = (frame and frame.GetWidth and frame:GetWidth()) or Theme.sizes.frameWidth
  local gridW = math.max(560, frameW - Theme.sizes.inset * 2 - 28)
  local gridH = 152
  p.grid = Widgets:ScrollArea(p, gridW, gridH)
  p.grid:SetPoint("TOPLEFT", 14, gridTop)
  p.grid:SetPoint("TOPRIGHT", -14, gridTop)
  p.instChips = {}
  p._gridTop = gridTop
  p._gridH = gridH

  local function refreshSummary()
    if not categoryUsesPickGrid(p.state.category) then
      summary:SetText(categoryLabel(p.state.category))
      return
    end
    local kind = pickKindLabel(p.state.category)
    local names = selectedInstanceNames(p.state.instances)
    if #names == 0 then
      if p.state.category == "dungeon" or p.state.category == "raid" then
        summary:SetText("未选择副本")
      else
        summary:SetText("不限" .. kind)
      end
    elseif #names == 1 then
      summary:SetText("已选：" .. names[1])
    else
      local shown = {}
      for i = 1, math.min(3, #names) do shown[i] = names[i] end
      local text = string.format("已选 %d 项：%s", #names, table.concat(shown, "、"))
      if #names > 3 then text = text .. " 等" end
      summary:SetText(text)
    end
  end

  local function maybeAutofillTitle()
    if p.state.titleTouched then return end
    if not categoryUsesPickGrid(p.state.category) then
      return
    end
    local names = selectedInstanceNames(p.state.instances)
    -- 默认标题：选中的地下城/地图/战场名（多选以「 / 」拼接）
    local nextTitle = ""
    if #names >= 1 then
      nextTitle = table.concat(names, " / ")
    end
    if (p.titleBox:GetText() or "") ~= nextTitle then
      p.titleBox:SetText(nextTitle)
    end
  end

  local lastFilterSrc = "level"

  --- 单层底色改色：避免多 Texture Show/Hide 触发 OnLeave 风暴
  --- 色值按当前皮肤实时取，切换皮肤后重绘即生效
  local function paintInstChip(chip)
    local c
    local colText = Theme:Color("text")
    local colMuted = Theme:Color("muted")
    local colTextDark = Theme:Color("textDark")
    if chip._selected then
      c = Theme:Color("accent")
      chip.titleFs:SetTextColor(colTextDark[1], colTextDark[2], colTextDark[3], 1)
      chip.subFs:SetTextColor(colTextDark[1], colTextDark[2], colTextDark[3], 1)
    elseif chip._hovered then
      c = Theme:Color("buttonHover")
      chip.titleFs:SetTextColor(colText[1], colText[2], colText[3], 1)
      chip.subFs:SetTextColor(colMuted[1], colMuted[2], colMuted[3], 1)
    else
      c = Theme:Color("button")
      chip.titleFs:SetTextColor(colText[1], colText[2], colText[3], 1)
      chip.subFs:SetTextColor(colMuted[1], colMuted[2], colMuted[3], 1)
    end
    chip.bg:SetColorTexture(c[1], c[2], c[3], 1)
  end

  local function updateShowAllLabel()
    showAllRow:SetCheckLabel("显示全部" .. pickKindLabel(p.state.category))
  end

  local function updatePickHeadCount()
    local lv = playerLevel()
    local n = #p.state.instances
    local kind = pickKindLabel(p.state.category)
    if p.state.showAllPicks then
      pickHead:SetText(string.format("%s（全部）· 已选 %d", kind, n))
    else
      pickHead:SetText(string.format("适合 %d 级%s · 已选 %d", lv, kind, n))
    end
  end

  local function toggleInstance(id)
    local list = p.state.instances
    for i = #list, 1, -1 do
      if list[i] == id then
        table.remove(list, i)
        return false
      end
    end
    list[#list + 1] = id
    return true
  end

  local function makeInstChip()
    local chip = CreateFrame("Button", nil, p.grid.child)
    chip:SetSize(C.CHIP_W, C.CHIP_H)
    chip:RegisterForClicks("LeftButtonUp")
    chip:EnableMouse(true)

    chip.bg = chip:CreateTexture(nil, "BACKGROUND")
    chip.bg:SetAllPoints()
    local bgc = Theme:Color("button")
    chip.bg:SetColorTexture(bgc[1], bgc[2], bgc[3], 1)

    chip.titleFs = chip:CreateFontString(nil, "OVERLAY", Theme.fonts.small)
    chip.titleFs:SetPoint("TOPLEFT", 8, -6)
    chip.titleFs:SetPoint("TOPRIGHT", -8, -6)
    chip.titleFs:SetJustifyH("LEFT")
    chip.titleFs:SetWordWrap(false)

    chip.subFs = chip:CreateFontString(nil, "OVERLAY", Theme.fonts.small)
    chip.subFs:SetPoint("BOTTOMLEFT", 8, 6)
    chip.subFs:SetPoint("BOTTOMRIGHT", -8, 6)
    chip.subFs:SetJustifyH("LEFT")

    chip:SetScript("OnEnter", function(self)
      self._hovered = true
      paintInstChip(self)
    end)
    chip:SetScript("OnLeave", function(self)
      self._hovered = false
      paintInstChip(self)
    end)
    chip:SetScript("OnMouseDown", function(self)
      local id = self._instId
      if not id then return end
      self._selected = toggleInstance(id)
      paintInstChip(self)
      updatePickHeadCount()
      refreshSummary()
      maybeAutofillTitle()
    end)
    Theme:AddPaint(chip, function() paintInstChip(chip) end)
    return chip
  end

  local function syncInstanceSelection()
    local selected = {}
    for _, id in ipairs(p.state.instances) do selected[id] = true end
    for _, chip in ipairs(p.instChips) do
      if chip:IsShown() and chip._instId then
        local on = selected[chip._instId] and true or false
        if chip._selected ~= on then
          chip._selected = on
          paintInstChip(chip)
        end
      end
    end
    updatePickHeadCount()
    refreshSummary()
    maybeAutofillTitle()
  end

  local function rebuildInstanceGrid()
    for _, chip in ipairs(p.instChips) do
      chip:Hide()
    end
    if not categoryUsesPickGrid(p.state.category) then
      p.grid:Hide()
      -- 自定义：不显示挑选区提示，避免与「标题」行叠字
      pickHead:SetText("")
      pickHead:Hide()
      selectAll:Hide()
      clearAll:Hide()
      showAllRow:Hide()
      p.grid:SetContentHeight(1)
      refreshSummary()
      if p.layoutForm then p.layoutForm() end
      return
    end
    local list, filterSrc = visiblePicks(p.state.category, p.state.showAllPicks)
    lastFilterSrc = filterSrc or "level"
    local lv = playerLevel()
    local visibleIds = {}
    for _, d in ipairs(list) do visibleIds[d.id] = true end
    if not p.state.showAllPicks then
      local kept = {}
      for _, id in ipairs(p.state.instances) do
        if visibleIds[id] then kept[#kept + 1] = id end
      end
      p.state.instances = kept
    end

    updateShowAllLabel()
    pickHead:Show()
    if #list == 0 and not p.state.showAllPicks then
      pickHead:SetText(string.format(
        "适合 %d 级：暂无%s，可勾选显示全部",
        lv,
        pickKindLabel(p.state.category)
      ))
    else
      updatePickHeadCount()
    end
    selectAll:Show()
    clearAll:Show()
    showAllRow:Show()
    showAllRow:SetChecked(p.state.showAllPicks)
    p.grid:Show()

    local selected = {}
    for _, id in ipairs(p.state.instances) do selected[id] = true end

    for i, d in ipairs(list) do
      local chip = p.instChips[i]
      if not chip then
        chip = makeInstChip()
        p.instChips[i] = chip
      end
      local col = (i - 1) % C.CHIP_COLS
      local row = math.floor((i - 1) / C.CHIP_COLS)
      chip:ClearAllPoints()
      chip:SetPoint("TOPLEFT", 4 + col * (C.CHIP_W + C.CHIP_GAP_X), -(4 + row * (C.CHIP_H + C.CHIP_GAP_Y)))
      chip._instId = d.id
      chip._selected = selected[d.id] and true or false
      chip._hovered = false
      chip.titleFs:SetText(d.name or d.id)
      if d.size and d.level then
        chip.subFs:SetText(tostring(d.size) .. " · " .. tostring(d.level))
      else
        chip.subFs:SetText(d.level or "")
      end
      paintInstChip(chip)
      chip:Show()
    end
    local rows = math.max(1, math.ceil(math.max(#list, 1) / C.CHIP_COLS))
    if #list == 0 then rows = 1 end
    p.grid:SetContentHeight(math.max(1, rows * (C.CHIP_H + C.CHIP_GAP_Y) + 8))
    refreshSummary()
    maybeAutofillTitle()
    if p.layoutForm then p.layoutForm() end
  end

  local function setCategory(cat)
    local prev = p.state.category
    p.state.category = cat or "dungeon"
    for id, btn in pairs(p.catButtons) do
      btn:SetSelected(id == p.state.category)
    end
    if prev ~= p.state.category then
      p.state.instances = {}
      p.state.titleTouched = false
      p.state.showAllPicks = false
    end
    rebuildInstanceGrid()
    maybeAutofillTitle()
  end

  local function setScheduleMode(mode)
    p.state.scheduleMode = mode == "scheduled" and "scheduled" or "fill"
    for id, btn in pairs(p.modeButtons) do
      btn:SetSelected(id == p.state.scheduleMode)
    end
    local scheduled = p.state.scheduleMode == "scheduled"
    if scheduled then
      p.timeRow:Show()
      pickTop = -156
      gridTop = -180
    else
      p.timeRow:Hide()
      pickTop = -128
      gridTop = -152
    end
    p._gridTop = gridTop
    pickHead:ClearAllPoints()
    pickHead:SetPoint("TOPLEFT", 14, pickTop)
    selectAll:ClearAllPoints()
    selectAll:SetPoint("TOPRIGHT", -70, pickTop + 2)
    clearAll:ClearAllPoints()
    clearAll:SetPoint("LEFT", selectAll, "RIGHT", 6, 0)
    showAllRow:ClearAllPoints()
    showAllRow:SetPoint("RIGHT", selectAll, "LEFT", -10, 0)
    p.grid:ClearAllPoints()
    p.grid:SetPoint("TOPLEFT", 14, gridTop)
    p.grid:SetPoint("TOPRIGHT", -14, gridTop)
    if p.layoutForm then p.layoutForm() end
  end

  for id, btn in pairs(p.catButtons) do
    btn:SetScript("OnClick", function() setCategory(id) end)
  end
  for id, btn in pairs(p.modeButtons) do
    btn:SetScript("OnClick", function() setScheduleMode(id) end)
  end

  showAllRow:SetOnClick(function()
    p.state.showAllPicks = showAllRow:GetChecked() and true or false
    rebuildInstanceGrid()
  end)

  selectAll:SetScript("OnClick", function()
    local ids = {}
    for _, chip in ipairs(p.instChips) do
      if chip:IsShown() and chip._instId then
        ids[#ids + 1] = chip._instId
      end
    end
    p.state.instances = ids
    syncInstanceSelection()
  end)
  clearAll:SetScript("OnClick", function()
    p.state.instances = {}
    syncInstanceSelection()
  end)

  -- 标题 / 说明 / 名额（位置随副本网格显隐上移）
  local titleLb = Widgets:Text(p, "small", "标题", "muted")
  p.titleBox = Widgets:Input(p, 420, 22)
  -- 仅手改文字后锁死；选副本时自动填入地下城名作为默认标题
  p.titleBox:SetScript("OnTextChanged", function(self, user)
    if user then p.state.titleTouched = true end
  end)
  local descLb = Widgets:Text(p, "small", "说明", "muted")
  p.descBox = Widgets:Input(p, 420, 22)
  local slotsLb = Widgets:Text(p, "small", "名额", "muted")
  p.tankStep = Widgets:Stepper(p, "坦克", 110)
  p.tankStep:SetValue(1)
  p.healStep = Widgets:Stepper(p, "治疗", 110)
  p.healStep:SetValue(1)
  p.dpsStep = Widgets:Stepper(p, "伤害", 110)
  p.dpsStep:SetValue(3)

  local function layoutForm()
    local top = gridTop
    if categoryUsesPickGrid(p.state.category) then
      top = top - gridH - 12
    else
      -- 自定义等无挑选网格：标题落在原 pickHead 位置（提示已隐藏）
      top = pickTop
    end
    -- 标签与输入框左右错开，避免「标题」二字压进输入框
    local labelX, fieldX = 14, 56
    titleLb:ClearAllPoints()
    titleLb:SetPoint("TOPLEFT", labelX, top)
    p.titleBox:ClearAllPoints()
    p.titleBox:SetPoint("TOPLEFT", fieldX, top - 2)
    top = top - 32
    descLb:ClearAllPoints()
    descLb:SetPoint("TOPLEFT", labelX, top)
    p.descBox:ClearAllPoints()
    p.descBox:SetPoint("TOPLEFT", fieldX, top - 2)
    top = top - 40
    slotsLb:ClearAllPoints()
    slotsLb:SetPoint("TOPLEFT", labelX, top)
    p.tankStep:ClearAllPoints()
    p.tankStep:SetPoint("TOPLEFT", fieldX, top + 4)
    p.healStep:ClearAllPoints()
    p.healStep:SetPoint("LEFT", p.tankStep, "RIGHT", 12, 0)
    p.dpsStep:ClearAllPoints()
    p.dpsStep:SetPoint("LEFT", p.healStep, "RIGHT", 12, 0)
  end
  p.layoutForm = layoutForm

  Widgets:LinkTabOrder({
    p.monthBox, p.dayBox, p.hourBox, p.minBox, p.titleBox, p.descBox,
  })

  local tip = Widgets:Text(
    p,
    "small",
    "创建/保存后点屏幕中间「立即重载写入」，桌面才会同步。同一活动 ID 再次提交会更新。",
    "muted"
  )
  tip:SetPoint("BOTTOMLEFT", 14, 52)
  tip:SetPoint("BOTTOMRIGHT", -14, 52)
  tip:SetJustifyH("LEFT")

  local submit = Widgets:Button(p, "创建活动", 120, 32)
  submit:SetContained(true)
  submit:SetPoint("BOTTOMLEFT", 14, 14)
  p.submitBtn = submit
  submit:SetScript("OnClick", function()
    local function fail(msg)
      print("|cffff6666WGA|r " .. tostring(msg))
    end
    local ok, errMsg = pcall(function()
      if WGA.CheckGuildScope then WGA.CheckGuildScope() end
      local scopeKey = p.state.scopeKey
      if type(scopeKey) ~= "string" or scopeKey == "" then
        if p.state.guildName and p.state.guildName ~= "" then
          scopeKey = select(1, scopeForGuildName(p.state.guildName))
        end
      end
      if (not scopeKey or scopeKey == "") and not (WGA.GuildScopeReady and WGA.GuildScopeReady()) then
        fail("请选择公会，或先 /wga snapshot 载入公会信息")
        return
      end
      if not p.state.hostName or p.state.hostName == "" then
        fail("请选择主持角色")
        return
      end
      local starts = ""
      if p.state.scheduleMode == "scheduled" then
        starts = buildStartsAt(
          p.monthBox:GetText(),
          p.dayBox:GetText(),
          p.hourBox:GetText(),
          p.minBox:GetText()
        )
      end
      local instances = {}
      if categoryUsesPickGrid(p.state.category) then
        for _, id in ipairs(p.state.instances) do
          instances[#instances + 1] = id
        end
      end
      local fields = {
        title = p.titleBox:GetText(),
        description = p.descBox:GetText(),
        category = p.state.category,
        instances = instances,
        schedule_mode = p.state.scheduleMode,
        starts_at = starts,
        slots = {
          tank = p.tankStep:GetValue(),
          healer = p.healStep:GetValue(),
          dps = p.dpsStep:GetValue(),
        },
        scope_key = scopeKey,
        host_name = p.state.hostName,
        host_realm = p.state.hostRealm or "",
      }
      local entry, err
      if p.editId then
        entry, err = WGA.ActivityUpdate(p.editId, fields)
      else
        entry, err = WGA.ActivityCreate(fields)
      end
      if not entry then
        fail(err or (p.editId and "保存失败" or "创建失败"))
        return
      end
      -- 同步改本地 cache，列表立刻可见
      if p.editId and type(WGADB) == "table" and type(WGADB.activity_cache) == "table" then
        for _, a in ipairs(WGADB.activity_cache) do
          if type(a) == "table" and tostring(a.id) == tostring(p.editId) then
            a.title = fields.title
            a.description = fields.description
            a.category = fields.category
            a.instances = fields.instances
            a.schedule_mode = fields.schedule_mode
            a.starts_at = fields.starts_at ~= "" and fields.starts_at or a.starts_at
            a.slots = fields.slots
            break
          end
        end
      end
      if leaveActivityForm then
        leaveActivityForm(true)
      else
        WGA.ShowActivityList()
      end
      if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
      if WGA.RequestFlush then
        WGA.RequestFlush(p.editId and "编辑活动" or "本会活动")
      elseif WGA.FlushToDisk then
        WGA.FlushToDisk(p.editId and "编辑活动" or "本会活动")
      end
    end)
    if not ok then
      fail(errMsg)
    end
  end)

  local back = Widgets:Button(p, "返回", 80, 28)
  back:SetPoint("LEFT", submit, "RIGHT", 8, 0)
  back:SetScript("OnClick", function()
    if leaveActivityForm then
      leaveActivityForm(false)
    else
      WGA.ShowActivityList()
    end
  end)

  function p:ResetForm()
    self.editId = nil
    if self.headingFs then self.headingFs:SetText("创建本会活动") end
    setButtonLabel(self.submitBtn, "创建活动")
    self.state.category = "dungeon"
    self.state.scheduleMode = "fill"
    self.state.instances = {}
    self.state.titleTouched = false
    self.state.showAllPicks = false
    if self.showAllRow then self.showAllRow:SetChecked(false) end
    self.titleBox:SetText("")
    self.descBox:SetText("")
    self.tankStep:SetValue(1)
    self.healStep:SetValue(1)
    self.dpsStep:SetValue(3)
    local d = calendarNow()
    if d then
      self.monthBox:SetText(tostring(d.month or 1))
      self.dayBox:SetText(tostring(d.monthDay or 1))
    else
      self.monthBox:SetText("1")
      self.dayBox:SetText("1")
    end
    self.hourBox:SetText("20")
    self.minBox:SetText("00")
    if self.initCreateHostDefaults then
      self.initCreateHostDefaults()
    end
    setCategory("dungeon")
    setScheduleMode("fill")
  end

  function p:LoadFromActivity(row)
    if not row then
      self:ResetForm()
      return
    end
    self.editId = row.id
    if self.headingFs then self.headingFs:SetText("编辑本会活动") end
    setButtonLabel(self.submitBtn, "保存修改")
    local gname = row.guild_name
      or (row.host and row.host.guild_name)
      or (WGA.GetActivityViewGuild and WGA.GetActivityViewGuild())
      or (WGA.CurrentGuildName and WGA.CurrentGuildName())
    if gname and gname ~= "" then
      setCreateGuild(gname)
    elseif self.initCreateHostDefaults then
      self.initCreateHostDefaults()
    end
    if row.host and row.host.name then
      pickCreateHostChar(row.host.name, row.host.realm)
    end
    local cat = row.category or "dungeon"
    local mode = row.schedule_mode == "scheduled" and "scheduled" or "fill"
    local inst = {}
    if type(row.instances) == "table" then
      for _, id in ipairs(row.instances) do
        inst[#inst + 1] = id
      end
    end
    self.state.titleTouched = true
    self.state.showAllPicks = true
    if self.showAllRow then self.showAllRow:SetChecked(true) end
    self.state.instances = inst
    setCategory(cat)
    setScheduleMode(mode)
    self.titleBox:SetText(tostring(row.title or ""))
    self.descBox:SetText(tostring(row.description or ""))
    local slots = row.slots or {}
    self.tankStep:SetValue(tonumber(slots.tank) or 1)
    self.healStep:SetValue(tonumber(slots.healer) or 1)
    self.dpsStep:SetValue(tonumber(slots.dps) or 3)
    local t = parseStartsAt(row.starts_at)
    local d = calendarNow()
    if t then
      self.monthBox:SetText(tostring(t.month))
      self.dayBox:SetText(tostring(t.day))
      self.hourBox:SetText(tostring(t.hour))
      self.minBox:SetText(string.format("%02d", t.minute or 0))
    else
      self.monthBox:SetText(tostring(d and d.month or 1))
      self.dayBox:SetText(tostring(d and d.monthDay or 1))
      self.hourBox:SetText("20")
      self.minBox:SetText("00")
    end
    syncInstanceSelection()
  end

  function p:RebuildInstances()
    rebuildInstanceGrid()
    maybeAutofillTitle()
  end

  setCategory("dungeon")
  setScheduleMode("fill")
  local d = calendarNow()
  if d then
    p.monthBox:SetText(tostring(d.month or 1))
    p.dayBox:SetText(tostring(d.monthDay or 1))
  end
  p.hourBox:SetText("20")
  p.minBox:SetText("00")
  initCreateHostDefaults()

  createPanel = p
  layoutCreatePanel()
  return p
end

-- 与寻求组队一致：坦克 / 治疗 / 伤害
local function roleLabel(role)
  local r = tostring(role or ""):lower()
  if r == "tank" or role == "坦克" then return "坦克" end
  if r == "healer" or r == "heal" or role == "治疗" then return "治疗" end
  if r == "dps" or r == "damage" or role == "伤害" or role == "输出" then return "伤害" end
  if r == "host" or role == "主持" then return "主持" end
  if role == "backup" or role == "替补" then return "替补" end
  if role == "declined" or role == "不参加" then return "不参加" end
  return tostring(role or "")
end

local function normalizeSignupRole(role)
  local r = tostring(role or ""):match("^%s*(.-)%s*$") or ""
  local low = r:lower()
  if low == "tank" or r == "坦克" then return "tank" end
  if low == "healer" or low == "heal" or r == "治疗" then return "healer" end
  if low == "dps" or low == "damage" or r == "伤害" or r == "输出" then return "dps" end
  return "dps"
end

local function roleIdForIcon(role)
  local rid = normalizeRoleId(role)
  if rid == "tank" or rid == "healer" or rid == "dps" then return rid end
  return nil
end

-- Forever 优先 atlas（与寻求组队/SeekerLFG 一致）；勿把 SmallCircle 坐标套到 ROLES 大图上
C.ROLE_ATLAS_LARGE = {
  tank = "groupfinder-icon-role-large-tank",
  healer = "groupfinder-icon-role-large-heal",
  dps = "groupfinder-icon-role-large-dps",
}
C.ROLE_ATLAS_TINY = {
  tank = "roleicon-tiny-tank",
  healer = "roleicon-tiny-healer",
  dps = "roleicon-tiny-dps",
}
C.ROLE_BLIZZ = { tank = "TANK", healer = "HEALER", dps = "DAMAGER" }

local function atlasExists(name)
  if type(name) ~= "string" or name == "" then return false end
  if type(C_Texture) == "table" and C_Texture.GetAtlasInfo then
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
  end
  return false
end

--- 与系统 GetTexCoordsForRole 一致：256×256 / 67×67 格
local function roleSheetCoords(roleId)
  local blizz = C.ROLE_BLIZZ[roleId]
  if not blizz then return nil end
  if type(GetTexCoordsForRole) == "function" then
    local ok, l, r, t, b = pcall(GetTexCoordsForRole, blizz)
    if ok and type(l) == "number" and type(r) == "number" then
      return l, r, t, b
    end
  end
  local cell = 67 / 256
  if roleId == "tank" then
    return 0, cell, cell, cell * 2
  elseif roleId == "healer" then
    return cell, cell * 2, 0, cell
  end
  return cell, cell * 2, cell, cell * 2 -- dps
end

local function safeTexReset(tex)
  if not tex then return end
  if tex.SetVertexColor then pcall(tex.SetVertexColor, tex, 1, 1, 1, 1) end
  if tex.SetDesaturated then pcall(tex.SetDesaturated, tex, false) end
end

applyRoleIcon = function(tex, roleId)
  if not tex then return end
  roleId = normalizeRoleId(roleId) or roleId
  if not roleId or not C.ROLE_BLIZZ[roleId] then
    tex:Hide()
    return
  end
  tex:Show()
  safeTexReset(tex)
  if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
  -- Forever：优先寻求组队 atlas（与系统一致）
  if tex.SetAtlas then
    local large = C.ROLE_ATLAS_LARGE[roleId]
    if large and atlasExists(large) then
      local ok = pcall(tex.SetAtlas, tex, large)
      if ok then return end
    end
    local tiny = C.ROLE_ATLAS_TINY[roleId]
    if tiny and atlasExists(tiny) then
      local ok = pcall(tex.SetAtlas, tex, tiny)
      if ok then return end
    end
  end
  local l, r, t, b = roleSheetCoords(roleId)
  if l then
    tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-ROLES")
    tex:SetTexCoord(l, r, t, b)
    return
  end
  -- 小圆标兜底（PortraitRoles + SmallCircle）
  local blizz = C.ROLE_BLIZZ[roleId]
  if blizz and type(GetTexCoordsForRoleSmallCircle) == "function" then
    local ok, a, b2, c, d = pcall(GetTexCoordsForRoleSmallCircle, blizz)
    if ok and type(a) == "number" then
      tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
      tex:SetTexCoord(a, b2, c, d)
      return
    end
  end
  tex:Hide()
end

applyClassIcon = function(tex, className, classFile)
  if not tex then return end
  tex:Show()
  safeTexReset(tex)
  local file = classFileToken(classFile) or classFileToken(className)
  local coords = classIconCoords(file)
  if file and coords then
    tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    return
  end
  if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
  local color = nil
  if file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file] then
    color = RAID_CLASS_COLORS[file]
  end
  if color then
    tex:SetColorTexture(color.r or 0.5, color.g or 0.5, color.b or 0.5, 1)
  elseif Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(tex, "button")
  else
    tex:SetColorTexture(0.2, 0.25, 0.32, 1)
  end
end

local function formatIlvl(v)
  local n = tonumber(v)
  if not n then return nil end
  if math.floor(n) == n then return tostring(math.floor(n)) end
  return string.format("%.1f", n)
end

--- 右侧成员/审核行：职业图标 + 职责小图标
local function resolveRosterRoleId(m)
  if not m then return "dps" end
  local rid = roleIdForIcon(m.role)
  if rid then return rid end
  rid = roleIdForIcon(m.signup_role) or roleIdForIcon(m.preferred_role) or roleIdForIcon(m.host_role)
  if rid then return rid end
  -- 主持 / 候补 / 未知：仍显示职责图标（默认伤害）
  return "dps"
end

-- 职业 / 职责图标统一边长
C.MEMBER_ICON_SIZE = 22

local function ensureRosterRowIcons(line)
  if not line then return line end
  local sz = C.MEMBER_ICON_SIZE
  if not line.classTex then
    local classTex = line:CreateTexture(nil, "ARTWORK")
    classTex:SetSize(sz, sz)
    classTex:SetPoint("LEFT", 8, 0)
    line.classTex = classTex
  else
    line.classTex:SetSize(sz, sz)
    line.classTex:ClearAllPoints()
    line.classTex:SetPoint("LEFT", 8, 0)
  end
  if not line.roleTex then
    local roleTex = line:CreateTexture(nil, "ARTWORK")
    roleTex:SetSize(sz, sz)
    roleTex:SetPoint("LEFT", line.classTex, "RIGHT", 4, 0)
    if roleTex.SetDrawLayer then roleTex:SetDrawLayer("ARTWORK", 1) end
    line.roleTex = roleTex
  else
    line.roleTex:SetSize(sz, sz)
    line.roleTex:ClearAllPoints()
    line.roleTex:SetPoint("LEFT", line.classTex, "RIGHT", 4, 0)
  end
  if not line.crown then
    local crown = line:CreateTexture(nil, "OVERLAY")
    crown:SetSize(12, 12)
    crown:SetPoint("TOPLEFT", line.classTex, "TOPLEFT", -3, 3)
    crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    if crown.SetDrawLayer then crown:SetDrawLayer("OVERLAY", 6) end
    crown:Hide()
    line.crown = crown
  end
  local textLeft = 8 + sz + 4 + sz + 8
  if line.title then
    line.title:ClearAllPoints()
    line.title:SetPoint("TOPLEFT", textLeft, -5)
    line.title:SetPoint("TOPRIGHT", -8, -5)
  end
  if line.sub then
    line.sub:ClearAllPoints()
    line.sub:SetPoint("BOTTOMLEFT", textLeft, 5)
    line.sub:SetPoint("BOTTOMRIGHT", -8, 5)
  end
  return line
end

local function paintRosterRowIcons(line, m)
  if not line or not m then return end
  ensureRosterRowIcons(line)
  applyClassIcon(line.classTex, m.class, m.class_file)
  applyRoleIcon(line.roleTex, resolveRosterRoleId(m))
  if line.crown then
    if m.isHost then line.crown:Show() else line.crown:Hide() end
  end
end

-- 成员底色工具集中到一表，避免主 chunk 局部变量突破 WoW 200 上限
-- 色值统一来自 Theme（每个皮肤一套），这里只按成员状态选角色名
local MemberPaint = {}

function MemberPaint.bg(kind)
  local role = "memberSignedOnly"
  if kind == "signed_party" then
    role = "memberSignedParty" -- 绿：已报名且在当前队伍
  elseif kind == "party_only" then
    role = "memberPartyOnly" -- 蓝：在队伍但未报名本活动
  end
  local c = Theme and Theme:Color(role)
  return c or { 0.16, 0.20, 0.26, 0.92 }
end

function MemberPaint.kind(m)
  if not m then return "signed_only" end
  if m.partyOnly or (m.inParty and m.partyOnly) then
    return "party_only"
  end
  if m.inParty then
    return "signed_party"
  end
  return "signed_only"
end

function MemberPaint.rowBg(line, m, hovered)
  if not line then return end
  local kind = MemberPaint.kind(m)
  line._memberKind = kind
  local c = MemberPaint.bg(kind)
  local r, g, b, a = c[1], c[2], c[3], c[4] or 1
  if hovered then
    -- 暗色提亮 / 浅色压暗：按底色亮度选方向，两种皮肤都有悬停反馈
    local darker = (r + g + b) / 3 > 0.6
    local mul = darker and 0.94 or 1.12
    r = math.min(1, math.max(0, r * mul))
    g = math.min(1, math.max(0, g * mul))
    b = math.min(1, math.max(0, b * mul))
  end
  if line.SetBackdropColor then
    line:SetBackdropColor(r, g, b, a)
    local border = Theme and Theme:Color("border")
    if border and line.SetBackdropBorderColor then
      line:SetBackdropBorderColor(border[1], border[2], border[3], 1)
    end
  end
end

function MemberPaint.wireRowHover(line)
  if not line or line._kindHoverWired then return end
  line._kindHoverWired = true
  line:HookScript("OnEnter", function(self)
    MemberPaint.rowBg(self, self._m, true)
  end)
  line:HookScript("OnLeave", function(self)
    MemberPaint.rowBg(self, self._m, false)
  end)
end

function MemberPaint.slotBg(slot, m)
  if not slot then return end
  if not slot.slotBg then
    local bg = slot:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    slot.slotBg = bg
  end
  local c = MemberPaint.bg(MemberPaint.kind(m))
  slot.slotBg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  slot.slotBg:Show()
end

local function layoutListMemberSlot(slot)
  if not slot then return end
  local sz = C.MEMBER_ICON_SIZE
  -- 加宽单行：等级 · 装等完整显示，不换行
  slot:SetSize(72, 52)
  if slot.classTex then
    slot.classTex:SetSize(sz, sz)
    slot.classTex:ClearAllPoints()
    slot.classTex:SetPoint("TOP", -((sz + 2) / 2), -2)
  end
  if slot.roleTex then
    slot.roleTex:SetSize(sz, sz)
    slot.roleTex:ClearAllPoints()
    slot.roleTex:SetPoint("TOP", ((sz + 2) / 2), -2)
  end
  if slot.crown then
    slot.crown:SetSize(11, 11)
    slot.crown:ClearAllPoints()
    slot.crown:SetPoint("TOPLEFT", slot.classTex or slot, "TOPLEFT", -3, 3)
  end
  if slot.metaFs then
    slot.metaFs:ClearAllPoints()
    slot.metaFs:SetPoint("TOP", slot, "TOP", 0, -(sz + 4))
    slot.metaFs:SetWidth(72)
    slot.metaFs:SetJustifyH("CENTER")
    if slot.metaFs.SetWordWrap then slot.metaFs:SetWordWrap(false) end
  end
  if slot.levelFs then slot.levelFs:Hide() end
  if slot.ilvlFs then slot.ilvlFs:Hide() end
end

local function ensureListMemberIcons(rowBtn)
  if rowBtn.memberIcons then
    for _, slot in ipairs(rowBtn.memberIcons) do
      layoutListMemberSlot(slot)
    end
    return rowBtn.memberIcons
  end
  rowBtn.memberIcons = {}
  for i = 1, C.MAX_LIST_MEMBER_ICONS do
    -- Button：可点击进角色详情，且不触发整行选中
    local slot = CreateFrame("Button", nil, rowBtn)
    slot:EnableMouse(true)
    slot:RegisterForClicks("LeftButtonUp")
    slot:SetFrameLevel((rowBtn:GetFrameLevel() or 1) + 8)
    slot:SetScript("OnClick", function(self)
      local m = self._member
      if not m or not m.name then return end
      openActivityCharacter(m.name, m.realm, {
        class = m.class,
        class_file = m.class_file,
        level = m.level,
        item_level = m.item_level,
        role = m.role,
      })
    end)
    slot:SetScript("OnEnter", function(self)
      local m = self._member
      if not m or not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(tostring(m.name), 1, 1, 1)
      local bits = {}
      if m.class and m.class ~= "" then bits[#bits + 1] = tostring(m.class) end
      local rid = resolveRosterRoleId(m)
      if rid then bits[#bits + 1] = roleLabel(rid) end
      if tonumber(m.level) then bits[#bits + 1] = "Lv" .. tostring(math.floor(tonumber(m.level))) end
      local il = formatIlvl(m.item_level)
      if il then bits[#bits + 1] = "装等" .. il end
      local kind = MemberPaint.kind(m)
      if kind == "signed_party" then
        bits[#bits + 1] = "已报名 · 在队伍中"
      elseif kind == "party_only" then
        bits[#bits + 1] = "在队伍中 · 未报名"
      else
        bits[#bits + 1] = "已报名 · 未入组"
      end
      if #bits > 0 then GameTooltip:AddLine(table.concat(bits, " · "), 0.75, 0.8, 0.85) end
      GameTooltip:AddLine("点击查看角色", 0.55, 0.85, 0.7)
      GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    slot.classTex = slot:CreateTexture(nil, "ARTWORK")
    slot.roleTex = slot:CreateTexture(nil, "OVERLAY")
    if slot.roleTex.SetDrawLayer then slot.roleTex:SetDrawLayer("OVERLAY", 7) end
    local crown = slot:CreateTexture(nil, "OVERLAY")
    crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    crown:Hide()
    slot.crown = crown
    slot.metaFs = Widgets:Text(slot, "small", "", "muted")
    layoutListMemberSlot(slot)
    rowBtn.memberIcons[i] = slot
  end
  rowBtn.memberMore = Widgets:Text(rowBtn, "small", "", "muted")
  rowBtn.memberMore:Hide()
  return rowBtn.memberIcons
end

doSignupForRow = function(row, rowBtn)
  if not canSignupActivity(row) then
    print("|cffff6666WGA|r 请选择已同步的本会活动后再报名")
    return
  end
  local role = normalizeSignupRole(listSignupRole or "dps")
  local entry, err = WGA.ActivitySignup(row.id, role, "signed", "")
  if not entry then
    print("|cffff6666WGA|r " .. tostring(err))
    return
  end
  row.my_signup = { status = "signed", role = role }
  if type(WGADB) == "table" and type(WGADB.activity_cache) == "table" then
    for _, a in ipairs(WGADB.activity_cache) do
      if type(a) == "table" and tostring(a.id) == tostring(row.id) then
        a.my_signup = row.my_signup
        break
      end
    end
  end
  if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
  print("|cff33ff99WGA|r 已报名（" .. roleLabel(role) .. "）· 右键「报·x」可切换职责")
  if WGA.RequestFlush then
    WGA.RequestFlush("活动报名")
  elseif WGA.FlushToDisk then
    WGA.FlushToDisk("活动报名")
  end
end

doMessageForRow = function(row)
  if not row then
    print("|cffff6666WGA|r 请先选择活动")
    return
  end
  local target = row.host and tostring(row.host.name or "") or ""
  if target == "" then
    print("|cffff6666WGA|r 没有可联系的角色（活动需有主持人）")
    return
  end
  local title = tostring(row.title or "活动")
  local when = tostring(row.starts_at or (row.schedule_mode == "fill" and "组满即开" or ""))
  local msg = string.format(
    "[WGA] 你好，想了解活动「%s」%s",
    title,
    when ~= "" and ("（" .. when .. "）") or ""
  )
  if type(SendChatMessage) ~= "function" then
    print("|cffff6666WGA|r 当前客户端无法发密语")
    return
  end
  local ok, err = pcall(SendChatMessage, msg, "WHISPER", nil, target)
  if not ok then
    print("|cffff6666WGA|r 发消息失败：" .. tostring(err))
    return
  end
  print("|cff33ff99WGA|r 已密语 → " .. target)
end

local function reserveRowText(rowBtn, reserve)
  if rowBtn.title then
    rowBtn.title:ClearAllPoints()
    rowBtn.title:SetPoint("TOPLEFT", 12, -5)
    rowBtn.title:SetPoint("TOPRIGHT", -reserve, -5)
  end
  if rowBtn.sub then
    rowBtn.sub:ClearAllPoints()
    rowBtn.sub:SetPoint("BOTTOMLEFT", 12, 5)
    rowBtn.sub:SetPoint("BOTTOMRIGHT", -reserve, 5)
  end
end

local function paintListMemberIcons(rowBtn, row)
  local icons = ensureListMemberIcons(rowBtn)
  local members = listMembersForActivityRow(row)
  local slotW, gap = 72, 8
  local total = #members
  local showN = math.min(total, C.MAX_LIST_MEMBER_ICONS)
  -- 右侧：进入箭头贴图 + 报名 / 发消息 / 编辑（从右往左排）
  local x = 8
  if not rowBtn.enterArrow then
    local tex = rowBtn:CreateTexture(nil, "ARTWORK")
    tex:SetSize(14, 14)
    tex:SetTexture("Interface\\AddOns\\WGA\\Media\\chevron-right")
    rowBtn.enterArrow = tex
  end
  -- 每次画行时按当前皮肤重取颜色，切换皮肤后不会残留旧色调
  do
    local muted = Theme:Color("muted")
    if muted and rowBtn.enterArrow.SetVertexColor then
      rowBtn.enterArrow:SetVertexColor(muted[1], muted[2], muted[3], 0.95)
    end
  end
  rowBtn.enterArrow:ClearAllPoints()
  rowBtn.enterArrow:SetPoint("RIGHT", rowBtn, "RIGHT", -x, 0)
  rowBtn.enterArrow:Show()
  x = x + 20
  if rowBtn.removeBtn then
    if canRemoveActivity(row) then
      rowBtn.removeBtn:ClearAllPoints()
      rowBtn.removeBtn:SetPoint("RIGHT", rowBtn, "RIGHT", -x, 0)
      rowBtn.removeBtn:Show()
      x = x + 56
    else
      rowBtn.removeBtn:Hide()
    end
  end
  if rowBtn.editBtn then
    if canEditActivity(row) then
      rowBtn.editBtn:ClearAllPoints()
      rowBtn.editBtn:SetPoint("RIGHT", rowBtn, "RIGHT", -x, 0)
      rowBtn.editBtn:Show()
      x = x + 56
    else
      rowBtn.editBtn:Hide()
    end
  end
  if rowBtn.msgBtn then
    if canMessageActivity(row) then
      rowBtn.msgBtn:ClearAllPoints()
      rowBtn.msgBtn:SetPoint("RIGHT", rowBtn, "RIGHT", -x, 0)
      rowBtn.msgBtn:Show()
      x = x + 64
    else
      rowBtn.msgBtn:Hide()
    end
  end
  if rowBtn.signBtn then
    if canSignupActivity(row) then
      refreshRowSignLabel(rowBtn.signBtn)
      rowBtn.signBtn:ClearAllPoints()
      rowBtn.signBtn:SetPoint("RIGHT", rowBtn, "RIGHT", -x, 0)
      rowBtn.signBtn:Show()
      x = x + 56
    else
      rowBtn.signBtn:Hide()
    end
  end
  local rightPad = x
  -- 队伍人数超过 5：与「寻求组队」一致，改为坦/疗/伤数量汇总
  if total > 5 and WGA.MemberPaint and WGA.MemberPaint.paintRowMembers then
    for i = 1, C.MAX_LIST_MEMBER_ICONS do
      icons[i]._member = nil
      icons[i]:Hide()
    end
    if rowBtn.memberMore then rowBtn.memberMore:Hide() end
    local host = rowBtn.memberSummaryHost
    if not host then
      host = CreateFrame("Frame", nil, rowBtn)
      host:SetAllPoints(rowBtn)
      host:SetFrameLevel((rowBtn:GetFrameLevel() or 1) + 8)
      host:EnableMouse(false)
      rowBtn.memberSummaryHost = host
    end
    host:Show()
    local summaryPad = WGA.MemberPaint.paintRowMembers(host, members, rightPad, { alignTop = true })
    reserveRowText(rowBtn, summaryPad or rightPad)
    return
  end
  if rowBtn.memberSummaryHost then rowBtn.memberSummaryHost:Hide() end
  for i = 1, C.MAX_LIST_MEMBER_ICONS do
    local slot = icons[i]
    if i <= showN then
      local m = members[i]
      slot._member = m
      slot:ClearAllPoints()
      slot:SetPoint("RIGHT", rowBtn, "RIGHT", -rightPad - (showN - i) * (slotW + gap), 1)
      layoutListMemberSlot(slot)
      MemberPaint.slotBg(slot, m)
      applyClassIcon(slot.classTex, m.class, m.class_file)
      local rid = resolveRosterRoleId(m)
      if rid and C.ROLE_BLIZZ[rid] then
        applyRoleIcon(slot.roleTex, rid)
        slot.roleTex:Show()
      else
        slot.roleTex:Hide()
      end
      if m.isHost and slot.crown then
        slot.crown:Show()
      elseif slot.crown then
        slot.crown:Hide()
      end
      if slot.partyMark then slot.partyMark:Hide() end
      if not slot.metaFs then
        slot.metaFs = Widgets:Text(slot, "small", "", "muted")
      end
      layoutListMemberSlot(slot)
      local lv = tonumber(m.level)
      local il = formatIlvl(m.item_level)
      local bits = {}
      if lv then bits[#bits + 1] = tostring(math.floor(lv)) end
      if il then bits[#bits + 1] = il end
      if slot.metaFs then
        if #bits > 0 then
          slot.metaFs:SetText(table.concat(bits, " | "))
          slot.metaFs:Show()
        else
          slot.metaFs:SetText("")
          slot.metaFs:Hide()
        end
      end
      if slot.levelFs then slot.levelFs:Hide() end
      if slot.ilvlFs then slot.ilvlFs:Hide() end
      slot:Show()
    else
      slot._member = nil
      slot:Hide()
    end
  end
  if rowBtn.memberMore then
    if total > C.MAX_LIST_MEMBER_ICONS then
      rowBtn.memberMore:ClearAllPoints()
      rowBtn.memberMore:SetPoint("RIGHT", icons[1], "LEFT", -4, 0)
      rowBtn.memberMore:SetText("+" .. tostring(total - C.MAX_LIST_MEMBER_ICONS))
      rowBtn.memberMore:Show()
    else
      rowBtn.memberMore:Hide()
    end
  end
  reserveRowText(rowBtn, rightPad + showN * (slotW + gap) + 8)
end

local function sameCharName(a, b)
  a, b = bareName(a):lower(), bareName(b):lower()
  return a ~= "" and a == b
end

--- 将队友一键列入活动：本人则正式报名；他人则本地列入并密语邀请
function MemberPaint.addToActivity(row, m)
  if not row or not m or type(m.name) ~= "string" or m.name == "" then
    return nil, "无效角色"
  end
  if not row.id then return nil, "无效活动" end
  local role = blizzRoleToId(m.role) or resolveRosterRoleId(m) or "dps"
  local playerName = nil
  if type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    if ok then playerName = n end
  end
  if playerName and sameCharName(m.name, playerName) then
    return WGA.ActivitySignup(row.id, role, "signed", "")
  end
  row.signups = type(row.signups) == "table" and row.signups or {}
  for _, s in ipairs(row.signups) do
    if type(s) == "table" then
      local nm = s.character_name or s.name or s.display_name
      if nm and sameCharName(nm, m.name) then
        local st = tostring(s.status or "")
        if st == "signed" or st == "checked_in" then
          return nil, "已在活动中"
        end
      end
    end
  end
  row.signups[#row.signups + 1] = {
    id = "party-add:" .. bareName(m.name):lower(),
    user_id = "party-local",
    character_name = m.name,
    character_class = m.class or "",
    character_class_file = m.class_file or "",
    character_level = m.level,
    character_item_level = m.item_level,
    character_realm = m.realm or "",
    role = role,
    status = "signed",
    note = "队伍添加（待本人确认报名）",
  }
  if type(WGADB) == "table" and type(WGADB.activity_cache) == "table" then
    for _, a in ipairs(WGADB.activity_cache) do
      if type(a) == "table" and tostring(a.id) == tostring(row.id) then
        a.signups = row.signups
        break
      end
    end
    if WGA.ActivityPersistJson then WGA.ActivityPersistJson() end
  end
  if type(SendChatMessage) == "function" then
    local msg = string.format(
      "[WGA] 主持人邀请你报名「%s」（%s）。请打开 WGA → 活动 → 报名确认。",
      tostring(row.title or "活动"),
      roleLabel(role)
    )
    pcall(SendChatMessage, msg, "WHISPER", nil, m.name)
  end
  return true
end

local function collectActivityChars(row)
  local list, seen = {}, {}
  local function add(name, realm, role, class, spec, extra, isHost, level, itemLevel)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    if name == "" then return end
    local key = bareName(name):lower()
    local loc = lookupLocalCharMeta(name)
    if loc then
      if (not class or class == "") then class = loc.class end
      if (not spec or spec == "") then spec = loc.spec end
      if level == nil then level = loc.level end
      if itemLevel == nil then itemLevel = loc.item_level end
    end
    role = role or ""
    local rl = tostring(role):lower()
    if rl == "damager" or rl == "damage" then role = "dps" end
    if seen[key] then
      local prev = seen[key]
      if (prev.role == "host" or prev.role == "") and role ~= "" and role ~= "host" then
        prev.role = role
      end
      if isHost then prev.isHost = true end
      if (not prev.class or prev.class == "") and class then prev.class = class end
      if (not prev.spec or prev.spec == "") and spec then prev.spec = spec end
      if prev.level == nil and level ~= nil then prev.level = level end
      if prev.item_level == nil and itemLevel ~= nil then prev.item_level = itemLevel end
      if extra and extra ~= "" and extra ~= roleLabel(prev.role) then
        prev.extra = extra
      end
      return
    end
    local item = {
      name = name,
      realm = realm or "",
      role = role,
      class = class or "",
      spec = spec or "",
      level = level,
      item_level = itemLevel,
      extra = extra or "",
      isHost = isHost and true or false,
    }
    seen[key] = item
    list[#list + 1] = item
  end
  if type(row) ~= "table" then return list end
  local playerName = nil
  if type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    if ok then playerName = n end
  end

  local myRole = nil
  if type(row.my_signup) == "table" and row.my_signup.role and row.my_signup.role ~= "" then
    myRole = normalizeSignupRole(row.my_signup.role)
  end

  if type(row.host) == "table" and row.host.name then
    local hostRole = "host"
    if playerName and sameCharName(row.host.name, playerName) and myRole then
      hostRole = myRole
    end
    add(
      row.host.name, row.host.realm, hostRole, row.host.class, row.host.spec, "", true,
      row.host.level, row.host.item_level
    )
  end
  if type(row.signups) == "table" then
    for _, s in ipairs(row.signups) do
      if type(s) == "table" then
        local nm = s.character_name or s.display_name or s.name
        local st = tostring(s.status or "")
        local note = s.checked_in_at and "已确认" or ""
        local role = s.role
        local rl = tostring(role or ""):lower()
        if rl == "damager" or rl == "damage" then role = "dps" end
        if (not role or role == "") and (st == "signed" or st == "checked_in") then
          role = "dps"
        end
        if st == "backup" and (not role or role == "") then role = "backup" end
        if st == "declined" then role = "declined" end
        add(
          nm, s.realm or s.character_realm, role, s.class or s.character_class, s.spec or s.character_spec, note, false,
          s.character_level or s.level, s.character_item_level or s.item_level
        )
      end
    end
  end
  if myRole and playerName then
    local key = bareName(playerName):lower()
    if not seen[key] then
      local loc = lookupLocalCharMeta(playerName)
      add(
        playerName, "", myRole,
        loc and loc.class or nil, loc and loc.spec or nil, "", false,
        loc and loc.level or nil, loc and loc.item_level or nil
      )
    elseif seen[key].role == "host" or seen[key].role == "" then
      seen[key].role = myRole
    end
  end
  return list
end

C.DETAIL_LEFT_W = 280
C.DETAIL_RIGHT_W = 280
C.DETAIL_CHAT_MAX_LINES = 80

local function paintSoftRowBg(frame, colorName)
  if not frame then return end
  local bg = frame._softBg
  if not bg then
    bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    frame._softBg = bg
  end
  local c = Theme and Theme:Color(colorName or "panelSoft")
  frame._softBgRole = colorName or "panelSoft"
  if c then bg:SetColorTexture(c[1], c[2], c[3], c[4] or 0.98) end
end

local function makeFilterRow(parent, labelText, height, bgName)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(height or 28)
  paintSoftRowBg(row, bgName or "panelSoft")
  Theme:AddPaint(row, function() paintSoftRowBg(row, row._softBgRole) end)
  local lab = Widgets:Text(row, "small", labelText or "", "muted")
  lab:SetPoint("LEFT", 6, 0)
  -- 两个汉字约需 28–32，过窄会竖排换行
  lab:SetWidth(34)
  lab:SetJustifyH("LEFT")
  if lab.SetWordWrap then lab:SetWordWrap(false) end
  if lab.SetNonSpaceWrap then lab:SetNonSpaceWrap(false) end
  row.label = lab
  row.contentPad = 42
  return row
end

local function statusLabelOf(row)
  local stLabel = tostring(row and row.status or "?")
  if stLabel == "open" then return "报名中" end
  if stLabel == "draft" then return "草稿" end
  if stLabel == "locked" then return "已锁定" end
  if stLabel == "done" then return "已结束" end
  if stLabel == "cancelled" then return "已取消" end
  if stLabel == "pending" then return "待上传" end
  return stLabel
end

local function refreshDetailChat(p)
  if not p or not p.chatList then return end
  for _, line in ipairs(p.chatLines or {}) do line:Hide() end
  p.chatLines = p.chatLines or {}
  local ch = p._chatChannel
  local hist = (ch and WGA.GetChannelHistory and WGA.GetChannelHistory(ch)) or {}
  if #hist == 0 then
    if p.chatEmpty then
      p.chatEmpty:SetText(ch and ("频道「" .. ch .. "」暂无消息\n加入后可在此聊天") or "未选择频道")
      p.chatEmpty:Show()
    end
    p.chatList:SetContentHeight(40)
    return
  end
  if p.chatEmpty then p.chatEmpty:Hide() end
  local listW = 360
  if p.chatList.SyncChildWidth then
    listW = p.chatList:SyncChildWidth()
  elseif p.chatList.GetWidth then
    listW = math.max(40, (p.chatList:GetWidth() or 360) - 8)
    if p.chatList.child then p.chatList.child:SetWidth(listW) end
  elseif p.chatList.child and p.chatList.child.GetWidth then
    listW = p.chatList.child:GetWidth() or 360
  end
  local textW = math.max(40, listW - 8)
  local start = math.max(1, #hist - C.DETAIL_CHAT_MAX_LINES + 1)
  local yi = 0
  local y = 0
  for i = start, #hist do
    yi = yi + 1
    local e = hist[i]
    local line = p.chatLines[yi]
    if not line then
      line = CreateFrame("Frame", nil, p.chatList.child)
      line.msg = line:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
      line.msg:SetJustifyH("LEFT")
      line.msg:SetJustifyV("TOP")
      if line.msg.SetWordWrap then line.msg:SetWordWrap(true) end
      if line.msg.SetNonSpaceWrap then line.msg:SetNonSpaceWrap(true) end
      if WGA.BindChatHyperlinks then WGA.BindChatHyperlinks(line) end
      p.chatLines[yi] = line
    elseif not line.msg then
      if line.author then line.author:Hide() end
      if line.body then line.body:Hide() end
      line.msg = line:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
      line.msg:SetJustifyH("LEFT")
      line.msg:SetJustifyV("TOP")
      if line.msg.SetWordWrap then line.msg:SetWordWrap(true) end
      if line.msg.SetNonSpaceWrap then line.msg:SetNonSpaceWrap(true) end
      if WGA.BindChatHyperlinks then WGA.BindChatHyperlinks(line) end
    end
    line:SetWidth(listW)
    line.msg:ClearAllPoints()
    line.msg:SetPoint("TOPLEFT", 4, -2)
    line.msg:SetWidth(textW)
    local who = tostring(e.author or "?")
    local formatted = (WGA.FormatChatLine and WGA.FormatChatLine(who, e.text, e.class_file))
      or string.format("[%s]: %s", who, tostring(e.text or ""))
    line.msg:SetText(formatted)
    local bodyH = 14
    if line.msg.GetStringHeight then
      bodyH = math.max(14, line.msg:GetStringHeight() or 14)
    end
    local h = math.max(18, bodyH + 6)
    line:SetHeight(h)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -y)
    line:Show()
    y = y + h + 2
  end
  for i = yi + 1, #p.chatLines do
    p.chatLines[i]:Hide()
  end
  p.chatList:SetContentHeight(math.max(40, y))
  if p.chatList.scroll and p.chatList.scroll.SetVerticalScroll then
    local max = p.chatList.scroll:GetVerticalScrollRange() or 0
    p.chatList.scroll:SetVerticalScroll(max)
  end
end

local function refreshDetailChannels(p)
  if not p or not p.channelList then return end
  for _, line in ipairs(p.channelLines or {}) do line:Hide() end
  p.channelLines = p.channelLines or {}
  local list = (WGA.ListChatChannels and WGA.ListChatChannels()) or {}
  local actName = p._activityChannel
  local listW = (p.channelList.child and p.channelList.child:GetWidth()) or 180

  -- 本活动频道置顶（即使尚未加入）
  local rows = {}
  if actName and actName ~= "" then
    local joined = WGA.IsInChatChannel and select(1, WGA.IsInChatChannel(actName))
    rows[#rows + 1] = {
      name = actName,
      is_activity = true,
      joined = joined and true or false,
      is_wga = true,
    }
  end
  local seen = {}
  if actName then seen[string.lower(actName)] = true end
  for _, ch in ipairs(list) do
    local k = string.lower(tostring(ch.name or ""))
    if k ~= "" and not seen[k] then
      seen[k] = true
      rows[#rows + 1] = {
        name = ch.name,
        id = ch.id,
        is_activity = false,
        joined = true,
        is_wga = ch.is_wga and true or false,
      }
    elseif k ~= "" and seen[k] and actName and k == string.lower(actName) then
      rows[1].joined = true
      rows[1].id = ch.id
    end
  end

  if #rows == 0 then
    if p.channelEmpty then
      p.channelEmpty:SetText("尚无频道\n打开活动后可加入活动频道")
      p.channelEmpty:Show()
    end
    p.channelList:SetContentHeight(40)
    return
  end
  if p.channelEmpty then p.channelEmpty:Hide() end

  for i, ch in ipairs(rows) do
    local line = p.channelLines[i]
    if not line then
      line = Widgets:Row(p.channelList.child, listW, 48)
      line:SetScript("OnClick", function(self)
        if not self._ch then return end
        local parent = detailPanel
        if not parent then return end
        parent._chatChannel = self._ch.name
        if WGA.SetActivityListenChannel then
          WGA.SetActivityListenChannel(self._ch.name)
        end
        if parent.chatTitle then
          parent.chatTitle:SetText("聊天 · " .. tostring(self._ch.name))
        end
        refreshDetailChat(parent)
        refreshDetailChannels(parent)
      end)
      local joinBtn = Widgets:Button(line, "加入", 44, 20)
      joinBtn:SetPoint("BOTTOMRIGHT", -6, 4)
      joinBtn:SetScript("OnClick", function(self)
        local row = self:GetParent()
        local c = row and row._ch
        if not c or not c.name then return end
        local ok, reason = WGA.JoinChatChannel(c.name)
        if ok then
          print("|cff33ff99WGA|r 已加入频道：" .. c.name)
          local parent = detailPanel
          if parent then
            parent._chatChannel = c.name
            if WGA.SetActivityListenChannel then WGA.SetActivityListenChannel(c.name) end
            if parent.chatTitle then parent.chatTitle:SetText("聊天 · " .. c.name) end
            refreshDetailChannels(parent)
            refreshDetailChat(parent)
          end
        else
          print("|cffff6666WGA|r 加入失败（" .. tostring(reason) .. "）。频道位可能已满，请先退出其它频道。")
          refreshDetailChannels(detailPanel)
        end
      end)
      line.joinBtn = joinBtn
      local leaveBtn = Widgets:Button(line, "退出", 44, 20)
      leaveBtn:SetPoint("BOTTOMRIGHT", -6, 4)
      leaveBtn:SetScript("OnClick", function(self)
        local row = self:GetParent()
        local c = row and row._ch
        if not c or not c.name then return end
        local parent = detailPanel
        local ok = WGA.LeaveChatChannel(c.name)
        if ok then
          print("|cff33ff99WGA|r 已退出频道：" .. c.name)
        else
          print("|cffff6666WGA|r 退出失败：" .. tostring(c.name))
        end
        -- 立刻刷新；再延迟一次以跟上客户端频道列表
        if parent then refreshDetailChannels(parent) end
        if C_Timer and C_Timer.After then
          C_Timer.After(0.35, function()
            if detailPanel and detailPanel:IsShown() then
              refreshDetailChannels(detailPanel)
            end
          end)
        end
      end)
      line.leaveBtn = leaveBtn
      p.channelLines[i] = line
    end
    line._ch = ch
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 52))
    line:SetWidth(listW)
    local title = tostring(ch.name)
    if ch.is_activity then title = "本活动 · " .. title end
    line.title:SetText(title)
    local bits = {}
    if ch.joined then bits[#bits + 1] = "已加入" else bits[#bits + 1] = "未加入" end
    if ch.is_wga and not ch.is_activity then bits[#bits + 1] = "WGA" end
    line.sub:SetText(table.concat(bits, " · "))
    local selected = p._chatChannel and string.lower(p._chatChannel) == string.lower(ch.name)
    if line.SetSelected then line:SetSelected(selected) end
    if ch.joined then
      line.joinBtn:Hide()
      line.leaveBtn:Show()
    else
      line.leaveBtn:Hide()
      line.joinBtn:Show()
    end
    line:Show()
  end
  for i = #rows + 1, #p.channelLines do
    p.channelLines[i]:Hide()
  end
  p.channelList:SetContentHeight(math.max(48, #rows * 52))
end

local function collectApplicantChars(row)
  local list = {}
  if type(row) ~= "table" or type(row.signups) ~= "table" then return list end
  local seen = {}
  for _, s in ipairs(row.signups) do
    if type(s) == "table" then
      local st = tostring(s.status or "")
      -- 候补/待审视为申请；未通过的报名
      if st == "backup" or st == "pending" or st == "applied" or st == "waitlist" then
        local nm = s.character_name or s.display_name or s.name
        if type(nm) == "string" and nm ~= "" then
          local key = bareName(nm):lower()
          if not seen[key] then
            seen[key] = true
            local loc = lookupLocalCharMeta(nm)
            local class = s.class or s.character_class or (loc and loc.class) or ""
            local level = s.character_level or s.level or (loc and loc.level)
            local ilvl = s.character_item_level or s.item_level or (loc and loc.item_level)
            local rid = normalizeRoleId(s.role)
            if not rid or rid == "host" or rid == "backup" then rid = "dps" end
            list[#list + 1] = {
              name = nm,
              realm = s.realm or s.character_realm or (loc and loc.realm) or "",
              class = class,
              class_file = classFileToken(class) or s.character_class_file or s.class_file or "",
              spec = s.spec or s.character_spec or (loc and loc.spec) or "",
              role = rid,
              level = level,
              item_level = ilvl,
              status = st,
            }
          end
        end
      end
    end
  end
  return list
end

local function syncRightModeButtons(p)
  if not p then return end
  local mode = p._rightMode or "members"
  if p.btnMembers then p.btnMembers:SetSelected(mode == "members") end
  if p.btnReview then p.btnReview:SetSelected(mode == "review") end
  if p.rosterToolbar then
    p.rosterToolbar:Show()
  end
  local listTop = p._rosterListTop or -160
  if p.rosterList then
    p.rosterList:ClearAllPoints()
    p.rosterList:SetPoint("TOPLEFT", 8, listTop)
    p.rosterList:SetPoint("BOTTOMRIGHT", -8, 8)
  end
end

local function rosterFilterSetActive(set)
  if type(set) ~= "table" then return false end
  for _ in pairs(set) do return true end
  return false
end

local function toggleRosterFilterId(set, id)
  if type(set) ~= "table" then return end
  if id == "ALL" or id == nil or id == "" then
    for k in pairs(set) do set[k] = nil end
    return
  end
  if set[id] then
    set[id] = nil
  else
    set[id] = true
  end
end

local function syncRosterFilterButtons(p)
  if not p then return end
  local sortKey = p._rosterSort or "level"
  local classSet = p._rosterClasses or {}
  local roleSet = p._rosterRoles or {}
  local classAny = rosterFilterSetActive(classSet)
  local roleAny = rosterFilterSetActive(roleSet)
  if p.sortLevelBtn then p.sortLevelBtn:SetSelected(sortKey == "level") end
  if p.sortIlvlBtn then p.sortIlvlBtn:SetSelected(sortKey == "ilvl") end
  for _, b in ipairs(p.classFilterBtns or {}) do
    if b.SetSelected then
      if b._classId == "ALL" then
        b:SetSelected(not classAny)
      else
        b:SetSelected(classSet[b._classId] and true or false)
      end
    end
  end
  for _, b in ipairs(p.roleFilterBtns or {}) do
    if b.SetSelected then
      if b._roleId == "ALL" then
        b:SetSelected(not roleAny)
      else
        b:SetSelected(roleSet[b._roleId] and true or false)
      end
    end
  end
end

local function filterAndSortRoster(p, source)
  local sortKey = p._rosterSort or "level"
  local classSet = p._rosterClasses or {}
  local roleSet = p._rosterRoles or {}
  local classAny = rosterFilterSetActive(classSet)
  local roleAny = rosterFilterSetActive(roleSet)
  local filtered = {}
  for _, m in ipairs(source or {}) do
    local ok = true
    if classAny then
      local cf = classFileToken(m.class) or tostring(m.class_file or ""):upper()
      local hit = (cf ~= "" and classSet[cf])
        or (m.class and classSet[tostring(m.class)])
      if not hit then ok = false end
    end
    if ok and roleAny then
      local rid = resolveRosterRoleId(m)
      if not (rid and roleSet[rid]) then ok = false end
    end
    if ok then filtered[#filtered + 1] = m end
  end
  table.sort(filtered, function(a, b)
    local av, bv
    if sortKey == "ilvl" then
      av = tonumber(a.item_level) or -1
      bv = tonumber(b.item_level) or -1
    else
      av = tonumber(a.level) or -1
      bv = tonumber(b.level) or -1
    end
    if av ~= bv then return av > bv end
    return tostring(a.name) < tostring(b.name)
  end)
  syncRosterFilterButtons(p)
  return filtered
end

local function refreshRosterList(p, mode)
  if not p or not p.rosterList then return end
  for _, line in ipairs(p.rosterLines or {}) do line:Hide() end
  p.rosterLines = p.rosterLines or {}
  local source
  if mode == "review" then
    source = collectApplicantChars(p._row)
  else
    -- 成员页：已报名 + 当前队伍（含未报名队友）
    source = listMembersForActivityRow(p._row)
  end
  local filtered = filterAndSortRoster(p, source)
  local listW = (p.rosterList.child and p.rosterList.child:GetWidth()) or 220
  if #filtered == 0 then
    if p.rosterEmpty then
      local tip
      if mode == "review" then
        tip = #source == 0 and "暂无待审核申请\n（名额满后进入候补的会显示在此）" or "当前筛选无结果"
      else
        tip = #source == 0 and "暂无报名成员 / 当前无队伍" or "当前筛选无结果"
      end
      p.rosterEmpty:SetText(tip)
      p.rosterEmpty:Show()
    end
    p.rosterList:SetContentHeight(40)
    return
  end
  if p.rosterEmpty then p.rosterEmpty:Hide() end
  for i, m in ipairs(filtered) do
    local line = p.rosterLines[i]
    if not line then
      line = Widgets:Row(p.rosterList.child, listW, 44)
      ensureRosterRowIcons(line)
      MemberPaint.wireRowHover(line)
      line:SetScript("OnClick", function(self)
        local d = self._m
        if not d or not d.name then return end
        openActivityCharacter(d.name, d.realm, {
          class = d.class, class_file = d.class_file,
          level = d.level, item_level = d.item_level, role = d.role,
        })
      end)
      local addBtn = Widgets:Button(line, "添加", 48, 22)
      addBtn:SetContained(true)
      addBtn:SetPoint("RIGHT", -6, 0)
      addBtn:SetScript("OnClick", function(self)
        local parent = self:GetParent()
        local d = parent and parent._m
        local row = p._row
        if not d or not row then return end
        local ok, err = MemberPaint.addToActivity(row, d)
        if not ok then
          print("|cffff6666WGA|r 添加失败：" .. tostring(err or "未知错误"))
          return
        end
        print("|cff33ff99WGA|r 已添加 " .. tostring(d.name) .. " 到活动")
        if WGA.RequestFlush then
          WGA.RequestFlush("队伍添加成员")
        elseif WGA.FlushToDisk then
          WGA.FlushToDisk("队伍添加成员")
        end
        refreshCurrentRoster(p)
        if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
      end)
      line.addBtn = addBtn
      p.rosterLines[i] = line
    end
    line._m = m
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 48))
    line:SetWidth(listW)
    enrichMemberFromGroup(m)
    paintRosterRowIcons(line, m)
    MemberPaint.rowBg(line, m, false)
    local title = tostring(m.name or "?")
    line.title:SetText(title)
    local bits = {}
    if tonumber(m.level) then bits[#bits + 1] = "Lv" .. tostring(math.floor(tonumber(m.level))) end
    local il = formatIlvl(m.item_level)
    if il then bits[#bits + 1] = "装等" .. il end
    if mode == "review" then
      bits[#bits + 1] = "候补"
    else
      local kind = MemberPaint.kind(m)
      if kind == "signed_party" then
        bits[#bits + 1] = "已报名·在队"
      elseif kind == "party_only" then
        bits[#bits + 1] = "在队·未报名"
      else
        bits[#bits + 1] = "已报名"
      end
    end
    local showAdd = mode ~= "review" and MemberPaint.kind(m) == "party_only"
    if line.addBtn then
      if showAdd then
        line.addBtn:Show()
        if line.title then
          line.title:ClearAllPoints()
          local sz = C.MEMBER_ICON_SIZE or 22
          local textLeft = 8 + sz + 4 + sz + 8
          line.title:SetPoint("TOPLEFT", textLeft, -5)
          line.title:SetPoint("TOPRIGHT", -58, -5)
        end
        if line.sub then
          line.sub:ClearAllPoints()
          local sz = C.MEMBER_ICON_SIZE or 22
          local textLeft = 8 + sz + 4 + sz + 8
          line.sub:SetPoint("BOTTOMLEFT", textLeft, 5)
          line.sub:SetPoint("BOTTOMRIGHT", -58, 5)
        end
      else
        line.addBtn:Hide()
        ensureRosterRowIcons(line)
      end
    end
    line.sub:SetText(#bits > 0 and table.concat(bits, " · ") or " ")
    line:Show()
  end
  for i = #filtered + 1, #p.rosterLines do p.rosterLines[i]:Hide() end
  p.rosterList:SetContentHeight(math.max(48, #filtered * 48))
end

local function refreshDetailMembers(p)
  refreshRosterList(p, "members")
end

local function refreshDetailReview(p)
  refreshRosterList(p, "review")
end

local function refreshCurrentRoster(p)
  if not p then return end
  if p._rightMode == "review" then
    refreshDetailReview(p)
  else
    refreshDetailMembers(p)
  end
end

local function setDetailRightMode(p, mode)
  if not p then return end
  if mode == "channels" then mode = "members" end
  p._rightMode = mode or "members"
  syncRightModeButtons(p)
  if p.rosterList then p.rosterList:Hide() end
  if p.rosterEmpty then p.rosterEmpty:Hide() end
  local listTop = p._rosterListTop or -160
  if p.rosterList then
    p.rosterList:ClearAllPoints()
    p.rosterList:SetPoint("TOPLEFT", 8, listTop)
    p.rosterList:SetPoint("BOTTOMRIGHT", -8, 8)
  end
  if p._rightMode == "review" then
    if p.rosterList then p.rosterList:Show() end
    refreshDetailReview(p)
  else
    if p.rosterList then p.rosterList:Show() end
    refreshDetailMembers(p)
  end
end

local function resolveShareGuildName(row)
  local name = row and row.guild_name
  if type(name) == "string" and name ~= "" then return name end
  if WGA.GetActivityViewGuild then
    name = WGA.GetActivityViewGuild()
    if type(name) == "string" and name ~= "" then return name end
  end
  if WGA.CurrentGuildName then
    name = WGA.CurrentGuildName()
    if type(name) == "string" and name ~= "" then return name end
  end
  if type(GetGuildInfo) == "function" then
    local ok, g = pcall(GetGuildInfo, "player")
    if ok and type(g) == "string" and g ~= "" then return g end
  end
  return nil
end

--- 标题已含副本名则不再重复带副本
local function placesOutsideTitle(title, ids)
  title = tostring(title or "")
  if type(ids) ~= "table" or #ids == 0 or title == "" then
    return instanceNames(ids)
  end
  local map = catalogNameMap()
  local kept = {}
  for _, id in ipairs(ids) do
    local name = tostring(map[id] or id or "")
    if name ~= "" then
      local covered = (title == name) or (title:find(name, 1, true) ~= nil)
      if not covered then
        kept[#kept + 1] = name
      end
    end
  end
  if #kept == 0 then return "" end
  return table.concat(kept, "、")
end

local function shareRoleBucket(role)
  local rid = normalizeRoleId(role)
  if rid == "tank" or rid == "healer" or rid == "dps" then return rid end
  local r = tostring(role or ""):upper()
  if r == "TANK" then return "tank" end
  if r == "HEALER" then return "healer" end
  if r == "DAMAGER" or r == "DAMAGE" or r == "DPS" then return "dps" end
  return nil
end

--- 已有：法师44级装等39.1
local function fmtHaveMate(m)
  if type(m) ~= "table" then return "" end
  local cls = tostring(m.class or "")
  if cls == "" then
    cls = bareName(m.name)
  end
  local s = cls
  local lv = tonumber(m.level)
  if lv then
    s = s .. tostring(math.floor(lv)) .. "级"
  end
  local il = formatIlvl(m.item_level)
  if il then
    s = s .. "装等" .. il
  end
  return s
end

--- 活动+队友简介（标题/时间 + 已有/缺口）
local function composeActivityShareText(row)
  if type(row) ~= "table" then return "" end
  local title = tostring(row.title or "活动")
  local bits = { title }
  local places = placesOutsideTitle(title, row.instances)
  if places and places ~= "" then
    bits[#bits + 1] = places
  end
  local when = row.starts_at
  if (not when or when == "") and row.schedule_mode == "fill" then
    when = "组满即开"
  end
  if when and tostring(when) ~= "" and tostring(when) ~= title then
    bits[#bits + 1] = tostring(when)
  end
  local lines = { table.concat(bits, " · ") }

  local signed = listSignedMembers(row)
  local signedByName = {}
  for _, m in ipairs(signed) do
    signedByName[bareName(m.name):lower()] = m
  end

  local party = collectGroupForRow(row)
  local mates = {}
  if #party > 0 then
    for _, g in ipairs(party) do
      local key = bareName(g.name):lower()
      local s = signedByName[key]
      local loc = lookupLocalCharMeta(g.name)
      local itemLevel = g.item_level
      if itemLevel == nil and s then itemLevel = s.item_level end
      if itemLevel == nil and loc then itemLevel = loc.item_level end
      local role = shareRoleBucket(g.role)
      if not role and s then role = shareRoleBucket(s.role) end
      mates[#mates + 1] = {
        name = g.name,
        class = (g.class ~= "" and g.class) or (s and s.class) or (loc and loc.class) or "",
        level = g.level or (s and s.level) or (loc and loc.level),
        item_level = itemLevel,
        role = role,
      }
    end
  else
    for _, m in ipairs(signed) do
      mates[#mates + 1] = {
        name = m.name,
        class = m.class,
        level = m.level,
        item_level = m.item_level,
        role = shareRoleBucket(m.role),
      }
    end
  end

  if #mates > 0 then
    local haveBits = {}
    local lim = math.min(#mates, 8)
    for i = 1, lim do
      haveBits[#haveBits + 1] = fmtHaveMate(mates[i])
    end
    local more = #mates > lim and (" 等" .. tostring(#mates) .. "人") or ""
    lines[#lines + 1] = "已有 " .. table.concat(haveBits, "、") .. more
  end

  if row.slots then
    local needT = tonumber(row.slots.tank) or 0
    local needH = tonumber(row.slots.healer) or 0
    local needD = tonumber(row.slots.dps) or 0
    local haveT, haveH, haveD = 0, 0, 0
    for _, m in ipairs(mates) do
      if m.role == "tank" then
        haveT = haveT + 1
      elseif m.role == "healer" then
        haveH = haveH + 1
      elseif m.role == "dps" then
        haveD = haveD + 1
      end
    end
    local missT = math.max(0, needT - haveT)
    local missH = math.max(0, needH - haveH)
    local missD = math.max(0, needD - haveD)
    local miss = {}
    if missT > 0 then miss[#miss + 1] = tostring(missT) .. "个T" end
    if missH > 0 then miss[#miss + 1] = tostring(missH) .. "个奶" end
    if missD > 0 then miss[#miss + 1] = tostring(missD) .. "个DPS" end
    if #miss > 0 then
      lines[#lines + 1] = "缺 " .. table.concat(miss, "、")
    end
  end

  return table.concat(lines, "\n")
end

local function splitChatChunks(text, maxLen)
  maxLen = maxLen or 240
  text = tostring(text or "")
  if text == "" then return {} end
  if #text <= maxLen then return { text } end
  local chunks = {}
  local buf = ""
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if line == "" then
      -- keep blank rare; skip
    elseif #buf == 0 then
      if #line <= maxLen then
        buf = line
      else
        -- hard split long line
        local i = 1
        while i <= #line do
          chunks[#chunks + 1] = line:sub(i, i + maxLen - 1)
          i = i + maxLen
        end
      end
    elseif #buf + 1 + #line <= maxLen then
      buf = buf .. " | " .. line
    else
      chunks[#chunks + 1] = buf
      if #line <= maxLen then
        buf = line
      else
        buf = ""
        local i = 1
        while i <= #line do
          chunks[#chunks + 1] = line:sub(i, i + maxLen - 1)
          i = i + maxLen
        end
      end
    end
  end
  if buf ~= "" then chunks[#chunks + 1] = buf end
  return chunks
end

local shareSendBusy = false

local function sendShareText(destKind, channelName, text)
  if shareSendBusy then
    print("|cffff6666WGA|r 正在发送，请稍候")
    return false
  end
  local chunks = splitChatChunks(text, 240)
  if #chunks == 0 then
    print("|cffff6666WGA|r 简介为空")
    return false
  end
  if destKind == "guild" then
    if type(IsInGuild) == "function" and not IsInGuild() then
      print("|cffff6666WGA|r 当前角色不在公会，无法发公会")
      return false
    end
  elseif destKind == "channel" then
    if not channelName or channelName == "" then
      print("|cffff6666WGA|r 未指定频道")
      return false
    end
  else
    print("|cffff6666WGA|r 未知发送目标")
    return false
  end

  shareSendBusy = true
  local i = 1
  local function step()
    if i > #chunks then
      shareSendBusy = false
      local where
      if destKind == "guild" then
        local gname = resolveShareGuildName(detailPanel and detailPanel._row)
        where = gname and ("公会 · " .. gname) or "公会"
      else
        where = "频道 " .. tostring(channelName)
      end
      print("|cff33ff99WGA|r 已发送活动简介 → " .. where .. "（" .. tostring(#chunks) .. " 条）")
      return
    end
    local chunk = chunks[i]
    i = i + 1
    local ok, err = true, nil
    if destKind == "guild" then
      if type(SendChatMessage) ~= "function" then
        ok, err = false, "no_SendChatMessage"
      else
        ok, err = pcall(SendChatMessage, chunk, "GUILD")
      end
    else
      if WGA.SendChannelChat then
        ok, err = WGA.SendChannelChat(channelName, chunk)
      else
        ok, err = false, "no_SendChannelChat"
      end
    end
    if not ok then
      shareSendBusy = false
      print("|cffff6666WGA|r 发送失败：" .. tostring(err))
      return
    end
    if i <= #chunks and C_Timer and C_Timer.After then
      C_Timer.After(0.35, step)
    else
      step()
    end
  end
  step()
  return true
end

hideShareMenu = function()
  if shareMenu then shareMenu:Hide() end
end

local function ensureShareMenu(parent)
  if shareMenu then return shareMenu end
  local menu = Widgets:Panel(parent or UIParent, "WGAShareMenu")
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetFrameLevel(620)
  menu:SetSize(200, 40)
  menu:EnableMouse(true)
  menu:Hide()
  menu.buttons = {}
  shareMenu = menu
  return menu
end

local function openShareMenu(anchor)
  if not anchor then return end
  hideGuildMenu()
  hideCategoryMenu()
  local row = detailPanel and detailPanel._row
  if not row then
    print("|cffff6666WGA|r 请先打开活动详情")
    return
  end
  local text = composeActivityShareText(row)
  if text == "" then
    print("|cffff6666WGA|r 简介为空")
    return
  end
  local menu = ensureShareMenu(UIParent)
  local targets = {}
  local guildName = resolveShareGuildName(row)
  local guildLabel = guildName and ("公会 · " .. guildName) or "公会"
  targets[#targets + 1] = { kind = "guild", label = guildLabel, channel = nil }
  local actCh = detailPanel and detailPanel._activityChannel
  if actCh and actCh ~= "" then
    targets[#targets + 1] = { kind = "channel", label = "活动频道 · " .. actCh, channel = actCh }
  end
  local joined = (WGA.ListChatChannels and WGA.ListChatChannels()) or {}
  local seen = {}
  if actCh then seen[string.lower(tostring(actCh))] = true end
  for _, ch in ipairs(joined) do
    local name = tostring(ch.name or "")
    local key = string.lower(name)
    if name ~= "" and not seen[key] then
      seen[key] = true
      local label = name
      if ch.is_wga then label = "WGA · " .. name end
      targets[#targets + 1] = { kind = "channel", label = label, channel = name }
    end
  end
  local y = -8
  local rowH = 28
  local menuW = 200
  for i, t in ipairs(targets) do
    local btn = menu.buttons[i]
    if not btn then
      btn = Widgets:Button(menu, "", 180, 26)
      menu.buttons[i] = btn
    end
    setButtonLabel(btn, t.label)
    local w = 180
    if btn.label and btn.label.GetStringWidth then
      w = math.max(160, math.min(280, (btn.label:GetStringWidth() or 100) + 28))
    end
    if w > menuW then menuW = w end
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", 10, y)
    btn:SetWidth(w)
    btn._kind = t.kind
    btn._channel = t.channel
    btn._label = t.label
    btn:SetScript("OnClick", function(self)
      hideShareMenu()
      local r = detailPanel and detailPanel._row
      local body = composeActivityShareText(r)
      sendShareText(self._kind, self._channel, body)
    end)
    btn:Show()
    y = y - (rowH + 4)
  end
  for i = #targets + 1, #menu.buttons do
    menu.buttons[i]:Hide()
  end
  for i = 1, #targets do
    if menu.buttons[i] then menu.buttons[i]:SetWidth(menuW) end
  end
  menu:SetWidth(menuW + 20)
  menu:SetHeight(math.max(40, 16 + #targets * (rowH + 4)))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
  menu:Show()
end

local function paintDetailLeft(p, row)
  if not p or not p.leftBody then return end
  if not row then
    p.leftBody:SetText("未选择活动")
    return
  end
  local parts = {}
  parts[#parts + 1] = tostring(row.title or "?")
  parts[#parts + 1] = ""
  parts[#parts + 1] = "状态：" .. statusLabelOf(row) .. " · " .. syncPlain(row)
  parts[#parts + 1] = "类型：" .. categoryLabel(row.category)
  local when = tostring(row.starts_at or (row.schedule_mode == "fill" and "组满即开" or "—"))
  parts[#parts + 1] = "时间：" .. when
  local places = instanceNames(row.instances)
  if places and places ~= "" then
    parts[#parts + 1] = "地点：" .. places
  end
  if row.slots then
    parts[#parts + 1] = string.format(
      "名额：T%d / H%d / D%d",
      tonumber(row.slots.tank) or 0,
      tonumber(row.slots.healer) or 0,
      tonumber(row.slots.dps) or 0
    )
  end
  if row.guild_name then
    parts[#parts + 1] = "公会：" .. tostring(row.guild_name)
  end
  if row.host and row.host.name then
    parts[#parts + 1] = "主持：" .. tostring(row.host.name)
  end
  if row.my_signup then
    parts[#parts + 1] = "我的报名：" .. roleLabel(row.my_signup.role)
  end
  if row.description and tostring(row.description) ~= "" then
    parts[#parts + 1] = ""
    parts[#parts + 1] = "说明："
    parts[#parts + 1] = tostring(row.description)
  end
  local members = listSignedMembers(row)
  parts[#parts + 1] = ""
  parts[#parts + 1] = string.format("已报名 %d 人（右侧可查看）", #members)
  local party = collectGroupForRow(row)
  if #party > 0 then
    local names = {}
    local inAct = 0
    local signedMap = {}
    for _, m in ipairs(members) do
      signedMap[bareName(m.name):lower()] = true
    end
    for _, g in ipairs(party) do
      local label = bareName(g.name)
      if g.level then label = label .. " Lv" .. tostring(math.floor(g.level)) end
      if signedMap[bareName(g.name):lower()] then
        label = label .. "(已报)"
        inAct = inAct + 1
      end
      names[#names + 1] = label
    end
    parts[#parts + 1] = ""
    parts[#parts + 1] = string.format("当前队伍 %d 人 · 已报名重叠 %d", #party, inAct)
    parts[#parts + 1] = table.concat(names, " · ")
  end
  local ch = p._activityChannel
  if ch then
    parts[#parts + 1] = ""
    parts[#parts + 1] = "活动频道：" .. ch
  end
  p.leftBody:SetText(table.concat(parts, "\n"))
end

local function ensureDetail(parent)
  if detailPanel then return detailPanel end
  local p = Widgets:Panel(parent)
  p:SetPoint("TOPLEFT", activityLeft(), -activityToolTop())
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()
  p.charLines = {}
  p.chatLines = {}
  p.channelLines = {}
  p.signupRole = "dps"
  p.roleBtns = {}

  local back = Widgets:Button(p, "← 返回列表", 110, C.ACTIVITY_TOOL_BTN_H)
  back:SetPoint("TOPLEFT", 10, -C.ACTIVITY_TOOL_PAD)
  back:SetScript("OnClick", function()
    activityDetailOpen = false
    if WGA.ShowActivityList then WGA.ShowActivityList() end
  end)
  p.backBtn = back

  p.editBtn = Widgets:Button(p, "编辑", 48, C.ACTIVITY_TOOL_BTN_H)
  p.editBtn:SetPoint("TOPRIGHT", -10, -C.ACTIVITY_TOOL_PAD)
  p.editBtn:SetScript("OnClick", function()
    local row = detailPanel and detailPanel._row
    if not canEditActivity(row) then
      print("|cffff6666WGA|r 只能编辑自己发起的活动")
      return
    end
    WGA.ShowActivityEdit(row, true)
  end)

  p.shareBtn = Widgets:Button(p, "喊人", 64, C.ACTIVITY_TOOL_BTN_H)
  p.shareBtn:SetPoint("RIGHT", p.editBtn, "LEFT", -6, 0)
  Widgets:AttachCaret(p.shareBtn, 10)
  if p.shareBtn.label then
    if p.shareBtn.label.SetWordWrap then p.shareBtn.label:SetWordWrap(false) end
    if p.shareBtn.label.SetNonSpaceWrap then p.shareBtn.label:SetNonSpaceWrap(false) end
  end
  p.shareBtn:SetScript("OnClick", function(self)
    if shareMenu and shareMenu:IsShown() then
      hideShareMenu()
    else
      openShareMenu(self)
    end
  end)

  p.headTitle = Widgets:Text(p, "title", "活动详情", "text")
  p.headTitle:SetPoint("LEFT", back, "RIGHT", 12, 0)
  p.headTitle:SetPoint("RIGHT", p.shareBtn, "LEFT", -8, 0)
  p.headTitle:SetJustifyH("LEFT")

  local bodyTop = -C.ACTIVITY_TOOL_ROW_H
  local gap = 8

  -- 左：活动详情
  local left = Widgets:Panel(p)
  left:SetPoint("TOPLEFT", 8, bodyTop)
  left:SetPoint("BOTTOMLEFT", 8, 8)
  left:SetWidth(C.DETAIL_LEFT_W)
  p.leftHost = left

  local leftHead = Widgets:Text(left, "heading", "详情", "text")
  leftHead:SetPoint("TOPLEFT", 10, -8)

  p.signBtn = Widgets:Button(left, "报·伤", 52, 24)
  p.signBtn:SetContained(true)
  p.signBtn:SetPoint("TOPRIGHT", -10, -6)
  p.signBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  p.signBtn:SetScript("OnClick", function(self, button)
    local row = detailPanel and detailPanel._row
    if button == "RightButton" then
      cycleListSignupRole()
      refreshRowSignLabel(self)
      print("|cff33ff99WGA|r 报名职责 → " .. roleLabel(listSignupRole))
      return
    end
    doSignupForRow(row, nil)
    if detailPanel and detailPanel._row then
      paintDetailLeft(detailPanel, detailPanel._row)
    end
  end)

  p.msgBtn = Widgets:Button(left, "密语主持", 72, 24)
  p.msgBtn:SetPoint("RIGHT", p.signBtn, "LEFT", -6, 0)
  p.msgBtn:SetScript("OnClick", function()
    doMessageForRow(detailPanel and detailPanel._row)
  end)

  p.cancelActivityBtn = Widgets:Button(left, "取消活动", 96, 26)
  p.cancelActivityBtn:SetPoint("BOTTOMLEFT", 10, 10)
  p.cancelActivityBtn:SetPoint("BOTTOMRIGHT", -10, 10)
  p.cancelActivityBtn:SetScript("OnClick", function()
    requestRemoveActivity(detailPanel and detailPanel._row)
  end)

  local leftScroll = Widgets:ScrollArea(left, C.DETAIL_LEFT_W - 16, 400)
  leftScroll:SetPoint("TOPLEFT", 8, -36)
  leftScroll:SetPoint("BOTTOMRIGHT", -8, 44)
  p.leftScroll = leftScroll
  p.leftBody = Widgets:Text(leftScroll.child, "small", "", "muted")
  p.leftBody:SetPoint("TOPLEFT", 4, -4)
  p.leftBody:SetWidth(C.DETAIL_LEFT_W - 36)
  p.leftBody:SetJustifyH("LEFT")
  p.leftBody:SetJustifyV("TOP")
  if p.leftBody.SetWordWrap then p.leftBody:SetWordWrap(true) end

  -- 右：默认已报名；按钮切换审核 / 频道
  local right = Widgets:Panel(p)
  right:SetPoint("TOPRIGHT", -8, bodyTop)
  right:SetPoint("BOTTOMRIGHT", -8, 8)
  right:SetWidth(C.DETAIL_RIGHT_W)
  p.rightHost = right
  p.rosterLines = {}
  p._rightMode = "members"
  p._rosterSort = "level"
  p._rosterClasses = {}
  p._rosterRoles = {}

  -- ① Tab：成员 / 审核（频道改到聊天页）
  local tabBar = CreateFrame("Frame", nil, right)
  tabBar:SetPoint("TOPLEFT", 8, -8)
  tabBar:SetPoint("TOPRIGHT", -8, -8)
  tabBar:SetHeight(28)
  paintSoftRowBg(tabBar, "background")
  Theme:AddPaint(tabBar, function() paintSoftRowBg(tabBar, "background") end)
  p.tabBar = tabBar

  local tabInnerW = C.DETAIL_RIGHT_W - 16
  local tabW = math.floor(tabInnerW / 2)
  local tabRest = tabInnerW - tabW

  local btnMembers = Widgets:Button(tabBar, "成员", tabW, 28)
  btnMembers:SetPoint("TOPLEFT", 0, 0)
  btnMembers:SetScript("OnClick", function()
    setDetailRightMode(detailPanel, "members")
  end)
  p.btnMembers = btnMembers

  local btnReview = Widgets:Button(tabBar, "审核", tabRest, 28)
  btnReview:SetPoint("TOPLEFT", tabW, 0)
  btnReview:SetScript("OnClick", function()
    setDetailRightMode(detailPanel, "review")
  end)
  p.btnReview = btnReview

  -- ②③④ 成员/审核：排序 / 职责 / 职业（三行不同底色）
  local rosterBar = CreateFrame("Frame", nil, right)
  rosterBar:SetPoint("TOPLEFT", 8, -40)
  rosterBar:SetPoint("TOPRIGHT", -8, -40)
  rosterBar:SetHeight(120)
  p.rosterToolbar = rosterBar

  -- 排序行：强调切换（较大按钮）
  local sortRow = makeFilterRow(rosterBar, "排序", 28, "row")
  sortRow:SetPoint("TOPLEFT", 0, 0)
  sortRow:SetPoint("TOPRIGHT", 0, 0)

  local sortLevel = Widgets:Button(sortRow, "等级", 52, 22)
  sortLevel:SetPoint("LEFT", sortRow, "LEFT", sortRow.contentPad, 0)
  sortLevel:SetScript("OnClick", function()
    local parent = detailPanel
    if not parent then return end
    parent._rosterSort = "level"
    refreshCurrentRoster(parent)
  end)
  p.sortLevelBtn = sortLevel

  local sortIlvl = Widgets:Button(sortRow, "装等", 52, 22)
  sortIlvl:SetPoint("LEFT", sortLevel, "RIGHT", 6, 0)
  sortIlvl:SetScript("OnClick", function()
    local parent = detailPanel
    if not parent then return end
    parent._rosterSort = "ilvl"
    refreshCurrentRoster(parent)
  end)
  p.sortIlvlBtn = sortIlvl

  local function makeIconFilterBtn(parent, tip, size)
    size = size or 22
    local b = Widgets:Button(parent, "", size, size)
    if b.label then
      b.label:SetText("")
      b.label:Hide()
    end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size - 6, size - 6)
    icon:SetPoint("CENTER", 0, 0)
    b.iconTex = icon
    b._tip = tip
    b:SetScript("OnEnter", function(self)
      self.hovered = true
      if self.SetSelected then self:SetSelected(self.selected) end
      if GameTooltip and self._tip and self._tip ~= "" then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self._tip, 1, 1, 1)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function(self)
      self.hovered = false
      if self.SetSelected then self:SetSelected(self.selected) end
      if GameTooltip then GameTooltip:Hide() end
    end)
    return b
  end

  local function paintAllFilterLabel(b)
    if not b then return end
    if b.iconTex then b.iconTex:Hide() end
    if b.label then
      b.label:Show()
      b.label:SetText("全")
      b.label:ClearAllPoints()
      b.label:SetPoint("CENTER", 0, 0)
    end
  end

  -- 职责行：系统职责图标（与职业筛选同尺寸）
  local roleRow = makeFilterRow(rosterBar, "职责", 30, "panelSoft")
  roleRow:SetPoint("TOPLEFT", 0, -30)
  roleRow:SetPoint("TOPRIGHT", 0, -30)

  local roleOpts = {
    { id = "ALL", tip = "全部职责" },
    { id = "tank", tip = "坦克" },
    { id = "healer", tip = "治疗" },
    { id = "dps", tip = "伤害" },
  }
  p.roleFilterBtns = {}
  local filterIconSize, filterGap = C.MEMBER_ICON_SIZE, 4
  local prevRole = nil
  for i, opt in ipairs(roleOpts) do
    local b = makeIconFilterBtn(roleRow, opt.tip, filterIconSize)
    if b.iconTex then b.iconTex:SetSize(filterIconSize - 4, filterIconSize - 4) end
    if i == 1 then
      b:SetPoint("LEFT", roleRow, "LEFT", roleRow.contentPad, 0)
    else
      b:SetPoint("LEFT", prevRole, "RIGHT", filterGap, 0)
    end
    b._roleId = opt.id
    if opt.id == "ALL" then
      paintAllFilterLabel(b)
    else
      applyRoleIcon(b.iconTex, opt.id)
    end
    b:SetScript("OnClick", function(self)
      local parent = detailPanel
      if not parent then return end
      parent._rosterRoles = parent._rosterRoles or {}
      toggleRosterFilterId(parent._rosterRoles, self._roleId)
      refreshCurrentRoster(parent)
    end)
    p.roleFilterBtns[#p.roleFilterBtns + 1] = b
    prevRole = b
  end

  -- 职业行：图标可换行（与职责同尺寸）
  local classRow = makeFilterRow(rosterBar, "职业", 52, "background")
  classRow:SetPoint("TOPLEFT", 0, -62)
  classRow:SetPoint("TOPRIGHT", 0, -62)

  local classOpts = {
    { id = "ALL", tip = "全部职业" },
    { id = "WARRIOR", tip = "战士" },
    { id = "PALADIN", tip = "圣骑士" },
    { id = "HUNTER", tip = "猎人" },
    { id = "ROGUE", tip = "潜行者" },
    { id = "PRIEST", tip = "牧师" },
    { id = "SHAMAN", tip = "萨满祭司" },
    { id = "MAGE", tip = "法师" },
    { id = "WARLOCK", tip = "术士" },
    { id = "DRUID", tip = "德鲁伊" },
    { id = "DEATHKNIGHT", tip = "死亡骑士" },
  }
  p.classFilterBtns = {}
  local classIconSize, classGap = filterIconSize, 2
  local classAvail = C.DETAIL_RIGHT_W - 16 - classRow.contentPad - 4
  local classPerRow = math.max(1, math.floor((classAvail + classGap) / (classIconSize + classGap)))
  for i, opt in ipairs(classOpts) do
    local b = makeIconFilterBtn(classRow, opt.tip, classIconSize)
    if b.iconTex then b.iconTex:SetSize(classIconSize - 4, classIconSize - 4) end
    local col = (i - 1) % classPerRow
    local rowIdx = math.floor((i - 1) / classPerRow)
    b:SetPoint(
      "TOPLEFT",
      classRow,
      "TOPLEFT",
      classRow.contentPad + col * (classIconSize + classGap),
      -4 - rowIdx * (classIconSize + classGap)
    )
    b._classId = opt.id
    if opt.id == "ALL" then
      paintAllFilterLabel(b)
    else
      applyClassIcon(b.iconTex, nil, opt.id)
    end
    b:SetScript("OnClick", function(self)
      local parent = detailPanel
      if not parent then return end
      parent._rosterClasses = parent._rosterClasses or {}
      toggleRosterFilterId(parent._rosterClasses, self._classId)
      refreshCurrentRoster(parent)
    end)
    p.classFilterBtns[#p.classFilterBtns + 1] = b
  end
  local classRows = math.max(1, math.ceil(#classOpts / classPerRow))
  classRow:SetHeight(8 + classRows * (classIconSize + classGap))
  syncRosterFilterButtons(p)

  local toolbarH = 62 + classRow:GetHeight()
  rosterBar:SetHeight(toolbarH)
  local rosterListTop = -(40 + toolbarH + 6)

  p.rosterList = Widgets:ScrollArea(right, C.DETAIL_RIGHT_W - 16, 400)
  p.rosterList:SetPoint("TOPLEFT", 8, rosterListTop)
  p.rosterList:SetPoint("BOTTOMRIGHT", -8, 8)
  p._rosterListTop = rosterListTop
  p.rosterEmpty = Widgets:Text(right, "small", "", "muted")
  p.rosterEmpty:SetPoint("TOPLEFT", p.rosterList, "TOPLEFT", 8, -8)
  p.rosterEmpty:SetPoint("RIGHT", p.rosterList, "RIGHT", -8, 0)
  p.rosterEmpty:SetJustifyH("LEFT")
  if p.rosterEmpty.SetWordWrap then p.rosterEmpty:SetWordWrap(true) end

  -- 中：聊天
  local mid = Widgets:Panel(p)
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT", gap, 0)
  mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -gap, 0)
  p.midHost = mid

  p.chatTitle = Widgets:Text(mid, "heading", "聊天", "text")
  p.chatTitle:SetPoint("TOPLEFT", 10, -8)

  local joinAct = Widgets:Button(mid, "加入本活动频道", 130, 24)
  joinAct:SetContained(true)
  joinAct:SetPoint("TOPRIGHT", -10, -6)
  joinAct:SetScript("OnClick", function()
    local parent = detailPanel
    local name = parent and parent._activityChannel
    if not name then
      print("|cffff6666WGA|r 无活动频道名")
      return
    end
    local ok, reason = WGA.JoinChatChannel(name)
    if ok then
      print("|cff33ff99WGA|r 已加入：" .. name)
      parent._chatChannel = name
      if WGA.SetActivityListenChannel then WGA.SetActivityListenChannel(name) end
      if WGA.ChatOnChannelJoined then pcall(WGA.ChatOnChannelJoined, name) end
      parent.chatTitle:SetText("聊天 · " .. name)
      refreshDetailChat(parent)
    else
      print("|cffff6666WGA|r 加入失败（" .. tostring(reason) .. "）。可在「聊天」页退出其它频道后再试。")
    end
  end)
  p.joinActBtn = joinAct

  local inputH = 28
  p.chatInput = Widgets:Input(mid, 200, 22)
  if p.chatInput._paper then
    p.chatInput._paper:ClearAllPoints()
    p.chatInput._paper:SetPoint("BOTTOMLEFT", 10, 8)
    p.chatInput._paper:SetPoint("BOTTOMRIGHT", -84, 8)
    p.chatInput._paper:SetHeight(inputH)
  else
    p.chatInput:ClearAllPoints()
    p.chatInput:SetPoint("BOTTOMLEFT", 10, 10)
    p.chatInput:SetPoint("BOTTOMRIGHT", -84, 10)
  end

  local sendBtn = Widgets:Button(mid, "发送", 64, 26)
  sendBtn:SetContained(true)
  sendBtn:SetPoint("BOTTOMRIGHT", -10, 9)
  sendBtn:SetScript("OnClick", function()
    local parent = detailPanel
    if not parent then return end
    local ch = parent._chatChannel or parent._activityChannel
    local box = parent.chatInput
    local text = box and box:GetText() or ""
    if not ch or ch == "" then
      print("|cffff6666WGA|r 请先加入并选择频道")
      return
    end
    local ok, err = WGA.SendChannelChat(ch, text)
    if ok then
      if box then box:SetText("") end
      refreshDetailChat(parent)
    else
      print("|cffff6666WGA|r 发送失败：" .. tostring(err))
    end
  end)
  p.sendBtn = sendBtn
  if p.chatInput.SetScript then
    p.chatInput:SetScript("OnEnterPressed", function(self)
      sendBtn:Click()
      self:ClearFocus()
    end)
  end

  p.chatList = Widgets:ScrollArea(mid, 360, 400)
  p.chatList:SetPoint("TOPLEFT", 8, -36)
  p.chatList:SetPoint("BOTTOMRIGHT", -8, 44)
  p.chatEmpty = Widgets:Text(mid, "small", "", "muted")
  p.chatEmpty:SetPoint("TOPLEFT", p.chatList, "TOPLEFT", 8, -8)
  p.chatEmpty:SetPoint("RIGHT", p.chatList, "RIGHT", -8, 0)
  p.chatEmpty:SetJustifyH("LEFT")
  if p.chatEmpty.SetWordWrap then p.chatEmpty:SetWordWrap(true) end

  if WGA.RegisterChannelListener then
    WGA.RegisterChannelListener(function(entry)
      if not detailPanel or not detailPanel:IsShown() then return end
      if entry and entry.kind == "notice" then return end
      local ch = detailPanel._chatChannel
      if not ch or not entry or not entry.channel then return end
      if string.lower(tostring(entry.channel)) == string.lower(ch)
        or string.lower(tostring(entry.channel)):find(string.lower(ch), 1, true) then
        refreshDetailChat(detailPanel)
      end
    end)
  end

  -- 兼容旧底栏字段
  p.titleFs = p.headTitle
  p.syncChip = nil
  p.bodyFs = p.leftBody
  p.charLabel = nil
  p.charList = nil

  detailPanel = p
  return p
end

local function paintActivityChars(p, row)
  -- 队伍详情已迁到活动详情左栏；保留空实现
  return
end

openActivityDetail = function(row, rowBtn)
  if not row then return end
  selectedId = row.id
  if selectedRow and selectedRow ~= rowBtn then
    selectedRow:SetSelected(false)
  end
  selectedRow = rowBtn
  if rowBtn then rowBtn:SetSelected(true) end

  local f = frame or createFrame()
  if not f then return end
  local p = ensureDetail(f)
  layoutActivityPanels()
  raiseActivityFrames()
  activityDetailOpen = true
  createOpen = false
  editReturnRow = nil
  if createPanel then createPanel:Hide() end
  if listHost then listHost:Hide() end
  if listActionBar then listActionBar:Hide() end
  if filterPanel then filterPanel:Hide() end
  if partyBar then partyBar:Hide() end
  if hideShareMenu then hideShareMenu() end
  for _, btn in ipairs(toolbarFrames) do btn:Hide() end
  if charsPanel then charsPanel:Hide() end
  if guildPanel then guildPanel:Hide() end
  if WGA.HideSettingsPanel then WGA.HideSettingsPanel() end

  p._row = row
  p._msgTarget = (row.host and row.host.name) and tostring(row.host.name) or nil
  local chName = WGA.ActivityChannelName and WGA.ActivityChannelName(row.id) or nil
  p._activityChannel = chName
  p._chatChannel = chName
  if WGA.SetActivityListenChannel then WGA.SetActivityListenChannel(chName) end

  if p.headTitle then
    p.headTitle:SetText(tostring(row.title or "活动详情"))
  end
  if p.chatTitle then
    p.chatTitle:SetText(chName and ("聊天 · " .. chName) or "聊天")
  end

  refreshRowSignLabel(p.signBtn)
  if canSignupActivity(row) then p.signBtn:Show() else p.signBtn:Hide() end
  if canMessageActivity(row) then p.msgBtn:Show() else p.msgBtn:Hide() end
  if p.shareBtn then
    p.shareBtn:Show()
  end
  if p.cancelActivityBtn then
    if canRemoveActivity(row) then
      p.cancelActivityBtn:Show()
      if p.leftScroll then
        p.leftScroll:ClearAllPoints()
        p.leftScroll:SetPoint("TOPLEFT", 8, -36)
        p.leftScroll:SetPoint("BOTTOMRIGHT", -8, 44)
      end
    else
      p.cancelActivityBtn:Hide()
      if p.leftScroll then
        p.leftScroll:ClearAllPoints()
        p.leftScroll:SetPoint("TOPLEFT", 8, -36)
        p.leftScroll:SetPoint("BOTTOMRIGHT", -8, 8)
      end
    end
  end
  local hostTools = canEditActivity(row)
  if p.editBtn then
    if hostTools then
      p.editBtn:Show()
      p.editBtn:ClearAllPoints()
      p.editBtn:SetPoint("TOPRIGHT", -10, -C.ACTIVITY_TOOL_PAD)
      if p.shareBtn then
        p.shareBtn:ClearAllPoints()
        p.shareBtn:SetPoint("RIGHT", p.editBtn, "LEFT", -6, 0)
      end
      if p.headTitle then
        p.headTitle:ClearAllPoints()
        p.headTitle:SetPoint("LEFT", p.backBtn, "RIGHT", 12, 0)
        p.headTitle:SetPoint("RIGHT", p.shareBtn or p.editBtn, "LEFT", -8, 0)
      end
    else
      p.editBtn:Hide()
      if p.shareBtn then
        p.shareBtn:ClearAllPoints()
        p.shareBtn:SetPoint("TOPRIGHT", -10, -C.ACTIVITY_TOOL_PAD)
      end
      if p.headTitle then
        p.headTitle:ClearAllPoints()
        p.headTitle:SetPoint("LEFT", p.backBtn, "RIGHT", 12, 0)
        p.headTitle:SetPoint("RIGHT", p.shareBtn or p, "LEFT", -8, 0)
        if not p.shareBtn then
          p.headTitle:SetPoint("RIGHT", -12, 0)
        end
      end
    end
  end

  paintDetailLeft(p, row)
  if p.leftBody and p.leftScroll then
    local h = 200
    if p.leftBody.GetStringHeight then
      h = p.leftBody:GetStringHeight() or 200
    end
    p.leftScroll:SetContentHeight(math.max(80, h + 16))
  end

  -- 打开详情时尝试加入活动频道（失败不阻断）
  if chName and WGA.JoinChatChannel then
    local ok, reason = WGA.JoinChatChannel(chName)
    if ok then
      p._chatChannel = chName
    elseif reason ~= "already" then
      print("|cff33ff99WGA|r 活动频道未自动加入（" .. tostring(reason) .. "），可在右侧手动加入")
    end
  end

  setDetailRightMode(p, "members")
  refreshDetailChat(p)
  p:Show()
  activeTab = "guild"
  activityViewOpen = true
  activityEmbedded = true
  syncMainTabs()
end

local function selectRow(row, rowBtn)
  if row then
    openActivityDetail(row, rowBtn)
    return
  end
  selectedId = nil
  if selectedRow then selectedRow:SetSelected(false) end
  selectedRow = nil
end

local function rowMatchesSearch(row, q)
  if not q or q == "" then return true end
  q = string.lower(q)
  local parts = {
    row.title,
    row.description,
    row.guild_name,
    row.category,
    row.status,
    row.schedule_mode,
    row.host and row.host.name,
  }
  if type(row.instances) == "table" then
    parts[#parts + 1] = instanceNames(row.instances)
    for _, id in ipairs(row.instances) do
      parts[#parts + 1] = id
    end
  end
  for _, part in ipairs(parts) do
    if type(part) == "string" and part ~= "" and string.find(string.lower(part), q, 1, true) then
      return true
    end
  end
  return false
end

function WGA.RefreshActivityUI()
  if not frame or not frame:IsShown() then return end
  if syncGuildPicker then syncGuildPicker() end
  if syncCategoryPicker then syncCategoryPicker() end
  if layoutActivityToolbar then layoutActivityToolbar() end
  if createOpen or activityDetailOpen or not activityViewOpen then return end
  if listHost then listHost:Show() end
  local rows = WGA.ActivityListRows and WGA.ActivityListRows(filterMode) or {}
  local q = searchQuery
  if searchBox and searchBox.GetText then
    q = tostring(searchBox:GetText() or ""):match("^%s*(.-)%s*$") or ""
    searchQuery = q
  end
  local filtered = {}
  for _, row in ipairs(rows) do
    local catOk = true
    if categoryFilter and categoryFilter ~= "" and categoryFilter ~= "all" then
      local cat = tostring(row.category or "custom")
      if cat == "" then cat = "custom" end
      catOk = cat == categoryFilter
    end
    local passAdv = true
    local okAdv, adv = pcall(rowPassesAdvancedFilter, row)
    if okAdv then passAdv = adv and true or false else passAdv = true end
    if catOk and passAdv and rowMatchesSearch(row, q) then
      filtered[#filtered + 1] = row
    end
  end
  pcall(sortActivityRows, filtered)
  rows = filtered
  -- 先布局（含队伍条）；失败也不要先 clearRows，否则列表会被清空后停住
  pcall(layoutListArea)
  clearRows()
  if not listEmptyText and listHost then
    listEmptyText = Widgets:Text(listHost, "body", "", "muted")
    listEmptyText:SetJustifyH("LEFT")
    listEmptyText:SetPoint("TOPLEFT", 8, -8)
    listEmptyText:SetPoint("TOPRIGHT", -8, -8)
    if listEmptyText.SetWordWrap then listEmptyText:SetWordWrap(true) end
  end
  if listEmptyText then
    if #rows == 0 then
      local viewName = WGA.GetActivityViewGuild and WGA.GetActivityViewGuild() or ""
      local n = type(WGADB) == "table" and type(WGADB.activity_cache) == "table" and #WGADB.activity_cache or 0
      listEmptyText:SetText(
        string.format(
          "暂无活动\n查看公会：%s\n缓存条数：%d\n可点「刷新」或切换顶部公会；需桌面已同步活动。",
          viewName ~= "" and viewName or "（未识别）",
          n
        )
      )
      listEmptyText:Show()
    else
      listEmptyText:Hide()
    end
  end
  -- 列表宽度跟随窗口实际宽度（缩放后行内容同步拉伸）
  local frameW = (frame and frame.GetWidth and frame:GetWidth()) or Theme.sizes.frameWidth
  local listW = frameW - Theme.sizes.inset * 2
  if filterPanelOpen then
    listW = listW - C.FILTER_PANEL_W - 8
  end
  local y = -2
  local rowH = math.max(Theme.sizes.rowHeight, 64)
  for i, row in ipairs(rows) do
    local b = rowButtons[i]
    if not b then
      b = Widgets:Row(listHost, listW, rowH)
      b:SetScript("OnClick", function(self)
        selectRow(self._row, self)
      end)
      local signBtn = Widgets:Button(b, "报·伤", 52, 22)
      signBtn:SetContained(true)
      signBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      signBtn:SetScript("OnClick", function(self, button)
        local parent = self:GetParent()
        local r = parent and parent._row
        if button == "RightButton" then
          cycleListSignupRole()
          for _, rb in ipairs(rowButtons) do
            if rb and rb.signBtn and rb.signBtn:IsShown() then
              refreshRowSignLabel(rb.signBtn)
            end
          end
          print("|cff33ff99WGA|r 报名职责 → " .. roleLabel(listSignupRole))
          return
        end
        doSignupForRow(r, parent)
      end)
      signBtn:SetScript("OnEnter", function(self)
        if GameTooltip then
          GameTooltip:SetOwner(self, "ANCHOR_TOP")
          GameTooltip:SetText("报名（" .. roleLabel(listSignupRole) .. "）", 1, 1, 1)
          GameTooltip:AddLine("左键报名 · 右键切换坦克/治疗/伤害", 0.7, 0.75, 0.8)
          GameTooltip:Show()
        end
      end)
      signBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      b.signBtn = signBtn

      local msgBtn = Widgets:Button(b, "发消息", 56, 22)
      msgBtn:SetScript("OnClick", function(self)
        local parent = self:GetParent()
        doMessageForRow(parent and parent._row)
      end)
      b.msgBtn = msgBtn

      local editBtn = Widgets:Button(b, "编辑", 52, 22)
      editBtn:SetScript("OnClick", function(self)
        local parent = self:GetParent()
        local r = parent and parent._row
        if not canEditActivity(r) then
          print("|cffff6666WGA|r 只能编辑自己发起的活动")
          return
        end
        WGA.ShowActivityEdit(r)
      end)
      b.editBtn = editBtn

      local removeBtn = Widgets:Button(b, "取消", 52, 22)
      removeBtn:SetScript("OnClick", function(self)
        local parent = self:GetParent()
        requestRemoveActivity(parent and parent._row)
      end)
      b.removeBtn = removeBtn
      rowButtons[i] = b
    end
    b._row = row
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, y)
    b:SetWidth(listW)
    b:SetHeight(rowH)
    b.title:SetText(tostring(row.title or "?"))
    local subParts = {
      syncPlain(row),
      categoryLabel(row.category),
      tostring(row.starts_at or (row.schedule_mode == "fill" and "组满开" or "")),
      instanceNames(row.instances),
    }
    if row.guild_name and tostring(row.guild_name) ~= "" then
      subParts[#subParts + 1] = tostring(row.guild_name)
    end
    if row.host and row.host.name then
      subParts[#subParts + 1] = "主持 " .. tostring(row.host.name)
    end
    do
      local party = collectGroupForRow(row)
      if type(party) == "table" and #party > 0 then
        local signedIn = 0
        local byKey = {}
        for _, m in ipairs(listSignedMembers(row)) do
          byKey[bareName(m.name):lower()] = true
        end
        for _, g in ipairs(party) do
          if byKey[bareName(g.name):lower()] then signedIn = signedIn + 1 end
        end
        if signedIn > 0 then
          subParts[#subParts + 1] = string.format("队伍 %d · 已报 %d", #party, signedIn)
        else
          subParts[#subParts + 1] = string.format("当前队伍 %d", #party)
        end
      end
    end
    local cleaned = {}
    for _, part in ipairs(subParts) do
      if type(part) == "string" and part ~= "" then
        cleaned[#cleaned + 1] = part
      end
    end
    b.sub:SetText(table.concat(cleaned, " · "))
    local paintOk, paintErr = pcall(paintListMemberIcons, b, row)
    if not paintOk and type(paintErr) == "string" and paintErr ~= "" then
      print("|cffff6666WGA|r 活动成员图标: " .. paintErr)
    end
    b:Show()
    y = y - (rowH + Theme.sizes.gap)
  end
  if #rows == 0 then
    selectRow(nil, nil)
  end
end

local function setToolbarVisible(vis)
  for _, btn in ipairs(toolbarFrames) do
    if vis then btn:Show() else btn:Hide() end
  end
end

syncMainTabs = function()
  if mainTabBar and mainTabBar.SetSelected then
    mainTabBar:SetSelected(activeTab)
    return
  end
  for id, btn in pairs(mainTabButtons) do
    if btn.SetSelected then btn:SetSelected(id == activeTab) end
  end
end

local function hideAllContent()
  createOpen = false
  activityDetailOpen = false
  activityViewOpen = false
  activityEmbedded = false
  if createPanel then createPanel:Hide() end
  if charsPanel then charsPanel:Hide() end
  if guildPanel then guildPanel:Hide() end
  if WGA.HideSettingsPanel then WGA.HideSettingsPanel() end
  if WGA.HideEnchantOrdersPanel then WGA.HideEnchantOrdersPanel() end
  if WGA.HideCharityPanel then WGA.HideCharityPanel() end
  if chatPanel then chatPanel:Hide() end
  if WGA.HideLfgPanel then WGA.HideLfgPanel() end
  if listHost then listHost:Hide() end
  if detailPanel then detailPanel:Hide() end
  if listActionBar then listActionBar:Hide() end
  if filterPanel then filterPanel:Hide() end
  if partyBar then partyBar:Hide() end
  if hideShareMenu then hideShareMenu() end
  setToolbarVisible(false)
end

raiseActivityFrames = function()
  local level = 20
  if guildPanel and guildPanel.GetFrameLevel then
    level = (guildPanel:GetFrameLevel() or 1) + 8
  end
  local frames = { listHost, detailPanel, createPanel, filterPanel, listActionBar, guildPickerBtn, categoryPickerBtn, searchBox and (searchBox._paper or searchBox) }
  if frame then
    frames[#frames + 1] = frame.createActBtn
    frames[#frames + 1] = frame.filterToggleBtn
    frames[#frames + 1] = frame.refreshBtn
  end
  for _, fr in ipairs(frames) do
    if fr and fr.SetFrameLevel then fr:SetFrameLevel(level) end
  end
end

local function applyActivityListView()
  hideAllContent()
  activeTab = "guild"
  activityViewOpen = true
  activityEmbedded = true
  activityDetailOpen = false
  syncMainTabs()
  if not guildPanel and frame and WGA.MountGuildPanel then
    guildPanel = WGA.MountGuildPanel(frame)
  end
  if guildPanel then
    guildPanel:Show()
    if WGA.ShowGuildActivityHost then WGA.ShowGuildActivityHost() end
    if WGA.RefreshGuildPanel then WGA.RefreshGuildPanel() end
  end
  setToolbarVisible(true)
  if syncGuildPicker then syncGuildPicker() end
  if syncCategoryPicker then syncCategoryPicker() end
  if layoutActivityToolbar then layoutActivityToolbar() end
  layoutActivityPanels()
  if listHost then
    layoutListArea()
    listHost:Show()
  end
  if detailPanel then detailPanel:Hide() end
  if listActionBar then listActionBar:Hide() end
  if filterPanelOpen and filterPanel then
    filterPanel:Show()
  end
  raiseActivityFrames()
  WGA.RefreshActivityUI()
end

function WGA.SetMainTab(tabId)
  local f = createFrame()
  if not f then return end
  if tabId == "activity" then
    if WGA.SetGuildInnerTab then WGA.SetGuildInnerTab("activity") end
    tabId = "guild"
  end
  if tabId ~= "lfg" and tabId ~= "charity" and tabId ~= "orders" and tabId ~= "chat" and tabId ~= "chars" and tabId ~= "guild" and tabId ~= "settings" then
    tabId = "lfg"
  end
  -- 订单/角色/公益/公会只在大窗存在：小窗下先切回大窗，再进页签
  if compactWindow and (tabId == "orders" or tabId == "chars" or tabId == "charity" or tabId == "guild") then
    rememberWindowSize(f)
    compactWindow = false
    rememberCompactWindow(false)
    applyCompactLayout(f)
  end
  -- 其余非寻求组队页签在小窗仍回落寻求组队
  if compactWindow and tabId ~= "lfg" then
    tabId = "lfg"
  end
  activeTab = tabId
  -- 小窗固定只看寻求组队：别把「大窗上次的模块」覆盖成 lfg
  if not compactWindow then rememberMainTab(tabId) end
  if not f:IsShown() then
    -- 显示窗口会走 OnShow，由它按「重开窗口」恢复上次页面
    f:Show()
    return
  end

  if tabId == "guild" and WGA.GetGuildInnerTab and WGA.GetGuildInnerTab() == "activity" then
    if WGA.CurrentGuildName and WGA.CurrentGuildName() then
      applyActivityListView()
      return
    end
  end

  hideAllContent()
  syncMainTabs()

  if tabId == "lfg" then
    if WGA.MountLfgPanel then
      local p = WGA.MountLfgPanel(f)
      if p then p:Show() end
    end
    if WGA.RefreshLfgPanel then WGA.RefreshLfgPanel() end
  elseif tabId == "charity" then
    if WGA.ShowCharityPanel then WGA.ShowCharityPanel(f) end
  elseif tabId == "orders" then
    if WGA.ShowEnchantOrdersPanel then WGA.ShowEnchantOrdersPanel(f) end
  elseif tabId == "chat" then
    if not chatPanel and WGA.MountChatHubPanel then
      chatPanel = WGA.MountChatHubPanel(f)
    end
    if chatPanel then
      chatPanel:Show()
      if WGA.RefreshChatHub then WGA.RefreshChatHub() end
    end
    if WGA.RefreshChatTabBadge then WGA.RefreshChatTabBadge() end
  elseif tabId == "chars" then
    -- 每次从其它页签进入/重开窗口都回到当前登录角色；就地刷新不调用这个
    if WGA.SelectCharsSelfNext then WGA.SelectCharsSelfNext() end
    if WGA.PrepareCharsEnter then
      WGA.PrepareCharsEnter(charsWindowOpening and "restore" or "details")
    end
    if not charsPanel and WGA.MountCharsPanel then
      charsPanel = WGA.MountCharsPanel(f)
    end
    if charsPanel then
      charsPanel:Show()
      if WGA.RefreshCharsPanel then WGA.RefreshCharsPanel() end
    end
  elseif tabId == "guild" then
    if not guildPanel and WGA.MountGuildPanel then
      guildPanel = WGA.MountGuildPanel(f)
    end
    if guildPanel then
      guildPanel:Show()
      local inner = WGA.GetGuildInnerTab and WGA.GetGuildInnerTab() or "members"
      local inGuild = WGA.CurrentGuildName and WGA.CurrentGuildName()
      if inner == "activity" and not inGuild then
        -- 未入会时活动列表不打开，但仍停在「公会活动」，并说明原因
        if guildPanel.detailHost then guildPanel.detailHost:Show() end
        if guildPanel.innerTabs then guildPanel.innerTabs:SetSelected("activity") end
      elseif WGA.ShowGuildMembersHost then
        WGA.ShowGuildMembersHost()
      end
      if WGA.RefreshGuildPanel then WGA.RefreshGuildPanel() end
    end
  elseif tabId == "settings" then
    if WGA.ShowSettingsPanel then WGA.ShowSettingsPanel(f) end
  end
  if WGA.ApplyBgListeners then pcall(WGA.ApplyBgListeners) end
end

function WGA.IsMainTabVisible(tabId)
  return frame and frame:IsShown() and activeTab == tabId and true or false
end

function WGA.ShowActivityList()
  if WGA.SetGuildInnerTab then WGA.SetGuildInnerTab("activity") end
  WGA.SetMainTab("guild")
end

function WGA.ActivityViewOpen()
  return activityViewOpen and true or false
end

local function findActivityInCache(id)
  if id == nil then return nil end
  if type(WGADB) ~= "table" or type(WGADB.activity_cache) ~= "table" then return nil end
  local want = tostring(id)
  for _, a in ipairs(WGADB.activity_cache) do
    if type(a) == "table" and tostring(a.id) == want then return a end
  end
  return nil
end

leaveActivityForm = function(afterSave)
  local ret = editReturnRow
  local editId = createPanel and createPanel.editId
  editReturnRow = nil
  createOpen = false
  if createPanel then createPanel:Hide() end
  -- 仅从详情进入编辑时回到详情
  if ret then
    local target = ret
    if afterSave and editId then
      target = findActivityInCache(editId) or ret
    end
    if target and openActivityDetail then
      openActivityDetail(target, nil)
      return
    end
  end
  WGA.ShowActivityList()
end

function WGA.ShowActivityCreate()
  local f = createFrame()
  if not f then return end
  activeTab = "guild"
  if WGA.SetGuildInnerTab then WGA.SetGuildInnerTab("activity") end
  syncMainTabs()
  hideAllContent()
  activityViewOpen = true
  activityEmbedded = true
  if not guildPanel and WGA.MountGuildPanel then
    guildPanel = WGA.MountGuildPanel(f)
  end
  if guildPanel then
    guildPanel:Show()
    if WGA.ShowGuildActivityHost then WGA.ShowGuildActivityHost() end
  end
  createOpen = true
  editReturnRow = nil
  local ok, cpOrErr = pcall(ensureCreatePanel, f)
  if not ok then
    print("|cffff6666WGA|r 打开创建页失败: " .. tostring(cpOrErr))
    createOpen = false
    return
  end
  local cp = cpOrErr
  layoutCreatePanel()
  raiseActivityFrames()
  if cp.ResetForm then
    local rok, rerr = pcall(function() cp:ResetForm() end)
    if not rok then
      print("|cffff6666WGA|r 重置创建表单失败: " .. tostring(rerr))
    end
  end
  cp:Show()
  if not f:IsShown() then f:Show() end
end

function WGA.ShowActivityEdit(row, returnToDetail)
  if not canEditActivity(row) then
    print("|cffff6666WGA|r 只能编辑自己发起的活动")
    return
  end
  local f = createFrame()
  if not f then return end
  activeTab = "guild"
  if WGA.SetGuildInnerTab then WGA.SetGuildInnerTab("activity") end
  syncMainTabs()
  -- 先记下返回目标，再 hide（hide 会清详情态）
  editReturnRow = returnToDetail and row or nil
  hideAllContent()
  activityViewOpen = true
  activityEmbedded = true
  if not guildPanel and WGA.MountGuildPanel then
    guildPanel = WGA.MountGuildPanel(f)
  end
  if guildPanel then
    guildPanel:Show()
    if WGA.ShowGuildActivityHost then WGA.ShowGuildActivityHost() end
  end
  createOpen = true
  local ok, cpOrErr = pcall(ensureCreatePanel, f)
  if not ok then
    print("|cffff6666WGA|r 打开编辑页失败: " .. tostring(cpOrErr))
    createOpen = false
    editReturnRow = nil
    return
  end
  local cp = cpOrErr
  layoutCreatePanel()
  raiseActivityFrames()
  local lok, lerr = pcall(function() cp:LoadFromActivity(row) end)
  if not lok then
    print("|cffff6666WGA|r 载入活动失败: " .. tostring(lerr))
    createOpen = false
    editReturnRow = nil
    return
  end
  cp:Show()
  if not f:IsShown() then f:Show() end
end

function WGA.OpenActivitySettings()
  local f = createFrame()
  if not f then return end
  -- 小窗没有页签栏：先切回大窗，再进「设置」页签
  if compactWindow then
    rememberWindowSize(f)
    compactWindow = false
    rememberCompactWindow(false)
    applyCompactLayout(f)
  end
  if not f:IsShown() then f:Show() end
  WGA.SetMainTab("settings")
end

function WGA.OpenLfgCompactWindow()
  local f = createFrame()
  if not f then return end
  if not compactWindow then
    rememberWindowSize(f)
    compactWindow = true
    rememberCompactWindow(true)
    applyCompactLayout(f)
  end
  if activeTab ~= "lfg" then
    WGA.SetMainTab("lfg")
  elseif WGA.RefreshLfgPanel then
    WGA.RefreshLfgPanel()
  end
  if not f:IsShown() then f:Show() end
end

function WGA.OpenCharitySettings()
  WGA.OpenActivitySettings()
  if WGA.SelectSettingsGroup then WGA.SelectSettingsGroup("charity") end
end

function WGA.OpenCharsPage()
  local f = createFrame()
  if not f then return end
  if not f:IsShown() then f:Show() end
  WGA.SetMainTab("chars")
end

-- 小窗品牌字标右侧的缩放提示：淡灰小字；宽度不够时逐字截断加「…」，不换行
local COMPACT_HINT_TEXT = "拖动边缘可缩放"

local function setCompactHintText(fs, avail)
  fs:SetText(COMPACT_HINT_TEXT)
  if (fs:GetStringWidth() or 0) <= avail then
    fs:Show()
    return
  end
  local chars, i = {}, 1
  while i <= #COMPACT_HINT_TEXT do
    local b = string.byte(COMPACT_HINT_TEXT, i)
    local n = 1
    if b >= 0xF0 then n = 4
    elseif b >= 0xE0 then n = 3
    elseif b >= 0xC0 then n = 2
    end
    chars[#chars + 1] = COMPACT_HINT_TEXT:sub(i, i + n - 1)
    i = i + n
    fs:SetText(table.concat(chars) .. "…")
    if (fs:GetStringWidth() or 0) > avail then
      chars[#chars] = nil
      break
    end
  end
  if #chars == 0 then
    fs:Hide()
    return
  end
  fs:Show()
  fs:SetText(table.concat(chars) .. "…")
end

updateCompactResizeHint = function(f)
  f = f or frame
  if not f or not f.compactResizeHint then return end
  local fs, hit = f.compactResizeHint, f.compactResizeHintHit
  if not compactWindow then
    fs:Hide()
    if hit then hit:Hide() end
    return
  end
  -- 可用宽度 = 窗口宽 - 左侧（logo / WGA / 寻求组队）- 右侧（设置 / 切换按钮 / 关闭）
  local fw = (f.GetWidth and f:GetWidth()) or 0
  local tw = (f.title and f.title:GetStringWidth()) or 0
  local lw = (f.compactLabel and f.compactLabel:GetStringWidth()) or 0
  local bw = (windowToggleBtn and windowToggleBtn:GetWidth()) or 88
  local sw = (f.settingsBtn and f.settingsBtn:GetWidth()) or 64
  local left = Theme.sizes.inset + 28 + 8 + tw + 10 + lw + 10
  local right = 10 + sw + 8 + bw + 8 + 24 + 12
  setCompactHintText(fs, fw - left - right)
  if hit then
    if fs:IsShown() then
      hit:SetWidth(math.max(1, fs:GetStringWidth() or 0))
      hit:Show()
    else
      hit:Hide()
    end
  end
end

--- 小窗口 / 大窗口切换：尺寸、顶栏 Tab、LFG 工具栏保持一致
applyCompactLayout = function(f)
  f = f or frame
  if not f then return end
  if compactWindow then
    applyWindowSize(f, true)
    if mainTabBar then mainTabBar:Hide() end
    if windowToggleBtn then windowToggleBtn:SetSelected(true) end
    if activeTab ~= "lfg" then
      WGA.SetMainTab("lfg")
    elseif WGA.RefreshLfgPanel then
      WGA.RefreshLfgPanel()
    end
  else
    applyWindowSize(f, false)
    if windowToggleBtn then windowToggleBtn:SetSelected(false) end
    layoutHeaderTabs(f)
  end
  if f.compactLabel then
    if compactWindow then f.compactLabel:Show() else f.compactLabel:Hide() end
  end
  -- 标题栏「设置」入口只在小窗出现（大窗走页签栏）
  if f.settingsBtn then
    if compactWindow then f.settingsBtn:Show() else f.settingsBtn:Hide() end
  end
  updateCompactResizeHint(f)
  -- 按钮文案随当前模式：小窗显示「完整窗口」，大窗显示「寻求组队」
  if windowToggleBtn then
    setButtonLabel(windowToggleBtn, compactWindow and "完整窗口" or "寻求组队")
  end
  if WGA.SetLfgCompactMode then
    WGA.SetLfgCompactMode(compactWindow)
  end
end

-- 缩放过程中收紧布局：拖拽时合并成一次，避免每一帧都重画列表
local resizeLayoutPending = false
local resizeTicker

local function applyWindowResizeLayout()
  local f = frame
  if not f or not f:IsShown() then return end
  if layoutActivityToolbar then layoutActivityToolbar() end
  if compactWindow then
    updateCompactResizeHint(f)
    if WGA.RefreshLfgPanel then WGA.RefreshLfgPanel() end
    return
  end
  if activeTab == "charity" then
    if WGA.RefreshCharityPanel then WGA.RefreshCharityPanel() end
  elseif activeTab == "lfg" then
    if WGA.RefreshLfgPanel then WGA.RefreshLfgPanel() end
  elseif activeTab == "chat" then
    if WGA.RefreshChatHub then WGA.RefreshChatHub() end
  elseif activeTab == "chars" then
    if WGA.RefreshCharsPanel then WGA.RefreshCharsPanel() end
  elseif activeTab == "guild" then
    if WGA.RefreshGuildPanel then WGA.RefreshGuildPanel() end
    if activityViewOpen and WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
  end
  if WGA.RefreshLfgFilterPosition then WGA.RefreshLfgFilterPosition() end
end

local function runWindowResizeLayout()
  resizeLayoutPending = false
  applyWindowResizeLayout()
end

local function scheduleWindowResizeLayout()
  if resizeLayoutPending then return end
  resizeLayoutPending = true
  if C_Timer and C_Timer.After then
    C_Timer.After(0.12, runWindowResizeLayout)
    return
  end
  if not resizeTicker then
    resizeTicker = CreateFrame("Frame")
    resizeTicker:Hide()
    resizeTicker:SetScript("OnUpdate", function(self, elapsed)
      self.elapsed = (self.elapsed or 0) + elapsed
      if (self.elapsed or 0) >= 0.12 then
        self.elapsed = 0
        self:Hide()
        runWindowResizeLayout()
      end
    end)
  end
  resizeTicker.elapsed = 0
  resizeTicker:Show()
end

createFrame = function()
  if frame then return frame end
  if not Theme or not Widgets then
    print("|cffff6666WGA|r 主题未加载")
    return nil
  end
  compactWindow = loadCompactWindow()

  local f = Widgets:Shell("WGAActivityFrame", UIParent)
  f.title:SetText("WGA")
  f:Hide()
  -- 首帧按存档里当前模式的尺寸摆好，并同步最小尺寸
  applyWindowSize(f, compactWindow)

  -- 品牌 Logo + 标题：相对顶栏垂直居中（勿再用 TOP 偏移，易偏上/偏下）
  if f.logo then
    f.logo:ClearAllPoints()
    f.logo:SetPoint("LEFT", f.header, "LEFT", Theme.sizes.inset, 0)
  end
  f.title:ClearAllPoints()
  f.title:SetHeight(28)
  if f.title.SetJustifyV then f.title:SetJustifyV("MIDDLE") end
  if f.logo then
    f.title:SetPoint("LEFT", f.logo, "RIGHT", 8, 0)
    f.title:SetPoint("TOP", f.logo, "TOP", 0, 0)
    f.title:SetPoint("BOTTOM", f.logo, "BOTTOM", 0, 0)
  else
    f.title:SetPoint("LEFT", f.header, "LEFT", Theme.sizes.inset, 0)
  end
  -- 小窗：logo / WGA 字样右侧标「寻求组队」，与 WGA 字样同款式，作为品牌字标的一部分
  f.compactLabel = Widgets:Text(f.header, "title", "寻求组队", "text")
  f.compactLabel:SetHeight(28)
  if f.compactLabel.SetJustifyV then f.compactLabel:SetJustifyV("MIDDLE") end
  f.compactLabel:SetPoint("LEFT", f.title, "RIGHT", 10, 0)
  f.compactLabel:Hide()

  -- 顶栏 MUI Tabs（连续条 + 底指示线，非独立按钮）
  mainTabBar = Widgets:TabBar(f.header, C.MAIN_TABS)
  mainTabBar:SetFrameLevel((f.header:GetFrameLevel() or 1) + 6)
  mainTabBar:OnChange(function(id)
    hideActivityMenus()
    WGA._charsReturnTab = nil
    WGA._charsFocusName = nil
    WGA._charsFocusRealm = nil
    WGA.SetMainTab(id)
  end)
  for _, opt in ipairs(C.MAIN_TABS) do
    mainTabButtons[opt.id] = mainTabBar:GetTab(opt.id)
  end
  -- 须在 frame 全局赋值前用本地 f 布局，否则 Tab 不锚点
  layoutHeaderTabs(f)
  syncMainTabs()
  if WGA.RefreshEnchantTabBadge then pcall(WGA.RefreshEnchantTabBadge) end

  if f.close then
    f.close:ClearAllPoints()
    f.close:SetPoint("RIGHT", f.header, "RIGHT", -12, 0)
  end

  -- 关闭按钮左侧：小窗 / 大窗切换（文案随当前模式变化，宽度容纳「完整窗口」「寻求组队」）
  windowToggleBtn = Widgets:Button(f.header, compactWindow and "完整窗口" or "寻求组队", 88, 24)
  windowToggleBtn:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
  windowToggleBtn:SetFrameLevel((f.header:GetFrameLevel() or 1) + 7)
  windowToggleBtn:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if compactWindow then
      GameTooltip:SetText("完整窗口", 1, 1, 1)
      GameTooltip:AddLine("切换到完整窗口：寻求组队、公益、角色、订单、聊天、公会与设置。", 0.7, 0.75, 0.8, true)
    else
      GameTooltip:SetText("寻求组队", 1, 1, 1)
      GameTooltip:AddLine("切换到小窗口：只保留寻求组队列表。", 0.7, 0.75, 0.8, true)
    end
    GameTooltip:Show()
  end)
  windowToggleBtn:HookScript("OnLeave", function(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  windowToggleBtn:SetScript("OnClick", function()
    -- 先存下当前模式的尺寸，再切换
    rememberWindowSize(f)
    compactWindow = not compactWindow
    rememberCompactWindow(compactWindow)
    applyCompactLayout(f)
    -- 回到大窗：恢复切到小窗前所在的模块（小窗不写 last_main_tab，所以这里读得到）
    if not compactWindow then
      local prev = loadLastMainTab()
      if prev ~= activeTab then WGA.SetMainTab(prev) end
    end
  end)
  windowToggleBtn:SetSelected(compactWindow)
  f.windowToggleBtn = windowToggleBtn

  -- 关闭钮左侧第二个按钮：设置（仅小窗保留入口，点它切回大窗并进设置页签）
  local settingsBtn = Widgets:Button(f.header, "设置", 64, 24)
  settingsBtn:SetPoint("RIGHT", windowToggleBtn, "LEFT", -8, 0)
  settingsBtn:SetFrameLevel((f.header:GetFrameLevel() or 1) + 7)
  settingsBtn:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("设置", 1, 1, 1)
    GameTooltip:AddLine("切换到完整窗口并打开设置页签。", 0.7, 0.75, 0.8, true)
    GameTooltip:Show()
  end)
  settingsBtn:HookScript("OnLeave", function(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  settingsBtn:SetScript("OnClick", function()
    hideActivityMenus()
    if WGA.OpenActivitySettings then WGA.OpenActivitySettings() end
  end)
  settingsBtn:Hide()
  f.settingsBtn = settingsBtn

  -- 小窗：字标右侧「拖动边缘可缩放」提示（淡灰小字，大窗隐藏；悬停显示完整说明）
  f.compactResizeHint = Widgets:Text(f.header, "small", COMPACT_HINT_TEXT, "muted")
  local hintFs = f.compactResizeHint
  hintFs:SetJustifyH("LEFT")
  hintFs:SetWordWrap(false)
  if hintFs.SetNonSpaceWrap then hintFs:SetNonSpaceWrap(false) end
  hintFs:SetPoint("LEFT", f.compactLabel, "RIGHT", 10, 0)
  hintFs:SetPoint("RIGHT", settingsBtn, "LEFT", -10, 0)
  hintFs:Hide()
  local hintHit = CreateFrame("Frame", nil, f.header)
  hintHit:SetPoint("LEFT", hintFs, "LEFT", 0, 0)
  hintHit:SetHeight(18)
  hintHit:SetWidth(1)
  hintHit:SetFrameLevel((f.header:GetFrameLevel() or 1) + 6)
  hintHit:EnableMouse(true)
  hintHit:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("拖动边缘可缩放", 1, 1, 1)
    GameTooltip:AddLine("拖动窗口四边或四角可调整大小；小窗与大窗会分别记住各自的尺寸。", 0.7, 0.75, 0.8, true)
    GameTooltip:Show()
  end)
  hintHit:SetScript("OnLeave", function(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  hintHit:Hide()
  f.compactResizeHintHit = hintHit

  -- 活动工具行：公会 | 类型 | 搜索（自适应拉伸） | 创建公会活动 | 刷新 | 筛选（高度对齐详情「返回活动」行）
  local filterY = -activityToolTop()

  guildPickerBtn = Widgets:Button(f, "选择公会", 110, C.ACTIVITY_TOOL_BTN_H)
  guildPickerBtn:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
  Widgets:AttachCaret(guildPickerBtn, 12)
  guildPickerBtn:SetScript("OnClick", function()
    if guildMenu and guildMenu:IsShown() then
      hideGuildMenu()
    else
      openGuildMenu()
    end
  end)

  categoryPickerBtn = Widgets:Button(f, "全部类型", 100, C.ACTIVITY_TOOL_BTN_H)
  categoryPickerBtn:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
  Widgets:AttachCaret(categoryPickerBtn, 12)
  categoryPickerBtn:SetScript("OnClick", function()
    if categoryMenu and categoryMenu:IsShown() then
      hideCategoryMenu()
    else
      openCategoryMenu()
    end
  end)

  searchBox = Widgets:Input(f, 180, C.ACTIVITY_TOOL_BTN_H)
  searchBox._hint = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  searchBox._hint:SetPoint("LEFT", 0, 0)
  searchBox._hint:SetPoint("RIGHT", -2, 0)
  searchBox._hint:SetJustifyH("LEFT")
  searchBox._hint:SetWordWrap(false)
  searchBox._hint:SetText("搜索")
  Theme:ApplyText(searchBox._hint, "muted")
  if searchBox.SetText then searchBox:SetText("") end
  searchBox:SetScript("OnTextChanged", function(self, userInput)
    searchQuery = tostring(self:GetText() or ""):match("^%s*(.-)%s*$") or ""
    if self._hint then
      if searchQuery:match("%S") then self._hint:Hide() else self._hint:Show() end
    end
    if userInput == false then return end
    if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
  end)
  searchBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
  end)
  f.searchBox = searchBox

  local createActBtn = Widgets:Button(f, "创建公会活动", 112, C.ACTIVITY_TOOL_BTN_H)
  createActBtn:SetContained(true)
  createActBtn:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
  createActBtn:SetScript("OnClick", function()
    hideActivityMenus()
    if WGA.CheckGuildScope then WGA.CheckGuildScope() end
    if not (WGA.GuildScopeReady and WGA.GuildScopeReady()) then
      print("|cffff6666WGA|r 公会名尚未读到，请先打开公会面板或 /wga snapshot 后再试")
      return
    end
    local viewName = WGA.GetActivityViewGuild and WGA.GetActivityViewGuild() or nil
    local curName = WGA.CurrentGuildName and WGA.CurrentGuildName() or nil
    if viewName and curName and string.lower(viewName) ~= string.lower(curName) then
      print("|cff33ff99WGA|r 将以本角色公会「" .. curName .. "」创建（当前正在查看「" .. viewName .. "」）")
    end
    WGA.ShowActivityCreate()
  end)
  f.createActBtn = createActBtn

  local filterToggle = Widgets:Button(f, "筛选", 64, C.ACTIVITY_TOOL_BTN_H)
  filterToggle:SetPoint("TOPRIGHT", -Theme.sizes.inset, filterY)
  filterToggle:SetScript("OnClick", function()
    hideActivityMenus()
    ensureFilterPanel(f)
    setFilterPanelOpen(not filterPanelOpen)
  end)
  f.filterToggleBtn = filterToggle
  filterToggle:SetSelected(false)

  local refreshBtn = Widgets:Button(f, "刷新", 64, C.ACTIVITY_TOOL_BTN_H)
  refreshBtn:SetContained(true)
  refreshBtn:SetPoint("RIGHT", filterToggle, "LEFT", -6, 0)
  refreshBtn:SetScript("OnClick", function()
    hideActivityMenus()
    if WGA.ActivityLoadFromJsonStrings then
      WGA.ActivityLoadFromJsonStrings()
    end
    WGA.RefreshActivityUI()
    print("|cff33ff99WGA|r 活动列表已刷新（读取桌面回写缓存）")
  end)
  f.refreshBtn = refreshBtn

  syncGuildPicker()
  syncCategoryPicker()
  layoutActivityToolbar()

  toolbarFrames = {
    guildPickerBtn,
    categoryPickerBtn,
    searchBox._paper or searchBox,
    createActBtn,
    filterToggle,
    refreshBtn,
  }

  -- 保留空壳避免旧引用报错；队伍信息只画在活动项成员槽上
  partyBar = CreateFrame("Frame", nil, f)
  partyBar:Hide()

  listHost = CreateFrame("Frame", nil, f)
  listHost:SetPoint("TOPLEFT", activityLeft(), -activityContentTop())
  listHost:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset + 36)

  ensureDetail(f)
  ensureFilterPanel(f)

  f:SetScript("OnShow", function()
    hideActivityMenus()
    applyCompactLayout(f)
    if WGA.CheckGuildScope then WGA.CheckGuildScope() end
    if syncGuildPicker then syncGuildPicker() end
    if syncCategoryPicker then syncCategoryPicker() end
    if layoutActivityToolbar then layoutActivityToolbar() end
    if createOpen and activityViewOpen then
      return
    end
    charsWindowOpening = true
    WGA.SetMainTab(activeTab or loadLastMainTab())
    charsWindowOpening = false
    -- 关窗时 LFG 筛选浮层被收起，重开要按保存的筛选状态一起恢复（按钮与浮层保持一致）
    if WGA.RefreshLfgFilterPosition then WGA.RefreshLfgFilterPosition() end
  end)
  f:SetScript("OnHide", function()
    rememberWindowSize(f)
    hideActivityMenus()
    if WGA.HideSettingsPanel then WGA.HideSettingsPanel() end
    if WGA.HideLfgMenus then WGA.HideLfgMenus() end
    if WGA.ApplyBgListeners then pcall(WGA.ApplyBgListeners) end
  end)

  -- 拖拽缩放：尺寸变化后统一重排（合并成一次）；缩放结束写入存档
  f:SetScript("OnSizeChanged", function()
    if applyingWindowSize then return end
    scheduleWindowResizeLayout()
  end)
  f._onResizeDone = function()
    rememberWindowSize(f)
    if WGA.RefreshLfgFilterPosition then WGA.RefreshLfgFilterPosition() end
  end
  f:HookScript("OnDragStop", function()
    if WGA.RefreshLfgFilterPosition then WGA.RefreshLfgFilterPosition() end
  end)

  -- 切换皮肤：按当前页签重画业务内容（控件底色/文字已由 Theme 统一重刷）
  if Theme and Theme.OnSkinChange then
    Theme:OnSkinChange(function()
      local host = frame
      if not host or not host:IsShown() then return end
      if detailPanel and detailPanel:IsShown() and detailPanel._row then
        paintDetailLeft(detailPanel, detailPanel._row)
        local mode = detailPanel._rightMode
        if mode == "members" or mode == "review" then
          refreshRosterList(detailPanel, mode)
        end
      end
      if compactWindow then
        updateCompactResizeHint(host)
        if WGA.RefreshLfgPanel then WGA.RefreshLfgPanel() end
        return
      end
      if activeTab == "charity" then
        if WGA.RefreshCharityPanel then WGA.RefreshCharityPanel() end
      elseif activeTab == "lfg" then
        if WGA.RefreshLfgPanel then WGA.RefreshLfgPanel() end
      elseif activeTab == "chat" then
        if WGA.RefreshChatHub then WGA.RefreshChatHub() end
      elseif activeTab == "chars" then
        if WGA.RefreshCharsPanel then WGA.RefreshCharsPanel() end
      elseif activeTab == "guild" then
        if WGA.RefreshGuildPanel then WGA.RefreshGuildPanel() end
        if activityViewOpen and WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
      elseif activeTab == "settings" then
        if WGA.RefreshSettingsPanel then WGA.RefreshSettingsPanel() end
      end
      if WGA.RefreshLfgFilterPosition then WGA.RefreshLfgFilterPosition() end
    end)
  end

  if UISpecialFrames then
    local found = false
    for _, n in ipairs(UISpecialFrames) do
      if n == "WGAActivityFrame" then found = true break end
    end
    if not found then table.insert(UISpecialFrames, "WGAActivityFrame") end
  end

  -- 首帧即按持久化的小窗状态摆好，避免先闪一下大窗
  if compactWindow then
    if mainTabBar then mainTabBar:Hide() end
    if settingsBtn then settingsBtn:Show() end
    if WGA.SetLfgCompactMode then WGA.SetLfgCompactMode(true) end
  end

  frame = f
  return f
end

function WGA.ToggleActivityUI()
  local ok, fOrErr = pcall(createFrame)
  if not ok then
    print("|cffff6666WGA|r 打开主界面失败: " .. tostring(fOrErr))
    return
  end
  local f = fOrErr
  if not f then return end
  if f:IsShown() then
    f:Hide()
  else
    f:Show()
  end
end

function WGA.InitActivityUI()
  activeTab = loadLastMainTab()
  if WGA.OnGuildScopeChanged then
    WGA.OnGuildScopeChanged(function()
      if frame and frame:IsShown() then
        WGA.RefreshActivityUI()
      end
    end)
  end
  if not groupEventFrame and CreateFrame then
    groupEventFrame = CreateFrame("Frame")
    groupEventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    groupEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    groupEventFrame:SetScript("OnEvent", function()
      groupCache = nil
      if not frame or not frame:IsShown() then return end
      if activityDetailOpen and detailPanel and detailPanel:IsShown() and detailPanel._row then
        paintDetailLeft(detailPanel, detailPanel._row)
        if detailPanel._rightMode == "members" or detailPanel._rightMode == "review" then
          refreshRosterList(detailPanel, detailPanel._rightMode)
        end
        return
      end
      if layoutListArea then layoutListArea() end
      if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
    end)
  end
end
