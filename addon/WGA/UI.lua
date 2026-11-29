--[[ 小地图按钮 + 简易配置面板 ]]

-- 自定义小地图图标（Media/minimap.tga / .png）
local ICON = "Interface\\AddOns\\WGA\\Media\\minimap"

local function ensureDB()
  WGADB = WGADB or {}
  WGADB.minimap = WGADB.minimap or { angle = 220, hide = false }
  return WGADB.minimap
end

-- 与常见小地图按钮（LibDBIcon）一致：贴在小地图外缘，而不是内环
local minimapShapes = {
  ROUND = { true, true, true, true },
  SQUARE = { false, false, false, false },
  CORNER_TOPLEFT = { false, false, false, true },
  CORNER_TOPRIGHT = { false, false, true, false },
  CORNER_BOTTOMLEFT = { false, true, false, false },
  CORNER_BOTTOMRIGHT = { true, false, false, false },
  SIDE_LEFT = { false, true, false, true },
  SIDE_RIGHT = { true, false, true, false },
  SIDE_TOP = { false, false, true, true },
  SIDE_BOTTOM = { true, true, false, false },
  TRICORNER_TOPLEFT = { false, true, true, true },
  TRICORNER_TOPRIGHT = { true, false, true, true },
  TRICORNER_BOTTOMLEFT = { true, true, false, true },
  TRICORNER_BOTTOMRIGHT = { true, true, true, false },
}

local function updateMinimapPos(btn)
  local db = ensureDB()
  local angle = math.rad(db.angle or 220)
  local x, y = math.cos(angle), math.sin(angle)
  local q = 1
  if x < 0 then q = q + 1 end
  if y > 0 then q = q + 2 end
  local shape = (GetMinimapShape and GetMinimapShape()) or "ROUND"
  local quad = minimapShapes[shape] or minimapShapes.ROUND
  -- +5 把图标中心推到外圈，与系统追踪按钮对齐
  local w = (Minimap:GetWidth() / 2) + 5
  local h = (Minimap:GetHeight() / 2) + 5
  if quad[q] then
    x, y = x * w, y * h
  else
    local diagW = math.sqrt(2 * (w ^ 2)) - 10
    local diagH = math.sqrt(2 * (h ^ 2)) - 10
    x = math.max(-w, math.min(x * diagW, w))
    y = math.max(-h, math.min(y * diagH, h))
  end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local config

local function refreshConfig()
  if not config or not config:IsShown() then return end
  local st = WGA.GetAutoState and WGA.GetAutoState() or {}
  if config.autoCheck then
    config.autoCheck:SetChecked(st.enabled and true or false)
  end
  if config.intervalBox then
    config.intervalBox:SetText(tostring(st.interval_min or 2))
  end
  if config.statusText then
    local last = WGADB and WGADB.last
    local lastAt = (last and last.captured_at) or "尚无"
    -- 过长 ISO 截断，避免换行顶到底部提示
    if type(lastAt) == "string" and #lastAt > 22 then
      lastAt = lastAt:sub(1, 19)
    end
    config.statusText:SetText(string.format(
      "待写入：%s    最近快照：%s",
      st.dirty and "是" or "否",
      tostring(lastAt)
    ))
  end
end

local function clearFrameFocus(f)
  if not f then return end
  if f.intervalBox and f.intervalBox.ClearFocus then
    pcall(function() f.intervalBox:ClearFocus() end)
  end
  if f.GetChildren then
    local kids = { f:GetChildren() }
    for _, child in ipairs(kids) do
      if child and child.ClearFocus then
        pcall(function() child:ClearFocus() end)
      end
    end
  end
end

local function closeFrameSafe(f)
  if not f then return end
  clearFrameFocus(f)
  -- 战斗中模板自带 CloseButton 偶发关不掉：强制 Hide
  pcall(function() f:Hide() end)
end

local function wireCloseable(f, name)
  if not f then return end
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
  if f.CloseButton then
    f.CloseButton:SetScript("OnClick", function()
      closeFrameSafe(f)
    end)
  end
  -- Esc 关闭（UISpecialFrames）
  if name and UISpecialFrames then
    local found = false
    for _, n in ipairs(UISpecialFrames) do
      if n == name then found = true break end
    end
    if not found then
      table.insert(UISpecialFrames, name)
    end
  end
  f:SetScript("OnDragStart", function(self)
    if InCombatLockdown and InCombatLockdown() then
      return
    end
    self:StartMoving()
  end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
  end)
  f:SetScript("OnHide", function(self)
    clearFrameFocus(self)
  end)
end

