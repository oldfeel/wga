--[[ 鼠标提示：职业色、公会、天赋、装等、GearScore。GearScore 算法与常见 GearScore 一致，便于对照。 ]]

local SLOT_MOD = {
  INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2.0,
  INVTYPE_WEAPONMAINHAND = 1.0, INVTYPE_WEAPONOFFHAND = 1.0, INVTYPE_RANGED = 0.3164,
  INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164, INVTYPE_SHIELD = 1.0,
  INVTYPE_WEAPON = 1.0, INVTYPE_HOLDABLE = 1.0, INVTYPE_HEAD = 1.0, INVTYPE_NECK = 0.5625,
  INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1.0, INVTYPE_ROBE = 1.0, INVTYPE_WAIST = 0.75,
  INVTYPE_LEGS = 1.0, INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75,
  INVTYPE_FINGER = 0.5625, INVTYPE_CLOAK = 0.5625,
}

local GS_FORMULA = {
  A = { [4] = { 91.4500, 0.6500 }, [3] = { 81.3750, 0.8125 }, [2] = { 73.0000, 1.0000 } },
  B = { [4] = { 26.0000, 1.2000 }, [3] = { 0.7500, 1.8000 }, [2] = { 8.0000, 2.0000 }, [1] = { 0.0000, 2.2500 } },
  C = { [4] = { 0.2500, 1.6275 } },
}

local GS_QUALITY = {
  { 200, 0.50, 0.50, 0.50 }, { 400, 1.00, 1.00, 1.00 }, { 600, 0.12, 0.81, 0.04 },
  { 800, 0.12, 0.40, 0.83 }, { 1000, 0.63, 0.20, 0.83 }, { 1200, 1.00, 0.63, 0.00 },
  { 1400, 0.92, 0.10, 0.10 },
}

local CLASS_ICON_COORDS = {
  WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 },
  ROGUE = { 0.49609375, 0.7421875, 0, 0.25 }, DRUID = { 0.7421875, 0.98828125, 0, 0.25 },
  HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
  PALADIN = { 0, 0.25, 0.5, 0.75 }, DEATHKNIGHT = { 0.25, 0.49609375, 0.5, 0.75 },
  MONK = { 0.49609375, 0.7421875, 0.5, 0.75 }, DEMONHUNTER = { 0.7421875, 0.98828125, 0.5, 0.75 },
  EVOKER = { 0, 0.25, 0.75, 1 },
}

local ROLE_SHEET = {
  TANK = { 0, 67 / 256, 67 / 256, 134 / 256 },
  HEALER = { 67 / 256, 134 / 256, 0, 67 / 256 },
  DAMAGER = { 67 / 256, 134 / 256, 67 / 256, 134 / 256 },
}

local cache = {}
local queue = {}
local queued = {}
local inspecting = nil
local inspectAt = 0
local hooksReady = false

local function ensureDB()
  WGADB = WGADB or {}
  if WGADB.mouse_tip == nil then WGADB.mouse_tip = true end
  return WGADB
end

function WGA.MouseTipOn()
  return ensureDB().mouse_tip and true or false
end

function WGA.SetMouseTip(on)
  ensureDB().mouse_tip = on and true or false
  return WGADB.mouse_tip
end

local function tacoTipOn()
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "TacoTip")
    if ok and loaded then return true end
  end
  if IsAddOnLoaded then
    local ok, loaded = pcall(IsAddOnLoaded, "TacoTip")
    if ok and loaded then return true end
  end
  return false
end

local function tipActive()
  return WGA.MouseTipOn() and not tacoTipOn()
end

local function secret(v)
  if type(v) == "nil" then return false end
  if type(issecretvalue) == "function" then
    local ok, yes = pcall(issecretvalue, v)
    if ok and yes then return true end
  end
  if type(canaccessvalue) == "function" then
    local ok, can = pcall(canaccessvalue, v)
    if ok and not can then return true end
  end
  return false
end

local function plainText(v)
  if type(v) ~= "string" or secret(v) or v == "" then return nil end
  return v
end

local function plainNumber(v)
  if secret(v) then return nil end
  return tonumber(v)
end

local function isSelf(unit)
  if type(unit) ~= "string" or secret(unit) then return false end
  if unit == "player" then return true end
  if type(UnitIsUnit) ~= "function" then return false end
  local ok, yes = pcall(UnitIsUnit, unit, "player")
  if ok and not secret(yes) and yes == true then return true end
  local okA, a = pcall(UnitGUID, unit)
  local okB, b = pcall(UnitGUID, "player")
  return okA and okB and plainText(a) ~= nil and plainText(a) == plainText(b)
