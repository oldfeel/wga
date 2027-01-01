--[[ 拍卖行页签：装备提升。布局参考 Auctionator 购物 tab。 ]]

WGA = WGA or {}

local view
local selectedSlotKey
local painting
local sortKey
local sortDesc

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

local GAIN_COL_W = 68
local PRICE_COL_W = 136
local DPS_COL_W = 58
local SPEED_COL_W = 52
local COL_GAP = 6

local function itemTitle(item)
  return (item and (item.link or item.name)) or "?"
end

local function weaponStat(item, which)
  if not WGA.UpgradeWeaponStats then return nil end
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

local function gainText(item)
  local g = tonumber(item and item.gain) or 0
  if g > 0 then return string.format("≈%.0f", g) end
  local ig = tonumber(item and item.ilvl_gain) or 0
  if ig > 0 then return string.format("≈%.0f", ig) end
  return "≈0"
end

local RULE_LINES = {
  "按部件搜索拍卖行：仅可用装备，等级为当前等级减 10 至当前等级。",
  "护甲和武器按职业过滤。法师远程只看魔杖，双手单独列出。",
  "适配分按当前职业和专精给属性加权。输出看法伤、主属性、命中和爆击；治疗看治疗和回蓝；坦克看耐力和防御。",
  "提升 = 候选适配分减去当前穿着。双持时副手武器秒伤按一半计入，双手和双持按整套比较。防战、防骑副手只比盾牌，也不比双手武器。",
  "数字前的 ≈ 表示估算。权重是近似值，触发效果和部分特效可能没有完全计入。",
  "只列出适配分至少高出 1 分的装备。背包里已有更好的同部位装备时，也不再列出。",
  "点击列表中的装备，会再核对当前最低一口价，确认后购买。",
}

local function hideTip(owner)
  if GameTooltip and (not owner or GameTooltip:IsOwned(owner)) then
    GameTooltip:Hide()
  end
end

local function showTip(owner, item)
  if not owner or not item or not GameTooltip then return end
  -- 贴在装备图标右侧，避免伸到列表外面盖住购买确认框
  GameTooltip:SetOwner(owner, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  local anchor = owner.icon or owner
  GameTooltip:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
  local link = item.link
  local shown = false
  if type(link) == "string" and link ~= "" and GameTooltip.SetHyperlink then
    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    shown = ok and (GameTooltip:NumLines() or 0) > 0
  end
  if not shown and item.id and GameTooltip.SetItemByID then
    pcall(GameTooltip.SetItemByID, GameTooltip, item.id)
  end
  GameTooltip:AddLine("点击按当前最低一口价购买", 0.7, 0.9, 1)
  GameTooltip:Show()
end

local function makeInset(parent)
  local inset
  if _G.AuctionatorInsetTemplate then
    inset = CreateFrame("Frame", nil, parent, "AuctionatorInsetTemplate")
  else
    inset = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
  end
  if not inset.NineSlice and inset.SetBackdrop then
    -- keep template frame
  end
  return inset
end

local function makeScroll(parent)
  local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(1, 1)
  scroll:SetScrollChild(child)
  scroll.child = child
  return scroll
end

local function makeHeader(parent, text, width, justify)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetHeight(19)
  if width then btn:SetWidth(width) end
  local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if justify == "RIGHT" then
    label:SetPoint("RIGHT", -6, 0)
    label:SetJustifyH("RIGHT")
  else
    label:SetPoint("LEFT", 4, 0)
    label:SetJustifyH("LEFT")
  end
  label:SetText(text)
  btn.label = label
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.35)
  btn:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  return btn
end

local function gainValue(item)
  local g = tonumber(item and item.gain) or 0
  if g > 0 then return g end
  return tonumber(item and item.ilvl_gain) or 0
end

local function priceValue(item)
  return tonumber(item and item.price_value) or 0
end

local function sortRows(rows)
  if not sortKey then return rows end
  table.sort(rows, function(a, b)
    local av, bv
    if sortKey == "price" then
      av, bv = priceValue(a), priceValue(b)
      -- 无报价排在有报价后面
      if (av > 0) ~= (bv > 0) then return av > 0 end
    elseif sortKey == "dps" or sortKey == "speed" then
      av, bv = weaponStat(a, sortKey) or 0, weaponStat(b, sortKey) or 0
      if (av > 0) ~= (bv > 0) then return av > 0 end
    else
      av, bv = gainValue(a), gainValue(b)
    end
    if av ~= bv then
      if sortDesc then return av > bv end
      return av < bv
    end
    return tostring(a.name or "") < tostring(b.name or "")
  end)
  return rows
