--[[ 角色页装备提升：地下城 / 拍卖行 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets
local panel
local mode = "dungeon"
local selectedSlotKey
local sortKey
local sortDesc
local SLOT_SIDE_W = 148
local ITEM_ROW_H = 44
local ITEM_ROW_GAP = 48
local AH_ROW_H = 26
local AH_ROW_GAP = 28
local GAIN_COL_W = 64
local PRICE_COL_W = 120
local COL_GAP = 6

local SLOT_ORDER = {
  "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET",
  "FINGER", "TRINKET", "MAINHAND", "TWOHAND", "OFFHAND", "RELIC",
}

local SLOT_LABEL = {
  HEAD = "头部", NECK = "颈部", SHOULDER = "肩部", BACK = "背部", CHEST = "胸部",
  WRIST = "手腕", HANDS = "手", WAIST = "腰部", LEGS = "腿部", FEET = "脚",
  FINGER = "手指", TRINKET = "饰品", MAINHAND = "主手", TWOHAND = "双手", OFFHAND = "副手", RELIC = "远程",
}

local RULE_LINES = {
  "按部件搜索拍卖行：仅可用装备，等级为当前等级减 10 至当前等级。",
  "护甲和武器按职业过滤。法师远程只看魔杖，双手单独列出。",
  "适配分按当前职业和专精给属性加权。输出看法伤、主属性、命中和爆击；治疗看治疗和回蓝；坦克看耐力和防御。",
  "提升 = 候选适配分减去当前穿着。双手按主手加副手整套比较。",
  "数字前的 ≈ 表示估算。权重是近似值，触发效果和部分特效可能没有完全计入。",
  "只列出适配分至少高出 1 分的装备。背包里已有更好的同部位装备时，也不再列出。",
  "点击列表中的装备，会再核对当前最低一口价，确认后购买。",
}

local function uiStore()
  if type(WGADB) ~= "table" then return nil end
  WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
  return WGADB.ui
end

local function rememberUpgradePage(open)
  local ui = uiStore()
  if not ui then return end
  ui.upgrade_panel_open = open and true or false
  ui.upgrade_mode = mode == "ah" and "ah" or "dungeon"
  ui.upgrade_slot = selectedSlotKey
end

local function setLayoutMode()
  if not panel then return end
  local ah = mode == "ah"
  local embedded = panel.embedded and true or false
  if panel.back then panel.back:SetShown(not embedded) end
  if panel.dungeonBtn then panel.dungeonBtn:SetShown(not embedded) end
  if panel.ahBtn then panel.ahBtn:SetShown(not embedded) end
  if panel.helpBtn then panel.helpBtn:SetShown(ah) end
  if panel.refreshBtn then
    panel.refreshBtn:ClearAllPoints()
    panel.refreshBtn:SetPoint("TOPRIGHT", -8, -8)
    panel.refreshBtn:SetShown(ah)
  end
  if panel.helpBtn and panel.refreshBtn then
    panel.helpBtn:ClearAllPoints()
    panel.helpBtn:SetPoint("RIGHT", panel.refreshBtn, "LEFT", -6, 0)
  end
  if panel.slotHost then
    panel.slotHost:ClearAllPoints()
    panel.slotHost:SetPoint("TOPLEFT", 8, -72)
    panel.slotHost:SetPoint("BOTTOMLEFT", 8, 8)
    panel.slotHost:SetWidth(SLOT_SIDE_W)
    panel.slotHost:SetShown(ah)
  end
  if panel.ahHeader then
    panel.ahHeader:ClearAllPoints()
    if ah and panel.slotHost then
      panel.ahHeader:SetPoint("TOPLEFT", panel.slotHost, "TOPRIGHT", 8, 0)
      panel.ahHeader:SetPoint("TOPRIGHT", -8, -72)
    end
    panel.ahHeader:SetShown(ah)
  end
  if panel.list then
    panel.list:ClearAllPoints()
    if ah and panel.ahHeader then
      panel.list:SetPoint("TOPLEFT", panel.ahHeader, "BOTTOMLEFT", 0, -4)
      panel.list:SetPoint("BOTTOMRIGHT", -8, 8)
    else
      panel.list:SetPoint("TOPLEFT", 8, -72)
      panel.list:SetPoint("BOTTOMRIGHT", -8, 8)
    end
  end
end

local function gainText(item)
  local g = tonumber(item and item.gain) or 0
  if g > 0 then
    return string.format("提升 ≈%.0f", g)
  end
  local ig = tonumber(item and item.ilvl_gain) or 0
  if ig > 0 then
    return string.format("提升装等 +%.0f", ig)
  end
  return "提升 ≈0"
end

local function hideItemTip(owner)
  if GameTooltip and (not owner or GameTooltip:IsOwned(owner)) then
    GameTooltip:Hide()
  end
end

local function showItemTip(owner, item)
  if not owner or not item or not GameTooltip then return end
  -- 贴在装备图标右侧，避免伸到列表外面盖住购买确认框
  GameTooltip:SetOwner(owner, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  local anchor = owner.icon or owner
  GameTooltip:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
  GameTooltip:ClearLines()
  local shown = false
  local link = item.link
  if type(link) == "string" and link ~= "" and GameTooltip.SetHyperlink then
    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    if ok and (GameTooltip:NumLines() or 0) > 0 then shown = true end
  end
  if not shown then
    local id = tonumber(item.id)
    if id and GameTooltip.SetItemByID then
      local ok = pcall(GameTooltip.SetItemByID, GameTooltip, id)
      if ok and (GameTooltip:NumLines() or 0) > 0 then shown = true end
    elseif id and GameTooltip.SetHyperlink then
      local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, ("item:%d"):format(id))
      if ok and (GameTooltip:NumLines() or 0) > 0 then shown = true end
    end
  end
  if not shown then
    GameTooltip:SetText(tostring(item.name or "?"), 1, 1, 1)
  end
  GameTooltip:Show()
end

local function bindItemTip(line, item)
  if not line then return end
  line._upgradeItem = item
  if line._upgradeTipBound then return end
  line._upgradeTipBound = true
  line:HookScript("OnEnter", function(self)
    if self._upgradeItem then showItemTip(self, self._upgradeItem) end
  end)
  line:HookScript("OnLeave", function(self)
    hideItemTip(self)
  end)
end

local function applyItemIcon(line, icon)
  if not line then return end
  if not line.icon then
    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(32, 32)
    line.icon:SetPoint("LEFT", 8, 0)
    line.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  end
  line.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  line.icon:Show()
  if line.title then
    line.title:ClearAllPoints()
    line.title:SetPoint("TOPLEFT", 48, -6)
    line.title:SetPoint("TOPRIGHT", -12, -6)
  end
  if line.sub then
    line.sub:ClearAllPoints()
    line.sub:SetPoint("BOTTOMLEFT", 48, 6)
    line.sub:SetPoint("BOTTOMRIGHT", -12, 6)
  end
end

local function clearItemIcon(line)
  if not line then return end
  if line.icon then line.icon:Hide() end
  if line.title then
    line.title:ClearAllPoints()
    line.title:SetPoint("TOPLEFT", 12, -5)
    line.title:SetPoint("TOPRIGHT", -12, -5)
  end
  if line.sub then
    line.sub:ClearAllPoints()
    line.sub:SetPoint("BOTTOMLEFT", 12, 5)
    line.sub:SetPoint("BOTTOMRIGHT", -12, 5)
  end
end

local function ensureItemLine(i, listW)
  panel.lines = panel.lines or {}
  local line = panel.lines[i]
  if not line then
    line = Widgets:Row(panel.list.child, listW, ITEM_ROW_H)
    panel.lines[i] = line
  end
  line:SetHeight(ITEM_ROW_H)
  return line
end

local function hideAhCols(line)
  if not line then return end
  if line.ahGain then line.ahGain:Hide() end
  if line.ahPrice then line.ahPrice:Hide() end
end

local function paintDungeon()
  local rows = {}
  panel.hint:SetText("按地下城分组，可提升件数多的在前。客户端没有掉落百分比，所以不按概率排序。只显示蓝色和紫色。")
  for _, group in ipairs(WGA.UpgradeDungeonList and WGA.UpgradeDungeonList() or {}) do
    rows[#rows + 1] = { title = string.format("%s（%d）", tostring(group.name), group.count or 0), sub = "地下城", header = true }
    for _, item in ipairs(group.items or {}) do
      rows[#rows + 1] = {
        title = item.link or item.name or "?",
        sub = string.format("%s · %s", tostring(item.slot_label or item.slot or ""), gainText(item)),
        icon = item.icon,
        item = item,
      }
    end
  end
  if #rows == 0 then
    panel.empty:SetText("冒险指南里暂时没有可列出的地下城提升。若物品尚未载入，稍后再打开一次。")
    panel.empty:Show()
  else
    panel.empty:Hide()
  end
  local listW = (panel.list.child and panel.list.child:GetWidth()) or 520
  panel.lines = panel.lines or {}
  for _, line in ipairs(panel.lines) do line:Hide() end
  for i, row in ipairs(rows) do
    local line = ensureItemLine(i, listW)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * ITEM_ROW_GAP))
    line:SetWidth(listW)
    line.title:SetText(tostring(row.title or ""))
    line.sub:SetText(tostring(row.sub or ""))
    if row.header then
      clearItemIcon(line)
      bindItemTip(line, nil)
    else
      applyItemIcon(line, row.icon)
      bindItemTip(line, row.item)
    end
    hideAhCols(line)
    if line.sub then line.sub:Show() end
    if line.SetSelected then line:SetSelected(false) end
    line:SetScript("OnClick", nil)
    line:Show()
  end
  panel.list:SetContentHeight(math.max(40, #rows * ITEM_ROW_GAP))
end

local function ahGainText(item)
  local g = tonumber(item and item.gain) or 0
  if g > 0 then return string.format("≈%.0f", g) end
  local ig = tonumber(item and item.ilvl_gain) or 0
  if ig > 0 then return string.format("≈%.0f", ig) end
  return "≈0"
end

local function ahGainValue(item)
  local g = tonumber(item and item.gain) or 0
  if g > 0 then return g end
  return tonumber(item and item.ilvl_gain) or 0
end

local function ahPriceValue(item)
  return tonumber(item and item.price_value) or 0
end

local function sortAhRows(rows)
  if not sortKey then return rows end
  table.sort(rows, function(a, b)
    local av, bv
    if sortKey == "price" then
      av, bv = ahPriceValue(a), ahPriceValue(b)
      if (av > 0) ~= (bv > 0) then return av > 0 end
    else
      av, bv = ahGainValue(a), ahGainValue(b)
    end
    if av ~= bv then
      if sortDesc then return av > bv end
      return av < bv
    end
    return tostring(a.name or "") < tostring(b.name or "")
  end)
  return rows
end

local function refreshAhHeaders()
  if not panel then return end
  local function mark(header, key, title)
    if not header or not header.label then return end
    if sortKey == key then
      header.label:SetText(title .. (sortDesc and " ▼" or " ▲"))
    else
      header.label:SetText(title)
    end
  end
  mark(panel.hGain, "gain", "提升")
  mark(panel.hPrice, "price", "一口价")
end

local function ensureAhCols(line)
  if not line.ahPrice then
    line.ahPrice = Widgets:Text(line, "small", "", "text")
    line.ahPrice:SetJustifyH("RIGHT")
    if line.ahPrice.SetWordWrap then line.ahPrice:SetWordWrap(false) end
  end
  if not line.ahGain then
    line.ahGain = Widgets:Text(line, "small", "", "text")
    line.ahGain:SetJustifyH("RIGHT")
    if line.ahGain.SetWordWrap then line.ahGain:SetWordWrap(false) end
  end
  line.ahPrice:ClearAllPoints()
  line.ahPrice:SetPoint("RIGHT", -8, 0)
  line.ahPrice:SetWidth(PRICE_COL_W - 8)
  line.ahGain:ClearAllPoints()
  line.ahGain:SetPoint("RIGHT", line.ahPrice, "LEFT", -COL_GAP, 0)
  line.ahGain:SetWidth(GAIN_COL_W)
  line.ahPrice:Show()
  line.ahGain:Show()
end

local function paintAhItems(group)
  local rows = {}
  for _, item in ipairs((group and group.items) or {}) do
    rows[#rows + 1] = item
  end
  sortAhRows(rows)
  refreshAhHeaders()
  if #rows == 0 then
    panel.empty:SetText("未发现物品")
    panel.empty:Show()
  else
    panel.empty:Hide()
  end
  local listW = (panel.list.child and panel.list.child:GetWidth()) or 400
  panel.lines = panel.lines or {}
  for _, line in ipairs(panel.lines) do line:Hide() end
  for i, item in ipairs(rows) do
    local line = ensureItemLine(i, listW)
    line:SetHeight(AH_ROW_H)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * AH_ROW_GAP))
    line:SetWidth(listW)
    if not line.icon then
      line.icon = line:CreateTexture(nil, "ARTWORK")
      line.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    line.icon:SetSize(18, 18)
    line.icon:ClearAllPoints()
    line.icon:SetPoint("LEFT", 8, 0)
    line.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    line.icon:Show()
    ensureAhCols(line)
    if line.sub then line.sub:Hide() end
    if line.title then
      line.title:ClearAllPoints()
      line.title:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
      line.title:SetPoint("RIGHT", line.ahGain, "LEFT", -6, 0)
      line.title:SetText(item.link or item.name or "?")
    end
    line.ahGain:SetText(ahGainText(item))
    line.ahPrice:SetText(tostring(item.price or ""))
    bindItemTip(line, item)
    if line.SetSelected then line:SetSelected(false) end
    line:SetScript("OnClick", function(self)
      hideItemTip(self)
      local picked = self._upgradeItem
      if picked and WGA.UpgradeAHBuy then WGA.UpgradeAHBuy(picked) end
    end)
    line:Show()
  end
  panel.list:SetContentHeight(math.max(40, #rows * AH_ROW_GAP))
end

local function raiseProgressOverlay()
  if not panel or not panel.progressHost then return end
  local host = panel.progressHost
  -- 盖在左侧部件 / 右侧列表之上，避免文字被挡住少一截
  local top = (panel:GetFrameLevel() or 1)
  if panel.slotHost and panel.slotHost.GetFrameLevel then
    top = math.max(top, panel.slotHost:GetFrameLevel() or 0)
  end
  if panel.list and panel.list.GetFrameLevel then
    top = math.max(top, panel.list:GetFrameLevel() or 0)
  end
  if panel.slotList and panel.slotList.GetFrameLevel then
    top = math.max(top, panel.slotList:GetFrameLevel() or 0)
  end
  host:SetFrameStrata(panel:GetFrameStrata() or "MEDIUM")
  host:SetFrameLevel(top + 80)
  if host.Raise then host:Raise() end
  -- 贴在列表上方，扫描过程中仍能看到已完成的部位
  host:ClearAllPoints()
  if panel.list then
    host:SetPoint("TOP", panel.list, "TOP", 0, -4)
  else
    host:SetPoint("TOP", panel, "TOP", math.floor(SLOT_SIDE_W / 2), -76)
  end
end

local function setAhProgress(prog)
  if not panel then return end
  if panel.progressHost then panel.progressHost:Hide() end
  prog = prog or (WGA.UpgradeAHProgress and WGA.UpgradeAHProgress()) or {}
  local state = prog.state or "idle"
  if not panel.hint then return end
  if state == "loading" or state == "classify" or state == "running" then
    panel.hint:SetText(string.format(
      "%s  %s",
      tostring(prog.label or "正在扫描拍卖行"),
      tostring(prog.detail or "已完成的部位会先列出来")
    ))
  else
    panel.hint:SetText("按部件搜索可用装备，点击装备可购买")
  end
end

local paintingAh = false
local paintAhSlotsBody

local function paintAhPage()
  -- UpgradeAHStart / 进度回调会再次 paint，必须防重入，否则一点「拍卖行」就卡死
  if paintingAh then return end
  paintingAh = true
  local ok, err = pcall(paintAhSlotsBody)
  paintingAh = false
  if not ok then error(err) end
end

local function groupMap(groups)
  local map = {}
  for _, g in ipairs(groups or {}) do
    map[g.key] = g
  end
  return map
end

local function paintAhSlots(groups)
  local map = groupMap(groups)
  panel.slotLines = panel.slotLines or {}
  for _, line in ipairs(panel.slotLines) do line:Hide() end
  local sideW = (panel.slotList.child and panel.slotList.child:GetWidth()) or (SLOT_SIDE_W - 16)
  for i, key in ipairs(SLOT_ORDER) do
    local group = map[key]
    local count = group and (group.count or 0) or 0
    local line = panel.slotLines[i]
    if not line then
      line = Widgets:Row(panel.slotList.child, sideW, 22)
      panel.slotLines[i] = line
    end
    line:SetHeight(22)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 24))
    line:SetWidth(sideW)
    if line.sub then line.sub:Hide() end
    if line.title then
      line.title:ClearAllPoints()
      line.title:SetPoint("LEFT", 10, 0)
      line.title:SetPoint("RIGHT", -6, 0)
      line.title:SetText(string.format("%s (%d)", SLOT_LABEL[key] or key, count))
      if Theme then
        Theme:ApplyText(line.title, count > 0 and "text" or "muted")
      end
    end
    if line.SetSelected then line:SetSelected(key == selectedSlotKey) end
    line._slotKey = key
    line._slotCount = count
    line:SetScript("OnClick", function(self)
      if (tonumber(self._slotCount) or 0) <= 0 then return end
      selectedSlotKey = self._slotKey
      rememberUpgradePage(true)
      if WGA.RefreshUpgradePanel then WGA.RefreshUpgradePanel() end
    end)
    line:Show()
  end
  panel.slotList:SetContentHeight(math.max(40, #SLOT_ORDER * 24))
end

paintAhSlotsBody = function()
  if WGA.UpgradeAHStart then WGA.UpgradeAHStart(false) end
  local prog = WGA.UpgradeAHProgress and WGA.UpgradeAHProgress() or {}
  setAhProgress(prog)
  local scanning = prog.state == "loading" or prog.state == "classify" or prog.state == "running"
  local groups = WGA.UpgradeAHGroups and WGA.UpgradeAHGroups() or {}

  if not selectedSlotKey then
    selectedSlotKey = (groups[1] and groups[1].key) or SLOT_ORDER[1]
  end
  paintAhSlots(groups)

  if #groups == 0 then
    for _, line in ipairs(panel.lines or {}) do line:Hide() end
    if scanning then
      panel.empty:SetText("已完成的部位会先列在左侧")
    else
      local diag = WGA.UpgradeAHDiag and WGA.UpgradeAHDiag() or {}
      local found = tonumber(diag.found) or 0
      local classified = tonumber(diag.classified) or 0
      local block = WGA.UpgradeAHBlockReason and WGA.UpgradeAHBlockReason() or nil
      if block == "ah_closed" then
        panel.empty:SetText("请先打开拍卖行，再点「刷新」。")
      elseif block == "nosupport" then
        panel.empty:SetText("当前客户端没有拍卖行搜索接口。")
      elseif classified <= 0 then
        panel.empty:SetText("未发现物品")
      elseif found <= 0 then
        panel.empty:SetText(string.format("已检查 %d 件，当前穿着没有提升", classified))
      else
        panel.empty:SetText("未发现物品")
      end
    end
    panel.empty:Show()
    refreshAhHeaders()
    return
  end

  local items = {}
  if selectedSlotKey then
    items = WGA.UpgradeAHSlotItems and WGA.UpgradeAHSlotItems(selectedSlotKey) or {}
  end
  groups = WGA.UpgradeAHGroups and WGA.UpgradeAHGroups() or groups
  local selected = groupMap(groups)[selectedSlotKey]
  if selected then selected.count = #items end
  paintAhSlots(groups)
  paintAhItems({ items = items })
end

local function paint()
  if not panel then return end
  setLayoutMode()
  if mode == "ah" then
    paintAhPage()
  else
    if panel.progressHost then panel.progressHost:Hide() end
    paintDungeon()
  end
  if panel.dungeonBtn then panel.dungeonBtn:SetSelected(mode == "dungeon") end
  if panel.ahBtn then panel.ahBtn:SetSelected(mode == "ah") end
  if panel.refreshBtn then panel.refreshBtn:SetShown(mode == "ah") end
  if panel.helpBtn then panel.helpBtn:SetShown(mode == "ah") end
end

WGA.OnUpgradeAHProgress = function(prog)
  if WGA.RefreshUpgradeAHNative then
    pcall(WGA.RefreshUpgradeAHNative, prog)
  end
  if not (WGA.IsUpgradePanelVisible and WGA.IsUpgradePanelVisible()) or mode ~= "ah" then return end
  setAhProgress(prog)
  if paintingAh then return end
  paintAhPage()
end

local function ensureUpgradePanel(host)
  if panel then
    panel:SetParent(host)
    panel:ClearAllPoints()
    panel:SetAllPoints(host)
    panel:SetFrameLevel((host:GetFrameLevel() or 1) + 20)
    return panel
  end
    local p = Widgets:Panel(host)
    p:SetAllPoints(host)
    p:SetFrameLevel((host:GetFrameLevel() or 1) + 20)
    p:EnableMouse(true)
    if p.SetPropagateMouseMotion then pcall(p.SetPropagateMouseMotion, p, false) end
    if p.SetPropagateMouseClicks then pcall(p.SetPropagateMouseClicks, p, false) end
    local back = Widgets:Button(p, "返回装备", 84, 22)
    back:SetPoint("TOPLEFT", 8, -8)
    back:SetScript("OnClick", function() WGA.HideUpgradePanel(true) end)
    p.back = back
    p.dungeonBtn = Widgets:Button(p, "地下城", 72, 22)
    p.dungeonBtn:SetPoint("LEFT", back, "RIGHT", 8, 0)
    p.dungeonBtn:SetScript("OnClick", function()
      mode = "dungeon"
      rememberUpgradePage(true)
      paint()
    end)
    p.ahBtn = Widgets:Button(p, "拍卖行", 72, 22)
    p.ahBtn:SetPoint("LEFT", p.dungeonBtn, "RIGHT", 6, 0)
    p.ahBtn:SetScript("OnClick", function()
      mode = "ah"
      rememberUpgradePage(true)
      paint()
    end)
    p.refreshBtn = Widgets:Button(p, "刷新", 72, 22)
    p.refreshBtn.logo = p.refreshBtn:CreateTexture(nil, "OVERLAY")
    p.refreshBtn.logo:SetSize(14, 14)
    p.refreshBtn.logo:SetPoint("LEFT", 6, 0)
    p.refreshBtn.logo:SetTexture("Interface\\AddOns\\WGA\\Media\\logo")
    p.refreshBtn.logo:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    if p.refreshBtn.label then
      p.refreshBtn.label:ClearAllPoints()
      p.refreshBtn.label:SetPoint("LEFT", p.refreshBtn.logo, "RIGHT", 3, 0)
      p.refreshBtn.label:SetPoint("RIGHT", -6, 0)
      p.refreshBtn.label:SetJustifyH("LEFT")
    end
    p.refreshBtn:SetPoint("TOPRIGHT", -8, -8)
    p.refreshBtn:SetScript("OnClick", function()
      mode = "ah"
      if panel.hint then panel.hint:SetText("正在扫描拍卖行…") end
      if WGA.UpgradeAHRefresh then WGA.UpgradeAHRefresh() end
      paint()
    end)
    p.helpBtn = CreateFrame("Button", nil, p)
    p.helpBtn:SetSize(20, 20)
    p.helpBtn:SetPoint("RIGHT", p.refreshBtn, "LEFT", -6, 0)
    local helpIcon = p.helpBtn:CreateTexture(nil, "ARTWORK")
    helpIcon:SetAllPoints()
    helpIcon:SetTexture("Interface\\FriendsFrame\\InformationIcon")
    p.helpBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    p.helpBtn:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
      GameTooltip:AddLine("装备提升规则", 1, 0.82, 0)
      for _, line in ipairs(RULE_LINES) do
        GameTooltip:AddLine(line, 1, 1, 1, true)
      end
      GameTooltip:Show()
    end)
    p.helpBtn:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    p.helpBtn:Hide()
    p.hint = Widgets:Text(p, "small", "", "muted")
    p.hint:SetPoint("TOPLEFT", 8, -36)
    p.hint:SetPoint("TOPRIGHT", -8, -36)
    p.hint:SetJustifyH("LEFT")
    if p.hint.SetWordWrap then p.hint:SetWordWrap(true) end

    p.slotHost = Widgets:Panel(p)
    p.slotHost:SetPoint("TOPLEFT", 8, -72)
    p.slotHost:SetPoint("BOTTOMLEFT", 8, 8)
    p.slotHost:SetWidth(SLOT_SIDE_W)
    p.slotHost:Hide()
    p.slotList = Widgets:ScrollArea(p.slotHost, SLOT_SIDE_W - 8, 280)
    p.slotList:SetPoint("TOPLEFT", 4, -4)
    p.slotList:SetPoint("BOTTOMRIGHT", -4, 4)
    p.slotLines = {}

    local function makeAhHeader(parent, text, width, justify)
      local btn = Widgets:Button(parent, text, width or 80, 20)
      if btn.label then
        btn.label:ClearAllPoints()
        if justify == "RIGHT" then
          btn.label:SetPoint("RIGHT", -6, 0)
          btn.label:SetJustifyH("RIGHT")
        else
          btn.label:SetPoint("LEFT", 6, 0)
          btn.label:SetJustifyH("LEFT")
        end
      end
      return btn
    end
    p.ahHeader = CreateFrame("Frame", nil, p)
    p.ahHeader:SetHeight(20)
    p.ahHeader:Hide()
    p.hPrice = makeAhHeader(p.ahHeader, "一口价", PRICE_COL_W, "RIGHT")
    p.hPrice:SetPoint("TOPRIGHT", 0, 0)
    p.hGain = makeAhHeader(p.ahHeader, "提升", GAIN_COL_W, "RIGHT")
    p.hGain:SetPoint("TOPRIGHT", p.hPrice, "TOPLEFT", -COL_GAP, 0)
    p.hItem = makeAhHeader(p.ahHeader, "物品", 80, "LEFT")
    p.hItem:SetPoint("TOPLEFT", 0, 0)
    p.hItem:SetPoint("BOTTOMRIGHT", p.hGain, "BOTTOMLEFT", -COL_GAP, 0)
    local function bindAhSort(header, key, defaultDesc)
      header:SetScript("OnClick", function()
        if sortKey == key then
          sortDesc = not sortDesc
        else
          sortKey = key
          sortDesc = defaultDesc and true or false
        end
        refreshAhHeaders()
        if WGA.RefreshUpgradePanel then WGA.RefreshUpgradePanel() end
      end)
    end
    bindAhSort(p.hGain, "gain", true)
    bindAhSort(p.hPrice, "price", false)

    p.list = Widgets:ScrollArea(p, 520, 320)
    p.list:SetPoint("TOPLEFT", 8, -72)
    p.list:SetPoint("BOTTOMRIGHT", -8, 8)
    p.list:EnableMouse(true)
    if p.list.scroll then p.list.scroll:EnableMouse(true) end
    if p.list.child then p.list.child:EnableMouse(true) end
    p.slotHost:EnableMouse(true)
    if p.slotList then
      p.slotList:EnableMouse(true)
      if p.slotList.child then p.slotList.child:EnableMouse(true) end
    end
    p.empty = Widgets:Text(p.list, "small", "", "muted")
    p.empty:SetPoint("TOPLEFT", 8, -8)
    p.empty:SetPoint("RIGHT", p.list, "RIGHT", -8, 0)
    p.empty:SetJustifyH("LEFT")
    if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end

    local prog = CreateFrame("Frame", nil, p)
    prog:SetSize(360, 72)
    prog:Hide()
    prog:EnableMouse(false)
    local progBg = prog:CreateTexture(nil, "BACKGROUND")
    progBg:SetAllPoints()
    if Theme and Theme.SetColorTexture then
      Theme:SetColorTexture(progBg, "panel")
    else
      progBg:SetColorTexture(0.08, 0.1, 0.12, 0.96)
    end
    local progTitle = Widgets:Text(prog, "body", "处理中", "text")
    progTitle:SetPoint("TOPLEFT", 16, -10)
    progTitle:SetPoint("TOPRIGHT", -16, -10)
    progTitle:SetJustifyH("LEFT")
    progTitle:SetHeight(18)
    if progTitle.SetWordWrap then progTitle:SetWordWrap(false) end
    if progTitle.SetMaxLines then progTitle:SetMaxLines(1) end
    local progDetail = Widgets:Text(prog, "small", "", "muted")
    progDetail:SetPoint("TOPLEFT", progTitle, "BOTTOMLEFT", 0, -2)
    progDetail:SetPoint("TOPRIGHT", progTitle, "BOTTOMRIGHT", 0, -2)
    progDetail:SetJustifyH("LEFT")
    progDetail:SetHeight(14)
    if progDetail.SetWordWrap then progDetail:SetWordWrap(false) end
    if progDetail.SetMaxLines then progDetail:SetMaxLines(1) end
    local track = CreateFrame("Frame", nil, prog, "BackdropTemplate")
    track:SetPoint("BOTTOMLEFT", 16, 12)
    track:SetPoint("BOTTOMRIGHT", -16, 12)
    track:SetHeight(10)
    if track.SetBackdrop then
      track:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
      })
      track:SetBackdropColor(0.15, 0.18, 0.22, 1)
      track:SetBackdropBorderColor(0.3, 0.35, 0.4, 1)
    end
    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    if Theme and Theme.SetColorTexture then
      Theme:SetColorTexture(fill, "accent")
    else
      fill:SetColorTexture(0.2, 0.7, 0.45, 1)
    end
    p.progressHost = prog
    p.progressTrack = track
    p.progressFill = fill
    p.progressTitle = progTitle
    p.progressDetail = progDetail
    p.progressText = nil

    p.lines = {}
    panel = p
    raiseProgressOverlay()
  return panel
end

function WGA.ShowUpgradePanel()
  local host = WGA.GetCharsDetailHost and WGA.GetCharsDetailHost()
  if not host then
    print("|cffff6666WGA|r 请先打开自己的角色页")
    return
  end
  ensureUpgradePanel(host)
  panel.embedded = false
  local ui = uiStore()
  if ui and (ui.upgrade_mode == "ah" or ui.upgrade_mode == "dungeon") then
    mode = ui.upgrade_mode
  else
    mode = mode or "dungeon"
  end
  if ui and type(ui.upgrade_slot) == "string" and ui.upgrade_slot ~= "" then
    selectedSlotKey = ui.upgrade_slot
  end
  panel:Show()
  if panel.Raise then panel:Raise() end
  rememberUpgradePage(true)
  paint()
  if WGA.UpgradeResumeLive then WGA.UpgradeResumeLive() end
end

function WGA.RestoreUpgradePanel()
  local ui = uiStore()
  if not ui or not ui.upgrade_panel_open then return false end
  WGA.ShowUpgradePanel()
  return panel and panel:IsShown() and true or false
end

--- 拍卖行底部页签：复用同一套装备提升界面，只显示拍卖行模式
function WGA.ShowUpgradeAHEmbedded(host)
  if not host then return end
  ensureUpgradePanel(host)
  panel.embedded = true
  mode = "ah"
  panel:Show()
  if panel.Raise then panel:Raise() end
  paint()
  if WGA.UpgradeResumeLive then WGA.UpgradeResumeLive() end
end

function WGA.IsUpgradePanelVisible()
  if not panel then return false end
  if panel.IsVisible then return panel:IsVisible() and true or false end
  return panel:IsShown() and true or false
end

function WGA.HideUpgradePanel(forget)
  if panel then
    hideItemTip(nil)
    if panel.progressHost then panel.progressHost:Hide() end
    panel:Hide()
  end
  if forget then rememberUpgradePage(false) end
end

function WGA.RefreshUpgradePanel()
  if WGA.IsUpgradePanelVisible and WGA.IsUpgradePanelVisible() then paint() end
end
