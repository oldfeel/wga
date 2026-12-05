--[[ 本会活动 UI：自研 Theme/Widgets（观感参考 DF LibHUI）]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local frame
local listHost
local filterMode = "all"
local searchQuery = ""
local searchBox
local selectedId
local createOpen = false
local createPanel
local settingsPanel
local charsPanel
local guildPanel
local detailPanel
local statusText
local filterButtons = {}
local rowButtons = {}
local selectedRow
local toolbarFrames = {}
local mainTabButtons = {}
local activeTab = "activity"
local createFrame
local listActionBar
local filterPanel
local filterPanelOpen = false
local FILTER_PANEL_W = 268
local MAX_LIST_MEMBER_ICONS = 8
local guildMenu
local guildPickerBtn
local syncGuildPicker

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

local function openGuildMenu()
  if not guildPickerBtn then return end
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

local function layoutHeaderTabs()
  if not guildPickerBtn then return end
  local prev = guildPickerBtn
  -- 固定顺序，避免宽度变化后 Tab 叠在公会按钮下面
  local order = { "activity", "chars", "guild", "settings" }
  for _, id in ipairs(order) do
    local btn = mainTabButtons[id]
    if btn then
      btn:ClearAllPoints()
      btn:SetPoint("LEFT", prev, "RIGHT", 6, 0)
      btn:SetFrameLevel((guildPickerBtn:GetFrameLevel() or 1) + 2)
      btn:Show()
      prev = btn
    end
  end
end

syncGuildPicker = function()
  if not guildPickerBtn then return end
  local viewName = WGA.GetActivityViewGuild and WGA.GetActivityViewGuild() or nil
  local label
  if viewName and viewName ~= "" then
    -- 公会名完整显示；右侧用图标代替「v」字符
    label = viewName
  else
    label = "选择公会"
  end
  setButtonLabel(guildPickerBtn, label)
  if Widgets and Widgets.AttachCaret then
    Widgets:AttachCaret(guildPickerBtn, 12)
  end
  local maxW = 280
  -- 左内边距 + 文字 + 图标区
  local pad = 8 + 4 + 12 + 6
  local w = 100
  if guildPickerBtn.label and guildPickerBtn.label.GetStringWidth then
    local need = (guildPickerBtn.label:GetStringWidth() or 72) + pad
    if need > maxW and viewName and viewName ~= "" then
      label = truncateGuildLabel(viewName, 16)
      setButtonLabel(guildPickerBtn, label)
      need = (guildPickerBtn.label:GetStringWidth() or 72) + pad
    end
    w = math.max(100, math.min(maxW, need))
  end
  guildPickerBtn:SetWidth(w)
  layoutHeaderTabs()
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
local CLASS_ICON_COORDS = {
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
  if CLASS_FILE_CN[className] then return CLASS_FILE_CN[className] end
  local upper = className:upper()
  if CLASS_ICON_COORDS[upper] then return upper end
  if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[upper] then return upper end
  return nil
end

local function classIconCoords(file)
  if not file then return nil end
  if CLASS_ICON_COORDS[file] then return CLASS_ICON_COORDS[file] end
  if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file] then return CLASS_ICON_TCOORDS[file] end
  return nil
end

local function bareName(s)
  s = tostring(s or ""):match("^%s*(.-)%s*$") or ""
  return (s:match("^([^%-]+)")) or s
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

local MAIN_TABS = {
  { id = "activity", label = "活动" },
  { id = "chars", label = "角色" },
  { id = "guild", label = "公会" },
  { id = "settings", label = "设置" },
}

local function categoryLabel(c)
  if c == "dungeon" then return "地下城" end
  if c == "quest" then return "任务" end
  if c == "battleground" then return "战场" end
  return "自定义"
end

local LEGACY_INSTANCE_NAMES = {
  ["scarlet-monastery"] = "血色修道院",
}

local function catalogNameMap()
  local map = {}
  for _, d in ipairs(WGA.ACTIVITY_DUNGEONS or {}) do
    map[d.id] = d.name
  end
  for _, z in ipairs(WGA.ACTIVITY_ZONES or {}) do
    map[z.id] = z.name
  end
  for _, b in ipairs(WGA.ACTIVITY_BATTLEGROUNDS or {}) do
    map[b.id] = b.name
  end
  for id, name in pairs(LEGACY_INSTANCE_NAMES) do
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
  return cat == "dungeon" or cat == "quest" or cat == "battleground"
end

local function pickKindLabel(cat)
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
    local hostRole = "host"
    if type(row.my_signup) == "table" and row.my_signup.role then
      local mr = normalizeRoleId(row.my_signup.role)
      if playerName and bareName(row.host.name):lower() == bareName(playerName):lower() and mr then
        hostRole = mr
      end
    end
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
          push(
            s.character_name or s.name or s.display_name,
            s.character_class or s.class,
            rid,
            false,
            s.character_level or s.level,
            s.character_item_level or s.item_level,
            s.character_class_file or s.class_file,
            s.character_realm or s.realm
          )
        end
      end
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

local function layoutListArea()
  if not listHost then return end
  listHost:ClearAllPoints()
  listHost:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 36))
  local right = Theme.sizes.inset
  if filterPanelOpen then
    right = Theme.sizes.inset + FILTER_PANEL_W + 8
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
  p:SetWidth(FILTER_PANEL_W)
  p:SetPoint("TOPRIGHT", -Theme.sizes.inset, -(Theme.sizes.headerHeight + 36))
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
  for _, opt in ipairs(FOREVER_FILTER_CLASSES) do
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
  y = y - (math.ceil(#FOREVER_FILTER_CLASSES / 4) * 28) - 12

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

local CATEGORY_OPTS = {
  { id = "dungeon", label = "地下城" },
  { id = "quest", label = "任务" },
  { id = "battleground", label = "战场" },
  { id = "custom", label = "自定义" },
}

local MODE_OPTS = {
  { id = "fill", label = "组满开" },
  { id = "scheduled", label = "预约时间" },
}

local CHIP_W, CHIP_H, CHIP_GAP_X, CHIP_GAP_Y, CHIP_COLS = 136, 40, 8, 8, 5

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

local function canSignupActivity(row)
  return row and row.id and not row.pending and tostring(row.sync or "") ~= "error"
end

local function canMessageActivity(row)
  -- 自己发起的活动不显示发消息（没必要密语自己）
  if not row or row.my_host or row.pending then return false end
  return row.host and type(row.host.name) == "string" and row.host.name ~= ""
end

local listSignupRole = "dps"
local LIST_ROLE_ORDER = { "tank", "healer", "dps" }
local LIST_ROLE_SHORT = { tank = "坦", healer = "疗", dps = "伤" }

local function cycleListSignupRole()
  for i, r in ipairs(LIST_ROLE_ORDER) do
    if r == listSignupRole then
      listSignupRole = LIST_ROLE_ORDER[(i % #LIST_ROLE_ORDER) + 1]
      return listSignupRole
    end
  end
  listSignupRole = "dps"
  return listSignupRole
end

local function refreshRowSignLabel(btn)
  setButtonLabel(btn, "报·" .. (LIST_ROLE_SHORT[listSignupRole] or "伤"))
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

local function ensureCreatePanel(parent)
  if createPanel then return createPanel end
  local p = Widgets:Panel(parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 36))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()

  p.state = {
    category = "dungeon",
    scheduleMode = "fill",
    instances = {},
    titleTouched = false,
    showAllPicks = false, -- 地下城/地图：适龄 or 全部
  }

  p.editId = nil
  local heading = Widgets:Text(p, "title", "创建本会活动", "text")
  heading:SetPoint("TOPLEFT", 14, -10)
  p.headingFs = heading

  local summary = Widgets:Text(p, "small", "未选择副本", "muted")
  summary:SetPoint("LEFT", heading, "RIGHT", 12, 0)
  summary:SetPoint("RIGHT", -14, 0)
  summary:SetJustifyH("RIGHT")
  p.summaryFs = summary

  -- 类别（集合石式芯片栏）
  local catLb = Widgets:Text(p, "small", "类别", "muted")
  catLb:SetPoint("TOPLEFT", 14, -38)
  p.catButtons = {}
  local catPrev
  for i, opt in ipairs(CATEGORY_OPTS) do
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
  modeLb:SetPoint("TOPLEFT", 14, -68)
  p.modeButtons = {}
  local modePrev
  for i, opt in ipairs(MODE_OPTS) do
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
  p.timeRow:SetPoint("TOPLEFT", 14, -96)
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

  -- 副本/地图/战场选择区（预约行下方）
  local pickTop = -126
  local gridTop = -150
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

  local gridW = Theme.sizes.frameWidth - Theme.sizes.inset * 2 - 28
  local gridH = 152
  p.grid = Widgets:ScrollArea(p, gridW, gridH)
  p.grid:SetPoint("TOPLEFT", 14, gridTop)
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
      if p.state.category == "dungeon" then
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
  local colText = Theme:Color("text")
  local colMuted = Theme:Color("muted")
  local colTextDark = Theme:Color("textDark")
  local colBtn = Theme:Color("button")
  local colHover = Theme:Color("buttonHover")
  local colAccent = Theme:Color("accent")

  --- 单层底色改色：避免多 Texture Show/Hide 触发 OnLeave 风暴
  local function paintInstChip(chip)
    local c
    if chip._selected then
      c = colAccent
      chip.titleFs:SetTextColor(colTextDark[1], colTextDark[2], colTextDark[3], 1)
      chip.subFs:SetTextColor(colTextDark[1], colTextDark[2], colTextDark[3], 1)
    elseif chip._hovered then
      c = colHover
      chip.titleFs:SetTextColor(colText[1], colText[2], colText[3], 1)
      chip.subFs:SetTextColor(colMuted[1], colMuted[2], colMuted[3], 1)
    else
      c = colBtn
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
    chip:SetSize(CHIP_W, CHIP_H)
    chip:RegisterForClicks("LeftButtonUp")
    chip:EnableMouse(true)

    chip.bg = chip:CreateTexture(nil, "BACKGROUND")
    chip.bg:SetAllPoints()
    chip.bg:SetColorTexture(colBtn[1], colBtn[2], colBtn[3], 1)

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
      local col = (i - 1) % CHIP_COLS
      local row = math.floor((i - 1) / CHIP_COLS)
      chip:ClearAllPoints()
      chip:SetPoint("TOPLEFT", 4 + col * (CHIP_W + CHIP_GAP_X), -(4 + row * (CHIP_H + CHIP_GAP_Y)))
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
    local rows = math.max(1, math.ceil(math.max(#list, 1) / CHIP_COLS))
    if #list == 0 then rows = 1 end
    p.grid:SetContentHeight(math.max(1, rows * (CHIP_H + CHIP_GAP_Y) + 8))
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
      pickTop = -126
      gridTop = -150
    else
      p.timeRow:Hide()
      pickTop = -98
      gridTop = -122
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
    "创建/保存后点屏幕上方「立即重载写入」，桌面才会同步。同一活动 ID 再次提交会更新。",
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
      if not (WGA.GuildScopeReady and WGA.GuildScopeReady()) then
        fail("公会信息尚未载入，请打开公会面板或先 /wga snapshot")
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
      WGA.ShowActivityList()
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
    WGA.ShowActivityList()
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

  createPanel = p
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
local ROLE_ATLAS_LARGE = {
  tank = "groupfinder-icon-role-large-tank",
  healer = "groupfinder-icon-role-large-heal",
  dps = "groupfinder-icon-role-large-dps",
}
local ROLE_ATLAS_TINY = {
  tank = "roleicon-tiny-tank",
  healer = "roleicon-tiny-healer",
  dps = "roleicon-tiny-dps",
}
local ROLE_BLIZZ = { tank = "TANK", healer = "HEALER", dps = "DAMAGER" }

local function atlasExists(name)
  if type(name) ~= "string" or name == "" then return false end
  if type(C_Texture) == "table" and C_Texture.GetAtlasInfo then
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
  end
  return false
end

local function applyRoleIcon(tex, roleId)
  if not tex then return end
  roleId = normalizeRoleId(roleId) or roleId
  if not roleId or not ROLE_BLIZZ[roleId] then
    tex:Hide()
    return
  end
  tex:Show()
  tex:SetVertexColor(1, 1, 1, 1)
  tex:SetDesaturated(false)
  -- Forever 优先硬编码坐标，避免错误 atlas / GetTexCoordsForRole 错位
  tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-ROLES")
  if roleId == "tank" then
    tex:SetTexCoord(0, 0.296875, 0.34375, 0.640625)
  elseif roleId == "healer" then
    tex:SetTexCoord(0.3125, 0.609375, 0.015625, 0.3125)
  else
    tex:SetTexCoord(0.3125, 0.609375, 0.34375, 0.640625)
  end
end

local function applyClassIcon(tex, className, classFile)
  if not tex then return end
  tex:Show()
  tex:SetVertexColor(1, 1, 1, 1)
  tex:SetDesaturated(false)
  local file = classFileToken(classFile) or classFileToken(className)
  local coords = classIconCoords(file)
  if file and coords then
    tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    return
  end
  tex:SetTexCoord(0, 1, 0, 1)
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

local function ensureListMemberIcons(rowBtn)
  if rowBtn.memberIcons then return rowBtn.memberIcons end
  rowBtn.memberIcons = {}
  for i = 1, MAX_LIST_MEMBER_ICONS do
    -- Button：可点击进角色详情，且不触发整行选中
    local slot = CreateFrame("Button", nil, rowBtn)
    slot:SetSize(28, 40)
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
      if tonumber(m.level) then bits[#bits + 1] = "Lv" .. tostring(math.floor(tonumber(m.level))) end
      local il = formatIlvl(m.item_level)
      if il then bits[#bits + 1] = "装等" .. il end
      if #bits > 0 then GameTooltip:AddLine(table.concat(bits, " · "), 0.75, 0.8, 0.85) end
      GameTooltip:AddLine("点击查看角色", 0.55, 0.85, 0.7)
      GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    local classTex = slot:CreateTexture(nil, "ARTWORK")
    classTex:SetSize(26, 26)
    classTex:SetPoint("TOP", 0, 0)
    slot.classTex = classTex
    local roleTex = slot:CreateTexture(nil, "OVERLAY")
    roleTex:SetSize(12, 12)
    roleTex:SetPoint("BOTTOMRIGHT", classTex, "BOTTOMRIGHT", 3, -2)
    slot.roleTex = roleTex
    local crown = slot:CreateTexture(nil, "OVERLAY")
    crown:SetSize(10, 10)
    crown:SetPoint("TOPLEFT", classTex, "TOPLEFT", -2, 2)
    crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    crown:Hide()
    slot.crown = crown
    local metaFs = Widgets:Text(slot, "small", "", "muted")
    metaFs:SetPoint("TOP", classTex, "BOTTOM", 0, -1)
    metaFs:SetJustifyH("CENTER")
    metaFs:SetWidth(36)
    if metaFs.SetWordWrap then metaFs:SetWordWrap(false) end
    slot.metaFs = metaFs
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

local function paintListMemberIcons(rowBtn, row)
  local icons = ensureListMemberIcons(rowBtn)
  local members = listSignedMembers(row)
  local slotW, gap = 34, 6
  local total = #members
  local showN = math.min(total, MAX_LIST_MEMBER_ICONS)
  -- 右侧操作：报名 / 发消息 / 编辑（从右往左排）
  local x = 8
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
  for i = 1, MAX_LIST_MEMBER_ICONS do
    local slot = icons[i]
    if i <= showN then
      local m = members[i]
      slot._member = m
      slot:ClearAllPoints()
      slot:SetPoint("RIGHT", rowBtn, "RIGHT", -rightPad - (showN - i) * (slotW + gap), 1)
      applyClassIcon(slot.classTex, m.class, m.class_file)
      local rid = normalizeRoleId(m.role)
      if rid and ROLE_BLIZZ[rid] then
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
      if slot.metaFs then
        local bits = {}
        local lv = tonumber(m.level)
        if lv then bits[#bits + 1] = tostring(math.floor(lv)) end
        local il = formatIlvl(m.item_level)
        if il then bits[#bits + 1] = il end
        if #bits > 0 then
          slot.metaFs:SetText(table.concat(bits, "/"))
          slot.metaFs:Show()
        else
          slot.metaFs:SetText("")
          slot.metaFs:Hide()
        end
      end
      slot:Show()
    else
      slot._member = nil
      slot:Hide()
    end
  end
  if rowBtn.memberMore then
    if total > MAX_LIST_MEMBER_ICONS then
      rowBtn.memberMore:ClearAllPoints()
      rowBtn.memberMore:SetPoint("RIGHT", icons[1], "LEFT", -4, 0)
      rowBtn.memberMore:SetText("+" .. tostring(total - MAX_LIST_MEMBER_ICONS))
      rowBtn.memberMore:Show()
    else
      rowBtn.memberMore:Hide()
    end
  end
  local reserve = rightPad + showN * (slotW + gap) + 8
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

local function sameCharName(a, b)
  a, b = bareName(a):lower(), bareName(b):lower()
  return a ~= "" and a == b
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

local function ensureDetail(parent)
  if detailPanel then return detailPanel end
  -- 底栏仅显示选中摘要；报名/发消息/编辑在列表行上
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("BOTTOMLEFT", Theme.sizes.inset, Theme.sizes.inset)
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:SetHeight(28)
  listActionBar = p

  p.titleFs = Widgets:Text(p, "small", "点列表行上的「报·伤 / 发消息 / 编辑」操作；右键报名可切换职责", "muted")
  p.titleFs:SetPoint("LEFT", 0, 0)
  p.titleFs:SetPoint("RIGHT", 0, 0)
  p.titleFs:SetJustifyH("LEFT")
  if p.titleFs.SetWordWrap then p.titleFs:SetWordWrap(false) end

  p.syncChip = nil
  p.bodyFs = p.titleFs
  p.charLabel = nil
  p.charList = nil
  p.charLines = {}
  p.signupRole = "dps"
  p.roleBtns = {}

  detailPanel = p
  return p
end

local function paintActivityChars(p, row)
  -- 队伍详情已移到列表行图标；保留空实现以免旧调用报错
  if not p or not p.charList then return end
  for _, line in ipairs(p.charLines or {}) do line:Hide() end
  if p.charEmpty then p.charEmpty:Hide() end
  local chars = collectActivityChars(row)
  -- 当前选中的职责按钮：对自己这条预览坦克/治疗/伤害图标（未报名时也可见）
  local playerName = nil
  if type(UnitName) == "function" then
    local ok, n = pcall(UnitName, "player")
    if ok then playerName = n end
  end
  if playerName and p.signupRole then
    local preview = normalizeSignupRole(p.signupRole)
    for _, c in ipairs(chars) do
      if sameCharName(c.name, playerName) and (c.role == "host" or c.role == "" or c.role == nil) then
        c.role = preview
      end
    end
  end
  if #chars == 0 then
    if p.charLabel then p.charLabel:SetText("角色") end
    if not p.charEmpty then
      p.charEmpty = Widgets:Text(p.charList.child, "small", "", "muted")
      p.charEmpty:SetJustifyH("LEFT")
    end
    p.charEmpty:ClearAllPoints()
    p.charEmpty:SetPoint("TOPLEFT", 4, -4)
    p.charEmpty:SetText("暂无角色（主持人/报名同步后显示）")
    p.charEmpty:Show()
    p.charList:SetContentHeight(28)
    return
  end
  if p.charLabel then
    p.charLabel:SetText(string.format("角色 %d（点击查看详情，可返回）", #chars))
  end
  local listW = (p.charList.child and p.charList.child:GetWidth()) or (Theme.sizes.sidebarWidth - 32)
  for i, c in ipairs(chars) do
    local line = p.charLines[i]
    if not line then
      line = Widgets:Row(p.charList.child, listW, 40)
      line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      line:SetScript("OnClick", function(self, button)
        if not self._char then return end
        local parent = detailPanel
        if parent then
          parent._msgTarget = self._char.name
          for _, other in ipairs(parent.charLines or {}) do
            if other.SetSelected then other:SetSelected(other == self) end
          end
        end
        -- 左键进入角色详情页（可返回活动）；右键仅选中作密语目标
        if button ~= "RightButton" then
          openActivityCharacter(self._char.name, self._char.realm, {
            class = self._char.class,
            level = self._char.level,
            item_level = self._char.item_level,
            spec = self._char.spec,
            role = self._char.role,
          })
        end
      end)
      p.charLines[i] = line
    end
    line._char = c
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 44))
    line:SetWidth(listW)
    if not line.roleIcon then
      local icon = line:CreateTexture(nil, "ARTWORK")
      icon:SetSize(18, 18)
      icon:SetPoint("LEFT", 8, 0)
      line.roleIcon = icon
      line.title:ClearAllPoints()
      line.title:SetPoint("TOPLEFT", 30, -6)
      line.title:SetPoint("TOPRIGHT", -8, -6)
      line.sub:ClearAllPoints()
      line.sub:SetPoint("BOTTOMLEFT", 30, 6)
      line.sub:SetPoint("BOTTOMRIGHT", -8, 6)
    end
    local rid = roleIdForIcon(c.role)
    if rid then
      applyRoleIcon(line.roleIcon, rid)
    else
      line.roleIcon:Hide()
    end
    local role = roleLabel(c.role)
    line.title:SetText(tostring(c.name))
    local subBits = {}
    if c.class and c.class ~= "" then subBits[#subBits + 1] = tostring(c.class) end
    if c.spec and c.spec ~= "" and c.spec ~= c.class then subBits[#subBits + 1] = tostring(c.spec) end
    if tonumber(c.level) then subBits[#subBits + 1] = "Lv" .. tostring(math.floor(tonumber(c.level))) end
    local il = formatIlvl(c.item_level)
    if il then subBits[#subBits + 1] = "装等" .. il end
    -- 职责文案（坦克/治疗/伤害）；「主持」只作为标记出现一次
    if role ~= "" and role ~= "主持" then
      subBits[#subBits + 1] = role
    end
    if c.isHost then
      subBits[#subBits + 1] = "主持"
    elseif c.extra and c.extra ~= "" and c.extra ~= role then
      subBits[#subBits + 1] = c.extra
    elseif role == "主持" then
      subBits[#subBits + 1] = "主持"
    end
    line.sub:SetText(#subBits > 0 and table.concat(subBits, " · ") or "点选 · 双击详情")
    if line.SetSelected then
      line:SetSelected(p._msgTarget and p._msgTarget == c.name)
    end
    line:Show()
  end
  p.charList:SetContentHeight(math.max(40, #chars * 44))
end

local function selectRow(row, rowBtn)
  selectedId = row and row.id or nil
  if selectedRow and selectedRow ~= rowBtn then
    selectedRow:SetSelected(false)
  end
  selectedRow = rowBtn
  if rowBtn then rowBtn:SetSelected(true) end

  local p = ensureDetail(frame)
  if not row then
    p.titleFs:SetText("点列表行上的「报·伤 / 发消息 / 编辑」操作；右键报名可切换职责")
    p._msgTarget = nil
    return
  end
  p._msgTarget = (row.host and row.host.name) and tostring(row.host.name) or nil
  local stLabel = tostring(row.status or "?")
  if stLabel == "open" then stLabel = "报名中"
  elseif stLabel == "draft" then stLabel = "草稿"
  elseif stLabel == "locked" then stLabel = "已锁定"
  elseif stLabel == "done" then stLabel = "已结束"
  elseif stLabel == "cancelled" then stLabel = "已取消"
  elseif stLabel == "pending" then stLabel = "待上传"
  end
  local bits = {
    tostring(row.title or "?"),
    stLabel,
    syncPlain(row),
  }
  if row.slots then
    bits[#bits + 1] = string.format(
      "T%d/H%d/D%d",
      tonumber(row.slots.tank) or 0,
      tonumber(row.slots.healer) or 0,
      tonumber(row.slots.dps) or 0
    )
  end
  if row.my_signup then
    bits[#bits + 1] = "我：" .. roleLabel(row.my_signup.role)
  end
  p.titleFs:SetText(table.concat(bits, " · "))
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
  if statusText then
    statusText:SetText(WGA.ActivityMetaLine and WGA.ActivityMetaLine() or "")
  end
  if createOpen or activeTab ~= "activity" then return end
  clearRows()
  local rows = WGA.ActivityListRows and WGA.ActivityListRows(filterMode) or {}
  local q = searchQuery
  if searchBox and searchBox.GetText then
    q = tostring(searchBox:GetText() or ""):match("^%s*(.-)%s*$") or ""
    searchQuery = q
  end
  local filtered = {}
  for _, row in ipairs(rows) do
    if rowPassesAdvancedFilter(row) and rowMatchesSearch(row, q) then
      filtered[#filtered + 1] = row
    end
  end
  sortActivityRows(filtered)
  rows = filtered
  layoutListArea()
  local listW = Theme.sizes.frameWidth - Theme.sizes.inset * 2
  if filterPanelOpen then
    listW = listW - FILTER_PANEL_W - 8
  end
  local y = -2
  local rowH = math.max(Theme.sizes.rowHeight, 56)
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
    if row.host and row.host.name then
      subParts[#subParts + 1] = "主持 " .. tostring(row.host.name)
    end
    local cleaned = {}
    for _, part in ipairs(subParts) do
      if type(part) == "string" and part ~= "" then
        cleaned[#cleaned + 1] = part
      end
    end
    b.sub:SetText(table.concat(cleaned, " · "))
    paintListMemberIcons(b, row)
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

local function syncMainTabs()
  for id, btn in pairs(mainTabButtons) do
    btn:SetSelected(id == activeTab)
  end
end

local function hideAllContent()
  createOpen = false
  if createPanel then createPanel:Hide() end
  if settingsPanel then settingsPanel:Hide() end
  if charsPanel then charsPanel:Hide() end
  if guildPanel then guildPanel:Hide() end
  if listHost then listHost:Hide() end
  if detailPanel then detailPanel:Hide() end
  if listActionBar then listActionBar:Hide() end
  if filterPanel then filterPanel:Hide() end
  setToolbarVisible(false)
  if statusText then statusText:Hide() end
end

local function applyActivityListView()
  hideAllContent()
  activeTab = "activity"
  syncMainTabs()
  setToolbarVisible(true)
  if statusText then statusText:Show() end
  if listHost then
    layoutListArea()
    listHost:Show()
  end
  if listActionBar then
    listActionBar:Show()
  elseif detailPanel then
    detailPanel:Show()
  end
  if filterPanelOpen and filterPanel then
    filterPanel:Show()
  end
  WGA.RefreshActivityUI()
end

function WGA.SetMainTab(tabId)
  local f = createFrame()
  if not f then return end
  if tabId ~= "activity" and tabId ~= "chars" and tabId ~= "guild" and tabId ~= "settings" then
    tabId = "activity"
  end
  activeTab = tabId
  if not f:IsShown() then
    f:Show()
  end

  if tabId == "activity" then
    applyActivityListView()
    return
  end

  hideAllContent()
  syncMainTabs()

  if tabId == "chars" then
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
      if WGA.RefreshGuildPanel then WGA.RefreshGuildPanel() end
    end
  elseif tabId == "settings" then
    if not settingsPanel and WGA.MountSettingsPanel then
      settingsPanel = WGA.MountSettingsPanel(f)
    end
    if settingsPanel then
      settingsPanel:Show()
      if WGA.RefreshSettingsPanel then WGA.RefreshSettingsPanel() end
    end
  end
end

function WGA.ShowActivityList()
  WGA.SetMainTab("activity")
end

function WGA.ShowActivityCreate()
  local f = createFrame()
  if not f then return end
  activeTab = "activity"
  syncMainTabs()
  hideAllContent()
  createOpen = true
  local ok, cpOrErr = pcall(ensureCreatePanel, f)
  if not ok then
    print("|cffff6666WGA|r 打开创建页失败: " .. tostring(cpOrErr))
    createOpen = false
    return
  end
  local cp = cpOrErr
  if cp.ResetForm then
    local rok, rerr = pcall(function() cp:ResetForm() end)
    if not rok then
      print("|cffff6666WGA|r 重置创建表单失败: " .. tostring(rerr))
    end
  end
  cp:Show()
  if not f:IsShown() then f:Show() end
end

function WGA.ShowActivityEdit(row)
  if not canEditActivity(row) then
    print("|cffff6666WGA|r 只能编辑自己发起的活动")
    return
  end
  local f = createFrame()
  if not f then return end
  activeTab = "activity"
  syncMainTabs()
  hideAllContent()
  createOpen = true
  local ok, cpOrErr = pcall(ensureCreatePanel, f)
  if not ok then
    print("|cffff6666WGA|r 打开编辑页失败: " .. tostring(cpOrErr))
    createOpen = false
    return
  end
  local cp = cpOrErr
  local lok, lerr = pcall(function() cp:LoadFromActivity(row) end)
  if not lok then
    print("|cffff6666WGA|r 载入活动失败: " .. tostring(lerr))
    createOpen = false
    return
  end
  cp:Show()
  if not f:IsShown() then f:Show() end
end

function WGA.OpenActivitySettings()
  WGA.SetMainTab("settings")
end

createFrame = function()
  if frame then return frame end
  if not Theme or not Widgets then
    print("|cffff6666WGA|r 主题未加载")
    return nil
  end

  local f = Widgets:Shell("WGAActivityFrame", UIParent)
  f.title:SetText("WGA")
  f:Hide()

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

  -- 标题旁：公会下拉（可查看其它角色公会活动）
  guildPickerBtn = Widgets:Button(f.header, "选择公会", 110, 26)
  guildPickerBtn:ClearAllPoints()
  guildPickerBtn:SetPoint("LEFT", f.title, "RIGHT", 10, 0)
  guildPickerBtn:SetFrameLevel((f.header:GetFrameLevel() or 1) + 5)
  Widgets:AttachCaret(guildPickerBtn, 12)
  guildPickerBtn:SetScript("OnClick", function()
    if guildMenu and guildMenu:IsShown() then
      hideGuildMenu()
    else
      openGuildMenu()
    end
  end)

  -- 公会右侧 Tab：活动 / 角色 / 公会 / 设置
  for _, opt in ipairs(MAIN_TABS) do
    local btn = Widgets:Button(f.header, opt.label, 56, 26)
    btn:SetFrameLevel((f.header:GetFrameLevel() or 1) + 6)
    btn:SetScript("OnClick", function()
      hideGuildMenu()
      WGA._charsReturnTab = nil
      WGA._charsFocusName = nil
      WGA._charsFocusRealm = nil
      WGA.SetMainTab(opt.id)
    end)
    mainTabButtons[opt.id] = btn
  end
  syncGuildPicker()
  syncMainTabs()

  if f.close then
    f.close:ClearAllPoints()
    f.close:SetPoint("RIGHT", f.header, "RIGHT", -12, 0)
  end

  local createBtn = Widgets:Button(f.header, "创建活动", 96, 26)
  createBtn:SetContained(true)
  createBtn:SetFrameLevel((f.header:GetFrameLevel() or 1) + 6)
  createBtn:ClearAllPoints()
  createBtn:SetPoint("RIGHT", f.close, "LEFT", -10, 0)
  createBtn:SetScript("OnClick", function()
    hideGuildMenu()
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

  -- 工具行：左搜索；右「刷新」「筛选」
  local filterY = -(Theme.sizes.headerHeight + 6)
  local searchLabel = Widgets:Text(f, "small", "搜索", "muted")
  searchLabel:SetPoint("TOPLEFT", Theme.sizes.inset, filterY - 2)

  searchBox = Widgets:Input(f, 220, 22)
  searchBox:SetPoint("LEFT", searchLabel, "RIGHT", 8, 0)
  if searchBox.SetText then searchBox:SetText("") end
  searchBox:SetScript("OnTextChanged", function(self, userInput)
    searchQuery = tostring(self:GetText() or ""):match("^%s*(.-)%s*$") or ""
    if userInput == false then return end
    if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
  end)
  searchBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if WGA.RefreshActivityUI then WGA.RefreshActivityUI() end
  end)
  f.searchBox = searchBox
  f.searchLabel = searchLabel

  local filterToggle = Widgets:Button(f, "筛选", 64, 24)
  filterToggle:SetPoint("TOPRIGHT", -Theme.sizes.inset, filterY)
  filterToggle:SetScript("OnClick", function()
    ensureFilterPanel(f)
    setFilterPanelOpen(not filterPanelOpen)
  end)
  f.filterToggleBtn = filterToggle
  filterToggle:SetSelected(false)

  local refreshBtn = Widgets:Button(f, "刷新", 64, 24)
  refreshBtn:SetContained(true)
  refreshBtn:SetPoint("RIGHT", filterToggle, "LEFT", -6, 0)
  refreshBtn:SetScript("OnClick", function()
    if WGA.ActivityLoadFromJsonStrings then
      WGA.ActivityLoadFromJsonStrings()
    end
    WGA.RefreshActivityUI()
    print("|cff33ff99WGA|r 活动列表已刷新（读取桌面回写缓存）")
  end)

  statusText = Widgets:Text(f, "small", "", "muted")
  statusText:SetPoint("LEFT", searchBox._paper or searchBox, "RIGHT", 12, 0)
  statusText:SetPoint("RIGHT", refreshBtn, "LEFT", -12, 0)
  statusText:SetJustifyH("LEFT")
  statusText:Hide()

  toolbarFrames = { searchLabel, searchBox._paper or searchBox, filterToggle, refreshBtn }

  listHost = CreateFrame("Frame", nil, f)
  listHost:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 36))
  listHost:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset + 36)

  ensureDetail(f)
  ensureFilterPanel(f)

  f:SetScript("OnShow", function()
    hideGuildMenu()
    if WGA.CheckGuildScope then WGA.CheckGuildScope() end
    if syncGuildPicker then syncGuildPicker() end
    if createOpen and activeTab == "activity" then
      return
    end
    WGA.SetMainTab(activeTab or "activity")
  end)
  f:SetScript("OnHide", function()
    hideGuildMenu()
  end)

  if UISpecialFrames then
    local found = false
    for _, n in ipairs(UISpecialFrames) do
      if n == "WGAActivityFrame" then found = true break end
    end
    if not found then table.insert(UISpecialFrames, "WGAActivityFrame") end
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
  if WGA.OnGuildScopeChanged then
    WGA.OnGuildScopeChanged(function()
      if frame and frame:IsShown() then
        WGA.RefreshActivityUI()
      end
    end)
  end
end