end

local function refreshSortHeaders()
  if not view then return end
  local function mark(header, key, title)
    if not header or not header.label then return end
    if sortKey == key then
      header.label:SetText(title .. (sortDesc and " ▼" or " ▲"))
    else
      header.label:SetText(title)
    end
  end
  mark(view.hGain, "gain", "提升")
  mark(view.hDps, "dps", "秒伤")
  mark(view.hSpeed, "speed", "速度")
  mark(view.hPrice, "price", "一口价")
end

local function bindSortHeader(header, key, defaultDesc)
  if not header then return end
  header:SetScript("OnClick", function()
    if sortKey == key then
      sortDesc = not sortDesc
    else
      sortKey = key
      sortDesc = defaultDesc and true or false
    end
    refreshSortHeaders()
    if WGA.RefreshUpgradeAHNative then WGA.RefreshUpgradeAHNative() end
  end)
end

local function ensureView(host)
  if view then
    view:SetParent(host)
    view:ClearAllPoints()
    view:SetAllPoints(host)
    bindSortHeader(view.hGain, "gain", true)
    bindSortHeader(view.hDps, "dps", true)
    bindSortHeader(view.hSpeed, "speed", true)
    bindSortHeader(view.hPrice, "price", false)
    refreshSortHeaders()
    return view
  end

  local v = CreateFrame("Frame", "WGAUpgradeAHNative", host)
  v:SetAllPoints(host)

  -- 购物 tab 顶部：说明 + 刷新
  local searchBar = CreateFrame("Frame", nil, v)
  searchBar:SetPoint("TOPLEFT", 8, -4)
  searchBar:SetPoint("TOPRIGHT", -8, -4)
  searchBar:SetHeight(28)
  v.searchBar = searchBar

  local logo = searchBar:CreateTexture(nil, "ARTWORK")
  logo:SetSize(22, 22)
  logo:SetPoint("LEFT", 2, 0)
  logo:SetTexture("Interface\\AddOns\\WGA\\Media\\logo")
  logo:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  v.logo = logo

  local hint = searchBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  hint:SetPoint("LEFT", logo, "RIGHT", 6, 0)
  hint:SetPoint("RIGHT", searchBar, "RIGHT", -122, 0)
  hint:SetJustifyH("LEFT")
  hint:SetText("按部件搜索可用装备，点击装备可购买")
  v.hint = hint

  local help = CreateFrame("Button", nil, searchBar)
  help:SetSize(20, 20)
  help:SetPoint("RIGHT", searchBar, "RIGHT", -94, 0)
  local helpIcon = help:CreateTexture(nil, "ARTWORK")
  helpIcon:SetAllPoints()
  helpIcon:SetTexture("Interface\\FriendsFrame\\InformationIcon")
  help:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  help:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("装备提升规则", 1, 0.82, 0)
    for _, line in ipairs(RULE_LINES) do
      GameTooltip:AddLine(line, 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  help:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  v.help = help

  local refresh = CreateFrame("Button", nil, searchBar, "UIPanelButtonTemplate")
  refresh:SetSize(88, 22)
  refresh:SetPoint("RIGHT", -2, 0)
  refresh:EnableMouse(true)
  if refresh.RegisterForClicks then
    refresh:RegisterForClicks("LeftButtonUp")
  end
  refresh:SetText("刷新")
  local refreshLogo = refresh:CreateTexture(nil, "OVERLAY")
  refreshLogo:SetSize(14, 14)
  refreshLogo:SetPoint("LEFT", refresh, "LEFT", 8, 0)
  refreshLogo:SetTexture("Interface\\AddOns\\WGA\\Media\\logo")
  refreshLogo:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  refresh.logo = refreshLogo
  local refreshText = refresh.GetFontString and refresh:GetFontString()
  if refreshText then
    refreshText:ClearAllPoints()
    refreshText:SetPoint("LEFT", refreshLogo, "RIGHT", 3, 0)
    refreshText:SetPoint("RIGHT", refresh, "RIGHT", -8, 0)
  end
  refresh:SetScript("OnClick", function()
    if v.hint then v.hint:SetText("正在扫描拍卖行…") end
    if WGA.UpgradeAHRefresh then WGA.UpgradeAHRefresh() end
    if WGA.RefreshUpgradeAHNative then WGA.RefreshUpgradeAHNative() end
  end)
  v.refresh = refresh

  -- 左侧部件清单，对应购物 tab 的列表栏
  local lists = makeInset(v)
  lists:SetPoint("TOPLEFT", 4, -40)
  lists:SetPoint("BOTTOMLEFT", 4, 8)
  lists:SetWidth(168)
  v.lists = lists

  local slotScroll = makeScroll(lists)
  slotScroll:SetPoint("TOPLEFT", 6, -6)
  slotScroll:SetPoint("BOTTOMRIGHT", -26, 6)
  v.slotScroll = slotScroll
  v.slotButtons = {}

  -- 右侧结果表，对应购物 tab 的 ResultsListing
  local results = makeInset(v)
  results:SetPoint("TOPLEFT", lists, "TOPRIGHT", 8, 0)
  results:SetPoint("BOTTOMRIGHT", -8, 8)
  v.results = results

  local header = CreateFrame("Frame", nil, results)
  header:SetPoint("TOPLEFT", 8, -6)
  header:SetPoint("TOPRIGHT", -28, -6)
  header:SetHeight(19)
  v.header = header

  local hPrice = makeHeader(header, "一口价", PRICE_COL_W, "RIGHT")
  hPrice:SetPoint("TOPRIGHT", 0, 0)
  local hGain = makeHeader(header, "提升", GAIN_COL_W, "RIGHT")
  hGain:SetPoint("TOPRIGHT", hPrice, "TOPLEFT", -COL_GAP, 0)
  local hSpeed = makeHeader(header, "速度", SPEED_COL_W, "RIGHT")
  hSpeed:SetPoint("TOPRIGHT", hGain, "TOPLEFT", -COL_GAP, 0)
  local hDps = makeHeader(header, "秒伤", DPS_COL_W, "RIGHT")
  hDps:SetPoint("TOPRIGHT", hSpeed, "TOPLEFT", -COL_GAP, 0)
  local hItem = makeHeader(header, "物品")
  hItem:SetPoint("TOPLEFT", 0, 0)
  hItem:SetPoint("BOTTOMRIGHT", hDps, "BOTTOMLEFT", -COL_GAP, 0)
  v.hGain = hGain
  v.hPrice = hPrice
  v.hDps = hDps
  v.hSpeed = hSpeed
  v.gainColW = GAIN_COL_W
  v.priceColW = PRICE_COL_W
  bindSortHeader(hGain, "gain", true)
  bindSortHeader(hDps, "dps", true)
  bindSortHeader(hSpeed, "speed", true)
  bindSortHeader(hPrice, "price", false)

  local itemScroll = makeScroll(results)
  itemScroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -3)
  itemScroll:SetPoint("RIGHT", header, "RIGHT", 0, 0)
  itemScroll:SetPoint("BOTTOM", results, "BOTTOM", 0, 6)
  v.itemScroll = itemScroll
  v.itemRows = {}

  local empty = results:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  empty:SetPoint("CENTER", results, "CENTER", -8, 0)
  empty:SetText("未发现物品")
  empty:Hide()
  v.empty = empty

  local spinner = results:CreateTexture(nil, "OVERLAY")
  spinner:SetSize(64, 64)
  spinner:SetPoint("CENTER", results, "CENTER", 0, 12)
  if spinner.SetAtlas then
    pcall(spinner.SetAtlas, spinner, "auctionhouse-ui-loadingspinner")
  end
  spinner:Hide()
  v.spinner = spinner

  local progText = results:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  progText:SetPoint("TOP", spinner, "BOTTOM", 0, -6)
  progText:Hide()
  v.progressText = progText

  local progDetail = results:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  progDetail:SetPoint("TOP", progText, "BOTTOM", 0, -2)
  progDetail:Hide()
  v.progressDetail = progDetail

  view = v
  return v
