--[[ 背包分类旁的设置按钮：点开后设置对应分类。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local panel
local buttons = {}

local WGA_CATS = {
  wga_sell = { name = "自动出售", tab = "sell" },
  wga_de = { name = "一键分解", tab = "de" },
  wga_discard = { name = "一键丢弃", tab = "discard" },
  wga_buy = { name = "自动购买", tab = "buy" },
}

local CLASS_CATS = {
  default_consumable = 0,
  default_container = 1,
  default_weapon = 2,
  default_gem = 3,
  default_armor = 4,
  default_reagent = 5,
  default_projectile = 6,
  default_tradegoods = 7,
  default_recipe = 9,
  default_quiver = 11,
  default_questitem = 12,
  default_key = 13,
  default_miscellaneous = 15,
}

local EXTRA_NAMES = {
  default_auto_recents = { "最近（自动）", "最近(自动)", "Recent (Auto)", "最近" },
  default_hearthstone = { "炉石", "Hearthstone" },
  default_auto_equipment_sets = { "装备方案（自动）", "装备方案(自动)", "Equipment Sets (Auto)" },
  default_spell_reagent = { "施法材料", "Spell Reagent" },
  default_questitem = { "任务", "任务物品", "Quest", "Quest Item" },
  default_other = { "其他", "Other" },
  default_junk = { "垃圾", "Junk" },
  default_special_empty = { "空", "Empty" },
  default_keyring = { "钥匙链", "Keyring" },
  wga_sell = { "自动出售", "出售" },
  wga_de = { "一键分解", "分解" },
  wga_discard = { "一键丢弃", "自动丢弃", "丢弃" },
  wga_buy = { "自动购买", "购买" },
}

local SECTION_NAMES = {
  ["装备"] = true,
  ["制造"] = true,
  ["钥匙链"] = true,
  ["Equipment"] = true,
  ["Crafting"] = true,
  ["Keyring"] = true,
}

local function profile()
  local cfg = BAGANATOR_CONFIG
  if type(cfg) ~= "table" or type(cfg.Profiles) ~= "table" then return nil end
  return cfg.Profiles[BAGANATOR_CURRENT_PROFILE or "DEFAULT"] or cfg.Profiles.DEFAULT
end

local function className(classId)
  classId = tonumber(classId)
  if classId == nil then return nil end
  if C_Item and C_Item.GetItemClassInfo then
    local ok, name = pcall(C_Item.GetItemClassInfo, classId)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  if type(GetItemClassInfo) == "function" then
    local ok, name = pcall(GetItemClassInfo, classId)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  return nil
end

local function cleanName(text)
  text = tostring(text or "")
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("%s*%(%d+%)%s*$", "")
  text = text:gsub("%s*（%d+）%s*$", "")
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  return text
end

local function headerText(frame)
  if not frame then return "" end
  if frame.GetText then
    local ok, text = pcall(frame.GetText, frame)
    if ok and type(text) == "string" and text ~= "" then return text end
  end
  if frame.GetFontString then
    local ok, fs = pcall(frame.GetFontString, frame)
    if ok and fs and fs.GetText then
      local okText, text = pcall(fs.GetText, fs)
      if okText and type(text) == "string" then return text end
    end
  end
  return ""
end

local function frameHidden(frame)
  if not frame or not frame.IsShown then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  if not ok then return false end
  if S and S.secret and S.secret(shown) then return false end
  return not shown
end

local function frameShown(frame)
  if not frame then return false end
  return not frameHidden(frame)
end

local function bagFrame()
  if not Baganator then return nil end
  local skins = { "", "blizzard", "dark", "1", "2" }
  for s = 1, #skins do
    local frame = _G["Baganator_CategoryViewBackpackViewFrame" .. skins[s]]
    if frame and not frameHidden(frame) then return frame end
  end
  for s = 1, #skins do
    local frame = _G["Baganator_SingleViewBackpackViewFrame" .. skins[s]]
    if frame and not frameHidden(frame) then return frame end
  end
  return nil
end

local function nameMap()
  local map = {}
  local function add(id, name)
    name = cleanName(name)
    if id and name ~= "" then map[name] = id end
  end
  for id, names in pairs(EXTRA_NAMES) do
    for i = 1, #names do add(id, names[i]) end
  end
  for id, classId in pairs(CLASS_CATS) do
    add(id, className(classId))
  end
  local prof = profile()
  if prof and type(prof.custom_categories) == "table" then
    for id, cat in pairs(prof.custom_categories) do
      if type(cat) == "table" then add(id, cat.name) end
    end
  end
  return map
end

local function isWgaChrome(frame)
  local cur = frame
  for _ = 1, 6 do
    if not cur then return false end
    local name = cur.GetName and cur:GetName()
    if type(name) == "string" and (name:find("^WGA") or name == "WGABagActionBar") then
      return true
    end
    cur = cur.GetParent and cur:GetParent()
  end
  return false
end

local function isSectionHeader(frame)
  return frame and frame.arrow ~= nil
end

local function categoryIdOf(frame)
  if not frame or isWgaChrome(frame) or isSectionHeader(frame) then return nil end
  -- 分类标题同时带 source 和 sourceKey。sourceKey 是拼出来的键，不能当分类编号。
  local source = frame.source
  local sourceKey = frame.sourceKey
  if type(source) ~= "string" or source == "" then return nil end
  if type(sourceKey) ~= "string" or sourceKey == "" then return nil end
  if source:sub(1, 1) == "_" or source == "----" or source == "__end" then return nil end
  return source
end

local function refreshBag()
  if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  local api = Baganator and Baganator.API
  if api and api.RequestItemButtonsRefresh then
    local reason = Baganator.Constants and Baganator.Constants.RefreshReason
    if reason then
      pcall(api.RequestItemButtonsRefresh, { reason.Searches, reason.Layout, reason.ItemWidgets })
    else
      pcall(api.RequestItemButtonsRefresh)
    end
  end
  if api and api.RequestLayoutUpdate then pcall(api.RequestLayoutUpdate) end
  if WGA.RefreshBagListEntries then WGA.RefreshBagListEntries() end
end

local function categoryTitle(id)
  if id == "wga_discard" and S and S.discardTitle then return S.discardTitle() end
  if WGA_CATS[id] then return WGA_CATS[id].name end
  local prof = profile()
  if prof and type(prof.custom_categories) == "table" then
    local cat = prof.custom_categories[id]
    if type(cat) == "table" and cat.name and cat.name ~= "" then return cat.name end
  end
  local extras = EXTRA_NAMES[id]
  if extras and extras[1] then return extras[1] end
  local classId = CLASS_CATS[id]
  local live = className(classId)
  if live then return live end
  return id
end

local function isHidden(id)
  local prof = profile()
  return prof and type(prof.category_hidden) == "table" and prof.category_hidden[id] and true or false
end

local function setHidden(id, on)
  local prof = profile()
  if not prof or not id then return end
  if type(prof.category_hidden) ~= "table" then prof.category_hidden = {} end
  prof.category_hidden[id] = on and true or nil
  refreshBag()
end

local function ensurePanel()
  if panel then return panel end
  local f = CreateFrame("Frame", "WGABagCategorySettings", UIParent, "BackdropTemplate")
  f:SetSize(320, 312)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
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
  f:Hide()
  if UISpecialFrames then
    local found = false
    for i = 1, #UISpecialFrames do
      if UISpecialFrames[i] == "WGABagCategorySettings" then found = true break end
    end
    if not found then table.insert(UISpecialFrames, "WGABagCategorySettings") end
  end

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", 12, -10)

  local okClose, close = pcall(CreateFrame, "Button", nil, f, "UIPanelCloseButton")
  if not okClose or not close then
    close = CreateFrame("Button", nil, f)
    close:SetSize(22, 22)
    local closeLabel = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeLabel:SetPoint("CENTER")
    closeLabel:SetText("X")
  end
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() f:Hide() end)

  f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.hint:SetPoint("TOPLEFT", 12, -36)
  f.hint:SetPoint("TOPRIGHT", -12, -36)
  f.hint:SetJustifyH("LEFT")
  if f.hint.SetWordWrap then f.hint:SetWordWrap(true) end

  local function makeCheck(y, text)
    local ok, check = pcall(CreateFrame, "CheckButton", nil, f, "UICheckButtonTemplate")
    if not ok or not check then
      check = CreateFrame("CheckButton", nil, f)
      check:SetSize(22, 22)
    end
    check:SetPoint("TOPLEFT", 10, y)
    check.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    check.label:SetText(text)
    return check
  end

  f.hideCheck = makeCheck(-78, "隐藏这个分类")
  f.opt1 = makeCheck(-108, "")
  f.opt2 = makeCheck(-136, "")
  f.opt3 = makeCheck(-164, "")
  f.opt4 = makeCheck(-192, "")

  f.silverLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.silverLabel:SetPoint("TOPLEFT", 14, -224)
  f.silverLabel:SetText("三价低于")
  local okGold, goldBox = pcall(CreateFrame, "EditBox", nil, f, "InputBoxTemplate")
  if not okGold or not goldBox then
    goldBox = CreateFrame("EditBox", nil, f)
    goldBox:SetFontObject("GameFontHighlightSmall")
  end
  goldBox:SetSize(40, 20)
  goldBox:SetPoint("LEFT", f.silverLabel, "RIGHT", 6, 0)
  goldBox:SetAutoFocus(false)
  goldBox:SetNumeric(true)
  goldBox:SetScript("OnEnterPressed", function(self)
    if S and S.setDiscardSilver then S.setDiscardSilver(self:GetNumber()) end
    self:ClearFocus()
    refreshBag()
  end)
  goldBox:SetScript("OnEditFocusLost", function(self)
    if S and S.setDiscardSilver then S.setDiscardSilver(self:GetNumber()) end
    refreshBag()
  end)
  f.goldBox = goldBox
  f.silverUnit = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.silverUnit:SetPoint("LEFT", goldBox, "RIGHT", 4, 0)
  f.silverUnit:SetText("银")

  f.nameLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.nameLabel:SetPoint("TOPLEFT", 14, -108)
  f.nameLabel:SetText("名称")
  local okName, nameBox = pcall(CreateFrame, "EditBox", nil, f, "InputBoxTemplate")
  if not okName or not nameBox then
    nameBox = CreateFrame("EditBox", nil, f)
    nameBox:SetFontObject("GameFontHighlightSmall")
  end
  nameBox:SetSize(220, 20)
  nameBox:SetPoint("LEFT", f.nameLabel, "RIGHT", 8, 0)
  nameBox:SetAutoFocus(false)
  f.nameBox = nameBox

  f.searchLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.searchLabel:SetPoint("TOPLEFT", 14, -140)
  f.searchLabel:SetText("搜索")
  local okSearch, searchBox = pcall(CreateFrame, "EditBox", nil, f, "InputBoxTemplate")
  if not okSearch or not searchBox then
    searchBox = CreateFrame("EditBox", nil, f)
    searchBox:SetFontObject("GameFontHighlightSmall")
  end
  searchBox:SetSize(220, 20)
  searchBox:SetPoint("LEFT", f.searchLabel, "RIGHT", 8, 0)
  searchBox:SetAutoFocus(false)
  f.searchBox = searchBox

  local function saveCustom()
    local id = f.categoryId
    local prof = profile()
    if not id or not prof or type(prof.custom_categories) ~= "table" then return end
    local cat = prof.custom_categories[id]
    if type(cat) ~= "table" then return end
    if WGA_CATS[id] then return end
    local name = nameBox:GetText()
    local search = searchBox:GetText()
    if type(name) == "string" and name ~= "" then cat.name = name end
    if type(search) == "string" then cat.search = search end
    refreshBag()
    f.title:SetText("设置「" .. categoryTitle(id) .. "」")
  end
  nameBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() saveCustom() end)
  nameBox:SetScript("OnEditFocusLost", saveCustom)
  searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() saveCustom() end)
  searchBox:SetScript("OnEditFocusLost", saveCustom)

  local function makeBtn(text, x)
    local btn = CreateFrame("Button", nil, f)
    btn:SetSize(108, 22)
    btn:SetPoint("BOTTOMLEFT", x, 12)
    btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    btn.label:SetPoint("CENTER")
    btn.label:SetText(text)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    return btn
  end
  f.openBtn = makeBtn("打开清单", 12)
  f.ruleBtn = makeBtn("勾选命中规则", 126)
  f.bgrBtn = makeBtn("Baganator 设置", 12)
  f.openBtn:SetScript("OnClick", function()
    local spec = WGA_CATS[f.categoryId]
    if spec and WGA.ShowBagList then WGA.ShowBagList(spec.tab) end
  end)
  f.ruleBtn:SetScript("OnClick", function()
    if WGA.BagDiscardCheckRuleHits then WGA.BagDiscardCheckRuleHits() end
    refreshBag()
  end)
  f.bgrBtn:SetScript("OnClick", function()
    if SlashCmdList and SlashCmdList.Baganator then
      SlashCmdList.Baganator("")
    end
  end)

  panel = f
  return f