local function createConfig()
  if config then return config end

  local f = CreateFrame("Frame", "WGAConfigFrame", UIParent, "BasicFrameTemplateWithInset")
  f:SetSize(340, 360)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:Hide()
  f:SetScript("OnShow", refreshConfig)
  wireCloseable(f, "WGAConfigFrame")

  if f.TitleText then
    f.TitleText:SetText("WGA 公会助手")
  else
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOP", 0, -6)
    t:SetText("WGA 公会助手")
  end

  local y = -36
  local intro = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  intro:SetPoint("TOPLEFT", 16, y)
  intro:SetPoint("TOPRIGHT", -16, y)
  intro:SetJustifyH("LEFT")
  intro:SetText("本地快照 → 桌面端上传。无网络请求。")
  y = y - 28

  local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  check:SetPoint("TOPLEFT", 12, y)
  check:SetScript("OnClick", function(self)
    if WGA.SetAutoEnabled then
      WGA.SetAutoEnabled(self:GetChecked())
    end
    refreshConfig()
  end)
  local checkLabel = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  checkLabel:SetPoint("LEFT", check, "RIGHT", 4, 0)
  checkLabel:SetText("有变化后自动保存")
  f.autoCheck = check
  y = y - 36

  local delayLabel = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  delayLabel:SetPoint("TOPLEFT", 18, y)
  delayLabel:SetText("延迟写入（分钟）")
  local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  box:SetSize(50, 20)
  box:SetPoint("LEFT", delayLabel, "RIGHT", 12, 0)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(3)
  box:SetScript("OnEnterPressed", function(self)
    local n = tonumber(self:GetText())
    if WGA.SetAutoInterval and n then
      self:SetText(tostring(WGA.SetAutoInterval(n)))
    end
    self:ClearFocus()
    refreshConfig()
  end)
  box:SetScript("OnEditFocusLost", function(self)
    local n = tonumber(self:GetText())
    if WGA.SetAutoInterval and n then
      self:SetText(tostring(WGA.SetAutoInterval(n)))
    end
    refreshConfig()
  end)
  f.intervalBox = box
  y = y - 36

  local snapBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  snapBtn:SetSize(120, 24)
  snapBtn:SetPoint("TOPLEFT", 18, y)
  snapBtn:SetText("立即快照")
  snapBtn:SetScript("OnClick", function()
    if WGA.DoSnapshot then
      local ok, err = WGA.DoSnapshot(true)
      if not ok then
        print("|cffff6666WGA|r 采集失败: " .. tostring(err))
      end
    end
    refreshConfig()
  end)

  local rosterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  rosterBtn:SetSize(140, 24)
  rosterBtn:SetPoint("LEFT", snapBtn, "RIGHT", 8, 0)
  rosterBtn:SetText("同步公会信息")
  rosterBtn:SetScript("OnClick", function()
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
    print("|cff33ff99WGA|r 公会组织/会员已写入内存，请 /reload 落盘供桌面端读取")
    refreshConfig()
  end)
  y = y - 34

  local hideMini = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  hideMini:SetPoint("TOPLEFT", 12, y)
  hideMini:SetScript("OnClick", function(self)
    local db = ensureDB()
    db.hide = self:GetChecked() and true or false
    if WGAMinimapButton then
      if db.hide then WGAMinimapButton:Hide() else WGAMinimapButton:Show() end
    end
  end)
  local hideLabel = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  hideLabel:SetPoint("LEFT", hideMini, "RIGHT", 4, 0)
  hideLabel:SetText("隐藏小地图按钮")
  f.hideMini = hideMini
  y = y - 36

  local tip = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  tip:SetPoint("BOTTOMLEFT", 16, 16)
  tip:SetPoint("BOTTOMRIGHT", -16, 16)
  tip:SetJustifyH("LEFT")
  tip:SetJustifyV("BOTTOM")
  tip:SetText("小地图：左键配置 · 右键快照 · 拖拽移动\nEsc/右上角关闭；命令：/wga config")

  local status = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  status:SetPoint("BOTTOMLEFT", tip, "TOPLEFT", 0, 12)
  status:SetPoint("BOTTOMRIGHT", tip, "TOPRIGHT", 0, 12)
  status:SetJustifyH("LEFT")
  status:SetJustifyV("BOTTOM")
  f.statusText = status

  config = f
  return f
end

function WGA.ToggleConfig()
  local f = createConfig()
  if f:IsShown() then
    closeFrameSafe(f)
  else
    if f.hideMini then
      f.hideMini:SetChecked(ensureDB().hide and true or false)
    end
    f:Show()
    refreshConfig()
  end
end

