--[[ 列表成员槽：公会活动 / 寻求组队共用 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local MAX_LIST_MEMBER_ICONS = 8
local MEMBER_ICON_SIZE = 22
local ROLE_SUMMARY_THRESHOLD = 5 -- 超过此人数改为 T/N/DPS 数量汇总

local CLASS_FILE_CN = {
  ["战士"] = "WARRIOR",
  ["圣骑士"] = "PALADIN",
  ["猎人"] = "HUNTER",
  ["潜行者"] = "ROGUE",
  ["盗贼"] = "ROGUE",
  ["牧师"] = "PRIEST",
  ["死亡骑士"] = "DEATHKNIGHT",
  ["萨满祭司"] = "SHAMAN",
  ["萨满"] = "SHAMAN",
  ["法师"] = "MAGE",
  ["术士"] = "WARLOCK",
  ["武僧"] = "MONK",
  ["德鲁伊"] = "DRUID",
  ["恶魔猎手"] = "DEMONHUNTER",
  ["唤魔师"] = "EVOKER",
}

local CLASS_ICON_COORDS = {
  WARRIOR     = { 0, 0.25, 0, 0.25 },
  MAGE        = { 0.25, 0.49609375, 0, 0.25 },
  ROGUE       = { 0.49609375, 0.7421875, 0, 0.25 },
  DRUID       = { 0.7421875, 0.98828125, 0, 0.25 },
  HUNTER      = { 0, 0.25, 0.25, 0.5 },
  SHAMAN      = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST      = { 0.49609375, 0.7421875, 0.25, 0.5 },
  WARLOCK     = { 0.7421875, 0.98828125, 0.25, 0.5 },
  PALADIN     = { 0, 0.25, 0.5, 0.75 },
  DEATHKNIGHT = { 0.25, 0.49609375, 0.5, 0.75 },
  MONK        = { 0.49609375, 0.7421875, 0.5, 0.75 },
  DEMONHUNTER = { 0.7421875, 0.98828125, 0.5, 0.75 },
  EVOKER      = { 0, 0.25, 0.75, 1 },
}

local ROLE_ATLAS_LARGE = {
  tank = "groupfinder-icon-role-large-tank",
  healer = "groupfinder-icon-role-large-heal",
  dps = "groupfinder-icon-role-large-dps",
}
local ROLE_ATLAS_TINY = {
  tank = "roleicon-tiny-tank",
  healer = "roleicon-tiny-healer",
  dps = "roleicon-tiny-dps",
}
local ROLE_BLIZZ = { tank = "TANK", healer = "HEALER", dps = "DAMAGER" }
local ROLE_CN = { tank = "坦克", healer = "治疗", dps = "输出" }

local M = {
  BG = {
    signed_party = { 0.24, 0.61, 0.43, 0.55 },
    signed_only = { 0.16, 0.20, 0.26, 0.92 },
    party_only = { 0.22, 0.45, 0.62, 0.55 },
  },
  MAX = MAX_LIST_MEMBER_ICONS,
}

local function classFileToken(className)
  if type(className) ~= "string" or className == "" then return nil end
  if CLASS_FILE_CN[className] then return CLASS_FILE_CN[className] end
  local upper = className:upper()
  if CLASS_ICON_COORDS[upper] then return upper end
  if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[upper] then return upper end
  return nil
end

local function classIconCoords(file)
  if not file then return nil end
  if CLASS_ICON_COORDS[file] then return CLASS_ICON_COORDS[file] end
  if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file] then return CLASS_ICON_TCOORDS[file] end
  return nil
end

local function normalizeRoleId(role)
  local r = tostring(role or "")
  local low = r:lower()
  if low == "tank" or r == "坦克" or low == "TANK" then return "tank" end
  if low == "healer" or low == "heal" or r == "治疗" or low == "HEALER" then return "healer" end
  if low == "dps" or low == "damage" or low == "damager" or r == "伤害" or r == "输出" then return "dps" end
  if r:upper() == "TANK" then return "tank" end
  if r:upper() == "HEALER" then return "healer" end
  if r:upper() == "DAMAGER" or r:upper() == "DPS" then return "dps" end
  return "dps"
end

local function atlasExists(name)
  if type(name) ~= "string" or name == "" then return false end
  if type(C_Texture) == "table" and C_Texture.GetAtlasInfo then
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
  end
  return false
end

local function roleSheetCoords(roleId)
  local blizz = ROLE_BLIZZ[roleId]
  if not blizz then return nil end
  if type(GetTexCoordsForRole) == "function" then
    local ok, l, r, t, b = pcall(GetTexCoordsForRole, blizz)
    if ok and type(l) == "number" and type(r) == "number" then
      return l, r, t, b
    end
  end
  local cell = 67 / 256
  if roleId == "tank" then
    return 0, cell, cell, cell * 2
  elseif roleId == "healer" then
    return cell, cell * 2, 0, cell
  end
  return cell, cell * 2, cell, cell * 2
end

local function safeTexReset(tex)
  if not tex then return end
  if tex.SetVertexColor then pcall(tex.SetVertexColor, tex, 1, 1, 1, 1) end
  if tex.SetDesaturated then pcall(tex.SetDesaturated, tex, false) end
end

local function applyRoleIcon(tex, roleId)
  if not tex then return end
  roleId = normalizeRoleId(roleId)
  if not ROLE_BLIZZ[roleId] then
    tex:Hide()
    return
  end
  tex:Show()
  safeTexReset(tex)
  if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
  if tex.SetAtlas then
    local large = ROLE_ATLAS_LARGE[roleId]
    if large and atlasExists(large) then
      if pcall(tex.SetAtlas, tex, large) then return end
    end
    local tiny = ROLE_ATLAS_TINY[roleId]
    if tiny and atlasExists(tiny) then
      if pcall(tex.SetAtlas, tex, tiny) then return end
    end
  end
  local l, r, t, b = roleSheetCoords(roleId)
  if l then
    tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-ROLES")
    tex:SetTexCoord(l, r, t, b)
    return
  end
  local blizz = ROLE_BLIZZ[roleId]
  if blizz and type(GetTexCoordsForRoleSmallCircle) == "function" then
    local ok, a, b2, c, d = pcall(GetTexCoordsForRoleSmallCircle, blizz)
    if ok and type(a) == "number" then
      tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
      tex:SetTexCoord(a, b2, c, d)
      return
    end
  end
  tex:Hide()
end

local function applyClassIcon(tex, className, classFile)
  if not tex then return end
  tex:Show()
  safeTexReset(tex)
  local file = classFileToken(classFile) or classFileToken(className)
  local coords = classIconCoords(file)
  if file and coords then
    tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    return
  end
  if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
  local color = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
  if color then
    tex:SetColorTexture(color.r or 0.5, color.g or 0.5, color.b or 0.5, 1)
  elseif Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(tex, "button")
  else
    tex:SetColorTexture(0.2, 0.25, 0.32, 1)
  end
end

local function formatIlvl(v)
  local n = tonumber(v)
  if not n then return nil end
  if math.floor(n) == n then return tostring(math.floor(n)) end
  return string.format("%.1f", n)
end

function M.kind(m)
  if not m then return "signed_only" end
  if m.partyOnly or (m.inParty and m.partyOnly) then return "party_only" end
  if m.inParty then return "signed_party" end
  return "signed_only"
end

function M.slotBg(slot, m)
  if not slot then return end
  if not slot.slotBg then
    local bg = slot:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    slot.slotBg = bg
  end
  local c = M.BG[M.kind(m)] or M.BG.signed_only
  slot.slotBg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  slot.slotBg:Show()
end

local SLOT_W = 52
local SLOT_GAP = 2

local function layoutListMemberSlot(slot, showName)
  if not slot then return end
  local sz = MEMBER_ICON_SIZE
  slot:SetSize(SLOT_W, showName and 62 or 50)
  if slot.classTex then
    slot.classTex:SetSize(sz, sz)
    slot.classTex:ClearAllPoints()
    slot.classTex:SetPoint("TOP", -((sz + 2) / 2), -2)
  end
  if slot.roleTex then
    slot.roleTex:SetSize(sz, sz)
    slot.roleTex:ClearAllPoints()
    slot.roleTex:SetPoint("TOP", ((sz + 2) / 2), -2)
  end
  if slot.crown then
    slot.crown:SetSize(11, 11)
    slot.crown:ClearAllPoints()
    slot.crown:SetPoint("TOPLEFT", slot.classTex or slot, "TOPLEFT", -3, 3)
  end
  local y = -(sz + 2)
  if slot.nameFs then
    slot.nameFs:ClearAllPoints()
    if showName then
      slot.nameFs:SetPoint("TOP", slot, "TOP", 0, y)
      slot.nameFs:SetWidth(SLOT_W)
      slot.nameFs:SetJustifyH("CENTER")
      if slot.nameFs.SetWordWrap then slot.nameFs:SetWordWrap(false) end
      slot.nameFs:Show()
      y = y - 12
    else
      slot.nameFs:Hide()
    end
  end
  if slot.metaFs then
    slot.metaFs:ClearAllPoints()
    slot.metaFs:SetPoint("TOP", slot, "TOP", 0, y)
    slot.metaFs:SetWidth(SLOT_W)
    slot.metaFs:SetJustifyH("CENTER")
    if slot.metaFs.SetWordWrap then slot.metaFs:SetWordWrap(false) end
  end
end

local function safeTipText(v)
  if v == nil then return "" end
  local ok, s = pcall(tostring, v)
  if ok and type(s) == "string" and s ~= "" then return s end
  return ""
end

local function wireMemberSlot(slot)
  if not slot then return end
  slot:EnableMouse(true)
  slot:RegisterForClicks("LeftButtonUp")
  slot:SetScript("OnClick", function(self)
    local m = self._member
    if not m or m.name == nil or m.name == "" then return end
    if WGA.OpenCharacterFromActivity then
      WGA.OpenCharacterFromActivity(m.name, m.realm, {
        class = m.class,
        class_file = m.class_file,
        level = m.level,
        item_level = m.item_level,
        role = m.role,
      })
    end
  end)
  slot:SetScript("OnEnter", function(self)
    local m = self._member
    if not m or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    -- 与原版一致：保密名字直接 SetText，客户端会画出来
    local titled = false
    if m.name ~= nil and m.name ~= "" then
      titled = pcall(GameTooltip.SetText, GameTooltip, m.name, 1, 1, 1)
    end
    if not titled then
      GameTooltip:SetText(m.isHost and "队长" or "队员", 1, 1, 1)
    end
    local bits = {}
    if m.class ~= nil and m.class ~= "" then
      if not pcall(GameTooltip.AddLine, GameTooltip, m.class, 0.75, 0.8, 0.85) then
        local classTxt = safeTipText(m.classPlain or m.class)
        if classTxt ~= "" then bits[#bits + 1] = classTxt end
      else
        -- class 已单独成行；下面继续拼职责等级
      end
    end
    local rid = normalizeRoleId(m.role)
    if rid and ROLE_CN[rid] then bits[#bits + 1] = ROLE_CN[rid] end
    if tonumber(m.level) then bits[#bits + 1] = "Lv" .. tostring(math.floor(tonumber(m.level))) end
    local il = formatIlvl(m.item_level)
    if il then bits[#bits + 1] = "装等" .. il end
    if m.isHost then bits[#bits + 1] = "队长" end
    if #bits > 0 then
      pcall(GameTooltip.AddLine, GameTooltip, table.concat(bits, " · "), 0.75, 0.8, 0.85)
    end
    GameTooltip:Show()
  end)
  slot:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
end

function M.ensureListMemberIcons(rowBtn)
  if not rowBtn or not Widgets then return {} end
  if rowBtn.memberIcons then
    for _, slot in ipairs(rowBtn.memberIcons) do
      if not slot.nameFs and Widgets then
        slot.nameFs = Widgets:Text(slot, "small", "", "text")
      end
      layoutListMemberSlot(slot, rowBtn._memberShowName)
      wireMemberSlot(slot)
      slot:SetFrameLevel((rowBtn:GetFrameLevel() or 1) + 8)
    end
    return rowBtn.memberIcons
  end
  rowBtn.memberIcons = {}
  for i = 1, MAX_LIST_MEMBER_ICONS do
    local slot = CreateFrame("Button", nil, rowBtn)
    slot:SetFrameLevel((rowBtn:GetFrameLevel() or 1) + 8)
    slot.classTex = slot:CreateTexture(nil, "ARTWORK")
    slot.roleTex = slot:CreateTexture(nil, "OVERLAY")
    if slot.roleTex.SetDrawLayer then slot.roleTex:SetDrawLayer("OVERLAY", 7) end
    local crown = slot:CreateTexture(nil, "OVERLAY")
    crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    crown:Hide()
    slot.crown = crown
    slot.nameFs = Widgets:Text(slot, "small", "", "text")
    slot.metaFs = Widgets:Text(slot, "small", "", "muted")
    layoutListMemberSlot(slot, false)
    wireMemberSlot(slot)
    rowBtn.memberIcons[i] = slot
  end
  rowBtn.memberMore = Widgets:Text(rowBtn, "small", "", "muted")
  rowBtn.memberMore:Hide()
  return rowBtn.memberIcons
end

local function setMemberName(fs, name)
  if not fs then return false end
  if name == nil or name == "" then
    fs:SetText("")
    fs:Hide()
    return false
  end
  -- 原版做法：保密字符串直接交给字体画
  if pcall(fs.SetText, fs, name) then
    fs:Show()
    return true
  end
  local plain = safeTipText(name)
  if plain ~= "" then
    fs:SetText(plain)
    fs:Show()
    return true
  end
  fs:SetText("")
  fs:Hide()
  return false
end

local ROLE_SUMMARY_ORDER = { "tank", "healer", "dps" }
local ROLE_SUMMARY_LABEL = { tank = "T", healer = "N", dps = "DPS" }

local function ensureRoleSummary(rowBtn)
  if rowBtn.roleSummary then return rowBtn.roleSummary end
  local wrap = CreateFrame("Frame", nil, rowBtn)
  wrap:SetHeight(24)
  wrap.cells = {}
  local prev
  for i, rid in ipairs(ROLE_SUMMARY_ORDER) do
    local cell = CreateFrame("Frame", nil, wrap)
    cell:SetHeight(24)
    if prev then
      cell:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    else
      cell:SetPoint("LEFT", 0, 0)
    end
    local countFs
    if Widgets and Widgets.Text then
      countFs = Widgets:Text(cell, "small", "0", "text")
    else
      countFs = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    end
    countFs:SetPoint("LEFT", 0, 0)
    countFs:SetJustifyH("LEFT")
    local icon = cell:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", countFs, "RIGHT", 3, 0)
    cell.countFs = countFs
    cell.icon = icon
    cell.roleId = rid
    wrap.cells[i] = cell
    prev = cell
  end
  rowBtn.roleSummary = wrap
  return wrap
end

local function countRoles(members)
  local tank, heal, dps = 0, 0, 0
  for _, m in ipairs(members) do
    local rid = normalizeRoleId(m and m.role)
    if rid == "tank" then
      tank = tank + 1
    elseif rid == "healer" then
      heal = heal + 1
    else
      dps = dps + 1
    end
  end
  return { tank = tank, healer = heal, dps = dps }
end

local function paintRoleSummary(rowBtn, members, rightPad)
  local icons = M.ensureListMemberIcons(rowBtn)
  for i = 1, MAX_LIST_MEMBER_ICONS do
    local slot = icons[i]
    if slot then
      slot._member = nil
      slot:Hide()
    end
  end
  if rowBtn.memberMore then rowBtn.memberMore:Hide() end

  local counts = countRoles(members)
  local wrap = ensureRoleSummary(rowBtn)
  local totalW = 0
  local prev
  for i, rid in ipairs(ROLE_SUMMARY_ORDER) do
    local cell = wrap.cells[i]
    local n = counts[rid] or 0
    local label = ROLE_SUMMARY_LABEL[rid] or ""
    cell.countFs:SetText(label .. tostring(n))
    applyRoleIcon(cell.icon, rid)
    cell.icon:Show()
    local textW = 24
    if cell.countFs.GetStringWidth then
      textW = math.max(16, math.ceil(cell.countFs:GetStringWidth() or 16))
    end
    local cellW = textW + 3 + 16
    cell:SetWidth(cellW)
    cell:ClearAllPoints()
    if prev then
      cell:SetPoint("LEFT", prev, "RIGHT", 8, 0)
      totalW = totalW + 8 + cellW
    else
      cell:SetPoint("LEFT", 0, 0)
      totalW = cellW
    end
    cell:Show()
    prev = cell
  end
  wrap:SetWidth(math.max(1, totalW))
  wrap:ClearAllPoints()
  wrap:SetPoint("RIGHT", rowBtn, "RIGHT", -rightPad, 1)
  wrap:Show()
  return rightPad + totalW + 8
end

--- opts.noBg = true 时不画三色底；opts.showName = true 时槽下显示名字（与原版一致）
function M.paintRowMembers(rowBtn, members, rightPad, opts)
  if not rowBtn then return rightPad or 8 end
  members = type(members) == "table" and members or {}
  rightPad = tonumber(rightPad) or 8
  opts = type(opts) == "table" and opts or {}
  local noBg = opts.noBg and true or false
  local showName = opts.showName and true or false
  rowBtn._memberShowName = showName
  local total = #members

  -- 人数过多：改成 T数+图标 / N数+图标 / DPS数+图标
  if total > ROLE_SUMMARY_THRESHOLD then
    return paintRoleSummary(rowBtn, members, rightPad)
  end
  if rowBtn.roleSummary then rowBtn.roleSummary:Hide() end

  local icons = M.ensureListMemberIcons(rowBtn)
  local slotW, gap = SLOT_W, SLOT_GAP
  local showN = math.min(total, MAX_LIST_MEMBER_ICONS)
  for i = 1, MAX_LIST_MEMBER_ICONS do
    local slot = icons[i]
    if i <= showN then
      local m = members[i]
      slot._member = m
      slot:ClearAllPoints()
      slot:SetPoint("RIGHT", rowBtn, "RIGHT", -rightPad - (showN - i) * (slotW + gap), 1)
      layoutListMemberSlot(slot, showName)
      if noBg then
        if slot.slotBg then slot.slotBg:Hide() end
      else
        M.slotBg(slot, m)
      end
      applyClassIcon(slot.classTex, m.classPlain or m.class, m.class_file)
      local rid = normalizeRoleId(m.role)
      if rid and ROLE_BLIZZ[rid] then
        applyRoleIcon(slot.roleTex, rid)
        slot.roleTex:Show()
      else
        slot.roleTex:Hide()
      end
      if slot.crown then
        if m.isHost then slot.crown:Show() else slot.crown:Hide() end
      end
      if showName then
        setMemberName(slot.nameFs, m.name)
      elseif slot.nameFs then
        slot.nameFs:Hide()
      end
      local lv = tonumber(m.level)
      local il = formatIlvl(m.item_level)
      local bits = {}
      if lv then bits[#bits + 1] = tostring(math.floor(lv)) end
      if il then bits[#bits + 1] = il end
      if slot.metaFs then
        if #bits > 0 then
          slot.metaFs:SetText(table.concat(bits, " | "))
          slot.metaFs:Show()
        else
          slot.metaFs:SetText("")
          slot.metaFs:Hide()
        end
      end
      slot:Show()
    else
      slot._member = nil
      slot:Hide()
    end
  end
  if rowBtn.memberMore then
    if total > MAX_LIST_MEMBER_ICONS then
      rowBtn.memberMore:ClearAllPoints()
      if icons[1] then
        rowBtn.memberMore:SetPoint("RIGHT", icons[1], "LEFT", -4, 0)
      end
      rowBtn.memberMore:SetText("+" .. tostring(total - MAX_LIST_MEMBER_ICONS))
      rowBtn.memberMore:Show()
    else
      rowBtn.memberMore:Hide()
    end
  end
  return rightPad + showN * (slotW + gap) + 8
end

M.applyClassIcon = applyClassIcon
M.applyRoleIcon = applyRoleIcon
M.classFileToken = classFileToken
M.normalizeRoleId = normalizeRoleId
M.formatIlvl = formatIlvl

WGA.MemberPaint = M
