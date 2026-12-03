--[[ 小地图按钮 + 设置 / 小号面板（与活动页同一套 Theme/Widgets）]]

local ICON = "Interface\\AddOns\\WGA\\Media\\minimap"
local Theme = WGA.Theme
local Widgets = WGA.Widgets

local function ensureDB()
  WGADB = WGADB or {}
  WGADB.minimap = WGADB.minimap or { angle = 220, hide = false }
  return WGADB.minimap
end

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
    if type(lastAt) == "string" and #lastAt > 22 then
      lastAt = lastAt:sub(1, 19)
    end
    config.statusText:SetText(string.format(
      "待写入：%s    最近快照：%s",
      st.dirty and "是" or "否",
      tostring(lastAt)
    ))
  end
  if config.hideMini then
    config.hideMini:SetChecked(ensureDB().hide and true or false)
  end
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

local function createConfig()
  if config then return config end
  if not Widgets or not Theme then
    print("|cffff6666WGA|r 主题未加载")
    return nil
  end

  local f = Widgets:Shell("WGAConfigFrame", UIParent)
  f:SetSize(400, 420)
  f.title:SetText("WGA 设置")
  f:Hide()
  f:SetScript("OnShow", refreshConfig)
  wireShell(f, "WGAConfigFrame")

  local body = Widgets:Panel(f)
  body:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 4))
  body:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)

  local y = -14
  local intro = Widgets:Text(body, "small", "本地快照 → 桌面端上传。无网络请求。与活动页同一主题。", "muted")
  intro:SetPoint("TOPLEFT", 14, y)
  intro:SetPoint("TOPRIGHT", -14, y)
  intro:SetJustifyH("LEFT")
  y = y - 28

  local autoRow = Widgets:Check(body, "有变化后自动保存")
  autoRow:SetPoint("TOPLEFT", 10, y)
  autoRow:SetOnClick(function(self)
    if WGA.SetAutoEnabled then WGA.SetAutoEnabled(self:GetChecked()) end
    refreshConfig()
  end)
  f.autoCheck = autoRow
  y = y - 32

  local delayLabel = Widgets:Text(body, "body", "延迟写入（分钟）", "text")
  delayLabel:SetPoint("TOPLEFT", 16, y)
  local box = Widgets:Input(body, 56, 22)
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
  f.intervalBox = box
  y = y - 36

  local snapBtn = Widgets:Button(body, "立即快照", 120, 32)
  snapBtn:SetContained(true)
  snapBtn:SetPoint("TOPLEFT", 14, y)
  snapBtn:SetScript("OnClick", function()
    if WGA.DoSnapshot then
      local ok, err = WGA.DoSnapshot(true)
      if not ok then print("|cffff6666WGA|r 采集失败: " .. tostring(err)) end
    end
    refreshConfig()
  end)

  local rosterBtn = Widgets:Button(body, "同步公会信息", 140, 28)
  rosterBtn:SetPoint("LEFT", snapBtn, "RIGHT", 8, 0)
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
  y = y - 40

  local actBtn = Widgets:Button(body, "本会活动", 100, 28)
  actBtn:SetPoint("TOPLEFT", 14, y)
  actBtn:SetScript("OnClick", function()
    closeFrameSafe(f)
    if WGA.ToggleActivityUI then WGA.ToggleActivityUI() end
  end)

  local altsBtn = Widgets:Button(body, "同账号角色", 110, 28)
  altsBtn:SetPoint("LEFT", actBtn, "RIGHT", 8, 0)
  altsBtn:SetScript("OnClick", function()
    if WGA.ToggleAlts then WGA.ToggleAlts() end
  end)
  y = y - 40

  local hideRow = Widgets:Check(body, "隐藏小地图按钮")
  hideRow:SetPoint("TOPLEFT", 10, y)
  hideRow:SetOnClick(function(self)
    local db = ensureDB()
    db.hide = self:GetChecked() and true or false
    if WGAMinimapButton then
      if db.hide then WGAMinimapButton:Hide() else WGAMinimapButton:Show() end
    end
  end)
  f.hideMini = hideRow
  y = y - 36

  local status = Widgets:Text(body, "small", "", "muted")
  status:SetPoint("TOPLEFT", 14, y)
  status:SetPoint("TOPRIGHT", -14, y)
  status:SetJustifyH("LEFT")
  f.statusText = status

  local tip = Widgets:Text(body, "small", "小地图：左键活动 · 右键快照 · /wga · /wga config", "muted")
  tip:SetPoint("BOTTOMLEFT", 14, 14)
  tip:SetPoint("BOTTOMRIGHT", -14, 14)
  tip:SetJustifyH("LEFT")

  config = f
  return f
