--[[ 小地图按钮 + 设置 / 小号面板（与活动页同一套 Theme/Widgets）]]















local ICON = "Interface\\AddOns\\WGA\\Media\\minimap"
local Theme = WGA.Theme
local Widgets = WGA.Widgets















local LDB_NAME = "WGA"
local DEFAULT_MINIMAP_POS = 220

-- 旧版角度 → LibDBIcon 的 minimapPos（0–360）：angle 可能是负数（拖动时 atan2 的返回值）
local function ensureDB()
  WGADB = WGADB or {}
  if type(WGADB.minimap) ~= "table" then
    WGADB.minimap = {}
  end
  local db = WGADB.minimap
  local pos = tonumber(db.minimapPos)
  if not pos then
    pos = tonumber(db.angle) or DEFAULT_MINIMAP_POS
    db.angle = nil
  end
  if pos ~= pos then
    pos = DEFAULT_MINIMAP_POS
  end
  db.minimapPos = pos % 360
  if db.hide == nil then
    db.hide = false
  end
  return db
end















-- 小地图按钮改成标准 LDB 数据源 + LibDBIcon：位置 / 拖动 / 显隐都交给库，
-- 本文件不再自绘按钮，也不再定时强制摆位（被外部收纳器接管时只恢复显隐）。
local broker

local function getDBI()
  local LS = rawget(_G, "LibStub")
  return LS and LS("LibDBIcon-1.0", true) or nil
end

local function minimapButton()
  local DBI = getDBI()
  if not (DBI and DBI.GetMinimapButton) then return nil end
  return DBI:GetMinimapButton(LDB_NAME)
end

-- 外部收纳器（ElvUI / MBB 之类）把按钮挪到自己框体上 → 记成已接管，之后不再强行摆位
local function isTakenOver(btn)
  if not btn then return false end
  if rawget(btn, "wgaTakenOver") then return true end
  return btn:GetParent() ~= Minimap
end

-- 显示按钮：没被接管时交给 LibDBIcon 按 minimapPos 摆位；被接管时只 Show，不强行摆位
local function showMinimapButton()
  local DBI = getDBI()
  if not (DBI and DBI:IsRegistered(LDB_NAME)) then return end
  local btn = minimapButton()
  if isTakenOver(btn) then
    btn:Show()
    return
  end
  if btn then btn:ClearAllPoints() end
  DBI:Show(LDB_NAME)
end

local function applyMinimapVisibility()
  local DBI = getDBI()
  if not (DBI and DBI:IsRegistered(LDB_NAME)) then return end
  local db = ensureDB()
  if db.hide then
    DBI:Hide(LDB_NAME)
  else
    showMinimapButton()
  end
end















local minimapMenu
local minimapMenuCatcher

local function hideMinimapMenu()
  if minimapMenu then minimapMenu:Hide() end
  if minimapMenuCatcher then minimapMenuCatcher:Hide() end
end

local function ensureMinimapMenu()
  if minimapMenu or not Widgets or not Theme then return minimapMenu end
  local items = {}
  if not WGA.ModuleOn or WGA.ModuleOn("lfg") then
    items[#items + 1] = { label = "寻求组队", run = function()
      if WGA.OpenLfgCompactWindow then WGA.OpenLfgCompactWindow() end
    end }
  end
  if not WGA.ModuleOn or WGA.ModuleOn("charity") then
    items[#items + 1] = { label = "服务设置", run = function()
      if WGA.OpenCharitySettings then WGA.OpenCharitySettings() end
    end }
  end
  items[#items + 1] = { label = "角色", run = function()
    if WGA.OpenCharsPage then WGA.OpenCharsPage() end
  end }
  local rowH = 26
  local menuW = 108
  local menu = Widgets:Panel(UIParent)
  menu:SetFrameStrata("TOOLTIP")
  menu:SetClampedToScreen(true)
  menu:SetSize(menuW, 8 + #items * rowH)
  menu:EnableMouse(true)
  menu:Hide()

  local catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:EnableMouse(true)
  catcher:RegisterForClicks("AnyUp")
  catcher:Hide()
  catcher:SetScript("OnClick", hideMinimapMenu)
  menu:HookScript("OnHide", function()
    if minimapMenuCatcher then minimapMenuCatcher:Hide() end
  end)

  for i, item in ipairs(items) do
    local btn = Widgets:Button(menu, item.label, menuW - 12, rowH - 2)
    btn:SetPoint("TOPLEFT", 6, -4 - (i - 1) * rowH)
    btn:SetScript("OnClick", function()
      hideMinimapMenu()
      item.run()
    end)
  end

  minimapMenu = menu
  minimapMenuCatcher = catcher
  return menu
end

local function toggleMinimapMenu()
  local menu = ensureMinimapMenu()
  if not menu then return end
  if menu:IsShown() then
    hideMinimapMenu()
    return
  end
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale() or 1
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x or 0) / scale, (y or 0) / scale)
  if minimapMenuCatcher then minimapMenuCatcher:Show() end
  menu:Show()
end

local function onMinimapClick(_, button)
  if button == "RightButton" then
    toggleMinimapMenu()
  else
    hideMinimapMenu()
    if WGA.ToggleActivityUI then
      WGA.ToggleActivityUI()
    elseif WGA.ToggleConfig then
      WGA.ToggleConfig()
    end
  end
end

local function onMinimapTooltip(tt)
  tt:AddLine("WGA 公会助手")
  local st = WGA.GetAutoState and WGA.GetAutoState() or {}
  tt:AddLine(
    string.format("自动保存：%s（延迟 %d 分）", st.enabled and "开" or "关", st.interval_min or 2),
    0.7, 0.9, 0.7
  )
  tt:AddLine("左键：打开 WGA  右键：菜单", 0.6, 0.6, 0.6)
  tt:AddLine("拖动：调整位置  /wga minimap：重置图标", 0.6, 0.6, 0.6)
end

local function registerMinimap()
  local LS = rawget(_G, "LibStub")
  local LDB = LS and LS("LibDataBroker-1.1", true) or nil
  local DBI = getDBI()
  if not (LDB and DBI and Minimap) then return false end
  local db = ensureDB()
  if not broker then
    broker = LDB:NewDataObject(LDB_NAME, {
      type = "launcher",
      label = "WGA 公会助手",
      icon = ICON,
      iconCoords = { 0.08, 0.92, 0.08, 0.92 },
      OnClick = onMinimapClick,
      OnTooltipShow = onMinimapTooltip,
    })
    WGA.Broker = broker
  end
  if not DBI:IsRegistered(LDB_NAME) then
    DBI:Register(LDB_NAME, broker, db)
  end
  local btn = minimapButton()
  if btn and not rawget(btn, "wgaWatched") then
    rawset(btn, "wgaWatched", true)
    hooksecurefunc(btn, "SetPoint", function(self, _, relativeTo)
      if relativeTo and relativeTo ~= Minimap then
        self.wgaTakenOver = true
      end
    end)
  end
  return true
end

function WGA.ResetMinimapButton(opts)
  opts = opts or {}
  local db = ensureDB()
  if opts.unhide ~= false then
    db.hide = false
  end
  if opts.resetAngle then
    db.minimapPos = DEFAULT_MINIMAP_POS % 360
  end
  local DBI = getDBI()
  if not (DBI and DBI:IsRegistered(LDB_NAME)) then
    if WGA.InitUI then pcall(WGA.InitUI) end
    DBI = getDBI()
  end
  local btn = minimapButton()
  if DBI and DBI:IsRegistered(LDB_NAME) then
    if db.hide then
      DBI:Hide(LDB_NAME)
    else
      showMinimapButton()
    end
  end
  if opts.quiet then return end
  if btn and btn:IsShown() and not db.hide then
    print("|cff33ff99WGA|r 小地图按钮已重置显示（可拖动调整位置）")
  elseif db.hide then
    print("|cff33ff99WGA|r 小地图按钮仍为隐藏，请在设置里取消「隐藏小地图按钮」")
  else
    print("|cffff6666WGA|r 未能创建小地图按钮（可能小地图未加载）")
  end
end















local settingsPanel

local function settingsLocation()
  WGADB = WGADB or {}
  WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
  return WGADB.ui
end















-- 设置页：2026年12月8日 19时44分0秒
local function formatCapturedCn(ts)
  if type(ts) ~= "string" or ts == "" then return "尚无" end
  local y, m, d, H, M, S = ts:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T%s](%d%d):(%d%d):(%d%d)")
  if not y then
    y, m, d, H, M = ts:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T%s](%d%d):(%d%d)")
    S = "0"
  end
  if not y then
    if #ts > 19 then return ts:sub(1, 19) end
    return ts
  end
  return string.format(
    "%d年%d月%d日 %d时%d分%d秒",
    tonumber(y) or 0,
    tonumber(m) or 0,
    tonumber(d) or 0,
    tonumber(H) or 0,
    tonumber(M) or 0,
    tonumber(S) or 0
  )
end

local function refreshConfig()
  local p = settingsPanel
  if not p or not p:IsShown() then return end
  local st = WGA.GetAutoState and WGA.GetAutoState() or {}
  if p.autoCheck then
    p.autoCheck:SetChecked(st.enabled and true or false)
  end
  if p.intervalBox and not (p.intervalBox.HasFocus and p.intervalBox:HasFocus()) then
    p.intervalBox:SetText(tostring(st.interval_min or 2))
  end
  if p.statusText then
    local last = WGADB and WGADB.last
    local lastAt = formatCapturedCn(last and last.captured_at)
    p.statusText:SetText(string.format(
      "待写入：%s    最新快照：%s",
      st.dirty and "是" or "否",
      tostring(lastAt)
    ))
  end
  if p.hideMini then
    p.hideMini:SetChecked(ensureDB().hide and true or false)
  end
  if p.debugCheck and WGA.DebugOn then
    p.debugCheck:SetChecked(WGA.DebugOn() and true or false)
  end
  if p.bgChecks and WGA.BgOn then
    for key, row in pairs(p.bgChecks) do
      row:SetChecked(WGA.BgOn(key) and true or false)
    end
  end
  if p.merchantChecks and WGA.MerchantOn then
    for key, row in pairs(p.merchantChecks) do
      row:SetChecked(WGA.MerchantOn(key) and true or false)
    end
  end
  if p.bagProcessingCheck and WGA.BagProcessingOn then
    p.bagProcessingCheck:SetChecked(WGA.BagProcessingOn())
  end
  if p.bagUpgradeCheck and WGA.BagUpgradeOn then
    p.bagUpgradeCheck:SetChecked(WGA.BagUpgradeOn() and true or false)
  end
  if p.mouseTipCheck and WGA.MouseTipOn then
    p.mouseTipCheck:SetChecked(WGA.MouseTipOn() and true or false)
  end
  if p.restAssistantCheck and WGA.RestAssistantOn then
    p.restAssistantCheck:SetChecked(WGA.RestAssistantOn())
  end
  if p.restThresholdBox and WGA.RestAssistantThreshold
    and not (p.restThresholdBox.HasFocus and p.restThresholdBox:HasFocus()) then
    p.restThresholdBox:SetText(tostring(WGA.RestAssistantThreshold()))
  end
  if p.comprehendCheck and WGA.ComprehendOn then
    p.comprehendCheck:SetChecked(WGA.ComprehendOn() and true or false)
  end
  if p.shoutCheck then
    local on = true
    if WGA.BattleShoutOn then on = WGA.BattleShoutOn() and true or false end
    p.shoutCheck:SetChecked(on)
  end
  if WGA.RefreshUpgradeRuleSettings then WGA.RefreshUpgradeRuleSettings() end
  if p.skinButtons then
    local cur = Theme and Theme.skin or "dark"
    for id, btn in pairs(p.skinButtons) do
      if btn.SetSelected then btn:SetSelected(id == cur) end
    end
  end
  if p.applyWindowBox and WGA.GetLfgApplyWindowMinutes and not (p.applyWindowBox.HasFocus and p.applyWindowBox:HasFocus()) then
    p.applyWindowBox:SetText(tostring(WGA.GetLfgApplyWindowMinutes()))
  end
  if p.skipHoursBox and WGA.GetLfgSkipHours and not (p.skipHoursBox.HasFocus and p.skipHoursBox:HasFocus()) then
    p.skipHoursBox:SetText(tostring(WGA.GetLfgSkipHours()))
  end
  if p.chatSkipHoursBox and WGA.ChatGroupSkipHours and not (p.chatSkipHoursBox.HasFocus and p.chatSkipHoursBox:HasFocus()) then
    p.chatSkipHoursBox:SetText(tostring(WGA.ChatGroupSkipHours()))
  end
  if WGA.RefreshTalentSwapSettings then WGA.RefreshTalentSwapSettings() end
  if p.aboutBoxes then
    for _, box in ipairs(p.aboutBoxes) do
      if box._readonlyText and box:GetText() ~= box._readonlyText then
        box:SetText(box._readonlyText)
      end
    end
  end
  if WGA.RefreshCharitySettings then WGA.RefreshCharitySettings() end
  if WGA.RefreshChatFilterSettings then WGA.RefreshChatFilterSettings() end
end















local function clearFrameFocus(f)
  if not f then return end
  if f.intervalBox and f.intervalBox.ClearFocus then
    pcall(function() f.intervalBox:ClearFocus() end)
  end
  if f.GetChildren then
    for _, child in ipairs({ f:GetChildren() }) do
      if child and child.ClearFocus then
        pcall(function() child:ClearFocus() end)
      end
    end
  end
end















local function closeFrameSafe(f)
  if not f then return end
  clearFrameFocus(f)
  pcall(function() f:Hide() end)
end















local function wireShell(f, name)
  f:EnableKeyboard(true)
  if f.SetPropagateKeyboardInput then
    pcall(function() f:SetPropagateKeyboardInput(false) end)
  end
  f:SetScript("OnKeyDown", function(self, key)
    if key == "ESCAPE" then
      closeFrameSafe(self)
      if self.SetPropagateKeyboardInput then
        pcall(function() self:SetPropagateKeyboardInput(false) end)
      end
    elseif self.SetPropagateKeyboardInput then
      pcall(function() self:SetPropagateKeyboardInput(true) end)
    end
  end)
  if f.close then
    f.close:SetScript("OnClick", function() closeFrameSafe(f) end)
  end
  if name and UISpecialFrames then
    local found = false
    for _, n in ipairs(UISpecialFrames) do
      if n == name then found = true break end
    end
    if not found then table.insert(UISpecialFrames, name) end
  end
  f:SetScript("OnHide", function(self) clearFrameFocus(self) end)
end















local function contentAnchor(p)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
end















-- 设置页左侧菜单：分组顺序与主窗页签一致，「通用」放最前，「关于」紧随其后
local SETTINGS_GROUPS = {
  { id = "general", label = "通用" },
  { id = "about", label = "关于" },
  { id = "lfg", label = "寻求组队" },
  { id = "charity", label = "服务" },
  { id = "chars", label = "角色" },
  { id = "orders", label = "订单" },
  { id = "chat", label = "聊天" },
  { id = "guild", label = "公会" },
  { id = "class", label = "职业插件" },
}