end

local function showChecks(f, a, b, c, d)
  local rows = { f.opt1, f.opt2, f.opt3, f.opt4 }
  local texts = { a, b, c, d }
  for i = 1, 4 do
    local row = rows[i]
    if texts[i] then
      row.label:SetText(texts[i])
      row:Show()
      row.label:Show()
    else
      row:Hide()
      row.label:Hide()
    end
  end
end

function WGA.ShowBagCategorySettings(id)
  if not id then return end
  local f = ensurePanel()
  f.categoryId = id
  f.title:SetText("设置「" .. categoryTitle(id) .. "」")
  f.hideCheck:Show()
  if f.hideCheck.label then f.hideCheck.label:Show() end
  f.openBtn.label:SetText("打开清单")
  f.openBtn:SetScript("OnClick", function()
    local spec = WGA_CATS[f.categoryId]
    if spec and WGA.ShowBagList then WGA.ShowBagList(spec.tab) end
  end)
  f.hideCheck:SetChecked(isHidden(id))
  f.hideCheck:SetScript("OnClick", function(self)
    setHidden(id, self:GetChecked() and true or false)
  end)

  local custom = false
  local prof = profile()
  if prof and type(prof.custom_categories) == "table" and type(prof.custom_categories[id]) == "table" then
    custom = true
  end

  f.silverLabel:Hide()
  f.goldBox:Hide()
  f.silverUnit:Hide()
  f.nameLabel:Hide()
  f.nameBox:Hide()
  f.searchLabel:Hide()
  f.searchBox:Hide()
  f.openBtn:Hide()
  f.ruleBtn:Hide()
  f.bgrBtn:Hide()

  if id == "wga_sell" then
    f.hint:SetText("勾选哪些物品会出现在「出售」分类里。")
    showChecks(f, "包含带「卖」标记的物品", "包含已选中出售的物品", nil)
    f.opt1:SetChecked(S.catFlag("sell_cat_marked", true))
    f.opt2:SetChecked(S.catFlag("sell_cat_checked", true))
    f.opt1:SetScript("OnClick", function(self)
      S.setCatFlag("sell_cat_marked", self:GetChecked() and true or false)
      refreshBag()
    end)
    f.opt2:SetScript("OnClick", function(self)
      S.setCatFlag("sell_cat_checked", self:GetChecked() and true or false)
      refreshBag()
    end)
    f.openBtn:Show()
  elseif id == "wga_de" then
    f.hint:SetText("勾选哪些装备会出现在「分解」分类里。")
    showChecks(f, "包含全部可分解装备", "包含已选中分解的装备", nil)
    f.opt1:SetChecked(S.catFlag("de_cat_all", true))
    f.opt2:SetChecked(S.catFlag("de_cat_checked", true))
    f.opt1:SetScript("OnClick", function(self)
      S.setCatFlag("de_cat_all", self:GetChecked() and true or false)
      refreshBag()
    end)
    f.opt2:SetScript("OnClick", function(self)
      S.setCatFlag("de_cat_checked", self:GetChecked() and true or false)
      refreshBag()
    end)
    f.openBtn:Show()
  elseif id == "wga_discard" then
    f.hint:SetText("勾选哪些物品会出现在「丢弃」分类里。规则看卖店、拍卖和分解预估。")
    showChecks(f, "包含命中丢弃规则的物品", "包含已选中丢弃的物品", nil)
    f.opt1:SetChecked(S.catFlag("discard_cat_rule", true))
    f.opt2:SetChecked(S.catFlag("discard_cat_checked", true))
    f.opt1:SetScript("OnClick", function(self)
      S.setCatFlag("discard_cat_rule", self:GetChecked() and true or false)
      refreshBag()
    end)
    f.opt2:SetScript("OnClick", function(self)
      S.setCatFlag("discard_cat_checked", self:GetChecked() and true or false)
      refreshBag()
    end)
    f.silverLabel:ClearAllPoints()
    f.silverLabel:SetPoint("TOPLEFT", 14, -196)
    f.silverLabel:Show()
    f.goldBox:Show()
    f.silverUnit:Show()
    f.goldBox:SetText(tostring(S.discardSilver()))
    f.openBtn:Show()
    f.ruleBtn:Show()
  elseif id == "wga_buy" then
    f.hint:SetText("购买清单里的物品如果已经在背包中，会出现在「购买」分类里。")
    showChecks(f, "包含背包里已有的购买清单物品", nil, nil)
    f.opt1:SetChecked(S.catFlag("buy_cat_bag", true))
    f.opt1:SetScript("OnClick", function(self)
      S.setCatFlag("buy_cat_bag", self:GetChecked() and true or false)
      refreshBag()
    end)
    f.openBtn:Show()
  elseif custom then
    f.hint:SetText("修改这个自定义分类的名称和搜索。")
    showChecks(f, nil, nil, nil)
    f.nameLabel:Show()
    f.nameBox:Show()
    f.searchLabel:Show()
    f.searchBox:Show()
    local cat = prof.custom_categories[id]
    f.nameBox:SetText(cat.name or "")
    f.searchBox:SetText(cat.search or "")
    f.bgrBtn:Show()
  else
    f.hint:SetText("可以隐藏这个分类，或打开 Baganator 继续改搜索和顺序。")
    showChecks(f, nil, nil, nil)
    f.bgrBtn:Show()
  end
  f:Show()