end

local function setProgress(prog)
  if not view then return end
  prog = prog or (WGA.UpgradeAHProgress and WGA.UpgradeAHProgress()) or {}
  local state = prog.state or "idle"
  if state == "loading" or state == "classify" or state == "running" then
    view.spinner:Hide()
    view.progressText:Hide()
    view.progressDetail:Hide()
    if view.hint then
      view.hint:SetText(string.format(
        "%s  %s",
        tostring(prog.label or "正在扫描拍卖行"),
        tostring(prog.detail or "已完成的部位会先列出来")
      ))
    end
  else
    view.spinner:Hide()
    view.progressText:Hide()
    view.progressDetail:Hide()
  end
end

local function emptyMessage()
  local diag = WGA.UpgradeAHDiag and WGA.UpgradeAHDiag() or {}
  local found = tonumber(diag.found) or 0
  local classified = tonumber(diag.classified) or 0
  local block = WGA.UpgradeAHBlockReason and WGA.UpgradeAHBlockReason() or nil
  if block == "ah_closed" then
    return "请保持拍卖行开启，再点「刷新」。"
  end
  if block == "nosupport" then
    return "当前客户端没有拍卖行搜索接口。"
  end
  if classified <= 0 then
    return "未发现物品"
  end
  if found <= 0 then
    return string.format("已检查 %d 件，当前穿着没有提升", classified)
  end
  return "未发现物品"
