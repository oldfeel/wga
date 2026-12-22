--[[ 装备提升：只看当前角色。地下城走冒险指南，拍卖行走装绑目录。 ]]

WGA = WGA or {}

local INV_SLOT = {
  [1] = "HEAD", [2] = "NECK", [3] = "SHOULDER", [5] = "CHEST", [6] = "WAIST",
  [7] = "LEGS", [8] = "FEET", [9] = "WRIST", [10] = "HANDS", [11] = "FINGER",
  [12] = "TRINKET", [13] = "MAINHAND", [14] = "OFFHAND", [15] = "RELIC",
  [16] = "BACK", [17] = "MAINHAND", [20] = "CHEST", [21] = "MAINHAND",
  [22] = "OFFHAND", [23] = "HOLDABLE", [25] = "RELIC", [26] = "RELIC",
}

local STAT_ALIAS = {
  ITEM_MOD_STRENGTH_SHORT = "STRENGTH",
  ITEM_MOD_STRENGTH = "STRENGTH",
  ITEM_MOD_AGILITY_SHORT = "AGILITY",
  ITEM_MOD_AGILITY = "AGILITY",
  ITEM_MOD_INTELLECT_SHORT = "INTELLECT",
  ITEM_MOD_INTELLECT = "INTELLECT",
  ITEM_MOD_STAMINA_SHORT = "STAMINA",
  ITEM_MOD_STAMINA = "STAMINA",
  ITEM_MOD_SPIRIT_SHORT = "SPIRIT",
  ITEM_MOD_SPIRIT = "SPIRIT",
  ITEM_MOD_CRIT_RATING_SHORT = "CRIT",
  ITEM_MOD_CRIT_RATING = "CRIT",
  ITEM_MOD_HIT_RATING_SHORT = "HIT",
  ITEM_MOD_HIT_RATING = "HIT",
  ITEM_MOD_SPELL_POWER_SHORT = "SPELL_POWER",
  ITEM_MOD_SPELL_POWER = "SPELL_POWER",
  ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SPELL_POWER",
  ITEM_MOD_SPELL_DAMAGE_DONE = "SPELL_POWER",
  ITEM_MOD_SPELL_HEALING_DONE_SHORT = "HEAL",
  ITEM_MOD_SPELL_HEALING_DONE = "HEAL",
  ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "DEFENSE",
  ITEM_MOD_DEFENSE_SKILL_RATING = "DEFENSE",
}

local cache = { at = 0, dungeon = nil, ah = nil, ahGroups = nil, ahReady = false, ahBlock = nil, ahRescoreWait = false, ahLiveSlots = {}, ahLiveCounts = {}, ahLiveStale = false }
local scheduleAhCountRefresh
local clearLiveSlotCache
local upgradePageShown
local classArmorOk
local classWeaponOk
local ahJob
local ahJobToken = 0
local AH_SLICE_MS = 10
local AH_SLICE_FALLBACK = 50
local AH_PAGE_SIZE = 50
local AH_MAX_PAGES = 20
local AH_QUERY_TIMEOUT = 12
local AH_QUALITY_MIN = 2

local EQUIPLOC_TO_GROUP = {
  INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER",
  INVTYPE_CLOAK = "BACK", INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "CHEST",
  INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET",
  INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HANDS", INVTYPE_WEAPON = "MAINHAND",
  INVTYPE_2HWEAPON = "TWOHAND", INVTYPE_WEAPONMAINHAND = "MAINHAND",
  INVTYPE_WEAPONOFFHAND = "OFFHAND", INVTYPE_SHIELD = "OFFHAND",
  INVTYPE_HOLDABLE = "OFFHAND", INVTYPE_RANGED = "RELIC", INVTYPE_RANGEDRIGHT = "RELIC",
  INVTYPE_RELIC = "RELIC", INVTYPE_FINGER = "FINGER", INVTYPE_TRINKET = "TRINKET",
}

local function playerLevel()
  return (UnitLevel and tonumber(UnitLevel("player"))) or 1
end

local function ahMinLevel()
  return math.max(1, playerLevel() - 10)
end

local function classFile()
  local _, c = UnitClass("player")
  return c or "WARRIOR"
end

local function itemLink(id)
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
  local link
  if C_Item and C_Item.GetItemLinkByID then
    local ok, v = pcall(C_Item.GetItemLinkByID, id)
    if ok then link = v end
  end
  if not link and GetItemInfo then
    local ok, _, itemLinkValue = pcall(GetItemInfo, id)
    if ok then link = itemLinkValue end
  end
  return link or ("item:" .. tostring(id))
end

local function itemInfo(id)
  local link = itemLink(id)
  local name, quality, ilvl, req, equipLoc
  local function take(n, l, q, lvl, r, loc)
    if type(n) == "string" and n ~= "" then
      name, quality, ilvl, req, equipLoc = n, q, lvl, r, loc
      if type(l) == "string" and l ~= "" then link = l end
      return true
    end
    return false
  end
  if GetItemInfo then
    local ok, n, l, q, lvl, r, _, _, _, loc = pcall(GetItemInfo, id)
    if ok and take(n, l, q, lvl, r, loc) then
      -- ok
    else
      ok, n, l, q, lvl, r, _, _, _, loc = pcall(GetItemInfo, link)
      if ok then take(n, l, q, lvl, r, loc) end
    end
  end
  if (not name) and C_Item and C_Item.GetItemInfo then
    local ok, n, l, q, lvl, r, _, _, _, loc = pcall(C_Item.GetItemInfo, id)
    if ok then take(n, l, q, lvl, r, loc) end
  end
  return {
    id = id,
    link = link,
    name = name,
    quality = tonumber(quality),
    ilvl = tonumber(ilvl),
    req = tonumber(req) or 0,
    equipLoc = equipLoc,
  }
end

local function readItemStats(link)
  if type(link) ~= "string" or link == "" then return nil end
  local raw
  if GetItemStats then
    local ok, t = pcall(GetItemStats, link)
    if ok and type(t) == "table" and next(t) then raw = t end
  end
  if not raw and C_Item and C_Item.GetItemStats then
    local ok, t = pcall(C_Item.GetItemStats, link)
    if ok and type(t) == "table" and next(t) then raw = t end
  end
  return raw
end

local STAT_CANON = {
  CRIT_RATING = "CRIT", HIT_RATING = "HIT", HASTE_RATING = "HASTE",
  DEFENSE_SKILL_RATING = "DEFENSE", DEFENSE_SKILL = "DEFENSE",
  DODGE_RATING = "DODGE", PARRY_RATING = "PARRY", BLOCK_RATING = "BLOCK",
  SPELL_DAMAGE_DONE = "SPELL_POWER", SPELL_HEALING_DONE = "HEAL",
  MANA_REGENERATION = "MP5",
  ARCANE_DAMAGE_DONE = "ARCANE_SPELL_POWER", FIRE_DAMAGE_DONE = "FIRE_SPELL_POWER",
  FROST_DAMAGE_DONE = "FROST_SPELL_POWER", NATURE_DAMAGE_DONE = "NATURE_SPELL_POWER",
  SHADOW_DAMAGE_DONE = "SHADOW_SPELL_POWER", HOLY_DAMAGE_DONE = "HOLY_SPELL_POWER",
}

local function canonStat(alias)
  if type(alias) ~= "string" then return alias end
  alias = alias:gsub("_SHORT$", "")
  return STAT_CANON[alias] or alias
end

local function statsOf(link)
  local raw = readItemStats(link)
  local out = {}
  if type(raw) == "table" then
    for k, v in pairs(raw) do
      local alias = STAT_ALIAS[k]
      if not alias and type(k) == "string" then
        alias = k:match("^ITEM_MOD_(.+)_SHORT$") or k:match("^ITEM_MOD_(.+)$") or k
      end
      alias = canonStat(alias or k)
      out[alias] = (out[alias] or 0) + (tonumber(v) or 0)
    end
  end
  return out
end

local function statsKnown(stats)
  if type(stats) ~= "table" then return false end
  for _ in pairs(stats) do return true end
  return false
end

local function itemLevelOf(id, link)
  if WGA.ResolveItemLevel then
    local key = id and { item_id = id } or link
    local n = WGA.ResolveItemLevel(key, link)
    n = tonumber(n)
    if n and n > 0 then return n end
  end
  local function fromInfo(fn, key)
    if type(fn) ~= "function" or key == nil then return nil end
    local ok, _, _, _, lvl = pcall(fn, key)
    local n = ok and tonumber(lvl) or nil
    if n and n > 0 then return n end
    return nil
  end
  local n = fromInfo(GetItemInfo, link) or fromInfo(GetItemInfo, id)
  if n then return n end
  if C_Item and C_Item.GetItemInfo then
    n = fromInfo(C_Item.GetItemInfo, link) or fromInfo(C_Item.GetItemInfo, id)
    if n then return n end
  end
  if GetDetailedItemLevelInfo then
    local ok, v = pcall(GetDetailedItemLevelInfo, link or id)
    n = ok and tonumber(v) or nil
    if n and n > 0 then return n end
  end
  return 0
end

local function itemQualityAndLoc(link, id)
  local quality, equipLoc
  local function take(q, loc)
    if tonumber(q) then quality = tonumber(q) end
    if type(loc) == "string" and loc ~= "" then equipLoc = loc end
  end
  if GetItemInfo then
    local ok, _, _, q, _, _, _, _, _, loc = pcall(GetItemInfo, link or id)
    if ok then take(q, loc) end
    if (not quality or not equipLoc) and id then
      ok, _, _, q, _, _, _, _, _, loc = pcall(GetItemInfo, id)
      if ok then take(q, loc) end
    end
  end
  if (not quality or not equipLoc) and C_Item and C_Item.GetItemInfo then
    local ok, _, _, q, _, _, _, _, _, loc = pcall(C_Item.GetItemInfo, link or id)
    if ok then take(q, loc) end
  end
  return quality, equipLoc
end

local tipStatCache = {}

local function tipNumber(text, pattern)
  if type(text) ~= "string" then return nil end
  return tonumber(text:match(pattern))
end

local function tooltipPending(text)
  return type(text) == "string" and (text:find("正在获取", 1, true) or text:find("RETRIEVING", 1, true))
end

