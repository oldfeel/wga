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

-- 成员行底色统一来自 Theme（每个皮肤一套角色色），这里只按状态映射角色名
local BG_ROLE = {
  signed_party = "memberSignedParty",
  signed_only = "memberSignedOnly",
  party_only = "memberPartyOnly",
}
local BG_FALLBACK = {
  signed_party = { 0.24, 0.61, 0.43, 0.55 },
  signed_only = { 0.16, 0.20, 0.26, 0.92 },
  party_only = { 0.22, 0.45, 0.62, 0.55 },
}

local M = {
  MAX = MAX_LIST_MEMBER_ICONS,
}

function M.bg(kind)
  local c = Theme and Theme:Color(BG_ROLE[kind] or "memberSignedOnly")
  return c or BG_FALLBACK[kind] or BG_FALLBACK.signed_only
end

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
  local c = M.bg(M.kind(m))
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

local function classColorRGB(className, classFile)
  local file = classFileToken(classFile) or classFileToken(className)
  if not file then return 1, 0.92, 0.7 end
  local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
  if type(c) == "table" then
    return c.r or 1, c.g or 1, c.b or 1
  end
  if type(C_ClassColor) == "table" and type(C_ClassColor.GetClassColor) == "function" then
    local ok, color = pcall(C_ClassColor.GetClassColor, file)
    if ok and type(color) == "table" then
      return color.r or 1, color.g or 1, color.b or 1
    end
  end
  return 1, 0.92, 0.7
end

local function classColorHex(className, classFile)
  local file = classFileToken(classFile) or classFileToken(className)
  if WGA.ChatClassColorHex and file then
    return WGA.ChatClassColorHex(file)
  end
  local r, g, b = classColorRGB(className, classFile)
  return string.format("%02x%02x%02x",
    math.floor(r * 255 + 0.5),
    math.floor(g * 255 + 0.5),
    math.floor(b * 255 + 0.5))
end

local TIP_ICON = 20
local TIP_SCALE = 1.12
local TIP_LINE_H = TIP_ICON + 8
local tipScaled = false

local function beginMemberTooltip(owner, anchor)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_CURSOR")
  GameTooltip:ClearLines()
  if GameTooltip.SetScale then
    GameTooltip:SetScale(TIP_SCALE)
    tipScaled = true
  end
end

local function padTooltipLineHeights()
  if not GameTooltip or not GameTooltip.NumLines then return end
  local n = GameTooltip:NumLines() or 0
  for i = 2, n do
    local left = _G["GameTooltipTextLeft" .. i]
    local right = _G["GameTooltipTextRight" .. i]
    if left and left.SetHeight then left:SetHeight(TIP_LINE_H) end
    if right and right.SetHeight then right:SetHeight(TIP_LINE_H) end
  end
end

local function endMemberTooltip()
  if not GameTooltip then return end
  padTooltipLineHeights()
  GameTooltip:Show()
  padTooltipLineHeights()
end

local function resetMemberTooltipScale()
  if tipScaled and GameTooltip and GameTooltip.SetScale then
    GameTooltip:SetScale(1)
    tipScaled = false
  end
end

local function texCoordMarkup(path, size, l, r, t, b, sheet)
  sheet = sheet or 256
  size = size or TIP_ICON
  return string.format(
    "|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t",
    path, size, size, sheet, sheet,
    math.floor(l * sheet + 0.5),
    math.floor(r * sheet + 0.5),
    math.floor(t * sheet + 0.5),
    math.floor(b * sheet + 0.5)
  )
end

local function classIconMarkup(className, classFile, size)
  local file = classFileToken(classFile) or classFileToken(className)
  local coords = classIconCoords(file)
  if not coords then return "" end
  return texCoordMarkup(
    "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES",
    size or TIP_ICON,
    coords[1], coords[2], coords[3], coords[4],
    256
  )
end

local function roleIconMarkup(role, size)
  local roleId = normalizeRoleId(role)
  if not ROLE_BLIZZ[roleId] then return "" end
  local l, r, t, b = roleSheetCoords(roleId)
  if not l then return "" end
  return texCoordMarkup("Interface\\LFGFrame\\UI-LFG-ICON-ROLES", size or TIP_ICON, l, r, t, b, 256)