end

function WGA.ToggleConfig()
  local f = createConfig()
  if not f then return end
  if f:IsShown() then
    closeFrameSafe(f)
  else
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
    GameTooltip:AddLine("左键：本会活动  右键：立即快照", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("活动页「设置」· 拖拽移动 · /wga", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      if WGA.DoSnapshot then
        local ok, err = WGA.DoSnapshot(true)
        if not ok then print("|cffff6666WGA|r 采集失败: " .. tostring(err)) end
      end
    else
      if WGA.ToggleActivityUI then
        WGA.ToggleActivityUI()
      elseif WGA.ToggleConfig then
        WGA.ToggleConfig()
      end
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
  if ensureDB().hide then btn:Hide() else btn:Show() end
end

local altsFrame

local function refreshAlts()
  local f = altsFrame
  if not f or not f.lines then return end
  for _, line in ipairs(f.lines) do line:Hide() end
  local list = {}
  if WGA.ListAltSummaries then
    list = select(1, WGA.ListAltSummaries(true)) or {}
  end
  f.title:SetText(string.format("同版本角色（%d）", #list))
  if #list == 0 then
    f.empty:SetText("尚无存档。各角色执行 /wga snapshot 后会累加到本账号。")
    f.empty:Show()
    f.detail:SetText("")
    return
  end
  f.empty:Hide()
  local listW = f.scrollChild:GetWidth() or 360
  for i, a in ipairs(list) do
    local line = f.lines[i]
    if not line then
      line = Widgets:Row(f.scrollChild, listW, 28)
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
    end
    line.data = a
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 32))
    line:SetWidth(listW)
    line.title:SetText(string.format("%s-%s", tostring(a.name), tostring(a.realm)))
    line.sub:SetText(string.format("%s · ilvl %s", tostring(a.guild_name or "无公会"), tostring(a.item_level or "?")))
    line:Show()
  end
  f.scrollChild:SetHeight(math.max(120, #list * 32))
end

function WGA.ToggleAlts()
  if not Widgets or not Theme then
    print("|cffff6666WGA|r 主题未加载")
    return
  end
  if not altsFrame then
    local f = Widgets:Shell("WGAAltsFrame", UIParent)
    f:SetSize(440, 460)
    f.title:SetText("WGA 角色")
    f:Hide()
    wireShell(f, "WGAAltsFrame")

    local body = Widgets:Panel(f)
    body:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 4))
    body:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)

    f.heading = Widgets:Text(body, "heading", "同版本角色", "text")
    f.heading:SetPoint("TOPLEFT", 12, -10)
    f.title = f.heading

    local scroll = CreateFrame("ScrollFrame", nil, body)
    scroll:SetPoint("TOPLEFT", 10, -34)
    scroll:SetPoint("BOTTOMRIGHT", -10, 130)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(380, 120)
    scroll:SetScrollChild(child)
    f.scroll = scroll
    f.scrollChild = child
    f.lines = {}

    f.empty = Widgets:Text(body, "small", "", "muted")
    f.empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 4, -4)
    f.empty:SetPoint("RIGHT", scroll, "RIGHT", -4, 0)
    f.empty:SetJustifyH("LEFT")

    f.detail = Widgets:Text(body, "small", "", "text")
    f.detail:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 4, -8)
    f.detail:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -12, 12)
    f.detail:SetJustifyH("LEFT")
    f.detail:SetJustifyV("TOP")
    if f.detail.SetWordWrap then f.detail:SetWordWrap(true) end

    altsFrame = f
  end
  if altsFrame:IsShown() then
    closeFrameSafe(altsFrame)
  else
    refreshAlts()
    altsFrame:Show()
  end
end