--- 设置页（主窗「设置」页签内：左侧分组菜单 + 右侧内容）
function WGA.MountSettingsPanel(parent)
  if settingsPanel then return settingsPanel end
  if WGA.EnsureSettingsModules then WGA.EnsureSettingsModules() end
  if not Widgets or not Theme or not parent then
    print("|cffff6666WGA|r 主题未加载")
    return nil
  end

  -- 与其他页签页同一套锚点：顶栏下方到窗口底部
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()
  p:SetScript("OnShow", refreshConfig)
  p:SetScript("OnHide", function(self) clearFrameFocus(self) end)

  -- 左：竖排分组菜单（选中项用主色实底，与按钮同一套状态色）
  local menu = Widgets:Panel(p)
  Theme:RegisterPaper(menu, "panelSoft")
  menu:SetWidth(150)
  menu:SetPoint("TOPLEFT", 0, 0)
  menu:SetPoint("BOTTOMLEFT", 0, 0)

  -- 右：当前分组内容
  local host = CreateFrame("Frame", nil, p)
  host:SetPoint("TOPLEFT", menu, "TOPRIGHT", 16, 0)
  host:SetPoint("BOTTOMRIGHT", 0, 0)

  local pages, menuButtons = {}, {}
  local selectGroup

  local function makePage(id)
    local page = CreateFrame("Frame", nil, host)
    page:SetAllPoints(host)
    page:Hide()
    pages[id] = page
    return page
  end

  local function pageTitle(page, text)
    local fs = Widgets:Text(page, "heading", text, "text")
    fs:SetPoint("TOPLEFT", 0, -2)
    return fs
  end

  local function pageSection(page, text, y)
    local fs = Widgets:Text(page, "small", text, "muted")
    fs:SetPoint("TOPLEFT", 0, y)
    return fs
  end

  local function pageSeparator(page, y)
    local sep = page:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("TOPLEFT", 0, y)
    sep:SetPoint("TOPRIGHT", 0, y)
    sep:SetHeight(1)
    Theme:SetColorTexture(sep, "border")
  end

  local function emptyPage(id, title)
    local page = makePage(id)
    pageTitle(page, title)
    local fs = Widgets:Text(page, "body", "该分组暂无设置", "muted")
    fs:SetPoint("CENTER", 0, 0)
    return page
  end

  local visibleGroups = {}
  for i = 1, #SETTINGS_GROUPS do
    local g = SETTINGS_GROUPS[i]
    if not WGA.SettingsGroupEnabled or WGA.SettingsGroupEnabled(g.id) then
      visibleGroups[#visibleGroups + 1] = g
    end
  end
  for i = 1, #visibleGroups do
    local g = visibleGroups[i]
    local btn = Widgets:Button(menu, g.label, 134, 36)
    btn:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 44)
    btn:SetScript("OnClick", function() selectGroup(g.id) end)
    menuButtons[g.id] = btn
  end

  selectGroup = function(id)
    if not pages[id] then id = SETTINGS_GROUPS[1].id end
    p.groupId = id
    settingsLocation().settings_group = id
    p.selectGroup = selectGroup
    for gid, page in pairs(pages) do
      if gid == id then page:Show() else page:Hide() end
    end
    for gid, btn in pairs(menuButtons) do
      btn:SetSelected(gid == id)
    end
    refreshConfig()
  end

  -- 订单：附魔面板入口
  local ordersPage = makePage("orders")
  pageTitle(ordersPage, "订单")
  pageSection(ordersPage, "附魔订单（公会频道）", -30)
  local enchantIntro = Widgets:Text(ordersPage, "small",
    "附魔标记贴在「角色」页签的装备格旁（仅查看自己时显示）：点击标记选择附魔并生成草稿订单。订单可发到说、喊、公会、交易、大脚和订单频道；公开频道上的单，装了插件的人都能看到。单机验证可用测试模式（SAY）。", "muted")
  enchantIntro:SetPoint("TOPLEFT", 0, -46)
  enchantIntro:SetPoint("TOPRIGHT", 0, -46)
  enchantIntro:SetJustifyH("LEFT")
  local enchantBtn = Widgets:Button(ordersPage, "打开角色附魔标记", 156, 30)
  enchantBtn:SetContained(true)
  enchantBtn:SetPoint("TOPLEFT", 0, -84)
  enchantBtn:SetScript("OnClick", function()
    if WGA.OpenEnchantMarks then
      WGA.OpenEnchantMarks()
    else
      print("|cffff6666WGA|r 附魔标记未加载")
    end
  end)
  local enchantHint = Widgets:Text(ordersPage, "small",
    "/wga enchant 也能打开；/wga enchant test 切换测试模式；/wga orders 打开订单页。", "muted")
  enchantHint:SetPoint("TOPLEFT", 0, -124)
  enchantHint:SetPoint("TOPRIGHT", 0, -124)
  enchantHint:SetJustifyH("LEFT")

  -- 寻求组队：密语文本在筛选浮层里编辑；这里放自动接受邀请
  local lfgPage = makePage("lfg")
  pageTitle(lfgPage, "寻求组队")

  -- 自动接受邀请：密语申请后的有效窗口（分钟），列表行变色与自动接受共用这一个值
  pageSection(lfgPage, "自动接受邀请", -30)
  local applyIntro = Widgets:Text(lfgPage, "small",
    "密语申请后这段时间内，该队长发来的入队邀请会自动接受；列表里「已密语」行也按这段时间变色。", "muted")
  applyIntro:SetPoint("TOPLEFT", 0, -46)
  applyIntro:SetPoint("TOPRIGHT", 0, -46)
  applyIntro:SetJustifyH("LEFT")
  local applyLabel = Widgets:Text(lfgPage, "body", "密语后有效", "text")
  applyLabel:SetPoint("TOPLEFT", 0, -80)
  local applyBox = Widgets:Input(lfgPage, 56, 22)
  applyBox:SetPoint("LEFT", applyLabel, "RIGHT", 12, 0)
  applyBox:SetNumeric(true)
  applyBox:SetMaxLetters(3)
  local function applyWindowValue(self)
    if WGA.SetLfgApplyWindowMinutes then
      self:SetText(tostring(WGA.SetLfgApplyWindowMinutes(self:GetText())))
    end
    self:ClearFocus()
  end
  applyBox:SetScript("OnEnterPressed", applyWindowValue)
  applyBox:SetScript("OnEditFocusLost", applyWindowValue)
  local applyUnit = Widgets:Text(lfgPage, "small", "分钟（默认 10）", "muted")
  applyUnit:SetPoint("LEFT", applyBox, "RIGHT", 8, 0)
  p.applyWindowBox = applyBox

  pageSection(lfgPage, "临时跳过", -124)
  local skipIntro = Widgets:Text(lfgPage, "small",
    "在寻求组队列表里右键一支队伍，该队长会在这段时间内不再显示。按当前角色分别保存，到期后自动恢复。", "muted")
  skipIntro:SetPoint("TOPLEFT", 0, -140)
  skipIntro:SetPoint("TOPRIGHT", 0, -140)
  skipIntro:SetJustifyH("LEFT")
  if skipIntro.SetWordWrap then skipIntro:SetWordWrap(true) end
  local skipLabel = Widgets:Text(lfgPage, "body", "跳过时长", "text")
  skipLabel:SetPoint("TOPLEFT", 0, -178)
  local skipBox = Widgets:Input(lfgPage, 56, 22)
  skipBox:SetPoint("LEFT", skipLabel, "RIGHT", 12, 0)
  skipBox:SetNumeric(true)
  skipBox:SetMaxLetters(2)
  local function skipHoursValue(self)
    if WGA.SetLfgSkipHours then
      self:SetText(tostring(WGA.SetLfgSkipHours(self:GetText())))
    end
    self:ClearFocus()
  end
  skipBox:SetScript("OnEnterPressed", skipHoursValue)
  skipBox:SetScript("OnEditFocusLost", skipHoursValue)
  local skipUnit = Widgets:Text(lfgPage, "small", "小时（默认 4）", "muted")
  skipUnit:SetPoint("LEFT", skipBox, "RIGHT", 8, 0)
  p.skipHoursBox = skipBox

  local chatSettings = makePage("chat")
  pageTitle(chatSettings, "聊天")
  local chatSkipIntro = Widgets:Text(chatSettings, "small",
    "在聊天分组的玩家列表里右键一名玩家，这段时间内不再显示。按当前角色分别保存，到期后自动恢复。", "muted")
  chatSkipIntro:SetPoint("TOPLEFT", 0, -28)
  chatSkipIntro:SetPoint("TOPRIGHT", 0, -28)
  chatSkipIntro:SetJustifyH("LEFT")
  if chatSkipIntro.SetWordWrap then chatSkipIntro:SetWordWrap(true) end
  local chatSkipLabel = Widgets:Text(chatSettings, "body", "跳过时长", "text")
  chatSkipLabel:SetPoint("TOPLEFT", 0, -58)
  local chatSkipBox = Widgets:Input(chatSettings, 56, 22)
  chatSkipBox:SetPoint("LEFT", chatSkipLabel, "RIGHT", 12, 0)
  chatSkipBox:SetNumeric(true)
  chatSkipBox:SetMaxLetters(2)
  local function chatSkipHoursValue(self)
    if WGA.SetChatGroupSkipHours then
      self:SetText(tostring(WGA.SetChatGroupSkipHours(self:GetText())))
    end
    self:ClearFocus()
  end
  chatSkipBox:SetScript("OnEnterPressed", chatSkipHoursValue)
  chatSkipBox:SetScript("OnEditFocusLost", chatSkipHoursValue)
  local chatSkipUnit = Widgets:Text(chatSettings, "small", "小时（默认 4）", "muted")
  chatSkipUnit:SetPoint("LEFT", chatSkipBox, "RIGHT", 8, 0)
  p.chatSkipHoursBox = chatSkipBox
  if WGA.MountChatFilterSettings then
    WGA.MountChatFilterSettings(chatSettings)
  else
    local fs = Widgets:Text(chatSettings, "body", "频道净化未加载", "muted")
    fs:SetPoint("TOPLEFT", 0, -36)
  end
  local guildSettings = makePage("guild")
  pageTitle(guildSettings, "公会")
  local guildHint = Widgets:Text(guildSettings, "small",
    "公会页左侧选公会，右侧可切换「成员」和「公会活动」。未入会时无法查看活动和名册。公会活动目前没有单独开关。", "muted")
  guildHint:SetPoint("TOPLEFT", 0, -36)
  guildHint:SetPoint("TOPRIGHT", 0, -36)
  guildHint:SetJustifyH("LEFT")
  if guildHint.SetWordWrap then guildHint:SetWordWrap(true) end

  local charitySettings = makePage("charity")
  pageTitle(charitySettings, "服务")
  if WGA.MountCharitySettings then
    WGA.MountCharitySettings(charitySettings)
  else
    local fs = Widgets:Text(charitySettings, "body", "服务模块未加载", "muted")
    fs:SetPoint("TOPLEFT", 0, -36)
  end

  -- 通用：顶部四组，界面与保存、商人、背包、鼠标提示
  local generalHost = makePage("general")
  pageTitle(generalHost, "通用")
  local generalTabs = {
    { id = "base", label = "通用" },
    { id = "rest", label = "消耗品" },
  }
  if not WGA.ModuleOn or WGA.ModuleOn("merchant") then
    generalTabs[#generalTabs + 1] = { id = "merchant", label = "商人" }
  end
  if not WGA.ModuleOn or WGA.ModuleOn("upgrade") then
    generalTabs[#generalTabs + 1] = { id = "bag", label = "背包" }
  end
  if not WGA.ModuleOn or WGA.ModuleOn("tooltip") then
    generalTabs[#generalTabs + 1] = { id = "tip", label = "鼠标提示" }
  end
  local generalBar = Widgets:TabBar(generalHost, generalTabs)
  generalBar:SetPoint("TOPLEFT", 0, -32)
  generalBar:SetHeight(40)
  local generalFrames = {}
  for i = 1, #generalTabs do
    local frame = CreateFrame("Frame", nil, generalHost)
    frame:SetPoint("TOPLEFT", 0, -80)
    frame:SetPoint("BOTTOMRIGHT", 0, 0)
    frame:Hide()
    generalFrames[generalTabs[i].id] = frame
  end
  local generalScroll = Widgets:ScrollArea(generalFrames.base, 400, 400)
  generalScroll:SetAllPoints(generalFrames.base)
  generalScroll:SetContentHeight(1360)
  local generalPage = generalScroll.child
  local function hiddenGeneralPage()
    local frame = CreateFrame("Frame", nil, generalHost)
    frame:Hide()
    return frame
  end
  local merchantPage = generalFrames.merchant or hiddenGeneralPage()
  local bagPage = generalFrames.bag or hiddenGeneralPage()
  local tipPage = generalFrames.tip or hiddenGeneralPage()
  local restPage = generalFrames.rest
  local function showGeneralTab(id)
    if not generalFrames[id] then id = "base" end
    p.generalTabId = id
    settingsLocation().settings_general_tab = id
    generalBar:SetSelected(id)
    for tabId, frame in pairs(generalFrames) do
      if tabId == id then frame:Show() else frame:Hide() end
    end
  end
  generalBar:OnChange(showGeneralTab)
  p.generalBar = generalBar
  p.showGeneralTab = showGeneralTab

  local restCheck = Widgets:Check(restPage, "启用消耗品")
  restCheck:SetPoint("TOPLEFT", 0, -8)
  restCheck:SetOnClick(function(self)
    if WGA.SetRestAssistant then WGA.SetRestAssistant(self:GetChecked() and true or false) end
    refreshConfig()
  end)
  p.restAssistantCheck = restCheck
  local restShow = Widgets:Button(restPage, "查看消耗品", 144, 26)
  restShow:SetPoint("TOPRIGHT", -8, -8)
  restShow:SetScript("OnClick", function()
    if WGA.ShowRestAssistant then WGA.ShowRestAssistant() end
  end)
  local restLabel = Widgets:Text(restPage, "body", "血量或法力低于", "text")
  restLabel:SetPoint("TOPLEFT", 4, -50)
  local restBox = Widgets:Input(restPage, 56, 22)
  restBox:SetPoint("LEFT", restLabel, "RIGHT", 12, 0)
  restBox:SetNumeric(true)
  restBox:SetMaxLetters(3)
  local function saveRestThreshold(self)
    if WGA.SetRestAssistantThreshold then
      self:SetText(tostring(WGA.SetRestAssistantThreshold(self:GetText())))
    end
    self:ClearFocus()
  end
  restBox:SetScript("OnEnterPressed", saveRestThreshold)
  restBox:SetScript("OnEditFocusLost", saveRestThreshold)
  p.restThresholdBox = restBox
  local restUnit = Widgets:Text(restPage, "body", "%", "text")
  restUnit:SetPoint("LEFT", restBox, "RIGHT", 8, 0)
  local restHint = Widgets:Text(restPage, "small",
    "常驻吃喝按钮：左键使用，右键选择背包物品，拖动移动；默认选可用等级最高的物品，缺货时隐藏对应按钮，没有法力的角色不显示饮料。战斗中不能更换或移动，背包变化将在脱战后更新。默认阈值 80%，仅能读取资源时自动显示；无法读取时请手动查看。消耗品列表不显示没有增益的食物和饮料。绿色表示确认生效，黄色提示可能覆盖同类增益；仅标记可识别的效果。通过列表使用武器强化并选择装备后可识别对应物品；其他已有强化只提示武器已强化。角色已选但缺货的物品显示在列表中，不进行提醒。最小化图标右键使用、左键展开列表。战斗中保留进战前状态，脱战后更新；绿勾表示背包中没有需要提醒的消耗品。窗口位置和最小化状态会保存。", "muted")
  restHint:SetPoint("TOPLEFT", 4, -88)
  restHint:SetPoint("TOPRIGHT", 0, -88)
  restHint:SetJustifyH("LEFT")
  if restHint.SetWordWrap then restHint:SetWordWrap(true) end

  pageSection(generalPage, "界面皮肤", -8)
  local prevSkinBtn
  p.skinButtons = {}
  for _, opt in ipairs(Theme:GetSkinOptions()) do
    local btn = Widgets:Button(generalPage, opt.label, 92, 28)
    if prevSkinBtn then
      btn:SetPoint("LEFT", prevSkinBtn, "RIGHT", 6, 0)
    else
      btn:SetPoint("TOPLEFT", 0, -24)
    end
    btn:SetScript("OnClick", function()
      if WGA.SetSkin then WGA.SetSkin(opt.id) end
    end)
    if btn.HookScript then
      btn:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(opt.label, 1, 1, 1)
        if opt.hint then
          GameTooltip:AddLine(opt.hint, 0.7, 0.75, 0.8, true)
        end
        GameTooltip:Show()
      end)
      btn:HookScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
      end)
    end
    p.skinButtons[opt.id] = btn
    prevSkinBtn = btn
  end
  local skinTip = Widgets:Text(generalPage, "small", "选中立即生效，保存在本地设置。", "muted")
  skinTip:SetPoint("TOPLEFT", 0, -58)

  pageSeparator(generalPage, -78)
  pageSection(generalPage, "小地图", -90)
  local hideRow = Widgets:Check(generalPage, "隐藏小地图按钮")
  hideRow:SetPoint("TOPLEFT", 0, -106)
  hideRow:SetOnClick(function(self)
    local db = ensureDB()
    db.hide = self:GetChecked() and true or false
    applyMinimapVisibility()
  end)
  p.hideMini = hideRow

  pageSeparator(generalPage, -142)
  pageSection(generalPage, "调试", -154)
  local debugRow = Widgets:Check(generalPage, "调试")
  debugRow:SetPoint("TOPLEFT", 0, -170)
  debugRow:SetOnClick(function(self)
    if WGA.SetDebug then WGA.SetDebug(self:GetChecked() and true or false) end
    refreshConfig()
  end)
  p.debugCheck = debugRow
  if WGA.DebugOn then debugRow:SetChecked(WGA.DebugOn() and true or false) end

  pageSeparator(generalPage, -206)
  pageSection(generalPage, "窗口关闭后", -218)
  local bgHint = Widgets:Text(generalPage, "small",
    "自动保存快照默认开启，其余默认关闭。关闭后只有打开对应页面才继续。鼠标放在勾选上可看说明。", "muted")
  bgHint:SetPoint("TOPLEFT", 0, -236)
  bgHint:SetPoint("TOPRIGHT", 0, -236)
  bgHint:SetJustifyH("LEFT")
  if bgHint.SetWordWrap then bgHint:SetWordWrap(true) end
  p.bgChecks = {}
  local bgRows = {
    { "snapshot", "有变化后自动保存快照",
      "默认开启。装备、天赋、任务、专业、副本进度等有变化后，先等设置里的延迟分钟数（默认 2 分钟），再把当前角色写入本地快照。窗口关掉也会继续。内容没变时不重复写。战斗中等到脱战再写。关掉后，只有点「立即快照」或退出游戏时才保存。插件本身不联网；桌面端若开了上传，会在快照更新后同步。" },
    { "upgrade", "继续计算装备提升",
      "默认关闭。关闭时，只有装备提升页或拍卖行的装备提升页打开时，才会给装备打分并统计提升。打开后，即使关掉插件窗口，装备或背包变化时也会继续重算已保存的提升结果。" },
    { "orders", "继续接收附魔订单",
      "默认关闭。关闭时，只有订单页打开时，才会收录公会、说、喊和频道里的附魔订单。打开后，即使关掉插件窗口，也会继续接收并把新订单存到本地。" },
    { "whisper", "继续记录私聊",
      "默认关闭。关闭时，只有聊天页打开时，才会记下私聊。打开后，即使关掉插件窗口，也会继续记录收到和发出的私聊，之后仍可在聊天页查看。" },
    { "activity", "继续记录活动频道",
      "默认关闭。关闭时，只有本会活动页打开时，才会记录活动频道消息。打开后，即使关掉插件窗口，也会继续记下活动频道内容。" },
  }
  local function bindCheckTip(row, title, body)
    if not row or not body then return end
    row:EnableMouse(true)
    if row.box and row.GetFrameLevel then
      row.box:SetFrameLevel((row:GetFrameLevel() or 1) + 2)
    end
    local function showTip(owner)
      if not GameTooltip then return end
      GameTooltip:SetOwner(owner or row, "ANCHOR_RIGHT")
      GameTooltip:SetText(title or "", 1, 1, 1)
      GameTooltip:AddLine(body, 0.75, 0.78, 0.82, true)
      GameTooltip:Show()
    end
    local function hideTip()
      if not GameTooltip then return end
      if GameTooltip:IsOwned(row) or (row.box and GameTooltip:IsOwned(row.box)) then
        GameTooltip:Hide()
      end
    end
    row:SetScript("OnEnter", function(self) showTip(self) end)
    row:SetScript("OnLeave", hideTip)
    if row.box and row.box.HookScript then
      row.box:HookScript("OnEnter", function(self) showTip(self) end)
      row.box:HookScript("OnLeave", hideTip)
    end
  end
  bindCheckTip(debugRow, "调试",
    "默认关闭。打开后，WGA 出错会弹出窗口，错误全文在输入框里，可以选中复制。关掉后不再弹窗。")
  local bgShown = 0
  for i = 1, #bgRows do
    local spec = bgRows[i]
    local need = ({ upgrade = "upgrade", orders = "orders", whisper = "chat", activity = "guild" })[spec[1]]
    if need and WGA.ModuleOn and not WGA.ModuleOn(need) then
      -- 模块关掉后，对应后台开关不再显示
    else
    bgShown = bgShown + 1
    local row = Widgets:Check(generalPage, spec[2])
    row:SetPoint("TOPLEFT", 0, -272 - (bgShown - 1) * 28)
    row:SetOnClick(function(self)
      if WGA.SetBg then WGA.SetBg(spec[1], self:GetChecked() and true or false) end
      refreshConfig()
    end)
    bindCheckTip(row, spec[2], spec[3])
    p.bgChecks[spec[1]] = row
    end
  end

  local merchantHint = Widgets:Text(merchantPage, "small",
    "打开商人时按勾选自动修理。两项默认都关闭。鼠标放在勾选上可看说明。", "muted")
  merchantHint:SetPoint("TOPLEFT", 0, -8)
  merchantHint:SetPoint("TOPRIGHT", 0, -8)
  merchantHint:SetJustifyH("LEFT")
  if merchantHint.SetWordWrap then merchantHint:SetWordWrap(true) end
  p.merchantChecks = {}
  local merchantRows = {
    { "repair", "自动修理",
      "默认关闭。和能修理的商人对话时，用自己的金币修理全部装备。结束后聊天框会列出修理摘要；金币不够时写明没有修成。" },
    { "guild_repair", "优先公会修理",
      "默认关闭。要先打开自动修理。打开后，公会银行允许修理时先用公会资金；公会修不完或不能修时，再用自己的金币修完剩下的。" },
  }
  for i = 1, #merchantRows do
    local spec = merchantRows[i]
    local row = Widgets:Check(merchantPage, spec[2])
    row:SetPoint("TOPLEFT", 0, -36 - (i - 1) * 28)
    row:SetOnClick(function(self)
      local on = self:GetChecked() and true or false
      if WGA.SetMerchant then WGA.SetMerchant(spec[1], on) end
      refreshConfig()
    end)
    bindCheckTip(row, spec[2], spec[3])
    p.merchantChecks[spec[1]] = row
  end

  local bagProcessingCheck = Widgets:Check(merchantPage, "启用背包处理")
  bagProcessingCheck:SetPoint("TOPLEFT", 0, -104)
  bagProcessingCheck:SetOnClick(function(self)
    if WGA.SetBagProcessing then WGA.SetBagProcessing(self:GetChecked() and true or false) end
    refreshConfig()
  end)
  bindCheckTip(bagProcessingCheck, "启用背包处理",
    "关闭后隐藏背包处理按钮和分类标记，并停止自动出售和自动购买；自动修理不受影响。")
  p.bagProcessingCheck = bagProcessingCheck

  local bagListHint = Widgets:Text(merchantPage, "small",
    "背包处理：/wga bag，或商人旁的「出售」「购买」。打开背包后，左侧底部有「自动出售」「一键分解」「一键丢弃」「自动购买」。购买页预置当前职业常用补给，默认未选；只购买当前商人有售的物品。列表可按名称、品质和价格筛选；操作包含被筛选隐藏的已选物品。出售和购买需要打开商人；分解每次点一下，丢弃每次点一下处理一组，游戏可能额外要求确认。", "muted")
  bagListHint:SetPoint("TOPLEFT", 0, -156)
  bagListHint:SetPoint("TOPRIGHT", 0, -156)
  bagListHint:SetJustifyH("LEFT")
  if bagListHint.SetWordWrap then bagListHint:SetWordWrap(true) end
  local bagListBtn = Widgets:Button(merchantPage, "打开背包处理", 120, 26)
  bagListBtn:SetPoint("TOPLEFT", 0, -214)
  bagListBtn:SetScript("OnClick", function()
    if WGA.EnsureModule then WGA.EnsureModule("merchant") end
    if WGA.ShowBagList then
      WGA.ShowBagList()
    else
      print("|cffff6666WGA|r 商人模块未加载")
    end
  end)

  local bagUpgradeRow = Widgets:Check(bagPage, "显示装备提升值")
  bagUpgradeRow:SetPoint("TOPLEFT", 0, -8)
  bagUpgradeRow:SetOnClick(function(self)
    if WGA.SetBagUpgrade then WGA.SetBagUpgrade(self:GetChecked() and true or false) end
    refreshConfig()
  end)
  bindCheckTip(bagUpgradeRow, "显示装备提升值",
    "默认开启。背包和任务奖励里，可提升的装备在右下角显示提升值。左上角继续显示物品等级。算法和装备提升页相同，包含设置里的自定义权重。切换天赋后会重算。关掉后不再标记。")
  if WGA.BagUpgradeOn then
    bagUpgradeRow:SetChecked(WGA.BagUpgradeOn() and true or false)
  end
  p.bagUpgradeCheck = bagUpgradeRow
  local mouseTipRow = Widgets:Check(tipPage, "鼠标提示")
  mouseTipRow:SetPoint("TOPLEFT", 0, -8)
  mouseTipRow:SetOnClick(function(self)
    if WGA.SetMouseTip then WGA.SetMouseTip(self:GetChecked() and true or false) end
    refreshConfig()
  end)
  bindCheckTip(mouseTipRow, "鼠标提示",
    "默认开启。玩家提示显示职业色名字、职业图标，组队时再显示职责图标，以及公会、天赋、装等和 GearScore。职业、阵营和 PVP 会合成一行。物品提示显示物品等级和该件 GearScore。关掉后不再改系统提示。若仍启用 TacoTip，这里不会重复追加。")
  if WGA.MouseTipOn then
    mouseTipRow:SetChecked(WGA.MouseTipOn() and true or false)
  end
  p.mouseTipCheck = mouseTipRow

  pageSeparator(generalPage, -420)
  if WGA.MountUpgradeRuleSettings then
    local used = WGA.MountUpgradeRuleSettings(generalPage, -432) or 0
    generalScroll:SetContentHeight(math.max(780, 432 + used + 48))
  end
  showGeneralTab(settingsLocation().settings_general_tab)

  local aboutPage = makePage("about")
  pageTitle(aboutPage, "关于")
  local aboutScroll = Widgets:ScrollArea(aboutPage, 400, 400)
  aboutScroll:SetPoint("TOPLEFT", 0, -28)
  aboutScroll:SetPoint("BOTTOMRIGHT", 0, 0)
  aboutScroll:SetContentHeight(420)
  aboutPage = aboutScroll.child

  local aboutMeta = Widgets:Text(aboutPage, "small",
    "作者  宜阳县树皮软件开发工作室    版本  " .. tostring(WGA.VERSION or ""), "muted")
  aboutMeta:SetPoint("TOPLEFT", 0, -8)
  aboutMeta:SetPoint("TOPRIGHT", 0, -8)
  aboutMeta:SetJustifyH("LEFT")

  local aboutRows = {
    { "意见反馈", "https://wga.datakeep.site/feedback" },
    { "CurseForge", "https://www.curseforge.com/wow/addons/wga-guild-assistant" },
    { "示例网站", "https://wga.datakeep.site/" },
    { "源码", "https://github.com/oldfeel/wga" },
    { "微信", "oldfeel" },
    { "邮箱", "hyt5926@163.com" },
  }
  local aboutY = -36
  local labelW = 108
  p.aboutBoxes = {}
  for _, row in ipairs(aboutRows) do
    local label = Widgets:Text(aboutPage, "small", row[1], "muted")
    label:SetPoint("TOPLEFT", 0, aboutY - 4)
    label:SetWidth(labelW)
    label:SetJustifyH("LEFT")
    if label.SetWordWrap then label:SetWordWrap(false) end
    local box = Widgets:ReadOnlyInput(aboutPage, 360, 20, row[2])
    box:SetPoint("TOPLEFT", labelW + 8, aboutY)
    p.aboutBoxes[#p.aboutBoxes + 1] = box
    aboutY = aboutY - 30
  end
  local disclaimer = Widgets:Text(aboutPage, "small",
    "本工具由宜阳县树皮软件开发工作室以 MIT 协议开源提供，并非暴雪娱乐或网易官方产品。使用产生的账号风险由使用者自行承担。禁止利用本工具从事有偿代练、雇佣打手、账号或虚拟物品交易及相关撮合。", "muted")
  disclaimer:SetPoint("TOPLEFT", 0, aboutY - 4)
  disclaimer:SetPoint("TOPRIGHT", 0, aboutY - 4)
  disclaimer:SetJustifyH("LEFT")
  if disclaimer.SetWordWrap then disclaimer:SetWordWrap(true) end

  -- 角色：快照与自动保存
  local charPage = makePage("chars")
  pageTitle(charPage, "角色")

  pageSection(charPage, "快照与自动保存", -30)
  local snapIntro = Widgets:Text(charPage, "small", "本地快照 → 桌面端上传。无网络请求。", "muted")
  snapIntro:SetPoint("TOPLEFT", 0, -44)
  snapIntro:SetPoint("TOPRIGHT", 0, -44)
  snapIntro:SetJustifyH("LEFT")

  local autoRow = Widgets:Check(charPage, "有变化后自动保存")
  autoRow:SetPoint("TOPLEFT", 0, -64)
  autoRow:SetOnClick(function(self)
    if WGA.SetBg then
      WGA.SetBg("snapshot", self:GetChecked() and true or false)
    elseif WGA.SetAutoEnabled then
      WGA.SetAutoEnabled(self:GetChecked())
    end
    refreshConfig()
  end)
  do
    local tip = "默认开启。装备、天赋、任务、专业、副本进度等有变化后，先等下方的延迟分钟数（默认 2 分钟），再把当前角色写入本地快照。内容没变时不重复写。战斗中等到脱战再写。关掉后，只有点「立即快照」或退出游戏时才保存。插件本身不联网；桌面端若开了上传，会在快照更新后同步。"
    autoRow:EnableMouse(true)
    if autoRow.box then
      autoRow.box:SetFrameLevel((autoRow:GetFrameLevel() or 1) + 2)
    end
    local function showAutoTip(owner)
      if not GameTooltip then return end
      GameTooltip:SetOwner(owner or autoRow, "ANCHOR_RIGHT")
      GameTooltip:SetText("有变化后自动保存", 1, 1, 1)
      GameTooltip:AddLine(tip, 0.75, 0.78, 0.82, true)
      GameTooltip:Show()
    end
    local function hideAutoTip()
      if not GameTooltip then return end
      if GameTooltip:IsOwned(autoRow) or (autoRow.box and GameTooltip:IsOwned(autoRow.box)) then
        GameTooltip:Hide()
      end
    end
    autoRow:SetScript("OnEnter", showAutoTip)
    autoRow:SetScript("OnLeave", hideAutoTip)
    if autoRow.box and autoRow.box.HookScript then
      autoRow.box:HookScript("OnEnter", showAutoTip)
      autoRow.box:HookScript("OnLeave", hideAutoTip)
    end
  end
  p.autoCheck = autoRow

  local delayLabel = Widgets:Text(charPage, "body", "延迟写入（分钟）", "text")
  delayLabel:SetPoint("TOPLEFT", 0, -100)
  local box = Widgets:Input(charPage, 56, 22)
  box:SetPoint("LEFT", delayLabel, "RIGHT", 12, 0)
  box:SetNumeric(true)
  box:SetMaxLetters(3)
  local function applyInterval(self)
    local n = tonumber(self:GetText())
    if WGA.SetAutoInterval and n then
      self:SetText(tostring(WGA.SetAutoInterval(n)))
    end
    self:ClearFocus()
    refreshConfig()
  end
  box:SetScript("OnEnterPressed", applyInterval)
  box:SetScript("OnEditFocusLost", applyInterval)
  p.intervalBox = box

  local snapBtn = Widgets:Button(charPage, "立即快照", 120, 30)
  snapBtn:SetContained(true)
  snapBtn:SetPoint("TOPLEFT", 0, -132)
  snapBtn:SetScript("OnClick", function()
    if WGA.DoSnapshot then
      local ok, err = WGA.DoSnapshot(true)
      if not ok then print("|cffff6666WGA|r 采集失败: " .. tostring(err)) end
    end
    refreshConfig()
  end)

  local status = Widgets:Text(charPage, "small", "", "muted")
  status:SetPoint("TOPLEFT", 0, -170)
  status:SetPoint("TOPRIGHT", 0, -170)
  status:SetJustifyH("LEFT")
  p.statusText = status

  pageSeparator(charPage, -198)
  pageSection(charPage, "天赋联动", -210)
  local swapIntro = Widgets:Text(charPage, "small",
    "按当前角色分别保存。先在角色面板保存装备方案，再用 /冷却设置 保存冷却方案。战士还可以给每套天赋绑定姿态。", "muted")
  swapIntro:SetPoint("TOPLEFT", 0, -226)
  swapIntro:SetPoint("TOPRIGHT", 0, -226)
  swapIntro:SetJustifyH("LEFT")
  if swapIntro.SetWordWrap then swapIntro:SetWordWrap(true) end

  local swapWho = Widgets:Text(charPage, "small", "", "muted")
  swapWho:SetPoint("TOPLEFT", 0, -248)
  swapWho:SetPoint("TOPRIGHT", 0, -248)
  swapWho:SetJustifyH("LEFT")
  p.talentSwapWho = swapWho

  local autoGearRow = Widgets:Check(charPage, "切换天赋时自动换装")
  autoGearRow:SetPoint("TOPLEFT", 0, -270)
  autoGearRow:SetWidth(480)
  autoGearRow:SetOnClick(function(self)
    if WGA.TalentSwapSetFlag then
      WGA.TalentSwapSetFlag("auto_gear", self:GetChecked() and true or false)
    end
  end)
  bindCheckTip(autoGearRow, "切换天赋时自动换装",
    "默认开启。切换主天赋或次天赋后，换上该天赋绑定的装备方案。战斗中或正在施法时等到结束后再换。没绑定方案时不换装。")
  p.talentSwapAutoGear = autoGearRow

  local autoCdRow = Widgets:Check(charPage, "切换天赋时自动换冷却设置")
  autoCdRow:SetPoint("TOPLEFT", 0, -298)
  autoCdRow:SetWidth(480)
  autoCdRow:SetOnClick(function(self)
    if WGA.TalentSwapSetFlag then
      WGA.TalentSwapSetFlag("auto_cd", self:GetChecked() and true or false)
    end
  end)
  bindCheckTip(autoCdRow, "切换天赋时自动换冷却设置",
    "默认开启。切换天赋后，换成该天赋绑定的冷却方案。需要先打开冷却管理器，并用 /冷却设置 保存方案。切换后点头顶「点击重载冷却设置」，冷却条和时间才会一起更新。")
  p.talentSwapAutoCd = autoCdRow

  local reverseRow = Widgets:Check(charPage, "换装时自动切天赋和冷却设置")
  reverseRow:SetPoint("TOPLEFT", 0, -326)
  reverseRow:SetWidth(480)
  reverseRow:SetOnClick(function(self)
    if WGA.TalentSwapSetFlag then
      WGA.TalentSwapSetFlag("reverse", self:GetChecked() and true or false)
    end
  end)
  bindCheckTip(reverseRow, "换装时自动切天赋和冷却设置",
    "默认关闭。打开后，换上一套只绑定了一套天赋的装备方案时，会切到该天赋并换冷却设置。战士若绑定了姿态，也会提示切到该姿态。两套天赋绑了同一装备方案时不切天赋。战斗中等到脱战再切。")
  p.talentSwapReverse = reverseRow

  local gearHead = Widgets:Text(charPage, "small", "装备方案", "muted")
  gearHead:SetPoint("TOPLEFT", 200, -358)
  local cdHead = Widgets:Text(charPage, "small", "冷却方案", "muted")
  cdHead:SetPoint("TOPLEFT", 392, -358)
  local stanceHead = Widgets:Text(charPage, "small", "姿态", "muted")
  stanceHead:SetPoint("TOPLEFT", 504, -358)
  stanceHead:Hide()
  p.talentSwapGearHead = gearHead
  p.talentSwapCdHead = cdHead
  p.talentSwapStanceHead = stanceHead

  local SWAP_LABEL_W = 200
  local SWAP_GAP = 8
  local function layoutTalentSwapCols(stanceOn)
    local pageW = charPage:GetWidth() or 0
    if pageW < 80 then return end
    local cols = stanceOn and 3 or 2
    local avail = pageW - SWAP_LABEL_W
    local colW = math.floor((avail - SWAP_GAP * (cols - 1)) / cols)
    if colW < 80 then colW = 80 end
    local xs = {
      SWAP_LABEL_W,
      SWAP_LABEL_W + colW + SWAP_GAP,
      SWAP_LABEL_W + (colW + SWAP_GAP) * 2,
    }
    gearHead:ClearAllPoints()
    gearHead:SetPoint("TOPLEFT", xs[1], -358)
    cdHead:ClearAllPoints()
    cdHead:SetPoint("TOPLEFT", xs[2], -358)
    stanceHead:ClearAllPoints()
    stanceHead:SetPoint("TOPLEFT", xs[3], -358)
    for i = 1, 2 do
      local row = p.talentSwapRows and p.talentSwapRows[i]
      if row then
        local y = (i == 1) and -380 or -410
        if row.gear then
          if row.gear.Resize then row.gear:Resize(colW) end
          row.gear:ClearAllPoints()
          row.gear:SetPoint("TOPLEFT", xs[1], y + 2)
        end
        if row.cd then
          if row.cd.Resize then row.cd:Resize(colW) end
          row.cd:ClearAllPoints()
          row.cd:SetPoint("TOPLEFT", xs[2], y + 2)
        end
        if row.stance then
          if row.stance.Resize then row.stance:Resize(colW) end
          row.stance:ClearAllPoints()
          row.stance:SetPoint("TOPLEFT", xs[3], y + 2)
        end
      end
    end
  end
  p.layoutTalentSwapCols = layoutTalentSwapCols

  p.talentSwapRows = {}
  local function makeSwapRow(index, y)
    local row = {}
    row.label = Widgets:Text(charPage, "body", "天赋", "text")
    row.label:SetPoint("TOPLEFT", 0, y)
    row.hint = Widgets:Text(charPage, "small", "", "muted")
    row.hint:SetPoint("LEFT", row.label, "RIGHT", 8, 0)
    row.gear = Widgets:Dropdown(charPage, 180, 22)
    row.gear:SetPoint("TOPLEFT", 200, y + 2)
    row.cd = Widgets:Dropdown(charPage, 180, 22)
    row.cd:SetPoint("TOPLEFT", 392, y + 2)
    row.stance = Widgets:Dropdown(charPage, 180, 22)
    row.stance:SetPoint("TOPLEFT", 504, y + 2)
    row.stance:Hide()
    row.gear:SetOnChange(function(id)
      if WGA.TalentSwapSetGear then WGA.TalentSwapSetGear(index, id) end
    end)
    row.cd:SetOnChange(function(id)
      if WGA.TalentSwapSetCooldown then WGA.TalentSwapSetCooldown(index, id) end
    end)
    row.stance:SetOnChange(function(id)
      if WGA.TalentSwapSetStance then WGA.TalentSwapSetStance(index, id) end
    end)
    p.talentSwapRows[index] = row
    return row
  end
  makeSwapRow(1, -380)
  makeSwapRow(2, -410)
  charPage:HookScript("OnSizeChanged", function()
    local stanceOn = WGA.TalentSwapUsesStance and WGA.TalentSwapUsesStance()
    layoutTalentSwapCols(stanceOn)
  end)

  local swapHint = Widgets:Text(charPage, "small", "", "muted")
  swapHint:SetPoint("TOPLEFT", 0, -442)
  swapHint:SetPoint("TOPRIGHT", 0, -442)
  swapHint:SetJustifyH("LEFT")
  if swapHint.SetWordWrap then swapHint:SetWordWrap(true) end
  p.talentSwapHint = swapHint

  local function dropEnabled(drop, on)
    if not drop or not drop.btn then return end
    if on then
      drop.btn:Enable()
    else
      drop.btn:Disable()
      if drop.Close then drop:Close() end
    end
  end

  local function fillDrop(drop, opts, value, fallbackLabel)
    if not drop then return end
    local list = {}
    local found = false
    for _, opt in ipairs(opts or {}) do
      list[#list + 1] = opt
      if opt.id == value then found = true end
    end
    if (not found) and value ~= nil and fallbackLabel then
      list[#list + 1] = { id = value, label = fallbackLabel }
    end
    drop:SetOptions(list)
    drop:SetValue(value)
  end

  function WGA.RefreshTalentSwapSettings()
    local panel = settingsPanel
    if not panel or not panel.talentSwapRows then return end
    local flags = WGA.TalentSwapGet and WGA.TalentSwapGet() or {}
    if panel.talentSwapAutoGear then
      panel.talentSwapAutoGear:SetChecked(flags.auto_gear and true or false)
    end
    if panel.talentSwapAutoCd then
      panel.talentSwapAutoCd:SetChecked(flags.auto_cd and true or false)
    end
    if panel.talentSwapReverse then
      panel.talentSwapReverse:SetChecked(flags.reverse and true or false)
    end
    if panel.talentSwapWho and WGA.TalentSwapCharText then
      panel.talentSwapWho:SetText(WGA.TalentSwapCharText())
    end
    local groups = (WGA.TalentSwapGroupCount and WGA.TalentSwapGroupCount()) or 1
    local gearOpts = WGA.TalentSwapGearOptions and WGA.TalentSwapGearOptions() or { { id = "none", label = "不切换" } }
    local cdOpts = WGA.TalentSwapCooldownOptions and WGA.TalentSwapCooldownOptions() or { { id = "none", label = "不切换" } }
    local stanceOn = WGA.TalentSwapUsesStance and WGA.TalentSwapUsesStance()
    local stanceOpts = (stanceOn and WGA.TalentSwapStanceOptions and WGA.TalentSwapStanceOptions()) or { { id = "none", label = "不切换" } }
    local cdHint = WGA.TalentSwapCooldownHint and WGA.TalentSwapCooldownHint() or nil
    local cdOn = cdHint == nil
    if #gearOpts <= 1 then
      gearOpts = { { id = "none", label = "暂无装备方案" } }
    end
    if panel.talentSwapStanceHead then
      if stanceOn then panel.talentSwapStanceHead:Show() else panel.talentSwapStanceHead:Hide() end
    end
    if panel.layoutTalentSwapCols then
      panel.layoutTalentSwapCols(stanceOn)
    end
    for i = 1, 2 do
      local row = panel.talentSwapRows[i]
      if row then
        local show = i <= groups
        if show then
          row.label:Show()
          row.hint:Show()
          row.gear:Show()
          row.cd:Show()
          row.label:SetText((WGA.TalentSwapGroupLabel and WGA.TalentSwapGroupLabel(i)) or "天赋")
          row.hint:SetText((WGA.TalentSwapGroupHint and WGA.TalentSwapGroupHint(i)) or "")
          local gearVal = WGA.TalentSwapGetGear and WGA.TalentSwapGetGear(i) or "none"
          local cdVal = WGA.TalentSwapGetCooldown and WGA.TalentSwapGetCooldown(i) or "none"
          fillDrop(row.gear, gearOpts, gearVal, WGA.TalentSwapGearLabel and WGA.TalentSwapGearLabel(i))
          fillDrop(row.cd, cdOpts, cdVal, WGA.TalentSwapCooldownLabel and WGA.TalentSwapCooldownLabel(i))
          dropEnabled(row.gear, #gearOpts > 1 or gearVal ~= "none")
          dropEnabled(row.cd, cdOn)
          if row.stance then
            if stanceOn then
              row.stance:Show()
              local stanceVal = WGA.TalentSwapGetStance and WGA.TalentSwapGetStance(i) or "none"
              fillDrop(row.stance, stanceOpts, stanceVal, WGA.TalentSwapStanceLabel and WGA.TalentSwapStanceLabel(i))
              dropEnabled(row.stance, #stanceOpts > 1 or stanceVal ~= "none")
            else
              row.stance:Hide()
            end
          end
        else
          row.label:Hide()
          row.hint:Hide()
          row.gear:Hide()
          row.cd:Hide()
          if row.stance then row.stance:Hide() end
        end
      end
    end
    if panel.talentSwapHint then
      local hint = cdHint or ""
      if stanceOn then
        local stanceHint = "战士切姿态需要点一次头顶的姿态图标，游戏不允许插件直接切姿态。右键拖动可以移动图标。"
        hint = (hint ~= "" and (hint .. " ") or "") .. stanceHint
      end
      hint = (hint ~= "" and (hint .. " ") or "") .. "切换冷却设置后，点头顶按钮重载界面才会更新冷却条。"
      panel.talentSwapHint:SetText(hint)
    end
  end

  local classPage = makePage("class")
  pageTitle(classPage, "职业插件")
  local classTabs = {
    { id = "WARRIOR", label = "战士" },
    { id = "PALADIN", label = "圣骑士" },
    { id = "HUNTER", label = "猎人" },
    { id = "ROGUE", label = "潜行者" },
    { id = "PRIEST", label = "牧师" },
    { id = "SHAMAN", label = "萨满" },
    { id = "MAGE", label = "法师" },
    { id = "WARLOCK", label = "术士" },
    { id = "DRUID", label = "德鲁伊" },
  }
  local classBar = Widgets:TabBar(classPage, classTabs)
  classBar:SetPoint("TOPLEFT", 0, -32)
  classBar:SetHeight(40)
  p.classPluginBar = classBar
  local classEmpty = Widgets:Text(classPage, "body", "该职业暂无设置", "muted")
  classEmpty:SetPoint("TOPLEFT", 0, -88)
  p.classPluginEmpty = classEmpty
  local comprehendRow = Widgets:Check(classPage, "解读卷轴")
  comprehendRow:SetPoint("TOPLEFT", 0, -84)
  comprehendRow:SetOnClick(function(self)
    if WGA.SetComprehend then WGA.SetComprehend(self:GetChecked() and true or false) end
    refreshConfig()
  end)
  bindCheckTip(comprehendRow, "解读卷轴",
    "默认开启。只对已学会解读的法师生效。左键点按钮尝试解读一张未翻译卷轴，右键拖动可移动按钮。战斗中不能使用。关掉后不再显示按钮。")
  if WGA.ComprehendOn then
    comprehendRow:SetChecked(WGA.ComprehendOn() and true or false)
  end
  p.comprehendCheck = comprehendRow
  local shoutRow = Widgets:Check(classPage, "战斗怒吼监控")
  shoutRow:SetPoint("TOPLEFT", 0, -84)
  shoutRow:SetOnClick(function(self)
    if WGA.EnsureModule then WGA.EnsureModule("class") end
    if WGA.SetBattleShout then WGA.SetBattleShout(self:GetChecked() and true or false) end
    refreshConfig()
  end)
  bindCheckTip(shoutRow, "战斗怒吼监控",
    "默认开启。只对战士生效，战斗中在个人头像下方显示战斗怒吼剩余时间。非战斗时不显示。按住图标可以拖到别处，位置会记住。组队时如果能读到增益，会标出缺少战斗怒吼的人数。战斗中以自己的施法重新计时。关掉后不再显示。")
  shoutRow:Hide()
  p.shoutCheck = shoutRow
  local function showClassPlugin(id)
    local known = false
    for i = 1, #classTabs do
      if classTabs[i].id == id then known = true end
    end
    if not known then id = "WARRIOR" end
    p.classPluginId = id
    classBar:SetSelected(id)
    comprehendRow:Hide()
    shoutRow:Hide()
    if id == "MAGE" then
      comprehendRow:Show()
      classEmpty:Hide()
    elseif id == "WARRIOR" then
      shoutRow:Show()
      classEmpty:Hide()
    else
      classEmpty:Show()
    end
  end
  classBar:OnChange(showClassPlugin)
  local playerClass
  if UnitClass then
    local ok, _, classFile = pcall(UnitClass, "player")
    local hidden = false
    if ok and issecretvalue then
      local okSecret, yes = pcall(issecretvalue, classFile)
      hidden = okSecret and yes
    end
    if ok and not hidden and type(classFile) == "string" then
      playerClass = classFile
    end
  end
  showClassPlugin(playerClass)
  p.showClassPlugin = showClassPlugin

  local savedGroup = settingsLocation().settings_group
  if not menuButtons[savedGroup] then savedGroup = SETTINGS_GROUPS[1].id end
  selectGroup(savedGroup)
  settingsPanel = p
  return p
end

--- 显示设置页（页签切换到「设置」时调用）
function WGA.ShowSettingsPanel(parent)
  local p = WGA.MountSettingsPanel(parent)
  if not p then return nil end
  p:Show()
  refreshConfig()
  return p
end

function WGA.SelectSettingsGroup(id)
  local p = settingsPanel
  if p and p.selectGroup then
    p.selectGroup(id)
  end
end

function WGA.HideSettingsPanel()
  if settingsPanel and settingsPanel:IsShown() then
    settingsPanel:Hide()
  end
end

function WGA.RefreshSettingsPanel()
  refreshConfig()
end

local charsPanel
local charsUiRefreshing = false
local selectChar
local refreshCharDetail
local pendingSelfSelect = false
local charsEnterMode = "keep" -- restore: 重开窗口恢复提升页；details: 从其它页签进入看详情；keep: 就地刷新保持当前页
local selectSnapTab
local rebuildSnapTabs















local SLOT_LABEL = {
  HEAD = "头部", NECK = "颈部", SHOULDER = "肩部", BACK = "背部",
  CHEST = "胸部", SHIRT = "衬衣", TABARD = "战袍", WRIST = "手腕",
  HANDS = "手", WAIST = "腰部", LEGS = "腿部", FEET = "脚",
  FINGER1 = "手指", FINGER2 = "手指", TRINKET1 = "饰品", TRINKET2 = "饰品",
  MAINHAND = "主手", OFFHAND = "副手", RELIC = "圣物",
}
local ARMORY_LEFT = { "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "SHIRT", "TABARD", "WRIST" }
local ARMORY_RIGHT = { "HANDS", "WAIST", "LEGS", "FEET", "FINGER1", "FINGER2", "TRINKET1", "TRINKET2" }
local ARMORY_WEAPONS = { "MAINHAND", "OFFHAND", "RELIC" }















local QUALITY_RGB = {
  [0] = { 0.62, 0.62, 0.62 },
  [1] = { 1, 1, 1 },
  [2] = { 0.12, 1, 0 },
  [3] = { 0, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 },
  [5] = { 1, 0.5, 0 },
  [6] = { 0.9, 0.8, 0.5 },
  [7] = { 0, 0.8, 1 },
}















local function flavorLabel(f)
  if f == "forever" then return "无限" end
  if f == "classic" then return "怀旧" end
  if f == "retail" then return "正式" end
  return tostring(f or "?")
end















local RULESET_OPTS = {
  { id = "NORMAL", label = "普通" },
  { id = "PVP", label = "PvP" },
  { id = "RP", label = "角色扮演" },
  { id = "RP_PVP", label = "RP-PvP" },
  { id = "HARDCORE", label = "专家" },
}















local function rulesetLabel(rk)
  if rk == "NORMAL" then return "普通" end
  if rk == "PVP" then return "PvP" end
  if rk == "RP" then return "角色扮演" end
  if rk == "RP_PVP" then return "角色扮演 PvP" end
  if rk == "HARDCORE" then return "专家模式" end
  if rk == "UNKNOWN" or rk == nil or rk == "" then return "未设置" end
  return tostring(rk)
end















local function resolveRegionKey(g, summary)
  local region = (g and g.region_key) or (summary and summary.region_key) or ""
  if region == "" or region == "UNKNOWN" then
    if WGA.GetForeverRegionKey then
      region = WGA.GetForeverRegionKey() or "PVP"
    else
      region = "PVP"
    end
  end
  if region == "" or region == "UNKNOWN" then region = "PVP" end
  return region
end















local function equipBySlot(equipment)
  local map = {}
  if type(equipment) ~= "table" then return map end
  -- ipairs + pairs：兼容数组与稀疏表
  for _, e in ipairs(equipment) do
    if type(e) == "table" and type(e.slot) == "string" then
      map[e.slot] = e
    end
  end
  for _, e in pairs(equipment) do
    if type(e) == "table" and type(e.slot) == "string" then
      map[e.slot] = e
    end
  end
  return map
end















local function shortCaptured(ts)
  if type(ts) ~= "string" or ts == "" then return "—" end
  if #ts > 19 then return ts:sub(1, 19) end
  return ts
end

--- ISO 快照时间 → 「2026年12月18日 21:46」（角色页展示用，不需要 os 库）
local function formatCapturedCnShort(ts)
  if type(ts) ~= "string" or ts == "" then return "—" end
  local y, m, d, H, M = ts:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T%s](%d%d):(%d%d)")
  if not y then return shortCaptured(ts) end
  return string.format("%d年%d月%d日 %d:%s",
    tonumber(y) or 0, tonumber(m) or 0, tonumber(d) or 0, tonumber(H) or 0, tostring(M))
end

--- 公历日期 → 天数（相对 1970-01-01，纯整数运算；客户端没有 os 库）
local function daysFromCivil(y, m, d)
  y = y - ((m <= 2) and 1 or 0)
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

--- 快照时间的相对描述（「3 分钟前」之类），供悬停提示用；两端都按本地时间折算
local function relativeCaptured(ts)
  if type(ts) ~= "string" or ts == "" then return nil end
  local y, m, d, H, M, S = ts:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T%s](%d%d):(%d%d):(%d%d)")
  if not y then
    y, m, d, H, M = ts:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T%s](%d%d):(%d%d)")
    S = "0"
  end
  if not y or type(date) ~= "function" then return nil end
  local ok, nowTab = pcall(date, "*t")
  if not ok or type(nowTab) ~= "table" then return nil end
  local thenSec = daysFromCivil(tonumber(y) or 0, tonumber(m) or 1, tonumber(d) or 1) * 86400
    + (tonumber(H) or 0) * 3600 + (tonumber(M) or 0) * 60 + (tonumber(S) or 0)
  local nowSec = daysFromCivil(tonumber(nowTab.year) or 1970, tonumber(nowTab.month) or 1,
    tonumber(nowTab.day) or 1) * 86400
    + (tonumber(nowTab.hour) or 0) * 3600 + (tonumber(nowTab.min) or 0) * 60 + (tonumber(nowTab.sec) or 0)
  local diff = nowSec - thenSec
  if diff < 0 then diff = 0 end
  if diff < 60 then return "刚刚" end
  if diff < 3600 then return string.format("%d 分钟前", math.floor(diff / 60)) end
  if diff < 86400 then return string.format("%d 小时前", math.floor(diff / 3600)) end
  return string.format("%d 天前", math.floor(diff / 86400))
end















local function paintSlotRow(fs, item)
  if not fs then return end
  if item and item.name and item.name ~= "" then
    local q = tonumber(item.quality) or 1
    local c = QUALITY_RGB[q] or QUALITY_RGB[1]
    local ilvl = item.item_level and (" · " .. tostring(item.item_level)) or ""
    fs:SetText(tostring(item.name) .. ilvl)
    fs:SetTextColor(c[1], c[2], c[3], 1)
  else
    fs:SetText("空")
    Theme:ApplyText(fs, "muted")
  end
end















local function normalizeRulesetId(region)
  if type(region) ~= "string" or region == "" or region == "UNKNOWN" then
    return "PVP"
  end
  for _, opt in ipairs(RULESET_OPTS) do
    if opt.id == region then return region end
  end
  return "PVP"
end

--- 规则集改为自动识别，只同步只读文本
local function syncRulesetLabel(region)
  local p = charsPanel
  if not p or not p.rulesetText then return end
  local id = normalizeRulesetId(region)
  p.rulesetText:SetText(rulesetLabel(id))
end












local function enrichEquipSetItems(setItems, worn, isEquipped)
  if isEquipped and type(worn) == "table" and #worn > 0 then
    return worn
  end
  if type(setItems) ~= "table" or #setItems == 0 then
    return (type(worn) == "table" and worn) or {}
  end
  local bySlot, byId = {}, {}
  for _, e in ipairs(worn or {}) do
    if type(e) == "table" then
      if type(e.slot) == "string" then bySlot[e.slot] = e end
      if e.item_id then byId[tonumber(e.item_id) or e.item_id] = e end
    end
  end
  local out = {}
  for _, it in ipairs(setItems) do
    if type(it) == "table" then
      local tips = it.tooltip_lines
      if type(tips) == "table" and #tips > 0 then
        out[#out + 1] = it
      else
        local hit = nil
        if it.slot and bySlot[it.slot] and bySlot[it.slot].item_id == it.item_id then
          hit = bySlot[it.slot]
        elseif it.item_id then
          hit = byId[tonumber(it.item_id) or it.item_id]
        end
        if hit then
          out[#out + 1] = {
            slot = it.slot or hit.slot,
            item_id = it.item_id or hit.item_id,
            link = it.link or hit.link,
            name = it.name or hit.name,
            quality = it.quality or hit.quality,
            icon_file_id = it.icon_file_id or hit.icon_file_id,
            icon = it.icon or hit.icon,
            desc = it.desc or hit.desc,
            tooltip_lines = hit.tooltip_lines,
            transmog = it.transmog or hit.transmog,
            item_level = it.item_level or hit.item_level,
          }
        else
          out[#out + 1] = it
        end
      end
    end
  end
  return out
end

local function buildSnapTabs(snap, summary)
  local tabs = {}
  local worn = (snap and snap.equipment) or (summary and summary.equipment) or {}
  local sets = (snap and snap.equipment_sets) or {}
  -- 当前穿戴单独成页。方案可能只存了部分栏位，也不能代替正在穿的装备。
  tabs[#tabs + 1] = {
    key = "equip:current",
    kind = "equip",
    label = "当前装备",
    wearing = true,
    items = worn,
  }
  if type(sets) == "table" then
    for _, s in ipairs(sets) do
      local raw = (s.items and #s.items > 0) and s.items or {}
      tabs[#tabs + 1] = {
        key = "equip:" .. tostring(s.id or s.name or #tabs + 1),
        kind = "equip",
        label = s.name or "装备方案",
        wearing = s.is_equipped and true or false,
        items = enrichEquipSetItems(raw, worn, s.is_equipped),
      }
    end
  end
  local groups = (snap and snap.talents and snap.talents.groups) or (summary and summary.talents and summary.talents.groups) or {}
  if type(groups) == "table" and #groups > 0 then
    for i, g in ipairs(groups) do
      local idx = (type(g.index) == "number" and g.index > 0) and g.index or i
      local label = g.name or ("天赋" .. tostring(idx))
      if #groups >= 2 then
        label = (idx == 1) and "主天赋" or "次天赋"
      elseif label == "副天赋" then
        label = "次天赋"
      elseif #groups == 1 then
        label = "天赋"
      end
      tabs[#tabs + 1] = {
        key = "talent:" .. tostring(g.index or g.name or i),
        kind = "talent",
        label = label,
        active = g.active and true or false,
        group = g,
      }
    end
  else
    tabs[#tabs + 1] = {
      key = "talent:1",
      kind = "talent",
      label = "天赋",
      active = true,
      group = { name = "天赋", active = true, tabs = {}, nodes = {} },
    }
  end
  return tabs
end

local function defaultSnapTabKey(tabs)
  for _, t in ipairs(tabs or {}) do
    if t.key == "equip:current" then return t.key end
  end
  for _, t in ipairs(tabs or {}) do
    if t.kind == "equip" and t.wearing then return t.key end
  end
  return tabs and tabs[1] and tabs[1].key or ""
end

local function tabButtonLabel(tab)
  local label = tab.label or "?"
  if tab.kind == "talent" and tab.active then label = label .. " ·当前" end
  if tab.kind == "equip" and tab.wearing then label = label .. " ·穿着" end
  return label
end

selectSnapTab = function(key)
  local p = charsPanel
  if not p then return end
  local tabs = p.snapTabs or {}
  local hit = nil
  for _, tab in ipairs(tabs) do
    if tab.key == key then hit = tab break end
  end
  if not hit then hit = tabs[1] end
  if not hit then return end
  p.snapTabKey = hit.key
  if not charsUiRefreshing and WGA.HideUpgradePanel then WGA.HideUpgradePanel(true) end
  if not charsUiRefreshing and WGA.HideBuffPanel then WGA.HideBuffPanel() end
  for _, btn in ipairs(p.tabBtns or {}) do
    btn:SetSelected(btn._tabKey == hit.key)
  end
  local charInfo = p._charInfo
  if hit.kind == "talent" then
    if p.doll then p.doll:Hide() end
    if p.talentPanel then
      p.talentPanel:Show()
      local group = hit.group
      if hit.label == "天赋" and type(group) == "table" and group.name == "主天赋" then
        group = {
          name = "天赋",
          active = group.active,
          config_name = group.config_name,
          tabs = group.tabs,
          nodes = group.nodes,
          trees = group.trees,
        }
      end
      p.talentPanel:SetGroup(group)
    end
  else
    if p.talentPanel then
      p.talentPanel:Hide()
      if p.talentPanel.Clear then p.talentPanel:Clear() end
    end
    if p.doll then
      p.doll:Show()
      if charInfo then charInfo.wearing = hit.key == "equip:current" end
      if p.doll.SetEquipment then
        p.doll:SetEquipment(hit.items or {}, charInfo)
      end
    end
  end
end

rebuildSnapTabs = function(snap, summary)
  local p = charsPanel
  if not p or not p.tabBar then return end
  local tabs = buildSnapTabs(snap, summary)
  p.snapTabs = tabs
  p.tabBtns = p.tabBtns or {}
  for _, b in ipairs(p.tabBtns) do b:Hide() end

  local x = 0
  local function addLabel(text)
    local fs = p._tabLabels and p._tabLabels[text]
    if not fs then
      fs = Widgets:Text(p.tabBar, "small", text, "muted")
      p._tabLabels = p._tabLabels or {}
      p._tabLabels[text] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", x, 0)
    fs:Show()
    x = x + (fs:GetStringWidth() or 28) + 6
    return fs
  end
  for _, fs in pairs(p._tabLabels or {}) do fs:Hide() end

  local btnIdx = 0
  local function addBtn(tab)
    btnIdx = btnIdx + 1
    local btn = p.tabBtns[btnIdx]
    local label = tabButtonLabel(tab)
    local w = math.max(56, math.min(120, (label and #label or 4) * 7 + 16))
    -- 中文按字宽估
    if label then
      local n = 0
      for _ in string.gmatch(label, "[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
      w = math.max(56, math.min(128, n * 12 + 18))
    end
    if not btn then
      btn = Widgets:Button(p.tabBar, label, w, 22)
      btn:SetScript("OnClick", function(self)
        if self._tabKey then selectSnapTab(self._tabKey) end
      end)
      p.tabBtns[btnIdx] = btn
    else
      btn:SetWidth(w)
      btn:SetLabel(label)
    end
    btn._tabKey = tab.key
    btn:ClearAllPoints()
    btn:SetPoint("LEFT", x, 0)
    btn:Show()
    x = x + w + 4
  end

  local hasEquip, hasTalent = false, false
  for _, tab in ipairs(tabs) do
    if tab.kind == "equip" then hasEquip = true end
    if tab.kind == "talent" then hasTalent = true end
  end
  if hasEquip then
    addLabel("装备")
    for _, tab in ipairs(tabs) do
      if tab.kind == "equip" then addBtn(tab) end
    end
  end
  if hasEquip and hasTalent then
    x = x + 6
  end
  if hasTalent then
    addLabel("天赋")
    for _, tab in ipairs(tabs) do
      if tab.kind == "talent" then addBtn(tab) end
    end
  end

  local prefer = p.snapTabKey
  if not prefer or not (function()
    for _, tab in ipairs(tabs) do if tab.key == prefer then return true end end
  end)() then
    prefer = defaultSnapTabKey(tabs)
  end
  selectSnapTab(prefer)
end


--- 当前查看的是否为登录中的自己（决定是否显示附魔标记）
local function isSelfSummary(summary)
  if type(summary) ~= "table" then return false end
  local name = UnitName and UnitName("player")
  if not name or name == "" or not summary.name then return false end
  local function norm(v) return tostring(v or ""):gsub("%s+", ""):lower() end
  if norm(summary.name) ~= norm(name) then return false end
  local realm = GetRealmName and GetRealmName()
  if summary.realm and summary.realm ~= "" and realm and realm ~= "" then
    return norm(summary.realm) == norm(realm)
  end
  return true
end

selectChar = function(summary)
  local p = charsPanel
  if not p then return end
  p.selectedKey = summary and summary.key or nil
  p.hasSelection = summary ~= nil
  for _, line in ipairs(p.lines or {}) do
    line:SetSelected(line.data and line.data.key == p.selectedKey)
  end















  local snap = nil
  if summary and summary.key and WGADB and type(WGADB.chars) == "table" then
    snap = WGADB.chars[summary.key]
  end
  local c = (snap and snap.character) or {}
  local g = (snap and snap.guild) or {}
  local name = c.name or (summary and summary.name) or "?"
  local realm = c.realm or (summary and summary.realm) or ""
  local class = c.class or (summary and summary.class) or "?"
  local spec = c.spec or (summary and summary.spec) or ""
  if spec == "" and WGA.SpecNameFromTalents then
    spec = WGA.SpecNameFromTalents(snap or summary) or ""
  end
  local race = c.race or (summary and summary.race) or ""
  local raceFile = c.race_file or (summary and summary.race_file) or ""
  local sex = c.sex or (summary and summary.sex)
  local level = c.level or (summary and summary.level) or "?"
  local ilvl = c.item_level or (summary and summary.item_level) or "?"
  local guild = g.name or (summary and summary.guild_name) or "无公会"
  local flavor = g.flavor or (summary and summary.flavor) or "forever"
  local region = resolveRegionKey(g, summary)
  local equipment = (snap and snap.equipment) or (summary and summary.equipment)















  if not summary then
    if p.headTitle then p.headTitle:SetText("选择左侧角色") end
    if p.headFlavor then p.headFlavor:SetText("") end
    if p.headClass then p.headClass:SetText("同账号快照会显示在这里") end
    if p.headMeta then p.headMeta:SetText("") end
    if p.upgradeBtn then p.upgradeBtn:Hide() end
    if p.buffBtn then p.buffBtn:Hide() end
    if p.refreshBtn then p.refreshBtn:Hide() end
    if WGA.LayoutCharsDetailHeader then WGA.LayoutCharsDetailHeader(p) end
    p._charInfo = nil
    p.snapTabs = {}
    p.snapTabKey = nil
    for _, b in ipairs(p.tabBtns or {}) do b:Hide() end
    for _, fs in pairs(p._tabLabels or {}) do fs:Hide() end
    if p.doll and p.doll.SetEquipment then
      p.doll:SetEquipment(nil, nil)
      p.doll:Show()
    end
    if p.talentPanel then
      p.talentPanel:Hide()
      if p.talentPanel.Clear then p.talentPanel:Clear() end
    end
    if p.metaLeft then p.metaLeft:SetText("") end
    if p.metaRight then
      p.metaRight:SetText("")
      p.metaRight:Hide()
    end
    syncRulesetLabel("PVP")
    if WGA.HideUpgradePanel then WGA.HideUpgradePanel(false) end
    if WGA.HideBuffPanel then WGA.HideBuffPanel() end
    return
  end















  if p.headTitle then
    p.headTitle:SetText(string.format("%s%s", name, realm ~= "" and ("-" .. realm) or ""))
  end
  if p.headFlavor then
    p.headFlavor:SetText(flavorLabel(flavor))
  end
  if p.headClass then
    p.headClass:SetText(string.format(
      "%s%s · %s",
      class,
      (spec ~= "" and (" · " .. spec) or ""),
      guild
    ))
  end
  p._charInfo = {
    name = name, realm = realm, race = race, race_file = raceFile, sex = sex,
    class = class, spec = spec,
    level = level, item_level = ilvl,
    is_self = isSelfSummary(summary),
  }
  local wornN = 0
  if type(equipment) == "table" then
    for _, e in pairs(equipment) do
      if type(e) == "table" and e.name then wornN = wornN + 1 end
    end
  end
  local setN = #((snap and snap.equipment_sets) or {})
  local talN = #(((snap and snap.talents and snap.talents.groups) or {}))
  if p.headMeta then
    local capturedAt = snap and snap.captured_at or summary.captured_at
    p.headMeta._capturedAt = capturedAt
    p.headMeta:SetText(string.format(
      "采集 %s · 装备 %d · 方案 %d · 天赋组 %d",
      formatCapturedCnShort(capturedAt),
      wornN, setN, talN
    ))
  end
  syncRulesetLabel(region)
  if p.upgradeBtn then
    if isSelfSummary(summary) and (not WGA.ModuleOn or WGA.ModuleOn("upgrade")) then
      p.upgradeBtn:Show()
      if p.buffBtn then p.buffBtn:Show() end
    else
      p.upgradeBtn:Hide()
      if p.buffBtn then p.buffBtn:Hide() end
    end
  end
  if p.refreshBtn then p.refreshBtn:Show() end
  if WGA.LayoutCharsDetailHeader then WGA.LayoutCharsDetailHeader(p) end
  if not isSelfSummary(summary) and WGA.HideUpgradePanel then WGA.HideUpgradePanel(false) end
  if not isSelfSummary(summary) and WGA.HideBuffPanel then WGA.HideBuffPanel() end
  rebuildSnapTabs(snap, summary)

  local profLines = {}
  for _, pr in ipairs((snap and snap.professions) or {}) do
    profLines[#profLines + 1] = string.format(
      "%s %s/%s",
      tostring(pr.name or "?"),
      tostring(pr.skill_current or 0),
      tostring(pr.skill_max or 0)
    )
  end
  local lockLines = {}
  for i, lo in ipairs((snap and snap.lockouts) or {}) do
    if i > 6 then
      lockLines[#lockLines + 1] = "…"
      break
    end
    lockLines[#lockLines + 1] = string.format(
      "%s · %s · %s/%s",
      tostring(lo.instance_name or "?"),
      tostring(lo.difficulty or ""),
      tostring(lo.bosses_killed or 0),
      tostring(lo.bosses_total or 0)
    )
  end
  if p.metaLeft then
    local mt = "专业\n" .. (#profLines > 0 and table.concat(profLines, "\n") or "无")
    mt = mt .. "\n\n副本进度\n" .. (#lockLines > 0 and table.concat(lockLines, "\n") or "无")
    p.metaLeft:SetText(mt)
  end
  if p.metaRight then
    p.metaRight:SetText("")
    p.metaRight:Hide()
  end
end















local function refreshCharsPanel()
  local p = charsPanel
  if not p or not p:IsShown() then return end
  charsUiRefreshing = true
  for _, line in ipairs(p.lines or {}) do line:Hide() end
  local list = {}
  local flavor = "?"
  if WGA.ListAltSummaries then
    local ok, a, b = pcall(function()
      return WGA.ListAltSummaries(true)
    end)
    if ok then
      list = a or {}
      flavor = b or (WGA.DetectFlavor and WGA.DetectFlavor()) or "?"
    else
      if p.empty then
        p.empty:SetText("读取角色失败：\n" .. tostring(a))
        p.empty:Show()
      end
      selectChar(nil)
      charsUiRefreshing = false
      charsEnterMode = "keep"
      if WGA.HideUpgradePanel then WGA.HideUpgradePanel(false) end
      return
    end
  end
  if p.sideTitle then
    p.sideTitle:SetText(string.format("角色（%d）", #list))
  end
  if #list == 0 then
    if p.empty then
      p.empty:SetText(string.format(
        "当前版本（%s）尚无存档。\n各角色执行 /wga snapshot 后会出现在此。\n与桌面端共用 SavedVariables。",
        tostring(flavor)
      ))
      p.empty:Show()
    end
    selectChar(nil)
    if p.sideList then p.sideList:SetContentHeight(1) end
    charsUiRefreshing = false
    charsEnterMode = "keep"
    if WGA.HideUpgradePanel then WGA.HideUpgradePanel(false) end
    return
  end
  if p.empty then p.empty:Hide() end















  local listW = (p.sideList and p.sideList.child and p.sideList.child:GetWidth()) or 220
  local keep = p.selectedKey
  local first = nil
  local picked = nil
  local selfPick = nil
  for i, a in ipairs(list) do
    if i == 1 then first = a end
    if keep and a.key == keep then picked = a end
    if not selfPick and isSelfSummary(a) then selfPick = a end
    local line = p.lines[i]
    if not line then
      line = Widgets:Row(p.sideList.child, listW, 48)
      line:SetScript("OnClick", function(self)
        if self.data then selectChar(self.data) end
      end)
      p.lines[i] = line
    end
    line.data = a
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 52))
    line:SetWidth(listW)
    line:SetHeight(48)
    line.title:SetText(tostring(a.name or "?"))
    local bits = {}
    if a.class and a.class ~= "" then bits[#bits + 1] = tostring(a.class) end
    if a.spec and a.spec ~= "" then bits[#bits + 1] = tostring(a.spec) end
    local realmBit = (a.realm and a.realm ~= "") and tostring(a.realm) or "Forever"
    bits[#bits + 1] = realmBit
    if a.item_level then bits[#bits + 1] = tostring(a.item_level) end
    if a.guild_name and a.guild_name ~= "" then bits[#bits + 1] = tostring(a.guild_name) end
    line.sub:SetText(table.concat(bits, " · "))
    line:Show()
  end
  if p.sideList then p.sideList:SetContentHeight(math.max(48, #list * 52)) end
  -- 进入页签/重开窗口：默认落在当前登录角色；就地刷新（未请求）保持原选择
  if pendingSelfSelect then
    picked = selfPick
    pendingSelfSelect = false
  elseif not p.hasSelection then
    picked = selfPick
  end
  selectChar(picked or first)
  charsUiRefreshing = false
  local enter = charsEnterMode
  charsEnterMode = "keep"
  if enter == "restore" then
    -- 关窗前停在提升页：重开插件后回到上次页面
    local restored = WGA.RestoreUpgradePanel and WGA.RestoreUpgradePanel()
    if not restored and WGA.HideUpgradePanel then
      WGA.HideUpgradePanel(false)
    end
  elseif enter == "details" then
    -- 从其它页签进入角色页：固定看角色详情
    if WGA.HideUpgradePanel then WGA.HideUpgradePanel(true) end
  elseif WGA.IsUpgradePanelVisible and WGA.IsUpgradePanelVisible() then
    if WGA.RefreshUpgradePanel then WGA.RefreshUpgradePanel() end
  elseif WGA.HideUpgradePanel then
    WGA.HideUpgradePanel(false)
  end
end















function WGA.GetCharsDetailHost()
  return charsPanel and charsPanel.detailHost or nil
end

function WGA.MountCharsPanel(parent)
  if charsPanel then return charsPanel end
  if not Widgets or not Theme then return nil end















  local p = Widgets:Panel(parent)
  contentAnchor(p)
  p:Hide()
  p.lines = {}
  p:SetScript("OnShow", refreshCharsPanel)
  p:HookScript("OnHide", function()
    if WGA.CloseEnchantPicker then WGA.CloseEnchantPicker() end
  end)















  local sideW = 220
  local gap = 10
  local hostH = (parent and parent.GetHeight and parent:GetHeight()) or Theme.sizes.frameHeight
  local bodyH = hostH - Theme.sizes.headerHeight - 28















  -- 左侧角色列表（对齐桌面 CharacterSidebar）
  local side = Widgets:Panel(p)
  side:SetPoint("TOPLEFT", 8, -8)
  side:SetPoint("BOTTOMLEFT", 8, 8)
  side:SetWidth(sideW)
  p.sideHost = side















  p.sideTitle = Widgets:Text(side, "heading", "角色", "text")
  p.sideTitle:SetPoint("TOPLEFT", 10, -10)















  p.sideList = Widgets:ScrollArea(side, sideW - 16, math.max(120, bodyH - 56))
  p.sideList:SetPoint("TOPLEFT", 8, -34)
  p.sideList:SetPoint("BOTTOMRIGHT", -8, 8)















  p.empty = Widgets:Text(side, "small", "", "muted")
  p.empty:SetPoint("TOPLEFT", p.sideList, "TOPLEFT", 8, -8)
  p.empty:SetPoint("RIGHT", p.sideList, "RIGHT", -8, 0)
  p.empty:SetJustifyH("LEFT")
  if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end















  -- 右侧详情
  local detail = Widgets:Panel(p)
  detail:SetPoint("TOPLEFT", side, "TOPRIGHT", gap, 0)
  detail:SetPoint("BOTTOMRIGHT", -8, 8)
  p.detailHost = detail















  p.backBtn = Widgets:Button(detail, "← 返回活动", 110, 24)
  p.backBtn:SetPoint("TOPRIGHT", -12, -8)
  p.backBtn:Hide()
  p.backBtn:SetScript("OnClick", function()
    local tab = WGA._charsReturnTab or "guild"
    WGA._charsReturnTab = nil
    WGA._charsFocusName = nil
    WGA._charsFocusRealm = nil
    if WGA.SetMainTab then WGA.SetMainTab(tab) end
  end)

  p.headTitle = Widgets:Text(detail, "title", "选择左侧角色", "text")
  p.headTitle:SetPoint("TOPLEFT", 12, -10)
  p.headTitle:SetPoint("TOPRIGHT", -108, -10)
  p.headTitle:SetJustifyH("LEFT")















  -- 副行：版本 · 规则集（自动识别，只读） · 职业/公会
  p.headLine = CreateFrame("Frame", nil, detail)
  p.headLine:SetPoint("TOPLEFT", 12, -34)
  p.headLine:SetPoint("TOPRIGHT", -12, -34)
  p.headLine:SetHeight(26)

  p.headFlavor = Widgets:Text(p.headLine, "small", "", "muted")
  p.headFlavor:SetPoint("LEFT", 0, 0)

  local sep1 = Widgets:Text(p.headLine, "small", "·", "muted")
  sep1:SetPoint("LEFT", p.headFlavor, "RIGHT", 6, 0)

  p.rulesetText = Widgets:Text(p.headLine, "small", "", "muted")
  p.rulesetText:SetPoint("LEFT", sep1, "RIGHT", 8, 0)
  p.rulesetText:SetText("PvP")

  local sep2 = Widgets:Text(p.headLine, "small", "·", "muted")
  sep2:SetPoint("LEFT", p.rulesetText, "RIGHT", 8, 0)

  p.headClass = Widgets:Text(p.headLine, "small", "", "muted")
  p.headClass:SetPoint("LEFT", sep2, "RIGHT", 6, 0)
  p.headClass:SetPoint("RIGHT", p.headLine, "RIGHT", 0, 0)
  p.headClass:SetJustifyH("LEFT")

  p.headSub = Widgets:Text(detail, "small", "", "muted")
  p.headSub:Hide()

  p.headMeta = Widgets:Text(detail, "small", "", "muted")
  p.headMeta:SetPoint("TOPLEFT", 12, -62)
  p.headMeta:SetPoint("TOPRIGHT", -12, -62)
  p.headMeta:SetJustifyH("LEFT")
  -- 日期用中文格式显示，相对时间（「3 分钟前」）放进悬停提示
  p.headMeta:EnableMouse(true)
  p.headMeta:SetScript("OnEnter", function(self)
    local at = self._capturedAt
    if type(at) ~= "string" or at == "" or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("采集时间", 1, 0.82, 0)
    GameTooltip:AddLine(formatCapturedCnShort(at), 0.72, 0.78, 0.85)
    local relative = relativeCaptured(at)
    if relative then
      GameTooltip:AddLine("距现在：" .. relative, 0.6, 0.66, 0.72)
    end
    if shortCaptured(at) ~= formatCapturedCnShort(at) then
      GameTooltip:AddLine("原始值：" .. shortCaptured(at), 0.55, 0.6, 0.66)
    end
    GameTooltip:Show()
  end)
  p.headMeta:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  -- 装备提升：与角色名同一行右上角，主色实底更醒目
  p.upgradeBtn = Widgets:Button(detail, "装备提升", 88, 24)
  p.upgradeBtn:SetPoint("TOPRIGHT", -12, -8)
  if p.upgradeBtn.SetContained then p.upgradeBtn:SetContained(true) end
  p.upgradeBtn:SetScript("OnClick", function()
    if WGA.EnsureModule then WGA.EnsureModule("upgrade") end
    if WGA.ShowUpgradePanel then WGA.ShowUpgradePanel() end
  end)
  p.upgradeBtn:Hide()

  p.buffBtn = Widgets:Button(detail, "消耗品", 88, 24)
  p.buffBtn:SetPoint("LEFT", p.upgradeBtn, "RIGHT", 8, 0)
  if p.buffBtn.SetContained then p.buffBtn:SetContained(true) end
  p.buffBtn:SetScript("OnClick", function()
    if WGA.EnsureModule and not WGA.EnsureModule("upgrade") then
      print("|cffff6666WGA|r 无法加载装备提升模块")
      return
    end
    if WGA.ShowBuffPanel then WGA.ShowBuffPanel() end
  end)
  p.buffBtn:Hide()

  p.refreshBtn = Widgets:Button(detail, "刷新", 56, 24)
  p.refreshBtn:SetPoint("RIGHT", p.upgradeBtn, "LEFT", -8, 0)
  p.refreshBtn:SetScript("OnClick", function()
    if refreshCharDetail then refreshCharDetail() end
  end)
  p.refreshBtn:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("刷新角色详情", 1, 1, 1)
    GameTooltip:AddLine("重新采集当前角色的装备、天赋、专业和副本进度，并更新这一页。查看其他角色时，最新内容需要重新载入界面。", 0.75, 0.78, 0.82, true)
    GameTooltip:Show()
  end)
  p.refreshBtn:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  p.refreshBtn:Hide()

  p.tabBar = CreateFrame("Frame", nil, detail)
  p.tabBar:SetPoint("TOPLEFT", 12, -80)
  p.tabBar:SetPoint("TOPRIGHT", -12, -80)
  p.tabBar:SetHeight(24)
  p.tabBtns = {}
  p._tabLabels = {}
  p.snapTabs = {}

  p.contentHost = CreateFrame("Frame", nil, detail)
  p.contentHost:SetPoint("TOPLEFT", 8, -108)
  p.contentHost:SetPoint("BOTTOMRIGHT", -8, 78)

  p.doll = WGA.BuildArmoryDoll(p.contentHost)
  p.doll:SetPoint("TOPLEFT", 0, 0)
  p.doll:SetPoint("TOPRIGHT", 0, 0)

  p.talentPanel = WGA.BuildTalentPanel(p.contentHost)
  p.talentPanel:SetPoint("TOPLEFT", 0, 0)
  p.talentPanel:SetPoint("BOTTOMRIGHT", 0, 0)
  p.talentPanel:Hide()








  p.metaLeft = Widgets:Text(detail, "small", "", "muted")
  p.metaLeft:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 12, 10)
  p.metaLeft:SetPoint("TOPLEFT", detail, "BOTTOMLEFT", 12, 72)
  p.metaLeft:SetWidth(280)
  p.metaLeft:SetJustifyH("LEFT")
  p.metaLeft:SetJustifyV("TOP")
  if p.metaLeft.SetWordWrap then p.metaLeft:SetWordWrap(true) end















  p.metaRight = Widgets:Text(detail, "small", "", "muted")
  p.metaRight:Hide()















  charsPanel = p
  return p
end















local function normName(s)
  return tostring(s or ""):gsub("%s+", ""):lower()
end

local function findSummaryByName(name, realm)
  if not name or name == "" then return nil end
  local want = normName(name)
  local wantRealm = normName(realm)
  local list = {}
  if WGA.ListAltSummaries then
    local ok, a = pcall(function() return WGA.ListAltSummaries(true) end)
    if ok then list = a or {} end
  end
  local nameOnly = nil
  for _, s in ipairs(list) do
    if normName(s.name) == want then
      if wantRealm == "" or normName(s.realm) == wantRealm or wantRealm == "forever" then
        return s
      end
      if not nameOnly then nameOnly = s end
    end
  end
  return nameOnly
end

function WGA.ApplyCharsNavMode()
  local p = charsPanel
  if not p then return end
  local returning = WGA._charsReturnTab ~= nil
  if p.backBtn then
    if returning then
      local label = (WGA._charsReturnTab == "guild" or WGA._charsReturnTab == "activity") and ((WGA._charsReturnTab == "guild") and "← 返回公会" or "← 返回活动") or "← 返回"
      p.backBtn:SetLabel(label)
      p.backBtn:Show()
    else
      p.backBtn:Hide()
    end
  end
  if p.sideHost and p.detailHost then
    if returning then
      p.sideHost:Hide()
      p.detailHost:ClearAllPoints()
      p.detailHost:SetPoint("TOPLEFT", 8, -8)
      p.detailHost:SetPoint("BOTTOMRIGHT", -8, 8)
    else
      p.sideHost:Show()
      p.detailHost:ClearAllPoints()
      p.detailHost:SetPoint("TOPLEFT", p.sideHost, "TOPRIGHT", 10, 0)
      p.detailHost:SetPoint("BOTTOMRIGHT", -8, 8)
    end
  end
  if WGA.LayoutCharsDetailHeader then
    WGA.LayoutCharsDetailHeader(p)
  elseif p.headTitle then
    p.headTitle:ClearAllPoints()
    p.headTitle:SetPoint("TOPLEFT", 12, -10)
    if returning and p.backBtn then
      p.headTitle:SetPoint("TOPRIGHT", p.backBtn, "TOPLEFT", -8, 0)
    else
      p.headTitle:SetPoint("TOPRIGHT", -12, -10)
    end
  end
end

--- 角色详情顶栏：名字与右上角「返回 / 装备提升」同一行，不重叠
function WGA.LayoutCharsDetailHeader(p)
  p = p or charsPanel
  if not p or not p.headTitle then return end
  local right = nil
  if p.backBtn and p.backBtn:IsShown() then
    p.backBtn:ClearAllPoints()
    p.backBtn:SetPoint("TOPRIGHT", -12, -8)
    right = p.backBtn
  end
  if p.buffBtn and p.buffBtn:IsShown() then
    p.buffBtn:ClearAllPoints()
    if right then
      p.buffBtn:SetPoint("RIGHT", right, "LEFT", -8, 0)
    else
      p.buffBtn:SetPoint("TOPRIGHT", -12, -8)
    end
    right = p.buffBtn
  end
  if p.upgradeBtn and p.upgradeBtn:IsShown() then
    p.upgradeBtn:ClearAllPoints()
    if right then
      p.upgradeBtn:SetPoint("RIGHT", right, "LEFT", -8, 0)
    else
      p.upgradeBtn:SetPoint("TOPRIGHT", -12, -8)
    end
    right = p.upgradeBtn
  end
  if p.refreshBtn and p.refreshBtn:IsShown() then
    p.refreshBtn:ClearAllPoints()
    if right then
      p.refreshBtn:SetPoint("RIGHT", right, "LEFT", -8, 0)
    else
      p.refreshBtn:SetPoint("TOPRIGHT", -12, -8)
    end
    right = p.refreshBtn
  end
  p.headTitle:ClearAllPoints()
  p.headTitle:SetPoint("TOPLEFT", 12, -10)
  if right then
    p.headTitle:SetPoint("TOPRIGHT", right, "TOPLEFT", -8, 0)
  else
    p.headTitle:SetPoint("TOPRIGHT", -12, -10)
  end
end

--- 从活动打开角色详情页，并可返回活动（有本地快照则完整展示；否则展示报名摘要）
function WGA.OpenCharacterFromActivity(name, realm, meta)
  WGA._charsReturnTab = "activity"
  WGA._charsFocusName = name
  WGA._charsFocusRealm = realm or ""
  WGA._charsFocusMeta = type(meta) == "table" and meta or nil
  if WGA.SetMainTab then
    WGA.SetMainTab("chars")
  end
end

--- 下一次刷新角色页时默认选中当前登录角色（切页/重开窗口用；就地刷新不要调用）
function WGA.SelectCharsSelfNext()
  pendingSelfSelect = true
end

--- restore=重开窗口时恢复上次提升页；details=从其它页签进入时看角色详情
function WGA.PrepareCharsEnter(mode)
  if mode == "restore" or mode == "details" then
    charsEnterMode = mode
  else
    charsEnterMode = "keep"
  end
end

local function charDetailInCombat()
  if InCombatLockdown and InCombatLockdown() then return true end
  if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  return false
end

local function showCharDetailNotice(title, message, confirmText, onConfirm)
  if not Widgets or not Widgets.Confirm then
    print("|cff33ff99WGA|r " .. tostring(message or title or ""))
    return
  end
  Widgets:Confirm({
    title = title,
    message = message,
    confirmText = confirmText or "知道了",
    cancelText = onConfirm and "稍后" or "关闭",
    parent = UIParent,
    onConfirm = onConfirm,
  })
end

--- 角色详情刷新：当前角色重采后立刻重画；其他角色要读到新快照时提示重新载入
refreshCharDetail = function()
  local p = charsPanel
  if not p or not p.hasSelection then return end
  local viewingSelf = p._charInfo and p._charInfo.is_self
  if viewingSelf then
    if charDetailInCombat() then
      showCharDetailNotice(
        "暂时无法刷新",
        "战斗中不能重新采集装备和天赋。脱战后请再点一次刷新。",
        "知道了"
      )
      return
    end
    if not WGA.CaptureSnapshot then
      showCharDetailNotice("刷新失败", "快照功能还没准备好，请稍后再试。", "知道了")
      return
    end
    local ok, err = pcall(WGA.CaptureSnapshot, {
      announce = false,
      force = true,
      skip_unchanged = false,
    })
    if not ok then
      showCharDetailNotice("刷新失败", "角色详情没有更新：" .. tostring(err), "知道了")
      return
    end
    refreshCharsPanel()
    return
  end
  refreshCharsPanel()
  showCharDetailNotice(
    "需要重新载入界面",
    "当前查看的不是登录中的角色，这一页只能显示已经载入的快照。若该角色刚保存过新内容，重新载入界面后才会显示出来。",
    "重新载入",
    function()
      if WGA.DoReloadNow then WGA.DoReloadNow() end
    end
  )
end

function WGA.RefreshCharsPanel()
  refreshCharsPanel()
  WGA.ApplyCharsNavMode()
  local focus = WGA._charsFocusName
  if focus and focus ~= "" then
    local realm = WGA._charsFocusRealm
    local meta = WGA._charsFocusMeta
    local hit = findSummaryByName(focus, realm)
    WGA._charsFocusName = nil
    WGA._charsFocusRealm = nil
    WGA._charsFocusMeta = nil
    if hit then
      selectChar(hit)
    else
      -- 无本地快照：仍进入可返回的角色页，展示活动侧已知信息
      selectChar({
        key = nil,
        name = focus,
        realm = realm or "",
        class = meta and meta.class or "",
        spec = meta and meta.spec or "",
        level = meta and meta.level or nil,
        item_level = meta and meta.item_level or nil,
        guild_name = "",
      })
      print("|cff33ff99WGA|r 「" .. tostring(focus) .. "」暂无本地快照，仅显示活动已知信息；该角色 /wga snapshot 后可看装备天赋")
    end
  end
end


--- 从公会成员打开本机快照角色页，并可返回公会
function WGA.OpenCharacterFromGuild(name, realm)
  WGA._charsReturnTab = "guild"
  WGA._charsFocusName = name
  WGA._charsFocusRealm = realm or ""
  if WGA.SetMainTab then
    WGA.SetMainTab("chars")
  end
end

local guildPanel
local selectGuild
local refreshGuildPanel

function WGA.GetGuildInnerTab()
  WGADB = WGADB or {}
  WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
  if WGADB.ui.guild_inner_tab == "activity" then return "activity" end
  return "members"
end

function WGA.SetGuildInnerTab(id)
  WGADB = WGADB or {}
  WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
  WGADB.ui.guild_inner_tab = (id == "activity") and "activity" or "members"
  if guildPanel and guildPanel.innerTabs then
    guildPanel.innerTabs:SetSelected(WGADB.ui.guild_inner_tab)
  end
  return WGADB.ui.guild_inner_tab
end

function WGA.ShowGuildActivityHost()
  local p = guildPanel
  if not p then return end
  if p.detailHost then p.detailHost:Hide() end
  if p.innerTabs then p.innerTabs:SetSelected("activity") end
end

function WGA.ShowGuildMembersHost()
  local p = guildPanel
  if not p then return end
  if p.detailHost then p.detailHost:Show() end
  if p.innerTabs then p.innerTabs:SetSelected("members") end
end

local function guildNameKey(name)
  if type(name) ~= "string" then return "" end
  return string.lower((name:match("^%s*(.-)%s*$") or ""))
end

local function rosterForGuild(name)
  local key = guildNameKey(name)
  if key == "" then return nil end
  local roster = WGADB and WGADB.guild_roster
  if type(roster) == "table" and guildNameKey(roster.name) == key then
    return roster
  end
  local last = WGADB and WGADB.last and WGADB.last.guild
  if type(last) == "table" and guildNameKey(last.name) == key and type(last.members) == "table" then
    return last
  end
  return nil
end

local function localCharsInGuild(name)
  local key = guildNameKey(name)
  local out = {}
  if key == "" or not WGADB or type(WGADB.chars) ~= "table" then return out end
  for _, snap in pairs(WGADB.chars) do
    if type(snap) == "table" then
      local g = snap.guild
      local c = snap.character
      if type(g) == "table" and guildNameKey(g.name) == key and type(c) == "table" then
        out[#out + 1] = {
          name = c.name or "?",
          realm = c.realm or g.realm_name or "",
          class = c.class or "?",
          level = c.level or "?",
          spec = c.spec or "",
          item_level = c.item_level,
          online = nil,
          from_snap = true,
        }
      end
    end
  end
  table.sort(out, function(a, b)
    return tostring(a.name) < tostring(b.name)
  end)
  return out
end

local function countActivitiesForGuild(name)
  local key = guildNameKey(name)
  local n = 0
  if key == "" or not WGADB or type(WGADB.activity_cache) ~= "table" then return 0 end
  for _, a in ipairs(WGADB.activity_cache) do
    if type(a) == "table" and guildNameKey(a.guild_name) == key then
      n = n + 1
    end
  end
  return n
end

local function paintGuildMembers(p, rows, note)
  for _, line in ipairs(p.memberLines or {}) do line:Hide() end
  if not p.memberList then return end
  if #rows == 0 then
    if p.empty then
      p.empty:SetText(note or "暂无成员信息")
      p.empty:Show()
    end
    p.memberList:SetContentHeight(1)
    if p.more then p.more:Hide() end
    return
  end
  if p.empty then p.empty:Hide() end
  local listW = (p.memberList.child and p.memberList.child:GetWidth()) or 500
  local limit = 200
  local shown = math.min(limit, #rows)
  p.memberLines = p.memberLines or {}
  for i = 1, shown do
    local m = rows[i]
    local line = p.memberLines[i]
    if not line then
      line = Widgets:Row(p.memberList.child, listW, 40)
      line:SetScript("OnClick", function(self)
        local d = self.data
        if not d or not d.name then return end
        if WGA.OpenCharacterFromGuild then
          WGA.OpenCharacterFromGuild(d.name, d.realm)
        end
      end)
      p.memberLines[i] = line
    end
    line.data = m
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 44))
    line:SetWidth(listW)
    local mark = ""
    if m.online == true then mark = "● "
    elseif m.online == false then mark = "○ "
    end
    line.title:SetText(mark .. tostring(m.full_name or m.name or "?"))
    local bits = {}
    if m.rank and m.rank ~= "" then bits[#bits + 1] = tostring(m.rank) end
    if m.level then bits[#bits + 1] = "Lv" .. tostring(m.level) end
    if m.class and m.class ~= "" then bits[#bits + 1] = tostring(m.class) end
    if m.spec and m.spec ~= "" then bits[#bits + 1] = tostring(m.spec) end
    if m.zone and m.zone ~= "" then bits[#bits + 1] = tostring(m.zone) end
    if m.from_snap then bits[#bits + 1] = "本地快照" end
    line.sub:SetText(table.concat(bits, " · "))
    line:Show()
  end
  local extra = (#rows > limit) and 28 or 0
  p.memberList:SetContentHeight(math.max(40, shown * 44 + extra))
  if #rows > limit and p.more then
    p.more:SetText(string.format("仅显示前 %d / 共 %d 人", limit, #rows))
    p.more:Show()
  elseif p.more then
    p.more:Hide()
  end
end

selectGuild = function(g)
  local p = guildPanel
  if not p then return end
  p.selectedName = g and g.name or nil
  for _, line in ipairs(p.lines or {}) do
    local hit = line.data and p.selectedName and guildNameKey(line.data.name) == guildNameKey(p.selectedName)
    line:SetSelected(hit)
  end

  if g and WGA.SetActivityViewGuild and WGA.GetGuildInnerTab and WGA.GetGuildInnerTab() == "activity" then
    WGA.SetActivityViewGuild(g.name)
  end

  if not g then
    local inGuild = WGA.CurrentGuildName and WGA.CurrentGuildName()
    if not inGuild then
      if p.headTitle then p.headTitle:SetText("公会") end
      if p.summary then p.summary:SetText("加入公会后才能看活动和名册。") end
      if p.syncBtn then p.syncBtn:Hide() end
      paintGuildMembers(p, {}, "加入公会后才能看活动和名册。")
      return
    end
    if p.headTitle then p.headTitle:SetText("选择左侧公会") end
    if p.summary then p.summary:SetText("已知公会来自本角色、各角色快照与活动缓存。") end
    if p.syncBtn then p.syncBtn:Hide() end
    paintGuildMembers(p, {}, "请选择左侧公会")
    return
  end

  local inGuild = WGA.CurrentGuildName and WGA.CurrentGuildName()
  if not inGuild then
    if p.headTitle then p.headTitle:SetText(tostring(g.name)) end
    if p.summary then p.summary:SetText("加入公会后才能看活动和名册。") end
    if p.syncBtn then p.syncBtn:Hide() end
    paintGuildMembers(p, {}, "加入公会后才能看活动和名册。")
    return
  end

  if p.headTitle then p.headTitle:SetText(tostring(g.name)) end
  if p.syncBtn then
    if g.is_current then
      p.syncBtn:Show()
    else
      p.syncBtn:Hide()
    end
  end

  local roster = rosterForGuild(g.name)
  local snaps = localCharsInGuild(g.name)
  local actN = countActivitiesForGuild(g.name)
  local scopeLine = ""
  if type(g.scope) == "string" and g.scope ~= "" then
    scopeLine = "scope " .. g.scope
  elseif WGA.CurrentGuildScope and g.is_current then
    local key = WGA.CurrentGuildScope()
    if key then scopeLine = "scope " .. tostring(key) end
  end

  local summaryParts = {}
  if g.is_current then
    summaryParts[#summaryParts + 1] = "本角色公会"
  end
  if roster then
    local ranks = roster.ranks or {}
    local rankParts = {}
    for i = 1, math.min(6, #ranks) do
      local r = ranks[i]
      rankParts[#rankParts + 1] = tostring(r.name or ("阶" .. tostring(r.index or i)))
    end
    summaryParts[#summaryParts + 1] = string.format(
      "会员 %s · 在线 %s · 会阶 %d%s",
      tostring(roster.num_members or #(roster.members or {})),
      tostring(roster.num_online or 0),
      #ranks,
      roster.is_leader and " · 你是会长" or ""
    )
    if roster.captured_at then
      summaryParts[#summaryParts + 1] = "采集：" .. tostring(roster.captured_at)
    end
    if #rankParts > 0 then
      summaryParts[#summaryParts + 1] = "组织：" .. table.concat(rankParts, " · ")
    end
  else
    summaryParts[#summaryParts + 1] = string.format("本地快照角色 %d", #snaps)
    if g.is_current then
      summaryParts[#summaryParts + 1] = "尚未同步名册，可点右上角「同步公会信息」"
    else
      summaryParts[#summaryParts + 1] = "非本角色公会：仅显示本地快照角色"
    end
  end
  if actN > 0 then
    summaryParts[#summaryParts + 1] = "活动缓存 " .. tostring(actN)
  end
  if scopeLine ~= "" then
    summaryParts[#summaryParts + 1] = scopeLine
  end
  if p.summary then
    p.summary:SetText(table.concat(summaryParts, "\n"))
  end

  if roster and type(roster.members) == "table" and #roster.members > 0 then
    paintGuildMembers(p, roster.members, nil)
  elseif #snaps > 0 then
    paintGuildMembers(p, snaps, nil)
  else
    local tip
    if g.is_current then
      tip = "名册为空：请先打开游戏公会面板，再点「同步公会信息」。"
    else
      tip = "该公会暂无本地名册或快照角色。\n用对应角色 /wga snapshot，或切换到该会角色后同步名册。"
    end
    paintGuildMembers(p, {}, tip)
  end
end

refreshGuildPanel = function()
  local p = guildPanel
  if not p or not p:IsShown() then return end
  for _, line in ipairs(p.lines or {}) do line:Hide() end

  local list = (WGA.ListKnownGuilds and WGA.ListKnownGuilds()) or {}
  if p.sideTitle then
    p.sideTitle:SetText(string.format("公会（%d）", #list))
  end
  if #list == 0 then
    if p.emptySide then
      local tip = "尚无已知公会。\n请先用各角色 /wga snapshot，\n或同步本角色公会名册。"
      if not (WGA.CurrentGuildName and WGA.CurrentGuildName()) then
        tip = "加入公会后才能看活动和名册。"
      end
      p.emptySide:SetText(tip)
      p.emptySide:Show()
    end
    if p.sideList then p.sideList:SetContentHeight(1) end
    selectGuild(nil)
    return
  end
  if p.emptySide then p.emptySide:Hide() end

  local listW = (p.sideList and p.sideList.child and p.sideList.child:GetWidth()) or 220
  local keep = p.selectedName and guildNameKey(p.selectedName) or nil
  local first, picked = nil, nil
  for i, g in ipairs(list) do
    if i == 1 then first = g end
    if keep and guildNameKey(g.name) == keep then picked = g end
    local line = p.lines[i]
    if not line then
      line = Widgets:Row(p.sideList.child, listW, 48)
      line:SetScript("OnClick", function(self)
        if self.data then selectGuild(self.data) end
      end)
      p.lines[i] = line
    end
    line.data = g
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 52))
    line:SetWidth(listW)
    line:SetHeight(48)
    line.title:SetText(tostring(g.name or "?"))
    local bits = {}
    if g.is_current then bits[#bits + 1] = "本角色" end
    if rosterForGuild(g.name) then bits[#bits + 1] = "有名册" end
    local snapN = #localCharsInGuild(g.name)
    if snapN > 0 then bits[#bits + 1] = snapN .. " 快照" end
    local actN = countActivitiesForGuild(g.name)
    if actN > 0 then bits[#bits + 1] = actN .. " 活动" end
    if #bits == 0 then bits[1] = "已知" end
    line.sub:SetText(table.concat(bits, " · "))
    line:Show()
  end
  if p.sideList then p.sideList:SetContentHeight(math.max(48, #list * 52)) end
  selectGuild(picked or first)
end

function WGA.MountGuildPanel(parent)
  if guildPanel then return guildPanel end
  if not Widgets or not Theme then return nil end

  local p = Widgets:Panel(parent)
  contentAnchor(p)
  p:Hide()
  p.lines = {}
  p.memberLines = {}
  p:SetScript("OnShow", refreshGuildPanel)

  local sideW = 220
  local gap = 10
  local hostH = (parent and parent.GetHeight and parent:GetHeight()) or Theme.sizes.frameHeight
  local bodyH = hostH - Theme.sizes.headerHeight - 28

  local side = Widgets:Panel(p)
  side:SetPoint("TOPLEFT", 8, -8)
  side:SetPoint("BOTTOMLEFT", 8, 8)
  side:SetWidth(sideW)
  p.sideHost = side

  p.sideTitle = Widgets:Text(side, "heading", "公会", "text")
  p.sideTitle:SetPoint("TOPLEFT", 10, -10)

  p.sideList = Widgets:ScrollArea(side, sideW - 16, math.max(120, bodyH - 56))
  p.sideList:SetPoint("TOPLEFT", 8, -34)
  p.sideList:SetPoint("BOTTOMRIGHT", -8, 8)

  p.emptySide = Widgets:Text(side, "small", "", "muted")
  p.emptySide:SetPoint("TOPLEFT", p.sideList, "TOPLEFT", 8, -8)
  p.emptySide:SetPoint("RIGHT", p.sideList, "RIGHT", -8, 0)
  p.emptySide:SetJustifyH("LEFT")
  if p.emptySide.SetWordWrap then p.emptySide:SetWordWrap(true) end

  local inner = Widgets:TabBar(p, {
    { id = "members", label = "成员" },
    { id = "activity", label = "公会活动" },
  })
  inner:SetPoint("TOPLEFT", side, "TOPRIGHT", gap, 0)
  inner:SetSelected(WGA.GetGuildInnerTab())
  inner:OnChange(function(id)
    WGA.SetGuildInnerTab(id)
    if WGA.SetMainTab then WGA.SetMainTab("guild") end
  end)
  p.innerTabs = inner

  local detail = Widgets:Panel(p)
  detail:SetPoint("TOPLEFT", inner, "BOTTOMLEFT", 0, -8)
  detail:SetPoint("BOTTOMRIGHT", -8, 8)
  p.detailHost = detail

  p.headTitle = Widgets:Text(detail, "title", "选择左侧公会", "text")
  p.headTitle:SetPoint("TOPLEFT", 12, -10)
  p.headTitle:SetPoint("TOPRIGHT", -160, -10)
  p.headTitle:SetJustifyH("LEFT")

  local syncBtn = Widgets:Button(detail, "同步公会信息", 140, 28)
  syncBtn:SetContained(true)
  syncBtn:SetPoint("TOPRIGHT", -12, -8)
  syncBtn:Hide()
  syncBtn:SetScript("OnClick", function()
    if InCombatLockdown and InCombatLockdown() then
      print("|cffff6666WGA|r 战斗中请稍后再同步公会信息")
      return
    end
    if not WGA.CaptureGuildRoster then
      print("|cffff6666WGA|r 公会同步未加载")
      return
    end
    local ok, payloadOrErr = pcall(WGA.CaptureGuildRoster, {
      announce = true,
      will_reload = false,
    })
    if not ok then
      print("|cffff6666WGA|r 同步失败: " .. tostring(payloadOrErr))
      return
    end
    if not payloadOrErr then
      print("|cff33ff99WGA|r 未入会，无法同步")
      return
    end
    refreshGuildPanel()
  end)
  p.syncBtn = syncBtn

  p.summary = Widgets:Text(detail, "small", "", "muted")
  p.summary:SetPoint("TOPLEFT", 12, -42)
  p.summary:SetPoint("TOPRIGHT", -12, -42)
  p.summary:SetJustifyH("LEFT")
  if p.summary.SetWordWrap then p.summary:SetWordWrap(true) end
  p.summary:SetHeight(54)

  local listH = math.max(120, bodyH - 120)
  local hostW = (parent and parent.GetWidth and parent:GetWidth()) or Theme.sizes.frameWidth
  local memberW = math.max(200, hostW - Theme.sizes.inset * 2 - sideW - gap - 40)
  p.memberList = Widgets:ScrollArea(detail, memberW, listH)
  p.memberList:SetPoint("TOPLEFT", 12, -100)
  p.memberList:SetPoint("BOTTOMRIGHT", -12, 44)

  p.empty = Widgets:Text(detail, "small", "", "muted")
  p.empty:SetPoint("TOPLEFT", p.memberList, "TOPLEFT", 8, -8)
  p.empty:SetPoint("RIGHT", p.memberList, "RIGHT", -8, 0)
  p.empty:SetJustifyH("LEFT")
  if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end

  p.more = Widgets:Text(detail, "small", "", "muted")
  p.more:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 12, 8)
  p.more:Hide()

  guildPanel = p
  return p
end

function WGA.RefreshGuildPanel()
  refreshGuildPanel()
end

function WGA.ToggleConfig()
  if WGA.OpenActivitySettings then
    WGA.OpenActivitySettings()
    return
  end
  if WGA.ToggleActivityUI then
    WGA.ToggleActivityUI()
  end
end















function WGA.InitUI()
  if not Minimap then return end
  registerMinimap()
end


function WGA.ToggleAlts()
  if WGA.SetMainTab then
    WGA.SetMainTab("chars")
    return
  end
  if WGA.ToggleActivityUI then
    WGA.ToggleActivityUI()
  end
end