end

local function leaderIconMarkup(size)
  size = size or TIP_ICON
  return string.format("|TInterface\\GroupFrame\\UI-Group-LeaderIcon:%d:%d|t", size, size)
end

local function memberRightMarkup(m)
  if not m then return "" end
  -- 原版：等级 + 职责图标，不显示职业图标
  local parts = {}
  if tonumber(m.level) then
    parts[#parts + 1] = "Lvl " .. tostring(math.floor(tonumber(m.level)))
  end
  local roleMk = roleIconMarkup(m.role, TIP_ICON)
  if roleMk ~= "" then parts[#parts + 1] = roleMk end
  return table.concat(parts, " ")
end

local function memberLeftPrefix(m)
  if not m or not m.isHost then return "" end
  return leaderIconMarkup(TIP_ICON) .. " "
end

local function addMemberTooltipRow(m, index)
  if not m or not GameTooltip then return end
  local fallback = m.isHost and "队长" or ("队员" .. tostring(index or 1))
  local plain = safeTipText(m.namePlain or m.name)
  local cr, cg, cb = classColorRGB(m.classPlain or m.class, m.class_file)
  local hex = classColorHex(m.classPlain or m.class, m.class_file)
  local prefix = memberLeftPrefix(m)
  local right = memberRightMarkup(m)
  local ok = false
  if plain ~= "" then
    local left = prefix .. string.format("|cff%s%s|r", hex, plain)
    if right ~= "" then
      ok = pcall(GameTooltip.AddDoubleLine, GameTooltip, left, right, 1, 1, 1, 1, 1, 1)
    else
      ok = pcall(GameTooltip.AddLine, GameTooltip, left, 1, 1, 1)
    end
  end
  if not ok and m.name ~= nil and m.name ~= "" then
    -- 保密名：队长图标单独一行，名字用职业色
    if prefix ~= "" then
      pcall(GameTooltip.AddLine, GameTooltip, prefix, 1, 1, 1)
    end
    if right ~= "" then
      ok = pcall(GameTooltip.AddDoubleLine, GameTooltip, m.name, right, cr, cg, cb, 1, 1, 1)
    else
      ok = pcall(GameTooltip.AddLine, GameTooltip, m.name, cr, cg, cb)
    end
  end
  if not ok then
    local left = prefix .. fallback
    if right ~= "" then
      GameTooltip:AddDoubleLine(left, right, cr, cg, cb, 1, 1, 1)
    else
      GameTooltip:AddLine(left, cr, cg, cb)
    end
  end
end

local function showMemberDetailTooltip(owner, m)
  if not owner or not m or not GameTooltip then return end
  beginMemberTooltip(owner, "ANCHOR_CURSOR")
  addMemberTooltipRow(m, 1)
  endMemberTooltip()
end

local function addTooltipTextLine(line)
  if not line or not GameTooltip then return end
  local r, g, b = line.r or 1, line.g or 1, line.b or 1
  local wrap = line.wrap and true or false
  if line.secret then
    pcall(GameTooltip.AddLine, GameTooltip, line.text, r, g, b, wrap)
    return
  end
  local text = tostring(line.text or "")
  if text == "" then return end
  GameTooltip:AddLine(text, r, g, b, wrap)
end

local function showMembersListTooltip(owner, members, title, anchor, opts)
  if not owner or not GameTooltip then return end
  members = type(members) == "table" and members or {}
  opts = type(opts) == "table" and opts or {}
  beginMemberTooltip(owner, anchor or "ANCHOR_CURSOR")
  local head = title
  if type(head) ~= "string" or head == "" then
    head = string.format("队员 %d 人", #members)
  end
  GameTooltip:SetText(head, 1, 1, 1)
  local pre = opts.preLines
  if type(pre) == "table" then
    for i = 1, #pre do
      addTooltipTextLine(pre[i])
    end
  end
  local maxLines = 20
  for i = 1, math.min(#members, maxLines) do
    addMemberTooltipRow(members[i], i)
  end
  if #members > maxLines then
    GameTooltip:AddLine("…共 " .. tostring(#members) .. " 人", 0.6, 0.6, 0.6)
  elseif #members == 0 then
    GameTooltip:AddLine("暂无队员详情", 0.6, 0.6, 0.6)
  end
  endMemberTooltip()
end

-- 双列悬停：左活动详情 / 右成员列表
local dualTip
local DUAL_PAD = 10
local DUAL_GAP = 14
local DUAL_LEFT_W_MIN = 160
local DUAL_LEFT_W_MAX = 260 -- 说明过长时换行，避免整框过宽
local DUAL_RIGHT_W_MIN = 160
local DUAL_RIGHT_W_MAX = 420
local DUAL_LINE = 18
local DUAL_TITLE_H = 22
local DUAL_MAX_NOTE_H = 280

local function utf8Len(s)
  if type(s) ~= "string" or s == "" then return 0 end
  if type(strlenutf8) == "function" then
    local ok, n = pcall(strlenutf8, s)
    if ok and type(n) == "number" then return n end
  end
  local n = 0
  for _ in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
    n = n + 1
  end
  return n
end

local function measureWrappedHeight(fs, text, width, lineH)
  lineH = lineH or DUAL_LINE
  width = width or DUAL_LEFT_W_MIN
  text = tostring(text or "")
  if text == "" then return lineH end
  fs:SetWidth(width)
  if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 50) end
  if fs.SetWordWrap then fs:SetWordWrap(true) end
  if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
  -- 先给够高度再量，避免被单行高度裁掉
  fs:SetHeight(DUAL_MAX_NOTE_H)
  local h = 0
  if fs.GetStringHeight then
    h = tonumber(fs:GetStringHeight()) or 0
  end
  if h < lineH + 1 then
    -- 回退：按字符数估行数（中文无空格也能换行估高）
    local chars = utf8Len(text)
    local perLine = math.max(10, math.floor(width / 8))
    local lines = 1
    for _ in string.gmatch(text, "\n") do
      lines = lines + 1
    end
    lines = math.max(lines, math.ceil(chars / perLine))
    h = lines * lineH
  end
  h = math.max(lineH, math.ceil(h) + 2)
  if h > DUAL_MAX_NOTE_H then h = DUAL_MAX_NOTE_H end
  return h
end

local function measurePlainLineWidth(fs, text)
  text = tostring(text or "")
  if text == "" then return 0 end
  fs:SetWidth(DUAL_LEFT_W_MAX * 2)
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
  local w = 0
  if fs.GetStringWidth then
    w = tonumber(fs:GetStringWidth()) or 0
  end
  if w < 1 then
    w = utf8Len(text) * 8
  end
  return math.ceil(w)
end

local function ensureDualTip()
  if dualTip then return dualTip end
  local f = CreateFrame("Frame", "WGAListingDualTip", UIParent, "BackdropTemplate")
  f:SetFrameStrata("TOOLTIP")
  f:SetFrameLevel(200)
  f:SetClampedToScreen(true)
  f:EnableMouse(false)
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    if Theme and Theme.RegisterPaper then
      Theme:RegisterPaper(f, "panel")
    else
      f:SetBackdropColor(0.1, 0.13, 0.18, 0.97)
      f:SetBackdropBorderColor(0.2, 0.25, 0.32, 1)
    end
  end
  local title = f:CreateFontString(nil, "OVERLAY", (Theme and Theme.fonts and Theme.fonts.heading) or "GameFontNormal")
  title:SetPoint("TOPLEFT", DUAL_PAD, -DUAL_PAD)
  title:SetJustifyH("LEFT")
  if Theme and Theme.ApplyText then Theme:ApplyText(title, "text") end
  f.titleFs = title

  local sep = f:CreateTexture(nil, "ARTWORK")
  if Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(sep, "border")
  else
    sep:SetColorTexture(0.3, 0.36, 0.42, 0.7)
  end
  sep:SetWidth(1)
  f.sep = sep

  f.leftLines = {}
  f.rightMemberRows = {}
  local rightHead = f:CreateFontString(nil, "OVERLAY", (Theme and Theme.fonts and Theme.fonts.small) or "GameFontNormalSmall")
  rightHead:SetJustifyH("LEFT")
  f.rightHeadFs = rightHead
  local rightFoot = f:CreateFontString(nil, "OVERLAY", (Theme and Theme.fonts and Theme.fonts.small) or "GameFontNormalSmall")
  rightFoot:SetJustifyH("LEFT")
  f.rightFootFs = rightFoot
  f:Hide()
  dualTip = f
  return f
end

local function acquireLeftLine(tip, i)
  local fs = tip.leftLines[i]
  if fs then return fs end
  fs = tip:CreateFontString(nil, "OVERLAY", (Theme and Theme.fonts and Theme.fonts.small) or "GameFontNormalSmall")
  fs:SetJustifyH("LEFT")
  fs:SetJustifyV("TOP")
  if fs.SetWordWrap then fs:SetWordWrap(true) end
  if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
  tip.leftLines[i] = fs
  return fs
end

local DUAL_MEMBER_H = 20
local DUAL_ROLE_SZ = 16

-- 原版样式：队长皇冠 + 职业色名字 | Lvl · 职责图标（右对齐）；无职业图标
local function acquireRightMemberRow(tip, i)
  tip.rightMemberRows = tip.rightMemberRows or {}
  local row = tip.rightMemberRows[i]
  if row then return row end
  row = CreateFrame("Frame", nil, tip)
  row:SetHeight(DUAL_MEMBER_H)
  local crown = row:CreateTexture(nil, "OVERLAY")
  crown:SetSize(12, 12)
  crown:SetPoint("LEFT", 0, 0)
  crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
  crown:Hide()
  row.crown = crown
  local roleTex = row:CreateTexture(nil, "ARTWORK")
  roleTex:SetSize(DUAL_ROLE_SZ, DUAL_ROLE_SZ)
  roleTex:SetPoint("RIGHT", 0, 0)
  row.roleTex = roleTex
  local levelFs = row:CreateFontString(nil, "OVERLAY", (Theme and Theme.fonts and Theme.fonts.small) or "GameFontNormalSmall")
  levelFs:SetPoint("RIGHT", roleTex, "LEFT", -4, 0)
  levelFs:SetJustifyH("RIGHT")
  levelFs:SetTextColor(0.72, 0.72, 0.72, 1)
  row.levelFs = levelFs
  local nameFs = row:CreateFontString(nil, "OVERLAY", (Theme and Theme.fonts and Theme.fonts.small) or "GameFontNormalSmall")
  nameFs:SetJustifyH("LEFT")
  if nameFs.SetWordWrap then nameFs:SetWordWrap(false) end
  row.nameFs = nameFs
  tip.rightMemberRows[i] = row
  return row
end

local function paintRightMemberRow(row, m, index)
  if not row then return end
  local fallback = (m and m.isHost) and "队长" or ("队员" .. tostring(index or 1))
  local host = m and m.isHost
  if row.crown then
    if host then row.crown:Show() else row.crown:Hide() end
  end
  row.nameFs:ClearAllPoints()
  if host then
    row.nameFs:SetPoint("LEFT", row.crown, "RIGHT", 2, 0)
  else
    row.nameFs:SetPoint("LEFT", 0, 0)
  end
  local cr, cg, cb = classColorRGB(m and (m.classPlain or m.class), m and m.class_file)
  local plain = safeTipText(m and (m.namePlain or m.name))
  local named = false
  if m and m.name ~= nil and m.name ~= "" then
    named = pcall(row.nameFs.SetText, row.nameFs, m.name)
  end
  if not named then
    row.nameFs:SetText(plain ~= "" and plain or fallback)
  end
  row.nameFs:SetTextColor(cr, cg, cb, 1)
  local lv = tonumber(m and m.level)
  if lv then
    row.levelFs:SetText("Lvl " .. tostring(math.floor(lv)))
    row.levelFs:Show()
  else
    row.levelFs:SetText("")
    row.levelFs:Hide()
  end
  local rid = m and normalizeRoleId(m.role)
  if rid and ROLE_BLIZZ[rid] then
    applyRoleIcon(row.roleTex, rid)
    row.roleTex:Show()
  else
    row.roleTex:Hide()
  end
  row:Show()
end

local function measureRightMemberRowWidth(row)
  if not row then return DUAL_RIGHT_W_MIN end
  local w = 0
  if row.crown and row.crown:IsShown() then
    w = w + 12 + 2
  end
  local nw = 0
  if row.nameFs and row.nameFs.GetStringWidth then
    nw = tonumber(row.nameFs:GetStringWidth()) or 0
  end
  w = w + nw + 8
  if row.levelFs and row.levelFs:IsShown() and row.levelFs.GetStringWidth then
    w = w + (tonumber(row.levelFs:GetStringWidth()) or 0) + 4
  end
  if row.roleTex and row.roleTex:IsShown() then
    w = w + DUAL_ROLE_SZ
  end
  return math.ceil(w)
end

local function positionDualTip(tip, owner)
  owner = owner or tip._owner
  tip:ClearAllPoints()
  if owner and owner.GetParent then
    -- 锚在行右侧，避免跟鼠标叠在行上导致 OnLeave 闪退
    tip:SetPoint("LEFT", owner, "RIGHT", 8, 0)
  else
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale() or 1
    tip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (x / scale) + 14, (y / scale) + 14)
  end
end

local function ownerStillHot(owner)
  if not owner then return false end
  if owner.IsShown and not owner:IsShown() then return false end
  if owner.IsMouseOver and owner:IsMouseOver() then return true end
  return false
end

local hideDualListingTooltip

local function showDualListingTooltip(owner, opts)
  opts = type(opts) == "table" and opts or {}
  local members = type(opts.members) == "table" and opts.members or {}
  local leftLines = type(opts.leftLines) == "table" and opts.leftLines or {}
  resetMemberTooltipScale()
  if GameTooltip then GameTooltip:Hide() end

  local tip = ensureDualTip()
  local titleText = opts.title
  if type(titleText) ~= "string" or titleText == "" then
    titleText = string.format("队伍 · %d 人", #members)
  end
  tip.titleFs:SetText(titleText)

  -- 左侧：先测自然宽度，再按定宽排版（超长说明在上限内换行）
  local leftW = DUAL_LEFT_W_MIN
  local leftIdx = 0
  for i = 1, #leftLines do
    local line = leftLines[i]
    if line then
      leftIdx = leftIdx + 1
      local fs = acquireLeftLine(tip, leftIdx)
      local text = line.text
      if line.secret then
        pcall(fs.SetText, fs, text)
      else
        fs:SetText(tostring(text or ""):gsub("\r\n", "\n"))
      end
      local need = measurePlainLineWidth(fs, tostring(text or ""))
      if line.wrap and need > DUAL_LEFT_W_MAX then
        need = DUAL_LEFT_W_MAX
      end
      if need + 2 > leftW then leftW = need + 2 end
    end
  end
  if leftW > DUAL_LEFT_W_MAX then leftW = DUAL_LEFT_W_MAX end
  if leftW < DUAL_LEFT_W_MIN then leftW = DUAL_LEFT_W_MIN end

  local leftTop = -DUAL_PAD - DUAL_TITLE_H
  local leftH = 0
  leftIdx = 0
  for i = 1, #leftLines do
    local line = leftLines[i]
    if line then
      leftIdx = leftIdx + 1
      local fs = acquireLeftLine(tip, leftIdx)
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", DUAL_PAD, leftTop - leftH)
      fs:SetWidth(leftW)
      local r, g, b = line.r or 1, line.g or 1, line.b or 1
      fs:SetTextColor(r, g, b, 1)
      if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, line.wrap and 50 or 1) end
      if fs.SetWordWrap then fs:SetWordWrap(line.wrap and true or false) end
      if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(line.wrap and true or false) end
      local text = line.text
      if line.secret then
        pcall(fs.SetText, fs, text)
      else
        fs:SetText(tostring(text or ""):gsub("\r\n", "\n"))
      end
      local h = DUAL_LINE
      if line.wrap then
        h = measureWrappedHeight(fs, tostring(text or ""), leftW, DUAL_LINE)
      end
      fs:SetHeight(h)
      fs:Show()
      leftH = leftH + h + 2
    end
  end
  for i = leftIdx + 1, #tip.leftLines do
    tip.leftLines[i]:Hide()
  end

  -- 右侧成员列自适应
  local maxMembers = 20
  local rightW = DUAL_RIGHT_W_MIN
  local shownN = math.min(#members, maxMembers)
  for i = 1, shownN do
    local row = acquireRightMemberRow(tip, i)
    paintRightMemberRow(row, members[i], i)
    local need = measureRightMemberRowWidth(row)
    if need > rightW then rightW = need end
  end
  tip.rightHeadFs:SetText(string.format("队员 %d 人", #members))
  if tip.rightHeadFs.GetStringWidth then
    local hw = tonumber(tip.rightHeadFs:GetStringWidth()) or 0
    if hw + 4 > rightW then rightW = math.ceil(hw + 4) end
  end
  if rightW > DUAL_RIGHT_W_MAX then rightW = DUAL_RIGHT_W_MAX end
  if rightW < DUAL_RIGHT_W_MIN then rightW = DUAL_RIGHT_W_MIN end

  local rightTop = leftTop
  local rightH = 0
  local rightColX = DUAL_PAD + leftW + DUAL_GAP
  local rightHead = tip.rightHeadFs
  rightHead:ClearAllPoints()
  rightHead:SetPoint("TOPLEFT", rightColX, rightTop)
  rightHead:SetWidth(rightW)
  rightHead:SetTextColor(0.7, 0.75, 0.8, 1)
  rightHead:SetHeight(DUAL_LINE)
  rightHead:Show()
  rightH = DUAL_LINE + 4

  local rowIdx = 0
  for i = 1, shownN do
    rowIdx = i
    local row = tip.rightMemberRows[i]
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", rightColX, rightTop - rightH)
    row:SetWidth(rightW)
    if row.nameFs then
      row.nameFs:SetPoint("RIGHT", row.levelFs, "LEFT", -8, 0)
    end
    rightH = rightH + DUAL_MEMBER_H + 2
  end
  local foot = tip.rightFootFs
  if #members > maxMembers then
    foot:ClearAllPoints()
    foot:SetPoint("TOPLEFT", rightColX, rightTop - rightH)
    foot:SetWidth(rightW)
    foot:SetTextColor(0.6, 0.6, 0.6, 1)
    foot:SetText("…共 " .. tostring(#members) .. " 人")
    foot:SetHeight(DUAL_LINE)
    foot:Show()
    rightH = rightH + DUAL_LINE + 2
  elseif #members == 0 then
    foot:ClearAllPoints()
    foot:SetPoint("TOPLEFT", rightColX, rightTop - rightH)
    foot:SetWidth(rightW)
    foot:SetTextColor(0.6, 0.6, 0.6, 1)
    foot:SetText("暂无队员详情")
    foot:SetHeight(DUAL_LINE)
    foot:Show()
    rightH = rightH + DUAL_LINE + 2
  else
    foot:Hide()
  end
  for i = rowIdx + 1, #(tip.rightMemberRows or {}) do
    tip.rightMemberRows[i]:Hide()
  end

  local bodyH = math.max(leftH, rightH, 40)
  local tipW = DUAL_PAD * 2 + leftW + DUAL_GAP + rightW
  local tipH = DUAL_PAD * 2 + DUAL_TITLE_H + bodyH
  tip.titleFs:SetWidth(leftW + DUAL_GAP + rightW)
  tip:SetSize(tipW, tipH)
  tip.sep:ClearAllPoints()
  tip.sep:SetPoint("TOP", tip, "TOPLEFT", DUAL_PAD + leftW + DUAL_GAP / 2, -DUAL_PAD - DUAL_TITLE_H + 2)
  tip.sep:SetPoint("BOTTOM", tip, "BOTTOMLEFT", DUAL_PAD + leftW + DUAL_GAP / 2, DUAL_PAD)
  tip.sep:Show()

  tip._owner = owner
  tip._panel = owner and owner.GetParent and owner:GetParent()
  -- 向上找到 LFG 面板（有 list 的容器）
  do
    local f = owner
    for _ = 1, 8 do
      if not f then break end
      if f.list then tip._panel = f break end
      f = f.GetParent and f:GetParent()
    end
  end
  positionDualTip(tip, owner)
  tip._hideAccum = 0
  tip:Show()
  tip:SetScript("OnUpdate", function(self, elapsed)
    self._hideAccum = (self._hideAccum or 0) + (elapsed or 0)
    if self._hideAccum < 0.08 then return end
    self._hideAccum = 0
    local panel = self._panel
    if panel and panel.IsShown and not panel:IsShown() then
      hideDualListingTooltip()
      return
    end
    if not ownerStillHot(self._owner) then
      hideDualListingTooltip()
    end
  end)
end

hideDualListingTooltip = function()
  if dualTip then
    dualTip:SetScript("OnUpdate", nil)
    dualTip:Hide()
    dualTip._owner = nil
    dualTip._panel = nil
  end
end

local function hideMemberTooltip()
  hideDualListingTooltip()
  resetMemberTooltipScale()
  if GameTooltip then GameTooltip:Hide() end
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
    showMemberDetailTooltip(self, self._member)
  end)
  slot:SetScript("OnLeave", function()
    hideMemberTooltip()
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
    -- 图标已表明职责，数量前不再写 T/N/DPS
    cell.countFs:SetText(tostring(n))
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
  -- 与标题行对齐（置顶），不垂直居中
  wrap:SetPoint("TOPRIGHT", rowBtn, "TOPRIGHT", -rightPad, -8)
  wrap._members = members
  -- 不单独弹「全部队员」提示，避免与行上双列详情叠两层
  wrap:EnableMouse(false)
  wrap:SetScript("OnEnter", nil)
  wrap:SetScript("OnLeave", nil)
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
  local noMeta = opts.noMeta and true or false
  local showLevel = opts.showLevel and true or false
  local alignTop = opts.alignTop and true or false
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
  local topY = alignTop and -6 or 0
  for i = 1, MAX_LIST_MEMBER_ICONS do
    local slot = icons[i]
    if i <= showN then
      local m = members[i]
      slot._member = m
      slot:ClearAllPoints()
      local xOff = -rightPad - (showN - i) * (slotW + gap)
      if alignTop or noMeta then
        slot:SetPoint("TOPRIGHT", rowBtn, "TOPRIGHT", xOff, topY)
      else
        slot:SetPoint("RIGHT", rowBtn, "RIGHT", xOff, 0)
      end
      layoutListMemberSlot(slot, showName)
      if noMeta then
        -- 行上已有双列详情：槽位不抢鼠标。showLevel 时图标下仍显示等级。
        slot:EnableMouse(false)
        if slot.nameFs then slot.nameFs:Hide() end
        if showLevel then
          slot:SetHeight(MEMBER_ICON_SIZE + 16)
        else
          -- 与标题同一行：只保留图标高度
          slot:SetHeight(MEMBER_ICON_SIZE + 2)
          if slot.metaFs then
            slot.metaFs:SetText("")
            slot.metaFs:Hide()
          end
          if slot.classTex then
            slot.classTex:ClearAllPoints()
            slot.classTex:SetPoint("LEFT", 2, 0)
          end
          if slot.roleTex then
            slot.roleTex:ClearAllPoints()
            slot.roleTex:SetPoint("LEFT", slot.classTex or slot, "RIGHT", 2, 0)
          end
        end
      else
        slot:EnableMouse(true)
      end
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
      if showName and not noMeta then
        setMemberName(slot.nameFs, m.name)
      elseif slot.nameFs then
        slot.nameFs:Hide()
      end
      if slot.metaFs and (not noMeta or showLevel) then
        local lv = tonumber(m.level)
        local shown = false
        if showLevel and noMeta then
          if lv then
            slot.metaFs:SetText(tostring(math.floor(lv)))
            shown = true
          elseif m.level ~= nil and m.level ~= "" then
            -- 保密等级交给字体直接画
            shown = pcall(slot.metaFs.SetText, slot.metaFs, m.level) and true or false
          end
        else
          local il = formatIlvl(m.item_level)
          local bits = {}
          if lv then bits[#bits + 1] = tostring(math.floor(lv)) end
          if il then bits[#bits + 1] = il end
          if #bits > 0 then
            slot.metaFs:SetText(table.concat(bits, " | "))
            shown = true
          end
        end
        if shown then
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
M.showMembersListTooltip = showMembersListTooltip
M.showDualListingTooltip = showDualListingTooltip
M.hideMemberTooltip = hideMemberTooltip

WGA.MemberPaint = M