end

local function makeSettingsButton(header)
  local btn = CreateFrame("Button", nil, header)
  btn:SetSize(32, 16)
  btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  btn.label:SetPoint("CENTER")
  btn.label:SetText("设置")
  btn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("设置「" .. categoryTitle(self.categoryId) .. "」", 1, 1, 1)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  btn:SetScript("OnClick", function(self)
    if self.categoryId then WGA.ShowBagCategorySettings(self.categoryId) end
  end)
  return btn
end

local function placeOnHeader(header, id)
  local btn = buttons[header]
  if not btn then
    btn = makeSettingsButton(header)
    buttons[header] = btn
  end
  btn.categoryId = id
  local parent = header.GetParent and header:GetParent() or header
  btn:SetParent(parent)
  btn:ClearAllPoints()
  local anchor = header
  if header.GetFontString then
    local ok, fs = pcall(header.GetFontString, header)
    if ok and fs then anchor = fs end
  end
  btn:SetPoint("LEFT", anchor, "RIGHT", 3, 0)
  local level = 1
  if header.GetFrameLevel then
    local ok, n = pcall(header.GetFrameLevel, header)
    if ok and tonumber(n) then level = tonumber(n) end
  end
  btn:SetFrameLevel(level + 8)
  if frameHidden(header) then
    btn:Hide()
  else
    btn:Show()
  end