end

local function paintItems(group)
  local rows = {}
  for _, item in ipairs((group and group.items) or {}) do
    rows[#rows + 1] = item
  end
  sortRows(rows)
  refreshSortHeaders()

  local child = view.itemScroll.child
  local width = math.max(200, view.header:GetWidth() or view.itemScroll:GetWidth() or 400)
  child:SetWidth(width)
  for _, row in ipairs(view.itemRows) do row:Hide() end

  local y = 0
  for i, item in ipairs(rows) do
    local row = view.itemRows[i]
    if not row then
      row = CreateFrame("Button", nil, child)
      row:SetHeight(22)
      row.stripe = row:CreateTexture(nil, "BACKGROUND")
      row.stripe:SetAllPoints()
      if row.stripe.SetAtlas then
        pcall(row.stripe.SetAtlas, row.stripe, "auctionhouse-rowstripe-1")
      else
        row.stripe:SetColorTexture(1, 1, 1, 0.04)
      end
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(18, 18)
      row.icon:SetPoint("LEFT", 4, 0)
      row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
      row.name:SetPoint("RIGHT", row, "RIGHT", -(PRICE_COL_W + COL_GAP + GAIN_COL_W + COL_GAP + SPEED_COL_W + COL_GAP + DPS_COL_W), 0)
      row.name:SetJustifyH("LEFT")
      if row.name.SetWordWrap then row.name:SetWordWrap(false) end
      if row.name.SetMaxLines then row.name:SetMaxLines(1) end
      row.price = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.price:SetPoint("RIGHT", -6, 0)
      row.price:SetWidth(PRICE_COL_W - 6)
      row.price:SetJustifyH("RIGHT")
      row.gain = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      row.gain:SetPoint("RIGHT", row, "RIGHT", -(PRICE_COL_W + COL_GAP + 6), 0)
      row.gain:SetWidth(GAIN_COL_W - 6)
      row.gain:SetJustifyH("RIGHT")
      row.speed = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.speed:SetPoint("RIGHT", row.gain, "LEFT", -COL_GAP, 0)
      row.speed:SetWidth(SPEED_COL_W)
      row.speed:SetJustifyH("RIGHT")
      row.dps = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.dps:SetPoint("RIGHT", row.speed, "LEFT", -COL_GAP, 0)
      row.dps:SetWidth(DPS_COL_W)
      row.dps:SetJustifyH("RIGHT")
      if row.price.SetWordWrap then row.price:SetWordWrap(false) end
      if row.price.SetNonSpaceWrap then row.price:SetNonSpaceWrap(false) end
      if row.price.SetMaxLines then row.price:SetMaxLines(1) end
      row:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
      if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
      row:SetScript("OnEnter", function(self)
        if self._item then showTip(self, self._item) end
      end)
      row:SetScript("OnLeave", function(self) hideTip(self) end)
      row:SetScript("OnClick", function(self)
        hideTip(self)
        if self._item and WGA.UpgradeAHBuy then WGA.UpgradeAHBuy(self._item) end
      end)
      view.itemRows[i] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    row:SetWidth(width)
    row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.name:SetText(itemTitle(item))
    row.dps:SetText(weaponStatText(item, "dps"))
    row.speed:SetText(weaponStatText(item, "speed"))
    row.gain:SetText(gainText(item))
    row.price:SetText(tostring(item.price or ""))
    row._item = item
    row.stripe:SetAlpha((i % 2 == 0) and 0.35 or 0.15)
    row:Show()
    y = y + 22
  end
  child:SetHeight(math.max(40, y + 4))
  if #rows == 0 then
    view.empty:SetText("未发现物品")
    view.empty:Show()
  else
    view.empty:Hide()
  end
end

local function groupMap(groups)
  local map = {}
  for _, g in ipairs(groups or {}) do
    map[g.key] = g
  end
  return map
end

local function paintSlots(groups)
  local map = groupMap(groups)
  local child = view.slotScroll.child
  local width = math.max(80, (view.slotScroll:GetWidth() or 120))
  child:SetWidth(width)
  for _, btn in ipairs(view.slotButtons) do btn:Hide() end
  local order = slotOrder()
  for i, key in ipairs(order) do
    local group = map[key]
    local btn = view.slotButtons[i]
    if not btn then
      btn = CreateFrame("Button", nil, child)
      btn:SetHeight(20)
      btn:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
      btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      btn.text:SetPoint("LEFT", 8, 0)
      btn.text:SetPoint("RIGHT", -4, 0)
      btn.text:SetJustifyH("LEFT")
      btn.selected = btn:CreateTexture(nil, "BACKGROUND")
      btn.selected:SetAllPoints()
      btn.selected:SetColorTexture(1, 0.82, 0, 0.22)
      btn.selected:Hide()
      view.slotButtons[i] = btn
    end
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", 0, -((i - 1) * 20))
    btn:SetWidth(width)
    local count = group and (group.count or 0) or 0
    btn.text:SetText(string.format("%s (%d)", slotLabel(key), count))
    if count > 0 then
      btn.text:SetTextColor(1, 0.82, 0)
    else
      btn.text:SetTextColor(0.6, 0.6, 0.6)
    end
    btn.selected:SetShown(key == selectedSlotKey)
    btn._key = key
    btn._count = count
    btn:SetScript("OnClick", function(self)
      if (tonumber(self._count) or 0) <= 0 then return end
      selectedSlotKey = self._key
      if WGA.RefreshUpgradeAHNative then WGA.RefreshUpgradeAHNative() end
    end)
    btn:Show()
  end
  child:SetHeight(math.max(40, #order * 20 + 4))
end

local function paintBody()
  if not (WGA.IsUpgradeAHNativeVisible and WGA.IsUpgradeAHNativeVisible()) then return end
  if WGA.UpgradeAHStart then WGA.UpgradeAHStart(false) end
  local prog = WGA.UpgradeAHProgress and WGA.UpgradeAHProgress() or {}
  setProgress(prog)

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
  paintSlots(groups)

  if not scanning and view.hint then
    view.hint:SetText("按部件搜索可用装备，点击装备可购买")
  end

  if #groups == 0 then
    for _, row in ipairs(view.itemRows) do row:Hide() end
    view.empty:SetText(scanning and "已完成的部位会先列在左侧" or emptyMessage())
    view.empty:Show()
    return
  end

  local items = {}
  if selectedSlotKey then
    items = WGA.UpgradeAHSlotItems and WGA.UpgradeAHSlotItems(selectedSlotKey) or {}
  end
  groups = WGA.UpgradeAHGroups and WGA.UpgradeAHGroups() or groups
  local selected = groupMap(groups)[selectedSlotKey]
  if selected then selected.count = #items end
  paintSlots(groups)
  paintItems({ items = items })
end

function WGA.ShowUpgradeAHNative(host)
  if not host then return end
  ensureView(host)
  view:Show()
  if WGA.RefreshUpgradeAHNative then WGA.RefreshUpgradeAHNative() end
  if WGA.UpgradeResumeLive then WGA.UpgradeResumeLive() end
end

function WGA.IsUpgradeAHNativeVisible()
  if not view then return false end
  if view.IsVisible then return view:IsVisible() and true or false end
  return view:IsShown() and true or false
end

function WGA.HideUpgradeAHNative()
  if view then
    hideTip(nil)
    if view.spinner then view.spinner:Hide() end
    view:Hide()
  end
end

function WGA.RefreshUpgradeAHNative(prog)
  if not (WGA.IsUpgradeAHNativeVisible and WGA.IsUpgradeAHNativeVisible()) then return end
  if painting then
    if prog then setProgress(prog) end
    return
  end
  painting = true
  if prog then setProgress(prog) end
  local ok, err = pcall(paintBody)
  painting = false
  if not ok then error(err) end
end
