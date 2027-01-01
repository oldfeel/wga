--[[ 背包处理窗口：出售、分解、丢弃、购买、设置。列表样式对齐拍卖行装备表。 ]]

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
    { key = "vendor", title = "卖店价", width = 96 },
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
    { key = "count", title = "数量", width = 64 },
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
  if tab == "sell" then return WGA.BagSellRows and WGA.BagSellRows() or {} end
  if tab == "de" then return WGA.BagDisenchantRows and WGA.BagDisenchantRows() or {} end
  if tab == "discard" then
    if discardIgnoreView then return WGA.BagDiscardIgnoredRows and WGA.BagDiscardIgnoredRows() or {} end
    return WGA.BagDiscardRows and WGA.BagDiscardRows() or {}
  end
  if tab == "buy" then return WGA.BagBuyRows and WGA.BagBuyRows() or {} end
  return {}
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
  if key == "rule" then return tostring(row.rule or "") end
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
  if tab == "sell" then return "背包里没有可出售的物品" end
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
    if S.merchantOpen() then return "当前商人没有出售清单里的物品。可点「加入商人货物」。" end
    return "购买清单是空的。打开商人后可加入货物。"
  end
  return "没有物品"
end

local function hintText()
  if tab == "sell" then
    if not S.merchantOpen() then return "点击物品可移入或移出已选；出售需要打开商人。" end
    return "点击物品调整选择；已选物品可一键出售，也可点该行「出售」。"
  end
  if tab == "de" then
    return WGA.BagDisenchantReason() or "点击物品调整选择；也可点该行后分解单件。"
  end
  if tab == "discard" then
    if discardIgnoreView then return "忽略列表中的物品不会出现在丢弃候选中；点击「恢复」可移出忽略列表。" end
    if S.catFlag("discard_auto", false) then
      return "点击物品调整选择；自动丢弃会处理命中规则且不是提升装备的物品。高品质物品仍可能要确认。"
    end
    return "点击物品调整选择；规则命中只作提示。已选物品可一键丢弃，操作前会确认。高品质物品可能还要再确认一次。"
  end
  if tab == "buy" then
    if not S.merchantOpen() then return "打开商人后，只列出该商人正在出售的清单物品。" end
    return "点击物品调整选择；已选物品可一键购买。数量是想买到的件数。"
  end
  if tab == "settings" then
    return "自动出售、一键分解、" .. discardTitle() .. "、自动购买分别收哪些物品。改完立即作用到背包分类。"
  end
  return ""
end

local function actionLabel()
  if tab == "sell" then return "出售" end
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
    if WGA.BagDiscardNeedsClick and WGA.BagDiscardNeedsClick() then return "丢弃下一件" end
    return "丢弃已选"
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
  if key == "rule" then return row.rule ~= "" and row.rule or "—" end
  return ""
end

local function onRowAction(row)
  if not row then return end
  if tab == "sell" then
    WGA.BagSellOne(row.bag, row.slot)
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
  if tab == "discard" and discardIgnoreView then return end
  if tab == "buy" then
    WGA.BagBuySetChecked(row.id, on)
  else
    local kind = tab == "de" and "de" or tab
    S.setChecked(kind, row.id, on)
  end
  WGA.RefreshBagList()
end

local function setAllSelected(on)
  if tab == "discard" and discardIgnoreView then return end
  local rows = rowsForTab()
  for i = 1, #rows do
    local row = rows[i]
    if tab == "buy" then
      WGA.BagBuySetChecked(row.id, on)
    else
      local kind = tab == "de" and "de" or tab
      S.setChecked(kind, row.id, on)
    end
  end
  WGA.RefreshBagList()
end

