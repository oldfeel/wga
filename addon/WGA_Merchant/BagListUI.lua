--[[ 背包处理窗口：出售、分解、丢弃、购买和设置。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local view
local tab = "sell"
local sortKey
local sortDesc
local prefsCharKey
local entry
local refreshWait
local collapsed = {}
local discardIgnoreView = false
local sellIgnoreView = false

local function inIgnoreView()
  return (tab == "sell" and sellIgnoreView) or (tab == "discard" and discardIgnoreView)
end

local function discardTitle()
  if S.discardTitle then return S.discardTitle() end
  return "一键丢弃"
end

local TABS = {
  { id = "sell", label = "自动出售" },
  { id = "de", label = "一键分解" },
  { id = "discard", label = "一键丢弃" },
  { id = "buy", label = "自动购买" },
  { id = "settings", label = "设置" },
}

local COLS = {
  sell = {
    { key = "name", title = "物品", width = 0 },
    { key = "count", title = "数量", width = 40 },
    { key = "vendor", title = "卖店价", width = 120 },
    { key = "ah", title = "拍卖价", width = 96 },
    { key = "act", title = "操作", width = 52 },
  },
  de = {
    { key = "name", title = "物品", width = 0 },
    { key = "count", title = "数量", width = 40 },
    { key = "vendor", title = "卖店价", width = 80 },
    { key = "de", title = "分解预估", width = 80 },
    { key = "ah", title = "拍卖价", width = 80 },
    { key = "act", title = "操作", width = 52 },
  },
  discard = {
    { key = "name", title = "物品", width = 0 },
    { key = "count", title = "数量", width = 40 },
    { key = "vendor", title = "卖店价", width = 76 },
    { key = "ah", title = "拍卖价", width = 76 },
    { key = "act", title = "操作", width = 52 },
  },
  buy = {
    { key = "name", title = "物品", width = 0 },
    { key = "count", title = "数量", width = 100 },
    { key = "buyPrice", title = "购买价", width = 96 },
    { key = "ah", title = "拍卖价", width = 96 },
    { key = "act", title = "操作", width = 52 },
  },
}

local function listPrefs()
  local character = S.charDB()
  if type(character.bag_list_ui) ~= "table" then
    character.bag_list_ui = {}
  end
  local prefs = character.bag_list_ui
  if type(prefs.sorts) ~= "table" then
    prefs.sorts = {}
  end
  return prefs
end

local function isTab(id)
  for i = 1, #TABS do
    if TABS[i].id == id then return true end
  end
  return false
end

local function restoreSort(id)
  sortKey = nil
  sortDesc = false
  local saved = listPrefs().sorts[id]
  local cols = COLS[id]
  if type(saved) ~= "table" or not cols then return end
  for i = 1, #cols do
    if cols[i].key == saved.key and saved.key ~= "act" then
      sortKey = saved.key
      sortDesc = saved.desc and true or false
      return
    end
  end
end

local function restorePrefs()
  local characterKey = S.charKey()
  if prefsCharKey == characterKey then return end
  prefsCharKey = characterKey
  local prefs = listPrefs()
  tab = isTab(prefs.tab) and prefs.tab or "sell"
  restoreSort(tab)
end

local function saveSort()
  listPrefs().sorts[tab] = { key = sortKey, desc = sortDesc and true or false }
end

local function say(msg)
  S.say(msg)
end

local function canOpenSettings()
  if view and view.deBtn and view.deBtn:IsShown() and InCombatLockdown and InCombatLockdown() then
    say("战斗中不能切换到背包处理设置")
    return false
  end
  return true
end

local function uiText(parent, fontKey, text, colorName)
  local Widgets = WGA.Widgets
  if Widgets and Widgets.Text then
    return Widgets:Text(parent, fontKey, text, colorName)
  end
  local font = (WGA.Theme and WGA.Theme.fonts and WGA.Theme.fonts[fontKey]) or "GameFontHighlight"
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetText(text or "")
  return fs
end

local function makeHeader(parent, text, width)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetHeight(24)
  if width and width > 0 then btn:SetWidth(width) end
  local label = uiText(btn, "small", text, "muted")
  label:SetPoint("LEFT", 4, 0)
  label:SetJustifyH("LEFT")
  btn.label = label
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  local Theme = WGA.Theme
  if Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(bg, "panelSoft")
  else
    bg:SetColorTexture(0, 0, 0, 0.35)
  end
  btn:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  return btn
end

local function rowsForTab()
  if tab == "sell" then
    if sellIgnoreView then return WGA.BagSellIgnoredRows and WGA.BagSellIgnoredRows() or {} end
    return WGA.BagSellRows and WGA.BagSellRows() or {}
  end
  if tab == "de" then return WGA.BagDisenchantRows and WGA.BagDisenchantRows() or {} end
  if tab == "discard" then
    if discardIgnoreView then return WGA.BagDiscardIgnoredRows and WGA.BagDiscardIgnoredRows() or {} end
    return WGA.BagDiscardRows and WGA.BagDiscardRows() or {}
  end
  if tab == "buy" then return WGA.BagBuyRows and WGA.BagBuyRows() or {} end
  return {}
end

local function filterPrefs()
  local prefs = listPrefs()
  if type(prefs.filters) ~= "table" then prefs.filters = {} end
  if type(prefs.filters[tab]) ~= "table" then prefs.filters[tab] = {} end
  return prefs.filters[tab]
end

local function worthVendor(row)
  local vendor = tonumber(row.vendorUnit)
  if not vendor then
    local total, count = tonumber(row.vendor), tonumber(row.count)
    if total and count and count > 0 then vendor = total / count end
  end
  if not vendor or vendor <= 0 or row.upgrade then return false end
  local ah = tonumber(row.ah)
  if not ah or ah <= 0 then return tonumber(row.quality) == 0 end
  return math.floor(ah * 0.95) - math.floor(vendor * 0.05) <= vendor
end

local function filterRows(rows)
  if inIgnoreView() then return rows end
  local filter = filterPrefs()
  local quality = tonumber(filter.quality)
  local query = type(filter.search) == "string" and filter.search:lower():match("^%s*(.-)%s*$") or ""
  local enchanting = S.hasEnchanting()
  local filtered = {}
  for i = 1, #rows do
    local row = rows[i]
    local match = (not quality or tonumber(row.quality) == quality)
      and (query == "" or tostring(row.name or ""):lower():find(query, 1, true) ~= nil)
    if match and tab == "sell" and filter.sellWorth then match = worthVendor(row) end
    for _, key in ipairs({ "vendor", "ah", "de" }) do
      local min = tonumber(filter[key .. "Min"])
      local max = tonumber(filter[key .. "Max"])
      if match and (min or max) and (key ~= "de" or enchanting) then
        local value = key == "vendor" and (tab == "buy" and row.buyPrice or row.vendor) or row[key]
        if key == "de" and value == nil then
          local item = S.itemInfo(row.link or row.id)
          if item and S.canDisenchantItem(nil, item) then value = S.disenchantValue(item) end
        end
        value = tonumber(value)
        if not value or (key ~= "vendor" and value <= 0)
          or (min and value < min * 100) or (max and value > max * 100) then
          match = false
        end
      end
    end
    if match then filtered[#filtered + 1] = row end
  end
  return filtered
end

local function splitChecked(rows)
  local left, right = {}, {}
  for i = 1, #rows do
    if rows[i].checked then
      right[#right + 1] = rows[i]
    else
      left[#left + 1] = rows[i]
    end
  end
  return left, right
end

local function sortValue(row, key)
  if key == "name" then return tostring(row.name or "") end
  if key == "count" then return tonumber(row.count) or 0 end
  if key == "vendor" then return tonumber(row.vendor) or 0 end
  if key == "ah" then return tonumber(row.ah) or 0 end
  if key == "de" then return tonumber(row.de) or 0 end
  if key == "buyPrice" then return tonumber(row.buyPrice) or 0 end
  return 0
end

local function categoryRank(name)
  local order = S.bagCategoryOrder and S.bagCategoryOrder() or {}
  for i = 1, #order do
    if order[i] == name then return i end
  end
  return #order + 1
end

local ICON_W = 32
local ACT_W = 64
local ROW_H = 32
local TRANSFER_GAP = 44

local function paneWidth(pane)
  local w = pane and pane.scroll and pane.scroll.GetWidth and pane.scroll:GetWidth()
  if type(w) ~= "number" or w < 160 then
    w = pane and pane.colHeader and pane.colHeader.GetWidth and pane.colHeader:GetWidth()
  end
  if type(w) ~= "number" or w < 160 then w = 420 end
  return w
end

local function colWidths(total)
  local cols = COLS[tab] or {}
  local fixed = ICON_W + ACT_W
  for i = 1, #cols do
    if cols[i].key ~= "name" and cols[i].key ~= "act" then
      fixed = fixed + (cols[i].width or 0)
    end
  end
  local nameW = math.max(64, total - fixed)
  local widths = {}
  for i = 1, #cols do
    if cols[i].key == "name" then
      widths[i] = nameW
    elseif cols[i].key == "act" then
      widths[i] = ACT_W
    else
      widths[i] = cols[i].width
    end
  end
  return widths
end

local function sortRows(rows)
  if not sortKey or sortKey == "act" then return rows end
  table.sort(rows, function(a, b)
    local av, bv = sortValue(a, sortKey), sortValue(b, sortKey)
    if sortKey ~= "name" and sortKey ~= "rule" then
      if (av > 0) ~= (bv > 0) then return av > 0 end
    end
    if av ~= bv then
      if sortDesc then return av > bv end
      return av < bv
    end
    return tostring(a.name or "") < tostring(b.name or "")
  end)
  return rows
end

local function groupRows(leftRows, rightRows)
  local buckets = { left = {}, right = {} }
  local order = {}
  local function collect(rows, side)
    for i = 1, #rows do
      local row = rows[i]
      local cat = row.category or "其它"
      if not buckets.left[cat] and not buckets.right[cat] then
        order[#order + 1] = cat
      end
      buckets[side][cat] = buckets[side][cat] or {}
      buckets[side][cat][#buckets[side][cat] + 1] = row
    end
  end
  collect(leftRows, "left")
  collect(rightRows, "right")
  table.sort(order, function(a, b)
    local ar, br = categoryRank(a), categoryRank(b)
    if ar ~= br then return ar < br end
    return a < b
  end)
  local leftOut, rightOut = {}, {}
  for i = 1, #order do
    local cat = order[i]
    local leftList = buckets.left[cat] or {}
    local rightList = buckets.right[cat] or {}
    local lists = { leftList, rightList }
    for j = 1, #lists do
      local list = lists[j]
      if sortKey and sortKey ~= "act" then
        sortRows(list)
      else
        table.sort(list, function(a, b)
          return tostring(a.name or "") < tostring(b.name or "")
        end)
      end
    end
    local key = tab .. ":" .. cat
    local isCollapsed = collapsed[key] and true or false
    leftOut[#leftOut + 1] = { header = true, name = cat, count = #leftList, collapsed = isCollapsed }
    rightOut[#rightOut + 1] = { header = true, name = cat, count = #rightList, collapsed = isCollapsed }
    if not isCollapsed then
      local rowCount = math.max(#leftList, #rightList)
      for j = 1, rowCount do
        leftOut[#leftOut + 1] = leftList[j] or { spacer = true }
        rightOut[#rightOut + 1] = rightList[j] or { spacer = true }
      end
    end
  end
  return leftOut, rightOut
end

local function emptyText()
  if tab == "sell" then
    return sellIgnoreView and "忽略列表为空" or "背包里没有可出售的物品"
  end
  if tab == "de" then
    local why = WGA.BagDisenchantReason and WGA.BagDisenchantReason()
    if why and why:find("附魔", 1, true) then return why end
    return "背包里没有可分解的装备"
  end
  if tab == "discard" then
    if discardIgnoreView then return "忽略列表为空" end
    return "背包里没有可丢弃的物品"
  end
  if tab == "buy" then
    return "购买清单为空。打开商人后自动显示货物。"
  end
  return "没有物品"
end

local function hintText()
  if tab == "sell" then
    if sellIgnoreView then return "忽略的物品不会标记、自动归类或自动出售；点击「恢复」可移出忽略列表。" end
    return "可选择灰色垃圾，开启自动出售后打开商人时出售已选物品。"
  end
  if tab == "de" then
    return WGA.BagDisenchantReason() or "点击物品调整选择；也可点该行后分解单件。"
  end
  if tab == "discard" then
    if discardIgnoreView then return "忽略列表中的物品不会出现在丢弃候选中；点击「恢复」可移出忽略列表。" end
    return "点击物品调整选择；点击按钮立即丢弃一组已选物品，游戏可能要求额外确认。"
  end
  if tab == "buy" then
    return "预置当前职业常用补给；购买时只处理当前商人有售的物品。"
  end
  return ""
end

local function actionLabel()
  if tab == "sell" then return "恢复" end
  if tab == "de" then return "分解" end
  if tab == "discard" then return discardIgnoreView and "恢复" or "忽略" end
  return "购买"
end

local function mainLabel()
  if tab == "sell" then return "出售已选" end
  if tab == "de" then
    local nextItem = WGA.BagDisenchantNext and select(1, WGA.BagDisenchantNext())
    if nextItem then return "分解下一件" end
    return "分解已选"
  end
  if tab == "discard" then
    if WGA.BagDiscardBusy and WGA.BagDiscardBusy() then return "丢弃处理中" end
    return "丢弃"
  end
  return "购买已选"
end

local function layoutHeaders(pane)
  if not pane then return end
  local cols = COLS[tab]
  if not cols then return end
  local headers = pane.headers
  for _, h in ipairs(headers) do h:Hide() end
  local total = paneWidth(pane)
  local widths = colWidths(total)
  local x = ICON_W
  for i = 1, #cols do
    local col = cols[i]
    local h = headers[i]
    if not h then
      h = makeHeader(pane.colHeader, col.title, col.width)
      headers[i] = h
    end
    local w = widths[i]
    h:SetWidth(w)
    h:ClearAllPoints()
    h:SetPoint("LEFT", pane.colHeader, "LEFT", x, 0)
    local title = col.title
    if sortKey == col.key and col.key ~= "act" then
      title = title .. (sortDesc and " ▼" or " ▲")
    end
    h.label:ClearAllPoints()
    if col.key == "name" then
      h.label:SetJustifyH("LEFT")
      h.label:SetPoint("LEFT", 0, 0)
      h.label:SetPoint("RIGHT", -4, 0)
    elseif col.key == "act" then
      h.label:SetJustifyH("CENTER")
      h.label:SetPoint("LEFT", 4, 0)
      h.label:SetPoint("RIGHT", -4, 0)
    else
      h.label:SetJustifyH("RIGHT")
      h.label:SetPoint("LEFT", 4, 0)
      h.label:SetPoint("RIGHT", -4, 0)
    end
    h.label:SetText(title)
    h.colKey = col.key
    h:SetScript("OnClick", function(self)
      if not self.colKey or self.colKey == "act" or self.colKey == "" then return end
      if sortKey == self.colKey then
        sortDesc = not sortDesc
      else
        sortKey = self.colKey
        sortDesc = (self.colKey ~= "name" and self.colKey ~= "rule")
      end
      saveSort()
      WGA.RefreshBagList()
    end)
    if col.title ~= "" then h:Show() else h:Hide() end
    x = x + w
  end
end

local function cellText(row, key)
  if key == "name" then return row.link or row.name or "?" end
  if key == "count" then return tostring(row.count or 1) end
  if key == "vendor" then
    if tab == "buy" then return "—" end
    if tab == "sell" and not sellIgnoreView then
      return S.priceText(row.vendorUnit) .. " × " .. tostring(row.count or 1)
    end
    return S.priceText(row.vendor)
  end
  if key == "ah" then return S.priceText(row.ah) end
  if key == "de" then
    if row.de then return S.moneyText(row.de) end
    return "—"
  end
  if key == "buyPrice" then
    if row.buyPrice then return S.moneyText(row.buyPrice) end
    return "—"
  end
  return ""
end

local function onRowAction(row)
  if not row then return end
  if tab == "sell" then
    if sellIgnoreView then
      WGA.BagSellRestoreIgnore(row.id)
    end
  elseif tab == "de" then
    WGA.BagDisenchantSetOne(row.bag, row.slot, row.id)
    say("已选中 " .. tostring(row.name or "装备") .. "，请点「分解下一件」")
    WGA.RefreshBagList()
  elseif tab == "discard" then
    if discardIgnoreView then
      WGA.BagDiscardRestoreIgnore(row.id)
    else
      WGA.BagDiscardIgnore(row.id, row.name, row.category)
    end
  elseif tab == "buy" then
    WGA.BagBuyOne(row.id)
  end
end

local function toggleSelection(row, on)
  if not row then return end
  if inIgnoreView() then return end
  if tab == "sell" and row.autoGray and not on then
    say("灰色垃圾自动选择已开启；可关闭选项或将物品加入忽略列表")
    return
  end
  if tab == "buy" then
    WGA.BagBuySetChecked(row.id, on)
  else
    local kind = tab == "de" and "de" or tab
    S.setChecked(kind, row.id, on)
  end
  WGA.RefreshBagList()
end

local function setAllSelected(on)
  if inIgnoreView() then return end
  local rows = filterRows(rowsForTab())
  local autoGray
  for i = 1, #rows do
    local row = rows[i]
    if tab == "sell" and row.autoGray then autoGray = true end
    if tab == "buy" then
      WGA.BagBuySetChecked(row.id, on)
    elseif not (tab == "sell" and row.autoGray and on) then
      local kind = tab == "de" and "de" or tab
      S.setChecked(kind, row.id, on)
    end
  end
  if autoGray and not on then say("灰色垃圾仍会保持选中；可关闭选项或将物品加入忽略列表") end
  WGA.RefreshBagList()
end

local function paintRows(pane, rows, selected)
  local child = pane.scroll.child
  local width = paneWidth(pane)
  child:SetWidth(width)
  for _, rowBtn in pairs(pane.rows) do
    if rowBtn.qty and rowBtn.qty.HasFocus and rowBtn.qty:HasFocus() then
      rowBtn.qty._repainting = true
      rowBtn.qty:ClearFocus()
      rowBtn.qty._repainting = nil
      say("列表已更新，未确认的购买数量没有保存")
    end
    rowBtn:Hide()
  end
  local cols = COLS[tab]
  local widths = colWidths(width)
  local y = 0
  for i, item in ipairs(rows) do
    local row = pane.rows[i]
    if item.spacer then
      y = y + ROW_H
    elseif item.header then
      if not row then
        row = CreateFrame("Button", nil, child)
        row:SetHeight(ROW_H)
        row.stripe = row:CreateTexture(nil, "BACKGROUND")
        row.stripe:SetAllPoints()
        row.stripe:SetColorTexture(1, 1, 1, 0.04)
        pane.rows[i] = row
      end
      if not row.fold then
        row.fold = row:CreateTexture(nil, "ARTWORK")
        row.fold:SetSize(14, 14)
        row.fold:SetPoint("LEFT", 8, 0)
      end
      if not row.headerText then
        row.headerText = uiText(row, "heading", "", "text")
        row.headerText:SetPoint("LEFT", row.fold, "RIGHT", 8, 0)
      end
      if row.check then row.check:Hide() end
      if row.icon then row.icon:Hide() end
      if row.act then row.act:Hide() end
      if row.ignore then row.ignore:Hide() end
      if row.minus then row.minus:Hide() end
      if row.plus then row.plus:Hide() end
      if row.qty then
        local qtyFrame = row.qty._paper or row.qty
        qtyFrame:Hide()
      end
      if row.cells then
        for c = 1, #row.cells do
          if row.cells[c] then row.cells[c]:Hide() end
        end
      end
      row.fold:SetTexture(item.collapsed and "Interface\\AddOns\\WGA\\Media\\chevron-right" or "Interface\\AddOns\\WGA\\Media\\chevron-down")
      local Theme = WGA.Theme
      if Theme and Theme.Color then
        local muted = Theme:Color("muted")
        if muted and row.fold.SetVertexColor then
          row.fold:SetVertexColor(muted[1], muted[2], muted[3], 1)
        end
      end
      row.fold:Show()
      row.headerText:SetText((item.name or "") .. "  " .. tostring(item.count or 0))
      if Theme and Theme.ApplyText then Theme:ApplyText(row.headerText, "text") end
      row.headerText:Show()
      row._group = item.name
      row:SetScript("OnClick", function(self)
        if not self._group then return end
        local key = tab .. ":" .. self._group
        collapsed[key] = not collapsed[key]
        WGA.RefreshBagList()
      end)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -y)
      row:SetWidth(width)
      row:Show()
      y = y + ROW_H
    else
    if not row then
      row = CreateFrame("Button", nil, child)
      row:SetHeight(ROW_H)
      row.stripe = row:CreateTexture(nil, "BACKGROUND")
      row.stripe:SetAllPoints()
      row.stripe:SetColorTexture(1, 1, 1, 0.04)
      pane.rows[i] = row
    end
    if row.headerText then row.headerText:Hide() end
    if row.fold then row.fold:Hide() end
    row._group = nil
    if row.check then row.check:Hide() end
    if not row.icon then
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(22, 22)
      row.icon:SetPoint("LEFT", 5, 0)
      row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      row.cells = {}
      row.act = CreateFrame("Button", nil, row)
      row.act:SetSize(56, 24)
      row.act:SetPoint("RIGHT", -4, 0)
      row.act.label = row.act:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      row.act.label:SetPoint("CENTER")
      row.ignore = CreateFrame("Button", nil, row)
      row.ignore:SetSize(44, 24)
      row.ignore:SetPoint("RIGHT", -4, 0)
      row.ignore.label = row.ignore:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      row.ignore.label:SetPoint("CENTER")
      row.ignore.label:SetText("忽略")
      row.minus = CreateFrame("Button", nil, row)
      row.minus:SetSize(16, 16)
      row.minus:SetNormalFontObject("GameFontNormalSmall")
      row.minus:SetText("-")
      row.plus = CreateFrame("Button", nil, row)
      row.plus:SetSize(16, 16)
      row.plus:SetNormalFontObject("GameFontNormalSmall")
      row.plus:SetText("+")
      row:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
      row:SetScript("OnEnter", function(self)
        if not self._item or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self._item.link then
          pcall(GameTooltip.SetHyperlink, GameTooltip, self._item.link)
        elseif self._item.id and GameTooltip.SetItemByID then
          pcall(GameTooltip.SetItemByID, GameTooltip, self._item.id)
        else
          GameTooltip:SetText(self._item.name or "")
        end
        if self._item.upgrade then
          GameTooltip:AddLine("可提升装备，默认不进入一键队列", 1, 0.82, 0.2)
        end
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
    end
    row.icon:Show()
    if tab == "sell" and not sellIgnoreView then row.act:Hide() else row.act:Show() end
    row.act:SetWidth(tab == "sell" and 44 or 56)
    if tab == "sell" and not sellIgnoreView then row.ignore:Show() else row.ignore:Hide() end
    if row.qty then
      local qtyFrame = row.qty._paper or row.qty
      qtyFrame:Hide()
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    row:SetWidth(width)
    row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row._item = item
    row:SetScript("OnClick", function(self)
      if self._item then
        toggleSelection(self._item, not self._item.checked)
      end
    end)
    local x = ICON_W
    for c = 1, #cols do
      local col = cols[c]
      if col.key ~= "act" then
        local fs = row.cells[c]
        if not fs then
          fs = uiText(row, "body", "", "text")
          if fs.SetWordWrap then fs:SetWordWrap(false) end
          row.cells[c] = fs
        end
        local w = widths[c]
        fs:SetJustifyH(col.key == "name" and "LEFT" or "RIGHT")
        fs:ClearAllPoints()
        if col.key == "name" then
          fs:SetPoint("LEFT", x, 0)
          fs:SetWidth(w - 4)
        else
          fs:SetPoint("RIGHT", row, "LEFT", x + w - 4, 0)
          fs:SetWidth(w - 6)
        end
        if tab == "buy" and col.key == "count" then
          fs:Hide()
          if not row.qty then
            row.qty = WGA.Widgets:Input(row, 60, 22)
            row.qty:SetNumeric(true)
            row.qty:SetMaxLetters(8)
            row.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
            row.qty:SetScript("OnEscapePressed", function(self)
              self._cancelled = true
              self:ClearFocus()
            end)
            row.qty:SetScript("OnEditFocusLost", function(self)
              if self._repainting then return end
              if self._cancelled then
                self._cancelled = nil
                self:SetText(tostring(self._value))
                return
              end
              local text = self:GetText() or ""
              local value = tonumber(text)
              if not text:match("^%d+$") or not value or value < 1 then
                say("购买数量必须是大于零的整数")
                self:SetText(tostring(self._value))
              elseif value ~= self._value then
                WGA.BagBuySetQty(self._itemId, value)
              else
                self:SetText(tostring(self._value))
              end
            end)
          end
          row.qty._itemId, row.qty._value = item.id, item.count or 1
          row.qty:SetText(tostring(row.qty._value))
          row.qty:ClearAllPoints()
          row.qty:SetPoint("LEFT", row, "LEFT", x + 20, 0)
          local qtyFrame = row.qty._paper or row.qty
          qtyFrame:Show()
          row.minus:ClearAllPoints()
          row.minus:SetPoint("LEFT", row, "LEFT", x, 0)
          row.plus:ClearAllPoints()
          row.plus:SetPoint("LEFT", row, "LEFT", x + 82, 0)
        else
          fs:SetText(cellText(item, col.key))
          fs:Show()
        end
        x = x + w
      end
    end
    for c = #cols + 1, #row.cells do
      if row.cells[c] then row.cells[c]:Hide() end
    end
    row.act.label:SetText(tab == "buy" and S.merchantOpen() and not item.onMerchant and "未售" or actionLabel())
    row.act:SetScript("OnClick", function()
      onRowAction(item)
    end)
    row.ignore:SetScript("OnClick", function()
      WGA.BagSellIgnore(item.id, item.name, item.category)
    end)
    if tab == "buy" then
      row.minus:Show()
      row.plus:Show()
      row.minus:SetScript("OnClick", function()
        if (item.count or 1) <= 1 then
          say("购买数量至少为 1")
        else
          WGA.BagBuySetQty(item.id, item.count - 1)
        end
      end)
      row.plus:SetScript("OnClick", function()
        WGA.BagBuySetQty(item.id, (item.count or 1) + 1)
      end)
    else
      row.minus:Hide()
      row.plus:Hide()
    end
    local Theme = WGA.Theme
    if Theme and Theme.Color then
      local c = Theme:Color(selected and "rowSelected" or ((i % 2 == 0) and "row" or "panelSoft"))
      if c then row.stripe:SetColorTexture(c[1], c[2], c[3], selected and 0.7 or 0.55) end
    else
      row.stripe:SetAlpha((i % 2 == 0) and 0.35 or 0.15)
    end
    row:Show()
    y = y + ROW_H
    end
  end
  child:SetHeight(math.max(40, y + 4))
  local n = 0
  for i = 1, #rows do
    if rows[i].header then n = n + (rows[i].count or 0) end
  end
  if pane.title then
    local title = (selected and "已选中" or "未选中")
    if inIgnoreView() then title = "忽略列表" end
    pane.title:SetText(title .. "  " .. tostring(n))
  end
  if pane.empty then
    if n == 0 and #rows == 0 then
      pane.empty:SetText(selected and "暂无已选物品" or "暂无未选物品")
      pane.empty:Show()
    else
      pane.empty:Hide()
    end
  end
end

local function armDisenchant()
  local btn = view and view.deBtn
  if not btn then return end
  if inIgnoreView() then
    btn:Hide()
    view.mainBtn:Hide()
    return
  end
  if tab ~= "de" then
    btn:Hide()
    view.mainBtn:Show()
    return
  end
  view.mainBtn:Hide()
  btn:Show()
  if InCombatLockdown and InCombatLockdown() then
    btn:Disable()
    return
  end
  btn:Enable()
  local nextItem, reason = WGA.BagDisenchantNext()
  local spellId, spellName = WGA.BagDisenchantSpell()
  if nextItem then
    btn:SetAttribute("type", "spell")
    btn:SetAttribute("*type1", "spell")
    btn:SetAttribute("spell", spellName or spellId)
    btn:SetAttribute("*spell1", spellId or spellName)
    btn:SetAttribute("target-bag", nextItem.bag)
    btn:SetAttribute("*target-bag1", nextItem.bag)
    btn:SetAttribute("target-slot", nextItem.slot)
    btn:SetAttribute("*target-slot1", nextItem.slot)
    btn.label:SetText("分解下一件")
    btn:SetAlpha(1)
  else
    btn:SetAttribute("type", nil)
    btn:SetAttribute("*type1", nil)
    btn:SetAttribute("spell", nil)
    btn:SetAttribute("*spell1", nil)
    btn:SetAttribute("target-bag", nil)
    btn:SetAttribute("*target-bag1", nil)
    btn:SetAttribute("target-slot", nil)
    btn:SetAttribute("*target-slot1", nil)
    btn.label:SetText(reason or "分解已选")
    btn:SetAlpha(0.55)
  end
end

local function refreshDiscardLabels()
  local title = discardTitle()
  TABS[3].label = title
  if view and view.tabBar and view.tabBar.SetTabLabel then
    view.tabBar:SetTabLabel("discard", title)
  elseif view and view.tabs then
    for i = 1, #TABS do
      if TABS[i].id == "discard" and view.tabs[i] and view.tabs[i].label then
        view.tabs[i].label:SetText(title)
      end
    end
  end
  if entry and entry.discardBag and entry.discardBag.label then
    entry.discardBag.label:SetText(title)
  end
end

local function setIgnoreListLayout(shown)
  if not view or not view.leftPane or not view.rightPane then return end
  if shown then
    view.leftPane:ClearAllPoints()
    view.leftPane:SetPoint("TOPLEFT", view.listHost, "TOPLEFT", 0, 0)
    view.leftPane:SetPoint("BOTTOMRIGHT", view.listHost, "BOTTOMRIGHT", 0, 0)
    view.rightPane:Hide()
    view.moveToSelected:Hide()
    view.moveToUnselected:Hide()
    view.split:Hide()
  else
    view.leftPane:ClearAllPoints()
    view.leftPane:SetPoint("TOPLEFT", view.listHost, "TOPLEFT", 0, 0)
    view.leftPane:SetPoint("BOTTOMLEFT", view.listHost, "BOTTOMLEFT", 0, 0)
    view.leftPane:SetPoint("RIGHT", view.listHost, "CENTER", -TRANSFER_GAP / 2, 0)
    view.rightPane:ClearAllPoints()
    view.rightPane:SetPoint("TOPRIGHT", view.listHost, "TOPRIGHT", 0, 0)
    view.rightPane:SetPoint("BOTTOMRIGHT", view.listHost, "BOTTOMRIGHT", 0, 0)
    view.rightPane:SetPoint("LEFT", view.listHost, "CENTER", TRANSFER_GAP / 2, 0)
    view.rightPane:Show()
    view.moveToSelected:Show()
    view.moveToUnselected:Show()
    view.split:Show()
  end
end

local function makeTransferButton(parent, direction, tooltipText, onClick)
  local Widgets = WGA.Widgets
  local button
  if Widgets and Widgets.Button then
    button = Widgets:Button(parent, "", 28, 28)
  else
    button = CreateFrame("Button", nil, parent)
    button:SetSize(28, 28)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  end
  local arrow = button:CreateTexture(nil, "ARTWORK")
  arrow:SetSize(14, 14)
  arrow:SetPoint("CENTER")
  arrow:SetTexture("Interface\\AddOns\\WGA\\Media\\chevron-right")
  if direction == "left" and arrow.SetRotation then
    arrow:SetRotation(math.pi)
  end
  local Theme = WGA.Theme
  if Theme and Theme.Color then
    local muted = Theme:Color("muted")
    if muted then arrow:SetVertexColor(muted[1], muted[2], muted[3], 1) end
  end
  local function showTooltip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(tooltipText)
    GameTooltip:Show()
  end
  local function hideTooltip()
    if GameTooltip then GameTooltip:Hide() end
  end
  if button.HookScript then
    button:HookScript("OnEnter", showTooltip)
    button:HookScript("OnLeave", hideTooltip)
  else
    button:SetScript("OnEnter", showTooltip)
    button:SetScript("OnLeave", hideTooltip)
  end
  button:SetScript("OnClick", onClick)
  return button
end

local function paintFilters()
  local show = not inIgnoreView()
  local bar = view.filterBar
  view.hint:ClearAllPoints()
  local y = -(view.headerHeight + view.gap + (show and 34 or 0))
  view.hint:SetPoint("TOPLEFT", view.filterInset + (show and tab == "sell" and 220 or 0), y)
  view.hint:SetPoint("TOPRIGHT", -view.filterInset, y)
  if not show then
    bar:Hide()
    view.hint:SetText(hintText())
    return
  end
  bar:Show()
  if tab == "sell" then
    bar.sellWorth:SetChecked(filterPrefs().sellWorth == true)
    bar.sellWorth:Show()
  else
    bar.sellWorth:Hide()
  end
  if tab == "sell" then
    view.hint:SetText("装备方案及角色消耗品同 ID 物品受保护；筛选仅影响显示。")
  elseif tab == "buy" then
    view.hint:SetText("商人货物自动显示；数量按出售组数向上取整。筛选仅影响显示。")
  else
    view.hint:SetText("筛选仅影响显示，操作包含隐藏的已选物品；价格单位为银，空值不限，无报价不匹配。")
  end
  local prefs = filterPrefs()
  bar.quality:SetValue(tonumber(prefs.quality) or "all")
  if not (bar.search.HasFocus and bar.search:HasFocus()) then
    bar.search:SetText(type(prefs.search) == "string" and prefs.search or "")
  end
  bar.vendor.label:SetText(tab == "buy" and "买入价" or "卖店价")
  local enchanting = S.hasEnchanting()
  if enchanting then bar.de:Show() else bar.de:Hide() end
  for _, key in ipairs({ "vendor", "ah", "de" }) do
    local group = bar[key]
    for _, bound in ipairs({ "Min", "Max" }) do
      local box = group[bound]
      if not (box.HasFocus and box:HasFocus()) then
        local value = prefs[key .. bound]
        box:SetText(value and tostring(value) or "")
      end
    end
  end
end

local function refreshFooter()
  if not view then return end
  paintFilters()
  view.mainBtn.label:SetText(mainLabel())
  if tab == "discard" or tab == "sell" then
    if inIgnoreView() then
      view.mainBtn:Hide()
      view.ignoreListBtn.label:SetText(tab == "sell" and "返回出售列表" or "返回丢弃列表")
    else
      view.ignoreListBtn.label:SetText("忽略列表")
    end
    view.ignoreListBtn:Show()
  else
    if view.ignoreListBtn then view.ignoreListBtn:Hide() end
  end
  if tab == "sell" then
    view.grayCheck:SetChecked(WGA.MerchantOn("sell_gray"))
    view.grayCheck:Show()
    view.autoSellCheck:SetChecked(WGA.MerchantOn("auto_sell"))
    view.autoSellCheck:Show()
  else
    view.grayCheck:Hide()
    view.autoSellCheck:Hide()
  end
  if tab == "buy" then
    view.addBtn:Show()
    view.autoBuyCheck:SetChecked(WGA.MerchantOn("auto_buy"))
    view.autoBuyCheck:Show()
  else
    view.addBtn:Hide()
    view.autoBuyCheck:Hide()
  end
  armDisenchant()
end

function WGA.RefreshBagList()
  if not view or not view:IsShown() then return end
  if WGA.BagProcessingOn and not WGA.BagProcessingOn() and tab ~= "settings" then
    tab = "settings"
    listPrefs().tab = tab
    restoreSort(tab)
  end
  refreshDiscardLabels()
  if view.tabBar then
    view.tabBar:SetSelected(tab)
  else
    for i = 1, #TABS do
      local b = view.tabs[i]
      if b then
        if TABS[i].id == tab then
          b.label:SetTextColor(1, 0.82, 0.2)
        else
          b.label:SetTextColor(1, 1, 1)
        end
      end
    end
  end
  if tab == "settings" then
    view.filterBar:Hide()
    view.hint:Hide()
    view.listHost:Hide()
    view.mainBtn:Hide()
    if view.deBtn:IsShown() then view.deBtn:Hide() end
    view.ignoreListBtn:Hide()
    view.grayCheck:Hide()
    view.autoSellCheck:Hide()
    view.autoBuyCheck:Hide()
    view.addBtn:Hide()
    view.settingsCheck:SetChecked(WGA.BagProcessingOn())
    view.settingsHost:Show()
    return
  end
  view.settingsHost:Hide()
  view.hint:Show()
  view.listHost:Show()
  setIgnoreListLayout(inIgnoreView())
  local leftRows, rightRows
  local unfilteredCount = 0
  if inIgnoreView() then
    leftRows = rowsForTab()
    rightRows = {}
  else
    local allRows = rowsForTab()
    unfilteredCount = #allRows
    leftRows, rightRows = splitChecked(filterRows(allRows))
  end
  local leftDisplay, rightDisplay = groupRows(leftRows, rightRows)
  layoutHeaders(view.leftPane)
  layoutHeaders(view.rightPane)
  paintRows(view.leftPane, leftDisplay, false)
  paintRows(view.rightPane, rightDisplay, true)
  if #leftRows == 0 and view.leftPane.empty then
    local text = (#rightRows == 0) and emptyText() or "没有未选中的物品"
    if #rightRows == 0 and unfilteredCount > 0 then text = "没有符合筛选条件的物品，请点击上方「重置」" end
    view.leftPane.empty:SetText(text)
  end
  if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  refreshFooter()
end

local syncWait
local function scheduleSync()
  if syncWait then return end
  syncWait = true
  local function go()
    syncWait = false
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.15, go)
  else
    go()
  end
end

local function scheduleRefresh()
  if refreshWait then return end
  refreshWait = true
  local function go()
    refreshWait = false
    if WGA.BagSellListOnBag then WGA.BagSellListOnBag() end
    if WGA.BagBuyOnBag then WGA.BagBuyOnBag() end
    WGA.RefreshBagList()
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.05, go)
  else
    go()
  end
end

local function ensureView()
  if view then return view end
  local Widgets = WGA.Widgets
  local Theme = WGA.Theme
  local sizes = Theme and Theme.sizes or nil
  local inset = sizes and sizes.inset or 16
  local headerH = sizes and sizes.headerHeight or 56
  local footerH = sizes and sizes.footerHeight or 40
  local f
  if Widgets and Widgets.Shell then
    f = Widgets:Shell("WGABagListFrame", UIParent)
    f.title:SetText("背包处理")
  else
    f = CreateFrame("Frame", "WGABagListFrame", UIParent, "BackdropTemplate")
    f:SetSize(sizes and sizes.frameWidth or 1080, sizes and sizes.frameHeight or 760)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if f.SetBackdrop then
      f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
      })
      f:SetBackdropColor(0.06, 0.07, 0.09, 0.96)
      f:SetBackdropBorderColor(0.35, 0.32, 0.22, 1)
    end
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", inset, -16)
    title:SetText("背包处理")
    f.title = title
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function()
      f:Hide()
    end)
  end
  f:SetClampedToScreen(true)
  f:Hide()

  f.tabs = {}
  local clearFilterFocus
  local function selectTab(id)
    if not isTab(id) then return end
    if id == "settings" and not canOpenSettings() then
      if f.tabBar then f.tabBar:SetSelected(tab) end
      return
    end
    if id ~= "settings" and WGA.BagProcessingOn and not WGA.BagProcessingOn() then
      say("背包处理已关闭，请先在设置中开启")
      if f.tabBar then f.tabBar:SetSelected(tab) end
      return
    end
    if tab == id then
      WGA.RefreshBagList()
      return
    end
    if clearFilterFocus then clearFilterFocus() end
    tab = id
    restoreSort(tab)
    listPrefs().tab = tab
    if tab ~= "de" and WGA.BagDisenchantClearOne then WGA.BagDisenchantClearOne() end
    WGA.RefreshBagList()
  end
  local tabParent = f.header or f
  if Widgets and Widgets.TabBar then
    local bar = Widgets:TabBar(tabParent, TABS)
    if f.title then
      bar:SetPoint("LEFT", f.title, "RIGHT", 16, 0)
    else
      bar:SetPoint("TOPLEFT", inset, -headerH)
    end
    bar:SetHeight(40)
    if f.header then
      bar:SetFrameLevel((f.header:GetFrameLevel() or 1) + 6)
    end
    bar:OnChange(selectTab)
    f.tabBar = bar
  else
    local prev
    for i = 1, #TABS do
      local spec = TABS[i]
      local b = CreateFrame("Button", nil, f)
      b:SetSize(88, 24)
      if prev then
        b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
      else
        b:SetPoint("TOPLEFT", inset, -(headerH + 8))
      end
      b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      b.label:SetPoint("CENTER")
      b.label:SetText(spec.label)
      b:SetScript("OnClick", function()
        selectTab(spec.id)
      end)
      f.tabs[i] = b
      prev = b
    end
  end

  local gap = (sizes and sizes.gap) or 8
  f.headerHeight, f.gap, f.filterInset = headerH, gap, inset
  local filterBar = CreateFrame("Frame", nil, f)
  filterBar:SetPoint("TOPLEFT", inset, -(headerH + gap))
  filterBar:SetPoint("TOPRIGHT", -inset, -(headerH + gap))
  filterBar:SetHeight(26)
  f.filterBar = filterBar
  local qualityLabel = uiText(filterBar, "small", "品质", "muted")
  qualityLabel:SetPoint("LEFT", 0, 0)
  local quality = Widgets:Dropdown(filterBar, 90, 22)
  quality:SetPoint("LEFT", 38, 0)
  quality:SetOptions({
    { id = "all", label = "全部" },
    { id = 0, label = "粗糙" },
    { id = 1, label = "普通" },
    { id = 2, label = "优秀" },
    { id = 3, label = "精良" },
    { id = 4, label = "史诗" },
    { id = 5, label = "传说" },
    { id = 6, label = "神器" },
    { id = 7, label = "传家宝" },
  })
  quality:SetOnChange(function(value)
    filterPrefs().quality = value == "all" and nil or tonumber(value)
    WGA.RefreshBagList()
  end)
  filterBar.quality = quality

  local function makePriceFilter(key, title, x)
    local group = CreateFrame("Frame", nil, filterBar)
    group:SetSize(200, 26)
    group:SetPoint("LEFT", x, 0)
    group.label = uiText(group, "small", title, "muted")
    group.label:SetPoint("LEFT", 0, 0)
    local function makeBound(bound, offset)
      local box = Widgets:Input(group, 42, 20)
      box:SetPoint("LEFT", offset, 0)
      box:SetMaxLetters(10)
      box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
      box:SetScript("OnEditFocusLost", function(self)
        local prefs = filterPrefs()
        local field = key .. bound
        local text = (self:GetText() or ""):match("^%s*(.-)%s*$")
        local value = text ~= "" and tonumber(text) or nil
        local other = tonumber(prefs[key .. (bound == "Min" and "Max" or "Min")])
        if (text ~= "" and (not value or value < 0 or value == math.huge))
          or (value and other and ((bound == "Min" and value > other) or (bound == "Max" and value < other))) then
          say("价格范围无效，请输入非负数字，且最低价不能高于最高价")
          local previous = prefs[field]
          self:SetText(previous and tostring(previous) or "")
          return
        end
        prefs[field] = value
        WGA.RefreshBagList()
      end)
      group[bound] = box
    end
    makeBound("Min", 54)
    local dash = uiText(group, "small", "–", "muted")
    dash:SetPoint("LEFT", 102, 0)
    makeBound("Max", 114)
    local unit = uiText(group, "small", "银", "muted")
    unit:SetPoint("LEFT", 164, 0)
    filterBar[key] = group
  end
  makePriceFilter("vendor", "卖店价", 140)
  makePriceFilter("ah", "拍卖价", 340)
  makePriceFilter("de", "分解价", 540)
  clearFilterFocus = function()
    if filterBar.search.HasFocus and filterBar.search:HasFocus() then filterBar.search:ClearFocus() end
    for _, key in ipairs({ "vendor", "ah", "de" }) do
      for _, bound in ipairs({ "Min", "Max" }) do
        local box = filterBar[key][bound]
        if box.HasFocus and box:HasFocus() then box:ClearFocus() end
      end
    end
  end
  local clear = Widgets:Button(filterBar, "重置", 58, 22)
  clear:SetPoint("LEFT", 744, 0)
  clear:SetScript("OnClick", function()
    clearFilterFocus()
    listPrefs().filters[tab] = {}
    WGA.RefreshBagList()
  end)
  local searchLabel = uiText(filterBar, "small", "搜索", "muted")
  searchLabel:SetPoint("LEFT", 814, 0)
  local search = Widgets:Input(filterBar, 160, 20)
  search:SetPoint("LEFT", 852, 0)
  search:SetMaxLetters(80)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  search:SetScript("OnTextChanged", function(self, userInput)
    if not userInput then return end
    filterPrefs().search = self:GetText()
    WGA.RefreshBagList()
  end)
  filterBar.search = search

  local sellWorth = Widgets:Check(filterBar, "卖店更划算")
  sellWorth:SetWidth(200)
  sellWorth:SetPoint("TOPLEFT", filterBar, "BOTTOMLEFT", 0, 0)
  sellWorth:SetOnClick(function(self)
    filterPrefs().sellWorth = self:GetChecked() and true or nil
    WGA.RefreshBagList()
  end)
  sellWorth.box:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("筛选卖店价不低于拍卖净收入的物品，估算扣除 5% 手续费和 5% 卖店价保管费。无拍卖价时仅包含灰色物品；排除可提升装备。")
    GameTooltip:Show()
  end)
  sellWorth.box:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  filterBar.sellWorth = sellWorth

  local hint = uiText(f, "small", "", "muted")
  hint:SetPoint("TOPLEFT", inset, -(headerH + gap + 34))
  hint:SetPoint("TOPRIGHT", -inset, -(headerH + gap + 34))
  hint:SetJustifyH("LEFT")
  f.hint = hint

  local btnH0 = (sizes and sizes.buttonHeight) or 32
  local listHost = CreateFrame("Frame", nil, f)
  listHost:SetPoint("TOPLEFT", inset, -(headerH + gap + 58))
  listHost:SetPoint("BOTTOMRIGHT", -inset, inset + btnH0 + gap)
  listHost:Show()
  f.listHost = listHost

  local settings = CreateFrame("Frame", nil, f)
  settings:SetPoint("TOPLEFT", inset, -(headerH + gap))
  settings:SetPoint("BOTTOMRIGHT", -inset, inset)
  local settingsTitle = uiText(settings, "heading", "背包处理设置", "text")
  settingsTitle:SetPoint("TOPLEFT", 0, 0)
  local settingsCheck = Widgets:Check(settings, "启用背包处理")
  settingsCheck:SetPoint("TOPLEFT", 0, -36)
  settingsCheck:SetOnClick(function(self)
    self:SetChecked(WGA.SetBagProcessing(self:GetChecked() and true or false))
  end)
  settings:Hide()
  f.settingsHost, f.settingsCheck = settings, settingsCheck

  local function makePane(parent, side, titleText)
    local pane = CreateFrame("Frame", nil, parent)
    pane.side = side
    pane.title = uiText(pane, "heading", titleText, "text")
    pane.title:SetPoint("TOPLEFT", 0, 0)
    pane.title:SetJustifyH("LEFT")
    local colHeader = CreateFrame("Frame", nil, pane)
    colHeader:SetPoint("TOPLEFT", 0, -26)
    colHeader:SetPoint("TOPRIGHT", -22, -26)
    colHeader:SetHeight(24)
    pane.colHeader = colHeader
    pane.headers = {}
    local scroll = CreateFrame("ScrollFrame", "WGABagListScroll" .. side, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -52)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll.child = child
    pane.scroll = scroll
    pane.rows = {}
    pane.empty = uiText(pane, "small", "", "muted")
    pane.empty:SetPoint("CENTER", scroll, "CENTER", 0, 0)
    pane.empty:Hide()
    return pane
  end

  local leftPane = makePane(listHost, "left", "未选中")
  leftPane:SetPoint("TOPLEFT", listHost, "TOPLEFT", 0, 0)
  leftPane:SetPoint("BOTTOMLEFT", listHost, "BOTTOMLEFT", 0, 0)
  leftPane:SetPoint("RIGHT", listHost, "CENTER", -TRANSFER_GAP / 2, 0)
  f.leftPane = leftPane

  local rightPane = makePane(listHost, "right", "已选中")
  rightPane:SetPoint("TOPRIGHT", listHost, "TOPRIGHT", 0, 0)
  rightPane:SetPoint("BOTTOMRIGHT", listHost, "BOTTOMRIGHT", 0, 0)
  rightPane:SetPoint("LEFT", listHost, "CENTER", TRANSFER_GAP / 2, 0)
  f.rightPane = rightPane

  local scrollSyncing = false
  local function syncVerticalScroll(source, target)
    if not source.HookScript then return end
    source:HookScript("OnVerticalScroll", function(_, offset)
      if scrollSyncing then return end
      scrollSyncing = true
      target:SetVerticalScroll(offset)
      scrollSyncing = false
    end)
  end
  syncVerticalScroll(leftPane.scroll, rightPane.scroll)
  syncVerticalScroll(rightPane.scroll, leftPane.scroll)

  local split = listHost:CreateTexture(nil, "ARTWORK")
  split:SetWidth(1)
  split:SetPoint("TOP", listHost, "TOP", 0, -4)
  split:SetPoint("BOTTOM", listHost, "BOTTOM", 0, 4)
  if Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(split, "border")
  else
    split:SetColorTexture(0.25, 0.28, 0.34, 1)
  end
  f.split = split
  f.moveToSelected = makeTransferButton(listHost, "right", "全部移到已选", function()
    setAllSelected(true)
  end)
  f.moveToSelected:SetPoint("CENTER", listHost, "CENTER", 0, 17)
  f.moveToUnselected = makeTransferButton(listHost, "left", "全部移到未选", function()
    setAllSelected(false)
  end)
  f.moveToUnselected:SetPoint("CENTER", listHost, "CENTER", 0, -17)

  local btnH = (sizes and sizes.buttonHeight) or 32
  local main
  if Widgets and Widgets.Button then
    main = Widgets:Button(f, "出售已选", 140, btnH)
  else
    main = CreateFrame("Button", nil, f)
    main:SetSize(140, btnH)
    main.label = uiText(main, "body", "出售已选", "text")
    main.label:SetPoint("CENTER")
  end
  main:SetPoint("BOTTOMRIGHT", -inset, inset)
  main:SetScript("OnClick", function()
    if tab == "sell" then
      WGA.BagSellChecked()
    elseif tab == "discard" then
      WGA.BagDiscardChecked()
    elseif tab == "buy" then
      WGA.BagBuyChecked()
    end
  end)
  f.mainBtn = main

  local deBtn = CreateFrame("Button", "WGABagDisenchantButton", f, "SecureActionButtonTemplate")
  deBtn:SetSize(140, btnH)
  deBtn:SetPoint("BOTTOMRIGHT", -inset, inset)
  deBtn:RegisterForClicks("AnyUp", "AnyDown")
  deBtn:SetAttribute("useOnKeyDown", false)
  deBtn.label = uiText(deBtn, "body", "分解下一件", "text")
  deBtn.label:SetPoint("CENTER")
  deBtn.label:SetText("分解下一件")
  deBtn:SetScript("PreClick", function()
    if not InCombatLockdown or not InCombatLockdown() then
      armDisenchant()
    end
  end)
  deBtn:SetScript("PostClick", function()
    if WGA.BagDisenchantClearOne then WGA.BagDisenchantClearOne() end
    if C_Timer and C_Timer.After then
      C_Timer.After(0.3, function()
        WGA.RefreshBagList()
      end)
    else
      WGA.RefreshBagList()
    end
  end)
  deBtn:Hide()
  f.deBtn = deBtn

  local ignoreListBtn
  if Widgets and Widgets.Button then
    ignoreListBtn = Widgets:Button(f, "忽略列表", 112, btnH)
  else
    ignoreListBtn = CreateFrame("Button", nil, f)
    ignoreListBtn:SetSize(112, btnH)
    ignoreListBtn.label = uiText(ignoreListBtn, "body", "忽略列表", "text")
    ignoreListBtn.label:SetPoint("CENTER")
  end
  ignoreListBtn:SetPoint("BOTTOMLEFT", inset, inset)
  ignoreListBtn:SetScript("OnClick", function()
    clearFilterFocus()
    if tab == "sell" then sellIgnoreView = not sellIgnoreView
    elseif tab == "discard" then discardIgnoreView = not discardIgnoreView end
    view.leftPane.scroll:SetVerticalScroll(0)
    view.rightPane.scroll:SetVerticalScroll(0)
    WGA.RefreshBagList()
  end)
  f.ignoreListBtn = ignoreListBtn

  local grayCheck = Widgets:Check(f, "自动出售灰色垃圾")
  grayCheck:SetWidth(180)
  grayCheck:SetPoint("LEFT", ignoreListBtn, "RIGHT", 12, 0)
  grayCheck:SetOnClick(function(self)
    WGA.SetMerchant("sell_gray", self:GetChecked() and true or false)
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
    WGA.RefreshBagList()
  end)
  grayCheck.box:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("未忽略的灰色垃圾自动加入已选；自动出售由「自动出售」开关控制。")
    GameTooltip:Show()
  end)
  grayCheck.box:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  f.grayCheck = grayCheck

  local autoSellCheck = Widgets:Check(f, "自动出售")
  autoSellCheck:SetWidth(110)
  autoSellCheck:SetPoint("RIGHT", main, "LEFT", -12, 0)
  autoSellCheck:SetOnClick(function(self)
    WGA.SetMerchant("auto_sell", self:GetChecked() and true or false)
    WGA.RefreshBagList()
  end)
  autoSellCheck.box:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("打开商人时自动出售已选物品；开启后需重新打开商人。关闭时可点击按钮出售。")
    GameTooltip:Show()
  end)
  autoSellCheck.box:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  f.autoSellCheck = autoSellCheck

  local autoBuyCheck = Widgets:Check(f, "自动购买")
  autoBuyCheck:SetWidth(110)
  autoBuyCheck:SetPoint("RIGHT", main, "LEFT", -12, 0)
  autoBuyCheck:SetOnClick(function(self)
    WGA.SetMerchant("auto_buy", self:GetChecked() and true or false)
    WGA.RefreshBagList()
  end)
  autoBuyCheck.box:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("每次打开商人都会购买已选物品设置的数量；开启后需重新打开商人。")
    GameTooltip:Show()
  end)
  autoBuyCheck.box:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  f.autoBuyCheck = autoBuyCheck

  local addBtn
  if Widgets and Widgets.Button then
    addBtn = Widgets:Button(f, "加入商人货物", 140, btnH)
  else
    addBtn = CreateFrame("Button", nil, f)
    addBtn:SetSize(140, btnH)
    addBtn.label = uiText(addBtn, "body", "加入商人货物", "text")
    addBtn.label:SetPoint("CENTER")
  end
  addBtn:SetPoint("BOTTOMLEFT", inset, inset)
  addBtn:SetScript("OnClick", function()
    WGA.BagBuyAddFromMerchant()
  end)
  f.addBtn = addBtn

  view = f
  listHost:SetScript("OnSizeChanged", function()
    if view and view:IsShown() then
      WGA.RefreshBagList()
    end
  end)
  return f
end

function WGA.ShowBagList(which)
  if which == "settings" and not canOpenSettings() then return end
  if which ~= "settings" and WGA.BagProcessingOn and not WGA.BagProcessingOn() then
    say("背包处理已关闭，可在背包旁的设置或主界面设置中重新开启")
    return
  end
  restorePrefs()
  if isTab(which) then
    if tab ~= which and which ~= "de" and WGA.BagDisenchantClearOne then WGA.BagDisenchantClearOne() end
    tab = which
  end
  restoreSort(tab)
  listPrefs().tab = tab
  local f = ensureView()
  f:Show()
  WGA.RefreshBagList()
end

function WGA.HideBagList(keepSettings)
  if view and not (keepSettings and tab == "settings") then view:Hide() end
end

function WGA.ToggleBagList(which)
  local f = ensureView()
  if f:IsShown() and (not which or which == tab) then
    f:Hide()
    return
  end
  WGA.ShowBagList(which)
end

local function frameOpen(frame)
  if not frame or not frame.IsShown then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  if not ok then return false end
  if S.secret and S.secret(shown) then return true end
  return shown and true or false
end

local function bagsShown()
  if Baganator then
    local skins = { "", "blizzard", "dark", "1", "2" }
    for s = 1, #skins do
      local frame = _G["Baganator_CategoryViewBackpackViewFrame" .. skins[s]]
      if frameOpen(frame) then return true, frame end
    end
    for s = 1, #skins do
      local frame = _G["Baganator_SingleViewBackpackViewFrame" .. skins[s]]
      if frameOpen(frame) then return true, frame end
    end
  end
  for i = 1, 13 do
    local cf = _G["ContainerFrame" .. i]
    if frameOpen(cf) then return true, cf end
  end
  return false
end

local function makeEntryButton(parent, text, which)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(52, 22)
  btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  btn.label:SetPoint("CENTER")
  btn.label:SetText(text)
  btn:SetScript("OnClick", function()
    if which then WGA.ShowBagList(which) end
  end)
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.55)
  return btn
end

local function ensureEntry()
  if entry then return entry end
  entry = {}
  local function styleBagButton(btn)
    btn:SetSize(92, 28)
    btn.label:SetFontObject("GameFontNormal")
  end
  local merchant = MerchantFrame or UIParent
  entry.sell = makeEntryButton(merchant, "出售", "sell")
  entry.buy = makeEntryButton(merchant, "购买", "buy")
  styleBagButton(entry.sell)
  styleBagButton(entry.buy)
  entry.sell:SetPoint("TOPLEFT", merchant, "TOPRIGHT", 4, -28)
  entry.buy:SetPoint("TOPLEFT", entry.sell, "BOTTOMLEFT", 0, -4)
  entry.sell:Hide()
  entry.buy:Hide()

  entry.bar = CreateFrame("Frame", "WGABagActionBar", UIParent, "BackdropTemplate")
  entry.bar:SetSize(108, 194)
  if entry.bar.SetBackdrop then
    entry.bar:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    entry.bar:SetBackdropColor(0.06, 0.07, 0.09, 0.92)
    entry.bar:SetBackdropBorderColor(0.35, 0.32, 0.22, 1)
  end
  entry.sellBag = makeEntryButton(entry.bar, "自动出售", "sell")
  entry.de = makeEntryButton(entry.bar, "一键分解", "de")
  entry.discardBag = makeEntryButton(entry.bar, discardTitle(), "discard")
  entry.buyBag = makeEntryButton(entry.bar, "自动购买", "buy")
  styleBagButton(entry.sellBag)
  styleBagButton(entry.de)
  styleBagButton(entry.discardBag)
  styleBagButton(entry.buyBag)
  entry.sellBag:SetPoint("TOP", 0, -10)
  entry.de:SetPoint("TOP", entry.sellBag, "BOTTOM", 0, -8)
  entry.discardBag:SetPoint("TOP", entry.de, "BOTTOM", 0, -8)
  entry.buyBag:SetPoint("TOP", entry.discardBag, "BOTTOM", 0, -8)
  entry.brand = makeEntryButton(entry.bar, "设置", "settings")
  styleBagButton(entry.brand)
  entry.brand:SetPoint("BOTTOM", 0, 8)
  entry.brand.label:ClearAllPoints()
  entry.brand.label:SetPoint("LEFT", 31, 0)
  local logo = entry.brand:CreateTexture(nil, "ARTWORK")
  logo:SetSize(20, 20)
  logo:SetPoint("LEFT", 6, 0)
  logo:SetTexture("Interface\\AddOns\\WGA\\Media\\logo")

  entry.bar.brand = entry.brand
  entry.bar:Hide()
  return entry
end

local function hideBagButtons(e)
  e.bar:Hide()
end

local function placeBagButtons()
  local e = ensureEntry()
  local shown, anchor = bagsShown()
  if not shown or not anchor then
    hideBagButtons(e)
    return
  end
  e.bar:SetParent(anchor)
  e.bar:ClearAllPoints()
  local lift = 8
  local name = ""
  if anchor.GetName then
    local okName, got = pcall(anchor.GetName, anchor)
    if okName and type(got) == "string" then name = got end
  end
  if name:find("Baganator", 1, true) then
    -- 钱币栏在背包最底下，分类内容在它上面；抬高一截后四个按钮才和底部分类对齐。
    lift = 36
    if anchor.CurrencyWidget and anchor.CurrencyWidget.GetExtraHeight then
      local okExtra, extra = pcall(anchor.CurrencyWidget.GetExtraHeight, anchor.CurrencyWidget)
      if okExtra and type(extra) == "number" and extra > 0 then
        lift = lift + extra
      end
    end
  end
  e.bar:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", -8, lift)
  e.bar:SetFrameLevel((anchor:GetFrameLevel() or 1) + 10)
  local enabled = WGA.BagProcessingOn()
  e.bar:SetHeight(enabled and 194 or 46)
  e.bar:Show()
  e.brand:Show()
  for _, button in ipairs({ e.sellBag, e.de, e.discardBag, e.buyBag }) do
    if enabled then button:Show() else button:Hide() end
  end
end

local function placeMerchantButtons()
  local e = ensureEntry()
  if WGA.BagProcessingOn() and S.merchantOpen() and MerchantFrame then
    e.sell:SetParent(MerchantFrame)
    e.buy:SetParent(MerchantFrame)
    e.sell:ClearAllPoints()
    e.buy:ClearAllPoints()
    e.sell:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, -28)
    e.buy:SetPoint("TOPLEFT", e.sell, "BOTTOMLEFT", 0, -4)
    e.sell:Show()
    e.buy:Show()
  else
    e.sell:Hide()
    e.buy:Hide()
  end
end

function WGA.RefreshBagListEntries()
  refreshDiscardLabels()
  placeMerchantButtons()
  placeBagButtons()
  if view and view:IsShown() then
    WGA.RefreshBagList()
  end
end

function WGA.InitBagList()
  if view and view._ready then return end
  S.ensureDB()
  ensureView()
  ensureEntry()
  view._ready = true
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  frame:RegisterEvent("MERCHANT_SHOW")
  frame:RegisterEvent("MERCHANT_UPDATE")
  frame:RegisterEvent("MERCHANT_CLOSED")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  frame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
  pcall(frame.RegisterEvent, frame, "BAG_OPEN")
  pcall(frame.RegisterEvent, frame, "BAG_CLOSED")
  frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "MERCHANT_CLOSED" then
      if WGA.BagSellListStop then WGA.BagSellListStop("商人已关闭，清单出售没有完成") end
      if WGA.BagBuyStop then WGA.BagBuyStop("商人已关闭，购买没有完成") end
    end
    if event == "BAG_UPDATE_DELAYED" and S.markBagsDirty then
      S.markBagsDirty()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
      if S.noteItemReady then S.noteItemReady(arg1) end
      if S.markScanDirty then S.markScanDirty() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" and S.markScanDirty then
      S.markScanDirty()
    end
    scheduleRefresh()
    WGA.RefreshBagListEntries()
    scheduleSync()
  end)
  if MerchantFrame and MerchantFrame.HookScript then
    pcall(MerchantFrame.HookScript, MerchantFrame, "OnShow", function()
      WGA.RefreshBagListEntries()
    end)
    pcall(MerchantFrame.HookScript, MerchantFrame, "OnHide", function()
      WGA.RefreshBagListEntries()
    end)
  end
  view._events = frame
  local hookedBags = {}
  local lastShown = false
  local lastAnchor
  local function onBagVisibility()
    WGA.RefreshBagListEntries()
    local shown = bagsShown()
    if shown and WGA.SyncBaganatorCategories then
      WGA.SyncBaganatorCategories()
    end
  end
  local function hookBagFrame(frame)
    if not frame or hookedBags[frame] or not frame.HookScript then return end
    hookedBags[frame] = true
    pcall(frame.HookScript, frame, "OnShow", onBagVisibility)
    pcall(frame.HookScript, frame, "OnHide", onBagVisibility)
  end
  local function hookKnownBags()
    if Baganator then
      local skins = { "", "blizzard", "dark", "1", "2" }
      for s = 1, #skins do
        hookBagFrame(_G["Baganator_CategoryViewBackpackViewFrame" .. skins[s]])
        hookBagFrame(_G["Baganator_SingleViewBackpackViewFrame" .. skins[s]])
      end
    end
    for i = 1, 13 do
      hookBagFrame(_G["ContainerFrame" .. i])
    end
  end
  -- Baganator 不一定触发 BAG_OPEN。这里只检查背包是否打开，不再每 0.25 秒重扫整包。
  local function watchBags()
    hookKnownBags()
    local shown, anchor = bagsShown()
    shown = shown and true or false
    if shown ~= lastShown or (shown and anchor ~= lastAnchor) then
      lastShown = shown
      lastAnchor = anchor
      onBagVisibility()
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(1, watchBags)
    end
  end
  watchBags()
end
