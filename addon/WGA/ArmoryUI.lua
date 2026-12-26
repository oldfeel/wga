--[[ 角色纸娃娃：图标 + 名称/装等/描述 + 悬停 tip（观感参考角色面板 / 桌面 Paperdoll）]]

WGA = WGA or {}
local Theme = WGA.Theme
local Widgets = WGA.Widgets

local SLOT_LABEL = {
  HEAD = "头部", NECK = "颈部", SHOULDER = "肩部", BACK = "背部",
  CHEST = "胸部", SHIRT = "衬衣", TABARD = "战袍", WRIST = "手腕",
  HANDS = "手", WAIST = "腰部", LEGS = "腿部", FEET = "脚",
  FINGER1 = "手指", FINGER2 = "手指", TRINKET1 = "饰品", TRINKET2 = "饰品",
  MAINHAND = "主手", OFFHAND = "副手", SHIELD = "盾牌", HOLDABLE = "副手物品", RELIC = "圣物",
}

WGA.ARMORY_LEFT = { "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "SHIRT", "TABARD", "WRIST" }
WGA.ARMORY_RIGHT = { "HANDS", "WAIST", "LEGS", "FEET", "FINGER1", "FINGER2", "TRINKET1", "TRINKET2" }
WGA.ARMORY_WEAPONS = { "MAINHAND", "OFFHAND", "RELIC" }
WGA.SLOT_LABEL = SLOT_LABEL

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

local function qColor(q)
  return QUALITY_RGB[tonumber(q) or 1] or QUALITY_RGB[1]
end

-- 装备等级取不到的日志（同一物品只记一次，写入 WGADB.debug.ui_log 供下次核对）
local ilvlFailLogged = {}

local function logIlvlMissing(item, attempts, link)
  if type(item) ~= "table" then return end
  local key = tostring(item.item_id or item.name or "?")
  if ilvlFailLogged[key] then return end
  ilvlFailLogged[key] = true
  if not link and type(item.item_id) == "number" then
    link = ("item:%d"):format(item.item_id)
  end
  local msg = string.format("装备等级取不到 slot=%s link=%s name=%s 已试=%s",
    tostring(item.slot or "?"), tostring(link or "-"), tostring(item.name or "?"),
    table.concat(attempts or {}, "，"))
  if WGA.EnchantUiLog then WGA.EnchantUiLog("ilvl", msg) end
end

local function resolveIconTexture(item)
  if type(item) ~= "table" then return nil end
  local fid = tonumber(item.icon_file_id)
  if fid and fid > 0 then return fid end
  local icon = item.icon
  if type(icon) == "number" and icon > 0 then return icon end
  if type(icon) == "string" and icon ~= "" then
    if icon:match("^%d+$") then return tonumber(icon) end
    if icon:find("\\") or icon:find("Interface") then return icon end
    return "Interface\\Icons\\" .. icon
  end
  local id = tonumber(item.item_id)
  if id and id > 0 then
    if C_Item and C_Item.GetItemIconByID then
      local ok, tex = pcall(C_Item.GetItemIconByID, id)
      if ok and tex then return tex end
    end
    if GetItemIcon then
      local ok, tex = pcall(GetItemIcon, id)
      if ok and tex then return tex end
    end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function tipColor(c)
  if type(c) ~= "table" then return 1, 1, 1 end
  local r = tonumber(c.r) or 1
  local g = tonumber(c.g) or 1
  local b = tonumber(c.b) or 1
  -- 快照里常见 0–255
  if r > 1 or g > 1 or b > 1 then
    return r / 255, g / 255, b / 255
  end
  return r, g, b
end

-- 取当前 GameTooltip 的文本行：用来判断原生 tip 是否真的生成了内容
-- 兼容两套行数接口（GetNumLines / NumLines）；都没有时按左列字体串有没有文本来推断
local function tipTextLines()
  local lines = {}
  local n
  if GameTooltip and GameTooltip.GetNumLines then
    local ok, v = pcall(GameTooltip.GetNumLines, GameTooltip)
    if ok and tonumber(v) then n = tonumber(v) end
  end
  if not n and GameTooltip and GameTooltip.NumLines then
    local ok, v = pcall(GameTooltip.NumLines, GameTooltip)
    if ok and tonumber(v) then n = tonumber(v) end
  end
  if not n then
    n = 0
    for i = 1, 20 do
      local fs = _G["GameTooltipTextLeft" .. i]
      local t = fs and fs:GetText() or nil
      if t and t ~= "" then n = i end
    end
  end
  for i = 1, n do
    local fs = _G["GameTooltipTextLeft" .. i]
    lines[i] = fs and fs:GetText() or ""
  end
  return lines, n
end

-- 原生 tip 至少要有「名字 + 物品等级/类型 + 属性」三行，只有一两行说明客户端没生成出来
local function tipLooksComplete(lines, n)
  if not n or n < 3 then return false end
  return type(lines[1]) == "string" and lines[1] ~= ""
end

-- 把原生 tip 的首行改成完整名字（SetItemByID 只知道基础名，随机后缀前缀只在链接里）
local function patchTipFirstName(text, quality)
  if not (GameTooltip and type(text) == "string" and text ~= "") then return end
  local fs = _G["GameTooltipTextLeft1"]
  if not fs then return end
  local qc = qColor(quality)
  pcall(function()
    fs:SetText(text)
    fs:SetTextColor(qc[1], qc[2], qc[3])
  end)
  local rs = _G["GameTooltipTextRight1"]
  if rs then pcall(function() rs:SetText("") end) end
end

local function showItemTooltip(owner, item, slot)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  if type(item) ~= "table" or (not item.name and not item.item_id) then
    GameTooltip:SetText(SLOT_LABEL[slot] or slot or "空槽", 0.7, 0.7, 0.7)
    GameTooltip:Show()
    return
  end
  local fullName = tostring(item.name or "")
  local shown = false

  -- 1) 完整物品链接优先（随机后缀/词缀前缀只存在于链接里）；生成后必须校验行数，
  --    本客户端 SetHyperlink 可能返回成功但只给出一两行，这种要回退
  local link = item.link
  if type(link) == "string" and link:find("Hitem:") and GameTooltip.SetHyperlink then
    GameTooltip:ClearLines()
    local okCall, ret = pcall(function() return GameTooltip:SetHyperlink(link) end)
    if okCall and ret ~= false then
      local lines, n = tipTextLines()
      shown = tipLooksComplete(lines, n)
      -- 原生 tip 若只给出基础名（缺词缀前缀），用快照里的完整名补上
      if shown and fullName ~= "" and lines[1] ~= fullName and fullName:find(lines[1], 1, true) then
        patchTipFirstName(fullName, item.quality)
      end
    end
  end

  -- 2) 快照采集到的整段 tip（装备扫描时含伤害/护甲/属性），首行用完整名字
  if not shown then
    local lines = item.tooltip_lines
    if type(lines) == "table" and #lines >= 3 then
      GameTooltip:ClearLines()
      local hasIlvl = false
      for _, line in ipairs(lines) do
        if tostring(line.left or ""):find("物品等级") then
          hasIlvl = true
          break
        end
      end
      for i, line in ipairs(lines) do
        local left = tostring(line.left or "")
        local right = tostring(line.right or "")
        local r, g, b = tipColor(line.color)
        if i == 1 and fullName ~= "" then left = fullName end
        if right ~= "" then
          GameTooltip:AddDoubleLine(left, right, r, g, b, r, g, b)
        else
          GameTooltip:AddLine(left, r, g, b, true)
        end
        if i == 1 and not hasIlvl and item.item_level then
          GameTooltip:AddLine("物品等级 " .. tostring(item.item_level), 1, 0.82, 0)
        end
      end
      shown = true
    end
  end

  -- 3) 按 item_id 让客户端生成原生 tip（SetItemByID，没有该接口时用 item:id 的 SetHyperlink），
  --    再把首行补成完整名字
  if not shown then
    local id = tonumber(item.item_id)
    if id then
      local okCall = false
      if GameTooltip.SetItemByID then
        GameTooltip:ClearLines()
        okCall = pcall(function() GameTooltip:SetItemByID(id) end)
      elseif GameTooltip.SetHyperlink then
        GameTooltip:ClearLines()
        local built = ("item:%d"):format(id)
        okCall = pcall(function() GameTooltip:SetHyperlink(built) end)
      end
      if okCall then
        local lines, n = tipTextLines()
        if tipLooksComplete(lines, n) then
          patchTipFirstName(fullName, item.quality)
          shown = true
        end
      end
    end
  end

  -- 4) 都没有：名字 + 装备等级 + 类型，至少不留空白
  if not shown then
    GameTooltip:ClearLines()
    local qc = qColor(item.quality)
    GameTooltip:AddLine(fullName ~= "" and fullName or "?", qc[1], qc[2], qc[3])
    if item.item_level then
      GameTooltip:AddLine("物品等级 " .. tostring(item.item_level), 1, 0.82, 0)
    end
    if item.desc and item.desc ~= "" then
      GameTooltip:AddLine(tostring(item.desc), 0.7, 0.7, 0.7, true)
    end
  end
  local tm = item.transmog
  if type(tm) == "table" then
    if tm.is_hidden then
      GameTooltip:AddLine("幻化：隐藏", 0.6, 0.6, 0.6)
    elseif tm.name and tm.name ~= "" then
      GameTooltip:AddLine("幻化 → " .. tostring(tm.name), 0.6, 0.8, 1)
    end
  end
  GameTooltip:Show()