local function paintRows(pane, rows, selected)
  local child = pane.scroll.child
  local width = paneWidth(pane)
  child:SetWidth(width)
  for _, rowBtn in pairs(pane.rows) do rowBtn:Hide() end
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
      if row.minus then row.minus:Hide() end
      if row.plus then row.plus:Hide() end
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
      row.minus = CreateFrame("Button", nil, row)
      row.minus:SetSize(16, 16)
      row.minus:SetPoint("RIGHT", row.act, "LEFT", -36, 0)
      row.minus:SetNormalFontObject("GameFontNormalSmall")
      row.minus:SetText("-")
      row.plus = CreateFrame("Button", nil, row)
      row.plus:SetSize(16, 16)
      row.plus:SetPoint("LEFT", row.minus, "RIGHT", 18, 0)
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
    row.act:Show()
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
        fs:SetText(cellText(item, col.key))
        fs:Show()
        x = x + w
      end
    end
    for c = #cols + 1, #row.cells do
      if row.cells[c] then row.cells[c]:Hide() end
    end
    row.act.label:SetText(actionLabel())
    row.act:SetScript("OnClick", function()
      onRowAction(item)
    end)
    if tab == "buy" then
      row.minus:Show()
      row.plus:Show()
      row.minus:SetScript("OnClick", function()
        WGA.BagBuySetQty(item.id, (item.count or 1) - 1)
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
    if tab == "discard" and discardIgnoreView then title = "忽略列表" end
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
  if tab == "discard" and discardIgnoreView then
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

local function paintSettings()
  if not view or not view.settingsHost then return end
  local host = view.settingsHost
  host.opt1:SetChecked(S.catFlag("sell_cat_marked", true) or S.catFlag("sell_cat_checked", true))
  host.opt2:SetChecked(S.catFlag("de_cat_all", true))
  host.opt3:SetChecked(S.catFlag("discard_cat_rule", true) or S.catFlag("discard_cat_checked", true))
  host.opt4:SetChecked(S.catFlag("buy_cat_bag", true))
  if host.optAuto then host.optAuto:SetChecked(S.catFlag("discard_auto", false)) end
  host.goldBox:SetText(tostring(S.discardSilver()))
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

local function setListChrome(shown)
  if not view or not view.listHost then return end
  if shown then
    view.listHost:Show()
  else
    view.listHost:Hide()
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

local function setInputShown(input, shown)
  if shown then
    input:Show()
  else
    input:Hide()
  end
  local paper = input._paper
  if paper then
    if shown then
      paper:Show()
    else
      paper:Hide()
    end
  end
end

local function refreshFooter()
  if not view then return end
  view.hint:SetText(hintText())
  if tab == "settings" then
    setListChrome(false)
    if view.ignoreListBtn then view.ignoreListBtn:Hide() end
    if view.settingsHost then view.settingsHost:Show() end
    view.mainBtn:Hide()
    if view.deBtn then view.deBtn:Hide() end
    view.ruleBtn:Hide()
    setInputShown(view.goldBox, false)
    view.goldLabel:Hide()
    if view.goldUnit then view.goldUnit:Hide() end
    view.addBtn:Hide()
    paintSettings()
    return
  end
  setListChrome(true)
  if view.settingsHost then view.settingsHost:Hide() end
  view.mainBtn.label:SetText(mainLabel())
  if tab == "discard" then
    if discardIgnoreView then
      view.mainBtn:Hide()
      view.ruleBtn:Hide()
      setInputShown(view.goldBox, false)
      view.goldLabel:Hide()
      if view.goldUnit then view.goldUnit:Hide() end
      view.ignoreListBtn.label:SetText("返回丢弃列表")
    else
      view.ruleBtn:Show()
      setInputShown(view.goldBox, true)
      view.goldLabel:Show()
      if view.goldUnit then view.goldUnit:Show() end
      view.goldBox:SetText(tostring(S.discardSilver()))
      view.ignoreListBtn.label:SetText("忽略列表")
    end
    view.ignoreListBtn:Show()
  else
    view.ruleBtn:Hide()
    setInputShown(view.goldBox, false)
    view.goldLabel:Hide()
    if view.goldUnit then view.goldUnit:Hide() end
    if view.ignoreListBtn then view.ignoreListBtn:Hide() end
  end
  if tab == "buy" then
    view.addBtn:Show()
  else
    view.addBtn:Hide()
  end
  armDisenchant()
end

function WGA.RefreshBagList()
  if not view or not view:IsShown() then return end
  refreshDiscardLabels()
  setIgnoreListLayout(tab == "discard" and discardIgnoreView)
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
    refreshFooter()
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
    return
  end
  local leftRows, rightRows
  if tab == "discard" and discardIgnoreView then
    leftRows = rowsForTab()
    rightRows = {}
  else
    leftRows, rightRows = splitChecked(rowsForTab())
  end
  local leftDisplay, rightDisplay = groupRows(leftRows, rightRows)
  layoutHeaders(view.leftPane)
  layoutHeaders(view.rightPane)
  paintRows(view.leftPane, leftDisplay, false)
  paintRows(view.rightPane, rightDisplay, true)
  if #leftRows == 0 and view.leftPane.empty then
    view.leftPane.empty:SetText((#rightRows == 0) and emptyText() or "没有未选中的物品")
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
    if WGA.BagDiscardOnEvent then WGA.BagDiscardOnEvent() end
    if WGA.BagDiscardAutoTry then WGA.BagDiscardAutoTry() end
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
  local function selectTab(id)
    if id ~= "sell" and id ~= "de" and id ~= "discard" and id ~= "buy" and id ~= "settings" then return end
    if tab == id then
      WGA.RefreshBagList()
      return
    end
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
  local hint = uiText(f, "small", "", "muted")
  hint:SetPoint("TOPLEFT", inset, -(headerH + gap))
  hint:SetPoint("TOPRIGHT", -inset, -(headerH + gap))
  hint:SetJustifyH("LEFT")
  f.hint = hint

  local btnH0 = (sizes and sizes.buttonHeight) or 32
  local listHost = CreateFrame("Frame", nil, f)
  listHost:SetPoint("TOPLEFT", inset, -(headerH + gap + 24))
  listHost:SetPoint("BOTTOMRIGHT", -inset, inset + btnH0 + gap)
  f.listHost = listHost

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

  local ruleBtn
  if Widgets and Widgets.Button then
    ruleBtn = Widgets:Button(f, "选中", 72, btnH)
  else
    ruleBtn = CreateFrame("Button", nil, f)
    ruleBtn:SetSize(72, btnH)
    ruleBtn.label = uiText(ruleBtn, "body", "选中", "text")
    ruleBtn.label:SetPoint("CENTER")
  end
  ruleBtn:SetPoint("BOTTOMLEFT", inset, inset)
  ruleBtn:SetScript("OnClick", function()
    WGA.BagDiscardCheckRuleHits()
  end)
  f.ruleBtn = ruleBtn

  local goldLabel = uiText(f, "body", "卖店价、拍卖价、分解预估均低于", "muted")
  goldLabel:SetPoint("LEFT", ruleBtn, "RIGHT", gap, 0)
  f.goldLabel = goldLabel

  local goldBox
  if Widgets and Widgets.Input then
    goldBox = Widgets:Input(f, 48, 24)
  else
    local okGold
    okGold, goldBox = pcall(CreateFrame, "EditBox", nil, f, "InputBoxTemplate")
    if not okGold or not goldBox then
      goldBox = CreateFrame("EditBox", nil, f)
    end
    goldBox:SetSize(40, 20)
  end
  goldBox:SetPoint("LEFT", goldLabel, "RIGHT", gap, 0)
  goldBox:SetAutoFocus(false)
  goldBox:SetNumeric(true)
  goldBox:SetScript("OnEnterPressed", function(self)
    S.setDiscardSilver(self:GetNumber())
    self:ClearFocus()
    WGA.RefreshBagList()
  end)
  goldBox:SetScript("OnEditFocusLost", function(self)
    S.setDiscardSilver(self:GetNumber())
    WGA.RefreshBagList()
  end)
  f.goldBox = goldBox

  local goldUnit = uiText(f, "body", "银", "muted")
  goldUnit:SetPoint("LEFT", goldBox._paper or goldBox, "RIGHT", gap, 0)
  f.goldUnit = goldUnit

  local ignoreListBtn
  if Widgets and Widgets.Button then
    ignoreListBtn = Widgets:Button(f, "忽略列表", 112, btnH)
  else
    ignoreListBtn = CreateFrame("Button", nil, f)
    ignoreListBtn:SetSize(112, btnH)
    ignoreListBtn.label = uiText(ignoreListBtn, "body", "忽略列表", "text")
    ignoreListBtn.label:SetPoint("CENTER")
  end
  ignoreListBtn:SetPoint("LEFT", goldUnit, "RIGHT", gap, 0)
  ignoreListBtn:SetScript("OnClick", function()
    discardIgnoreView = not discardIgnoreView
    view.leftPane.scroll:SetVerticalScroll(0)
    view.rightPane.scroll:SetVerticalScroll(0)
    WGA.RefreshBagList()
  end)
  f.ignoreListBtn = ignoreListBtn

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

  local settingsHost = CreateFrame("Frame", nil, f)
  settingsHost:SetPoint("TOPLEFT", inset, -(headerH + gap + 24))
  settingsHost:SetPoint("BOTTOMRIGHT", -inset, inset + btnH + gap)
  settingsHost:Hide()
  local function makeCheck(y, text)
    if Widgets and Widgets.Check then
      local row = Widgets:Check(settingsHost, text)
      row:SetPoint("TOPLEFT", 0, y)
      row:SetWidth(420)
      return row
    end
    local ok, check = pcall(CreateFrame, "CheckButton", nil, settingsHost, "UICheckButtonTemplate")
    if not ok or not check then
      check = CreateFrame("CheckButton", nil, settingsHost)
      check:SetSize(22, 22)
    end
    check:SetPoint("TOPLEFT", 0, y)
    check.label = uiText(settingsHost, "body", text, "text")
    check.label:SetPoint("LEFT", check, "RIGHT", 6, 0)
    return check
  end
  local function onCheck(row, fn)
    if row.SetOnClick then
      row:SetOnClick(fn)
    else
      row:SetScript("OnClick", fn)
    end
  end
  settingsHost.opt1 = makeCheck(0, "自动出售：带「卖」标记或已选")
  settingsHost.opt2 = makeCheck(-36, "一键分解：全部可分解装备")
  settingsHost.opt3 = makeCheck(-72, "丢弃：命中规则或已选")
  settingsHost.opt4 = makeCheck(-108, "自动购买：背包里已有的清单物品")
  settingsHost.optAuto = makeCheck(-144, "改为自动丢弃")
  onCheck(settingsHost.opt1, function(self)
    local on = self:GetChecked() and true or false
    S.setCatFlag("sell_cat_marked", on)
    S.setCatFlag("sell_cat_checked", on)
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  end)
  onCheck(settingsHost.opt2, function(self)
    S.setCatFlag("de_cat_all", self:GetChecked() and true or false)
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  end)
  onCheck(settingsHost.opt3, function(self)
    local on = self:GetChecked() and true or false
    S.setCatFlag("discard_cat_rule", on)
    S.setCatFlag("discard_cat_checked", on)
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  end)
  onCheck(settingsHost.opt4, function(self)
    S.setCatFlag("buy_cat_bag", self:GetChecked() and true or false)
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  end)
  onCheck(settingsHost.optAuto, function(self)
    S.setCatFlag("discard_auto", self:GetChecked() and true or false)
    refreshDiscardLabels()
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
    if S.catFlag("discard_auto", false) and WGA.BagDiscardAutoTry then
      WGA.BagDiscardAutoTry()
    end
    WGA.RefreshBagList()
  end)
  settingsHost.silverLabel = uiText(settingsHost, "body", "丢弃规则：三价低于", "text")
  settingsHost.silverLabel:SetPoint("TOPLEFT", 4, -184)
  local setGold
  if Widgets and Widgets.Input then
    setGold = Widgets:Input(settingsHost, 48, 24)
  else
    local okSetGold
    okSetGold, setGold = pcall(CreateFrame, "EditBox", nil, settingsHost, "InputBoxTemplate")
    if not okSetGold or not setGold then
      setGold = CreateFrame("EditBox", nil, settingsHost)
    end
    setGold:SetSize(40, 20)
  end
  setGold:SetPoint("LEFT", settingsHost.silverLabel, "RIGHT", gap, 0)
  setGold:SetAutoFocus(false)
  setGold:SetNumeric(true)
  setGold:SetScript("OnEnterPressed", function(self)
    S.setDiscardSilver(self:GetNumber())
    self:ClearFocus()
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
    paintSettings()
  end)
  setGold:SetScript("OnEditFocusLost", function(self)
    S.setDiscardSilver(self:GetNumber())
    if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
    paintSettings()
  end)
  settingsHost.goldBox = setGold
  settingsHost.silverUnit = uiText(settingsHost, "body", "银", "muted")
  settingsHost.silverUnit:SetPoint("LEFT", setGold._paper or setGold, "RIGHT", gap, 0)
  f.settingsHost = settingsHost

  view = f
  listHost:SetScript("OnSizeChanged", function()
    if view and view:IsShown() and tab ~= "settings" then
      WGA.RefreshBagList()
    end
  end)
  return f
end

function WGA.ShowBagList(which)
  restorePrefs()
  if isTab(which) then
    tab = which
  end
  restoreSort(tab)
  listPrefs().tab = tab
  local f = ensureView()
  f:Show()
  WGA.RefreshBagList()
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
  local merchant = MerchantFrame or UIParent
  entry.sell = makeEntryButton(merchant, "出售", "sell")
  entry.buy = makeEntryButton(merchant, "购买", "buy")
  entry.sell:SetPoint("TOPLEFT", merchant, "TOPRIGHT", 4, -28)
  entry.buy:SetPoint("TOPLEFT", entry.sell, "BOTTOMLEFT", 0, -4)
  entry.sell:Hide()
  entry.buy:Hide()

  entry.bar = CreateFrame("Frame", "WGABagActionBar", UIParent, "BackdropTemplate")
  entry.bar:SetSize(108, 188)
  if entry.bar.SetBackdrop then
    entry.bar:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    entry.bar:SetBackdropColor(0.06, 0.07, 0.09, 0.92)
    entry.bar:SetBackdropBorderColor(0.35, 0.32, 0.22, 1)
  end
  local function styleBagButton(btn)
    btn:SetSize(92, 28)
    btn.label:SetFontObject("GameFontNormal")
  end
  entry.brand = CreateFrame("Button", nil, entry.bar)
  entry.brand:SetSize(92, 24)
  entry.logo = entry.brand:CreateTexture(nil, "ARTWORK")
  entry.logo:SetSize(18, 18)
  entry.logo:SetPoint("LEFT", 10, 0)
  entry.logo:SetTexture("Interface\\AddOns\\WGA\\Media\\logo")
  entry.logo:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  entry.brand.label = entry.brand:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  entry.brand.label:SetPoint("LEFT", entry.logo, "RIGHT", 6, 0)
  entry.brand.label:SetText("设置")
  entry.brand:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  entry.brand:SetScript("OnClick", function()
    WGA.ShowBagList("settings")
  end)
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
  entry.brand:SetPoint("TOP", entry.buyBag, "BOTTOM", 0, -8)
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
  e.bar:Show()
  e.brand:Show()
  e.sellBag:Show()
  e.de:Show()
  e.discardBag:Show()
  e.buyBag:Show()
end

local function placeMerchantButtons()
  local e = ensureEntry()
  if S.merchantOpen() and MerchantFrame then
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
  frame:RegisterEvent("MERCHANT_CLOSED")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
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
    if shown and WGA.BagDiscardAutoTry then
      WGA.BagDiscardAutoTry()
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
