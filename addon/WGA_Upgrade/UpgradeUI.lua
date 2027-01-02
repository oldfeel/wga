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
  if WGA.HideBuffPanel then WGA.HideBuffPanel() end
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

local buffPanel
local buffCategory = "weapon"
local buffSelected = {}
local buffSortKey = "required"
local buffSortDesc = true
local buffSearchMessage
local buffSearchWaiting
local requestedBuffItems = {}
local buffEffectCache = {}
local buffPriceCache = {}
local buffAuctionHooks = {}
local buffLimit, buffListKey
local BUFF_INITIAL_LIMIT, BUFF_MORE_COUNT, BUFF_ROW_HEIGHT = 20, 10, 46
local BUFF_AUCTION_FRAMES = { "AuctionHouseFrame", "AuctionFrame", "AuctionatorFrame" }
local paintBuffPanel
local BUFF_CATEGORIES = WGA.ConsumableCategories
local BUFF_CLASS_ROLES = WGA.ConsumableClassRoles
local BUFF_ITEM_ROLES = WGA.ConsumableItemRoles
local buffExclusiveById = {}
for _, group in ipairs(BUFF_CATEGORIES) do
  for _, item in ipairs(group.items) do buffExclusiveById[item[1]] = item[3] end
end

local function loadBuffSelection()
  local ok, key = false, nil
  if type(UnitGUID) == "function" then ok, key = pcall(UnitGUID, "player") end
  if not ok or key == nil or (type(issecretvalue) == "function" and issecretvalue(key))
    or type(key) ~= "string" or key == "" then
    print("|cffff6666WGA|r 无法读取角色信息，无法保存消耗品选择")
    return false
  end
  WGADB = WGADB or {}
  if type(WGADB.consumable_choices) ~= "table" then WGADB.consumable_choices = {} end
  if type(WGADB.consumable_choices[key]) ~= "table" then WGADB.consumable_choices[key] = {} end
  buffSelected = WGADB.consumable_choices[key]
  return true
end

local function buffBagCount(id)
  local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
  if type(fn) ~= "function" then return nil end
  local ok, count = pcall(fn, id, false)
  if not ok or count == nil or (type(issecretvalue) == "function" and issecretvalue(count))
    or type(count) ~= "number" or count < 0 then return nil end
  return count
end

local function buffBagLabel(id)
  local count = buffBagCount(id)
  if not count then return " · 背包数量未知" end
  if count > 0 then return " · 背包×" .. count end
  return ""
end

local function toggleBuffItem(id)
  if buffSelected[id] then
    buffSelected[id] = nil
  else
    local exclusive = buffExclusiveById[id]
    if exclusive then
      for selectedId in pairs(buffSelected) do
        if buffExclusiveById[selectedId] == exclusive then buffSelected[selectedId] = nil end
      end
    end
    buffSelected[id] = true
  end
  if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  if WGA.RefreshBagList then WGA.RefreshBagList() end
  if WGA.ConsumableSelectionChanged then WGA.ConsumableSelectionChanged() end
end
local function buffItemInfo(id)
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local name, link, _, itemLevel, required, _, _, _, _, icon
  if getInfo then name, link, _, itemLevel, required, _, _, _, _, icon = getInfo(id) end
  if type(name) == "table" then
    local info = name
    name, link = info.itemName, info.itemLink
    required, icon = info.requiredLevel or info.minLevel, info.iconFileID
    itemLevel = info.itemLevel
  end
  local infoLoaded = type(name) == "string" and name ~= ""
  if not name and C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id) end
  if not name and getInfo ~= GetItemInfo and GetItemInfo then
    name, link, _, itemLevel, required, _, _, _, _, icon = GetItemInfo(id)
    if name then infoLoaded = true end
  end
  if not icon and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
  if not infoLoaded and not requestedBuffItems[id] and C_Item then
    local request = C_Item.RequestLoadItemDataByID or C_Item.RequestLoadItemData
    if request then
      requestedBuffItems[id] = true
      request(id)
    end
  end
  if type(itemLevel) ~= "number" then itemLevel = nil end
  return name, link, required, icon, itemLevel
end