function WGA.InitUI()
  if WGAMinimapButton then
    updateMinimapPos(WGAMinimapButton)
    if ensureDB().hide then WGAMinimapButton:Hide() else WGAMinimapButton:Show() end
    return
  end

  local btn = CreateFrame("Button", "WGAMinimapButton", Minimap)
  btn:SetSize(32, 32)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("AnyUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local overlay = btn:CreateTexture(nil, "OVERLAY")
  overlay:SetSize(53, 53)
  overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  overlay:SetPoint("TOPLEFT")

  local icon = btn:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  icon:SetPoint("CENTER", 0, 1)
  btn.icon = icon

  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("WGA 公会助手")
    local st = WGA.GetAutoState and WGA.GetAutoState() or {}
    GameTooltip:AddLine(
      string.format("自动保存：%s（延迟 %d 分）", st.enabled and "开" or "关", st.interval_min or 2),
      0.7, 0.9, 0.7
    )
    GameTooltip:AddLine("左键：配置  右键：立即快照", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("拖拽：移动按钮", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      if WGA.DoSnapshot then
        local ok, err = WGA.DoSnapshot(true)
        if not ok then
          print("|cffff6666WGA|r 采集失败: " .. tostring(err))
        end
      end
    else
      WGA.ToggleConfig()
    end
  end)

  btn:SetScript("OnDragStart", function(self)
    self:LockHighlight()
    self:SetScript("OnUpdate", function(self)
      local mx, my = GetCursorPosition()
      local cx, cy = Minimap:GetCenter()
      local scale = Minimap:GetEffectiveScale()
      local db = ensureDB()
      db.angle = math.deg(math.atan2(my / scale - cy, mx / scale - cx))
      updateMinimapPos(self)
    end)
  end)
  btn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    self:UnlockHighlight()
  end)

  updateMinimapPos(btn)
  if ensureDB().hide then
    btn:Hide()
  else
    btn:Show()
  end
end

-- 同版本角色列表（最小可用）
local altsFrame

local function refreshAlts()
  local f = altsFrame
  if not f or not f.lines then return end
  for _, line in ipairs(f.lines) do
    line:Hide()
  end
  local list = {}
  if WGA.ListAltSummaries then
    list = select(1, WGA.ListAltSummaries(true)) or {}
  end
  f.title:SetText(string.format("WGA 同版本角色（%d）", #list))
  if #list == 0 then
    f.empty:SetText("尚无存档。各角色执行 /wga snapshot 后会累加到本账号。")
    f.empty:Show()
    f.detail:SetText("")
    return
  end
  f.empty:Hide()
  for i, a in ipairs(list) do
    local line = f.lines[i]
    if not line then
      line = CreateFrame("Button", nil, f.scrollChild)
      line:SetSize(360, 22)
      line:SetPoint("TOPLEFT", 0, -((i - 1) * 24))
      line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      line.text:SetPoint("LEFT", 4, 0)
      line.text:SetPoint("RIGHT", -4, 0)
      line.text:SetJustifyH("LEFT")
      line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      line:SetScript("OnClick", function(self)
        local d = self.data
        if not d then return end
        local eqNames = {}
        for _, e in ipairs(d.equipment or {}) do
          if e.name then eqNames[#eqNames + 1] = e.name end
        end
        local loadout = ""
        if d.talents and d.talents.loadout_string then
          loadout = tostring(d.talents.loadout_string)
          if #loadout > 80 then loadout = loadout:sub(1, 80) .. "…" end
        end
        f.detail:SetText(string.format(
          "%s-%s\n%s · Lv%s · ilvl %s\n公会：%s\n规则集：%s\n采集：%s\n装备：%s\n天赋串：%s",
          tostring(d.name), tostring(d.realm),
          tostring(d.class or "?"), tostring(d.level or "?"), tostring(d.item_level or "?"),
          tostring(d.guild_name or "无"),
          tostring(d.region_key or "?"),
          tostring(d.captured_at or "?"),
          (#eqNames > 0) and table.concat(eqNames, "、") or "无",
          loadout ~= "" and loadout or "无"
        ))
      end)
      f.lines[i] = line
    else
      line:SetPoint("TOPLEFT", 0, -((i - 1) * 24))
    end
    line.data = a
    line.text:SetText(string.format(
      "%s-%s · %s · ilvl %s",
      tostring(a.name), tostring(a.realm),
      tostring(a.guild_name or "无公会"),
      tostring(a.item_level or "?")
    ))
    line:Show()
  end
  f.scrollChild:SetHeight(math.max(120, #list * 24))
end

function WGA.ToggleAlts()
  if not altsFrame then
    local f = CreateFrame("Frame", "WGAAltsFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(420, 420)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:Hide()
    wireCloseable(f, "WGAAltsFrame")
    f.TitleText:SetText("WGA 角色")
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -32)
    f.title:SetText("WGA 同版本角色")

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -52)
    scroll:SetPoint("BOTTOMRIGHT", -30, 140)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(360, 120)
    scroll:SetScrollChild(child)
    f.scroll = scroll
    f.scrollChild = child
    f.lines = {}

    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 4, -4)
    f.empty:SetPoint("RIGHT", scroll, "RIGHT", -4, 0)
    f.empty:SetJustifyH("LEFT")

    f.detail = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.detail:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -8)
    f.detail:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
    f.detail:SetJustifyH("LEFT")
    f.detail:SetJustifyV("TOP")
    f.detail:SetWordWrap(true)

    altsFrame = f
  end
  if altsFrame:IsShown() then
    closeFrameSafe(altsFrame)
  else
    refreshAlts()
    altsFrame:Show()
  end
end
