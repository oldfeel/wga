--[[ 角色纸娃娃：图标 + 名称/装等/描述 + 悬停 tip（观感参考角色面板 / 桌面 Paperdoll）]]

WGA = WGA or {}
local Theme = WGA.Theme
local Widgets = WGA.Widgets

local SLOT_LABEL = {
  HEAD = "头部", NECK = "颈部", SHOULDER = "肩部", BACK = "背部",
  CHEST = "胸部", SHIRT = "衬衣", TABARD = "战袍", WRIST = "手腕",
  HANDS = "手", WAIST = "腰部", LEGS = "腿部", FEET = "脚",
  FINGER1 = "手指", FINGER2 = "手指", TRINKET1 = "饰品", TRINKET2 = "饰品",
  MAINHAND = "主手", OFFHAND = "副手", RELIC = "圣物",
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

local function showItemTooltip(owner, item, slot)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  if type(item) ~= "table" or (not item.name and not item.item_id) then
    GameTooltip:SetText(SLOT_LABEL[slot] or slot or "空槽", 0.7, 0.7, 0.7)
    GameTooltip:Show()
    return
  end
  local lines = item.tooltip_lines
  if type(lines) == "table" and #lines > 0 then
    for i, line in ipairs(lines) do
      local left = tostring(line.left or "")
      local right = tostring(line.right or "")
      local r, g, b = tipColor(line.color)
      if right ~= "" then
        GameTooltip:AddDoubleLine(left, right, r, g, b, r, g, b)
      else
        GameTooltip:AddLine(left, r, g, b, true)
      end
      if i == 1 and item.item_level then
        GameTooltip:AddLine("物品等级 " .. tostring(item.item_level), 1, 0.82, 0)
      end
    end
  else
    local qc = qColor(item.quality)
    GameTooltip:AddLine(tostring(item.name or "?"), qc[1], qc[2], qc[3])
    if item.item_level then
      GameTooltip:AddLine("物品等级 " .. tostring(item.item_level), 1, 0.82, 0)
    end
    if item.desc and item.desc ~= "" then
      GameTooltip:AddLine(tostring(item.desc), 0.7, 0.7, 0.7, true)
    end
    local id = tonumber(item.item_id)
    if id and GameTooltip.SetItemByID then
      -- 若客户端能拉物品，优先用官方 tip 覆盖
      local ok = pcall(function() GameTooltip:SetItemByID(id) end)
      if not ok and GameTooltip.SetHyperlink then
        pcall(function() GameTooltip:SetHyperlink("item:" .. id) end)
      end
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

  local slotFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  slotFs:SetText(SLOT_LABEL[slot] or slot)
  Theme:ApplyText(slotFs, "muted")
  row.slotFs = slotFs

  local nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameFs:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
  nameFs:SetWordWrap(false)
  row.nameFs = nameFs

  local descFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  descFs:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
  descFs:SetWordWrap(false)
  Theme:ApplyText(descFs, "muted")
  row.descFs = descFs

  if side == "left" then
    border:SetPoint("RIGHT", 0, 0)
    iconBg:SetPoint("CENTER", border, "CENTER")
    icon:SetPoint("CENTER", border, "CENTER")
    slotFs:SetPoint("TOPRIGHT", border, "TOPLEFT", -6, 0)
    nameFs:SetPoint("RIGHT", border, "LEFT", -6, 2)
    nameFs:SetPoint("LEFT", row, "LEFT", 0, 2)
    descFs:SetPoint("TOPRIGHT", nameFs, "BOTTOMRIGHT", 0, -1)
    descFs:SetPoint("LEFT", row, "LEFT", 0, 0)
  else
    border:SetPoint("LEFT", 0, 0)
    iconBg:SetPoint("CENTER", border, "CENTER")
    icon:SetPoint("CENTER", border, "CENTER")
    slotFs:SetPoint("TOPLEFT", border, "TOPRIGHT", 6, 0)
    nameFs:SetPoint("LEFT", border, "RIGHT", 6, 2)
    nameFs:SetPoint("RIGHT", row, "RIGHT", 0, 2)
    descFs:SetPoint("TOPLEFT", nameFs, "BOTTOMLEFT", 0, -1)
    descFs:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  end

  row:SetScript("OnEnter", function(self)
    showItemTooltip(self, self._item, self._slot)
  end)
  row:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  function row:SetItem(item)
    self._item = item
    local empty = not (item and (item.name or item.item_id))
    if empty then
      self.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
      self.icon:SetDesaturated(true)
      self.border:SetColorTexture(0.35, 0.35, 0.35, 1)
      self.nameFs:SetText("空")
      Theme:ApplyText(self.nameFs, "muted")
      self.descFs:SetText("")
      self:SetAlpha(0.55)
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
    local label = tostring(item.name or "?")
    if item.item_level then
      label = label .. "  " .. tostring(item.item_level)
    end
    self.nameFs:SetText(label)
    self.nameFs:SetTextColor(qc[1], qc[2], qc[3], 1)
    local desc = item.desc or ""
    if type(item.transmog) == "table" and item.transmog.name and item.transmog.name ~= "" then
      desc = (desc ~= "" and (desc .. " · ") or "") .. "→ " .. tostring(item.transmog.name)
    end
    self.descFs:SetText(desc)
    Theme:ApplyText(self.descFs, "muted")
  end

  row:SetItem(nil)
  return row
end

function WGA.BuildArmoryDoll(parent)
  local doll = CreateFrame("Frame", nil, parent)
  doll.slots = {}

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
  center:SetPoint("TOPLEFT", leftCol, "TOPRIGHT", 8, -24)
  center:SetPoint("TOPRIGHT", rightCol, "TOPLEFT", -8, -24)
  center:SetHeight(110)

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

  local weaponRow = CreateFrame("Frame", nil, doll)
  weaponRow:SetPoint("TOPLEFT", leftCol, "BOTTOMLEFT", 0, -8)
  weaponRow:SetPoint("TOPRIGHT", rightCol, "BOTTOMRIGHT", 0, -8)
  weaponRow:SetHeight(44)
  local prev
  for i, slot in ipairs(WGA.ARMORY_WEAPONS) do
    local row = WGA.CreateArmorySlot(weaponRow, slot, "weapon")
    row:SetWidth(170)
    if i == 1 then
      row:SetPoint("LEFT", 0, 0)
    else
      row:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    end
    doll.slots[slot] = row
    prev = row
  end

  doll:SetHeight(leftCol:GetHeight() + 60)

  function doll:SetEquipment(equipment, character)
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
    return n
  end

  return doll
end