local BUFF_SUMMARY_STATS = {
  { "攻击强度", { "攻击强度" }, { "attack power" } },
  { "法术强度", { "法术强度" }, { "spell power" } },
  { "全属性", { "所有属性", "所有屬性" }, { "all stats", "all attributes" } },
  { "力量/耐力", { "力量和耐力", "力量与耐力" }, {}, { "力量", "耐力" } },
  { "耐力/精神", { "耐力和精神", "耐力与精神" }, {}, { "耐力", "精神" } },
  { "力量", { "力量" }, { "strength" } },
  { "敏捷", { "敏捷" }, { "agility" } },
  { "耐力", { "耐力" }, { "stamina" } },
  { "智力", { "智力" }, { "intellect" } },
  { "精神", { "精神" }, { "spirit" } },
  { "暴击", { "暴击几率", "暴击率", "暴击", "致命一击几率" }, { "critical strike chance" } },
  { "伤害", { "伤害" }, { "weapon damage" } },
  { "护甲", { "护甲值", "护甲" }, { "armor" } },
}

local function buffEffectSummary(effect)
  local parts, seen = {}, {}
  local lower = effect:lower()
  for _, stat in ipairs(BUFF_SUMMARY_STATS) do
    if not seen[stat[1]] then
      local value, unit
      for _, name in ipairs(stat[2]) do
        if effect:find(name, 1, true) then
          for _, verb in ipairs({ "提高", "提升", "增加", "获得", "獲得" }) do
            value, unit = effect:match(name .. verb .. "%s*(%d+%.?%d*)(%%?)")
            if not value then value, unit = effect:match(name .. verb .. "了%s*(%d+%.?%d*)(%%?)") end
            if not value then value, unit = effect:match(name .. verb .. "最多%s*(%d+%.?%d*)(%%?)") end
            if not value then value, unit = effect:match(verb .. "%s*(%d+%.?%d*)(%%?)点" .. name) end
            if not value then value, unit = effect:match(verb .. "%s*(%d+%.?%d*)(%%?)的" .. name) end
            if not value then value, unit = effect:match(verb .. "%s*(%d+%.?%d*)(%%?)%s*" .. name) end
            if value then break end
          end
          if not value then value, unit = effect:match("%+%s*(%d+%.?%d*)(%%?)%s*" .. name) end
        end
        if value then break end
      end
      if not value then
        for _, name in ipairs(stat[3]) do
          if lower:find(name, 1, true) then
            value, unit = lower:match(name .. "%s+by%s+(%d+%.?%d*)(%%?)")
            if not value then value, unit = lower:match("%+%s*(%d+%.?%d*)(%%?)%s*" .. name) end
            if not value then value, unit = lower:match("increases?%s+(%d+%.?%d*)(%%?)%s+" .. name) end
          end
          if value then break end
        end
      end
      if value then
        parts[#parts + 1] = stat[1] .. "+" .. value .. (unit or "")
        seen[stat[1]] = true
        for _, name in ipairs(stat[4] or {}) do seen[name] = true end
      end
    end
  end
  if #parts > 0 then
    local duration, multiple
    for _, group in ipairs({
      { "小时", { "小时", "hours", "hour" } },
      { "分钟", { "分鐘", "分钟", "minutes", "minute", "min" } },
      { "秒", { "秒", "seconds", "second", "sec" } },
    }) do
      for _, unit in ipairs(group[2]) do
        for _, prefix in ipairs({ "持续", "持續", "for" }) do
          for value in lower:gmatch(prefix .. "%s*(%d+)%s*" .. unit) do
            local found = value .. group[1]
            if duration and duration ~= found then multiple = true end
            duration = found
          end
        end
      end
    end
    if duration and not multiple then parts[#parts + 1] = duration end
    return table.concat(parts, " · ")
  end
  local chosen
  local sentences = effect:gsub("。", "\n"):gsub("！", "\n"):gsub("%. ", "\n")
  for sentence in (sentences .. "\n"):gmatch("(.-)\n") do
    sentence = sentence:match("^%s*(.-)%s*$")
    if sentence ~= "" then
      if not chosen then chosen = sentence end
      if sentence:find("提高", 1, true) or sentence:find("增加", 1, true)
        or sentence:find("获得", 1, true) or sentence:lower():find("increas", 1, true) then
        chosen = sentence
      end
    end
  end
  return chosen or "效果请查看物品提示"
end

local function buffItemEffect(id)
  if buffEffectCache[id] then return buffEffectCache[id] end
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return "效果请查看物品提示" end
  local ok, tip = pcall(C_TooltipInfo.GetItemByID, id)
  if not ok or type(tip) ~= "table" or type(tip.lines) ~= "table" then return "效果请查看物品提示" end
  for _, line in ipairs(tip.lines) do
    local text = type(line) == "table" and line.leftText
    if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
      local effect = text:match("^使用：%s*(.+)") or text:match("^使用:%s*(.+)") or text:match("^Use:%s*(.+)")
      if effect then
        buffEffectCache[id] = buffEffectSummary(effect:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " "))
        return buffEffectCache[id]
      end
    end
  end
  return "效果请查看物品提示"
end

local function buffPrice(id)
  if not WGA.EnchantGetPrice then return nil end
  if buffPriceCache[id] ~= nil then return buffPriceCache[id] or nil end
  local price = WGA.EnchantGetPrice(id)
  price = type(price) == "number" and price > 0 and price or nil
  buffPriceCache[id] = price or false
  return price
end

local function buffMoney(price)
  if not price then return "无报价" end
  if WGA.EnchantFormatMoney then return WGA.EnchantFormatMoney(price) end
  return tostring(math.floor(price)) .. "铜"
end

local function buffRows(category, level, class)
  local candidates, rows = {}, {}
  for _, group in ipairs(BUFF_CATEGORIES) do
    if group.key == category then
      for _, item in ipairs(group.items) do
        local role = BUFF_ITEM_ROLES[item[1]] or group.role
        if (not role or BUFF_CLASS_ROLES[class][role]) and item[2] <= level then
          candidates[#candidates + 1] = { id = item[1], required = item[2], order = #candidates + 1 }
        end
      end
      break
    end
  end
  table.sort(candidates, function(a, b)
    if a.required ~= b.required then return a.required > b.required end
    return a.order < b.order
  end)
  local listKey = class .. ":" .. category .. ":" .. level
  if buffListKey ~= listKey then
    buffListKey = listKey
    local levels, lastLevel, count = 0, nil, 0
    for _, item in ipairs(candidates) do
      if item.required ~= lastLevel then
        levels, lastLevel = levels + 1, item.required
      end
      if levels > 3 then break end
      count = count + 1
    end
    buffLimit = math.min(count, BUFF_INITIAL_LIMIT)
  end
  local loaded = math.min(#candidates, buffLimit or 0)
  for i = 1, loaded do
    local item = candidates[i]
    local name, _, required, icon, itemLevel = buffItemInfo(item.id)
    if type(required) ~= "number" or required <= level then
      rows[#rows + 1] = {
        id = item.id, required = type(required) == "number" and required or item.required, name = name,
        icon = icon, itemLevel = itemLevel, price = buffPrice(item.id),
      }
    end
  end
  return rows, #candidates - loaded
end

local function buffTooltip(line)
  if not GameTooltip or not line.buffItem then return end
  GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink("item:" .. line.buffItem.id)
  if not line.selectionDisplay then
    GameTooltip:AddLine(line.buffItem.selected and "点击取消选择" or "点击选择", 0.72, 0.78, 0.85)
  end
  GameTooltip:Show()
end

local function sortBuffRows(rows)
  if not buffSortKey then return end
  table.sort(rows, function(a, b)
    local av, bv = a[buffSortKey], b[buffSortKey]
    if av == nil and bv ~= nil then return false end
    if bv == nil and av ~= nil then return true end
    if type(av) == "string" then av = av:lower() end
    if type(bv) == "string" then bv = bv:lower() end
    if av ~= bv then
      if buffSortDesc then return av > bv end
      return av < bv
    end
    if buffSortKey == "required" and a.itemLevel ~= b.itemLevel then
      if a.itemLevel == nil then return false end
      if b.itemLevel == nil then return true end
      if buffSortDesc then return a.itemLevel > b.itemLevel end
      return a.itemLevel < b.itemLevel
    end
    return a.id < b.id
  end)
end

local function buffSelection()
  local entries, seen = {}, {}
  for _, group in ipairs(BUFF_CATEGORIES) do
    for _, item in ipairs(group.items) do
      if buffSelected[item[1]] and not seen[item[1]] then
        entries[#entries + 1] = { id = item[1], count = 1 }
        seen[item[1]] = true
      end
    end
  end
  return entries
end

local function buffAuctionOpen()
  for _, name in ipairs(BUFF_AUCTION_FRAMES) do
    local frame = _G[name]
    if frame and type(frame.IsShown) == "function" and frame:IsShown() then return true end
  end
  return false
end

local function hookBuffAuctionFrames()
  for _, name in ipairs(BUFF_AUCTION_FRAMES) do
    local frame = _G[name]
    if frame and not buffAuctionHooks[frame] and type(frame.HookScript) == "function" then
      buffAuctionHooks[frame] = true
      local function changed()
        buffSearchMessage, buffSearchWaiting = nil, nil
        if buffPanel and buffPanel:IsShown() then paintBuffPanel() end
      end
      frame:HookScript("OnShow", changed)
      frame:HookScript("OnHide", changed)
    end
  end
end

local function buffSearchName(id)
  if C_Item and C_Item.GetItemNameByID then
    local ok, name = pcall(C_Item.GetItemNameByID, id)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  if type(GetItemInfo) == "function" then
    local ok, name = pcall(GetItemInfo, id)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
end

local function buffSearchStatus(entries)
  if #entries == 0 then return "请先选择物品" end
  if not buffAuctionOpen() then return "请先打开拍卖行" end
  if not WGA.EnchantAuctionatorShoppingAvailable or not WGA.EnchantAuctionatorShoppingAvailable()
    or not WGA.EnchantAuctionatorShopMaterials then
    return "需要启用订单模块和 Auctionator"
  end
end

local function searchBuffSelection()
  local entries = buffSelection()
  buffSearchWaiting = nil
  buffSearchMessage = buffSearchStatus(entries)
  if not buffSearchMessage then
    for _, entry in ipairs(entries) do
      if not buffSearchName(entry.id) then
        buffItemInfo(entry.id)
        buffSearchWaiting = entry.id
        buffSearchMessage = "物品名称尚未加载（#" .. entry.id .. "），请稍后重试"
        break
      end
    end
  end
  if not buffSearchMessage then
    local ok, why, detail = WGA.EnchantAuctionatorShopMaterials(entries)
    if ok then
      buffSearchMessage = "已创建临时购物清单，共 " .. #entries .. " 项"
    elseif why == "notemp" then
      buffSearchMessage = "此版本的 Auctionator 不支持临时购物清单"
    elseif why == "nosupport" then
      buffSearchMessage = "需要启用订单模块和 Auctionator"
    elseif why == "empty" then
      buffSearchMessage = "物品名称尚未加载，请稍后重试"
    else
      buffSearchMessage = "创建临时购物清单失败：" .. tostring(detail or why or "未知错误")
    end
  end
  buffPanel.searchHint:SetText(buffSearchMessage)
end

local function paintBuffRows()
  if not buffPanel or not buffPanel.listRows then return end
  local rows, scroll = buffPanel.listRows, buffPanel.list.scroll
  local offset = scroll:GetVerticalScroll() or 0
  local height = scroll:GetHeight() or 0
  if height <= 0 then height = 280 end
  local first = math.max(1, math.floor(offset / BUFF_ROW_HEIGHT))
  local count = math.min(BUFF_INITIAL_LIMIT, math.ceil(height / BUFF_ROW_HEIGHT) + 2)
  for i = 1, count do
    local index = first + i - 1
    local item = rows[index]
    local row = buffPanel.rows[i]
    if item then
      if not row then
        row = Widgets:Row(buffPanel.list.child, 360, 42)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(28, 28)
        row.icon:SetPoint("LEFT", 8, 0)
        row.price = Widgets:Text(row, "small", "", "accent")
        row.price:SetPoint("RIGHT", -8, 0)
        row.price:SetWidth(135)
        row.price:SetJustifyH("RIGHT")
        row.title:ClearAllPoints()
        row.title:SetPoint("LEFT", row.icon, "RIGHT", 6, 9)
        row.title:SetPoint("RIGHT", row.price, "LEFT", -6, 9)
        row.sub:ClearAllPoints()
        row.sub:SetPoint("LEFT", row.icon, "RIGHT", 6, -10)
        row.sub:SetPoint("RIGHT", row.price, "LEFT", -6, -10)
        row:SetScript("OnClick", function(self)
          toggleBuffItem(self.buffItem.id)
          buffSearchMessage = nil
          paintBuffPanel()
        end)
        row:HookScript("OnEnter", function(self) buffTooltip(self) end)
        row:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        buffPanel.rows[i] = row
      end
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -((index - 1) * BUFF_ROW_HEIGHT))
      row:SetPoint("TOPRIGHT", 0, -((index - 1) * BUFF_ROW_HEIGHT))
      item.selected = buffSelected[item.id] and true or false
      row.buffItem, row.buffName = item, item.name or ("物品 #" .. item.id)
      row.title:SetText(row.buffName .. buffBagLabel(item.id))
      row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.sub:SetText((item.required > 0 and (item.required .. "级 · ") or "") .. buffItemEffect(item.id))
      row.price:SetText("单价：" .. buffMoney(item.price))
      row:SetSelected(item.selected)
      row:Show()
    elseif row then
      row:Hide()
    end
  end
  for i = count + 1, #buffPanel.rows do buffPanel.rows[i]:Hide() end
end

paintBuffPanel = function()
  if not buffPanel then return end
  local className, class = UnitClass("player")
  local level = UnitLevel("player")
  local supported = type(class) == "string" and BUFF_CLASS_ROLES[class]
    and type(level) == "number" and level > 0
  buffPanel.title:SetText("消耗品" .. (supported and type(className) == "string" and (" · " .. className) or ""))
  local groups = {}
  if supported then
    for _, group in ipairs(BUFF_CATEGORIES) do
      if group.key == buffCategory and group.role and not BUFF_CLASS_ROLES[class][group.role] then
        buffCategory = "armor"
        break
      end
    end
    for _, group in ipairs(BUFF_CATEGORIES) do
      if not group.role or BUFF_CLASS_ROLES[class][group.role] then
        local selected = {}
        for _, item in ipairs(group.items) do
          if buffSelected[item[1]] then selected[#selected + 1] = item[1] end
        end
        groups[#groups + 1] = {
          key = group.key, name = group.name .. (#selected > 0 and (" (" .. #selected .. ")") or ""),
        }
        for _, id in ipairs(selected) do
          local _, _, _, icon = buffItemInfo(id)
          local count = buffBagCount(id)
          groups[#groups + 1] = {
            key = group.key, id = id, icon = icon,
            name = count and tostring(count) or "?",
          }
        end
      end
    end
  end
  for _, row in ipairs(buffPanel.groupRows) do row:Hide() end
  for i, group in ipairs(groups) do
    local row = buffPanel.groupRows[i]
    if not row then
      row = Widgets:Row(buffPanel.groups.child, 160, 26)
      row.title:ClearAllPoints()
      row.title:SetPoint("LEFT", 10, 0)
      row.title:SetPoint("RIGHT", -8, 0)
      row.sub:Hide()
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(22, 22)
      row.icon:SetPoint("LEFT", 18, 0)
      row:SetScript("OnClick", function(self)
        if not self.buffItem then
          buffCategory = self.groupKey
          buffPanel.list.scroll:SetVerticalScroll(0)
          buffSearchMessage = nil
          paintBuffPanel()
        end
      end)
      row:HookScript("OnEnter", function(self) if self.buffItem then buffTooltip(self) end end)
      row:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
      buffPanel.groupRows[i] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -((i - 1) * 28))
    row:SetPoint("TOPRIGHT", 0, -((i - 1) * 28))
    row.groupKey = group.key
    row.buffItem = group.id and { id = group.id, selected = true } or nil
    row.selectionDisplay = group.id ~= nil
    row.title:ClearAllPoints()
    row.title:SetPoint("LEFT", group.id and 46 or 10, 0)
    row.title:SetPoint("RIGHT", -8, 0)
    if group.id then
      row.icon:SetTexture(group.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.icon:Show()
    else
      row.icon:Hide()
    end
    row.title:SetText(group.name)
    row:SetSelected(not group.id and group.key == buffCategory)
    row:Show()
  end
  buffPanel.groups:SetContentHeight(math.max(1, #groups * 28))
  local rows, remaining = {}, 0
  if supported then rows, remaining = buffRows(buffCategory, level, class) end
  sortBuffRows(rows)
  buffPanel.listRows = rows
  if remaining > 0 then
    buffPanel.moreBtn:ClearAllPoints()
    buffPanel.moreBtn:SetPoint("TOPLEFT", buffPanel.list.child, "TOPLEFT", 0, -(#rows * BUFF_ROW_HEIGHT))
    buffPanel.moreBtn:SetPoint("TOPRIGHT", buffPanel.list.child, "TOPRIGHT", 0, -(#rows * BUFF_ROW_HEIGHT))
    buffPanel.moreBtn:SetLabel("显示更多（剩余 " .. remaining .. "）")
    buffPanel.moreBtn:Show()
  else
    buffPanel.moreBtn:Hide()
  end
  buffPanel.list:SetContentHeight(math.max(1, #rows * BUFF_ROW_HEIGHT + (remaining > 0 and 32 or 0)))
  paintBuffRows()
  if not supported then
    buffPanel.empty:SetText(not class and "无法读取角色职业"
      or not BUFF_CLASS_ROLES[class] and "当前职业暂无消耗品清单" or "无法读取角色等级")
    buffPanel.empty:Show()
  elseif #rows == 0 then
    buffPanel.empty:SetText("当前分类没有符合等级的条目")
    buffPanel.empty:Show()
  else
    buffPanel.empty:Hide()
  end
  buffPanel.hint:SetText(WGA.EnchantGetPrice
    and "含混合职业各天赋；默认最高3个等级、20项，更多每次10项，排序仅限已加载。同类部分单选，叠加以游戏为准；价格非实时。"
    or "含混合职业各天赋；默认最高3个等级、20项，更多每次10项，排序仅限已加载。请启用订单模块查看估价并搜索。")
  local entries = buffSelection()
  local searchStatus = buffSearchStatus(entries)
  buffPanel.searchBtn:SetLabel("搜索 (" .. #entries .. ")")
  buffPanel.searchBtn:SetAlpha(searchStatus and 0.45 or 1)
  buffPanel.searchHint:SetText(buffSearchMessage or searchStatus or "搜索所选物品，生成临时购物清单")
  for key, button in pairs(buffPanel.sortButtons) do
    local names = { name = "名称", required = "等级", price = "价格" }
    button:SetLabel(names[key] .. (buffSortKey == key and (buffSortDesc and " ▼" or " ▲") or ""))
    button:SetSelected(buffSortKey == key)
  end
end

function WGA.ShowBuffPanel()
  local host = WGA.GetCharsDetailHost and WGA.GetCharsDetailHost()
  if not host then
    print("|cffff6666WGA|r 请先打开自己的角色页")
    return
  end
  if not loadBuffSelection() then return end
  if WGA.EnsureModule then WGA.EnsureModule("orders") end
  if WGA.HideUpgradePanel then WGA.HideUpgradePanel(true) end
  if not buffPanel then
    local p = Widgets:Panel(host)
    p:SetAllPoints(host)
    p:SetFrameLevel((host:GetFrameLevel() or 1) + 20)
    p:EnableMouse(true)
    p.title = Widgets:Text(p, "heading", "消耗品", "text")
    p.title:SetPoint("TOPLEFT", 12, -10)
    local back = Widgets:Button(p, "返回装备", 88, 24)
    back:SetPoint("TOPRIGHT", -12, -8)
    back:SetScript("OnClick", function() WGA.HideBuffPanel() end)
    local refresh = Widgets:Button(p, "刷新估价", 88, 24)
    refresh:SetPoint("RIGHT", back, "LEFT", -8, 0)
    refresh:SetScript("OnClick", function()
      buffPriceCache = {}
      paintBuffPanel()
    end)
    p.searchBtn = Widgets:Button(p, "搜索 (0)", 88, 24)
    p.searchBtn:SetPoint("RIGHT", refresh, "LEFT", -8, 0)
    p.searchBtn:SetScript("OnClick", searchBuffSelection)
    p.hint = Widgets:Text(p, "small", "", "muted")
    p.hint:SetPoint("TOPLEFT", 12, -40)
    p.hint:SetPoint("TOPRIGHT", -12, -40)
    p.hint:SetJustifyH("LEFT")
    if p.hint.SetWordWrap then p.hint:SetWordWrap(true) end
    p.searchHint = Widgets:Text(p, "small", "", "muted")
    p.searchHint:SetPoint("TOPLEFT", 12, -82)
    p.searchHint:SetPoint("TOPRIGHT", -12, -82)
    p.searchHint:SetJustifyH("LEFT")
    p.groups = Widgets:ScrollArea(p, 160, 280)
    p.groups:SetPoint("TOPLEFT", 8, -132)
    p.groups:SetPoint("BOTTOMLEFT", 8, 8)
    p.groups:SetWidth(160)
    p.list = Widgets:ScrollArea(p, 400, 280)
    p.list:SetPoint("TOPLEFT", p.groups, "TOPRIGHT", 8, 0)
    p.list:SetPoint("BOTTOMRIGHT", -8, 8)
    p.moreBtn = Widgets:Button(p.list.child, "显示更多", 120, 24)
    p.moreBtn:SetScript("OnClick", function()
      buffLimit = (buffLimit or 0) + BUFF_MORE_COUNT
      paintBuffPanel()
    end)
    p.moreBtn:Hide()
    p.list.scroll:HookScript("OnVerticalScroll", paintBuffRows)
    p.list:HookScript("OnSizeChanged", paintBuffRows)
    p.sortButtons = {}
    local previous
    for _, key in ipairs({ "price", "required", "name" }) do
      local button = Widgets:Button(p, "", 68, 22)
      if previous then
        button:SetPoint("RIGHT", previous, "LEFT", -4, 0)
      else
        button:SetPoint("TOPRIGHT", -8, -106)
      end
      local sortKey = key
      button:SetScript("OnClick", function()
        if buffSortKey == sortKey then buffSortDesc = not buffSortDesc
        else buffSortKey, buffSortDesc = sortKey, false end
        p.list.scroll:SetVerticalScroll(0)
        paintBuffPanel()
      end)
      p.sortButtons[key] = button
      previous = button
    end
    p.empty = Widgets:Text(p.list, "body", "", "muted")
    p.empty:SetPoint("TOPLEFT", 12, -12)
    p.empty:SetPoint("TOPRIGHT", -12, -12)
    p.empty:SetJustifyH("LEFT")
    p.groupRows, p.rows = {}, {}
    p:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    p:RegisterEvent("BAG_UPDATE_DELAYED")
    p:RegisterEvent("AUCTION_HOUSE_SHOW")
    p:RegisterEvent("AUCTION_HOUSE_CLOSED")
    p:RegisterEvent("PLAYER_LEVEL_UP")
    p:SetScript("OnEvent", function(self, event, id)
      if event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
        hookBuffAuctionFrames()
        buffPriceCache = {}
        buffSearchMessage = nil
        buffSearchWaiting = nil
        if self:IsShown() then paintBuffPanel() end
      elseif event == "PLAYER_LEVEL_UP" and self:IsShown() then
        self.list.scroll:SetVerticalScroll(0)
        paintBuffPanel()
      elseif event == "BAG_UPDATE_DELAYED" and self:IsShown() then
        self.buffItemsDirty = true
      elseif event == "GET_ITEM_INFO_RECEIVED" and requestedBuffItems[id] then
        buffEffectCache[id] = nil
        buffPriceCache[id] = nil
        if id == buffSearchWaiting and buffSearchName(id) then
          buffSearchMessage, buffSearchWaiting = nil, nil
        end
        if self:IsShown() then self.buffItemsDirty = true end
      end
    end)
    p:SetScript("OnUpdate", function(self)
      if self.buffItemsDirty then
        self.buffItemsDirty = nil
        if self:IsShown() then paintBuffPanel() end
      end
    end)
    buffPanel = p
  end
  hookBuffAuctionFrames()
  buffPanel:Show()
  if buffPanel.Raise then buffPanel:Raise() end
  paintBuffPanel()
end

function WGA.HideBuffPanel()
  if buffPanel then buffPanel:Hide() end
end