end

local function gsColor(score, itemBand)
  score = tonumber(score) or 0
  if itemBand then score = score * 11.25 end
  if score > 1400 then score = 1400 end
  for i = 1, #GS_QUALITY do
    local lo = GS_QUALITY[i][1] - 200
    if score > lo and score <= GS_QUALITY[i][1] then
      return GS_QUALITY[i][2], GS_QUALITY[i][3], GS_QUALITY[i][4]
    end
  end
  return 0.50, 0.50, 0.50
end

local function getItemInfo(link)
  if type(link) ~= "string" or secret(link) then return nil end
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(fn) ~= "function" then return nil end
  local ok, name, itemLink, rarity, ilvl, _, _, _, _, equipLoc = pcall(fn, link)
  if not ok or type(itemLink) ~= "string" or secret(itemLink) then return nil end
  if secret(rarity) or secret(ilvl) or secret(equipLoc) then return nil end
  return {
    name = name, link = itemLink, rarity = tonumber(rarity), ilvl = tonumber(ilvl),
    equipLoc = (type(equipLoc) == "string" and not secret(equipLoc)) and equipLoc or nil,
  }
end

local function requestItem(link)
  if type(link) ~= "string" or secret(link) then return end
  local id = tonumber(link:match("item:(%d+)"))
  if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

local function itemScore(link)
  local info = getItemInfo(link)
  if not info then
    requestItem(link)
    return nil
  end
  local rarity, ilvl, equipLoc = info.rarity, info.ilvl, info.equipLoc
  if not rarity or not ilvl or not equipLoc or not SLOT_MOD[equipLoc] then return nil end
  local qualityScale = 1
  if rarity == 5 then
    qualityScale = 1.3
    rarity = 4
  elseif rarity == 1 or rarity == 0 then
    qualityScale = 0.005
    rarity = 2
  elseif rarity == 7 then
    rarity = 3
    ilvl = 187.05
  end
  local tableName = "A"
  if ilvl < 100 and rarity == 4 then tableName = "C"
  elseif ilvl < 168 and rarity == 4 then tableName = "B"
  elseif ilvl < 148 and rarity == 3 then tableName = "B"
  elseif ilvl < 138 and rarity == 2 then tableName = "B"
  elseif ilvl <= 120 then tableName = "B" end
  local row = GS_FORMULA[tableName] and GS_FORMULA[tableName][rarity]
  if not row or rarity < 2 or rarity > 4 then return nil end
  local score = math.floor(((ilvl - row[1]) / row[2]) * SLOT_MOD[equipLoc] * 1.8618 * qualityScale)
  if score < 0 then score = 0 end
  return score, info
end

local function displayItemLevel(link)
  if WGA.ResolveItemLevel then
    local n = WGA.ResolveItemLevel(link, link)
    n = tonumber(n)
    if n and n > 0 then return n end
  end
  local info = getItemInfo(link)
  if info and info.ilvl and info.ilvl > 0 then return info.ilvl end
  return nil
end

local function unitLink(unit, slot)
  if not GetInventoryItemLink then return nil end
  local ok, link = pcall(GetInventoryItemLink, unit, slot)
  if ok then return plainText(link) end
  return nil
end

local function scoreUnit(unit, classFile)
  local total, count, levelSum = 0, 0, 0
  local hunterMelee = 1
  if classFile == "HUNTER" and unitLink(unit, 18) then hunterMelee = 0.3164 end
  local mh, oh = unitLink(unit, 16), unitLink(unit, 17)
  local titan, offTitan = 1, 1
  if mh and oh then
    local mhInfo, ohInfo = getItemInfo(mh), getItemInfo(oh)
    if not mhInfo or not ohInfo then
      if not mhInfo then requestItem(mh) end
      if not ohInfo then requestItem(oh) end
      return nil, nil, false
    end
    if mhInfo.equipLoc == "INVTYPE_2HWEAPON" then titan = 0.5 end
    if ohInfo.equipLoc == "INVTYPE_2HWEAPON" then offTitan = 0.5 end
  end
  local function add(link, scale)
    if not link then return true end
    local score, info = itemScore(link)
    local ilvl = displayItemLevel(link)
    if score == nil or not ilvl then
      requestItem(link)
      return false
    end
    if info and info.rarity == 7 then ilvl = 0 end
    total = total + score * (scale or 1)
    count = count + 1
    levelSum = levelSum + ilvl
    return true
  end
  local ready = true
  if oh then
    local scale = offTitan
    if classFile == "HUNTER" then scale = scale * hunterMelee end
    if not add(oh, scale) then ready = false end
  end
  for slot = 1, 18 do
    if slot ~= 4 and slot ~= 17 then
      local link = unitLink(unit, slot)
      if link then
        local scale = 1
        if classFile == "HUNTER" and slot == 16 then scale = hunterMelee end
        if classFile == "HUNTER" and slot == 18 then scale = 5.3224 end
        if slot == 16 then scale = scale * titan end
        if not add(link, scale) then ready = false end
      end
    end
  end
  if not ready or count <= 0 then return nil, nil, false end
  local gs = math.floor(total)
  if gs < 1 and total > 0 then gs = 1 end
  return gs, levelSum / count, true