end

--- side: "left" | "right" | "weapon"
function WGA.CreateArmorySlot(parent, slot, side)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(side == "weapon" and 150 or 200, 40)
  row:EnableMouse(true)
  row._slot = slot
  row._side = side or "right"

  local iconBg = row:CreateTexture(nil, "BACKGROUND")
  iconBg:SetSize(36, 36)
  iconBg:SetColorTexture(0.05, 0.07, 0.1, 1)

  local border = row:CreateTexture(nil, "BORDER")
  border:SetSize(38, 38)
  border:SetColorTexture(0.4, 0.4, 0.4, 1)
  row.border = border

  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(32, 32)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.icon = icon

  -- 装备等级角标：压在图标右下角，金色 + 描边/阴影，浅色图标上也清晰
  local ilvlFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  local ilvlFont, ilvlSize = ilvlFs:GetFont()
  if ilvlFont then ilvlFs:SetFont(ilvlFont, ilvlSize, "OUTLINE") end
  ilvlFs:SetJustifyH("RIGHT")
  ilvlFs:SetWordWrap(false)
  ilvlFs:SetTextColor(1, 0.82, 0)
  ilvlFs:SetShadowColor(0, 0, 0, 1)
  ilvlFs:SetShadowOffset(1, -1)
  ilvlFs:Hide()
  row.ilvlFs = ilvlFs

  -- 装备行只显示装备名字：部位由装备位本身表达，副行（子类型 · 装备位）不再显示
  local slotFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  slotFs:SetText(SLOT_LABEL[slot] or slot)
  Theme:ApplyText(slotFs, "muted")
  slotFs:Hide()
  row.slotFs = slotFs

  local nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameFs:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
  nameFs:SetWordWrap(false)
  row.nameFs = nameFs

  local descFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  descFs:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
  descFs:SetWordWrap(false)
  Theme:ApplyText(descFs, "muted")
  descFs:Hide()
  row.descFs = descFs

  if side == "weapon" then
    -- 武器排：图标贴格位左侧，名称紧随其后；两者作为一组由 LayoutWeapon 在格位内居中
    border:SetPoint("LEFT", 0, 0)
    iconBg:SetPoint("CENTER", border, "CENTER")
    icon:SetPoint("CENTER", border, "CENTER")
    slotFs:SetPoint("TOPLEFT", border, "TOPRIGHT", 6, 0)
    nameFs:SetPoint("LEFT", border, "RIGHT", 6, 0)
    nameFs:SetWidth(80)
    descFs:SetPoint("TOPLEFT", nameFs, "BOTTOMLEFT", 0, -1)
  elseif side == "left" then
    border:SetPoint("RIGHT", 0, 0)
    iconBg:SetPoint("CENTER", border, "CENTER")
    icon:SetPoint("CENTER", border, "CENTER")
    slotFs:SetPoint("TOPRIGHT", border, "TOPLEFT", -6, 0)
    nameFs:SetPoint("RIGHT", border, "LEFT", -6, 0)
    nameFs:SetPoint("LEFT", row, "LEFT", 0, 0)
    descFs:SetPoint("TOPRIGHT", nameFs, "BOTTOMRIGHT", 0, -1)
    descFs:SetPoint("LEFT", row, "LEFT", 0, 0)
  else
    border:SetPoint("LEFT", 0, 0)
    iconBg:SetPoint("CENTER", border, "CENTER")
    icon:SetPoint("CENTER", border, "CENTER")
    slotFs:SetPoint("TOPLEFT", border, "TOPRIGHT", 6, 0)
    nameFs:SetPoint("LEFT", border, "RIGHT", 6, 0)
    nameFs:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    descFs:SetPoint("TOPLEFT", nameFs, "BOTTOMLEFT", 0, -1)
    descFs:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  end

  ilvlFs:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -2)

  row:SetScript("OnEnter", function(self)
    showItemTooltip(self, self._item, self._slot)
  end)
  row:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  --- 武器排：图标 + 名称作为一组在当前格位内水平居中（格位宽度变化时重排）
  function row:LayoutWeapon()
    if self._side ~= "weapon" then return end
    local rowW = self:GetWidth() or 0
    if rowW <= 0 then return end
    local nameW = 0
    if self.nameFs and self.nameFs.GetStringWidth then
      local ok, w = pcall(self.nameFs.GetStringWidth, self.nameFs)
      nameW = ok and tonumber(w) or 0
    end
    local maxName = math.max(0, rowW - 38 - 6 - 12)
    if nameW > maxName then nameW = maxName end
    local groupW = 38 + (nameW > 0 and (6 + nameW) or 0)
    local x = math.max(0, (rowW - groupW) / 2)
    self.border:ClearAllPoints()
    self.border:SetPoint("LEFT", self, "LEFT", x, 0)
    if self.nameFs then
      self.nameFs:ClearAllPoints()
      self.nameFs:SetPoint("LEFT", self.border, "RIGHT", 6, 0)
      self.nameFs:SetWidth(math.max(1, nameW))
    end
  end

  function row:SetItem(item)
    self._item = item
    local empty = not (item and (item.name or item.item_id))
    if empty then
      self.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
      self.icon:SetDesaturated(true)
      self.border:SetColorTexture(0.35, 0.35, 0.35, 1)
      self.nameFs:SetText("空")
      Theme:ApplyText(self.nameFs, "muted")
      self.ilvlFs:SetText("")
      self.ilvlFs:Hide()
      self.descFs:SetText("")
      self:SetAlpha(0.55)
      self:LayoutWeapon()
      return
    end
    self:SetAlpha(1)
    self.icon:SetDesaturated(false)
    local tex = resolveIconTexture(item)
    if tex then
      self.icon:SetTexture(tex)
    else
      self.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    local qc = qColor(item.quality)
    self.border:SetColorTexture(qc[1], qc[2], qc[3], 1)
    self.nameFs:SetText(tostring(item.name or "?"))
    local ilvl = tonumber(item.item_level)
    local attempts, link
    if (not ilvl or ilvl <= 0) and type(WGA.ResolveItemLevel) == "function" then
      -- 快照里可能没存 item_level（旧版只在 GetDetailedItemLevelInfo 存在时采）→ 渲染时补取
      ilvl, attempts, link = WGA.ResolveItemLevel(item)
      if ilvl and ilvl > 0 then item.item_level = ilvl end
    end
    -- 装备等级只做图标角标，名字行只留装备名；取不到时不显示占位
    if ilvl and ilvl > 0 then
      self.ilvlFs:SetText(string.format("%d", ilvl))
      self.ilvlFs:Show()
    else
      self.ilvlFs:SetText("")
      self.ilvlFs:Hide()
      logIlvlMissing(item, attempts, link)
    end
    self.nameFs:SetTextColor(qc[1], qc[2], qc[3], 1)
    -- 副行（皮甲 · 胸部 等）不再显示；幻化等详情在悬停提示里
    self.descFs:SetText("")
    self.descFs:Hide()
    self:LayoutWeapon()
  end

  if side == "weapon" then
    row:SetScript("OnSizeChanged", function(self) self:LayoutWeapon() end)
  end

  row:SetItem(nil)
  return row
