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















local function minimapAnchor()
  if Minimap and Minimap.GetObjectType then
    return Minimap
  end
  if MinimapCluster and MinimapCluster.Minimap then
    return MinimapCluster.Minimap
  end
  return MinimapCluster or Minimap
end

local function updateMinimapPos(btn)
  if not btn then return end
  local host = minimapAnchor()
  if not host then return end
  local db = ensureDB()
  local ang = tonumber(db.angle)
  if not ang or ang ~= ang then
    ang = 220
    db.angle = ang
  end
  local angle = math.rad(ang)
  local x, y = math.cos(angle), math.sin(angle)
  local q = 1
  if x < 0 then q = q + 1 end
  if y > 0 then q = q + 2 end
  local shape = (GetMinimapShape and GetMinimapShape()) or "ROUND"
  local quad = minimapShapes[shape] or minimapShapes.ROUND
  local hw = host.GetWidth and host:GetWidth() or 140
  local hh = host.GetHeight and host:GetHeight() or 140
  if not hw or hw < 1 then hw = 140 end
  if not hh or hh < 1 then hh = 140 end
  local w = (hw / 2) + 5
  local h = (hh / 2) + 5
  if quad[q] then
    x, y = x * w, y * h
  else
    local diagW = math.sqrt(2 * (w ^ 2)) - 10
    local diagH = math.sqrt(2 * (h ^ 2)) - 10
    x = math.max(-w, math.min(x * diagW, w))
    y = math.max(-h, math.min(y * diagH, h))
  end
  if btn:GetParent() ~= host then
    btn:SetParent(host)
  end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", host, "CENTER", x, y)
end

local function applyMinimapVisibility(btn)
  btn = btn or rawget(_G, "WGAMinimapButton")
  if not btn then return end
  local db = ensureDB()
  btn:SetAlpha(1)
  btn:SetScale(1)
  if db.hide then
    btn:Hide()
  else
    btn:Show()
  end
  updateMinimapPos(btn)
end

function WGA.ResetMinimapButton(opts)
  opts = opts or {}
  local db = ensureDB()
  if opts.unhide ~= false then
    db.hide = false
  end
  if opts.resetAngle then
    db.angle = 220
  end
  if rawget(_G, "WGAMinimapButton") then
    applyMinimapVisibility(WGAMinimapButton)
  elseif WGA.InitUI then
    WGA.InitUI()
  end
  if opts.quiet then return end
  if WGAMinimapButton and not db.hide then
    print("|cff33ff99WGA|r 小地图按钮已重置显示（可拖动调整位置）")
  elseif db.hide then
    print("|cff33ff99WGA|r 小地图按钮仍为隐藏，请在设置里取消「隐藏小地图按钮」")
  else
    print("|cffff6666WGA|r 未能创建小地图按钮（可能小地图未加载）")
  end
end

local function scheduleMinimapRefresh()
  local delays = { 0.5, 1.5, 3.0 }
  for _, sec in ipairs(delays) do
    if C_Timer and C_Timer.After then
      C_Timer.After(sec, function()
        if WGAMinimapButton then
          applyMinimapVisibility(WGAMinimapButton)
        elseif WGA.InitUI then
          pcall(WGA.InitUI)
        end
      end)
    end
  end
end















local settingsPanel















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
  if p.intervalBox then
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