end

local function selfItemLevel()
  if type(GetAverageItemLevel) ~= "function" then return nil end
  local ok, overall, equipped = pcall(GetAverageItemLevel)
  if not ok then return nil end
  local avg = plainNumber(equipped) or plainNumber(overall)
  if avg and avg > 0 then return avg end
  return nil
end

local function readTalentConfig(configID)
  configID = plainNumber(configID)
  if not configID or configID == 0 or not C_Traits or not C_Traits.GetConfigInfo then return nil end
  local ok, info = pcall(C_Traits.GetConfigInfo, configID)
  if not ok or type(info) ~= "table" or secret(info) or type(info.treeIDs) ~= "table" then return nil end
  local treeID = info.treeIDs[1]
  if not treeID or secret(treeID) or not C_Traits.GetGroupDisplayInfoByTreeID then return nil end
  local okg, groups = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
  if not okg or type(groups) ~= "table" or secret(groups) then return nil end
  local ordered, gids = {}, {}
  for _, g in ipairs(groups) do
    if type(g) == "table" and not secret(g) then
      local gid = g.groupID or g.ID or g.traitNodeGroupID
      local name = plainText(g.displayName) or plainText(g.name) or ""
      if gid and not secret(gid) then
        ordered[#ordered + 1] = { id = gid, name = name, order = tonumber(g.orderIndex) or 0 }
      end
    end
  end
  table.sort(ordered, function(a, b) return a.order < b.order end)
  for i = 1, #ordered do gids[i] = ordered[i].id end
  if #gids == 0 or not C_Traits.GetGroupCurrencyInfo then return nil end
  local okc, infos = pcall(C_Traits.GetGroupCurrencyInfo, configID, gids)
  if not okc or type(infos) ~= "table" then return nil end
  local spent = {}
  for _, row in ipairs(infos) do
    if type(row) == "table" then
      local gid = row.traitNodeGroupID or row.groupID
      local n = 0
      if type(row.currencyInfos) == "table" then
        local first = row.currencyInfos[1]
        if type(first) == "table" then
          n = tonumber(first.spent) or tonumber(first.spentInTree) or 0
        else
          for _, c in ipairs(row.currencyInfos) do
            n = n + (tonumber(c.spent) or 0)
          end
        end
      end
      if gid then spent[gid] = n end
    end
  end
  local bestName, bestPts, bits = "", -1, {}
  for i = 1, math.min(3, #ordered) do
    local pts = spent[ordered[i].id] or 0
    bits[#bits + 1] = tostring(pts)
    if pts > bestPts then
      bestPts = pts
      bestName = ordered[i].name
    end
  end
  if bestPts <= 0 or bestName == "" or #bits == 0 then return nil end
  return string.format("%s(%s)", bestName, table.concat(bits, "/"))
end

local function playerTalentText()
  local group = 1
  if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
    local ok, g = pcall(C_SpecializationInfo.GetActiveSpecGroup)
    if ok and plainNumber(g) then group = plainNumber(g) end
  elseif type(GetActiveSpecGroup) == "function" then
    local ok, g = pcall(GetActiveSpecGroup)
    if ok and plainNumber(g) then group = plainNumber(g) end
  end
  local configID
  if C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
    local ok, id = pcall(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, group)
    if ok then configID = id end
  end
  if (not configID or configID == 0) and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
    local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
    if ok then configID = id end
  end
  return readTalentConfig(configID)
end

local function inspectTalentText()
  if C_Traits and C_Traits.HasValidInspectData then
    local ok, valid = pcall(C_Traits.HasValidInspectData)
    if not ok or secret(valid) or not valid then return nil end
  end
  local inspectID = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
  if type(inspectID) ~= "number" then return nil end
  return readTalentConfig(inspectID)
end

local function classColor(classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

local function tipFont(tip, index, side)
  local name = tip.GetName and tip:GetName()
  local key = (side == "right" and "TextRight" or "TextLeft") .. index
  return name and _G[name .. key] or tip[key]
end

local function tipRaw(fs)
  if not fs or not fs.GetText then return nil end
  local ok, text = pcall(fs.GetText, fs)
  if not ok then return nil end
  if secret(text) then return text end
  if type(text) ~= "string" then return nil end
  return text
end

local function tipLine(tip, index)
  local fs = tipFont(tip, index, "left")
  if not fs or not fs.GetText then return nil, fs end
  return plainText(tipRaw(fs)), fs
end

local function tipHas(tip, needle)
  local n = tip.NumLines and tip:NumLines() or 0
  for i = 1, n do
    local text = tipLine(tip, i)
    if text and text:find(needle, 1, true) then return true end
  end
  return false
end

local function tipHasGuild(tip, guild)
  local n = tip.NumLines and tip:NumLines() or 0
  for i = 1, n do
    local text = tipLine(tip, i)
    if text and text:match("^<.*>") then return true end
    if guild and text and text:find(guild, 1, true) then return true end
  end
  return false
end

local function texMarkup(path, size, l, r, t, b)
  return string.format(
    "|T%s:%d:%d:0:0:256:256:%d:%d:%d:%d|t",
    path, size, size,
    math.floor(l * 256 + 0.5), math.floor(r * 256 + 0.5),
    math.floor(t * 256 + 0.5), math.floor(b * 256 + 0.5)
  )
end

local function classIconMarkup(classFile)
  local c = classFile and CLASS_ICON_COORDS[classFile]
  if not c then return "" end
  return texMarkup("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES", 16, c[1], c[2], c[3], c[4])
end

local function roleIconMarkup(role)
  local c = role and ROLE_SHEET[role]
  if not c then
    if role == "TANK" or role == "HEALER" or role == "DAMAGER" then
      local path = ({
        TANK = "Interface\\GroupFrame\\UI-Group-TankIcon",
        HEALER = "Interface\\GroupFrame\\UI-Group-HealerIcon",
        DAMAGER = "Interface\\GroupFrame\\UI-Group-DPSIcon",
      })[role]
      return string.format("|T%s:16:16|t", path)
    end
    return ""
  end
  if type(GetTexCoordsForRole) == "function" then
    local ok, l, r, t, b = pcall(GetTexCoordsForRole, role)
    if ok and type(l) == "number" and type(r) == "number" then
      c = { l, r, t, b }
    end
  end
  return texMarkup("Interface\\LFGFrame\\UI-LFG-ICON-ROLES", 16, c[1], c[2], c[3], c[4])
end

local function unitInGroup()
  if IsInGroup then
    local ok, yes = pcall(IsInGroup)
    if ok and not secret(yes) and yes then return true end
  end
  if IsInRaid then
    local ok, yes = pcall(IsInRaid)
    if ok and not secret(yes) and yes then return true end
  end
  return false
end

local function unitRole(unit)
  if not unitInGroup() or type(UnitGroupRolesAssigned) ~= "function" then return nil end
  local ok, role = pcall(UnitGroupRolesAssigned, unit)
  role = ok and plainText(role) or nil
  if role == "TANK" or role == "HEALER" or role == "DAMAGER" then return role end
  return nil
end

local function tipRight(tip, index)
  local fs = tipFont(tip, index, "right")
  if not fs or not fs.GetText then return nil, fs end
  return plainText(tipRaw(fs)), fs
end

local function paintName(tip, unit, classFile)
  local text, fs = tipLine(tip, 1)
  if not fs then return end
  local r, g, b = classColor(classFile)
  if text and not text:find("|T", 1, true) then
    local icons = classIconMarkup(classFile)
    local roleMk = roleIconMarkup(unitRole(unit))
    if roleMk ~= "" then
      icons = (icons ~= "" and (icons .. " ") or "") .. roleMk
    end
    if icons ~= "" and fs.SetText then fs:SetText(text .. " " .. icons) end
  end
  if fs.SetTextColor then fs:SetTextColor(r, g, b) end
end

local function placeGuild(tip, guild)
  if not guild or tipHasGuild(tip, guild) then return end
  local n = tip.NumLines and tip:NumLines() or 0
  if n < 1 then
    tip:AddLine("<" .. guild .. ">", 0.25, 0.9, 0.35)
    return
  end
  local left, right, lr, lg, lb, rr, rg, rb = {}, {}, {}, {}, {}, {}, {}, {}
  for i = 1, n do
    local lfs = tipFont(tip, i, "left")
    local rfs = tipFont(tip, i, "right")
    local lt, rt = tipRaw(lfs), tipRaw(rfs)
    if i > 1 and not secret(lt) and type(lt) ~= "string" then
      tip:AddLine("<" .. guild .. ">", 0.25, 0.9, 0.35)
      return
    end
    if secret(lt) then left[i] = lt elseif type(lt) == "string" then left[i] = lt else left[i] = "" end
    if secret(rt) then right[i] = rt elseif type(rt) == "string" then right[i] = rt else right[i] = "" end
    if lfs and lfs.GetTextColor then
      local ok, r, g, b = pcall(lfs.GetTextColor, lfs)
      if ok and not secret(r) then lr[i], lg[i], lb[i] = r, g, b end
    end
    if rfs and rfs.GetTextColor then
      local ok, r, g, b = pcall(rfs.GetTextColor, rfs)
      if ok and not secret(r) then rr[i], rg[i], rb[i] = r, g, b end
    end
  end
  tip:AddLine(" ")
  local guildFs = select(2, tipLine(tip, 2))
  if guildFs and guildFs.SetText then
    guildFs:SetText("<" .. guild .. ">")
    if guildFs.SetTextColor then guildFs:SetTextColor(0.25, 0.9, 0.35) end
  end
  local right2 = select(2, tipRight(tip, 2))
  if right2 and right2.SetText then right2:SetText("") end
  for i = 2, n do
    local lfs = select(2, tipLine(tip, i + 1))
    local rfs = select(2, tipRight(tip, i + 1))
    if lfs and lfs.SetText then
      lfs:SetText(left[i])
      if lfs.SetTextColor and lr[i] then lfs:SetTextColor(lr[i], lg[i], lb[i]) end
    end
    if rfs and rfs.SetText then
      rfs:SetText(right[i])
      if rfs.SetTextColor and rr[i] then rfs:SetTextColor(rr[i], rg[i], rb[i]) end
    end
  end
end

local function restoreLevel(tip, unit)
  if type(UnitLevel) ~= "function" then return end
  local ok, level = pcall(UnitLevel, unit)
  level = ok and plainNumber(level) or nil
  if not level or level <= 0 then return end
  local n = tip.NumLines and tip:NumLines() or 0
  for i = 2, n do
    local fs = tipFont(tip, i, "left")
    local text = plainText(tipRaw(fs))
    if text and (text:find("??", 1, true) or text:find("？？", 1, true)) then
      local replaced, count = text:gsub("%?%?", tostring(level), 1)
      if count == 0 then replaced, count = text:gsub("？？", tostring(level), 1) end
      if count > 0 and fs.SetText then fs:SetText(replaced) end
      return
    end
  end
end

local function addGearLines(tip, ilvl, gs)
  if ilvl and ilvl > 0 and not tipHas(tip, "装等") then
    tip:AddDoubleLine("装等", string.format("%.1f", ilvl), 1, 0.82, 0, 1, 1, 1)
  end
  if gs and gs > 0 and not tipHas(tip, "GearScore") then
    local r, g, b = gsColor(gs, false)
    tip:AddDoubleLine("GearScore", tostring(gs), 1, 0.82, 0, r, g, b)
  end
end

local function plainLine(text)
  text = plainText(text)
  if not text then return nil end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
  text = text:match("^%s*(.-)%s*$")
  if not text or text == "" then return nil end
  return text
end

local function colorize(text, r, g, b)
  if not text then return "" end
  if text:find("|c", 1, true) then return text end
  if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return text end
  return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), text)
end

local function factionSet(unit)
  local set = {
    ["联盟"] = true, ["部落"] = true, Alliance = true, Horde = true,
  }
  local a, h = plainText(FACTION_ALLIANCE), plainText(FACTION_HORDE)
  if a then set[a] = true end
  if h then set[h] = true end
  if type(UnitFactionGroup) == "function" then
    local ok, group = pcall(UnitFactionGroup, unit)
    group = ok and plainText(group) or nil
    if group then set[group] = true end
  end
  return set
end

local function isPvpLine(text)
  if not text then return false end
  local upper = text:upper()
  return upper == "PVP" or upper == "FFA" or text == "自由PVP" or text == "自由PvP"
end

local function isClassLine(text, className, raceName)
  if not text or not className then return false end
  if text == className then return true end
  if raceName and (text == raceName .. " " .. className or text == className .. " " .. raceName) then return true end
  return false
end

local function restoreTipLines(tip)
  if not tip then return end
  local hidden = tip.WGATipHidden
  tip.WGATipHidden = nil
  if type(hidden) ~= "number" or hidden < 1 then return end
  local name = tip.GetName and tip:GetName()
  if not name then return end
  for i = 1, hidden do
    local left = _G[name .. "TextLeft" .. i]
    local right = _G[name .. "TextRight" .. i]
    if left and left.Show then left:Show() end
    if right and right.Show then right:Show() end
  end
end

local function mergeIdentity(tip, unit)
  local n = tip.NumLines and tip:NumLines() or 0
  if n < 3 then return end
  local className = UnitClass and plainText(select(1, UnitClass(unit)))
  local raceName = UnitRace and plainText(select(1, UnitRace(unit)))
  local factions = factionSet(unit)
  local rows, hits = {}, {}
  for i = 1, n do
    local lfs = tipFont(tip, i, "left")
    local rfs = tipFont(tip, i, "right")
    local raw = tipRaw(lfs)
    if secret(raw) then return end
    local lt, rt = plainText(raw), plainText(tipRaw(rfs))
    local row = { left = lt or "", right = rt or "" }
    if lfs and lfs.GetTextColor then
      local okc, r, g, b = pcall(lfs.GetTextColor, lfs)
      if okc and not secret(r) then row.lr, row.lg, row.lb = r, g, b end
    end
    if rfs and rfs.GetTextColor then
      local okc, r, g, b = pcall(rfs.GetTextColor, rfs)
      if okc and not secret(r) then row.rr, row.rg, row.rb = r, g, b end
    end
    rows[i] = row
    if i > 1 then
      local plain = plainLine(lt)
      if isClassLine(plain, className, raceName) then
        hits.class = hits.class or i
      elseif plain and factions[plain] then
        hits.faction = hits.faction or i
      elseif isPvpLine(plain) then
        hits.pvp = hits.pvp or i
      end
    end
  end
  local found = (hits.class and 1 or 0) + (hits.faction and 1 or 0) + (hits.pvp and 1 or 0)
  if found < 2 then return end
  local order, drop = {}, {}
  for i = 1, n do
    if i == hits.class or i == hits.faction or i == hits.pvp then
      order[#order + 1] = i
      drop[i] = true
    end
  end
  local first = order[1]
  drop[first] = nil
  local parts = {}
  for i = 1, #order do
    local row = rows[order[i]]
    parts[#parts + 1] = colorize(row.left, row.lr, row.lg, row.lb)
  end
  rows[first].left = table.concat(parts, "  ")
  rows[first].lr, rows[first].lg, rows[first].lb = 1, 1, 1
  local kept = {}
  for i = 1, n do
    if not drop[i] then kept[#kept + 1] = rows[i] end
  end
  local name = tip.GetName and tip:GetName()
  for i = 1, #kept do
    local row = kept[i]
    local lfs = select(2, tipLine(tip, i))
    local rfs = select(2, tipRight(tip, i))
    if lfs and lfs.Show then lfs:Show() end
    if rfs and rfs.Show then rfs:Show() end
    if lfs and lfs.SetText then
      lfs:SetText(row.left or "")
      if lfs.SetTextColor and row.lr then lfs:SetTextColor(row.lr, row.lg, row.lb) end
    end
    if rfs and rfs.SetText then
      rfs:SetText(row.right or "")
      if rfs.SetTextColor and row.rr then rfs:SetTextColor(row.rr, row.rg, row.rb) end
    end
  end
  for i = #kept + 1, n do
    local lfs = name and _G[name .. "TextLeft" .. i] or tip["TextLeft" .. i]
    local rfs = name and _G[name .. "TextRight" .. i] or tip["TextRight" .. i]
    if lfs then
      if lfs.SetText then lfs:SetText("") end
      if lfs.Hide then lfs:Hide() end
    end
    if rfs then
      if rfs.SetText then rfs:SetText("") end
      if rfs.Hide then rfs:Hide() end
    end
  end
  tip.WGATipHidden = n
end

local function fillUnit(tip, unit)
  if not tip or type(unit) ~= "string" or secret(unit) then return end
  local okPlayer, isPlayer = pcall(UnitIsPlayer, unit)
  if not okPlayer or secret(isPlayer) or not isPlayer then return end
  local okGuid, guid = pcall(UnitGUID, unit)
  guid = plainText(guid)
  if not guid then return end
  if tip.WGATipGuid == guid then return end
  local _, classFile = UnitClass(unit)
  classFile = plainText(classFile)
  paintName(tip, unit, classFile)
  local guild = GetGuildInfo and plainText(GetGuildInfo(unit))
  if guild then placeGuild(tip, guild) end
  local talent, gs, ilvl, ready
  if isSelf(unit) then
    talent = playerTalentText()
    gs, ilvl, ready = scoreUnit("player", classFile)
    ilvl = selfItemLevel() or ilvl
  else
    local row = cache[guid]
    if row and row.ready then
      talent, gs, ilvl, ready = row.talent, row.gs, row.ilvl, true
    else
      ready = false
    end
  end
  if talent and not tipHas(tip, "天赋") then
    tip:AddDoubleLine("天赋", talent, 1, 0.82, 0, 1, 1, 1)
  end
  if ready then addGearLines(tip, ilvl, gs) end
  mergeIdentity(tip, unit)
  restoreLevel(tip, unit)
  tip.WGATipGuid = guid
  tip.WGATipDone = ready and true or false
  tip:Show()
end

local function tipUnit(tip, data)
  if tip and tip.GetUnit then
    local ok, _, unit = pcall(tip.GetUnit, tip)
    if ok and type(unit) == "string" and not secret(unit) and unit ~= "" then return unit end
  end
  local guid = data and plainText(data.guid)
  if guid and type(UnitTokenFromGUID) == "function" then
    local ok, token = pcall(UnitTokenFromGUID, guid)
    if ok and type(token) == "string" and not secret(token) and token ~= "" then return token end
  end
  return nil
end

local function tipItemLink(tip)
  if TooltipUtil and TooltipUtil.GetDisplayedItem then
    local ok, _, link = pcall(TooltipUtil.GetDisplayedItem, tip)
    link = ok and plainText(link) or nil
    if link then return link end
  end
  if tip and tip.GetItem then
    local ok, _, link = pcall(tip.GetItem, tip)
    return ok and plainText(link) or nil
  end
  return nil
end

local function tipAllowed(tip, itemTip)
  if not tip or tip.IsForbidden and tip:IsForbidden() then return false end
  if tip == GameTooltip then return true end
  if itemTip and tip == ItemRefTooltip then return true end
  return false
end

local function refreshShown(guid)
  if not GameTooltip or not GameTooltip:IsShown() then return end
  local unit = tipUnit(GameTooltip)
  if not unit then return end
  local okg, shown = pcall(UnitGUID, unit)
  if okg and plainText(shown) == guid then
    GameTooltip.WGATipGuid = nil
    GameTooltip.WGATipDone = nil
    pcall(GameTooltip.SetUnit, GameTooltip, unit)
  end
end

local function finishInspect(guid, unit)
  local okg, now = pcall(UnitGUID, unit)
  if not okg or plainText(now) ~= guid then return false end
  local row = cache[guid] or {}
  local _, classFile = UnitClass(unit)
  classFile = plainText(classFile) or row.classFile
  local gs, ilvl, ready = scoreUnit(unit, classFile)
  row.gs, row.ilvl, row.classFile = gs, ilvl, classFile
  row.talent = inspectTalentText() or row.talent
  row.ready = ready and true or false
  row.at = GetTime and GetTime() or 0
  cache[guid] = row
  if row.ready then refreshShown(guid) end
  return row.ready
end

local function pumpInspect()
  if inspecting then
    if (GetTime and GetTime() or 0) - inspectAt > 2.5 then
      inspecting = nil
    else
      return
    end
  end
  if InCombatLockdown and InCombatLockdown() then return end
  local job = table.remove(queue, 1)
  if not job then return end
  queued[job.guid] = nil
  if not UnitExists or not UnitExists(job.unit) then
    pumpInspect()
    return
  end
  local okg, guid = pcall(UnitGUID, job.unit)
  if not okg or plainText(guid) ~= job.guid then
    pumpInspect()
    return
  end
  if CanInspect then
    local okc, can = pcall(CanInspect, job.unit)
    if not okc or secret(can) or not can then
      pumpInspect()
      return
    end
  end
  inspecting = job
  inspectAt = GetTime and GetTime() or 0
  if NotifyInspect then pcall(NotifyInspect, job.unit) end
end

local function requestInspect(unit, guid)
  local row = cache[guid]
  if row and row.ready and (GetTime and GetTime() or 0) - (row.at or 0) < 20 then return end
  if queued[guid] or (inspecting and inspecting.guid == guid) then return end
  queued[guid] = true
  queue[#queue + 1] = { unit = unit, guid = guid }
  pumpInspect()
end

local function onUnit(tip, data)
  if not tipActive() or not tipAllowed(tip, false) then return end
  local unit = tipUnit(tip, data)
  if not unit then return end
  local okp, isPlayer = pcall(UnitIsPlayer, unit)
  if not okp or secret(isPlayer) or not isPlayer then return end
  fillUnit(tip, unit)
  if not isSelf(unit) then
    local okg, guid = pcall(UnitGUID, unit)
    guid = plainText(guid)
    if guid then requestInspect(unit, guid) end
  end
end

local function onItem(tip)
  if not tipActive() or not tipAllowed(tip, true) then return end
  local link = tipItemLink(tip)
  if not link then return end
  if tip.WGATipItem == link then return end
  local info = getItemInfo(link)
  if not info then
    requestItem(link)
    tip.WGATipItemWait = link
    return
  end
  if not info.equipLoc or info.equipLoc == "" or info.equipLoc == "INVTYPE_NON_EQUIP_IGNORE" then
    tip.WGATipItem = link
    return
  end
  local ilvl = displayItemLevel(link)
  local gs = itemScore(link)
  if not ilvl then
    requestItem(link)
    tip.WGATipItemWait = link
    return
  end
  if not tipHas(tip, "物品等级") and not tipHas(tip, "Item Level") then
    tip:AddDoubleLine("物品等级", tostring(math.floor(ilvl + 0.5)), 1, 0.82, 0, 1, 1, 1)
  end
  if gs and gs > 0 and not tipHas(tip, "GearScore") then
    local r, g, b = gsColor(gs, true)
    tip:AddDoubleLine("GearScore", tostring(gs), 1, 0.82, 0, r, g, b)
  end
  tip.WGATipItem = link
  tip.WGATipItemWait = nil
  tip:Show()
end

local function clearTip(tip)
  if not tip then return end
  restoreTipLines(tip)
  tip.WGATipGuid = nil
  tip.WGATipDone = nil
  tip.WGATipItem = nil
  tip.WGATipItemWait = nil
end

local function hookScript(tip, script, fn)
  if not tip or not tip.HookScript then return end
  if tip.HasScript and not tip:HasScript(script) then return end
  pcall(tip.HookScript, tip, script, fn)
end

local function hookTip(tip, legacySet)
  if not tip or tip.WGATipHooked then return end
  tip.WGATipHooked = true
  hookScript(tip, "OnTooltipCleared", clearTip)
  hookScript(tip, "OnHide", clearTip)
  if legacySet then
    hookScript(tip, "OnTooltipSetUnit", onUnit)
    hookScript(tip, "OnTooltipSetItem", onItem)
  end
end

local function retryVisible()
  if not tipActive() then return end
  if GameTooltip and GameTooltip:IsShown() then
    local unit = tipUnit(GameTooltip)
    if unit then
      local okg, guid = pcall(UnitGUID, unit)
      guid = plainText(guid)
      local row = guid and cache[guid]
      if isSelf(unit) or (row and row.ready) then
        if not GameTooltip.WGATipDone then refreshShown(guid) end
      elseif guid and not row then
        onUnit(GameTooltip)
      elseif guid and row and not row.ready then
        local okU = UnitExists and UnitExists(unit)
        if okU then finishInspect(guid, unit) end
      end
    elseif GameTooltip.WGATipItemWait then
      GameTooltip.WGATipItem = nil
      onItem(GameTooltip)
    end
  end
  if ItemRefTooltip and ItemRefTooltip:IsShown() and ItemRefTooltip.WGATipItemWait then
    ItemRefTooltip.WGATipItem = nil
    onItem(ItemRefTooltip)
  end
end

function WGA.InitTooltip()
  ensureDB()
  if hooksReady then return end
  hooksReady = true
  local useProcessor = TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
  hookTip(GameTooltip, not useProcessor)
  hookTip(ItemRefTooltip, not useProcessor)
  if useProcessor then
    if Enum.TooltipDataType.Unit then
      pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tip, data)
        pcall(onUnit, tip, data)
      end)
    end
    if Enum.TooltipDataType.Item then
      pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tip)
        pcall(onItem, tip)
      end)
    end
  end
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("INSPECT_READY")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "INSPECT_READY" then
      local guid = plainText(arg1)
      if inspecting and (not guid or inspecting.guid == guid) then
        local job = inspecting
        inspecting = nil
        if job and UnitExists and UnitExists(job.unit) then
          local ready = finishInspect(job.guid, job.unit)
          if (not ready or not (cache[job.guid] and cache[job.guid].talent)) and C_Timer and C_Timer.After then
            C_Timer.After(0.35, function()
              if UnitExists(job.unit) then
                finishInspect(job.guid, job.unit)
                local row = cache[job.guid]
                if row and row.ready and not row.talent then
                  row.talent = inspectTalentText()
                  if row.talent then refreshShown(job.guid) end
                end
              end
              pumpInspect()
            end)
            return
          end
        end
        pumpInspect()
      end
      return
    end
    if event == "PLAYER_REGEN_ENABLED" then
      pumpInspect()
      return
    end
    if event == "GET_ITEM_INFO_RECEIVED" then retryVisible() end
  end)
  if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(0.5, function()
      if inspecting and (GetTime() - inspectAt) > 2.5 then
        inspecting = nil
        pumpInspect()
      end
    end)
  end
end