end

local function hideUnused(seen)
  for header, btn in pairs(buttons) do
    if not seen[header] then
      btn:Hide()
    end
  end
end

local function walk(frame, seen, depth)
  if not frame or depth > 12 then return end
  if frameHidden(frame) then return end
  local id = categoryIdOf(frame)
  if id and frame.GetObjectType then
    local ok, kind = pcall(frame.GetObjectType, frame)
    if ok and kind == "Button" then
      placeOnHeader(frame, id)
      seen[frame] = true
    end
  end
  if frame.GetChildren then
    local children = {}
    local ok = pcall(function()
      children = { frame:GetChildren() }
    end)
    if ok then
      for idx = 1, #children do
        walk(children[idx], seen, depth + 1)
      end
    end
  end
end

function WGA.BaganatorCategoryLabel(source)
  if type(source) ~= "string" or source == "" then return nil end
  local bag = bagFrame()
  if not bag then return nil end
  local name = bag.GetName and bag:GetName() or ""
  if type(name) == "string" and name:find("SingleView", 1, true) then return nil end
  local found
  local function seek(frame, depth)
    if found or not frame or depth > 12 or frameHidden(frame) then return end
    if categoryIdOf(frame) == source then
      found = frame
      return
    end
    if frame.GetChildren then
      local children = {}
      local ok = pcall(function()
        children = { frame:GetChildren() }
      end)
      if ok then
        for i = 1, #children do
          seek(children[i], depth + 1)
        end
      end
    end
  end
  seek(bag, 0)
  return found