--- 设置页（主窗 Tab）
function WGA.MountSettingsPanel(parent)
  if settingsPanel then return settingsPanel end
  if not Widgets or not Theme then
    print("|cffff6666WGA|r 主题未加载")
    return nil
  end















  local p = Widgets:Panel(parent)
  contentAnchor(p)
  p:Hide()
  p:SetScript("OnShow", refreshConfig)
  p:SetScript("OnHide", function(self) clearFrameFocus(self) end)















  local heading = Widgets:Text(p, "title", "设置", "text")
  heading:SetPoint("TOPLEFT", 14, -12)















  local y = -44
  local intro = Widgets:Text(p, "small", "本地快照 → 桌面端上传。无网络请求。", "muted")
  intro:SetPoint("TOPLEFT", 14, y)
  intro:SetPoint("TOPRIGHT", -14, y)
  intro:SetJustifyH("LEFT")
  y = y - 28















  local autoRow = Widgets:Check(p, "有变化后自动保存")
  autoRow:SetPoint("TOPLEFT", 10, y)
  autoRow:SetOnClick(function(self)
    if WGA.SetAutoEnabled then WGA.SetAutoEnabled(self:GetChecked()) end
    refreshConfig()
  end)
  p.autoCheck = autoRow
  y = y - 32















  local delayLabel = Widgets:Text(p, "body", "延迟写入（分钟）", "text")
  delayLabel:SetPoint("TOPLEFT", 16, y)
  local box = Widgets:Input(p, 56, 22)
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
  y = y - 36















  local snapBtn = Widgets:Button(p, "立即快照", 120, 32)
  snapBtn:SetContained(true)
  snapBtn:SetPoint("TOPLEFT", 14, y)
  snapBtn:SetScript("OnClick", function()
    if WGA.DoSnapshot then
      local ok, err = WGA.DoSnapshot(true)
      if not ok then print("|cffff6666WGA|r 采集失败: " .. tostring(err)) end
    end
    refreshConfig()
  end)
  y = y - 44















  local hideRow = Widgets:Check(p, "隐藏小地图按钮")
  hideRow:SetPoint("TOPLEFT", 10, y)
  hideRow:SetOnClick(function(self)
    local db = ensureDB()
    db.hide = self:GetChecked() and true or false
    if WGA.ResetMinimapButton then
      WGA.ResetMinimapButton({ unhide = not db.hide, resetAngle = false, quiet = true })
    elseif WGAMinimapButton then
      applyMinimapVisibility(WGAMinimapButton)
    end
  end)
  p.hideMini = hideRow
  y = y - 36















  local status = Widgets:Text(p, "small", "", "muted")
  status:SetPoint("TOPLEFT", 14, y)
  status:SetPoint("TOPRIGHT", -14, y)
  status:SetJustifyH("LEFT")
  p.statusText = status















  local tip = Widgets:Text(p, "small", "小地图：左键打开 · 右键快照 · /wga", "muted")
  tip:SetPoint("BOTTOMLEFT", 14, 14)
  tip:SetPoint("BOTTOMRIGHT", -14, 14)
  tip:SetJustifyH("LEFT")















  settingsPanel = p
  return p
end















function WGA.RefreshSettingsPanel()
  refreshConfig()
end















local charsPanel
local selectChar
local applyRulesetChoice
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

local function syncRulesetDropdown(region)
  local p = charsPanel
  if not p or not p.rulesetDrop then return end
  local id = normalizeRulesetId(region)
  if p.rulesetDrop.SetValue then
    p.rulesetDrop:SetValue(id)
  end
end

applyRulesetChoice = function(id)
  if type(id) ~= "string" or id == "" then return end
  if WGA.SetForeverRegionKey then
    WGA.SetForeverRegionKey(id)
  end
  syncRulesetDropdown(id)
  local p = charsPanel
  if not p or not p.selectedKey then return end
  for _, line in ipairs(p.lines or {}) do
    if line.data and line.data.key == p.selectedKey then
      selectChar(line.data)
      return
    end
  end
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
  if type(sets) == "table" and #sets > 0 then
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
  else
    tabs[#tabs + 1] = {
      key = "equip:current",
      kind = "equip",
      label = "当前装备",
      wearing = true,
      items = worn,
    }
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
  for _, btn in ipairs(p.tabBtns or {}) do
    btn:SetSelected(btn._tabKey == hit.key)
  end
  local charInfo = p._charInfo
  if hit.kind == "talent" then
    if p.doll then p.doll:Hide() end
    if p.talentPanel then
      p.talentPanel:Show()
      p.talentPanel:SetGroup(hit.group)
    end
  else
    if p.talentPanel then
      p.talentPanel:Hide()
      if p.talentPanel.Clear then p.talentPanel:Clear() end
    end
    if p.doll then
      p.doll:Show()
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


