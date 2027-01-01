--[[ 角色页装备提升：地下城 / 拍卖行 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets
local panel
local mode = "dungeon"
local selectedSlotKey
local selectedDungeonId
local sortKey
local sortDesc
local SLOT_SIDE_W = 148
local DUNGEON_SIDE_W = 250
local pickFirstDungeon = false
local dungeonGroupBySlot = false
local selectedDungeonSlot
-- 行点击里会立刻刷新右侧；这个函数定义在后面，先占住局部名，避免点到全局空值
local paintDungeonPick
local ITEM_ROW_H = 44
local ITEM_ROW_GAP = 48
local AH_ROW_H = 26
local AH_ROW_GAP = 28
local GAIN_COL_W = 64
local PRICE_COL_W = 120
local DPS_COL_W = 58
local SPEED_COL_W = 52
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

local function slotLabel(key)
  if WGA.UpgradeSlotLabel then
    local label = WGA.UpgradeSlotLabel(key)
    if type(label) == "string" and label ~= "" then return label end
  end
  return SLOT_LABEL[key] or key
end

local function slotOrder()
  if WGA.UpgradeVisibleSlots then
    local order = WGA.UpgradeVisibleSlots()
    if type(order) == "table" and #order > 0 then return order end
  end
  return SLOT_ORDER
end

local RULE_LINES = {
  "按部件搜索拍卖行：仅可用装备，等级为当前等级减 10 至当前等级。",
  "护甲和武器按职业过滤。法师远程只看魔杖，双手单独列出。",
  "适配分按当前职业和专精给属性加权。权重|cffff3030可在设置-通用里修改|r。",
  "提升 = 候选适配分减去当前穿着。双持时副手武器秒伤按一半计入，双手和双持按整套比较。防战、防骑副手只比盾牌，也不比双手武器。",
  "数字前的 ≈ 表示估算。权重是近似值，触发效果和部分特效可能没有完全计入。",
  "只列出提升达到设置里最低分数的装备。背包里已有更好的同部位装备时，也不再列出。",
  "请在拍卖行装备提升窗口点击购买。",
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
  ui.upgrade_dungeon = selectedDungeonId
  ui.upgrade_dungeon_group = dungeonGroupBySlot and "slot" or "instance"
  ui.upgrade_dungeon_slot = selectedDungeonSlot
end

local function setLayoutMode()
  if not panel then return end
  local ah = mode == "ah"
  local dungeon = mode == "dungeon"
  local side = ah or dungeon
  local embedded = panel.embedded and true or false
  if panel.back then panel.back:SetShown(not embedded) end
  if panel.dungeonBtn then panel.dungeonBtn:SetShown(not embedded) end
  if panel.ahBtn then panel.ahBtn:SetShown(not embedded) end
  if panel.helpBtn then panel.helpBtn:SetShown(ah or dungeon) end
  if panel.refreshBtn then
    panel.refreshBtn:ClearAllPoints()
    if not embedded and panel.back and panel.back:IsShown() then
      panel.refreshBtn:SetPoint("RIGHT", panel.back, "LEFT", -8, 0)
    else
      panel.refreshBtn:SetPoint("TOPRIGHT", -12, -8)
    end
    panel.refreshBtn:SetShown(ah or dungeon)
  end
  if panel.helpBtn and panel.refreshBtn then
    panel.helpBtn:ClearAllPoints()
    panel.helpBtn:SetPoint("RIGHT", panel.refreshBtn, "LEFT", -6, 0)
  end
  local sideW = dungeon and DUNGEON_SIDE_W or SLOT_SIDE_W
  local top = dungeon and -88 or -72
  if panel.slotHost then
    panel.slotHost:ClearAllPoints()
    panel.slotHost:SetPoint("TOPLEFT", 8, top)
    panel.slotHost:SetPoint("BOTTOMLEFT", 8, 8)
    panel.slotHost:SetWidth(sideW)
    panel.slotHost:SetShown(side)
  end
  if panel.dungeonCheckAll then
    panel.dungeonCheckAll:SetShown(dungeon)
    if dungeon and WGA.UpgradeAllDungeonsChecked and panel.dungeonCheckAll.box then
      panel.dungeonCheckAll.box:SetChecked(WGA.UpgradeAllDungeonsChecked() and true or false)
    end
  end
  if panel.dungeonGroupCheck then
    panel.dungeonGroupCheck:SetShown(dungeon)
    if panel.dungeonGroupCheck.SetChecked then
      panel.dungeonGroupCheck:SetChecked(dungeonGroupBySlot)
    end
  end
  if panel.slotList then
    panel.slotList:ClearAllPoints()
    panel.slotList:SetPoint("TOPLEFT", 4, dungeon and -28 or -4)
    panel.slotList:SetPoint("BOTTOMRIGHT", -4, 4)
  end
  if panel.ahHeader then
    panel.ahHeader:ClearAllPoints()
    if side and panel.slotHost then
      -- 滚动内容区左右各缩 4，表头跟内容区对齐，避免副本列和表头错开
      panel.ahHeader:SetPoint("TOPLEFT", panel.slotHost, "TOPRIGHT", 12, 0)
      panel.ahHeader:SetPoint("TOPRIGHT", -12, top)
    end
  end
  if panel.list then
    panel.list:ClearAllPoints()
    if side and panel.ahHeader and panel.slotHost then
      panel.list:SetPoint("TOPLEFT", panel.ahHeader, "BOTTOMLEFT", -4, -4)
      panel.list:SetPoint("BOTTOMRIGHT", -8, 8)
      if panel.list.SyncChildWidth then panel.list:SyncChildWidth() end
    else
      panel.list:SetPoint("TOPLEFT", 8, top)
      panel.list:SetPoint("BOTTOMRIGHT", -8, 8)
    end
  end
  if panel.ahHeader then
    panel.ahHeader:SetShown(side)
    -- 拍卖行：提升 + 一口价；地下城：提升 + 部位（复用一口价列）
    if panel.hPrice then
      panel.hPrice:SetShown(side)
      if panel.hPrice.label then
        panel.hPrice.label:SetText((dungeon and dungeonGroupBySlot) and "副本" or (dungeon and "部位" or "一口价"))
        panel.hPrice.label:ClearAllPoints()
        if dungeon and dungeonGroupBySlot then
          panel.hPrice.label:SetPoint("LEFT", 0, 0)
          panel.hPrice.label:SetJustifyH("LEFT")
        else
          panel.hPrice.label:SetPoint("RIGHT", 0, 0)
          panel.hPrice.label:SetJustifyH("RIGHT")
        end
      end
    end
    if panel.hGain then
      panel.hGain:ClearAllPoints()
      if panel.hPrice then
        panel.hGain:SetPoint("TOPRIGHT", panel.hPrice, "TOPLEFT", -COL_GAP, 0)
      else
        panel.hGain:SetPoint("TOPRIGHT", 0, 0)
      end
    end
    if panel.hSpeed and panel.hGain then
      panel.hSpeed:ClearAllPoints()
      panel.hSpeed:SetPoint("TOPRIGHT", panel.hGain, "TOPLEFT", -COL_GAP, 0)
    end
    if panel.hDps and panel.hSpeed then
      panel.hDps:ClearAllPoints()
      panel.hDps:SetPoint("TOPRIGHT", panel.hSpeed, "TOPLEFT", -COL_GAP, 0)
    end
    if panel.hItem and panel.hDps then
      panel.hItem:ClearAllPoints()
      panel.hItem:SetPoint("TOPLEFT", 0, 0)
      panel.hItem:SetPoint("BOTTOMRIGHT", panel.hDps, "BOTTOMLEFT", -COL_GAP, 0)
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
  if line.ahDps then line.ahDps:Hide() end
  if line.ahSpeed then line.ahSpeed:Hide() end
end

local function itemTitle(item)
  return (item and (item.link or item.name)) or "?"
end

local function weaponStat(item, which)
  if not (WGA.UpgradeWeaponStats) then return nil end
  local dps, speed = WGA.UpgradeWeaponStats(item)
  if which == "speed" then return tonumber(speed) end
  return tonumber(dps)
end

local function weaponStatText(item, which)
  local n = weaponStat(item, which)
  if not n then return "—" end
  if which == "speed" then return string.format("%.2f", n) end
  return string.format("%.1f", n)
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
    elseif sortKey == "dps" or sortKey == "speed" then
      av, bv = weaponStat(a, sortKey) or 0, weaponStat(b, sortKey) or 0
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
  mark(panel.hDps, "dps", "秒伤")
  mark(panel.hSpeed, "speed", "速度")
  if mode == "dungeon" then
    if panel.hPrice and panel.hPrice.label then
      panel.hPrice.label:SetText(dungeonGroupBySlot and "副本" or "部位")
      panel.hPrice.label:ClearAllPoints()
      if dungeonGroupBySlot then
        panel.hPrice.label:SetPoint("LEFT", 0, 0)
        panel.hPrice.label:SetJustifyH("LEFT")
      else
        panel.hPrice.label:SetPoint("RIGHT", 0, 0)
        panel.hPrice.label:SetJustifyH("RIGHT")
      end
    end
  else
    mark(panel.hPrice, "price", "一口价")
    if panel.hPrice and panel.hPrice.label then
      panel.hPrice.label:ClearAllPoints()
      panel.hPrice.label:SetPoint("RIGHT", 0, 0)
      panel.hPrice.label:SetJustifyH("RIGHT")
    end
  end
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
  line.ahPrice:SetPoint("RIGHT", 0, 0)
  line.ahPrice:SetWidth(PRICE_COL_W)
  line.ahGain:ClearAllPoints()
  line.ahGain:SetPoint("RIGHT", line.ahPrice, "LEFT", -COL_GAP, 0)
  line.ahGain:SetWidth(GAIN_COL_W)
  if not line.ahSpeed then
    line.ahSpeed = Widgets:Text(line, "small", "", "text")
    line.ahSpeed:SetJustifyH("RIGHT")
    if line.ahSpeed.SetWordWrap then line.ahSpeed:SetWordWrap(false) end
  end
  if not line.ahDps then
    line.ahDps = Widgets:Text(line, "small", "", "text")
    line.ahDps:SetJustifyH("RIGHT")
    if line.ahDps.SetWordWrap then line.ahDps:SetWordWrap(false) end
  end
  line.ahSpeed:ClearAllPoints()
  line.ahSpeed:SetPoint("RIGHT", line.ahGain, "LEFT", -COL_GAP, 0)
  line.ahSpeed:SetWidth(SPEED_COL_W)
  line.ahDps:ClearAllPoints()
  line.ahDps:SetPoint("RIGHT", line.ahSpeed, "LEFT", -COL_GAP, 0)
  line.ahDps:SetWidth(DPS_COL_W)
  line.ahPrice:Show()
  line.ahGain:Show()
  line.ahSpeed:Show()
  line.ahDps:Show()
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
      line.title:SetPoint("RIGHT", line.ahDps, "LEFT", -6, 0)
      if line.title.SetWordWrap then line.title:SetWordWrap(false) end
      line.title:SetText(itemTitle(item))
    end
    line.ahDps:SetText(weaponStatText(item, "dps"))
    line.ahSpeed:SetText(weaponStatText(item, "speed"))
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

local function ensureDungeonCols(line)
  ensureAhCols(line)
  if line.ahPrice then
    line.ahPrice:SetJustifyH(dungeonGroupBySlot and "LEFT" or "RIGHT")
    line.ahPrice:SetWidth(PRICE_COL_W)
    line.ahPrice:Show()
  end
  if line.ahGain then
    line.ahGain:Show()
  end
end

local function sortDungeonRows(rows)
  if sortKey ~= "gain" and sortKey ~= "dps" and sortKey ~= "speed" then
    sortKey = "gain"
    sortDesc = true
  end
  table.sort(rows, function(a, b)
    local av, bv
    if sortKey == "dps" or sortKey == "speed" then
      av, bv = weaponStat(a, sortKey) or 0, weaponStat(b, sortKey) or 0
      if (av > 0) ~= (bv > 0) then return av > 0 end
    else
      av, bv = ahGainValue(a), ahGainValue(b)
    end
    if av ~= bv then
      if sortDesc ~= false then return av > bv end
      return av < bv
    end
    return tostring(a.name or "") < tostring(b.name or "")
  end)
  return rows
end

-- 地图入口标识：地下城蓝色 Dungeon，团本绿色 Raid
local function applyInstanceMark(tex, raid)
  if not tex then return end
  local atlas = raid and "Raid" or "Dungeon"
  if tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
    tex:SetAtlas(atlas)
    tex:Show()
    return
  end
  if tex.SetAtlas then
    local ok = pcall(tex.SetAtlas, tex, atlas)
    if ok then
      tex:Show()
      return
    end
  end
  tex:Hide()
end

local function syncModeButtons()
  if not panel then return end
  if panel.dungeonBtn then panel.dungeonBtn:SetSelected(mode == "dungeon") end
  if panel.ahBtn then panel.ahBtn:SetSelected(mode == "ah") end
end

local function syncDungeonRowSelection()
  if not panel then return end
  for _, line in ipairs(panel.slotLines or {}) do
    if line.SetSelected and line:IsShown() then
      -- 行会被副本列表和部位列表复用，按当前行类型判断，避免和「按部位分组」串掉
      if line._rowKind == "slot" then
        line:SetSelected(line._slotKey == selectedDungeonSlot)
      elseif line._rowKind == "dungeon" then
        line:SetSelected(line._dungeonId == tostring(selectedDungeonId or ""))
      end
    end
  end
end

local function paintDungeonSlots(groups)
  panel.slotLines = panel.slotLines or {}
  for _, line in ipairs(panel.slotLines) do line:Hide() end
  local sideW = (panel.slotList.child and panel.slotList.child:GetWidth()) or (DUNGEON_SIDE_W - 16)
  for i, group in ipairs(groups or {}) do
    local line = panel.slotLines[i]
    if not line then
      line = Widgets:Row(panel.slotList.child, sideW, 22)
      panel.slotLines[i] = line
    end
    local count = tonumber(group.count) or 0
    local maxGain = tonumber(group.max_gain) or 0
    local id = tostring(group.id or group.key or "")
    local scored = group.scored and true or false
    line:SetHeight(22)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 24))
    line:SetWidth(sideW)
    if line.sub then line.sub:Hide() end
    if not line.check then
      line.check = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
      line.check:SetSize(22, 22)
    end
    line.check:ClearAllPoints()
    line.check:SetPoint("LEFT", 2, 0)
    line.check:Show()
    line.check._dungeonId = id
    line.check:SetChecked(group.checked ~= false)
    line.check:SetScript("OnClick", function(self)
      local pick = self._dungeonId
      if not pick or pick == "" then return end
      local on = self:GetChecked() and true or false
      if WGA.UpgradeSetDungeonChecked then WGA.UpgradeSetDungeonChecked(pick, on) end
      if panel.dungeonCheckAll and panel.dungeonCheckAll.box and WGA.UpgradeAllDungeonsChecked then
        panel.dungeonCheckAll.box:SetChecked(WGA.UpgradeAllDungeonsChecked() and true or false)
      end
      if not (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) and WGA.RefreshUpgradePanel then
        WGA.RefreshUpgradePanel()
      end
    end)
    if not line.kindIcon then
      line.kindIcon = line:CreateTexture(nil, "ARTWORK")
      line.kindIcon:SetSize(16, 16)
    end
    line.kindIcon:ClearAllPoints()
    line.kindIcon:SetPoint("LEFT", line.check, "RIGHT", 1, 0)
    applyInstanceMark(line.kindIcon, group.kind == "raid")
    if line.title then
      line.title:ClearAllPoints()
      line.title:SetPoint("LEFT", line.kindIcon, "RIGHT", 3, 0)
      line.title:SetPoint("RIGHT", -6, 0)
      if scored then
        line.title:SetText(string.format("%s  %d | %d", tostring(group.name or id), count, maxGain))
      else
        line.title:SetText(tostring(group.name or id))
      end
      if Theme then
        Theme:ApplyText(line.title, (scored and count > 0) and "text" or "muted")
      end
    end
    line._rowKind = "dungeon"
    line._slotKey = nil
    line._dungeonId = id
    if line.SetSelected then line:SetSelected(id ~= "" and id == tostring(selectedDungeonId or "")) end
    line:SetScript("OnClick", function(self)
      local pick = self._dungeonId
      if not pick or pick == "" then return end
      selectedDungeonId = pick
      syncDungeonRowSelection()
      rememberUpgradePage(true)
      paintDungeonPick()
      if not (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) and WGA.RefreshUpgradePanel then
        WGA.RefreshUpgradePanel()
      end
    end)
    line:Show()
  end
  panel.slotList:SetContentHeight(math.max(40, #(groups or {}) * 24))
end

local function paintDungeonItems(items, busy)
  local rows = {}
  for _, item in ipairs(items or {}) do
    rows[#rows + 1] = item
  end
  sortDungeonRows(rows)
  refreshAhHeaders()
  if #rows == 0 then
    if busy then
      local prog = WGA.UpgradeDungeonProgress and WGA.UpgradeDungeonProgress() or {}
      local done = tonumber(prog.done) or 0
      local total = tonumber(prog.total) or 0
      if total > 0 then
        panel.empty:SetText(string.format("正在解析 %d/%d…", done, total))
      else
        panel.empty:SetText(dungeonGroupBySlot and "正在解析副本装备…" or "正在解析该副本装备…")
      end
    else
      panel.empty:SetText(dungeonGroupBySlot and "该部位暂无对当前穿着有提升的装备。" or "该副本暂无对当前穿着有提升的装备。")
    end
    panel.empty:Show()
  else
    panel.empty:Hide()
  end
  local listW = (panel.list.child and panel.list.child:GetWidth()) or 400
  panel.lines = panel.lines or {}
  for _, line in ipairs(panel.lines) do line:Hide() end
  local maxRows = 120
  local draw = math.min(#rows, maxRows)
  for i = 1, draw do
    local item = rows[i]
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
    ensureDungeonCols(line)
    if line.sub then line.sub:Hide() end
    if line.title then
      line.title:ClearAllPoints()
      line.title:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
      line.title:SetPoint("RIGHT", line.ahDps, "LEFT", -6, 0)
      if line.title.SetWordWrap then line.title:SetWordWrap(false) end
      line.title:SetText(itemTitle(item))
    end
    line.ahDps:SetText(weaponStatText(item, "dps"))
    line.ahSpeed:SetText(weaponStatText(item, "speed"))
    line.ahGain:SetText(ahGainText(item))
    if dungeonGroupBySlot then
      line.ahPrice:SetJustifyH("LEFT")
      line.ahPrice:SetText(tostring(item.source or ""))
    else
      line.ahPrice:SetJustifyH("RIGHT")
      line.ahPrice:SetText(tostring(item.slot_label or slotLabel(item.slot_group or item.slot) or item.slot or ""))
    end
    bindItemTip(line, item)
    if line.SetSelected then line:SetSelected(false) end
    line:SetScript("OnClick", nil)
    line:Show()
  end
  if #rows > maxRows then
    local more = ensureItemLine(draw + 1, listW)
    more:SetHeight(AH_ROW_H)
    more:ClearAllPoints()
    more:SetPoint("TOPLEFT", 0, -(draw * AH_ROW_GAP))
    more:SetWidth(listW)
    more.title:SetText(string.format("…其余 %d 条已省略", #rows - maxRows))
    if more.sub then more.sub:Hide() end
    clearItemIcon(more)
    bindItemTip(more, nil)
    hideAhCols(more)
    more:SetScript("OnClick", nil)
    more:Show()
    draw = draw + 1
  end
  panel.list:SetContentHeight(math.max(40, draw * AH_ROW_GAP))
end

local function dungeonSummaryHint(group)
  if not group then
    return "默认读取缓存。需要时点刷新重新扫描。"
  end
  local name = tostring(group.name or group.id or "该副本")
  if group.checked == false then
    if group.scored then
      return name .. " 未勾选，不再扫描。已有结果仍可查看。"
    end
    return name .. " 未勾选，勾选后才会扫描。"
  end
  if not group.scored then
    return name .. " 尚无缓存，点刷新后扫描。"
  end
  local count = tonumber(group.count) or 0
  local maxGain = tonumber(group.max_gain) or 0
  local extra = ""
  if group.pending then
    extra = " 部分装备仍在加载。"
  end
  if count <= 0 then
    return string.format("%s暂无对当前穿着有提升的装备。%s该数值为根据职业专精内部估算，仅供参考。", name, extra)
  end
  return string.format(
    "%s至少有 %d 件装备可以提升，预计最高提升数值 %d 点。%s该数值为根据职业专精内部估算，仅供参考。",
    name, count, maxGain, extra
  )
end

local function setDungeonHintFromDiag(diag, prog, group)
  if not panel or not panel.hint then return end
  diag = diag or {}
  prog = prog or {}
  if group and group.checked == false then
    panel.hint:SetText(dungeonSummaryHint(group))
    return
  end
  local busy = diag.busy or diag.pending or prog.busy
  local scoring = tostring(diag.scoring_id or prog.scoring_id or "")
  local selectedId = group and tostring(group.id or "") or ""
  local scanningThis = busy and (not group or not group.scored or scoring == "" or scoring == selectedId)
  if scanningThis then
    local label = prog.label or diag.label
    if not label then
      local done = tonumber(prog.done or diag.done) or 0
      local total = tonumber(prog.total or diag.total) or 0
      if total > 0 then
        label = string.format("解析装备 %d/%d", done, total)
      else
        label = "正在解析当前副本…"
      end
    end
    local found = tonumber(prog.found or diag.found) or 0
    if found > 0 then
      panel.hint:SetText(string.format("%s（已发现提升 %d）", label, found))
    else
      panel.hint:SetText(label)
    end
  else
    panel.hint:SetText(dungeonSummaryHint(group))
  end
end

function WGA.UpdateUpgradeDungeonProgress(diag)
  if not panel or mode ~= "dungeon" then return end
  if dungeonGroupBySlot then
    local busy = diag and (diag.busy or diag.pending)
    if busy then
      setDungeonHintFromDiag(diag, nil, nil)
    end
    return
  end
  local group
  local groups = WGA.UpgradeDungeonGroups and WGA.UpgradeDungeonGroups() or {}
  for _, g in ipairs(groups) do
    if tostring(g.id) == tostring(selectedDungeonId or "") then
      group = g
      break
    end
  end
  setDungeonHintFromDiag(diag, nil, group)
end

local function paintDungeonSlotGroups(groups)
  panel.slotLines = panel.slotLines or {}
  for _, line in ipairs(panel.slotLines) do line:Hide() end
  local sideW = (panel.slotList.child and panel.slotList.child:GetWidth()) or (DUNGEON_SIDE_W - 16)
  local map = {}
  for _, group in ipairs(groups or {}) do
    map[group.key] = group
  end
  local order = slotOrder()
  for i, key in ipairs(order) do
    local group = map[key] or { count = 0, max_gain = 0 }
    local count = tonumber(group.count) or 0
    local maxGain = tonumber(group.max_gain) or 0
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
    if line.check then line.check:Hide() end
    if line.kindIcon then line.kindIcon:Hide() end
    if line.title then
      line.title:ClearAllPoints()
      line.title:SetPoint("LEFT", 10, 0)
      line.title:SetPoint("RIGHT", -6, 0)
      line.title:SetText(string.format("%s  %d | %d", slotLabel(key), count, maxGain))
      if Theme then
        Theme:ApplyText(line.title, count > 0 and "text" or "muted")
      end
    end
    line._rowKind = "slot"
    line._dungeonId = nil
    line._slotKey = key
    if line.SetSelected then line:SetSelected(key == selectedDungeonSlot) end
    line:SetScript("OnClick", function(self)
      local pick = self._slotKey
      if not pick or pick == "" then return end
      selectedDungeonSlot = pick
      syncDungeonRowSelection()
      rememberUpgradePage(true)
      paintDungeonPick()
      if not (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) and WGA.RefreshUpgradePanel then
        WGA.RefreshUpgradePanel()
      end
    end)
    line:Show()
  end
  panel.slotList:SetContentHeight(math.max(40, #order * 24))
end

local function dungeonSlotHint(group)
  if not group then return "按部位查看已勾选副本里的提升装备。" end
  local name = slotLabel(group.key) or "该部位"
  local count = tonumber(group.count) or 0
  local maxGain = tonumber(group.max_gain) or 0
  if count <= 0 then
    return name .. "暂无对当前穿着有提升的装备。"
  end
  return string.format("%s有 %d 件装备可以提升，最高提升 %d 点。", name, count, maxGain)
end

-- 扫描中不能全量重绘，但选中行和右侧列表仍要马上切换
paintDungeonPick = function()
  if not panel or mode ~= "dungeon" then return end
  syncDungeonRowSelection()
  if dungeonGroupBySlot then
    local groups = WGA.UpgradeDungeonSlotGroups and WGA.UpgradeDungeonSlotGroups() or {}
    local items = {}
    if selectedDungeonSlot and WGA.UpgradeDungeonSlotItems then
      items = WGA.UpgradeDungeonSlotItems(selectedDungeonSlot) or {}
    end
    local selected
    for _, group in ipairs(groups) do
      if group.key == selectedDungeonSlot then
        selected = group
        break
      end
    end
    local busy = WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()
    if panel.hint and not busy then
      panel.hint:SetText(dungeonSlotHint(selected))
    end
    paintDungeonItems(items, busy and #items == 0)
    return
  end
  local groups = WGA.UpgradeDungeonGroups and WGA.UpgradeDungeonGroups() or {}
  local items = {}
  if selectedDungeonId and WGA.UpgradeDungeonItems then
    items = WGA.UpgradeDungeonItems(selectedDungeonId) or {}
  end
  local selected
  for _, g in ipairs(groups) do
    if tostring(g.id) == tostring(selectedDungeonId or "") then
      selected = g
      break
    end
  end
  local diag = WGA.UpgradeDungeonDiag and WGA.UpgradeDungeonDiag() or {}
  local prog = WGA.UpgradeDungeonProgress and WGA.UpgradeDungeonProgress() or {}
  setDungeonHintFromDiag(diag, prog, selected)
  local busy = (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) or false
  local scoring = tostring(diag.scoring_id or prog.scoring_id or "")
  local selectedBusy = selected and selected.checked ~= false and busy and (not selected.scored or scoring == "" or scoring == tostring(selectedDungeonId or ""))
  paintDungeonItems(items, selectedBusy)
end

local function paintDungeonBySlot()
  -- 按部位分组时，预处理按部位推进，先解析头部
  if WGA.UpgradeDungeonGroups then WGA.UpgradeDungeonGroups() end
  if WGA.UpgradeDungeonSlotScan then WGA.UpgradeDungeonSlotScan() end
  local groups = WGA.UpgradeDungeonSlotGroups and WGA.UpgradeDungeonSlotGroups() or {}
  if selectedDungeonSlot == "TWOHAND" then
    local keep = false
    for _, key in ipairs(slotOrder()) do
      if key == selectedDungeonSlot then keep = true break end
    end
    if not keep then selectedDungeonSlot = nil end
  end
  if not selectedDungeonSlot then
    selectedDungeonSlot = slotOrder()[1]
    for _, group in ipairs(groups) do
      if (tonumber(group.count) or 0) > 0 then
        selectedDungeonSlot = group.key
        break
      end
    end
  end
  rememberUpgradePage(true)
  paintDungeonSlotGroups(groups)
  local items = {}
  if selectedDungeonSlot and WGA.UpgradeDungeonSlotItems then
    items = WGA.UpgradeDungeonSlotItems(selectedDungeonSlot) or {}
  end
  local selected
  for _, group in ipairs(groups) do
    if group.key == selectedDungeonSlot then
      selected = group
      break
    end
  end
  local diag = WGA.UpgradeDungeonDiag and WGA.UpgradeDungeonDiag() or {}
  local prog = WGA.UpgradeDungeonProgress and WGA.UpgradeDungeonProgress() or {}
  local busy = (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) or diag.busy or diag.pending or prog.busy
  if busy and panel.hint then
    setDungeonHintFromDiag(diag, prog, nil)
  elseif panel.hint then
    panel.hint:SetText(dungeonSlotHint(selected))
  end
  paintDungeonItems(items, busy and #items == 0)
end

local function paintDungeon()
  local groups = WGA.UpgradeDungeonGroups and WGA.UpgradeDungeonGroups() or {}
  local diag = WGA.UpgradeDungeonDiag and WGA.UpgradeDungeonDiag() or {}
  local prog = WGA.UpgradeDungeonProgress and WGA.UpgradeDungeonProgress() or {}
  local busy = (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) or diag.busy or diag.pending or prog.busy

  if #groups == 0 then
    for _, line in ipairs(panel.slotLines or {}) do line:Hide() end
    for _, line in ipairs(panel.lines or {}) do line:Hide() end
    if diag.no_data then
      panel.empty:SetText("没有副本掉落目录（UpgradeDungeonData）。")
    else
      panel.empty:SetText("当前等级附近没有可列的地下城或团本。")
    end
    panel.empty:Show()
    refreshAhHeaders()
    setDungeonHintFromDiag(diag, prog, nil)
    return
  end

  if dungeonGroupBySlot then
    if not selectedDungeonId then
      selectedDungeonId = groups[1] and groups[1].id or nil
    end
    paintDungeonBySlot()
    return
  end

  if pickFirstDungeon or not selectedDungeonId then
    selectedDungeonId = groups[1] and groups[1].id or nil
    pickFirstDungeon = false
  else
    local found = false
    for _, g in ipairs(groups) do
      if tostring(g.id) == tostring(selectedDungeonId) then
        found = true
        break
      end
    end
    if not found then
      selectedDungeonId = groups[1] and groups[1].id or nil
    end
  end
  rememberUpgradePage(true)
  paintDungeonSlots(groups)

  local items = {}
  if selectedDungeonId and WGA.UpgradeDungeonItems then
    items = WGA.UpgradeDungeonItems(selectedDungeonId) or {}
  end
  groups = WGA.UpgradeDungeonGroups and WGA.UpgradeDungeonGroups() or groups
  paintDungeonSlots(groups)
  busy = (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) or false
  diag = WGA.UpgradeDungeonDiag and WGA.UpgradeDungeonDiag() or diag
  prog = WGA.UpgradeDungeonProgress and WGA.UpgradeDungeonProgress() or prog
  local selected
  for _, g in ipairs(groups) do
    if tostring(g.id) == tostring(selectedDungeonId or "") then
      selected = g
      break
    end
  end
  setDungeonHintFromDiag(diag, prog, selected)
  local scoring = tostring(diag.scoring_id or prog.scoring_id or "")
  local selectedBusy = selected and selected.checked ~= false and busy and (not selected.scored or scoring == "" or scoring == tostring(selectedDungeonId or ""))
  paintDungeonItems(items, selectedBusy)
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
    panel.hint:SetText("按部件搜索可用装备，请在拍卖行装备提升窗口点击购买")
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
  local order = slotOrder()
  for i, key in ipairs(order) do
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
    if line.check then line.check:Hide() end
    if line.kindIcon then line.kindIcon:Hide() end
    if line.title then
      line.title:ClearAllPoints()
      line.title:SetPoint("LEFT", 10, 0)
      line.title:SetPoint("RIGHT", -6, 0)
      line.title:SetText(string.format("%s (%d)", slotLabel(key), count))
      if Theme then
        Theme:ApplyText(line.title, count > 0 and "text" or "muted")
      end
    end
    line._rowKind = "ah"
    line._dungeonId = nil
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
  panel.slotList:SetContentHeight(math.max(40, #order * 24))
end

paintAhSlotsBody = function()
  if WGA.UpgradeAHStart then WGA.UpgradeAHStart(false) end
  local prog = WGA.UpgradeAHProgress and WGA.UpgradeAHProgress() or {}
  setAhProgress(prog)
  local scanning = prog.state == "loading" or prog.state == "classify" or prog.state == "running"
  local groups = WGA.UpgradeAHGroups and WGA.UpgradeAHGroups() or {}

  if selectedSlotKey == "TWOHAND" then
    local keep = false
    for _, key in ipairs(slotOrder()) do
      if key == selectedSlotKey then keep = true break end
    end
    if not keep then selectedSlotKey = nil end
  end
  if not selectedSlotKey then
    selectedSlotKey = (groups[1] and groups[1].key) or slotOrder()[1]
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
  syncModeButtons()
  setLayoutMode()
  if mode == "ah" then
    paintAhPage()
  else
    if panel.progressHost then panel.progressHost:Hide() end
    if sortKey ~= "gain" and sortKey ~= "dps" and sortKey ~= "speed" then
      sortKey = "gain"
      sortDesc = true
    elseif sortDesc == nil then
      sortDesc = true
    end
    paintDungeon()
  end
  syncModeButtons()
  if panel.refreshBtn then panel.refreshBtn:SetShown(mode == "ah" or mode == "dungeon") end
  if panel.helpBtn then panel.helpBtn:SetShown(mode == "ah" or mode == "dungeon") end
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
    local back = Widgets:Button(p, "返回装备", 88, 24)
    back:SetPoint("TOPRIGHT", -12, -8)
    if back.SetContained then back:SetContained(true) end
    back:SetScript("OnClick", function() WGA.HideUpgradePanel(true) end)
    p.back = back
    p.dungeonBtn = Widgets:Button(p, "副本", 72, 22)
    p.dungeonBtn:SetPoint("TOPLEFT", 8, -8)
    p.dungeonBtn:SetScript("OnClick", function()
      mode = "dungeon"
      sortKey = "gain"
      sortDesc = true
      pickFirstDungeon = true
      rememberUpgradePage(true)
      syncModeButtons()
      paint()
    end)
    p.ahBtn = Widgets:Button(p, "拍卖行", 72, 22)
    p.ahBtn:SetPoint("LEFT", p.dungeonBtn, "RIGHT", 6, 0)
    p.ahBtn:SetScript("OnClick", function()
      mode = "ah"
      if WGA.UpgradeAbortDungeon then WGA.UpgradeAbortDungeon() end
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
    p.refreshBtn:SetPoint("RIGHT", back, "LEFT", -8, 0)
    p.refreshBtn:SetScript("OnClick", function()
      if mode == "dungeon" then
        if panel.hint then panel.hint:SetText("正在刷新副本装备…") end
        if WGA.UpgradeDungeonRefresh then WGA.UpgradeDungeonRefresh() end
        paint()
        return
      end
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
      GameTooltip:AddLine("装备提升规则", 1, 0.82, 0.35)
      if WGA.UpgradeRuleSummary then
        GameTooltip:AddLine(WGA.UpgradeRuleSummary(), 1, 0.82, 0.35, true)
      end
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
    p.dungeonCheckAll = Widgets:Check(p.slotHost, "全选")
    p.dungeonCheckAll:SetPoint("TOPLEFT", 6, -2)
    p.dungeonCheckAll:SetSize(78, 24)
    if p.dungeonCheckAll.box then p.dungeonCheckAll.box:SetSize(22, 22) end
    p.dungeonCheckAll:SetOnClick(function(self)
      local on = self:GetChecked() and true or false
      if WGA.UpgradeSetAllDungeonsChecked then WGA.UpgradeSetAllDungeonsChecked(on) end
      for _, line in ipairs(p.slotLines or {}) do
        if line.check and line:IsShown() then line.check:SetChecked(on) end
      end
      if not (WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy()) and WGA.RefreshUpgradePanel then
        WGA.RefreshUpgradePanel()
      end
    end)
    p.dungeonCheckAll:Hide()
    p.dungeonGroupCheck = Widgets:Check(p.slotHost, "按部位分组")
    p.dungeonGroupCheck:SetPoint("LEFT", p.dungeonCheckAll, "RIGHT", 4, 0)
    p.dungeonGroupCheck:SetSize(120, 24)
    if p.dungeonGroupCheck.box then p.dungeonGroupCheck.box:SetSize(22, 22) end
    p.dungeonGroupCheck:SetOnClick(function(self)
      dungeonGroupBySlot = self:GetChecked() and true or false
      if WGA.UpgradeSetDungeonGroupBySlot then
        WGA.UpgradeSetDungeonGroupBySlot(dungeonGroupBySlot)
      end
      rememberUpgradePage(true)
      local ok, err = pcall(paint)
      if not ok and panel and panel.hint then
        panel.hint:SetText("按部位分组失败：" .. tostring(err))
      end
    end)
    p.dungeonGroupCheck:Hide()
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
      -- 表头只保留文字，不要按钮边框分割线
      local function clearHeaderBorder()
        if btn.SetBackdropColor then btn:SetBackdropColor(0, 0, 0, 0) end
        if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0, 0, 0, 0) end
      end
      btn:HookScript("OnEnter", clearHeaderBorder)
      btn:HookScript("OnLeave", clearHeaderBorder)
      clearHeaderBorder()
      return btn
    end
    p.ahHeader = CreateFrame("Frame", nil, p)
    p.ahHeader:SetHeight(20)
    p.ahHeader:Hide()
    p.hPrice = makeAhHeader(p.ahHeader, "一口价", PRICE_COL_W, "RIGHT")
    p.hPrice:SetPoint("TOPRIGHT", 0, 0)
    p.hGain = makeAhHeader(p.ahHeader, "提升", GAIN_COL_W, "RIGHT")
    p.hGain:SetPoint("TOPRIGHT", p.hPrice, "TOPLEFT", -COL_GAP, 0)
    p.hSpeed = makeAhHeader(p.ahHeader, "速度", SPEED_COL_W, "RIGHT")
    p.hSpeed:SetPoint("TOPRIGHT", p.hGain, "TOPLEFT", -COL_GAP, 0)
    p.hDps = makeAhHeader(p.ahHeader, "秒伤", DPS_COL_W, "RIGHT")
    p.hDps:SetPoint("TOPRIGHT", p.hSpeed, "TOPLEFT", -COL_GAP, 0)
    p.hItem = makeAhHeader(p.ahHeader, "物品", 80, "LEFT")
    p.hItem:SetPoint("TOPLEFT", 0, 0)
    p.hItem:SetPoint("BOTTOMRIGHT", p.hDps, "BOTTOMLEFT", -COL_GAP, 0)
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
    bindAhSort(p.hDps, "dps", true)
    bindAhSort(p.hSpeed, "speed", true)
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
  -- 每次打开都按副本分组，避免上次的按部位分组把列表卡住
  dungeonGroupBySlot = false
  if WGA.UpgradeSetDungeonGroupBySlot then WGA.UpgradeSetDungeonGroupBySlot(false) end
  if ui and type(ui.upgrade_dungeon_slot) == "string" and ui.upgrade_dungeon_slot ~= "" then
    selectedDungeonSlot = ui.upgrade_dungeon_slot
  end
  if mode == "dungeon" then
    pickFirstDungeon = true
    selectedDungeonId = nil
    sortKey = sortKey or "gain"
    if sortKey ~= "gain" and sortKey ~= "price" and sortKey ~= "dps" and sortKey ~= "speed" then sortKey = "gain" end
    if sortDesc == nil then sortDesc = true end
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

function WGA.IsUpgradeDungeonMode()
  return mode == "dungeon"
end

function WGA.IsUpgradeAHMode()
  return mode == "ah" and WGA.IsUpgradePanelVisible and WGA.IsUpgradePanelVisible()
end

function WGA.HideUpgradePanel(forget)
  -- 切页/刷新时 abort 会打断扫描并导致同一本从头重来；仅显式关闭时中止
  if forget and WGA.UpgradeAbortDungeon then WGA.UpgradeAbortDungeon() end
  if panel then
    hideItemTip(nil)
    if panel.progressHost then panel.progressHost:Hide() end
    panel:Hide()
  end
  if forget then rememberUpgradePage(false) end
end

function WGA.RefreshUpgradePanel()
  -- 地下城正在切片扫描时禁止全量重绘，避免超时后定时器丢失、同一本反复重开
  if WGA.UpgradeDungeonBusy and WGA.UpgradeDungeonBusy() then
    syncModeButtons()
    if mode == "dungeon" then syncDungeonRowSelection() end
    if WGA.UpdateUpgradeDungeonProgress and WGA.UpgradeDungeonDiag then
      pcall(WGA.UpdateUpgradeDungeonProgress, WGA.UpgradeDungeonDiag())
    end
    return
  end
  if WGA.IsUpgradePanelVisible and WGA.IsUpgradePanelVisible() then paint() end
end