end

function WGA.ShowBagSettings()
  if WGA.ShowBagList then
    WGA.ShowBagList("settings")
    return
  end
  local f = ensurePanel()
  f.categoryId = "bag"
  f.title:SetText("设置")
  f.hint:SetText("出售、分解、丢弃、购买分别收哪些物品。改完立即作用到背包分类。")
  f.hideCheck:Hide()
  if f.hideCheck.label then f.hideCheck.label:Hide() end
  f.silverLabel:Hide()
  f.goldBox:Hide()
  f.silverUnit:Hide()
  f.nameLabel:Hide()
  f.nameBox:Hide()
  f.searchLabel:Hide()
  f.searchBox:Hide()
  f.bgrBtn:Hide()
  f.ruleBtn:Hide()
  showChecks(f, "出售：带「卖」标记或已选中", "分解：全部可分解装备", "丢弃：命中规则或已选中", "购买：背包里已有的清单物品")
  f.opt1:SetChecked(S.catFlag("sell_cat_marked", true) or S.catFlag("sell_cat_checked", true))
  f.opt2:SetChecked(S.catFlag("de_cat_all", true))
  f.opt3:SetChecked(S.catFlag("discard_cat_rule", true) or S.catFlag("discard_cat_checked", true))
  f.opt4:SetChecked(S.catFlag("buy_cat_bag", true))
  f.opt1:SetScript("OnClick", function(self)
    local on = self:GetChecked() and true or false
    S.setCatFlag("sell_cat_marked", on)
    S.setCatFlag("sell_cat_checked", on)
    refreshBag()
  end)
  f.opt2:SetScript("OnClick", function(self)
    S.setCatFlag("de_cat_all", self:GetChecked() and true or false)
    refreshBag()
  end)
  f.opt3:SetScript("OnClick", function(self)
    local on = self:GetChecked() and true or false
    S.setCatFlag("discard_cat_rule", on)
    S.setCatFlag("discard_cat_checked", on)
    refreshBag()
  end)
  f.opt4:SetScript("OnClick", function(self)
    S.setCatFlag("buy_cat_bag", self:GetChecked() and true or false)
    refreshBag()
  end)
  f.silverLabel:ClearAllPoints()
  f.silverLabel:SetPoint("TOPLEFT", 14, -224)
  f.silverLabel:Show()
  f.goldBox:Show()
  f.silverUnit:Show()
  f.goldBox:SetText(tostring(S.discardSilver()))
  f.openBtn:Show()
  f.openBtn.label:SetText("打开清单")
  f.openBtn:SetScript("OnClick", function()
    if WGA.ShowBagList then WGA.ShowBagList() end
  end)
  f:Show()
end

function WGA.RefreshBagCategorySettings()
  hideUnused({})
end

local function watchBags()
  hideUnused({})
end

function WGA.InitBagCategorySettings()
  if WGA._bagCategorySettingsReady then return end
  WGA._bagCategorySettingsReady = true
  if S and S.ensureDB then S.ensureDB() end
  ensurePanel()
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("PLAYER_LOGIN")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  pcall(frame.RegisterEvent, frame, "BAG_OPEN")
  frame:SetScript("OnEvent", function()
    watchBags()
    if C_Timer and C_Timer.After then
      C_Timer.After(0.1, function()
        WGA.RefreshBagCategorySettings()
      end)
    end
  end)
  watchBags()
end