selectChar = function(summary)
  local p = charsPanel
  if not p then return end
  p.selectedKey = summary and summary.key or nil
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
  local race = c.race or ""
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
    syncRulesetDropdown("PVP")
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
    name = name, realm = realm, race = race, class = class, spec = spec,
    level = level, item_level = ilvl,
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
    p.headMeta:SetText(string.format(
      "采集 %s · 装备 %d · 方案 %d · 天赋组 %d",
      shortCaptured(snap and snap.captured_at or summary.captured_at),
      wornN, setN, talN
    ))
  end
  syncRulesetDropdown(region)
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
    return
  end
  if p.empty then p.empty:Hide() end















  local listW = (p.sideList and p.sideList.child and p.sideList.child:GetWidth()) or 220
  local keep = p.selectedKey
  local first = nil
  local picked = nil
  for i, a in ipairs(list) do
    if i == 1 then first = a end
    if keep and a.key == keep then picked = a end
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
  selectChar(picked or first)
end















function WGA.MountCharsPanel(parent)
  if charsPanel then return charsPanel end
  if not Widgets or not Theme then return nil end















  local p = Widgets:Panel(parent)
  contentAnchor(p)
  p:Hide()
  p.lines = {}
  p:SetScript("OnShow", refreshCharsPanel)















  local sideW = 220
  local gap = 10
  local bodyH = Theme.sizes.frameHeight - Theme.sizes.headerHeight - 28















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
    local tab = WGA._charsReturnTab or "activity"
    WGA._charsReturnTab = nil
    WGA._charsFocusName = nil
    WGA._charsFocusRealm = nil
    if WGA.SetMainTab then WGA.SetMainTab(tab) end
  end)

  p.headTitle = Widgets:Text(detail, "title", "选择左侧角色", "text")
  p.headTitle:SetPoint("TOPLEFT", 12, -10)
  p.headTitle:SetPoint("TOPRIGHT", -12, -10)
  p.headTitle:SetJustifyH("LEFT")















  -- 副行：版本 · 规则集下拉 · 职业/公会
  p.headLine = CreateFrame("Frame", nil, detail)
  p.headLine:SetPoint("TOPLEFT", 12, -34)
  p.headLine:SetPoint("TOPRIGHT", -12, -34)
  p.headLine:SetHeight(26)

  p.headFlavor = Widgets:Text(p.headLine, "small", "", "muted")
  p.headFlavor:SetPoint("LEFT", 0, 0)

  local sep1 = Widgets:Text(p.headLine, "small", "·", "muted")
  sep1:SetPoint("LEFT", p.headFlavor, "RIGHT", 6, 0)

  p.rulesetDrop = Widgets:Dropdown(p.headLine, 108, 22)
  p.rulesetDrop:SetPoint("LEFT", sep1, "RIGHT", 8, 0)
  p.rulesetDrop:SetOptions(RULESET_OPTS)
  p.rulesetDrop:SetValue("PVP")
  p.rulesetDrop:SetOnChange(function(id)
    applyRulesetChoice(id)
  end)

  local sep2 = Widgets:Text(p.headLine, "small", "·", "muted")
  sep2:SetPoint("LEFT", p.rulesetDrop, "RIGHT", 8, 0)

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

  -- 装备方案 / 天赋（对齐桌面 SnapshotView tabs）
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
      local label = (WGA._charsReturnTab == "guild") and "← 返回公会" or "← 返回活动"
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
  if p.headTitle then
    p.headTitle:ClearAllPoints()
    p.headTitle:SetPoint("TOPLEFT", 12, -10)
    if returning and p.backBtn then
      p.headTitle:SetPoint("TOPRIGHT", p.backBtn, "TOPLEFT", -8, 0)
    else
      p.headTitle:SetPoint("TOPRIGHT", -12, -10)
    end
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

  if not g then
    if p.headTitle then p.headTitle:SetText("选择左侧公会") end
    if p.summary then p.summary:SetText("已知公会来自本角色、各角色快照与活动缓存。") end
    if p.syncBtn then p.syncBtn:Hide() end
    paintGuildMembers(p, {}, "请选择左侧公会")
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
      p.emptySide:SetText("尚无已知公会。\n请先用各角色 /wga snapshot，\n或同步本角色公会名册。")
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
  local bodyH = Theme.sizes.frameHeight - Theme.sizes.headerHeight - 28

  local side = Widgets:Panel(p)
  side:SetPoint("TOPLEFT", 8, -8)
  side:SetPoint("BOTTOMLEFT", 8, 8)
  side:SetWidth(sideW)
  p.sideHost = side

  p.sideTitle = Widgets:Text(side, "heading", "公会", "text")
  p.sideTitle:SetPoint("TOPLEFT", 10, -10)

  p.sideList = Widgets:ScrollArea(side, sideW - 16, math.max(120, bodyH - 56))
  p.sideList:SetPoint("TOPLEFT", 8, -34)

  p.emptySide = Widgets:Text(side, "small", "", "muted")
  p.emptySide:SetPoint("TOPLEFT", p.sideList, "TOPLEFT", 8, -8)
  p.emptySide:SetPoint("RIGHT", p.sideList, "RIGHT", -8, 0)
  p.emptySide:SetJustifyH("LEFT")
  if p.emptySide.SetWordWrap then p.emptySide:SetWordWrap(true) end

  local detail = Widgets:Panel(p)
  detail:SetPoint("TOPLEFT", side, "TOPRIGHT", gap, 0)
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
  local memberW = math.max(200, Theme.sizes.frameWidth - Theme.sizes.inset * 2 - sideW - gap - 40)
  p.memberList = Widgets:ScrollArea(detail, memberW, listH)
  p.memberList:SetPoint("TOPLEFT", 12, -100)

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
  if WGA.SetMainTab then
    WGA.SetMainTab("settings")
    return
  end
  if WGA.ToggleActivityUI then
    WGA.ToggleActivityUI()
  end