end

function WGA.BuildArmoryDoll(parent)
  local doll = CreateFrame("Frame", nil, parent)
  doll.slots = {}
  local parentW = parent and parent.GetWidth and parent:GetWidth() or 0
  if parentW and parentW > 420 then
    doll:SetWidth(parentW)
  end

  local leftCol = CreateFrame("Frame", nil, doll)
  leftCol:SetWidth(210)
  leftCol:SetPoint("TOPLEFT", 0, 0)
  local y = 0
  for _, slot in ipairs(WGA.ARMORY_LEFT) do
    local row = WGA.CreateArmorySlot(leftCol, slot, "left")
    row:SetPoint("TOPLEFT", 0, y)
    row:SetPoint("TOPRIGHT", 0, y)
    doll.slots[slot] = row
    y = y - 42
  end
  leftCol:SetHeight(math.abs(y))

  local rightCol = CreateFrame("Frame", nil, doll)
  rightCol:SetWidth(210)
  rightCol:SetPoint("TOPRIGHT", 0, 0)
  y = 0
  for _, slot in ipairs(WGA.ARMORY_RIGHT) do
    local row = WGA.CreateArmorySlot(rightCol, slot, "right")
    row:SetPoint("TOPLEFT", 0, y)
    row:SetPoint("TOPRIGHT", 0, y)
    doll.slots[slot] = row
    y = y - 42
  end
  rightCol:SetHeight(math.abs(y))

  local center = CreateFrame("Frame", nil, doll)
  center:SetPoint("TOPLEFT", leftCol, "TOPRIGHT", 8, -8)
  center:SetPoint("TOPRIGHT", rightCol, "TOPLEFT", -8, -8)
  center:SetHeight(math.max(110, (leftCol:GetHeight() or 336) - 8))

  doll.centerName = center:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  doll.centerName:SetPoint("TOP", 0, 0)
  doll.centerName:SetJustifyH("CENTER")
  Theme:ApplyText(doll.centerName, "text")

  doll.centerSub = center:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  doll.centerSub:SetPoint("TOP", doll.centerName, "BOTTOM", 0, -6)
  doll.centerSub:SetJustifyH("CENTER")
  Theme:ApplyText(doll.centerSub, "muted")

  doll.centerLv = center:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  doll.centerLv:SetPoint("TOP", doll.centerSub, "BOTTOM", 0, -8)
  doll.centerLv:SetJustifyH("CENTER")
  Theme:ApplyText(doll.centerLv, "text")
  if WGA.AttachCharPreview then WGA.AttachCharPreview(doll, center) end

  local weaponRow = CreateFrame("Frame", nil, doll)
  weaponRow:SetPoint("TOPLEFT", leftCol, "BOTTOMLEFT", 0, -8)
  weaponRow:SetPoint("TOPRIGHT", rightCol, "BOTTOMRIGHT", 0, -8)
  weaponRow:SetHeight(44)
  -- 武器 / 副手 / 远程：整排居中并平分宽度（父级宽度确定后再排，避免固定宽度偏左）
  local weaponGap = 8
  local weaponRows = {}
  for _, slot in ipairs(WGA.ARMORY_WEAPONS) do
    local row = WGA.CreateArmorySlot(weaponRow, slot, "weapon")
    doll.slots[slot] = row
    weaponRows[#weaponRows + 1] = row
  end
  local function layoutWeaponRow()
    local width = weaponRow:GetWidth() or 0
    if width <= 0 or #weaponRows == 0 then return end
    local unit = (width - weaponGap * (#weaponRows - 1)) / #weaponRows
    if unit <= 0 then unit = width / #weaponRows end
    local x = 0
    for _, row in ipairs(weaponRows) do
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", weaponRow, "TOPLEFT", x, 0)
      row:SetWidth(unit)
      row:SetHeight(40)
      x = x + unit + weaponGap
    end
  end
  weaponRow:SetScript("OnSizeChanged", layoutWeaponRow)
  layoutWeaponRow()

  doll:SetHeight((leftCol:GetHeight() or 0) + 90)

  function doll:SetEquipment(equipment, character)
    self._lastEquipment = equipment
    self._lastCharacter = character
    local map = {}
    if type(equipment) == "table" then
      for _, e in pairs(equipment) do
        if type(e) == "table" and type(e.slot) == "string" then
          map[e.slot] = e
        end
      end
    end
    local n = 0
    for slot, row in pairs(self.slots) do
      local item = map[slot]
      row:SetItem(item)
      if item and item.name then n = n + 1 end
    end
    local c = character or {}
    local name = c.name or ""
    local realm = c.realm or ""
    self.centerName:SetText(name ~= "" and (name .. (realm ~= "" and (" - " .. realm) or "")) or "")
    local bits = {}
    if c.race and c.race ~= "" then bits[#bits + 1] = c.race end
    if c.class and c.class ~= "" then bits[#bits + 1] = c.class end
    if c.spec and c.spec ~= "" then bits[#bits + 1] = c.spec end
    self.centerSub:SetText(table.concat(bits, " · "))
    if c.level or c.item_level then
      self.centerLv:SetText(string.format("Lv%s · ilvl %s", tostring(c.level or "?"), tostring(c.item_level or "?")))
    else
      self.centerLv:SetText("")
    end
    -- 附魔标记：仅在查看本角色时由附魔模块贴上（见 EnchantCharUI.lua）
    if WGA.UpdateEnchantMarkers then
      pcall(WGA.UpdateEnchantMarkers, self, c)
    end
    if WGA.RefreshCharPreview then
      pcall(WGA.RefreshCharPreview, self, equipment, c)
    end
    return n
  end

  -- 物品数据晚到（GET_ITEM_INFO_RECEIVED）时重绘，避免首帧取不到装备等级后角标一直空着
  local infoPending = false
  local infoEvent = CreateFrame("Frame")
  infoEvent:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  infoEvent:SetScript("OnEvent", function()
    -- 窗口关掉后子框 IsShown 仍可能为真，必须看 IsVisible，否则物品信息一到就重绘整页
    local visible = doll.IsVisible and doll:IsVisible() or doll:IsShown()
    if infoPending or not doll._lastEquipment or not visible then return end
    infoPending = true
    local function run()
      infoPending = false
      local still = doll.IsVisible and doll:IsVisible() or doll:IsShown()
      if doll._lastEquipment and still then
        doll:SetEquipment(doll._lastEquipment, doll._lastCharacter)
      end
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(0, run)
    else
      run()
    end
  end)

  return doll
end