local function collectTooltipLines(link, id, slotId)
  local best = {}
  local function take(data)
    if type(data) ~= "table" or type(data.lines) ~= "table" then return end
    local lines = {}
    for _, line in ipairs(data.lines) do
      local left = line.leftText and tostring(line.leftText) or ""
      local right = line.rightText and tostring(line.rightText) or ""
      if left ~= "" or right ~= "" then
        lines[#lines + 1] = left
        if right ~= "" then lines[#lines + 1] = right end
      end
    end
    if #lines > #best then best = lines end
  end
  if C_TooltipInfo then
    if slotId and C_TooltipInfo.GetInventoryItem then
      local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slotId, false)
      if ok then take(data) end
    end
    if id and C_TooltipInfo.GetItemByID then
      local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
      if ok then take(data) end
    end
    if link and C_TooltipInfo.GetHyperlink then
      local ok, data = pcall(C_TooltipInfo.GetHyperlink, link, nil, nil, true)
      if ok then take(data) end
    end
  end
  if #best >= 3 then return best end
  if not CreateFrame then return nil end
  local tip = _G.WGAUpgradeStatTip
  if not tip then
    local ok, frame = pcall(CreateFrame, "GameTooltip", "WGAUpgradeStatTip", UIParent, "GameTooltipTemplate")
    if not ok or not frame then return nil end
    tip = frame
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    _G.WGAUpgradeStatTip = tip
  end
  tip:ClearLines()
  local setOk = false
  if slotId and tip.SetInventoryItem then
    setOk = pcall(tip.SetInventoryItem, tip, "player", slotId)
  end
  if (not setOk) and link and tip.SetHyperlink then
    setOk = pcall(tip.SetHyperlink, tip, link)
  end
  if (not setOk) and id and tip.SetItemByID then
    setOk = pcall(tip.SetItemByID, tip, id)
  end
  if not setOk then
    if #best == 0 then return nil end
    return best
  end
  local lines = {}
  local n = tip:NumLines() or 0
  for i = 1, n do
    local leftFs = _G["WGAUpgradeStatTipTextLeft" .. i]
    local rightFs = _G["WGAUpgradeStatTipTextRight" .. i]
    local left = leftFs and leftFs.GetText and leftFs:GetText() or ""
    local right = rightFs and rightFs.GetText and rightFs:GetText() or ""
    if left ~= "" then lines[#lines + 1] = left end
    if right ~= "" then lines[#lines + 1] = right end
  end
  if tip.Hide then tip:Hide() end
  if #lines > #best then best = lines end
  if #best == 0 then return nil end
  return best
end

local TIP_STATS = {
  { "STRENGTH", "力量" }, { "AGILITY", "敏捷" }, { "INTELLECT", "智力" },
  { "SPIRIT", "精神" }, { "STAMINA", "耐力" }, { "DEFENSE", "防御等级" },
  { "DEFENSE", "防御技能" }, { "HIT", "命中等级" }, { "CRIT", "爆击等级" },
  { "CRIT", "暴击等级" }, { "HASTE", "急速等级" }, { "SPELL_POWER", "法术强度" },
  { "ATTACK_POWER", "攻击强度" }, { "DODGE", "躲闪等级" }, { "PARRY", "招架等级" },
  { "BLOCK", "格挡等级" }, { "SPELL_PEN", "法术穿透" },
}

local TIP_SCHOOLS = {
  { "ARCANE_SPELL_POWER", "奥术" }, { "FIRE_SPELL_POWER", "火焰" },
  { "FROST_SPELL_POWER", "冰霜" }, { "NATURE_SPELL_POWER", "自然" },
  { "SHADOW_SPELL_POWER", "暗影" }, { "HOLY_SPELL_POWER", "神圣" },
}

local function parseTooltipStats(lines)
  local out = {}
  local dmgMin, dmgMax, speed
  for _, text in ipairs(lines or {}) do
    if type(text) == "string" and text ~= "" then
      for _, row in ipairs(TIP_STATS) do
        local v = tipNumber(text, "([%+%-]?%d+)%s*" .. row[2]) or tipNumber(text, row[2] .. "%s*([%+%-]?%d+)")
        if v and v ~= 0 then out[row[1]] = math.max(out[row[1]] or 0, math.abs(v)) end
      end
      local generic = text:find("法术和魔法效果", 1, true) or text:find("所有法术", 1, true)
      local sp = tipNumber(text, "伤害和治疗效果.-最多(%d+)")
        or tipNumber(text, "伤害和治疗提高最多(%d+)")
        or tipNumber(text, "法术伤害.-最多(%d+)")
      if sp and (generic or not text:find("法术和效果", 1, true)) then
        out.SPELL_POWER = math.max(out.SPELL_POWER or 0, sp)
      end
      if not generic then
        for _, school in ipairs(TIP_SCHOOLS) do
          if text:find(school[2], 1, true) and text:find("伤害", 1, true) then
            local n = tipNumber(text, "最多(%d+)") or tipNumber(text, "提高最多(%d+)")
            if n then out[school[1]] = math.max(out[school[1]] or 0, n) end
          end
        end
      end
      local heal = tipNumber(text, "治疗效果提高最多(%d+)") or tipNumber(text, "治疗效果.-最多(%d+)")
      if heal and not sp then out.HEAL = math.max(out.HEAL or 0, heal) end
      local hitPct = tipNumber(text, "击中目标的几率提高([%d%.]+)")
      if hitPct then out.HIT = math.max(out.HIT or 0, hitPct * 10) end
      local critPct = tipNumber(text, "爆击的几率提高([%d%.]+)") or tipNumber(text, "暴击的几率提高([%d%.]+)")
      if critPct then out.CRIT = math.max(out.CRIT or 0, critPct * 10) end
      local def = tipNumber(text, "防御等级提高(%d+)") or tipNumber(text, "防御技能提高(%d+)")
      if def then out.DEFENSE = math.max(out.DEFENSE or 0, def) end
      local mp5 = tipNumber(text, "每5秒恢复(%d+)")
      if mp5 and text:find("法力", 1, true) then out.MP5 = math.max(out.MP5 or 0, mp5) end
      local pen = tipNumber(text, "穿透目标的(%d+)点")
      if pen then out.SPELL_PEN = math.max(out.SPELL_PEN or 0, pen) end
      local dps = tipNumber(text, "每秒伤害([%d%.]+)")
      if dps and dps > 0 then out.WEAPON_DPS = math.max(out.WEAPON_DPS or 0, dps) end
      local a, b = text:match("(%d+)%s*%-%s*(%d+)")
      if a and b and text:find("伤害", 1, true) then
        dmgMin, dmgMax = tonumber(a), tonumber(b)
      end
      local spd = tipNumber(text, "速度%s*([%d%.]+)")
      if spd then speed = spd end
    end
  end
  if (not out.WEAPON_DPS) and dmgMin and dmgMax and speed and speed > 0 then
    out.WEAPON_DPS = ((dmgMin + dmgMax) / 2) / speed
  end
  return out
end

local function scanTooltipStats(link, id, slotId)
  local key = tostring(id or link or "")
  if key == "" then return nil, false end
  if tipStatCache[key] then return tipStatCache[key], true end
  local lines = collectTooltipLines(link, id, slotId)
  if not lines or #lines < 3 then return nil, false end
  for _, text in ipairs(lines) do
    if tooltipPending(text) then return nil, false end
  end
  local out = parseTooltipStats(lines)
  tipStatCache[key] = out
  return out, true
end

local function mergeStats(base, extra)
  local out = {}
  for k, v in pairs(base or {}) do out[k] = tonumber(v) or 0 end
  for k, v in pairs(extra or {}) do
    local n = tonumber(v) or 0
    if n > (out[k] or 0) then out[k] = n end
  end
  return out
end

local function statsFor(link, id, slotId)
  local stats = statsOf(link)
  if id then stats = mergeStats(stats, statsOf(itemLink(id))) end
  local tip, ready = scanTooltipStats(link, id, slotId)
  stats = mergeStats(stats, tip)
  if ready then return stats, true end
  if not C_TooltipInfo and not CreateFrame then
    return stats, statsKnown(stats)
  end
  return stats, false
end

local function activeSpecName()
  if GetSpecialization and GetSpecializationInfo then
    local idx = GetSpecialization()
    if idx then
      local name = select(2, GetSpecializationInfo(idx))
      if type(name) == "string" and name ~= "" then return name end
    end
  end
  if GetNumTalentTabs and GetTalentTabInfo then
    local best, bestPts = "", -1
    local n = tonumber(GetNumTalentTabs()) or 0
    for i = 1, n do
      local name, _, pts = GetTalentTabInfo(i)
      pts = tonumber(pts) or 0
      if type(name) == "string" and pts > bestPts then
        best, bestPts = name, pts
      end
    end
    if bestPts > 0 then return best end
  end
  if C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo then
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if ok and configID then
      local okc, info = pcall(C_Traits.GetConfigInfo, configID)
      local treeID = okc and type(info) == "table" and info.treeIDs and info.treeIDs[1]
      if treeID and C_Traits.GetGroupDisplayInfoByTreeID and C_Traits.GetGroupCurrencyInfo then
        local okg, groups = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
        if okg and type(groups) == "table" then
          local gids, names = {}, {}
          for _, g in ipairs(groups) do
            local gid = g.groupID or g.ID or g.traitNodeGroupID
            if gid then
              gids[#gids + 1] = gid
              names[gid] = g.displayName or g.name or ""
            end
          end
          local okp, infos = pcall(C_Traits.GetGroupCurrencyInfo, configID, gids)
          if okp and type(infos) == "table" then
            local best, bestPts = "", -1
            for _, row in ipairs(infos) do
              local gid = row.traitNodeGroupID or row.groupID
              local spent = 0
              for _, c in ipairs(row.currencyInfos or {}) do
                spent = spent + (tonumber(c.spent) or 0)
              end
              if spent > bestPts then
                bestPts = spent
                best = names[gid] or best
              end
            end
            if bestPts > 0 then return best end
          end
        end
      end
    end
  end
  return ""
end

local function specRole()
  local c = classFile()
  local spec = activeSpecName()
  if spec:find("神圣", 1, true) or spec:find("恢复", 1, true) or spec:find("治疗", 1, true) or spec:find("戒律", 1, true) then
    return "heal"
  end
  if spec:find("防护", 1, true) or spec:find("守护", 1, true) then return "tank" end
  if c == "DRUID" and spec:find("野性", 1, true) then return "melee" end
  if c == "SHAMAN" and spec:find("增强", 1, true) then return "melee" end
  if c == "PALADIN" then return "melee" end
  if c == "WARRIOR" or c == "ROGUE" or c == "HUNTER" then return "melee" end
  if c == "PRIEST" or c == "MAGE" or c == "WARLOCK" then return "caster" end
  if c == "DRUID" or c == "SHAMAN" then return "caster" end
  return "melee"
end

local function specWeights()
  local role = specRole()
  local c = classFile()
  if role == "heal" then
    return {
      INTELLECT = 0.9, SPIRIT = 0.9, HEAL = 1.2, SPELL_POWER = 0.45, MP5 = 1.2,
      CRIT = 0.35, HASTE = 0.45, STAMINA = 0.2, WEAPON_DPS = 0.3,
    }
  end
  if role == "tank" then
    local primary = (c == "DRUID") and "AGILITY" or "STRENGTH"
    return {
      STAMINA = 1.0, DEFENSE = 1.3, DODGE = 0.8, PARRY = 0.8, BLOCK = 0.6,
      [primary] = 0.6, ARMOR = 0.01, HIT = 0.4, CRIT = 0.3, WEAPON_DPS = 2.5,
      SPELL_POWER = (c == "PALADIN" or c == "DRUID") and 0.35 or 0,
    }
  end
  if role == "caster" then
    local spec = activeSpecName()
    local school = {
      ARCANE_SPELL_POWER = 0.25, FIRE_SPELL_POWER = 0.25, FROST_SPELL_POWER = 0.25,
      NATURE_SPELL_POWER = 0.25, SHADOW_SPELL_POWER = 0.25, HOLY_SPELL_POWER = 0.25,
    }
    if spec:find("奥术", 1, true) then school.ARCANE_SPELL_POWER = 1.25
    elseif spec:find("火焰", 1, true) or spec:find("毁灭", 1, true) then school.FIRE_SPELL_POWER = 1.25
    elseif spec:find("冰霜", 1, true) then school.FROST_SPELL_POWER = 1.25
    elseif spec:find("暗影", 1, true) or spec:find("痛苦", 1, true) then school.SHADOW_SPELL_POWER = 1.25
    elseif spec:find("元素", 1, true) then school.NATURE_SPELL_POWER = 1.25
    elseif spec:find("平衡", 1, true) then
      school.ARCANE_SPELL_POWER = 0.8
      school.NATURE_SPELL_POWER = 0.7
    end
    school.INTELLECT = 1.0
    school.SPELL_POWER = 1.25
    school.HIT = 1.1
    school.CRIT = 0.7
    school.HASTE = 0.55
    school.SPIRIT = 0.25
    school.STAMINA = 0.15
    school.MP5 = 0.35
    school.SPELL_PEN = 0.45
    school.WEAPON_DPS = 0.45
    return school
  end
  local primary = (c == "HUNTER" or c == "ROGUE" or c == "DRUID" or c == "SHAMAN") and "AGILITY" or "STRENGTH"
  return {
    [primary] = 1.0, ATTACK_POWER = 0.5, HIT = 1.0, CRIT = 0.6, HASTE = 0.45,
    STAMINA = 0.2, WEAPON_DPS = 4.0, AGILITY = (primary == "STRENGTH") and 0.4 or 1.0,
  }
end

local function specScore(stats)
  local weights = specWeights()
  local score = 0
  for k, w in pairs(weights) do
    score = score + (tonumber(stats and stats[k]) or 0) * (tonumber(w) or 0)
  end
  return score
end

local SLOT_ID = {
  HEAD = 1, NECK = 2, SHOULDER = 3, BACK = 15, CHEST = 5, WAIST = 6, LEGS = 7,
  FEET = 8, WRIST = 9, HANDS = 10, FINGER1 = 11, FINGER2 = 12, TRINKET1 = 13,
  TRINKET2 = 14, MAINHAND = 16, OFFHAND = 17, RELIC = 18,
}

local function equipped(slot)
  local id = SLOT_ID[slot]
  if not id or not GetInventoryItemLink then return nil end
  local link = GetInventoryItemLink("player", id)
  if not link then return { name = nil, score = 0, ilvl = 0, gs = 0, empty = true, ready = true } end
  local itemId = GetInventoryItemID and GetInventoryItemID("player", id) or nil
  if not itemId then itemId = tonumber(tostring(link):match("item:(%d+)")) end
  if itemId and C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, itemId)
  end
  local name
  if GetItemInfo then
    local ok, n = pcall(GetItemInfo, link)
    if ok then name = n end
    if not name and itemId then
      ok, n = pcall(GetItemInfo, itemId)
      if ok then name = n end
    end
  end
  if (not name) and C_Item and C_Item.GetItemInfo then
    local ok, n = pcall(C_Item.GetItemInfo, link)
    if ok then name = n end
  end
  local stats, statsReady = statsFor(link, itemId, id)
  local ilvl = itemLevelOf(itemId, link)
  local quality, equipLoc = itemQualityAndLoc(link, itemId)
  local score = specScore(stats)
  local ready = (type(name) == "string" and name ~= "") and statsReady
  return {
    name = name,
    score = score,
    ilvl = ilvl,
    quality = quality,
    equipLoc = equipLoc,
    link = link,
    empty = false,
    ready = ready and true or false,
  }
end

local function worseSlot(a, b)
  local ea, eb = equipped(a), equipped(b)
  if (ea.score or 0) < (eb.score or 0) then return a, ea end
  if (eb.score or 0) < (ea.score or 0) then return b, eb end
  if (ea.ilvl or 0) <= (eb.ilvl or 0) then return a, ea end
  return b, eb
end

local function usable(info)
  if not info or not info.name then return false end
  local q = tonumber(info.quality) or 0
  -- 绿/蓝/紫；白灰材料在无部位时也会被 slot 过滤掉
  if q < 2 or q > 4 then return false end
  local req = tonumber(info.req) or 0
  if req > playerLevel() then return false end
  if req > 0 and req < ahMinLevel() then return false end
  -- 不用 IsUsableItem：Forever 上对未入包的装绑常误判 false，会把提升全滤掉
  return true
end

local function itemIcon(id)
  if id and C_Item and C_Item.GetItemIconByID then
    local ok, tex = pcall(C_Item.GetItemIconByID, id)
    if ok and tex then return tex end
  end
  if id and GetItemIcon then
    local ok, tex = pcall(GetItemIcon, id)
    if ok and tex then return tex end
  end
  if id and GetItemInfo then
    local ok, _, _, _, _, _, _, _, _, _, texture = pcall(GetItemInfo, id)
    if ok and texture then return texture end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function weaponSetGs()
  local mh = equipped("MAINHAND")
  local oh = equipped("OFFHAND")
  if mh and not mh.empty and not mh.ready then return nil, "loading" end
  if mh and mh.equipLoc == "INVTYPE_2HWEAPON" then
    return mh.score or 0
  end
  if oh and not oh.empty and not oh.ready then return nil, "loading" end
  return (mh and (mh.score or 0) or 0) + (oh and (oh.score or 0) or 0)
end

local bagCache = { dirty = true, ready = false, best = {}, rings = {}, trinkets = {} }

local function containerNumSlots(bag)
  if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
    local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
    if ok and tonumber(n) then return tonumber(n) end
  end
  if type(GetContainerNumSlots) == "function" then
    local ok, n = pcall(GetContainerNumSlots, bag)
    if ok and tonumber(n) then return tonumber(n) end
  end
  return 0
end

local function containerItemLink(bag, slot)
  if C_Container and type(C_Container.GetContainerItemLink) == "function" then
    local ok, link = pcall(C_Container.GetContainerItemLink, bag, slot)
    if ok and type(link) == "string" and link ~= "" then return link end
  end
  if type(GetContainerItemLink) == "function" then
    local ok, link = pcall(GetContainerItemLink, bag, slot)
    if ok and type(link) == "string" and link ~= "" then return link end
  end
  return nil
end

local function markBagCacheDirty()
  bagCache.dirty = true
  clearLiveSlotCache()
end

local function rebuildBagCache()
  if not bagCache.dirty and bagCache.ready then return true end
  local best, rings, trinkets = {}, {}, {}
  local pending = false
  local maxBag = tonumber(NUM_BAG_SLOTS) or 4
  if maxBag < 4 then maxBag = 4 end
  for bag = 0, maxBag do
    local slots = containerNumSlots(bag)
    for slot = 1, slots do
      local link = containerItemLink(bag, slot)
      local id = link and tonumber(link:match("item:(%d+)"))
      if id and id > 0 then
        if C_Item and C_Item.RequestLoadItemDataByID then
          pcall(C_Item.RequestLoadItemDataByID, id)
        end
        local info = itemInfo(id)
        if link then info.link = link end
        local loc = info.equipLoc
        if not info.name or type(loc) ~= "string" or loc == "" then
          -- 单件背包物品没读到时先跳过，不能把整张提升列表卡住
          pending = true
        elseif loc ~= "INVTYPE_NON_EQUIP" and loc ~= "INVTYPE_BAG" then
          local req = tonumber(info.req) or 0
          if req <= playerLevel() then
            local stats, statsReady = statsFor(link, id)
            if not statsReady then
              pending = true
            else
              local score = specScore(stats)
              if loc == "INVTYPE_FINGER" then
                rings[#rings + 1] = score
              elseif loc == "INVTYPE_TRINKET" then
                trinkets[#trinkets + 1] = score
              else
                local group = EQUIPLOC_TO_GROUP[loc]
                if loc == "INVTYPE_THROWN" then group = "RELIC" end
                if group and score > (best[group] or 0) then best[group] = score end
              end
            end
          end
        end
      end
    end
  end
  bagCache.best = best
  bagCache.rings = rings
  bagCache.trinkets = trinkets
  bagCache.ready = true
  bagCache.dirty = pending
  bagCache.pending = pending
  return true
end

local function secondBest(scores)
  table.sort(scores, function(a, b) return a > b end)
  if #scores < 2 then return 0 end
  return scores[2] or 0
end

-- 背包里已能换上的装备也算当前底线，避免再推荐更差的拍卖行货
local function ownedSlotBaseline(slot)
  rebuildBagCache()
  if slot == "FINGER" or slot == "FINGER1" or slot == "FINGER2" then
    local scores = {}
    local a, b = equipped("FINGER1"), equipped("FINGER2")
    if a and not a.empty then
      if not a.ready then return nil, "loading" end
      scores[#scores + 1] = a.score or 0
    end
    if b and not b.empty then
      if not b.ready then return nil, "loading" end
      scores[#scores + 1] = b.score or 0
    end
    for _, s in ipairs(bagCache.rings) do scores[#scores + 1] = s end
    return secondBest(scores)
  end
  if slot == "TRINKET" or slot == "TRINKET1" or slot == "TRINKET2" then
    local scores = {}
    local a, b = equipped("TRINKET1"), equipped("TRINKET2")
    if a and not a.empty then
      if not a.ready then return nil, "loading" end
      scores[#scores + 1] = a.score or 0
    end
    if b and not b.empty then
      if not b.ready then return nil, "loading" end
      scores[#scores + 1] = b.score or 0
    end
    for _, s in ipairs(bagCache.trinkets) do scores[#scores + 1] = s end
    return secondBest(scores)
  end
  if slot == "TWOHAND" then
    local setScore, why = weaponSetGs()
    if why == "loading" then return nil, "loading" end
    return math.max(setScore or 0, bagCache.best.TWOHAND or 0)
  end
  local worn = equipped(slot)
  if worn and not worn.empty and not worn.ready then return nil, "loading" end
  local base = worn and (worn.score or 0) or 0
  return math.max(base, bagCache.best[slot] or 0)
end

local function upgradeAgainst(info, slot)
  local worn = equipped(slot == "TWOHAND" and "MAINHAND" or slot)
  -- 身上有装备但属性还没读到：不能按空槽来算提升
  if slot ~= "TWOHAND" and worn and not worn.empty and not worn.ready then
    return nil, "loading"
  end
  if worn and worn.name and info.name and worn.name == info.name then
    return nil
  end
  local itemIlvl = tonumber(info.ilvl) or 0
  if itemIlvl <= 0 then itemIlvl = itemLevelOf(info.id, info.link) end
  local quality = tonumber(info.quality)
  local equipLoc = info.equipLoc
  if not quality or not equipLoc then
    local q, loc = itemQualityAndLoc(info.link, info.id)
    quality = quality or q
    equipLoc = equipLoc or loc
  end
  local stats, statsReady = statsFor(info.link, info.id)
  if not statsReady then return nil, "loading" end
  local score = specScore(stats)
  if score <= 0 then return nil end
  local base = worn and (worn.score or 0) or 0
  local wornIlvl = worn and tonumber(worn.ilvl) or 0
  if slot == "TWOHAND" or equipLoc == "INVTYPE_2HWEAPON" then
    local setScore, why = weaponSetGs()
    if why == "loading" then return nil, "loading" end
    base = setScore or 0
  elseif slot == "OFFHAND" then
    local mh = equipped("MAINHAND")
    if mh and mh.equipLoc == "INVTYPE_2HWEAPON" then
      return nil
    end
  elseif slot == "MAINHAND" and worn and worn.equipLoc == "INVTYPE_2HWEAPON" then
    local oh = equipped("OFFHAND")
    if oh and not oh.empty and not oh.ready then return nil, "loading" end
    base = worn.score or 0
  end
  local owned, ownedWhy = ownedSlotBaseline(slot)
  if ownedWhy == "loading" then return nil, "loading" end
  if (tonumber(owned) or 0) > base then
    base = owned
  end
  local ilvlGain = itemIlvl - wornIlvl
  local gain = score - base
  if gain >= 1 then
    return {
      id = info.id,
      name = info.name,
      link = info.link,
      icon = itemIcon(info.id),
      quality = quality or info.quality,
      slot = slot,
      score = score,
      gain = gain,
      ilvl = itemIlvl,
      ilvl_gain = ilvlGain,
    }
  end
  return nil
end

local function consider(id, source)
  local info = itemInfo(id)
  -- 客户端尚未缓存物品数据：调用方应重试，不能当「不是提升」丢掉
  if not info or not info.name then return nil, "loading" end
  if not usable(info) then return nil, "usable" end
  local equipLoc = info.equipLoc
  if type(equipLoc) ~= "string" or equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP" then
    -- 名字到了但部位未到，再等几帧
    return nil, "loading"
  end
  local slot
  if equipLoc == "INVTYPE_FINGER" then
    slot = worseSlot("FINGER1", "FINGER2")
  elseif equipLoc == "INVTYPE_TRINKET" then
    slot = worseSlot("TRINKET1", "TRINKET2")
  else
    local map = {
      INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER",
      INVTYPE_CLOAK = "BACK", INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "CHEST",
      INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET",
      INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HANDS", INVTYPE_WEAPON = "MAINHAND",
      INVTYPE_2HWEAPON = "TWOHAND", INVTYPE_WEAPONMAINHAND = "MAINHAND",
      INVTYPE_WEAPONOFFHAND = "OFFHAND", INVTYPE_SHIELD = "OFFHAND",
      INVTYPE_HOLDABLE = "OFFHAND", INVTYPE_RANGED = "RELIC", INVTYPE_RANGEDRIGHT = "RELIC",
      INVTYPE_THROWN = "RELIC", INVTYPE_RELIC = "RELIC",
    }
    slot = map[equipLoc]
  end
  if not slot then return nil, "slot" end
  local _, statsReady = statsFor(info.link, id)
  if not statsReady then
    return nil, "loading"
  end
  if classArmorOk and not classArmorOk(id, slot) then
    return nil, "usable"
  end
  if classWeaponOk and not classWeaponOk(id, equipLoc) then
    return nil, "usable"
  end
  local up, why = upgradeAgainst(info, slot)
  if why == "loading" then return nil, "loading" end
  if up then
    up.source = source
    return up
  end
  return nil, "gain"
end

local function itemIdFromLink(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

local function lootItemId(index)
  if C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex then
    local ok, info = pcall(C_EncounterJournal.GetLootInfoByIndex, index)
    if ok and type(info) == "table" then
      local id = tonumber(info.itemID or info.itemId)
      if id then return id end
      id = itemIdFromLink(info.link or info.itemLink)
      if id then return id end
    end
  end
  if EJ_GetLootInfoByIndex then
    local ok, a, b, c, d, e, f = pcall(EJ_GetLootInfoByIndex, index)
    if ok then
      -- 新接口第一项是物品 ID；经典接口第五项是物品 ID，第六项是链接
      if type(a) == "number" and a > 100 then return a end
      if type(e) == "number" and e > 0 then return e end
      if type(f) == "number" and f > 0 then return f end
      return itemIdFromLink(f) or itemIdFromLink(e) or itemIdFromLink(b)
    end
  end
  return nil
end

function WGA.UpgradeDungeonList()
  if cache.dungeon and (GetTime() - cache.at) < 20 then return cache.dungeon end
  local groups = {}
  if not EJ_GetInstanceByIndex then
    cache.dungeon = groups
    return groups
  end
  local tiers = 1
  if EJ_GetNumTiers then tiers = math.max(1, tonumber(EJ_GetNumTiers()) or 1) end
  local seenInst = {}
  for tier = 1, tiers do
    if EJ_SelectTier then pcall(EJ_SelectTier, tier) end
    local i = 1
    while i < 80 do
      local instanceID, name = EJ_GetInstanceByIndex(i, false)
      if not instanceID then break end
      if not seenInst[instanceID] then
        seenInst[instanceID] = true
        pcall(EJ_SelectInstance, instanceID)
        local ups = {}
        local seen = {}
        local e = 1
        while e < 30 do
          local encName, _, encounterID = EJ_GetEncounterInfoByIndex(e, instanceID)
          if not encName then break end
          if EJ_SelectEncounter and encounterID then pcall(EJ_SelectEncounter, encounterID) end
          local nLoot = (EJ_GetNumLoot and EJ_GetNumLoot()) or 0
          for li = 1, nLoot do
            local itemID = lootItemId(li)
            if itemID and not seen[itemID] then
              seen[itemID] = true
              local up = consider(itemID, name)
              if up then ups[#ups + 1] = up end
            end
          end
          e = e + 1
        end
        if #ups > 0 then
          table.sort(ups, function(a, b)
            if a.gain ~= b.gain then return a.gain > b.gain end
            return (a.ilvl or 0) > (b.ilvl or 0)
          end)
          groups[#groups + 1] = { name = name, id = instanceID, items = ups, count = #ups }
        end
      end
      i = i + 1
    end
  end
  table.sort(groups, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return tostring(a.name) < tostring(b.name)
  end)
  cache.dungeon = groups
  cache.at = GetTime()
  return groups
end

local function priceText(unit)
  unit = tonumber(unit)
  if unit and unit > 0 then
    if GetCoinTextureString then return GetCoinTextureString(unit) end
    if WGA.EnchantFormatMoneyIcon then return WGA.EnchantFormatMoneyIcon(unit) end
    return tostring(unit)
  end
  return "无报价"
end

local function isEquipCandidate(id)
  -- Forever / 零售：优先 C_Item 表结构
  if C_Item and C_Item.GetItemInfoInstant then
    local ok, info = pcall(C_Item.GetItemInfoInstant, id)
    if ok and type(info) == "table" then
      local classID = tonumber(info.classID or info.itemClassID)
      if classID == 2 or classID == 4 then return true end
      local equipLoc = info.inventoryTypeName or info.equipLoc or info.itemEquipLoc
      if type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP" and equipLoc ~= "INVTYPE_BAG" then
        return true
      end
      return false
    end
  end
  if GetItemInfoInstant then
    local ok, a, b, c, d, e, f, g = pcall(GetItemInfoInstant, id)
    if ok then
      for _, v in ipairs({ f, g, e, d, c, b, a }) do
        if v == 2 or v == 4 then return true end
      end
      for _, v in ipairs({ d, c, b, e, a }) do
        if type(v) == "string" and v:find("^INVTYPE_") and v ~= "INVTYPE_NON_EQUIP" and v ~= "INVTYPE_BAG" then
          return true
        end
      end
      return false
    end
  end
  -- Instant 失败：未知，不放行（避免 7k+ 材料灌进队列）
  return false
end

local function requestItem(id)
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  elseif C_Item and C_Item.RequestLoadItemData then
    pcall(C_Item.RequestLoadItemData, id)
  end
end

--- 用已加载的 GetItemInfo 判断部位；未加载返回 nil, "loading"
local function classifyLoadedItem(id)
  local info = itemInfo(id)
  if not info or not info.name then return nil, "loading" end
  local loc = info.equipLoc
  if type(loc) ~= "string" or loc == "" or loc == "INVTYPE_NON_EQUIP" or loc == "INVTYPE_BAG" then
    return nil, "none"
  end
  local group = EQUIPLOC_TO_GROUP[loc]
  if group then return group, "ok" end
  if loc:find("^INVTYPE_") then return AH_PENDING, "ok" end
  return nil, "none"
end

local SLOT_GROUP_ORDER = {
  "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET",
  "FINGER", "TRINKET", "MAINHAND", "TWOHAND", "OFFHAND", "RELIC",
}

local SLOT_GROUP_LABEL = {
  HEAD = "头部", NECK = "颈部", SHOULDER = "肩部", BACK = "背部", CHEST = "胸部",
  WRIST = "手腕", HANDS = "手", WAIST = "腰部", LEGS = "腿部", FEET = "脚",
  FINGER = "手指", TRINKET = "饰品", MAINHAND = "主手", TWOHAND = "双手", OFFHAND = "副手", RELIC = "远程",
}

local function slotGroupKey(slot)
  if slot == "FINGER1" or slot == "FINGER2" then return "FINGER" end
  if slot == "TRINKET1" or slot == "TRINKET2" then return "TRINKET" end
  return slot
end

local function upgradeCharKey()
  local name = (UnitName and UnitName("player")) or ""
  local realm = (GetRealmName and GetRealmName()) or ""
  if name == "" then return "unknown" end
  return string.lower(name .. "@" .. realm)
end

local function ahCharStore(create)
  WGADB = WGADB or {}
  if type(WGADB.upgrade_ah_chars) ~= "table" then WGADB.upgrade_ah_chars = {} end
  local key = upgradeCharKey()
  local store = WGADB.upgrade_ah_chars[key]
  if type(store) ~= "table" then
    if not create then return nil, key end
    store = { slots = {} }
    WGADB.upgrade_ah_chars[key] = store
  end
  if type(store.slots) ~= "table" then store.slots = {} end
  return store, key
end

local function clearAhCharStore()
  local store = ahCharStore(false)
  if store then
    store.slots = {}
    store.at = nil
    store.level = nil
    store.class = nil
    store.ready = nil
    store.source = nil
    store.priced = nil
    store.classified = nil
    store.found = nil
  end
  cache.ah = nil
  cache.ahGroups = nil
  cache.ahReady = false
  cache.ahLiveSlots = {}
end

local function instantSlotGroup(id)
  if C_Item and C_Item.GetItemInfoInstant then
    local ok, info = pcall(C_Item.GetItemInfoInstant, id)
    if ok and type(info) == "table" then
      local equipLoc = info.inventoryTypeName or info.equipLoc or info.itemEquipLoc
      if type(equipLoc) == "string" then
        local g = EQUIPLOC_TO_GROUP[equipLoc]
        if g then return g end
      end
    elseif ok and type(info) == "string" then
      -- 少数客户端直接返回 equipLoc
      local g = EQUIPLOC_TO_GROUP[info]
      if g then return g end
    end
  end
  if GetItemInfoInstant then
    local ok, a, b, c, d, e = pcall(GetItemInfoInstant, id)
    if ok then
      for _, v in ipairs({ d, c, b, e, a }) do
        if type(v) == "string" and EQUIPLOC_TO_GROUP[v] then
          return EQUIPLOC_TO_GROUP[v]
        end
      end
    end
  end
  return nil
end

local function copyItemKey(key)
  if type(key) ~= "table" then return nil end
  local itemID = tonumber(key.itemID) or 0
  if itemID <= 0 then return nil end
  return {
    itemID = itemID,
    itemLevel = tonumber(key.itemLevel) or 0,
    itemSuffix = tonumber(key.itemSuffix) or 0,
    battlePetSpeciesID = tonumber(key.battlePetSpeciesID) or 0,
  }
end

local function compactAhItem(up)
  local key = copyItemKey(up.itemKey)
  return {
    id = up.id,
    name = up.name,
    quality = up.quality,
    gain = math.floor((tonumber(up.gain) or 0) + 0.5),
    ilvl = up.ilvl,
    ilvl_gain = up.ilvl_gain,
    price = tonumber(up.price_value) or 0,
    slot = up.slot,
    itemLevel = key and key.itemLevel or nil,
    itemSuffix = key and key.itemSuffix or nil,
    battlePetSpeciesID = key and key.battlePetSpeciesID or nil,
  }
end

local function hydrateAhItem(row)
  local id = tonumber(row and row.id)
  if not id then return nil end
  local unit = tonumber(row.price) or 0
  local group = slotGroupKey(row.slot) or instantSlotGroup(id) or "HEAD"
  return {
    id = id,
    name = row.name,
    link = itemLink(id),
    icon = itemIcon(id),
    quality = row.quality,
    slot = row.slot or group,
    slot_group = group,
    slot_label = SLOT_GROUP_LABEL[group] or tostring(group),
    gain = tonumber(row.gain) or 0,
    ilvl = row.ilvl,
    ilvl_gain = row.ilvl_gain,
    price_value = unit,
    price = priceText(unit),
    source = "拍卖行",
    itemKey = copyItemKey({
      itemID = id,
      itemLevel = row.itemLevel,
      itemSuffix = row.itemSuffix,
      battlePetSpeciesID = row.battlePetSpeciesID,
    }),
  }
end

local function packSlotGains(key, items)
  local bands = {}
  for _, up in ipairs(items or {}) do
    local g = math.floor((tonumber(up.gain) or 0) + 0.5)
    local band = bands[g]
    if not band then
      band = { gain = g, items = {} }
      bands[g] = band
    end
    band.items[#band.items + 1] = compactAhItem(up)
  end
  local gains = {}
  for _, band in pairs(bands) do
    table.sort(band.items, function(a, b)
      local pa = tonumber(a.price) or 0
      local pb = tonumber(b.price) or 0
      local ca = pa > 0 and pa or 1e15
      local cb = pb > 0 and pb or 1e15
      if ca ~= cb then return ca < cb end
      return tostring(a.name) < tostring(b.name)
    end)
    gains[#gains + 1] = band
  end
  table.sort(gains, function(a, b) return (a.gain or 0) > (b.gain or 0) end)
  local count = 0
  for _, band in ipairs(gains) do count = count + #(band.items or {}) end
  return {
    key = key,
    label = SLOT_GROUP_LABEL[key] or tostring(key),
    gains = gains,
    count = count,
  }
end

local function sortAhItems(out)
  table.sort(out, function(a, b)
    if a.gain ~= b.gain then return a.gain > b.gain end
    local ia = tonumber(a.ilvl_gain) or 0
    local ib = tonumber(b.ilvl_gain) or 0
    if ia ~= ib then return ia > ib end
    local pa = a.price_value > 0 and a.price_value or 1e15
    local pb = b.price_value > 0 and b.price_value or 1e15
    if pa ~= pb then return pa < pb end
    return tostring(a.name) < tostring(b.name)
  end)
  return out
end

local rebuildAhGroupsFromStore

-- 角色页装备提升，或拍卖行「装备提升」页签，真正显示时才计算
upgradePageShown = function()
  if WGA.IsUpgradePanelVisible and WGA.IsUpgradePanelVisible() then return true end
  if WGA.IsUpgradeAHNativeVisible and WGA.IsUpgradeAHNativeVisible() then return true end
  return false
end

local function scheduleAhRescore()
  if not upgradePageShown() then
    cache.ahLiveStale = true
    return
  end
  if cache.ahRescorePending then return end
  cache.ahRescorePending = true
  local function go()
    cache.ahRescorePending = false
    if not upgradePageShown() then
      cache.ahLiveStale = true
      return
    end
    if ahJob and rebuildAhGroupsFromStore then
      rebuildAhGroupsFromStore()
    else
      cache.ahReady = false
      cache.ahGroups = nil
      cache.ah = nil
      cache.ahLiveSlots = {}
    end
    if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
    if WGA.RefreshUpgradeAHNative then pcall(WGA.RefreshUpgradeAHNative) end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.15, go)
  else
    go()
  end
end

-- 列出时按当前穿着重算提升，不再沿用扫描当时写下的旧数值
local function liveAhItem(row)
  local id = tonumber(row and row.id)
  if not id then return nil end
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
  local up, reason = consider(id, "拍卖行")
  if bagCache.pending then cache.ahRescoreWait = true end
  if reason == "loading" then
    cache.ahRescoreWait = true
    return nil
  end
  if not up then return nil end
  local unit = tonumber(row.price) or 0
  local group = slotGroupKey(up.slot) or instantSlotGroup(id) or slotGroupKey(row.slot) or "HEAD"
  up.slot_group = group
  up.slot_label = SLOT_GROUP_LABEL[group] or tostring(group)
  up.price_value = unit
  up.price = priceText(unit)
  up.gain = math.floor((tonumber(up.gain) or 0) + 0.5)
  up.itemKey = copyItemKey({
    itemID = id,
    itemLevel = row.itemLevel,
    itemSuffix = row.itemSuffix,
    battlePetSpeciesID = row.battlePetSpeciesID,
  }) or up.itemKey
  return up
end

local function slotStoreCount(slot)
  if type(slot) ~= "table" then return 0 end
  local count = tonumber(slot.count) or 0
  if count > 0 then return count end
  for _, band in ipairs(slot.gains or {}) do
    count = count + #(band.items or {})
  end
  return count
end

-- 列表只保留部件和件数。逐件重算放到当前选中的部件，避免一打开就处理全部装备。
local function uiGroupsFromStore(store)
  local groups = {}
  if type(store) ~= "table" or type(store.slots) ~= "table" then return groups end
  for _, key in ipairs(SLOT_GROUP_ORDER) do
    local stored = slotStoreCount(store.slots[key])
    local live = cache.ahLiveCounts and cache.ahLiveCounts[key]
    local count = live ~= nil and live or stored
    if stored > 0 or count > 0 then
      groups[#groups + 1] = {
        key = key,
        label = SLOT_GROUP_LABEL[key] or key,
        count = count,
      }
    end
  end
  return groups
end

clearLiveSlotCache = function()
  cache.ahLiveSlots = {}
end

local function clearLiveCounts()
  cache.ahLiveCounts = {}
end

local function rememberLiveCount(key, items)
  if not key or key == "" then return end
  cache.ahLiveCounts = cache.ahLiveCounts or {}
  -- 件数跟当前能列出的装备一致；未载入完的条目稍后重算再改
  cache.ahLiveCounts[key] = #(items or {})
end

local function liveItemsForSlot(store, key)
  local items = {}
  cache.ahRescoreWait = false
  local slot = store and store.slots and store.slots[key]
  if type(slot) ~= "table" then return items end
  local seen = {}
  for _, band in ipairs(slot.gains or {}) do
    for _, row in ipairs(band.items or {}) do
      local id = tonumber(row and row.id)
      if id and not seen[id] then
        seen[id] = true
        local item = liveAhItem(row)
        if item then
          local group = item.slot_group or slotGroupKey(item.slot) or key
          if group == key then items[#items + 1] = item end
        end
      end
    end
  end
  sortAhItems(items)
  if cache.ahRescoreWait or bagCache.pending then
    cache.ahRescoreTries = (tonumber(cache.ahRescoreTries) or 0) + 1
    if cache.ahRescoreTries <= 40 then scheduleAhRescore() end
  else
    cache.ahRescoreTries = 0
  end
  return items
end

local function flatItemsFromGroups(groups)
  local out = {}
  for _, g in ipairs(groups or {}) do
    for _, item in ipairs(g.items or {}) do
      out[#out + 1] = item
    end
  end
  return out
end

rebuildAhGroupsFromStore = function()
  local store = ahCharStore(false)
  clearLiveSlotCache()
  if not store or type(store.slots) ~= "table" then
    cache.ahGroups = cache.ahGroups or {}
    cache.ah = cache.ah or {}
    return
  end
  cache.ahGroups = uiGroupsFromStore(store)
  cache.ah = {}
  if scheduleAhCountRefresh then scheduleAhCountRefresh() end
end

local function loadAhFromStore()
  local store = ahCharStore(false)
  if not store or type(store.slots) ~= "table" then return false end
  -- 旧版曾把空结果写成 at 却无 ready，会永远显示空白；只认正式完成的存档
  if store.ready ~= true then return false end
  -- 旧版 Auctionator 全库扫描的空/过期记录不再沿用
  if store.source ~= "ah_query" then return false end
  local groups = uiGroupsFromStore(store)
  local stamp = tonumber(store.at) or 0
  if cache.ahReady and cache.at == stamp then
    cache.ahGroups = groups
    return true
  end
  cache.ahGroups = groups
  cache.ah = {}
  clearLiveSlotCache()
  cache.at = stamp
  cache.ahReady = true
  cache.ahDiag = {
    priced = store.priced,
    classified = store.classified,
    found = tonumber(store.found) or 0,
    skipped_load = store.skipped_load,
    skipped_usable = store.skipped_usable,
    skipped_gain = store.skipped_gain,
    ready = true,
  }
  if scheduleAhCountRefresh then scheduleAhCountRefresh() end
  return true
end

local function saveAhStoreMeta(store, extra)
  store.at = (time and time()) or ((GetTime and GetTime()) or 0)
  store.level = playerLevel()
  store.class = classFile()
  if type(extra) == "table" then
    for k, v in pairs(extra) do store[k] = v end
  end
end

local function notifyAhProgress()
  if WGA.OnUpgradeAHProgress then pcall(WGA.OnUpgradeAHProgress, WGA.UpgradeAHProgress()) end
end

local AH_LOG_MAX = 80

local function ahLogNow()
  if time then return time() end
  if GetTime then return GetTime() end
  return 0
end

--- 处理过程日志：写入 WGADB.debug.upgrade_ah_log；echo 时同步打聊天
local function ahLog(kind, text, echo)
  WGADB = WGADB or {}
  if type(WGADB.debug) ~= "table" then WGADB.debug = {} end
  local log = WGADB.debug.upgrade_ah_log
  if type(log) ~= "table" then
    log = {}
    WGADB.debug.upgrade_ah_log = log
  end
  local entry = {
    at = ahLogNow(),
    kind = tostring(kind or "info"),
    text = tostring(text or ""),
    char = upgradeCharKey(),
  }
  log[#log + 1] = entry
  while #log > AH_LOG_MAX do table.remove(log, 1) end
  if echo and print then
    print(string.format("|cff33ff99WGA提升|r [%s] %s", entry.kind, entry.text))
  end
end

function WGA.UpgradeAHLogDump(limit)
  local log = type(WGADB) == "table" and type(WGADB.debug) == "table" and WGADB.debug.upgrade_ah_log or nil
  if type(log) ~= "table" or #log == 0 then
    print("|cff33ff99WGA|r 装备提升日志为空：打开拍卖行提升并点「刷新」后再试")
    return
  end
  limit = math.min(tonumber(limit) or AH_LOG_MAX, #log)
  print(string.format("|cff33ff99WGA|r 装备提升处理日志（最近 %d 条）", limit))
  for i = #log - limit + 1, #log do
    local e = log[i]
    local stamp = WGA.FormatTime and WGA.FormatTime(e.at) or tostring(e.at)
    print(string.format("  %s [%s] %s%s",
      tostring(stamp),
      tostring(e.kind),
      tostring(e.text),
      e.char and (" · " .. tostring(e.char)) or ""
    ))
  end
end

local function finishAhJob()
  if not ahJob then return end
  local store = ahCharStore(true)
  -- 扫尾：PENDING 里按 consider 结果归入真实部件
  local pending = ahJob.pendingBySlot
  if type(pending) == "table" then
    for key, items in pairs(pending) do
      if type(items) == "table" and #items > 0 then
        local packed = packSlotGains(key, sortAhItems(items))
        if packed.count > 0 then
          local old = store.slots[key]
          if type(old) == "table" and type(old.gains) == "table" then
            -- 合并已有部件结果
            local merged = {}
            for _, band in ipairs(old.gains or {}) do
              for _, row in ipairs(band.items or {}) do
                local up = hydrateAhItem(row)
                if up then merged[#merged + 1] = up end
              end
            end
            for _, up in ipairs(items) do merged[#merged + 1] = up end
            packed = packSlotGains(key, sortAhItems(merged))
          end
          store.slots[key] = packed
        end
      end
    end
  end
  saveAhStoreMeta(store, {
    ready = true,
    source = "ah_query",
    priced = tonumber(ahJob.totalPrice) or 0,
    classified = tonumber(ahJob.classified) or 0,
    found = tonumber(ahJob.found) or 0,
    skipped_load = tonumber(ahJob.skippedLoad) or 0,
    skipped_usable = tonumber(ahJob.skippedUsable) or 0,
    skipped_gain = tonumber(ahJob.skippedGain) or 0,
  })
  local groups = uiGroupsFromStore(store)
  cache.ahGroups = groups
  cache.ah = {}
  clearLiveSlotCache()
  cache.at = store.at
  cache.ahReady = true
  cache.ahDiag = {
    priced = store.priced,
    classified = store.classified,
    found = tonumber(store.found) or 0,
    skipped_load = store.skipped_load,
    skipped_usable = store.skipped_usable,
    skipped_gain = store.skipped_gain,
  }
  local slotBits = {}
  for _, g in ipairs(groups) do
    slotBits[#slotBits + 1] = string.format("%s=%d", tostring(g.label or g.key), tonumber(g.count) or 0)
  end
  local sampleText = ""
  if type(ahJob.samples) == "table" and #ahJob.samples > 0 then
    sampleText = " | 样例 " .. table.concat(ahJob.samples, ", ")
  end
  ahLog("done", string.format(
    "完成：搜索%d 候选%d 提升%d | 未加载%d 不可用%d 无部位%d 无增益%d | 部件[%s]%s",
    tonumber(store.priced) or 0,
    tonumber(store.classified) or 0,
    tonumber(store.found) or 0,
    tonumber(store.skipped_load) or 0,
    tonumber(store.skipped_usable) or 0,
    tonumber(ahJob.skippedSlot) or 0,
    tonumber(store.skipped_gain) or 0,
    (#slotBits > 0) and table.concat(slotBits, ", ") or "无",
    sampleText
  ), true)
  ahJob = nil
  notifyAhProgress()
  if upgradePageShown() then
    if scheduleAhCountRefresh then scheduleAhCountRefresh() end
    if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
    if WGA.RefreshUpgradeAHNative then pcall(WGA.RefreshUpgradeAHNative) end
  else
    cache.ahLiveStale = true
  end
end

local function scheduleAh(fn, delay)
  delay = tonumber(delay) or 0
  if C_Timer and C_Timer.After then
    C_Timer.After(math.max(0, delay), fn)
  elseif CreateFrame then
    local f = CreateFrame("Frame")
    local left = delay
    f:SetScript("OnUpdate", function(self, elapsed)
      left = left - (elapsed or 0)
      if left <= 0 then
        self:SetScript("OnUpdate", nil)
        fn()
      end
    end)
  else
    fn()
  end
end

local function abortAhJob()
  ahJob = nil
  ahJobToken = ahJobToken + 1
end

local function nowMs()
  if debugprofilestop then
    local ok, t = pcall(debugprofilestop)
    if ok and tonumber(t) then return tonumber(t) end
  end
  return nil
end

local ahQueryFrame
local ahJobStep

local function scheduleAhJob(delay)
  local token = ahJobToken
  scheduleAh(function()
    if token ~= ahJobToken or not ahJob then return end
    ahJobStep()
  end, delay)
end

-- 每个部件一次拍卖行查询：classID + inventoryType
-- 2=武器 4=护甲；inventoryType 见 Enum.InventoryType
local SLOT_AH_FILTERS = {
  HEAD = { { classID = 4, inventoryType = 1 } },
  NECK = { { classID = 4, inventoryType = 2 } },
  SHOULDER = { { classID = 4, inventoryType = 3 } },
  BACK = { { classID = 4, inventoryType = 16 } },
  CHEST = { { classID = 4, inventoryType = 5 }, { classID = 4, inventoryType = 20 } },
  WRIST = { { classID = 4, inventoryType = 9 } },
  HANDS = { { classID = 4, inventoryType = 10 } },
  WAIST = { { classID = 4, inventoryType = 6 } },
  LEGS = { { classID = 4, inventoryType = 7 } },
  FEET = { { classID = 4, inventoryType = 8 } },
  FINGER = { { classID = 4, inventoryType = 11 } },
  TRINKET = { { classID = 4, inventoryType = 12 } },
  MAINHAND = {
    { classID = 2, inventoryType = 13 },
    { classID = 2, inventoryType = 21 },
  },
  TWOHAND = {
    { classID = 2, inventoryType = 17 },
  },
  OFFHAND = {
    { classID = 2, inventoryType = 22 },
    { classID = 4, inventoryType = 14 },
    { classID = 4, inventoryType = 23 },
  },
  RELIC = {
    { classID = 2, inventoryType = 15 },
    { classID = 2, inventoryType = 25 },
    { classID = 2, inventoryType = 26 },
  },
}

-- 护甲部位按职业甲种过滤：布 1 / 皮 2 / 锁 3 / 板 4
local ARMOR_TYPED_SLOTS = {
  HEAD = true, SHOULDER = true, CHEST = true, WRIST = true,
  HANDS = true, WAIST = true, LEGS = true, FEET = true,
}

local function classArmorSubClass()
  local c = classFile()
  local lv = playerLevel()
  if c == "MAGE" or c == "PRIEST" or c == "WARLOCK" then return 1 end
  if c == "ROGUE" or c == "DRUID" then return 2 end
  if c == "HUNTER" or c == "SHAMAN" then
    if lv >= 40 then return 3 end
    return 2
  end
  if c == "WARRIOR" or c == "PALADIN" then
    if lv >= 40 then return 4 end
    return 3
  end
  return nil
end

local function canUseShield()
  local c = classFile()
  return c == "WARRIOR" or c == "PALADIN" or c == "SHAMAN"
end

local function itemClassAndSub(id)
  if not id then return nil, nil end
  if C_Item and C_Item.GetItemInfoInstant then
    local ok, a, b, c, d, e, classID, subClassID = pcall(C_Item.GetItemInfoInstant, id)
    if ok then
      if type(a) == "table" then
        return tonumber(a.classID or a.itemClassID), tonumber(a.subclassID or a.subClassID or a.itemSubClassID)
      end
      if tonumber(classID) then return tonumber(classID), tonumber(subClassID) end
      if tonumber(e) and tonumber(classID) == nil and type(b) == "string" then
        -- 旧式多返回值里 classID 可能落在后面
      end
    end
  end
  if GetItemInfoInstant then
    local ok, _, _, _, _, _, classID, subClassID = pcall(GetItemInfoInstant, id)
    if ok then return tonumber(classID), tonumber(subClassID) end
  end
  return nil, nil
end

-- 武器子类：单手/双手/远程，按职业能装备的类型过滤
local CLASS_WEAPON_SUBS = {
  WARRIOR = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [16] = true, [18] = true },
  PALADIN = { [0] = true, [1] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true },
  HUNTER = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [18] = true },
  ROGUE = { [2] = true, [3] = true, [4] = true, [7] = true, [13] = true, [15] = true, [16] = true, [18] = true },
  PRIEST = { [4] = true, [10] = true, [15] = true, [19] = true },
  SHAMAN = { [0] = true, [1] = true, [4] = true, [5] = true, [10] = true, [13] = true, [15] = true },
  MAGE = { [7] = true, [10] = true, [15] = true, [19] = true },
  WARLOCK = { [7] = true, [10] = true, [15] = true, [19] = true },
  DRUID = { [4] = true, [5] = true, [10] = true, [13] = true, [15] = true },
}

local WEAPON_2H_SUBS = { [1] = true, [5] = true, [6] = true, [8] = true, [10] = true, [17] = true }
local WEAPON_RANGED_SUBS = { [2] = true, [3] = true, [16] = true, [18] = true, [19] = true }

local function classWeaponSubs()
  return CLASS_WEAPON_SUBS[classFile()] or CLASS_WEAPON_SUBS.WARRIOR
end

function classWeaponOk(id, equipLoc)
  if type(equipLoc) ~= "string" then return true end
  if not (equipLoc:find("WEAPON") or equipLoc:find("RANGED") or equipLoc == "INVTYPE_THROWN" or equipLoc == "INVTYPE_HOLDABLE" or equipLoc == "INVTYPE_SHIELD") then
    return true
  end
  if equipLoc == "INVTYPE_HOLDABLE" or equipLoc == "INVTYPE_SHIELD" then return true end
  local classID, subClassID = itemClassAndSub(id)
  if classID ~= 2 or not subClassID then return true end
  local allow = classWeaponSubs()
  return allow[subClassID] and true or false
end

local function weaponSubclassFilters(want2h, wantRanged)
  local allow = classWeaponSubs()
  local out = {}
  for sub in pairs(allow) do
    local is2h = WEAPON_2H_SUBS[sub] and true or false
    local isRanged = WEAPON_RANGED_SUBS[sub] and true or false
    if wantRanged then
      if isRanged then out[#out + 1] = { classID = 2, subClassID = sub } end
    elseif want2h then
      if is2h then out[#out + 1] = { classID = 2, subClassID = sub } end
    elseif not is2h and not isRanged then
      out[#out + 1] = { classID = 2, subClassID = sub }
    end
  end
  return out
end

function classArmorOk(id, slot)
  local group = slotGroupKey(slot) or slot
  local classID, subClassID = itemClassAndSub(id)
  if group == "BACK" then
    if classID == 4 and subClassID and subClassID ~= 1 then return false end
    return true
  end
  if not ARMOR_TYPED_SLOTS[group] then return true end
  local want = classArmorSubClass()
  if not want or classID ~= 4 or not subClassID then return true end
  return subClassID == want
end

local function slotAhFilters(key)
  local armor = classArmorSubClass()
  if key == "OFFHAND" then
    local out = {
      { classID = 2, inventoryType = 22 },
      { classID = 4, subClassID = 0, inventoryType = 23 },
    }
    if canUseShield() then
      out[#out + 1] = { classID = 4, subClassID = 6, inventoryType = 14 }
    end
    return out
  end
  if key == "MAINHAND" then
    local subs = weaponSubclassFilters(false, false)
    if #subs > 0 then return subs end
  elseif key == "TWOHAND" then
    local subs = weaponSubclassFilters(true, false)
    if #subs > 0 then return subs end
  elseif key == "RELIC" then
    local subs = weaponSubclassFilters(false, true)
    if #subs > 0 then return subs end
  end
  local base = SLOT_AH_FILTERS[key] or {}
  local out = {}
  for _, spec in ipairs(base) do
    local row = { classID = spec.classID, inventoryType = spec.inventoryType }
    if ARMOR_TYPED_SLOTS[key] and armor then
      row.subClassID = armor
    elseif key == "NECK" or key == "FINGER" or key == "TRINKET" or key == "BACK" then
      row.subClassID = (key == "BACK") and 1 or 0
    end
    out[#out + 1] = row
  end
  return out
end

local function browseAh()
  local ah = _G.C_AuctionHouse
  return type(ah) == "table"
    and type(ah.SendBrowseQuery) == "function"
    and type(ah.GetBrowseResults) == "function"
end

local function replicateAh()
  local ah = _G.C_AuctionHouse
  return type(ah) == "table"
    and type(ah.ReplicateItems) == "function"
    and type(ah.GetNumReplicateItems) == "function"
    and type(ah.GetReplicateItemInfo) == "function"
end

local function modernAh()
  return browseAh() or replicateAh()
end

local function replicateCount()
  if not replicateAh() then return 0 end
  local ok, n = pcall(C_AuctionHouse.GetNumReplicateItems)
  return (ok and tonumber(n)) or 0
end

local function auctionHouseOpen()
  if AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() then
    return true
  end
  if AuctionFrame and AuctionFrame.IsShown and AuctionFrame:IsShown() then
    return true
  end
  if CanSendAuctionQuery then
    local ok, can = pcall(CanSendAuctionQuery)
    if ok and can then return true end
  end
  return false
end

function WGA.UpgradeAHBlockReason()
  if not browseAh() and not replicateAh() then
    if type(QueryAuctionItems) ~= "function" or type(GetNumAuctionItems) ~= "function"
      or type(GetAuctionItemInfo) ~= "function" then
      return "nosupport"
    end
  end
  if not auctionHouseOpen() then return "ah_closed" end
  return nil
end

local function canSendAhQuery()
  if not auctionHouseOpen() then return false end
  if browseAh() then
    local readyFn = C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady
    if type(readyFn) == "function" then
      local ok, ready = pcall(readyFn)
      if ok then return ready and true or false end
    end
    return true
  end
  if replicateAh() then
    return true
  end
  if CanSendAuctionQuery then
    local ok, can = pcall(CanSendAuctionQuery)
    if ok then return can and true or false end
  end
  return true
end

local function ensureAhQueryFrame()
  if ahQueryFrame or not CreateFrame then return end
  ahQueryFrame = CreateFrame("Frame")
  local function reg(ev)
    pcall(ahQueryFrame.RegisterEvent, ahQueryFrame, ev)
  end
  reg("AUCTION_ITEM_LIST_UPDATE")
  reg("AUCTION_HOUSE_CLOSED")
  reg("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  reg("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
  reg("AUCTION_HOUSE_BROWSE_FAILURE")
  reg("REPLICATE_ITEM_LIST_UPDATE")
  ahQueryFrame:SetScript("OnEvent", function(_, event)
    if not ahJob then return end
    if event == "AUCTION_HOUSE_CLOSED" then
      ahLog("abort", "拍卖行已关闭，搜索中止", true)
      abortAhJob()
      cache.ahReady = false
      cache.ahBlock = "ah_closed"
      notifyAhProgress()
      if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
      return
    end
    if event == "REPLICATE_ITEM_LIST_UPDATE" and ahJob.mode == "replicate" then
      ahJob.waitingList = false
      ahJob.listReady = true
      ahJob.replicateReady = true
      return
    end
    if not ahJob.waitingList then return end
    if event == "AUCTION_ITEM_LIST_UPDATE"
      or event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"
      or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
      or event == "AUCTION_HOUSE_BROWSE_FAILURE" then
      ahJob.waitingList = false
      ahJob.listReady = true
      if event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        ahJob.browseFailed = true
      end
    end
  end)
end

local function parseAuctionRow(index)
  local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q = pcall(GetAuctionItemInfo, "list", index)
  if not ok then return nil end
  local name = type(a) == "string" and a or nil
  -- Forever / 新接口：count=3 quality=4 buyout=11 itemId=17；旧接口 buyout 可能在 9
  local count = tonumber(c) or 1
  local quality = tonumber(d)
  local buyout = tonumber(j) or 0
  if buyout <= 0 then buyout = tonumber(i) or 0 end
  local itemId = tonumber(q) or tonumber(p)
  local link
  if GetAuctionItemLink then
    local okL, lstr = pcall(GetAuctionItemLink, "list", index)
    if okL and type(lstr) == "string" then link = lstr end
  end
  if (not itemId or itemId <= 0) and link then
    itemId = tonumber(link:match("item:(%d+)"))
  end
  if not itemId or itemId <= 0 then return nil end
  if count < 1 then count = 1 end
  local unit = (buyout > 0) and math.ceil(buyout / count) or 0
  return {
    id = itemId,
    name = name,
    link = link,
    quality = quality,
    price = unit,
    count = count,
  }
end

local function rememberAhRow(bag, row)
  if not row or not row.id then return end
  local q = tonumber(row.quality)
  if q and q < AH_QUALITY_MIN then return end
  local prev = bag[row.id]
  if row.price and row.price > 0 and (not prev or not prev.price or row.price < prev.price) then
    bag[row.id] = row
  elseif not prev then
    bag[row.id] = row
  end
  ahJob.totalPrice = (ahJob.totalPrice or 0) + 1
end

local function harvestCurrentPage()
  local bag = ahJob.slotSeen
  if type(bag) ~= "table" then
    bag = {}
    ahJob.slotSeen = bag
  end
  if ahJob.mode == "modern" then
    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(results) ~= "table" then return 0 end
    local num = 0
    for _, br in ipairs(results) do
      num = num + 1
      local key = type(br) == "table" and br.itemKey or nil
      local itemId = key and tonumber(key.itemID)
      if itemId and itemId > 0 then
        local quality, name, link
        if C_AuctionHouse.GetItemKeyInfo then
          local okI, info = pcall(C_AuctionHouse.GetItemKeyInfo, key)
          if okI and type(info) == "table" then
            quality = tonumber(info.quality)
            name = info.itemName
          end
        end
        if C_Item and C_Item.GetItemLinkByID then
          local okL, lstr = pcall(C_Item.GetItemLinkByID, itemId)
          if okL and type(lstr) == "string" then link = lstr end
        end
        rememberAhRow(bag, {
          id = itemId,
          name = name,
          link = link,
          quality = quality,
          price = tonumber(br.minPrice) or 0,
          count = tonumber(br.totalQuantity) or 1,
          itemKey = copyItemKey(key),
        })
      end
    end
    return num
  end
  local num = 0
  local okN, n = pcall(GetNumAuctionItems, "list")
  if okN then num = tonumber(n) or 0 end
  for i = 1, num do
    rememberAhRow(bag, parseAuctionRow(i))
  end
  return num
end

local function modernBrowseFilters()
  local F = Enum and Enum.AuctionHouseFilter
  local out = {}
  if type(F) ~= "table" then return out end
  if F.UsableOnly ~= nil then out[#out + 1] = F.UsableOnly end
  local names = {
    "UncommonQuality", "RareQuality", "EpicQuality", "LegendaryQuality", "ArtifactQuality",
  }
  for _, name in ipairs(names) do
    if F[name] ~= nil then out[#out + 1] = F[name] end
  end
  return out
end

local function sendModernBrowse(spec)
  local sorts = {}
  if Enum and Enum.AuctionHouseSortOrder then
    sorts[1] = { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }
    if Enum.AuctionHouseSortOrder.Name then
      sorts[2] = { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false }
    end
  end
  local query = {
    searchString = "",
    sorts = sorts,
    minLevel = ahMinLevel(),
    maxLevel = playerLevel(),
    filters = modernBrowseFilters(),
    itemClassFilters = spec and { spec } or {},
  }
  return pcall(C_AuctionHouse.SendBrowseQuery, query)
end

local function sendSlotQuery(key, page)
  if ahJob and ahJob.mode == "modern" then
    local filters = slotAhFilters(key)
    local spec = filters[ahJob.filterPos or 1]
    if ahJob.needMore then
      if type(C_AuctionHouse.RequestMoreBrowseResults) ~= "function" then return false end
      return pcall(C_AuctionHouse.RequestMoreBrowseResults)
    end
    return sendModernBrowse(spec)
  end
  local filters = slotAhFilters(key)
  local minLevel = ahMinLevel()
  local maxLevel = playerLevel()
  -- 新接口：name, minLevel, maxLevel, page, isUsable, quality, getAll, exact, filters
  local ok = pcall(
    QueryAuctionItems,
    "",
    minLevel,
    maxLevel,
    page,
    true,
    AH_QUALITY_MIN,
    false,
    false,
    filters
  )
  if not ok then
    -- 旧接口：name, minLevel, maxLevel, invTypeIndex, classIndex, subclassIndex, page, usable, quality
    ok = pcall(QueryAuctionItems, "", minLevel, maxLevel, 0, 0, 0, page, true, AH_QUALITY_MIN)
  end
  return ok
end

local function browseHasMore()
  if not ahJob or ahJob.mode ~= "modern" then return false end
  if type(C_AuctionHouse.HasFullBrowseResults) ~= "function" then return false end
  local ok, full = pcall(C_AuctionHouse.HasFullBrowseResults)
  if not ok then return false end
  return not full
end

local function startSlotScan(key)
  ahJob.currentSlot = key
  ahJob.page = 0
  ahJob.filterPos = 1
  ahJob.needMore = false
  ahJob.browseFailed = false
  ahJob.slotSeen = {}
  ahJob.slotItems = nil
  ahJob.itemIndex = 1
  ahJob.slotOut = {}
  ahJob.phase = "wait_query"
  ahJob.throttleDeadline = ((GetTime and GetTime()) or 0) + AH_QUERY_TIMEOUT
  ahLog("query", string.format(
    "搜索 %s：等级 %d-%d，可用，稀有度≥优秀",
    SLOT_GROUP_LABEL[key] or key,
    ahMinLevel(),
    playerLevel()
  ), false)
end

local function rememberReplicateRow(index)
  local ah = C_AuctionHouse
  local ok, name, _, count, quality, _, level, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(ah.GetReplicateItemInfo, index)
  if not ok then return end
  itemID = tonumber(itemID)
  local link
  if type(ah.GetReplicateItemLink) == "function" then
    local okL, lstr = pcall(ah.GetReplicateItemLink, index)
    if okL and type(lstr) == "string" then
      link = lstr
      if not itemID or itemID <= 0 then
        itemID = tonumber(lstr:match("item:(%d+)"))
      end
    end
  end
  if not itemID or itemID <= 0 then return end
  count = tonumber(count) or 1
  buyout = tonumber(buyout) or 0
  if count < 1 then count = 1 end
  local unit = (buyout > 0) and math.ceil(buyout / count) or 0
  if unit <= 0 then return end
  quality = tonumber(quality)
  level = tonumber(level)
  if quality and quality < AH_QUALITY_MIN then return end
  if level and level > playerLevel() then return end
  local bag = ahJob.slotSeen
  if type(bag) ~= "table" then
    bag = {}
    ahJob.slotSeen = bag
  end
  rememberAhRow(bag, {
    id = itemID,
    name = type(name) == "string" and name or nil,
    link = link,
    quality = quality,
    price = unit,
    count = count,
  })
end

local function beginBrowseFallback(reason)
  if not browseAh() and type(QueryAuctionItems) ~= "function" then
    ahLog("query", reason or "全量扫描没有返回数据", true)
    finishAhJob()
    return
  end
  ahLog("query", (reason or "全量扫描没有返回数据") .. "，改按部件搜索", true)
  ahJob.mode = browseAh() and "modern" or "legacy"
  ahJob.slotOrder = {}
  for _, key in ipairs(SLOT_GROUP_ORDER) do
    ahJob.slotOrder[#ahJob.slotOrder + 1] = key
  end
  ahJob.slotPos = 1
  startSlotScan(ahJob.slotOrder[1])
  notifyAhProgress()
  scheduleAhJob(0.05)
end

local function beginReplicateRead(count)
  ahJob.replicateTotal = count
  ahJob.readIndex = 0
  ahJob.readBase = 0
  if count > 0 and C_AuctionHouse and C_AuctionHouse.GetReplicateItemInfo then
    local ok0, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, id0 = pcall(C_AuctionHouse.GetReplicateItemInfo, 0)
    local ok1, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, id1 = pcall(C_AuctionHouse.GetReplicateItemInfo, 1)
    if (not ok0 or not tonumber(id0)) and ok1 and tonumber(id1) then
      ahJob.readBase = 1
    end
  end
  ahJob.slotSeen = ahJob.slotSeen or {}
  ahJob.phase = "replicate_read"
  ahLog("load", string.format("开始读取拍卖行全量数据，共 %d 条", count), true)
  notifyAhProgress()
  scheduleAhJob(0)
end

local function startReplicateScan(force)
  ahJob.mode = "replicate"
  ahJob.slotSeen = {}
  ahJob.pendingBySlot = {}
  ahJob.samples = {}
  ahJob.totalPrice = 0
  ahJob.classified = 0
  ahJob.found = 0
  ahJob.skippedLoad = 0
  ahJob.skippedUsable = 0
  ahJob.skippedGain = 0
  ahJob.skippedSlot = 0
  local existing = replicateCount()
  -- 副本手册：冷却中若已有全量缓存，直接整理；刷新则重新请求
  if (not force) and existing > 0 then
    beginReplicateRead(existing)
    return
  end
  ahJob.prevReplicateCount = existing
  ahJob.waitingList = true
  ahJob.listReady = false
  ahJob.replicateReady = false
  ahJob.queryDeadline = ((GetTime and GetTime()) or 0) + 20
  ahJob.phase = "replicate_wait"
  ahLog("query", "请求拍卖行全量扫描", true)
  local ok = pcall(C_AuctionHouse.ReplicateItems)
  if not ok then
    if existing > 0 then
      beginReplicateRead(existing)
    else
      beginBrowseFallback("全量扫描请求失败")
    end
    return
  end
  notifyAhProgress()
  scheduleAhJob(0.2)
end

local function beginEvaluateSlot()
  local items = {}
  for _, row in pairs(ahJob.slotSeen or {}) do
    if row.price and row.price > 0 then
      items[#items + 1] = row
    end
  end
  ahJob.slotItems = items
  ahJob.itemIndex = 1
  ahJob.slotOut = {}
  ahJob.classified = (ahJob.classified or 0) + #items
  ahJob.phase = "evaluate"
  ahLog("query", string.format(
    "%s 搜到 %d 件可比较装备（%d 页）",
    SLOT_GROUP_LABEL[ahJob.currentSlot] or ahJob.currentSlot,
    #items,
    (ahJob.page or 0) + 1
  ), false)
end

local function finishCurrentSlot()
  local key = ahJob.currentSlot
  local store = ahCharStore(true)
  local packed = packSlotGains(key, sortAhItems(ahJob.slotOut or {}))
  if packed.count > 0 then
    store.slots[key] = packed
  else
    store.slots[key] = nil
  end
  store.ready = false
  cache.ahGroups = uiGroupsFromStore(store)
  cache.ah = {}
  clearLiveSlotCache()
  cache.ahReady = false
  ahLog("slot", string.format(
    "%s 处理完：提升 %d / 候选 %d",
    SLOT_GROUP_LABEL[key] or key,
    packed.count or 0,
    #(ahJob.slotItems or {})
  ), false)
  ahJob.slotPos = (ahJob.slotPos or 1) + 1
  local nextKey = ahJob.slotOrder[ahJob.slotPos]
  if not nextKey then
    finishAhJob()
    return
  end
  startSlotScan(nextKey)
  notifyAhProgress()
  scheduleAhJob(0.2)
end

function ahJobStep()
  if not ahJob then return end
  -- 页面没显示时不做对照打分；拍卖行查询等待仍继续，避免超时
  if (ahJob.phase == "evaluate" or ahJob.phase == "replicate_classify" or ahJob.phase == "load") and not upgradePageShown() then
    ahJob.paused = true
    return
  end
  ahJob.paused = false
  ensureAhQueryFrame()

  if ahJob.phase == "load" then
    cache.ahBlock = nil
    local block = WGA.UpgradeAHBlockReason()
    if block then
      cache.ahBlock = block
      ahLog("load", block == "ah_closed" and "拍卖行未打开，无法按部件搜索" or "客户端无拍卖行搜索接口", true)
      abortAhJob()
      notifyAhProgress()
      if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
      return
    end
    local store = ahCharStore(true)
    store.slots = {}
    store.ready = false
    store.at = nil
    cache.ahGroups = {}
    cache.ah = {}
    cache.ahReady = false
    markBagCacheDirty()
    ahJob.totalPrice = 0
    ahJob.classified = 0
    ahJob.found = 0
    ahJob.skippedLoad = 0
    ahJob.skippedUsable = 0
    ahJob.skippedGain = 0
    ahJob.skippedSlot = 0
    ahJob.samples = {}
    ahJob.pendingBySlot = {}
    ahJob.mode = browseAh() and "modern" or "legacy"
    ahJob.slotOrder = {}
    for _, key in ipairs(SLOT_GROUP_ORDER) do
      ahJob.slotOrder[#ahJob.slotOrder + 1] = key
    end
    ahJob.slotPos = 1
    ahLog("load", string.format(
      "开始按部件搜索拍卖行，共 %d 个部位，等级 %d-%d，仅可用",
      #ahJob.slotOrder,
      ahMinLevel(),
      playerLevel()
    ), true)
    startSlotScan(ahJob.slotOrder[1])
    notifyAhProgress()
    scheduleAhJob(0.05)
    return
  end

  if ahJob.phase == "replicate_wait" then
    if not auctionHouseOpen() then
      cache.ahBlock = "ah_closed"
      ahLog("abort", "拍卖行未打开，搜索中止", true)
      abortAhJob()
      notifyAhProgress()
      if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
      return
    end
    local count = replicateCount()
    if ahJob.replicateReady or ahJob.listReady then
      if count > 0 then
        beginReplicateRead(count)
        return
      end
    end
    local nowT = (GetTime and GetTime()) or 0
    if nowT >= (ahJob.queryDeadline or 0) then
      if count > 0 then
        beginReplicateRead(count)
      else
        beginBrowseFallback("全量扫描超时")
      end
      return
    end
    scheduleAhJob(0.2)
    return
  end

  if ahJob.phase == "replicate_read" then
    local total = tonumber(ahJob.replicateTotal) or 0
    local started = nowMs()
    local sliced = 0
    while (ahJob.readIndex or 0) < total do
      rememberReplicateRow((ahJob.readIndex or 0) + (ahJob.readBase or 0))
      ahJob.readIndex = (ahJob.readIndex or 0) + 1
      sliced = sliced + 1
      if started then
        if (nowMs() or started) - started >= AH_SLICE_MS then break end
      elseif sliced >= AH_SLICE_FALLBACK then
        break
      end
    end
    notifyAhProgress()
    if (ahJob.readIndex or 0) < total then
      scheduleAhJob(0)
      return
    end
    local items = {}
    for _, row in pairs(ahJob.slotSeen or {}) do
      if row.price and row.price > 0 then
        items[#items + 1] = row
      end
    end
    ahJob.slotItems = items
    ahJob.itemIndex = 1
    ahJob.classified = #items
    ahJob.phase = "replicate_classify"
    ahLog("load", string.format("全量读取完成，开始对照穿着，候选 %d", #items), true)
    notifyAhProgress()
    scheduleAhJob(0)
    return
  end

  if ahJob.phase == "replicate_classify" then
    local items = ahJob.slotItems or {}
    local started = nowMs()
    local sliced = 0
    local needDelay = false
    while ahJob.itemIndex <= #items do
      local row = items[ahJob.itemIndex]
      ahJob.itemIndex = ahJob.itemIndex + 1
      sliced = sliced + 1
      requestItem(row.id)
      local up, reason = consider(row.id, "拍卖行")
      if up then
        local group = slotGroupKey(up.slot)
        if group and SLOT_GROUP_LABEL[group] then
          up.price_value = row.price
          up.price = priceText(row.price)
          up.itemKey = copyItemKey(row.itemKey)
          up.slot_group = group
          up.slot_label = SLOT_GROUP_LABEL[group] or tostring(group)
          local bag = ahJob.pendingBySlot[group]
          if type(bag) ~= "table" then
            bag = {}
            ahJob.pendingBySlot[group] = bag
          end
          bag[#bag + 1] = up
          ahJob.found = (ahJob.found or 0) + 1
        else
          ahJob.skippedSlot = (ahJob.skippedSlot or 0) + 1
        end
      elseif reason == "loading" then
        local tries = (tonumber(row.tries) or 0) + 1
        if tries < 5 then
          row.tries = tries
          items[#items + 1] = row
          needDelay = true
        else
          ahJob.skippedLoad = (ahJob.skippedLoad or 0) + 1
        end
      elseif reason == "usable" then
        ahJob.skippedUsable = (ahJob.skippedUsable or 0) + 1
      elseif reason == "slot" then
        ahJob.skippedSlot = (ahJob.skippedSlot or 0) + 1
      else
        ahJob.skippedGain = (ahJob.skippedGain or 0) + 1
      end
      if started then
        if (nowMs() or started) - started >= AH_SLICE_MS then break end
      elseif sliced >= AH_SLICE_FALLBACK then
        break
      end
    end
    local storeNow = ahCharStore(true)
    for key, ups in pairs(ahJob.pendingBySlot or {}) do
      if type(ups) == "table" and #ups > 0 then
        storeNow.slots[key] = packSlotGains(key, sortAhItems(ups))
      end
    end
    cache.ahGroups = uiGroupsFromStore(storeNow)
    cache.ah = {}
    clearLiveSlotCache()
    notifyAhProgress()
    if ahJob.itemIndex <= #items then
      scheduleAhJob(needDelay and 0.08 or 0)
      return
    end
    finishAhJob()
    return
  end

  if ahJob.phase == "wait_query" then
    if not auctionHouseOpen() then
      cache.ahBlock = "ah_closed"
      ahLog("abort", "拍卖行未打开，搜索中止", true)
      abortAhJob()
      notifyAhProgress()
      if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
      return
    end
    local nowT = (GetTime and GetTime()) or 0
    if not canSendAhQuery() then
      if nowT < (ahJob.throttleDeadline or 0) then
        scheduleAhJob(0.15)
        return
      end
      ahLog("query", "拍卖行查询仍在冷却，尝试直接发送", false)
    end
    local key = ahJob.currentSlot
    local ok = sendSlotQuery(key, ahJob.page or 0)
    if not ok then
      ahLog("query", "发送搜索失败：" .. tostring(SLOT_GROUP_LABEL[key] or key), true)
      beginEvaluateSlot()
      scheduleAhJob(0.05)
      return
    end
    ahJob.needMore = false
    ahJob.waitingList = true
    ahJob.listReady = false
    ahJob.browseFailed = false
    ahJob.queryDeadline = nowT + AH_QUERY_TIMEOUT
    ahJob.phase = "wait_list"
    notifyAhProgress()
    scheduleAhJob(0.2)
    return
  end

  if ahJob.phase == "wait_list" then
    if ahJob.listReady then
      ahJob.phase = "harvest"
      scheduleAhJob(0.05)
      return
    end
    local nowT = (GetTime and GetTime()) or 0
    if nowT >= (ahJob.queryDeadline or 0) then
      ahLog("query", "等待搜索结果超时，继续下一部位", false)
      ahJob.waitingList = false
      beginEvaluateSlot()
      scheduleAhJob(0.05)
      return
    end
    scheduleAhJob(0.15)
    return
  end

  if ahJob.phase == "harvest" then
    local num = harvestCurrentPage()
    local page = ahJob.page or 0
    ahLog("page", string.format(
      "%s 第 %d 页：%d 条",
      SLOT_GROUP_LABEL[ahJob.currentSlot] or ahJob.currentSlot,
      page + 1,
      num
    ), false)
    local more = false
    if ahJob.mode == "modern" then
      more = (not ahJob.browseFailed) and browseHasMore() and (page + 1 < AH_MAX_PAGES)
    else
      more = num >= AH_PAGE_SIZE and page + 1 < AH_MAX_PAGES
    end
    if more then
      ahJob.page = page + 1
      ahJob.needMore = ahJob.mode == "modern"
      ahJob.phase = "wait_query"
      ahJob.throttleDeadline = ((GetTime and GetTime()) or 0) + AH_QUERY_TIMEOUT
      notifyAhProgress()
      scheduleAhJob(0.25)
      return
    end
    local filters = slotAhFilters(ahJob.currentSlot)
    local nextFilter = (ahJob.filterPos or 1) + 1
    if ahJob.mode == "modern" and filters[nextFilter] then
      ahJob.filterPos = nextFilter
      ahJob.page = 0
      ahJob.needMore = false
      ahJob.phase = "wait_query"
      ahJob.throttleDeadline = ((GetTime and GetTime()) or 0) + AH_QUERY_TIMEOUT
      notifyAhProgress()
      scheduleAhJob(0.2)
      return
    end
    beginEvaluateSlot()
    notifyAhProgress()
    scheduleAhJob(0.05)
    return
  end

  -- evaluate：对照当前穿着，筛出提升
  local items = ahJob.slotItems or {}
  local started = nowMs()
  local sliced = 0
  local needDelay = false
  while ahJob.itemIndex <= #items do
    local row = items[ahJob.itemIndex]
    ahJob.itemIndex = ahJob.itemIndex + 1
    sliced = sliced + 1
    requestItem(row.id)
    local up, reason = consider(row.id, "拍卖行")
    if up then
      local group = slotGroupKey(up.slot)
      if group == ahJob.currentSlot then
        up.price_value = row.price
        up.price = priceText(row.price)
        up.itemKey = copyItemKey(row.itemKey)
        up.slot_group = group
        up.slot_label = SLOT_GROUP_LABEL[group] or tostring(group)
        ahJob.slotOut[#ahJob.slotOut + 1] = up
        ahJob.found = (ahJob.found or 0) + 1
      else
        ahJob.skippedSlot = (ahJob.skippedSlot or 0) + 1
      end
    elseif reason == "loading" then
      local tries = (tonumber(row.tries) or 0) + 1
      if tries < 5 then
        row.tries = tries
        items[#items + 1] = row
        needDelay = true
      else
        ahJob.skippedLoad = (ahJob.skippedLoad or 0) + 1
      end
    elseif reason == "usable" then
      ahJob.skippedUsable = (ahJob.skippedUsable or 0) + 1
    elseif reason == "slot" then
      ahJob.skippedSlot = (ahJob.skippedSlot or 0) + 1
    else
      ahJob.skippedGain = (ahJob.skippedGain or 0) + 1
    end
    if started then
      if (nowMs() or started) - started >= AH_SLICE_MS then break end
    elseif sliced >= AH_SLICE_FALLBACK then
      break
    end
  end
  notifyAhProgress()
  if ahJob.itemIndex <= #items then
    scheduleAhJob(needDelay and 0.08 or 0)
    return
  end
  finishCurrentSlot()
end

function WGA.UpgradeAHProgress()
  if cache.ahReady and not ahJob then
    return {
      state = "done",
      done = #(cache.ah or {}),
      total = #(cache.ah or {}),
      found = #(cache.ah or {}),
      pct = 100,
    }
  end
  if not ahJob then
    return { state = "idle", done = 0, total = 0, found = 0, pct = 0 }
  end
  local totalSlots = #(ahJob.slotOrder or {})
  local slotPos = tonumber(ahJob.slotPos) or 1
  local key = ahJob.currentSlot or (ahJob.slotOrder and ahJob.slotOrder[slotPos])
  local label = key and ("搜索 " .. (SLOT_GROUP_LABEL[key] or key)) or "搜索拍卖行"
  local pct = 0
  if totalSlots > 0 then
    pct = math.floor(100 * math.max(0, slotPos - 1) / totalSlots + 0.5)
  end
  if ahJob.phase == "load" then
    return { state = "loading", done = 0, total = totalSlots, found = 0, pct = 0, label = "准备搜索" }
  end
  if ahJob.phase == "replicate_wait" then
    return { state = "running", done = 0, total = 1, found = 0, pct = 5, label = "正在扫描拍卖行", detail = "等待全量数据返回" }
  end
  if ahJob.phase == "replicate_read" then
    local total = math.max(1, tonumber(ahJob.replicateTotal) or 1)
    local done = math.min(total, tonumber(ahJob.readIndex) or 0)
    return {
      state = "running",
      done = done,
      total = total,
      found = ahJob.found or 0,
      pct = math.floor(10 + 50 * done / total),
      label = "读取拍卖行数据",
      detail = string.format("%d / %d", done, total),
    }
  end
  if ahJob.phase == "replicate_classify" then
    local items = ahJob.slotItems or {}
    local done = math.max(0, (ahJob.itemIndex or 1) - 1)
    local total = math.max(1, #items)
    return {
      state = "running",
      done = done,
      total = #items,
      found = ahJob.found or 0,
      pct = math.min(99, math.floor(60 + 39 * done / total)),
      label = "对照当前穿着",
      detail = string.format("%d / %d · 已找到 %d", done, #items, ahJob.found or 0),
    }
  end
  if ahJob.phase == "wait_query" or ahJob.phase == "wait_list" or ahJob.phase == "harvest" then
    return {
      state = "running",
      done = slotPos,
      total = totalSlots,
      found = ahJob.found or 0,
      pct = pct,
      label = label,
      detail = string.format("第 %d 页 · 已找到 %d", (ahJob.page or 0) + 1, ahJob.found or 0),
    }
  end
  local items = ahJob.slotItems or {}
  local done = math.max(0, (ahJob.itemIndex or 1) - 1)
  return {
    state = "running",
    done = done,
    total = #items,
    found = ahJob.found or 0,
    pct = math.min(99, pct + (totalSlots > 0 and math.floor(100 / totalSlots * (done / math.max(1, #items))) or 0)),
    label = "对照 " .. (SLOT_GROUP_LABEL[key] or key or "部件"),
    detail = string.format("%d / %d · 已找到 %d", done, #items, ahJob.found or 0),
  }
end

function WGA.UpgradeAHDiag()
  if cache.ahDiag then return cache.ahDiag end
  local store = ahCharStore(false)
  if type(store) ~= "table" then return {} end
  return {
    priced = store.priced,
    classified = store.classified,
    found = store.found,
    skipped_load = store.skipped_load,
    skipped_usable = store.skipped_usable,
    skipped_gain = store.skipped_gain,
    ready = store.ready,
  }
end

function WGA.UpgradeAHBusy()
  return ahJob ~= nil
end

--- 启动按部件搜索拍卖行；默认优先读角色存档，force 时重算并覆盖
function WGA.UpgradeAHStart(force)
  if ahJob then
    if not force then
      notifyAhProgress()
      return
    end
    ahLog("refresh", "中止当前搜索，准备重新扫描", true)
    abortAhJob()
  end
  if not force then
    if cache.ahReady or loadAhFromStore() then
      notifyAhProgress()
      return
    end
  else
    cache.ah = nil
    cache.ahGroups = nil
    cache.ahReady = false
    cache.ahBlock = nil
    cache.ahDiag = nil
    cache.ahLiveSlots = {}
    cache.ahLiveCounts = {}
    local store = ahCharStore(true)
    if store then
      store.ready = false
      store.slots = {}
    end
  end
  local block = WGA.UpgradeAHBlockReason()
  if block then
    cache.ahBlock = block
    ahLog("start", block == "ah_closed" and "拍卖行未打开，刷新未开始" or "客户端无拍卖行搜索接口，刷新未开始", true)
    notifyAhProgress()
    return
  end
  ahJobToken = ahJobToken + 1
  ahJob = {
    phase = "load",
    token = ahJobToken,
    force = force and true or false,
    mode = browseAh() and "modern" or "legacy",
  }
  ahLog("start", force and "强制刷新，开始按部件搜索拍卖行" or "开始按部件搜索拍卖行", true)
  notifyAhProgress()
  -- 与 Auctionator / 副本手册一样，在点击当下立刻发起扫描
  ahJobStep()
end

function WGA.UpgradeAHRefresh()
  WGA.UpgradeAHStart(true)
end

function WGA.UpgradeAHList()
  if ahJob then return cache.ah or {} end
  if loadAhFromStore() then return cache.ah or {} end
  if cache.ahReady and cache.ah then return cache.ah end
  WGA.UpgradeAHStart(false)
  return cache.ah or {}
end

--- 拍卖行提升按部件分组；这里只返回部件和件数，不重算全部装备
function WGA.UpgradeAHGroups()
  if ahJob then
    local store = ahCharStore(false)
    if store then cache.ahGroups = uiGroupsFromStore(store) end
    return cache.ahGroups or {}
  end
  if cache.ahReady or loadAhFromStore() then
    local store = ahCharStore(false)
    if store then cache.ahGroups = uiGroupsFromStore(store) end
    return cache.ahGroups or {}
  end
  WGA.UpgradeAHStart(false)
  return cache.ahGroups or {}
end

--- 只重算并返回当前部件的提升装备
function WGA.UpgradeAHSlotItems(key)
  key = tostring(key or "")
  if key == "" then return {} end
  if not ahJob and not cache.ahReady then
    loadAhFromStore()
  end
  local store = ahCharStore(false)
  if not store or type(store.slots) ~= "table" then return {} end
  cache.ahLiveSlots = cache.ahLiveSlots or {}
  local hit = cache.ahLiveSlots[key]
  if hit and hit.pending ~= true and type(hit.items) == "table" and not bagCache.pending and not cache.ahRescoreWait then
    rememberLiveCount(key, hit.items)
    return hit.items
  end
  local items = liveItemsForSlot(store, key)
  local pending = (cache.ahRescoreWait or bagCache.pending) and true or false
  cache.ahLiveSlots[key] = {
    items = items,
    pending = pending,
  }
  rememberLiveCount(key, items)
  return items
end

-- 侧栏件数按当前穿着重算，但拆到逐帧，避免一打开就卡住
scheduleAhCountRefresh = function()
  cache.ahCountToken = (tonumber(cache.ahCountToken) or 0) + 1
  if not upgradePageShown() then
    cache.ahLiveStale = true
    return
  end
  local token = cache.ahCountToken
  local store = ahCharStore(false)
  if not store or type(store.slots) ~= "table" then return end
  cache.ahLiveStale = false
  local index = 1
  local function step()
    if token ~= cache.ahCountToken then return end
    if not upgradePageShown() then
      cache.ahLiveStale = true
      return
    end
    local key = SLOT_GROUP_ORDER[index]
    if not key then
      if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
      if WGA.RefreshUpgradeAHNative then pcall(WGA.RefreshUpgradeAHNative) end
      return
    end
    index = index + 1
    if slotStoreCount(store.slots[key]) > 0 then
      local items = liveItemsForSlot(store, key)
      local pending = (cache.ahRescoreWait or bagCache.pending) and true or false
      rememberLiveCount(key, items)
      if not pending then
        cache.ahLiveSlots = cache.ahLiveSlots or {}
        cache.ahLiveSlots[key] = { items = items, pending = false }
      end
    else
      rememberLiveCount(key, {})
    end
    if cache.ahGroups then cache.ahGroups = uiGroupsFromStore(store) end
    if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
    if WGA.RefreshUpgradeAHNative then pcall(WGA.RefreshUpgradeAHNative) end
    if C_Timer and C_Timer.After then
      C_Timer.After(0.01, step)
    else
      step()
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.01, step)
  else
    step()
  end
end

local buyJob
local buyFrame

local function buySay(text)
  print("|cff33ff99WGA|r " .. tostring(text))
end

local function itemKeyText(key)
  if type(key) ~= "table" then return "" end
  return string.format("%d:%d:%d:%d", tonumber(key.itemID) or 0, tonumber(key.itemLevel) or 0, tonumber(key.itemSuffix) or 0, tonumber(key.battlePetSpeciesID) or 0)
end

local function buySorts()
  local sorts = {}
  if Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price then
    sorts[1] = { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }
  end
  return sorts
end

local function itemKeyCached(key)
  if not C_AuctionHouse or not C_AuctionHouse.GetItemKeyInfo then return true end
  local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, key)
  return ok and info ~= nil
end

local function searchResultCount(key)
  if not C_AuctionHouse or not C_AuctionHouse.GetNumItemSearchResults then return 0 end
  local ok, n = pcall(C_AuctionHouse.GetNumItemSearchResults, key)
  return (ok and tonumber(n)) or 0
end

local function buyResultsReady(key)
  local n = searchResultCount(key)
  if n > 0 then return true end
  if C_AuctionHouse and C_AuctionHouse.HasFullItemSearchResults then
    local ok, full = pcall(C_AuctionHouse.HasFullItemSearchResults, key)
    if ok then return full and true or false end
  end
  if C_AuctionHouse and C_AuctionHouse.HasSearchResults then
    local ok, has = pcall(C_AuctionHouse.HasSearchResults, key)
    if ok then return has and true or false end
  end
  return false
end

local function ensureBuyPopup()
  if not StaticPopupDialogs then return end
  StaticPopupDialogs.WGA_UPGRADE_AH_BUY = StaticPopupDialogs.WGA_UPGRADE_AH_BUY or {
    text = "%s",
    button1 = BUYOUT or "购买",
    button2 = CANCEL or "取消",
    OnAccept = function(self, data)
      data = data or (self and self.data)
      if type(data) ~= "table" or not data.auctionID or not data.price then return end
      if not C_AuctionHouse or not C_AuctionHouse.PlaceBid then
        buySay("当前拍卖行不能直接购买")
        return
      end
      -- 确认按钮是硬件点击，必须直接 PlaceBid，不能包进 pcall
      C_AuctionHouse.PlaceBid(data.auctionID, data.price)
      buySay("已提交购买 " .. tostring(data.name or ""))
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

local function cheapestBuyable(itemKey)
  if not C_AuctionHouse or not C_AuctionHouse.GetNumItemSearchResults then return nil end
  local n = searchResultCount(itemKey)
  local best
  for i = 1, n do
    local ok, info = pcall(C_AuctionHouse.GetItemSearchResultInfo, itemKey, i)
    if ok and type(info) == "table" then
      local price = tonumber(info.buyoutAmount) or 0
      local owned = info.containsOwnerItem or info.containsAccountItem
      if price > 0 and info.auctionID and not owned then
        if not best or price < best.price then
          best = {
            auctionID = info.auctionID,
            price = price,
            link = info.itemLink,
          }
        end
      end
    end
  end
  return best
end

local function showBuyConfirm(offer, item)
  ensureBuyPopup()
  if not StaticPopup_Show then
    buySay("无法打开购买确认")
    return
  end
  if GameTooltip then GameTooltip:Hide() end
  local name = offer.link or (item and (item.link or item.name)) or "装备"
  local function popupMoney(copper)
    copper = math.floor((tonumber(copper) or 0) + 0.5)
    if WGA.EnchantFormatMoney then return WGA.EnchantFormatMoney(copper) end
    if GetMoneyString then
      local ok, textMoney = pcall(GetMoneyString, copper, false)
      if ok and type(textMoney) == "string" and textMoney ~= "" then return textMoney end
    end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then return string.format("%d金%d银%d铜", g, s, c) end
    if s > 0 then return string.format("%d银%d铜", s, c) end
    return string.format("%d铜", c)
  end
  local money = popupMoney(offer.price)
  local listed = tonumber(item and item.price_value) or 0
  local text
  if listed > 0 and listed ~= offer.price then
    text = string.format("购买 %s\n列表价 %s\n当前一口价 %s", name, popupMoney(listed), money)
  else
    text = string.format("购买 %s\n已核对当前一口价 %s", name, money)
  end
  local payload = {
    auctionID = offer.auctionID,
    price = offer.price,
    name = item and item.name or name,
  }
  local popup = StaticPopup_Show("WGA_UPGRADE_AH_BUY", text, nil, payload)
  if popup then popup.data = payload end
end

local function finishBuySearch()
  if not buyJob then return end
  local offer = cheapestBuyable(buyJob.itemKey)
  local item = buyJob.item
  buyJob = nil
  if not offer then
    buySay("这件装备当前没有可购买的一口价，请刷新后再试")
    return
  end
  if GetMoney and offer.price > (GetMoney() or 0) then
    buySay("金币不足，无法购买")
    return
  end
  showBuyConfirm(offer, item)
end

local function trySendBuySearch()
  if not buyJob or buyJob.sent then return false end
  if not auctionHouseOpen() then
    buyJob = nil
    buySay("拍卖行已关闭，购买取消")
    return false
  end
  if not canSendAhQuery() then return false end
  if not itemKeyCached(buyJob.itemKey) then
    if buyJob.item and buyJob.item.id and C_Item and C_Item.RequestLoadItemDataByID then
      pcall(C_Item.RequestLoadItemDataByID, buyJob.item.id)
    end
    return false
  end
  local ok, err = pcall(C_AuctionHouse.SendSearchQuery, buyJob.itemKey, buySorts(), false)
  if not ok then
    buyJob = nil
    buySay("查询拍卖失败：" .. tostring(err))
    return false
  end
  buyJob.sent = true
  buyJob.deadline = ((GetTime and GetTime()) or 0) + 8
  return true
end

local function ensureBuyFrame()
  if buyFrame or not CreateFrame then return end
  buyFrame = CreateFrame("Frame")
  buyFrame:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
  buyFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
  buyFrame:SetScript("OnEvent", function(_, event, itemKey)
    if not buyJob then return end
    if event == "AUCTION_HOUSE_CLOSED" then
      buyJob = nil
      return
    end
    if event ~= "ITEM_SEARCH_RESULTS_UPDATED" or not buyJob.sent then return end
    if type(itemKey) == "table" then
      if itemKeyText(itemKey) ~= itemKeyText(buyJob.itemKey)
        and tonumber(itemKey.itemID) ~= tonumber(buyJob.itemKey.itemID) then
        return
      end
    end
    if not buyResultsReady(buyJob.itemKey) then
      buyJob.sent = false
      return
    end
    finishBuySearch()
  end)
  buyFrame:SetScript("OnUpdate", function()
    if not buyJob then return end
    if not buyJob.sent then
      trySendBuySearch()
    end
    if not buyJob then return end
    if ((GetTime and GetTime()) or 0) < (buyJob.deadline or 0) then return end
    if buyJob.sent and buyResultsReady(buyJob.itemKey) then
      finishBuySearch()
      return
    end
    buyJob = nil
    buySay("查询这件装备超时，请再点一次")
  end)
end

--- 点击提升列表中的装备：查询当前最低一口价并确认购买
function WGA.UpgradeAHBuy(item)
  if type(item) ~= "table" then return end
  if not auctionHouseOpen() then
    buySay("请先打开拍卖行再购买")
    return
  end
  if ahJob then
    buySay("正在搜索拍卖行，完成后再购买")
    return
  end
  if not C_AuctionHouse or not C_AuctionHouse.SendSearchQuery or not C_AuctionHouse.PlaceBid then
    buySay("当前拍卖行不能直接购买")
    return
  end
  local key = copyItemKey(item.itemKey)
  if not key and item.id and C_AuctionHouse.MakeItemKey then
    local ok, made = pcall(C_AuctionHouse.MakeItemKey, item.id)
    if ok then key = copyItemKey(made) end
  end
  if not key and item.id then
    key = copyItemKey({ itemID = item.id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 })
  end
  if not key then
    buySay("这件装备缺少拍卖信息，请刷新后再购买")
    return
  end
  ensureBuyFrame()
  buyJob = {
    item = item,
    itemKey = key,
    sent = false,
    deadline = ((GetTime and GetTime()) or 0) + 12,
  }
  buySay("正在查询 " .. tostring(item.name or "装备") .. " 的当前一口价…")
  trySendBuySearch()
end

function WGA.InitUpgrade()
  if not CreateFrame then return end
  if WGA.InitUpgradeAHTab then pcall(WGA.InitUpgradeAHTab) end
  ensureAhQueryFrame()
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LEVEL_UP")
  f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  f:RegisterEvent("BAG_UPDATE")
  local function invalidate(reason)
    cache.dungeon = nil
    if reason == "equip" or reason == "level" then
      if ahJob then
        abortAhJob()
        local store = ahCharStore(false)
        if store and store.source == "ah_query" and type(store.slots) == "table" and next(store.slots) then
          store.ready = true
        end
      end
    end
    cache.at = 0
    cache.ahReady = false
    clearLiveSlotCache()
    if not ahJob then
      cache.ahGroups = nil
      cache.ah = nil
    end
    if not upgradePageShown() then
      cache.ahLiveStale = true
      return
    end
    if scheduleAhCountRefresh then scheduleAhCountRefresh() end
    if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
    if WGA.RefreshUpgradeAHNative then pcall(WGA.RefreshUpgradeAHNative) end
  end
  f:SetScript("OnEvent", function(_, event)
    if event == "GET_ITEM_INFO_RECEIVED" then
      cache.dungeon = nil
      markBagCacheDirty()
      if upgradePageShown() then
        scheduleAhRescore()
      else
        cache.ahLiveStale = true
      end
      return
    end
    if event == "BAG_UPDATE" then
      markBagCacheDirty()
      cache.dungeon = nil
      if not upgradePageShown() then
        cache.ahLiveStale = true
        return
      end
      if ahJob then
        scheduleAhRescore()
      else
        invalidate("bag")
      end
      return
    end
    invalidate(event == "PLAYER_EQUIPMENT_CHANGED" and "equip" or "level")
  end)
end

-- 装备提升页重新显示后，补上隐藏期间欠下的重算
function WGA.UpgradeResumeLive()
  if ahJob and ahJob.paused and upgradePageShown() then
    ahJob.paused = false
    scheduleAhJob(0)
  end
  if not upgradePageShown() then return end
  if not cache.ahLiveStale then return end
  if ahJob then
    cache.ahLiveStale = true
    return
  end
  if scheduleAhCountRefresh then scheduleAhCountRefresh() end
end