end















function WGA.InitUI()
  local host = minimapAnchor()
  if not host then
    scheduleMinimapRefresh()
    return
  end

  if WGAMinimapButton then
    if WGAMinimapButton.bg then WGAMinimapButton.bg:Hide() end
    if WGAMinimapButton.overlay then WGAMinimapButton.overlay:Show() end
    if WGAMinimapButton.icon then
      WGAMinimapButton.icon:ClearAllPoints()
      WGAMinimapButton.icon:SetSize(20, 20)
      WGAMinimapButton.icon:SetPoint("TOPLEFT", 7, -5)
      WGAMinimapButton.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    applyMinimapVisibility(WGAMinimapButton)
    scheduleMinimapRefresh()
    return
  end

  local btn = CreateFrame("Button", "WGAMinimapButton", host)
  btn:SetSize(32, 32)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel((host.GetFrameLevel and host:GetFrameLevel() or 0) + 8)
  btn:RegisterForClicks("AnyUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local overlay = btn:CreateTexture(nil, "OVERLAY")
  overlay:SetSize(53, 53)
  overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  overlay:SetPoint("TOPLEFT")
  btn.overlay = overlay

  -- 与暴雪小地图按钮一致：图标落在 TrackingBorder 圆环孔内（勿用 CENTER，会看起来偏左）
  local icon = btn:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("TOPLEFT", 7, -5)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  btn.icon = icon

  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("WGA 公会助手")
    local st = WGA.GetAutoState and WGA.GetAutoState() or {}
    GameTooltip:AddLine(
      string.format("自动保存：%s（延迟 %d 分）", st.enabled and "开" or "关", st.interval_min or 2),
      0.7, 0.9, 0.7
    )
    GameTooltip:AddLine("左键：打开 WGA  右键：立即快照", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("拖动：调整位置  /wga minimap：重置图标", 0.6, 0.6, 0.6)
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
      local hostFrame = minimapAnchor() or host
      if not hostFrame or not hostFrame.GetCenter then return end
      local mx, my = GetCursorPosition()
      local cx, cy = hostFrame:GetCenter()
      local scale = hostFrame:GetEffectiveScale() or 1
      if not cx or not cy or scale == 0 then return end
      local db = ensureDB()
      db.angle = math.deg(math.atan2(my / scale - cy, mx / scale - cx))
      updateMinimapPos(self)
    end)
  end)
  btn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    self:UnlockHighlight()
  end)

  applyMinimapVisibility(btn)
  scheduleMinimapRefresh()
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







