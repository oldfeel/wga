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

local cache = {
  at = 0,
  dungeon = nil,
  dungeonAt = 0,
  dungeonTtl = 20,
  dungeonDiag = nil,
  ah = nil,
  ahGroups = nil,
  ahReady = false,
  ahBlock = nil,
  ahRescoreWait = false,
  ahLiveSlots = {},
  ahLiveCounts = {},
  ahLiveStale = false,
}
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
local DUNGEON_SLICE_ITEMS = 4
local DUNGEON_SLICE_GAP = 0.05
-- 扫描中途禁止全量 paint（会卡死/重开同一本）；只更新 hint
local dungeonJob
local dungeonJobToken = 0
local scheduleDungeonRefresh
local ensureDungeonCatalogMeta
local dungeonLog
local upgradeCharKey
local dungeonScoreCache = {}

local EQUIPLOC_TO_GROUP = {
  INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER",
  INVTYPE_CLOAK = "BACK", INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "CHEST",
  INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET",
  INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HANDS", INVTYPE_WEAPON = "MAINHAND",
  INVTYPE_2HWEAPON = "TWOHAND", INVTYPE_WEAPONMAINHAND = "MAINHAND",
  INVTYPE_WEAPONOFFHAND = "OFFHAND", INVTYPE_SHIELD = "OFFHAND",
  INVTYPE_HOLDABLE = "OFFHAND", INVTYPE_RANGED = "RELIC", INVTYPE_RANGEDRIGHT = "RELIC",
  INVTYPE_RELIC = "RELIC", INVTYPE_FINGER = "FINGER", INVTYPE_TRINKET = "TRINKET",
  INVTYPE_THROWN = "RELIC",
}

local SLOT_GROUP_LABEL_EARLY = {
  HEAD = "头部", NECK = "颈部", SHOULDER = "肩部", BACK = "背部", CHEST = "胸部",
  WRIST = "手腕", HANDS = "手", WAIST = "腰部", LEGS = "腿部", FEET = "脚",
  FINGER = "手指", FINGER1 = "手指", FINGER2 = "手指",
  TRINKET = "饰品", TRINKET1 = "饰品", TRINKET2 = "饰品",
  MAINHAND = "主手", TWOHAND = "双手", OFFHAND = "副手", RELIC = "远程",
}

local function slotLabelOf(slot)
  if not slot then return "" end
  if slot == "MAINHAND" and dungeonScoreCache.furyDual and dungeonScoreCache.furyDual() then
    return "单手"
  end
  return SLOT_GROUP_LABEL_EARLY[slot] or tostring(slot)
end

-- 物品预解析缓存：名字/部位/属性/适配分，避免地下城反复 GetItemInfo
local itemParseCache = {}
-- 身上装备按部位缓存；装备变更只脏对应部位
local wornSlotCache = {}
local wornSlotDirty = {}
-- 背包底线变更时，已解析的掉落只需重比分，不必重解析
local dungeonBaselineDirty = false
local scheduleDungeonSlotRescore
local INV_SLOT_TO_GROUPS = {
  [1] = { "HEAD" },
  [2] = { "NECK" },
  [3] = { "SHOULDER" },
  [5] = { "CHEST" },
  [6] = { "WAIST" },
  [7] = { "LEGS" },
  [8] = { "FEET" },
  [9] = { "WRIST" },
  [10] = { "HANDS" },
  [11] = { "FINGER" },
  [12] = { "FINGER" },
  [13] = { "TRINKET" },
  [14] = { "TRINKET" },
  [15] = { "BACK" },
  -- 主手/副手会影响双手整套比较
  [16] = { "MAINHAND", "TWOHAND", "OFFHAND" },
  [17] = { "OFFHAND", "TWOHAND", "MAINHAND" },
  [18] = { "RELIC" },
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

-- 狂怒按单手、副手分开看。函数体在专精名可用之后再补上。
function dungeonScoreCache.furyDual()
  return false
end

function dungeonScoreCache.dualWield()
  return false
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
    local okName, named = pcall(function()
      return type(n) == "string" and n ~= ""
    end)
    if okName and named then
      name, quality, ilvl, req, equipLoc = n, q, lvl, r, loc
      local okLink, linked = pcall(function()
        return type(l) == "string" and l ~= ""
      end)
      if okLink and linked then link = l end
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
  if type(raw) ~= "table" then return out end
  -- 属性键值在部分客户端上可能读失败，单条跳过，避免解析头部时整段中断
  pcall(function()
    for k, v in pairs(raw) do
      local alias = STAT_ALIAS[k]
      if not alias and type(k) == "string" then
        local okm, matched = pcall(function()
          return k:match("^ITEM_MOD_(.+)_SHORT$") or k:match("^ITEM_MOD_(.+)$") or k
        end)
        if okm then alias = matched end
      end
      alias = canonStat(alias or k)
      local n = tonumber(v)
      if alias and n then
        out[alias] = (out[alias] or 0) + n
      end
    end
  end)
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
    if type(text) == "string" and text ~= "" and not text:find("套装", 1, true) and not text:find("附魔", 1, true) then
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
      if spd then
        speed = spd
        out.WEAPON_SPEED = spd
      end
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

local function plainSpecText(v)
  if v == nil then return nil end
  if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
  if type(v) ~= "string" or v == "" then return nil end
  return v
end

local function plainSpecNumber(v)
  if v == nil then return nil end
  if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
  return tonumber(v)
end

local function traitSpecName()
  if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo) then
    return ""
  end
  local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
  configID = ok and plainSpecNumber(configID) or nil
  if not configID then return "" end
  local okc, info = pcall(C_Traits.GetConfigInfo, configID)
  local treeID = okc and type(info) == "table" and info.treeIDs and info.treeIDs[1]
  treeID = plainSpecNumber(treeID)
  if not treeID or not C_Traits.GetGroupDisplayInfoByTreeID or not C_Traits.GetGroupCurrencyInfo then
    return ""
  end
  local okg, groups = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
  if not okg or type(groups) ~= "table" then return "" end
  local gids, names = {}, {}
  for _, g in ipairs(groups) do
    if type(g) == "table" then
      local gid = plainSpecNumber(g.groupID or g.ID or g.traitNodeGroupID)
      if gid then
        gids[#gids + 1] = gid
        names[gid] = plainSpecText(g.displayName) or plainSpecText(g.name) or ""
      end
    end
  end
  if #gids == 0 then return "" end
  local okp, infos = pcall(C_Traits.GetGroupCurrencyInfo, configID, gids)
  if not okp or type(infos) ~= "table" then return "" end
  local best, bestPts = "", -1
  for _, row in ipairs(infos) do
    if type(row) == "table" then
      local gid = plainSpecNumber(row.traitNodeGroupID or row.groupID)
      local spent = 0
      for _, c in ipairs(row.currencyInfos or {}) do
        if type(c) == "table" then
          spent = spent + (plainSpecNumber(c.spent) or 0)
        end
      end
      if gid and spent > bestPts then
        bestPts = spent
        best = names[gid] or best
      end
    end
  end
  if bestPts > 0 then return best end
  return ""
end

local function activeSpecName()
  if GetSpecialization and GetSpecializationInfo then
    local idx = GetSpecialization()
    idx = plainSpecNumber(idx)
    if idx then
      local name = plainSpecText(select(2, GetSpecializationInfo(idx)))
      if name then return name end
    end
  end
  -- Forever 专精接口经常是空的，天赋点数以特质树为准，避免洗点后仍读到旧的经典天赋页
  local traitName = traitSpecName()
  if traitName ~= "" then return traitName end
  if GetNumTalentTabs and GetTalentTabInfo then
    local best, bestPts = "", -1
    local n = plainSpecNumber(GetNumTalentTabs()) or 0
    for i = 1, n do
      local name, _, pts = GetTalentTabInfo(i)
      name = plainSpecText(name)
      pts = plainSpecNumber(pts) or 0
      if name and pts > bestPts then
        best, bestPts = name, pts
      end
    end
    if bestPts > 0 then return best end
  end
  return ""
end

function dungeonScoreCache.furyDual()
  if classFile() ~= "WARRIOR" then return false end
  local spec = activeSpecName() or ""
  return spec:find("狂怒", 1, true) ~= nil
end

-- 防战、防骑副手必须拿盾，副手只跟盾牌比。
function dungeonScoreCache.shieldOffhand()
  local c = classFile()
  if c ~= "WARRIOR" and c ~= "PALADIN" then return false end
  local spec = activeSpecName() or ""
  return spec:find("防护", 1, true) ~= nil
end

function dungeonScoreCache.shieldOffhandOnly(equipLoc)
  if not (dungeonScoreCache.shieldOffhand and dungeonScoreCache.shieldOffhand()) then
    return false
  end
  return equipLoc ~= "INVTYPE_SHIELD"
end

-- 防战、防骑不拿双手，双手武器不参与对比。
function dungeonScoreCache.skipTwoHand()
  return dungeonScoreCache.shieldOffhand and dungeonScoreCache.shieldOffhand()
end

-- 无限服能双持的是盗贼、猎人，以及战士狂怒。武器战、防护仍按双手或盾牌。
function dungeonScoreCache.dualWield()
  local c = classFile()
  local lv = playerLevel()
  if c == "ROGUE" then return lv >= 10 end
  if c == "HUNTER" then return lv >= 20 end
  if c ~= "WARRIOR" or lv < 20 then return false end
  if dungeonScoreCache.furyDual and dungeonScoreCache.furyDual() then return true end
  return false
end

function WGA.UpgradeSlotLabel(slot)
  return slotLabelOf(slot)
end

-- 武器的秒伤和速度。盾牌、副手物品没有这两项时返回空。
function WGA.UpgradeWeaponStats(item)
  if type(item) ~= "table" then return nil, nil end
  local dps = tonumber(item.dps)
  local speed = tonumber(item.speed)
  local id = tonumber(item.id)
  local slot = item.slot_group or item.slot
  local loc = item.equipLoc
  local weapon = dps or speed
    or slot == "MAINHAND" or slot == "TWOHAND" or slot == "OFFHAND" or slot == "RELIC"
    or (type(loc) == "string" and (loc:find("WEAPON") or loc:find("RANGED") or loc == "INVTYPE_THROWN"))
  if not weapon then return nil, nil end
  local stats = item.stats
  if (not dps or not speed) and id then
    local parsed = itemParseCache[id]
    if parsed and type(parsed.stats) == "table" then stats = parsed.stats end
  end
  if (not speed or speed <= 0) and id then
    local got, ready = statsFor(item.link, id)
    if ready and type(got) == "table" then stats = got end
  end
  if type(stats) == "table" then
    dps = dps or tonumber(stats.WEAPON_DPS)
    speed = speed or tonumber(stats.WEAPON_SPEED)
  end
  if dps and dps <= 0 then dps = nil end
  if speed and speed <= 0 then speed = nil end
  return dps, speed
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

local function upgradeRuleProfileKey()
  local c = classFile() or ""
  local role = specRole() or ""
  local spec = activeSpecName() or ""
  local who = ""
  if type(upgradeCharKey) == "function" then
    who = tostring(upgradeCharKey() or "")
  end
  return who .. "|" .. c .. "|" .. role .. "|" .. spec
end

local function defaultSpecWeights()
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
    -- 法师法术伤害不吃武器秒伤；权重留 0，设置里仍可改回来
    school.WEAPON_DPS = (c == "MAGE") and 0 or 0.45
    return school
  end
  local primary = (c == "HUNTER" or c == "ROGUE" or c == "DRUID" or c == "SHAMAN") and "AGILITY" or "STRENGTH"
  return {
    [primary] = 1.0, ATTACK_POWER = 0.5, HIT = 1.0, CRIT = 0.6, HASTE = 0.45,
    STAMINA = 0.2, WEAPON_DPS = 4.0, AGILITY = (primary == "STRENGTH") and 0.4 or 1.0,
  }
end

local function upgradeRuleRow()
  WGADB = WGADB or {}
  WGADB.upgrade_rules = type(WGADB.upgrade_rules) == "table" and WGADB.upgrade_rules or {}
  local key = upgradeRuleProfileKey()
  local row = WGADB.upgrade_rules[key]
  if type(row) ~= "table" then
    row = {}
    WGADB.upgrade_rules[key] = row
  end
  return row
end

local function specWeights()
  local weights = defaultSpecWeights()
  local row = upgradeRuleRow()
  local custom = type(row.weights) == "table" and row.weights or nil
  if custom then
    for k, v in pairs(custom) do
      if weights[k] ~= nil then
        local n = tonumber(v)
        if n and n >= 0 and n <= 100 then weights[k] = n end
      end
    end
  end
  return weights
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

local function readEquippedSlot(slot)
  local id = SLOT_ID[slot]
  if not id or not GetInventoryItemLink then return nil end
  local okLink, link = pcall(GetInventoryItemLink, "player", id)
  if not okLink then link = nil end
  if not link then
    return {
      name = nil, score = 0, ilvl = 0, gs = 0, empty = true, ready = true,
      id = nil, link = nil, quality = nil, equipLoc = nil, stats = {},
    }
  end
  local itemId
  if GetInventoryItemID then
    local okId, gotId = pcall(GetInventoryItemID, "player", id)
    if okId then itemId = gotId end
  end
  if not itemId then
    local okMatch, matched = pcall(function()
      return tostring(link):match("item:(%d+)")
    end)
    if okMatch then itemId = tonumber(matched) end
  end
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
    id = itemId,
    stats = stats or {},
    empty = false,
    ready = ready and true or false,
  }
end

local function markWornSlotsDirty(groups)
  if not groups then
    wornSlotDirty = { ALL = true }
    wornSlotCache = {}
    return
  end
  for _, g in ipairs(groups) do
    wornSlotDirty[g] = true
    wornSlotCache[g] = nil
    -- FINGER/TRINKET 用编号槽
    if g == "FINGER" then
      wornSlotDirty.FINGER1 = true
      wornSlotDirty.FINGER2 = true
      wornSlotCache.FINGER1 = nil
      wornSlotCache.FINGER2 = nil
    elseif g == "TRINKET" then
      wornSlotDirty.TRINKET1 = true
      wornSlotDirty.TRINKET2 = true
      wornSlotCache.TRINKET1 = nil
      wornSlotCache.TRINKET2 = nil
    elseif g == "MAINHAND" or g == "OFFHAND" or g == "TWOHAND" then
      wornSlotDirty.MAINHAND = true
      wornSlotDirty.OFFHAND = true
      wornSlotCache.MAINHAND = nil
      wornSlotCache.OFFHAND = nil
    end
  end
end

local function equipped(slot)
  if wornSlotDirty.ALL then
    wornSlotCache = {}
    wornSlotDirty = {}
  end
  if wornSlotCache[slot] and not wornSlotDirty[slot] then
    return wornSlotCache[slot]
  end
  local row = readEquippedSlot(slot)
  wornSlotCache[slot] = row
  wornSlotDirty[slot] = nil
  return row
end

local function clearItemParseScores()
  -- 等级/专精变了：适配分与 usable 门槛要重算
  itemParseCache = {}
  dungeonScoreCache.ohFactor = nil
end

local function offhandWeapon(equipLoc)
  return equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND"
end

-- 双武器专精：战士每级副手伤害 +5%，盗贼每级 +50%。倍率乘在已经减半的副手伤害上。
function dungeonScoreCache.dualWieldTalentRank()
  local spellWant = classFile() == "ROGUE" and 13715 or 23584
  if C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits then
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if ok and configID and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo then
      local okc, info = pcall(C_Traits.GetConfigInfo, configID)
      local trees = okc and type(info) == "table" and info.treeIDs or nil
      if type(trees) == "table" then
        for _, treeID in ipairs(trees) do
          local okn, nodes = pcall(C_Traits.GetTreeNodes, treeID)
          if okn and type(nodes) == "table" then
            for _, nodeID in ipairs(nodes) do
              local oki, node = pcall(C_Traits.GetNodeInfo, configID, nodeID)
              local rank = oki and type(node) == "table" and (tonumber(node.currentRank) or 0) or 0
              if rank > 0 then
                local entryID = node.activeEntry and node.activeEntry.entryID
                if not entryID and type(node.entryIDs) == "table" then entryID = node.entryIDs[1] end
                if entryID and C_Traits.GetEntryInfo and C_Traits.GetDefinitionInfo then
                  local oke, entry = pcall(C_Traits.GetEntryInfo, configID, entryID)
                  local defID = oke and type(entry) == "table" and entry.definitionID
                  if defID then
                    local okd, def = pcall(C_Traits.GetDefinitionInfo, defID)
                    if okd and type(def) == "table" and tonumber(def.spellID) == spellWant then
                      return rank
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  return 0
end

function dungeonScoreCache.offhandFactor()
  local rank = 0
  if classFile() == "WARRIOR" or classFile() == "ROGUE" then
    rank = dungeonScoreCache.dualWieldTalentRank() or 0
  end
  local bonus = 0
  if classFile() == "WARRIOR" then
    bonus = 0.05 * rank
  elseif classFile() == "ROGUE" then
    bonus = 0.50 * rank
  end
  return 0.5 * (1 + bonus)
end

function dungeonScoreCache.weaponHandScore(stats, hand, equipLoc)
  local score = specScore(stats)
  if hand ~= "OFFHAND" or not offhandWeapon(equipLoc) then return score end
  local dps = tonumber(stats and stats.WEAPON_DPS) or 0
  local weight = tonumber(specWeights().WEAPON_DPS) or 0
  local factor = dungeonScoreCache.offhandFactor()
  return score - dps * weight * (1 - factor)
end

function dungeonScoreCache.twoHandShare(stats, score, hand)
  local factor = dungeonScoreCache.offhandFactor()
  local total = tonumber(score) or specScore(stats)
  local dps = tonumber(stats and stats.WEAPON_DPS) or 0
  local weight = tonumber(specWeights().WEAPON_DPS) or 0
  local dpsPart = dps * weight
  if dpsPart < 0 then dpsPart = 0 end
  if dpsPart > total then dpsPart = total end
  local statPart = total - dpsPart
  local damageShare = hand == "OFFHAND" and (factor / (1 + factor)) or (1 / (1 + factor))
  return dpsPart * damageShare + statPart * 0.5
end

-- 武器战、防护若副手已经拿着单手武器，也按双持整套算。这里才能读身上装备。
function dungeonScoreCache.dualWield()
  local c = classFile()
  local lv = playerLevel()
  if c == "ROGUE" then return lv >= 10 end
  if c == "HUNTER" then return lv >= 20 end
  if c ~= "WARRIOR" or lv < 20 then return false end
  if dungeonScoreCache.furyDual and dungeonScoreCache.furyDual() then return true end
  local oh = equipped("OFFHAND")
  if oh and not oh.empty and offhandWeapon(oh.equipLoc) then return true end
  return false
end

local function slotGroupOfEquipLoc(equipLoc)
  if type(equipLoc) ~= "string" or equipLoc == "" then return nil end
  if equipLoc == "INVTYPE_THROWN" then return "RELIC" end
  return EQUIPLOC_TO_GROUP[equipLoc]
end

local ensureParsedItem
local considerParsed

local function worseSlot(a, b)
  local ea, eb = equipped(a), equipped(b)
  if (ea.score or 0) < (eb.score or 0) then return a, ea end
  if (eb.score or 0) < (ea.score or 0) then return b, eb end
  if (ea.ilvl or 0) <= (eb.ilvl or 0) then return a, ea end
  return b, eb
end

local function usable(info, forAh, ignoreReq)
  if not info or not info.name then return false end
  local q = tonumber(info.quality) or 0
  -- 绿/蓝/紫；白灰材料在无部位时也会被 slot 过滤掉
  if q < 2 or q > 4 then return false end
  local req = tonumber(info.req) or 0
  -- 背包比分仍要算出提升点数，等级不够也继续比
  if not ignoreReq and req > playerLevel() then return false end
  -- 拍卖行才限「当前等级减 10」；地下城冒险指南不过这条
  if forAh and req > 0 and req < ahMinLevel() then return false end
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
  local mhScore = mh and (mh.score or 0) or 0
  local ohScore = 0
  if oh and not oh.empty then
    if offhandWeapon(oh.equipLoc) and dungeonScoreCache.weaponHandScore then
      ohScore = dungeonScoreCache.weaponHandScore(oh.stats, "OFFHAND", oh.equipLoc)
    else
      ohScore = oh.score or 0
    end
  end
  return mhScore + ohScore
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

local scheduleBagCacheRefresh

local function markBagCacheDirty()
  bagCache.dirty = true
  clearLiveSlotCache()
end

local function rebuildBagCache()
  -- 已扫过且未脏：直接用内存结果，不重扫
  if not bagCache.dirty and bagCache.ready then return true end
  local best, rings, trinkets = {}, {}, {}
  bagCache.weapons = {}
  bagCache.twohands = {}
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
                if group == "OFFHAND" and dungeonScoreCache.shieldOffhandOnly(loc) then
                  group = nil
                end
                if group == "TWOHAND" and dungeonScoreCache.skipTwoHand and dungeonScoreCache.skipTwoHand() then
                  group = nil
                end
                local stored = score
                if offhandWeapon(loc) and group == "OFFHAND" and dungeonScoreCache.weaponHandScore then
                  stored = dungeonScoreCache.weaponHandScore(stats, "OFFHAND", loc)
                end
                if group and stored > (best[group] or 0) then best[group] = stored end
                -- 双持时单手武器主手、副手都能装，背包底线两边都记
                if dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() and loc == "INVTYPE_WEAPON" then
                  local ohScore = dungeonScoreCache.weaponHandScore(stats, "OFFHAND", loc)
                  if ohScore > (best.OFFHAND or 0) then best.OFFHAND = ohScore end
                  bagCache.weapons = bagCache.weapons or {}
                  bagCache.weapons[#bagCache.weapons + 1] = {
                    id = id,
                    mh = score,
                    oh = ohScore,
                  }
                elseif loc == "INVTYPE_2HWEAPON" and not (dungeonScoreCache.skipTwoHand and dungeonScoreCache.skipTwoHand()) then
                  bagCache.twohands = bagCache.twohands or {}
                  bagCache.twohands[#bagCache.twohands + 1] = { id = id, score = score }
                end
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
  -- 未加载完只记 pending，绝不能 dirty=pending，否则每次比分都重扫背包
  bagCache.dirty = false
  bagCache.pending = pending
  if pending and scheduleBagCacheRefresh then
    scheduleBagCacheRefresh(0.6)
  end
  return true
end

scheduleBagCacheRefresh = function(delay)
  if bagCache.refreshPending then return end
  bagCache.refreshPending = true
  local function go()
    bagCache.refreshPending = false
    if not bagCache.pending then return end
    -- 页面没开、也没开后台计算：只记脏，等打开再扫
    if not upgradePageShown() and not (WGA.BgOn and WGA.BgOn("upgrade")) then
      bagCache.dirty = true
      return
    end
    -- 拍卖行/地下城打分进行中：不要后台再插队重扫背包
    if ahJob or dungeonJob then return end
    bagCache.dirty = true
    rebuildBagCache()
  end
  delay = tonumber(delay) or 0.6
  if C_Timer and C_Timer.After then
    C_Timer.After(math.max(0.1, delay), go)
  else
    go()
  end
end

local BAG_READY_MAX_TRIES = 10
local BAG_READY_GAP = 0.3

--- 先把背包底线扫进内存（可多等几帧加载），再跑拍卖行/地下城比分
local function whenBagReady(cb, opts)
  opts = opts or {}
  local tries = tonumber(opts.tries) or 0
  if opts.force or bagCache.dirty or not bagCache.ready then
    bagCache.dirty = true
  end
  rebuildBagCache()
  if (not bagCache.pending) or tries >= BAG_READY_MAX_TRIES then
    bagCache.gateReady = true
    if type(cb) == "function" then
      pcall(cb, bagCache.pending and true or false, tries)
    end
    return
  end
  bagCache.gateReady = false
  if type(opts.onWait) == "function" then
    pcall(opts.onWait, tries + 1, BAG_READY_MAX_TRIES)
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(BAG_READY_GAP, function()
      bagCache.dirty = true
      whenBagReady(cb, {
        tries = tries + 1,
        onWait = opts.onWait,
        force = false,
      })
    end)
  else
    bagCache.dirty = true
    whenBagReady(cb, { tries = tries + 1, onWait = opts.onWait })
  end
end

local function secondBest(scores)
  table.sort(scores, function(a, b) return a > b end)
  if #scores < 2 then return 0 end
  return scores[2] or 0
end

function dungeonScoreCache.bestPartner(hand, excludeId, wornOnly)
  if not wornOnly then rebuildBagCache() end
  local best = 0
  local worn = equipped(hand)
  if worn and not worn.empty then
    if not worn.ready then return nil, "loading" end
    local wornId = tonumber(worn.id)
    if (not excludeId or wornId ~= excludeId) and not (hand == "MAINHAND" and worn.equipLoc == "INVTYPE_2HWEAPON") then
      local score = worn.score or 0
      if hand == "OFFHAND" and offhandWeapon(worn.equipLoc) then
        score = dungeonScoreCache.weaponHandScore(worn.stats, "OFFHAND", worn.equipLoc)
      end
      if score > best then best = score end
    end
  end
  if wornOnly then return best end
  local key = hand == "OFFHAND" and "oh" or "mh"
  for _, row in ipairs(bagCache.weapons or {}) do
    if (not excludeId or tonumber(row.id) ~= excludeId) and (tonumber(row[key]) or 0) > best then
      best = tonumber(row[key]) or 0
    end
  end
  return best
end

function dungeonScoreCache.ownedWeaponSet()
  rebuildBagCache()
  local mh = equipped("MAINHAND")
  local oh = equipped("OFFHAND")
  if mh and not mh.empty and not mh.ready then return nil, "loading" end
  if oh and not oh.empty and not oh.ready then return nil, "loading" end
  local best = bagCache.best.TWOHAND or 0
  if mh and mh.equipLoc == "INVTYPE_2HWEAPON" then
    best = math.max(best, mh.score or 0)
  end
  local mains, offs = {}, {}
  if mh and not mh.empty and mh.equipLoc ~= "INVTYPE_2HWEAPON" then
    mains[#mains + 1] = { id = tonumber(mh.id), score = mh.score or 0 }
  end
  if oh and not oh.empty then
    local score = oh.score or 0
    if offhandWeapon(oh.equipLoc) then
      score = dungeonScoreCache.weaponHandScore(oh.stats, "OFFHAND", oh.equipLoc)
    end
    offs[#offs + 1] = { id = tonumber(oh.id), score = score }
  end
  for _, row in ipairs(bagCache.weapons or {}) do
    mains[#mains + 1] = { id = tonumber(row.id), score = tonumber(row.mh) or 0 }
    offs[#offs + 1] = { id = tonumber(row.id), score = tonumber(row.oh) or 0 }
  end
  local pair = 0
  for _, one in ipairs(mains) do
    if (one.score or 0) > pair then pair = one.score or 0 end
    for _, two in ipairs(offs) do
      if one.id ~= two.id then
        local sum = (one.score or 0) + (two.score or 0)
        if sum > pair then pair = sum end
      end
    end
  end
  if pair > best then best = pair end
  return best
end

-- 双持单手：有另一只手就按整套比；当前拿双手且另一只手空着，才按这只手占双手的份额比
function dungeonScoreCache.dualHandGain(info, slot, handScore, wornOnly)
  local mh = equipped("MAINHAND")
  local oh = equipped("OFFHAND")
  if mh and not mh.empty and not mh.ready then return nil, "loading" end
  if oh and not oh.empty and not oh.ready then return nil, "loading" end
  local excludeId = tonumber(info and info.id)
  local other = slot == "MAINHAND" and "OFFHAND" or "MAINHAND"
  local partner, partnerWhy = dungeonScoreCache.bestPartner(other, excludeId, wornOnly)
  if partnerWhy == "loading" then return nil, "loading" end
  partner = tonumber(partner) or 0
  local wornSet, setWhy = weaponSetGs()
  if setWhy == "loading" then return nil, "loading" end
  local baseline = tonumber(wornSet) or 0
  if not wornOnly then
    local ownedSet, ownedWhy = dungeonScoreCache.ownedWeaponSet()
    if ownedWhy == "loading" then return nil, "loading" end
    baseline = math.max(baseline, tonumber(ownedSet) or 0)
  end
  local wearing2h = mh and mh.equipLoc == "INVTYPE_2HWEAPON"
  if partner > 0 or not wearing2h then
    return (handScore + partner) - baseline
  end
  local share = dungeonScoreCache.twoHandShare(mh and mh.stats, mh and mh.score, slot)
  local bagBest = 0
  if not wornOnly then
    rebuildBagCache()
    if slot == "OFFHAND" then
      bagBest = bagCache.best.OFFHAND or 0
    else
      bagBest = bagCache.best.MAINHAND or 0
    end
  end
  return handScore - math.max(share, bagBest)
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
  if slot == "OFFHAND" and worn and offhandWeapon(worn.equipLoc) then
    base = dungeonScoreCache.weaponHandScore(worn.stats, "OFFHAND", worn.equipLoc)
  end
  return math.max(base, bagCache.best[slot] or 0)
end

local function upgradeAgainst(info, slot, wornOnly)
  local worn = equipped(slot == "TWOHAND" and "MAINHAND" or slot)
  -- 身上有装备但属性还没读到：不能按空槽来算提升
  if slot ~= "TWOHAND" and worn and not worn.empty and not worn.ready then
    return nil, "loading"
  end
  local sameName = false
  if worn and worn.name and info.name then
    local okSame, same = pcall(function() return worn.name == info.name end)
    sameName = okSame and same
  end
  if sameName then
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
  local stats, statsReady = info.stats, true
  if type(stats) ~= "table" or not next(stats) then
    stats, statsReady = statsFor(info.link, info.id)
  end
  if not statsReady then return nil, "loading" end
  local score = specScore(stats)
  if score <= 0 then return nil end
  local dual = dungeonScoreCache.dualWield and dungeonScoreCache.dualWield()
  local oneHand = equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND" or equipLoc == "INVTYPE_WEAPONOFFHAND"
  if dual and oneHand and (slot == "MAINHAND" or slot == "OFFHAND") then
    score = dungeonScoreCache.weaponHandScore(stats, slot, equipLoc == "INVTYPE_WEAPONMAINHAND" and "INVTYPE_WEAPON" or equipLoc)
  end
  local base = worn and (worn.score or 0) or 0
  local wornIlvl = worn and tonumber(worn.ilvl) or 0
  local gain
  if dual and oneHand and (slot == "MAINHAND" or slot == "OFFHAND") then
    local setGain, setWhy = dungeonScoreCache.dualHandGain(info, slot, score, wornOnly)
    if setWhy == "loading" then return nil, "loading" end
    gain = tonumber(setGain) or 0
    local mh = equipped("MAINHAND")
    if mh and mh.equipLoc == "INVTYPE_2HWEAPON" then wornIlvl = 0 end
  else
    if slot == "TWOHAND" or equipLoc == "INVTYPE_2HWEAPON" then
      local setScore, why = weaponSetGs()
      if why == "loading" then return nil, "loading" end
      base = setScore or 0
      if dual and not wornOnly then
        local ownedSet, ownedWhy = dungeonScoreCache.ownedWeaponSet()
        if ownedWhy == "loading" then return nil, "loading" end
        if (tonumber(ownedSet) or 0) > base then base = ownedSet end
      end
    elseif slot == "OFFHAND" then
      local mh = equipped("MAINHAND")
      if mh and mh.equipLoc == "INVTYPE_2HWEAPON" and not dual then
        return nil
      end
      if worn and offhandWeapon(worn.equipLoc) then
        base = dungeonScoreCache.weaponHandScore(worn.stats, "OFFHAND", worn.equipLoc)
      end
    elseif slot == "MAINHAND" and worn and worn.equipLoc == "INVTYPE_2HWEAPON" then
      base = worn.score or 0
    end
    if not wornOnly then
      local owned, ownedWhy = ownedSlotBaseline(slot)
      if ownedWhy == "loading" then return nil, "loading" end
      if (tonumber(owned) or 0) > base then
        base = owned
      end
    end
    gain = score - base
  end
  local ilvlGain = itemIlvl - wornIlvl
  local minGain = 1
  do
    local row = upgradeRuleRow()
    local n = tonumber(row.min_gain)
    if n and n >= 0 then minGain = n end
  end
  if gain >= minGain then
    local group = info.slotGroup or slotGroupOfEquipLoc(equipLoc) or slot
    if slot == "MAINHAND" or slot == "OFFHAND" then group = slot end
    if group == "FINGER1" or group == "FINGER2" then group = "FINGER" end
    if group == "TRINKET1" or group == "TRINKET2" then group = "TRINKET" end
    return {
      id = info.id,
      name = info.name,
      link = info.link,
      icon = itemIcon(info.id),
      quality = quality or info.quality,
      slot = slot,
      slot_group = group,
      slot_label = slotLabelOf(group or slot),
      equipLoc = equipLoc,
      score = score,
      gain = gain,
      ilvl = itemIlvl,
      ilvl_gain = ilvlGain,
      dps = tonumber(stats and stats.WEAPON_DPS),
      speed = tonumber(stats and stats.WEAPON_SPEED),
    }
  end
  return nil
end

-- 狂怒的单手武器：主手、副手哪边提升更高就归哪边
function dungeonScoreCache.furyWeaponSlot(info, wornOnly)
  local mh, mhWhy = upgradeAgainst(info, "MAINHAND", wornOnly)
  if mhWhy == "loading" then return nil, "loading" end
  local oh, ohWhy = upgradeAgainst(info, "OFFHAND", wornOnly)
  if ohWhy == "loading" then return nil, "loading" end
  local mg = mh and tonumber(mh.gain) or -1
  local og = oh and tonumber(oh.gain) or -1
  if mg < 0 and og < 0 then return nil, "gain" end
  if og > mg then return "OFFHAND" end
  return "MAINHAND"
end

function dungeonScoreCache.furyHandUpgrade(id, slot, source)
  if slot ~= "MAINHAND" and slot ~= "OFFHAND" then return nil end
  if not (dungeonScoreCache.dualWield and dungeonScoreCache.dualWield()) then return nil end
  local info = itemInfo(tonumber(id))
  if not info or info.equipLoc ~= "INVTYPE_WEAPON" then return nil end
  local up, why = upgradeAgainst(info, slot)
  if why == "loading" then return nil, "loading" end
  if not up then return nil, why or "gain" end
  up.source = source
  up.slot = slot
  up.slot_group = slot
  up.slot_label = slotLabelOf(slot)
  return up
end

local function consider(id, source, bagLink)
  local info = itemInfo(id)
  if type(bagLink) == "string" and bagLink ~= "" then
    info.link = bagLink
  end
  -- 客户端尚未缓存物品数据：调用方应重试，不能当「不是提升」丢掉
  if not info or not info.name then return nil, "loading" end
  local forAh = source == "拍卖行"
  if not usable(info, forAh, source == "背包") then return nil, "usable" end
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
  if dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() then
    if equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE" then
      return nil, "usable"
    end
  end
  if slot == "OFFHAND" and dungeonScoreCache.shieldOffhandOnly(equipLoc) then
    return nil, "usable"
  end
  if (slot == "TWOHAND" or equipLoc == "INVTYPE_2HWEAPON") and dungeonScoreCache.skipTwoHand and dungeonScoreCache.skipTwoHand() then
    return nil, "usable"
  end
  if classArmorOk and not classArmorOk(id, slot) then
    return nil, "usable"
  end
  if classWeaponOk and not classWeaponOk(id, equipLoc) then
    return nil, "usable"
  end
  local wornOnly = source == "背包"
  if equipLoc == "INVTYPE_WEAPON" and dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() then
    local hand, handWhy = dungeonScoreCache.furyWeaponSlot(info, wornOnly)
    if handWhy == "loading" then return nil, "loading" end
    if not hand then return nil, handWhy or "gain" end
    slot = hand
  end
  local up, why = upgradeAgainst(info, slot, wornOnly)
  if why == "loading" then return nil, "loading" end
  if up then
    up.source = source
    return up
  end
  return nil, "gain"
end

--- 背包装备相对当前穿着的提升分。算法与装备提升页相同，含自定义权重。
function WGA.UpgradeBagGain(linkOrId)
  local id = tonumber(linkOrId)
  if not id and type(linkOrId) == "string" then
    id = tonumber(linkOrId:match("item:(%d+)"))
  end
  if not id or id <= 0 then return nil end
  local up, why = consider(id, "背包", type(linkOrId) == "string" and linkOrId or nil)
  if why == "loading" then return nil, "loading" end
  if not up then return nil end
  local gain = tonumber(up.gain)
  if not gain or gain <= 0 then return nil end
  return gain
end

ensureParsedItem = function(id)
  id = tonumber(id)
  if not id or id <= 0 then return nil, "bad" end
  local cached = itemParseCache[id]
  if cached and cached.ready then
    if not cached.reject and cached.equipLoc and classWeaponOk and not classWeaponOk(id, cached.equipLoc) then
      cached.reject = "usable"
    end
    if not cached.reject and cached.slotGroup and classArmorOk and not classArmorOk(id, cached.slotGroup) then
      cached.reject = "usable"
    end
    return cached
  end
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
  local info = itemInfo(id)
  if not info or not info.name then
    return nil, "loading"
  end
  local equipLoc = info.equipLoc
  local locReady = false
  local okLoc, locOk = pcall(function()
    return type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP"
  end)
  locReady = okLoc and locOk
  if not locReady then
    return nil, "loading"
  end
  local stats, statsReady = statsFor(info.link, id)
  if not statsReady then return nil, "loading" end
  local slotGroup = slotGroupOfEquipLoc(equipLoc)
  if not slotGroup then
    itemParseCache[id] = {
      id = id, ready = true, reject = "slot",
      name = info.name, link = info.link, equipLoc = equipLoc,
    }
    return itemParseCache[id]
  end
  if not usable(info, false) then
    itemParseCache[id] = {
      id = id, ready = true, reject = "usable",
      name = info.name, link = info.link, quality = info.quality,
      ilvl = info.ilvl, req = info.req, equipLoc = equipLoc, slotGroup = slotGroup,
    }
    return itemParseCache[id]
  end
  local armorSlot = slotGroup
  if slotGroup == "FINGER" then armorSlot = "FINGER1"
  elseif slotGroup == "TRINKET" then armorSlot = "TRINKET1"
  end
  if classArmorOk and not classArmorOk(id, armorSlot) then
    itemParseCache[id] = {
      id = id, ready = true, reject = "usable",
      name = info.name, link = info.link, quality = info.quality,
      ilvl = info.ilvl, req = info.req, equipLoc = equipLoc, slotGroup = slotGroup,
    }
    return itemParseCache[id]
  end
  if classWeaponOk and not classWeaponOk(id, equipLoc) then
    itemParseCache[id] = {
      id = id, ready = true, reject = "usable",
      name = info.name, link = info.link, quality = info.quality,
      ilvl = info.ilvl, req = info.req, equipLoc = equipLoc, slotGroup = slotGroup,
    }
    return itemParseCache[id]
  end
  local score = specScore(stats)
  local parsed = {
    id = id,
    ready = true,
    reject = nil,
    name = info.name,
    link = info.link,
    quality = info.quality,
    ilvl = info.ilvl,
    req = info.req,
    equipLoc = equipLoc,
    slotGroup = slotGroup,
    stats = stats,
    score = score,
    icon = itemIcon(id),
  }
  itemParseCache[id] = parsed
  return parsed
end

--- 用预解析结果比分；身上底线仍走 equipped / bag 缓存
considerParsed = function(parsed, source)
  if not parsed then return nil, "bad" end
  if not parsed.ready then return nil, "loading" end
  if not parsed.reject and parsed.equipLoc and classWeaponOk and not classWeaponOk(parsed.id, parsed.equipLoc) then
    parsed.reject = "usable"
  end
  if not parsed.reject and parsed.slotGroup and classArmorOk and not classArmorOk(parsed.id, parsed.slotGroup) then
    parsed.reject = "usable"
  end
  if parsed.reject then return nil, parsed.reject end
  local slot
  local equipLoc = parsed.equipLoc
  if equipLoc == "INVTYPE_FINGER" then
    slot = worseSlot("FINGER1", "FINGER2")
  elseif equipLoc == "INVTYPE_TRINKET" then
    slot = worseSlot("TRINKET1", "TRINKET2")
  else
    slot = parsed.slotGroup
  end
  if not slot then return nil, "slot" end
  if dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() then
    if equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE" then
      return nil, "usable"
    end
    if equipLoc == "INVTYPE_WEAPON" then
      local want = dungeonScoreCache.scoreSlot
      if want == "MAINHAND" or want == "OFFHAND" then
        slot = want
      else
        local hand, handWhy = dungeonScoreCache.furyWeaponSlot(parsed)
        if handWhy == "loading" then return nil, "loading" end
        if not hand then return nil, handWhy or "gain" end
        slot = hand
      end
    end
  end
  if slot == "OFFHAND" and dungeonScoreCache.shieldOffhandOnly(equipLoc) then
    return nil, "usable"
  end
  if (slot == "TWOHAND" or equipLoc == "INVTYPE_2HWEAPON") and dungeonScoreCache.skipTwoHand and dungeonScoreCache.skipTwoHand() then
    return nil, "usable"
  end
  local up, why = upgradeAgainst(parsed, slot)
  if why == "loading" then return nil, "loading" end
  if up then
    up.source = source
    up.slot = slot
    up.slot_group = slot
    if up.slot_group == "FINGER1" or up.slot_group == "FINGER2" then up.slot_group = "FINGER" end
    if up.slot_group == "TRINKET1" or up.slot_group == "TRINKET2" then up.slot_group = "TRINKET" end
    up.slot_label = slotLabelOf(up.slot_group or slot)
    up.equipLoc = equipLoc
    up.icon = up.icon or parsed.icon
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
      if type(a) == "table" then
        local id = tonumber(a.itemID or a.itemId)
        if id then return id end
        return itemIdFromLink(a.link or a.itemLink)
      end
      -- 新接口第一项是物品 ID；经典接口第五项是物品 ID，第六项是链接
      if type(a) == "number" and a > 100 then return a end
      if type(e) == "number" and e > 0 then return e end
      if type(f) == "number" and f > 0 then return f end
      return itemIdFromLink(f) or itemIdFromLink(e) or itemIdFromLink(b)
    end
  end
  return nil
end

local function ensureEncounterJournal()
  if type(EncounterJournal_LoadUI) == "function" then
    pcall(EncounterJournal_LoadUI)
  end
  if C_AddOns and C_AddOns.LoadAddOn then
    pcall(C_AddOns.LoadAddOn, "Blizzard_EncounterJournal")
  elseif LoadAddOn then
    pcall(LoadAddOn, "Blizzard_EncounterJournal")
  end
  return type(EJ_GetInstanceByIndex) == "function"
end

local function applyEjLootFilter()
  if EJ_ResetLootFilter then pcall(EJ_ResetLootFilter) end
  if EJ_SetSlotFilter then pcall(EJ_SetSlotFilter, 0) end
  if EJ_SetLootFilter and UnitClass then
    local _, _, classId = UnitClass("player")
    if classId then pcall(EJ_SetLootFilter, classId, 0) end
  end
end

-- 收集当前选中实例/首领的掉落；返回是否仍有物品在加载
local function harvestEjLoot(ups, seen, sourceName)
  local pending = false
  local nLoot = (EJ_GetNumLoot and EJ_GetNumLoot()) or 0
  for li = 1, nLoot do
    local itemID = lootItemId(li)
    if itemID and not seen[itemID] then
      seen[itemID] = true
      if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
      end
      local up, reason = consider(itemID, sourceName)
      if up then
        ups[#ups + 1] = up
      elseif reason == "loading" then
        pending = true
      end
    end
  end
  return pending
end

function WGA.UpgradeDungeonDiag()
  return cache.dungeonDiag or {}
end

--- 与寻求组队一致：角色等级必须落在推荐段内（lv ∈ [min, max]）
local function dungeonLevelOk(d)
  local pl = playerLevel()
  local amin = tonumber(d.level_min or d.levelMin) or 1
  local amax = tonumber(d.level_max or d.levelMax) or 60
  if amin > amax then amin, amax = amax, amin end
  return pl >= amin and pl <= amax
end

--- 寻求组队可见地下城 ID；厄运等合并项匹配升级目录分翼 ID（dire-maul → dire-maul-east）
local function activityRecommendedIdSet()
  local set = {}
  if type(WGA.VisibleActivityDungeons) ~= "function" then return set end
  local list = WGA.VisibleActivityDungeons(false)
  for _, d in ipairs(list or {}) do
    local id = d and d.id and tostring(d.id) or nil
    if id and id ~= "" then set[id] = true end
  end
  return set
end

local function upgradeIdAllowed(upgradeId, activityIds)
  upgradeId = tostring(upgradeId or "")
  if upgradeId == "" then return false end
  if not activityIds or not next(activityIds) then return false end
  if activityIds[upgradeId] then return true end
  for aid in pairs(activityIds) do
    if upgradeId:sub(1, #aid + 1) == aid .. "-" then
      return true
    end
  end
  return false
end

local function abortDungeonJob()
  local id = dungeonJob and dungeonJob.id
  dungeonJobToken = dungeonJobToken + 1
  dungeonJob = nil
  cache.dungeonBusy = false
  -- 中途停下时清掉 scanning，否则重新打开会一直当成还在扫
  if id and cache.dungeonLive and cache.dungeonLive[id] then
    cache.dungeonLive[id].scanning = false
  end
  if cache.dungeonLive then
    for _, live in pairs(cache.dungeonLive) do
      if live then live.scanning = false end
    end
  end
end

local function dungeonItemIds(d)
  local items, seen = {}, {}
  for _, raw in ipairs((d and d.items) or {}) do
    local id = tonumber(raw)
    if id and not seen[id] then
      seen[id] = true
      items[#items + 1] = id
    end
  end
  return items
end

ensureDungeonCatalogMeta = function()
  local pl = playerLevel()
  if cache.dungeonMetaLevel and cache.dungeonMetaLevel ~= pl then
    cache.dungeonStaleMeta = true
  end
  if cache.dungeonMeta and not cache.dungeonStaleMeta then return cache.dungeonMeta end
  local meta = {}
  local catalog = WGA.UPGRADE_DUNGEON_LOOT
  local activityIds = activityRecommendedIdSet()
  local useActivity = next(activityIds) ~= nil
  local function appendList(list, raid)
    if type(list) ~= "table" then return end
    for _, d in ipairs(list) do
      if type(d) == "table" and d.id then
        local ok
        -- 团本不走寻求组队地下城名单，按自身等级段列出
        if raid or d.kind == "raid" then
          ok = dungeonLevelOk(d)
        else
          ok = useActivity and upgradeIdAllowed(d.id, activityIds) or dungeonLevelOk(d)
        end
        if ok then
          local ids = dungeonItemIds(d)
          if #ids > 0 then
            meta[#meta + 1] = {
              id = tostring(d.id),
              name = d.name or d.name_en or d.id,
              level_min = d.level_min,
              level_max = d.level_max,
              item_ids = ids,
              kind = (raid or d.kind == "raid") and "raid" or "dungeon",
            }
          end
        end
      end
    end
  end
  appendList(catalog and catalog.dungeons, false)
  appendList(catalog and catalog.raids, true)
  cache.dungeonMeta = meta
  cache.dungeonMetaLevel = pl
  cache.dungeonStaleMeta = false
  return meta
end

local function sortDungeonGroups(groups)
  table.sort(groups, function(a, b)
    local ca = tonumber(a.count) or 0
    local cb = tonumber(b.count) or 0
    if ca ~= cb then return ca > cb end
    return tostring(a.name) < tostring(b.name)
  end)
  return groups
end

local function dungeonLiveUpsFromById(byId)
  local ups = {}
  for _, row in pairs(byId or {}) do
    if type(row) == "table" and row.id then
      ups[#ups + 1] = row
    end
  end
  table.sort(ups, function(a, b)
    if a.gain ~= b.gain then return a.gain > b.gain end
    return (a.ilvl or 0) > (b.ilvl or 0)
  end)
  return ups
end

local function rememberDungeonLive(id, patch)
  id = tostring(id or "")
  if id == "" then return end
  cache.dungeonLive = cache.dungeonLive or {}
  local live = cache.dungeonLive[id] or { byId = {}, items = {} }
  if patch.items then live.items = patch.items end
  if patch.byId then live.byId = patch.byId end
  if patch.pending ~= nil then live.pending = patch.pending and true or false end
  if patch.done ~= nil then live.done = tonumber(patch.done) or 0 end
  if patch.total ~= nil then live.total = tonumber(patch.total) or 0 end
  if patch.parsed ~= nil then live.parsed = patch.parsed and true or false end
  if patch.scanning ~= nil then live.scanning = patch.scanning and true or false end
  if patch.loadTries ~= nil then live.loadTries = tonumber(patch.loadTries) or 0 end
  live.count = #(live.items or {})
  local best = {}
  local fingers, trinkets = {}, {}
  for _, row in ipairs(live.items or {}) do
    local g = math.floor((tonumber(row.gain) or 0) + 0.5)
    local group = row.slot_group or row.slot
    if group == "FINGER" or group == "FINGER1" or group == "FINGER2" then
      fingers[#fingers + 1] = row
    elseif group == "TRINKET" or group == "TRINKET1" or group == "TRINKET2" then
      trinkets[#trinkets + 1] = row
    elseif group and g > (best[group] or 0) then
      best[group] = g
    end
  end
  local function dualGain(rows, slotA, slotB)
    if #rows == 0 then return 0 end
    table.sort(rows, function(a, b)
      return (tonumber(a.score) or 0) > (tonumber(b.score) or 0)
    end)
    local first = math.floor((tonumber(rows[1].gain) or 0) + 0.5)
    if first < 1 then first = 0 end
    local second = rows[2]
    if not second then return first end
    local wornA, wornB = equipped(slotA), equipped(slotB)
    local scoreA = (wornA and not wornA.empty and tonumber(wornA.score)) or 0
    local scoreB = (wornB and not wornB.empty and tonumber(wornB.score)) or 0
    local better = math.max(scoreA, scoreB)
    local extra = math.floor((tonumber(second.score) or 0) - better + 0.5)
    if extra < 1 then extra = 0 end
    return first + extra
  end
  -- 双手与主手+副手互斥，只取更高的一套。当前拿双手时，单手和副手的提升都是整套差额，不能加两次。
  local weapon = math.max((best.MAINHAND or 0) + (best.OFFHAND or 0), best.TWOHAND or 0)
  local mhWorn = equipped("MAINHAND")
  if dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() and mhWorn and mhWorn.equipLoc == "INVTYPE_2HWEAPON" then
    weapon = math.max(best.MAINHAND or 0, best.OFFHAND or 0, best.TWOHAND or 0)
  elseif dungeonScoreCache.skipTwoHand and dungeonScoreCache.skipTwoHand() then
    weapon = (best.MAINHAND or 0) + (best.OFFHAND or 0)
  end
  local maxGain = weapon + dualGain(fingers, "FINGER1", "FINGER2") + dualGain(trinkets, "TRINKET1", "TRINKET2")
  for group, g in pairs(best) do
    if group ~= "MAINHAND" and group ~= "OFFHAND" and group ~= "TWOHAND" then
      maxGain = maxGain + g
    end
  end
  live.maxGain = maxGain
  cache.dungeonLive[id] = live
  return live
end

local function buildDungeonGroups()
  local groups = {}
  local live = cache.dungeonLive or {}
  for _, d in ipairs(ensureDungeonCatalogMeta()) do
    local hit = live[d.id]
    local count = hit and (tonumber(hit.count) or #(hit.items or {})) or 0
    local maxGain = hit and (tonumber(hit.maxGain) or 0) or 0
    local pending = hit and hit.pending
    groups[#groups + 1] = {
      id = d.id,
      key = d.id,
      name = d.name,
      count = count,
      max_gain = maxGain,
      pending = pending and true or false,
      -- 已解析出结果就显示件数；pending 只表示还有装备没加载完
      scored = hit ~= nil and hit.parsed and true or false,
      level_min = d.level_min,
      level_max = d.level_max,
      kind = d.kind or "dungeon",
      checked = dungeonScoreCache.isChecked and dungeonScoreCache.isChecked(d.id) or true,
    }
  end
  return sortDungeonGroups(groups)
end

local function setDungeonProgress(diag)
  cache.dungeonDiag = diag or cache.dungeonDiag or {}
  cache.dungeonDiag.instances = #(cache.dungeonMeta or {})
  cache.dungeonDiag.source = "catalog"
  cache.dungeonDiag.busy = cache.dungeonBusy and true or false
  cache.dungeonDiag.pending = cache.dungeonBusy and true or false
end

local function publishDungeonUi()
  cache.dungeonGroups = buildDungeonGroups()
  setDungeonProgress(cache.dungeonDiag)
  if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
end

local function findDungeonMeta(id)
  id = tostring(id or "")
  for _, d in ipairs(ensureDungeonCatalogMeta()) do
    if d.id == id then return d end
  end
  return nil
end

local function normalizeDirtyMap(dirtyGroups)
  local dirtyMap = {}
  if not dirtyGroups or dirtyGroups.ALL then
    dirtyMap.ALL = true
    return dirtyMap
  end
  if dirtyGroups[1] then
    for _, g in ipairs(dirtyGroups) do
      if type(g) == "string" then dirtyMap[g] = true end
    end
  else
    for k, v in pairs(dirtyGroups) do
      if type(k) == "string" and v then dirtyMap[k] = true end
    end
  end
  if not next(dirtyMap) then dirtyMap.ALL = true end
  return dirtyMap
end

local function slotGroupMatches(slotGroup, dirtyMap)
  if not slotGroup or not dirtyMap then return false end
  if dirtyMap.ALL then return true end
  if dirtyMap[slotGroup] then return true end
  if slotGroup == "FINGER1" or slotGroup == "FINGER2" then return dirtyMap.FINGER and true or false end
  if slotGroup == "TRINKET1" or slotGroup == "TRINKET2" then return dirtyMap.TRINKET and true or false end
  return false
end

local function mergeDirtyGroups(a, b)
  if not a then return b end
  if not b then return a end
  local ma, mb = normalizeDirtyMap(a), normalizeDirtyMap(b)
  if ma.ALL or mb.ALL then return { ALL = true } end
  local out, seen = {}, {}
  for k in pairs(ma) do
    if not seen[k] then seen[k] = true; out[#out + 1] = k end
  end
  for k in pairs(mb) do
    if not seen[k] then seen[k] = true; out[#out + 1] = k end
  end
  return out
end

-- 装备/背包变了：用已解析缓存只重比对应部位，不重跑 GetItemInfo
local function rescoreDungeonFromParse(dungeonId, dirtyGroups)
  local dirtyMap = normalizeDirtyMap(dirtyGroups)
  local meta = findDungeonMeta(dungeonId)
  if not meta then return false end
  local live = cache.dungeonLive and cache.dungeonLive[dungeonId]
  if not live or not live.parsed or type(live.byId) ~= "table" then
    return false
  end
  local byId = live.byId
  local pendingLoad = false
  for _, itemID in ipairs(meta.item_ids or {}) do
    local parsed = itemParseCache[itemID]
    if not parsed or not parsed.ready then
      -- 没解析到的条目保留上次结论，避免整本被当成没缓存
      pendingLoad = true
      if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
      end
    elseif parsed.reject then
      byId[itemID] = false
    elseif slotGroupMatches(parsed.slotGroup, dirtyMap) then
      local okScore, up, reason = pcall(considerParsed, parsed, meta.name)
      if not okScore then
        pendingLoad = true
        if dungeonLog then dungeonLog("error", "重比部位失败: " .. tostring(up), true) end
      elseif up then
        byId[itemID] = up
      elseif reason == "loading" then
        pendingLoad = true
      else
        byId[itemID] = false
      end
    end
  end
  local ups = dungeonLiveUpsFromById(byId)
  rememberDungeonLive(dungeonId, {
    byId = byId,
    items = ups,
    pending = pendingLoad,
    parsed = true,
    done = live.total or #meta.item_ids,
    total = live.total or #meta.item_ids,
  })
  return true
end

local function rescoreAllDungeonsFromParse(dirtyGroups)
  local any = false
  for id, live in pairs(cache.dungeonLive or {}) do
    if live and live.parsed then
      if rescoreDungeonFromParse(id, dirtyGroups) then any = true end
    end
  end
  dungeonBaselineDirty = false
  cache.dungeonStaleSlots = nil
  if any then
    cache.dungeonAt = (GetTime and GetTime()) or 0
    cache.dungeonDiag = cache.dungeonDiag or {}
    cache.dungeonDiag.busy = false
    cache.dungeonDiag.pending = false
    cache.dungeonDiag.label = nil
    if dungeonScoreCache.scheduleSave then dungeonScoreCache.scheduleSave() end
    publishDungeonUi()
  end
  return any
end

scheduleDungeonSlotRescore = function(delay, dirtyGroups)
  cache.dungeonSlotRescoreGroups = mergeDirtyGroups(cache.dungeonSlotRescoreGroups, dirtyGroups or { ALL = true })
  if not upgradePageShown() and not (WGA.BgOn and WGA.BgOn("upgrade")) then
    cache.dungeonLiveStale = true
    cache.dungeonStaleSlots = mergeDirtyGroups(cache.dungeonStaleSlots, cache.dungeonSlotRescoreGroups)
    cache.dungeonSlotRescoreGroups = nil
    dungeonBaselineDirty = true
    return
  end
  if cache.dungeonSlotRescorePending then return end
  cache.dungeonSlotRescorePending = true
  local function go()
    cache.dungeonSlotRescorePending = false
    local groups = cache.dungeonSlotRescoreGroups
    cache.dungeonSlotRescoreGroups = nil
    if not upgradePageShown() and not (WGA.BgOn and WGA.BgOn("upgrade")) then
      cache.dungeonLiveStale = true
      cache.dungeonStaleSlots = mergeDirtyGroups(cache.dungeonStaleSlots, groups)
      dungeonBaselineDirty = true
      return
    end
    if dungeonJob then
      dungeonBaselineDirty = true
      cache.dungeonStaleSlots = mergeDirtyGroups(cache.dungeonStaleSlots, groups)
      return
    end
    if not rescoreAllDungeonsFromParse(groups) then
      local id = cache.selectedDungeonId
      -- 没有解析缓存时继续展示已保存结果，等用户点刷新再扫
      if id and cache.dungeonScanAll and scheduleDungeonRefresh then
        scheduleDungeonRefresh(0.05, id)
      end
    end
  end
  delay = tonumber(delay) or 0.05
  if C_Timer and C_Timer.After then
    C_Timer.After(math.max(0, delay), go)
  else
    go()
  end
end

local scheduleIdleDungeonParse

-- 只解析+打分一本地下城；解析结果进 itemParseCache，比分结果进 dungeonLive.byId
local function startDungeonScoreJob(dungeonId, opts)
  opts = opts or {}
  local meta = findDungeonMeta(dungeonId)
  if not meta then return false end
  -- 未勾选的地下城/团本不扫描
  if dungeonScoreCache.isChecked and not dungeonScoreCache.isChecked(meta.id) then
    return false
  end
  if dungeonJob and dungeonJob.id == meta.id and not opts.force then
    return true
  end
  -- 选中本优先：可打断后台扫其他本
  if dungeonJob and dungeonJob.background and not opts.background then
    abortDungeonJob()
  elseif dungeonJob and not opts.force then
    return false
  end
  -- 已有解析结果但还有未加载：只补那几件，不要整本重扫
  if not opts.force and not opts.retryOnly then
    local livePending = cache.dungeonLive and cache.dungeonLive[meta.id]
    if livePending and livePending.parsed and livePending.pending then
      opts.retryOnly = true
    end
  end
  -- 已完整解析过且只是底线脏：快路径重比分
  if not opts.force and not opts.retryOnly then
    local live = cache.dungeonLive and cache.dungeonLive[meta.id]
    if live and live.parsed and not live.pending and not cache.dungeonStale then
      if dungeonBaselineDirty or cache.dungeonStaleSlots then
        rescoreDungeonFromParse(meta.id, cache.dungeonStaleSlots or { ALL = true })
        dungeonBaselineDirty = false
        cache.dungeonStaleSlots = nil
        publishDungeonUi()
      end
      return true
    end
  end
  abortDungeonJob()
  dungeonJobToken = dungeonJobToken + 1
  local token = dungeonJobToken
  local prev = cache.dungeonLive and cache.dungeonLive[meta.id]
  local byId = {}
  if prev and type(prev.byId) == "table" and not opts.force then
    for k, v in pairs(prev.byId) do byId[k] = v end
  end
  local itemList = meta.item_ids
  if opts.retryOnly and not opts.force then
    local only = {}
    for _, itemID in ipairs(meta.item_ids or {}) do
      -- nil=未处理/未加载；false/table=已有结论，跳过
      if byId[itemID] == nil then
        only[#only + 1] = itemID
      end
    end
    itemList = only
    if #itemList == 0 then
      if prev then
        rememberDungeonLive(meta.id, {
          pending = false,
          parsed = true,
          items = prev.items or dungeonLiveUpsFromById(byId),
          byId = byId,
        })
      end
      if scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
      return true
    end
  end
  local job = {
    token = token,
    id = meta.id,
    name = meta.name,
    items = itemList,
    index = 1,
    byId = byId,
    pendingLoad = false,
    mode = opts.retryOnly and "retry" or "parse",
    background = opts.background and true or false,
    catalogTotal = #(meta.item_ids or {}),
  }
  dungeonJob = job
  cache.dungeonBusy = true
  cache.dungeonDiag = {
    no_data = false,
    source = "catalog",
    instances = #(cache.dungeonMeta or {}),
    loot = job.catalogTotal,
    total = #job.items,
    done = 0,
    pending = true,
    busy = true,
    scoring_id = meta.id,
    label = string.format("%s %s 0/%d", opts.background and "后台" or "解析", tostring(meta.name), #job.items),
  }
  rememberDungeonLive(meta.id, {
    byId = byId,
    items = (prev and prev.items) or {},
    pending = true,
    parsed = prev and prev.parsed or false,
    scanning = true,
    done = 0,
    total = job.catalogTotal,
  })
  job.reasons = { loading = 0, usable = 0, slot = 0, gain = 0, bad = 0, up = 0 }
  job.waitingBag = true
  if dungeonLog then
    dungeonLog("start", string.format("%s%s %d 件%s",
      opts.background and "后台" or "",
      tostring(meta.name),
      #job.items,
      opts.retryOnly and "（补扫未加载）" or ""), true)
  end
  -- 开扫时只轻量刷 hint，避免全量 paint 打断本轮切片
  if WGA.UpdateUpgradeDungeonProgress then
    pcall(WGA.UpdateUpgradeDungeonProgress, cache.dungeonDiag)
  end

  local function publishProgress()
    local done = math.min(job.index - 1, #job.items)
    local ups = dungeonLiveUpsFromById(job.byId)
    rememberDungeonLive(job.id, {
      byId = job.byId,
      items = ups,
      pending = true,
      -- 扫描中保持 scanning，勿把 parsed 打成 false，否则空闲队列会当「未扫过」重开
      scanning = true,
      done = done,
      total = job.catalogTotal or #job.items,
    })
    local r = job.reasons or {}
    cache.dungeonDiag = {
      no_data = false,
      source = "catalog",
      instances = #(cache.dungeonMeta or {}),
      loot = job.catalogTotal or #job.items,
      total = job.catalogTotal or #job.items,
      done = done,
      pending = true,
      busy = true,
      found = #ups,
      scoring_id = job.id,
      label = string.format("解析装备 %d/%d", done, job.catalogTotal or #job.items),
      reasons = {
        loading = r.loading or 0,
        usable = r.usable or 0,
        slot = r.slot or 0,
        gain = r.gain or 0,
        up = r.up or 0,
      },
    }
    if WGA.UpdateUpgradeDungeonProgress then
      pcall(WGA.UpdateUpgradeDungeonProgress, cache.dungeonDiag)
    end
  end

  local function finishJob()
    local ups = dungeonLiveUpsFromById(job.byId)
    dungeonJob = nil
    cache.dungeonBusy = false
    local prevLive = cache.dungeonLive and cache.dungeonLive[job.id]
    local loadTries = (prevLive and tonumber(prevLive.loadTries) or 0) + (job.pendingLoad and 1 or 0)
    local stillPending = job.pendingLoad and loadTries < 3
    local catalogTotal = job.catalogTotal or #job.items
    rememberDungeonLive(job.id, {
      byId = job.byId,
      items = ups,
      pending = stillPending,
      parsed = true,
      scanning = false,
      done = catalogTotal,
      total = catalogTotal,
      loadTries = loadTries,
    })
    local r = job.reasons or {}
    local summary = string.format(
      "%s 完成，提升 %d | 未加载%d 不可用%d 无部位%d 无增益%d",
      tostring(job.name), #ups,
      r.loading or 0, r.usable or 0, r.slot or 0, r.gain or 0
    )
    cache.dungeonDiag = {
      no_data = false,
      source = "catalog",
      instances = #(cache.dungeonMeta or {}),
      loot = catalogTotal,
      total = catalogTotal,
      done = catalogTotal,
      pending = stillPending,
      busy = false,
      found = #ups,
      scoring_id = job.id,
      label = stillPending and string.format("补扫未加载… %d 件提升", #ups) or summary,
      reasons = {
        loading = r.loading or 0,
        usable = r.usable or 0,
        slot = r.slot or 0,
        gain = r.gain or 0,
        up = r.up or 0,
      },
    }
    cache.dungeonAt = (GetTime and GetTime()) or 0
    if dungeonLog then dungeonLog("done", summary, true) end
    if dungeonScoreCache.scheduleSave then dungeonScoreCache.scheduleSave() end
    publishDungeonUi()
    -- 一本扫完就轮下一本；未加载的留到全部本过完再统一补扫，禁止本本夹背包/死磕同一本
    if cache.dungeonStaleSlots then
      local slots = cache.dungeonStaleSlots
      cache.dungeonStaleSlots = nil
      scheduleDungeonSlotRescore(0.05, slots)
    elseif cache.dungeonStale and scheduleDungeonRefresh then
      local again = cache.dungeonStaleId
      cache.dungeonStale = false
      cache.dungeonStaleId = nil
      scheduleDungeonRefresh(0.2, again, { retryOnly = true })
    elseif scheduleIdleDungeonParse then
      scheduleIdleDungeonParse()
    end
  end

  local function step()
    if token ~= dungeonJobToken or dungeonJob ~= job then return end
    if not upgradePageShown() then
      abortDungeonJob()
      return
    end
    if WGA.IsUpgradeDungeonMode and not WGA.IsUpgradeDungeonMode() then
      abortDungeonJob()
      return
    end
    local ok, err = pcall(function()
      local sliced = 0
      while job.index <= #job.items and sliced < DUNGEON_SLICE_ITEMS do
        local itemID = job.items[job.index]
        job.index = job.index + 1
        sliced = sliced + 1
        local okParse, parsed, reason = pcall(ensureParsedItem, itemID)
        if not okParse then
          job.reasons.bad = (job.reasons.bad or 0) + 1
          if dungeonLog then dungeonLog("error", "解析装备失败: " .. tostring(parsed), true) end
        elseif not parsed then
          if reason == "loading" then
            job.pendingLoad = true
            job.reasons.loading = (job.reasons.loading or 0) + 1
          else
            job.reasons.bad = (job.reasons.bad or 0) + 1
          end
        else
          local okScore, up, why = pcall(considerParsed, parsed, job.name)
          if not okScore then
            job.pendingLoad = true
            job.reasons.bad = (job.reasons.bad or 0) + 1
            if dungeonLog then dungeonLog("error", "比分失败: " .. tostring(up), true) end
          elseif up then
            job.byId[itemID] = up
            job.reasons.up = (job.reasons.up or 0) + 1
          elseif why == "loading" then
            job.pendingLoad = true
            job.reasons.loading = (job.reasons.loading or 0) + 1
            itemParseCache[itemID] = nil
          else
            job.byId[itemID] = false
            local key = why or "gain"
            if key ~= "usable" and key ~= "slot" and key ~= "gain" and key ~= "bad" then
              key = "gain"
            end
            job.reasons[key] = (job.reasons[key] or 0) + 1
          end
        end
      end
    end)
    if not ok and dungeonLog then
      dungeonLog("error", "解析切片超时/报错: " .. tostring(err), true)
    end
    -- 先排下一片再刷进度，避免全量 UI 超时导致定时器没挂上、同一本从头重来
    local more = job.index <= #job.items
    if more then
      if C_Timer and C_Timer.After then
        C_Timer.After(DUNGEON_SLICE_GAP, step)
      end
    end
    publishProgress()
    if more then
      if not (C_Timer and C_Timer.After) then
        step()
      end
      return
    end
    finishJob()
  end

  local function beginParse()
    if token ~= dungeonJobToken or dungeonJob ~= job then return end
    job.waitingBag = false
    cache.dungeonDiag.label = string.format("解析装备 0/%d", #job.items)
    if WGA.UpdateUpgradeDungeonProgress then
      pcall(WGA.UpdateUpgradeDungeonProgress, cache.dungeonDiag)
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(0, step)
    else
      step()
    end
  end

  -- 背包只在脏/未就绪时扫一次；之后轮流扫本不再 force 重扫
  if bagCache.gateReady and bagCache.ready and not bagCache.dirty then
    beginParse()
  else
    cache.dungeonDiag.label = "正在扫描背包…"
    if WGA.UpdateUpgradeDungeonProgress then
      pcall(WGA.UpdateUpgradeDungeonProgress, cache.dungeonDiag)
    end
    whenBagReady(function(stillPending)
      if token ~= dungeonJobToken or dungeonJob ~= job then return end
      if dungeonLog then
        dungeonLog("bag", stillPending and "背包未完全加载，按已有底线继续" or "背包扫描完成，开始轮流扫地下城", true)
      end
      beginParse()
    end, {
      force = bagCache.dirty or not bagCache.ready,
      onWait = function(n, maxN)
        if token ~= dungeonJobToken or dungeonJob ~= job then return end
        cache.dungeonDiag.label = string.format("正在扫描背包… %d/%d", n, maxN or BAG_READY_MAX_TRIES)
        if WGA.UpdateUpgradeDungeonProgress then
          pcall(WGA.UpdateUpgradeDungeonProgress, cache.dungeonDiag)
        end
      end,
    })
  end
  return true
end

scheduleDungeonRefresh = function(delay, dungeonId, opts)
  opts = opts or {}
  if cache.dungeonRefreshPending then return end
  cache.dungeonRefreshPending = true
  local want = dungeonId
  local retryOnly = opts.retryOnly and true or false
  local force = opts.force and true or false
  local function go()
    cache.dungeonRefreshPending = false
    if not upgradePageShown() then return end
    if WGA.IsUpgradeDungeonMode and not WGA.IsUpgradeDungeonMode() then return end
    if dungeonJob then
      cache.dungeonStale = true
      cache.dungeonStaleId = want or cache.dungeonStaleId
      return
    end
    cache.dungeonStale = false
    local id = want or cache.selectedDungeonId
    if id and dungeonScoreCache.isChecked and not dungeonScoreCache.isChecked(id) then
      id = nil
    end
    if not id then
      if scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
      return
    end
    local live = cache.dungeonLive and cache.dungeonLive[id]
    if not force and not cache.dungeonScanAll and live and live.parsed and not live.pending then
      return
    end
    if live and (tonumber(live.loadTries) or 0) >= 3 then
      rememberDungeonLive(id, { pending = false, parsed = true })
      if cache.dungeonScanAll and scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
      return
    end
    startDungeonScoreJob(id, {
      force = force,
      retryOnly = retryOnly or (not force),
    })
  end
  delay = tonumber(delay) or 0.25
  if C_Timer and C_Timer.After then
    C_Timer.After(math.max(0, delay), go)
  else
    go()
  end
end

-- 背包已就绪后：先轮流扫完所有未解析本，再统一补扫未加载
function dungeonScoreCache.hasPending()
  for _, d in ipairs(ensureDungeonCatalogMeta()) do
    if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
      local live = cache.dungeonLive and cache.dungeonLive[d.id]
      if live and live.parsed and live.pending and not live.scanning and (tonumber(live.loadTries) or 0) < 3 then
        return true
      end
    end
  end
  return false
end

scheduleIdleDungeonParse = function()
  if not cache.dungeonScanAll and not (dungeonScoreCache.hasPending and dungeonScoreCache.hasPending()) then return end
  if cache.dungeonIdleParsePending then return end
  cache.dungeonIdleParsePending = true
  local function go()
    cache.dungeonIdleParsePending = false
    if not cache.dungeonScanAll and not (dungeonScoreCache.hasPending and dungeonScoreCache.hasPending()) then return end
    if dungeonJob then return end
    if not upgradePageShown() then return end
    if WGA.IsUpgradeDungeonMode and not WGA.IsUpgradeDungeonMode() then return end
    local meta = ensureDungeonCatalogMeta()
    -- 按部位分组：预处理按部位推进，先解析头部
    if cache.dungeonGroupBySlot then
      if dungeonScoreCache.startSlotJob then dungeonScoreCache.startSlotJob({}) end
      return
    end
    local function isBusy(hit)
      return hit and (hit.scanning or (dungeonJob and dungeonJob.id == hit.id))
    end
    -- 第一轮：还没扫过的本（含当前选中）；正在扫的跳过
    local sel = cache.selectedDungeonId
    if cache.dungeonScanAll then
      if sel and (not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(sel)) then
        local selLive = cache.dungeonLive and cache.dungeonLive[sel]
        if not isBusy(selLive) and (not selLive or not selLive.parsed) then
          startDungeonScoreJob(sel, { background = false })
          return
        end
      end
      for _, d in ipairs(meta) do
        if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
          local hit = cache.dungeonLive and cache.dungeonLive[d.id]
          if not isBusy(hit) and (not hit or not hit.parsed) then
            startDungeonScoreJob(d.id, { background = true })
            return
          end
        end
      end
    end
    -- 第二轮：全部过完后再补未加载
    for _, d in ipairs(meta) do
      local hit = cache.dungeonLive and cache.dungeonLive[d.id]
      if (not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id))
        and hit and not isBusy(hit) and hit.pending and (tonumber(hit.loadTries) or 0) < 3 then
        startDungeonScoreJob(d.id, {
          retryOnly = true,
          background = d.id ~= sel,
        })
        return
      end
    end
    cache.dungeonScanAll = false
    if dungeonScoreCache.scheduleSave then dungeonScoreCache.scheduleSave() end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.35, go)
  else
    go()
  end
end

dungeonScoreCache.gearSlots = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }

function dungeonScoreCache.fingerprint()
  local parts = {}
  for _, slot in ipairs(dungeonScoreCache.gearSlots) do
    local id = 0
    if GetInventoryItemID then
      -- 空槽或受限时可能不返回值；直接塞进 tonumber 会报 value expected。
      local ok, got = pcall(GetInventoryItemID, "player", slot)
      if ok then id = plainSpecNumber(got) or 0 end
    end
    parts[#parts + 1] = tostring(id)
  end
  return table.concat(parts, ",")
end

function dungeonScoreCache.store(create)
  WGADB = WGADB or {}
  if type(WGADB.upgrade_dungeon_chars) ~= "table" then WGADB.upgrade_dungeon_chars = {} end
  local key = upgradeCharKey and upgradeCharKey() or "unknown"
  local store = WGADB.upgrade_dungeon_chars[key]
  if type(store) ~= "table" then
    if not create then return nil, key end
    store = {}
    WGADB.upgrade_dungeon_chars[key] = store
  end
  return store, key
end

function dungeonScoreCache.compactItem(row)
  if type(row) ~= "table" or not row.id then return nil end
  return {
    id = row.id,
    name = row.name,
    link = row.link,
    icon = row.icon,
    quality = row.quality,
    slot = row.slot,
    slot_group = row.slot_group,
    slot_label = row.slot_label,
    score = row.score,
    gain = row.gain,
    ilvl = row.ilvl,
    ilvl_gain = row.ilvl_gain,
    dps = row.dps,
    speed = row.speed,
    equipLoc = row.equipLoc,
  }
end

function dungeonScoreCache.compactParsed(parsed)
  if type(parsed) ~= "table" or not parsed.ready then return nil end
  local stats
  if type(parsed.stats) == "table" then
    stats = {}
    for k, v in pairs(parsed.stats) do
      if type(k) == "string" and tonumber(v) then stats[k] = tonumber(v) end
    end
  end
  return {
    id = parsed.id,
    ready = true,
    reject = parsed.reject,
    name = parsed.name,
    link = parsed.link,
    quality = parsed.quality,
    ilvl = parsed.ilvl,
    req = parsed.req,
    equipLoc = parsed.equipLoc,
    slotGroup = parsed.slotGroup,
    score = parsed.score,
    icon = parsed.icon,
    stats = stats,
  }
end

function dungeonScoreCache.save()
  local store = dungeonScoreCache.store(true)
  if not store then return end
  local _, classFile = nil, ""
  if UnitClass then
    local ok, _, cf = pcall(UnitClass, "player")
    if ok and type(cf) == "string" then classFile = cf end
  end
  store.level = playerLevel()
  store.class = classFile
  store.spec = activeSpecName()
  store.gear = dungeonScoreCache.fingerprint()
  store.at = (time and time()) or 0
  store.dungeons = {}
  store.parse = {}
  for id, live in pairs(cache.dungeonLive or {}) do
    -- 扫描中也保存上一份已解析结果，避免刷新或重载把缓存写空，下次打开又整页重扫
    if live and live.parsed and type(live.items) == "table" then
      local items = {}
      for _, row in ipairs(live.items or {}) do
        local compact = dungeonScoreCache.compactItem(row)
        if compact then items[#items + 1] = compact end
      end
      store.dungeons[id] = {
        parsed = true,
        pending = live.pending and true or false,
        items = items,
        maxGain = tonumber(live.maxGain) or 0,
      }
    end
  end
  local want = {}
  for _, d in ipairs(ensureDungeonCatalogMeta()) do
    for _, itemID in ipairs(d.item_ids or {}) do
      want[itemID] = true
    end
  end
  for itemID, parsed in pairs(itemParseCache) do
    if want[itemID] then
      local compact = dungeonScoreCache.compactParsed(parsed)
      if compact then store.parse[itemID] = compact end
    end
  end
end

function dungeonScoreCache.scheduleSave()
  if cache.dungeonSavePending then return end
  cache.dungeonSavePending = true
  local function go()
    cache.dungeonSavePending = false
    if dungeonJob then
      dungeonScoreCache.scheduleSave()
      return
    end
    dungeonScoreCache.save()
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.4, go)
  else
    go()
  end
end

-- 未写入关闭表的副本默认勾选；只扫描勾选的地下城和团本
function dungeonScoreCache.offStore()
  WGADB = WGADB or {}
  if type(WGADB.upgrade_dungeon_off) ~= "table" then WGADB.upgrade_dungeon_off = {} end
  return WGADB.upgrade_dungeon_off
end

function dungeonScoreCache.isChecked(id)
  id = tostring(id or "")
  if id == "" then return false end
  return dungeonScoreCache.offStore()[id] ~= true
end

function dungeonScoreCache.afterCheckChange(id)
  id = tostring(id or "")
  if id ~= "" and not dungeonScoreCache.isChecked(id) then
    if dungeonJob and dungeonJob.id == id then
      abortDungeonJob()
    end
    if cache.dungeonLive and cache.dungeonLive[id] then
      cache.dungeonLive[id].scanning = false
    end
  elseif id ~= "" then
    cache.dungeonScanAll = true
  end
  if scheduleIdleDungeonParse and upgradePageShown and upgradePageShown() then
    if WGA.IsUpgradeDungeonMode and WGA.IsUpgradeDungeonMode() then
      scheduleIdleDungeonParse()
    end
  end
end

function WGA.UpgradeDungeonChecked(id)
  return dungeonScoreCache.isChecked(id)
end

function WGA.UpgradeAllDungeonsChecked()
  local meta = ensureDungeonCatalogMeta()
  if #meta == 0 then return false end
  for _, d in ipairs(meta) do
    if not dungeonScoreCache.isChecked(d.id) then return false end
  end
  return true
end

function WGA.UpgradeSetDungeonChecked(id, checked)
  id = tostring(id or "")
  if id == "" then return end
  local off = dungeonScoreCache.offStore()
  if checked then off[id] = nil else off[id] = true end
  dungeonScoreCache.afterCheckChange(id)
end

function WGA.UpgradeSetAllDungeonsChecked(checked)
  local off = dungeonScoreCache.offStore()
  for _, d in ipairs(ensureDungeonCatalogMeta()) do
    if checked then off[d.id] = nil else off[d.id] = true end
  end
  if not checked then
    abortDungeonJob()
    cache.dungeonScanAll = false
  else
    cache.dungeonScanAll = true
  end
  dungeonScoreCache.afterCheckChange(nil)
  if checked then
    cache.dungeonScanAll = true
    if scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
  end
end

function dungeonScoreCache.coversMeta()
  local meta = ensureDungeonCatalogMeta()
  if #meta == 0 then return false end
  for _, d in ipairs(meta) do
    if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
      local live = cache.dungeonLive and cache.dungeonLive[d.id]
      if not live or not live.parsed then return false end
    end
  end
  return true
end

function dungeonScoreCache.equipLocOf(id, parsed)
  if parsed and type(parsed.equipLoc) == "string" and parsed.equipLoc ~= "" then
    return parsed.equipLoc
  end
  id = tonumber(id)
  if not id then return nil end
  if C_Item and C_Item.GetItemInfoInstant then
    local ok, a, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, id)
    if ok and type(a) == "table" then
      local instantLoc = a.inventoryTypeName or a.equipLoc or a.itemEquipLoc
      if type(instantLoc) == "string" and instantLoc ~= "" then return instantLoc end
    elseif ok and type(loc) == "string" and loc ~= "" then
      return loc
    end
  end
  if GetItemInfoInstant then
    local ok, _, _, _, loc = pcall(GetItemInfoInstant, id)
    if ok and type(loc) == "string" and loc ~= "" then return loc end
  end
  return nil
end

function dungeonScoreCache.classAllows(id, equipLoc, slotGroup)
  id = tonumber(id)
  if not id then return false end
  if equipLoc and classWeaponOk and not classWeaponOk(id, equipLoc) then return false end
  if slotGroup and classArmorOk and not classArmorOk(id, slotGroup) then return false end
  return true
end

function dungeonScoreCache.scrubClass()
  local changed = false
  for rawId, parsed in pairs(itemParseCache) do
    if type(parsed) == "table" and parsed.ready and not parsed.reject then
      local id = tonumber(parsed.id) or tonumber(rawId)
      local equipLoc = dungeonScoreCache.equipLocOf(id, parsed)
      if equipLoc and not parsed.equipLoc then parsed.equipLoc = equipLoc end
      if not dungeonScoreCache.classAllows(id, equipLoc, parsed.slotGroup) then
        parsed.reject = "usable"
        changed = true
      end
    end
  end
  for dungeonId, live in pairs(cache.dungeonLive or {}) do
    if live and type(live.items) == "table" then
      local kept = {}
      for _, row in ipairs(live.items) do
        local id = tonumber(row and row.id)
        local parsed = id and itemParseCache[id]
        local equipLoc = dungeonScoreCache.equipLocOf(id, parsed)
        local slotGroup = row.slot_group or (parsed and parsed.slotGroup)
        if id and dungeonScoreCache.classAllows(id, equipLoc, slotGroup) then
          kept[#kept + 1] = row
        else
          changed = true
        end
      end
      if #kept ~= #live.items then
        rememberDungeonLive(dungeonId, { items = kept })
      end
    end
  end
  if changed and dungeonScoreCache.scheduleSave then
    dungeonScoreCache.scheduleSave()
  end
end

function dungeonScoreCache.ensure()
  local key = upgradeCharKey and upgradeCharKey() or "unknown"
  if cache.dungeonStoreLoaded and cache.dungeonStoreKey == key then
    dungeonScoreCache.scrubClass()
    return
  end
  cache.dungeonStoreKey = key
  cache.dungeonStoreLoaded = true
  cache.dungeonLive = cache.dungeonLive or {}
  local store = dungeonScoreCache.store(false)
  if not store or tonumber(store.level) ~= playerLevel() then
    cache.dungeonScanAll = true
    return
  end
  local _, classFile = nil, ""
  if UnitClass then
    local ok, _, cf = pcall(UnitClass, "player")
    if ok and type(cf) == "string" then classFile = cf end
  end
  if store.class and store.class ~= "" and classFile ~= "" and store.class ~= classFile then
    cache.dungeonScanAll = true
    return
  end
  if type(store.parse) == "table" then
    for rawId, parsed in pairs(store.parse) do
      local itemID = tonumber(rawId)
      if itemID and type(parsed) == "table" and parsed.ready then
        -- 旧缓存可能只有秒伤。速度展示时再补，比分继续用已有属性，避免每次打开都重扫武器
        itemParseCache[itemID] = parsed
      end
    end
  end
  local specChanged = store.spec and store.spec ~= "" and store.spec ~= activeSpecName()
  if specChanged then markBagCacheDirty() end
  -- 权重或默认规则变了也要重算，不能沿用存档里的旧适配分
  for _, parsed in pairs(itemParseCache) do
    if type(parsed) == "table" and type(parsed.stats) == "table" then
      parsed.score = specScore(parsed.stats)
    end
  end
  if type(store.dungeons) == "table" then
    for id, row in pairs(store.dungeons) do
      if type(row) == "table" and row.parsed and type(row.items) == "table" then
        local items = {}
        for _, item in ipairs(row.items) do
          if type(item) == "table" and item.id then items[#items + 1] = item end
        end
        local byId = {}
        for _, item in ipairs(items) do
          local itemID = tonumber(item.id)
          if itemID then byId[itemID] = item end
        end
        rememberDungeonLive(tostring(id), {
          items = items,
          byId = byId,
          parsed = true,
          pending = row.pending and true or false,
          scanning = false,
          loadTries = 0,
        })
      end
    end
  end
  if dungeonScoreCache.coversMeta() then
    cache.dungeonScanAll = false
    -- 读档后按当前权重重比。装备、专精或默认规则变了，旧提升数值都不能直接沿用。
    dungeonBaselineDirty = true
    cache.dungeonStaleSlots = { ALL = true }
  else
    cache.dungeonScanAll = true
  end
  dungeonScoreCache.scrubClass()
end

function dungeonScoreCache.clear()
  local store = dungeonScoreCache.store(false)
  if not store then return end
  store.dungeons = nil
  store.parse = nil
  store.level = nil
  store.class = nil
  store.spec = nil
  store.gear = nil
  store.at = nil
end

--- 侧栏：适龄地下城 + 已算出的提升件数（按件数倒序）
function WGA.UpgradeDungeonGroups()
  local catalog = WGA.UPGRADE_DUNGEON_LOOT
  local dungeonN = catalog and type(catalog.dungeons) == "table" and #catalog.dungeons or 0
  local raidN = catalog and type(catalog.raids) == "table" and #catalog.raids or 0
  if dungeonN + raidN == 0 then
    cache.dungeonDiag = { no_data = true, instances = 0, loot = 0 }
    return {}
  end
  if dungeonScoreCache.ensure then dungeonScoreCache.ensure() end
  return buildDungeonGroups()
end

--- 只打分并返回当前选中地下城的提升装备；默认读缓存，刷新才重扫
function WGA.UpgradeDungeonItems(dungeonId)
  dungeonId = tostring(dungeonId or "")
  if dungeonId == "" then return {} end
  if dungeonScoreCache.ensure then dungeonScoreCache.ensure() end
  cache.selectedDungeonId = dungeonId
  local live = cache.dungeonLive and cache.dungeonLive[dungeonId]
  if dungeonScoreCache.isChecked and not dungeonScoreCache.isChecked(dungeonId) then
    -- 未勾选：只展示已有结果，不启动扫描
    if cache.dungeonScanAll and scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
    return (live and live.items) or {}
  end
  -- 正在扫（含本本）：只返回当前结果，绝不重开
  if dungeonJob and dungeonJob.id == dungeonId then
    return (live and live.items) or {}
  end
  if live and live.scanning then
    return live.items or {}
  end
  -- 后台在扫别的本时，选中本优先打断
  if dungeonJob and dungeonJob.background and dungeonJob.id ~= dungeonId then
    abortDungeonJob()
  elseif dungeonJob and dungeonJob.id ~= dungeonId then
    return (live and live.items) or {}
  end
  -- 已有缓存：直接返回；换装只重比分。未加载完也先展示上次结果
  if live and live.parsed and type(live.items) == "table" then
    cache.dungeonStale = false
    if dungeonBaselineDirty or cache.dungeonStaleSlots then
      scheduleDungeonSlotRescore(0, cache.dungeonStaleSlots or { ALL = true })
    elseif (cache.dungeonScanAll or live.pending) and scheduleIdleDungeonParse then
      scheduleIdleDungeonParse()
    end
    return live.items
  end
  if not cache.dungeonScanAll then
    return (live and live.items) or {}
  end
  startDungeonScoreJob(dungeonId, { force = false })
  cache.dungeonStale = false
  live = cache.dungeonLive and cache.dungeonLive[dungeonId]
  return (live and live.items) or {}
end

-- 按部位汇总已勾选副本的提升装备。同一件掉落只计一次。
function dungeonScoreCache.slotBuckets()
  if dungeonScoreCache.ensure then dungeonScoreCache.ensure() end
  local buckets = {}
  for _, d in ipairs(ensureDungeonCatalogMeta()) do
    if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
      local live = cache.dungeonLive and cache.dungeonLive[d.id]
      for _, row in ipairs((live and live.items) or {}) do
        local itemID = tonumber(row and row.id)
        local slot = row and (row.slot_group or row.slot)
        if slot == "FINGER1" or slot == "FINGER2" then slot = "FINGER" end
        if slot == "TRINKET1" or slot == "TRINKET2" then slot = "TRINKET" end
        local slots = { slot }
        -- 双持时单手武器两只手都能装，按各手自己的提升分别列入
        if dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() and itemID then
          local loc = row.equipLoc
          local parsed = itemParseCache[itemID]
          if (not loc or loc == "") and parsed then loc = parsed.equipLoc end
          if (not loc or loc == "") and dungeonScoreCache.equipLocOf then
            loc = dungeonScoreCache.equipLocOf(itemID, parsed)
          end
          if loc == "INVTYPE_WEAPON" then
            slots = { "MAINHAND", "OFFHAND" }
          end
        end
        for _, hand in ipairs(slots) do
          if itemID and hand and hand ~= "" then
            local show = row
            if slots[2] then
              local parsed = itemParseCache[itemID]
              if (not parsed or not parsed.ready) and ensureParsedItem then
                parsed = ensureParsedItem(itemID)
              end
              local up, why
              if parsed and parsed.ready and not parsed.reject then
                up, why = upgradeAgainst(parsed, hand)
              else
                why = "loading"
              end
              if up then
                show = up
              elseif why == "loading" and hand == (row.slot_group or row.slot) then
                -- 属性还没读到时，先保留已经算出的那只手，避免副手被整列丢掉
                show = row
              else
                show = nil
              end
            end
            if show then
              local bucket = buckets[hand]
              if not bucket then
                bucket = { items = {}, byId = {} }
                buckets[hand] = bucket
              end
              local prev = bucket.byId[itemID]
              if not prev then
                local copy = {}
                for k, v in pairs(show) do copy[k] = v end
                copy.source = d.name
                copy.slot_group = hand
                copy.slot = hand
                copy.slot_label = slotLabelOf(hand)
                bucket.byId[itemID] = copy
                bucket.items[#bucket.items + 1] = copy
              elseif prev.source and d.name and not tostring(prev.source):find(d.name, 1, true) then
                prev.source = tostring(prev.source) .. " / " .. tostring(d.name)
              end
            end
          end
        end
      end
    end
  end
  return buckets
end

function WGA.UpgradeDungeonSlotGroups()
  local buckets = dungeonScoreCache.slotBuckets()
  local order = dungeonScoreCache.visibleSlotOrder and dungeonScoreCache.visibleSlotOrder() or {
    "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET",
    "FINGER", "TRINKET", "MAINHAND", "TWOHAND", "OFFHAND", "RELIC",
  }
  local groups = {}
  for _, key in ipairs(order) do
    local bucket = buckets[key]
    local count = bucket and #bucket.items or 0
    local maxGain = 0
    if bucket then
      for _, row in ipairs(bucket.items) do
        local g = math.floor((tonumber(row.gain) or 0) + 0.5)
        if g > maxGain then maxGain = g end
      end
    end
    groups[#groups + 1] = {
      key = key,
      name = key,
      count = count,
      max_gain = maxGain,
    }
  end
  return groups
end

function WGA.UpgradeDungeonSlotItems(slotKey)
  slotKey = tostring(slotKey or "")
  if slotKey == "" then return {} end
  local buckets = dungeonScoreCache.slotBuckets()
  local bucket = buckets[slotKey]
  return (bucket and bucket.items) or {}
end

function WGA.UpgradeDungeonRefresh()
  abortDungeonJob()
  cache.dungeonGroups = nil
  cache.dungeonStale = false
  cache.dungeonStaleId = nil
  cache.dungeonStaleSlots = nil
  cache.dungeonStaleMeta = true
  dungeonBaselineDirty = false
  itemParseCache = {}
  cache.dungeonStoreLoaded = true
  cache.dungeonLive = cache.dungeonLive or {}
  local meta = ensureDungeonCatalogMeta()
  local store = dungeonScoreCache.store and dungeonScoreCache.store(false)
  local anyChecked = false
  for _, d in ipairs(meta) do
    if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
      anyChecked = true
      cache.dungeonLive[d.id] = nil
      if store and type(store.dungeons) == "table" then store.dungeons[d.id] = nil end
    end
  end
  if not anyChecked then
    cache.dungeonScanAll = false
    cache.dungeonDiag = {
      busy = false,
      pending = false,
      label = "请先勾选要扫描的副本",
    }
    publishDungeonUi()
    return
  end
  cache.dungeonScanAll = true
  cache.dungeonDiag = {
    busy = true,
    pending = true,
    label = "正在刷新副本装备…",
  }
  local id = cache.selectedDungeonId
  if not id or (dungeonScoreCache.isChecked and not dungeonScoreCache.isChecked(id)) then
    id = nil
    for _, d in ipairs(meta) do
      if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
        id = d.id
        break
      end
    end
  end
  if cache.dungeonGroupBySlot and dungeonScoreCache.startSlotJob then
    dungeonScoreCache.startSlotJob({ force = true })
  elseif id then
    startDungeonScoreJob(id, { force = true })
  elseif scheduleIdleDungeonParse then
    scheduleIdleDungeonParse()
  end
end

-- 兼容旧调用：返回已算出的本（有提升的）
function WGA.UpgradeDungeonList(force)
  if force then
    cache.dungeonLive = {}
    cache.dungeonStaleMeta = true
    abortDungeonJob()
  end
  local groups = {}
  for _, g in ipairs(WGA.UpgradeDungeonGroups()) do
    if (tonumber(g.count) or 0) > 0 then
      local live = cache.dungeonLive and cache.dungeonLive[g.id]
      groups[#groups + 1] = {
        id = g.id,
        name = g.name,
        count = g.count,
        items = live and live.items or {},
      }
    end
  end
  return groups
end

function WGA.UpgradeDungeonBusy()
  return cache.dungeonBusy and true or false
end

function WGA.UpgradeDungeonProgress()
  local diag = cache.dungeonDiag or {}
  local total = tonumber(diag.total) or 0
  local done = tonumber(diag.done) or 0
  return {
    busy = cache.dungeonBusy and true or false,
    done = done,
    total = total,
    found = tonumber(diag.found) or 0,
    label = diag.label,
    scoring_id = diag.scoring_id,
  }
end

function WGA.UpgradeAbortDungeon()
  abortDungeonJob()
end

local function priceText(unit)
  unit = math.floor((tonumber(unit) or 0) + 0.5)
  if unit <= 0 then return "无报价" end
  if GetCoinTextureString then
    local ok, text = pcall(GetCoinTextureString, unit)
    if ok and type(text) == "string" and text:find("|T", 1, true) then return text end
  end
  -- 订单模块未加载时也要显示金银铜，不能退回成铜币数字
  local size = 12
  local function coin(value, icon)
    return string.format("%d|TInterface\\MoneyFrame\\UI-%sIcon:%d:%d:0:0|t", value, icon, size, size)
  end
  local g = math.floor(unit / 10000)
  local s = math.floor((unit % 10000) / 100)
  local c = unit % 100
  local out = {}
  if g > 0 then out[#out + 1] = coin(g, "Gold") end
  if s > 0 then out[#out + 1] = coin(s, "Silver") end
  if c > 0 or #out == 0 then out[#out + 1] = coin(c, "Copper") end
  return table.concat(out, " ")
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

function dungeonScoreCache.visibleSlotOrder()
  if not (dungeonScoreCache.skipTwoHand and dungeonScoreCache.skipTwoHand()) then
    return SLOT_GROUP_ORDER
  end
  local out = {}
  for _, key in ipairs(SLOT_GROUP_ORDER) do
    if key ~= "TWOHAND" then out[#out + 1] = key end
  end
  return out
end

function WGA.UpgradeVisibleSlots()
  return dungeonScoreCache.visibleSlotOrder()
end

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

-- 按部位分组时，预处理按部位推进。物品要先解析出部位，再从头部开始比分。
function dungeonScoreCache.slotSources()
  local sources, ids = {}, {}
  for _, d in ipairs(ensureDungeonCatalogMeta()) do
    if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
      for _, rawId in ipairs(d.item_ids or {}) do
        local itemID = tonumber(rawId)
        if itemID then
          local list = sources[itemID]
          if not list then
            list = {}
            sources[itemID] = list
            ids[#ids + 1] = itemID
          end
          list[#list + 1] = d
        end
      end
    end
  end
  return ids, sources
end

function dungeonScoreCache.ensureDungeonLive(dungeonId)
  cache.dungeonLive = cache.dungeonLive or {}
  local live = cache.dungeonLive[dungeonId]
  if type(live) ~= "table" then
    live = { byId = {}, items = {} }
    cache.dungeonLive[dungeonId] = live
  end
  if type(live.byId) ~= "table" then live.byId = {} end
  return live
end

function dungeonScoreCache.writeSlotResult(sources, itemID, value)
  local list = sources and sources[itemID]
  if type(list) ~= "table" then return end
  for _, d in ipairs(list) do
    local live = dungeonScoreCache.ensureDungeonLive(d.id)
    live.byId[itemID] = value
  end
end

function dungeonScoreCache.publishSlotProgress(job)
  local touched = {}
  for _, list in pairs(job.sources or {}) do
    for _, d in ipairs(list) do touched[d.id] = d end
  end
  local found = 0
  for id in pairs(touched) do
    local live = dungeonScoreCache.ensureDungeonLive(id)
    local ups = dungeonLiveUpsFromById(live.byId)
    found = found + #ups
    rememberDungeonLive(id, {
      byId = live.byId,
      items = ups,
      pending = true,
      scanning = true,
      parsed = live.parsed and true or false,
    })
  end
  local slot = job.slotKey
  local label
  if job.waitingBag then
    label = "正在扫描背包…"
  elseif job.phase == "parse" then
    label = string.format("预处理装备 %d/%d", math.max(0, (job.parseIndex or 1) - 1), #(job.parseIds or {}))
  else
    label = string.format(
      "解析%s %d/%d",
      slotLabelOf(slot) ~= "" and slotLabelOf(slot) or "部位",
      math.max(0, (job.scoreIndex or 1) - 1),
      #(job.scoreIds or {})
    )
  end
  cache.dungeonBusy = true
  cache.dungeonDiag = {
    busy = true,
    pending = true,
    done = job.phase == "parse" and math.max(0, (job.parseIndex or 1) - 1) or math.max(0, (job.scoreIndex or 1) - 1),
    total = job.phase == "parse" and #(job.parseIds or {}) or #(job.scoreIds or {}),
    found = found,
    label = label,
    scoring_slot = slot,
  }
  if WGA.UpdateUpgradeDungeonProgress then
    pcall(WGA.UpdateUpgradeDungeonProgress, cache.dungeonDiag)
  end
end

function dungeonScoreCache.finishSlotJob(job)
  local sources = job.sources or {}
  local touched = {}
  for _, list in pairs(sources) do
    for _, d in ipairs(list) do touched[d.id] = d end
  end
  local anyPending = false
  for id, d in pairs(touched) do
    local live = dungeonScoreCache.ensureDungeonLive(id)
    local pending = false
    for _, itemID in ipairs(d.item_ids or {}) do
      if live.byId[itemID] == nil then pending = true end
    end
    local tries = tonumber(live.loadTries) or 0
    if pending then tries = tries + 1 end
    if pending and tries < 3 then anyPending = true end
    rememberDungeonLive(id, {
      byId = live.byId,
      items = dungeonLiveUpsFromById(live.byId),
      pending = pending and tries < 3,
      parsed = true,
      scanning = false,
      loadTries = tries,
    })
  end
  dungeonJob = nil
  cache.dungeonBusy = false
  cache.dungeonScanAll = anyPending
  dungeonBaselineDirty = false
  cache.dungeonStaleSlots = nil
  cache.dungeonDiag = {
    busy = false,
    pending = anyPending,
    label = anyPending and "部分装备仍在加载，稍后按部位补解析" or "按部位解析完成",
  }
  if dungeonScoreCache.scheduleSave then dungeonScoreCache.scheduleSave() end
  publishDungeonUi()
  if anyPending and scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
end

function dungeonScoreCache.startSlotJob(opts)
  opts = opts or {}
  if not cache.dungeonGroupBySlot then return false end
  if dungeonJob and dungeonJob.kind == "slot" and not opts.force then return true end
  if dungeonJob then abortDungeonJob() end
  if dungeonScoreCache.ensure then dungeonScoreCache.ensure() end
  local ids, sources = dungeonScoreCache.slotSources()
  if #ids == 0 then
    cache.dungeonScanAll = false
    cache.dungeonBusy = false
    return false
  end
  local parseIds = {}
  for _, itemID in ipairs(ids) do
    local parsed = itemParseCache[itemID]
    if opts.force or not parsed or not parsed.ready then
      parseIds[#parseIds + 1] = itemID
    end
  end
  -- 已经全部解析且没有待补：部位列表直接汇总。底线变了只重比分，不重新读物品
  if not opts.force and #parseIds == 0 then
    local missing = false
    for _, d in ipairs(ensureDungeonCatalogMeta()) do
      if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
        local live = cache.dungeonLive and cache.dungeonLive[d.id]
        if not live or not live.parsed or live.pending then missing = true end
      end
    end
    if not missing and not (dungeonScoreCache.hasPending and dungeonScoreCache.hasPending()) then
      if dungeonBaselineDirty or cache.dungeonStaleSlots then
        rescoreAllDungeonsFromParse(cache.dungeonStaleSlots or { ALL = true })
      else
        cache.dungeonScanAll = false
      end
      return true
    end
  end
  dungeonJobToken = dungeonJobToken + 1
  local token = dungeonJobToken
  local job = {
    kind = "slot",
    token = token,
    phase = (#parseIds > 0) and "parse" or "score",
    parseIds = parseIds,
    parseIndex = 1,
    slotIndex = 1,
    scoreIds = nil,
    scoreIndex = 1,
    sources = sources,
    ids = ids,
    pendingLoad = false,
    force = opts.force and true or false,
    waitingBag = true,
  }
  dungeonJob = job
  cache.dungeonBusy = true
  cache.dungeonScanAll = true
  if dungeonLog then
    dungeonLog("start", string.format("按部位预处理 %d 件，从头部开始", #ids), true)
  end

  local function step()
    if token ~= dungeonJobToken or dungeonJob ~= job then return end
    if not upgradePageShown() then
      abortDungeonJob()
      return
    end
    if WGA.IsUpgradeDungeonMode and not WGA.IsUpgradeDungeonMode() then
      abortDungeonJob()
      return
    end
    local sliced = 0
    local ok, err = pcall(function()
      if job.phase == "parse" then
        while job.parseIndex <= #job.parseIds and sliced < DUNGEON_SLICE_ITEMS do
          local itemID = job.parseIds[job.parseIndex]
          job.parseIndex = job.parseIndex + 1
          sliced = sliced + 1
          local okParse, parsed, reason = pcall(ensureParsedItem, itemID)
          if not okParse then
            job.pendingLoad = true
            if dungeonLog then dungeonLog("error", "预处理失败: " .. tostring(parsed), true) end
          elseif not parsed and reason == "loading" then
            job.pendingLoad = true
          end
        end
        if job.parseIndex > #job.parseIds then
          job.phase = "score"
          job.slotIndex = 1
          job.slotOrder = dungeonScoreCache.visibleSlotOrder()
          job.scoreIds = nil
          job.scoreIndex = 1
        end
      end
      if job.phase == "score" then
        local order = job.slotOrder or dungeonScoreCache.visibleSlotOrder()
        while job.slotIndex <= #order and sliced < DUNGEON_SLICE_ITEMS do
          local slot = order[job.slotIndex]
          job.slotKey = slot
          if not job.scoreIds then
            local scoreIds = {}
            for _, itemID in ipairs(job.ids) do
              local parsed = itemParseCache[itemID]
              local group = parsed and slotGroupKey(parsed.slotGroup)
              local furyHand = slot == "OFFHAND" and dungeonScoreCache.dualWield and dungeonScoreCache.dualWield()
                and parsed and parsed.equipLoc == "INVTYPE_WEAPON"
              if parsed and parsed.ready and (group == slot or furyHand) then
                local need = job.force or dungeonBaselineDirty or cache.dungeonStaleSlots
                if not need then
                  for _, d in ipairs(job.sources[itemID] or {}) do
                    local live = cache.dungeonLive and cache.dungeonLive[d.id]
                    if not live or not live.byId or live.byId[itemID] == nil then need = true end
                  end
                end
                if need then scoreIds[#scoreIds + 1] = itemID end
              end
            end
            job.scoreIds = scoreIds
            job.scoreIndex = 1
          end
          if job.scoreIndex <= #job.scoreIds then
            local itemID = job.scoreIds[job.scoreIndex]
            job.scoreIndex = job.scoreIndex + 1
            sliced = sliced + 1
            local parsed = itemParseCache[itemID]
            local sourceName = job.sources[itemID] and job.sources[itemID][1] and job.sources[itemID][1].name
            dungeonScoreCache.scoreSlot = slot
            local okScore, up, why = pcall(considerParsed, parsed, sourceName)
            dungeonScoreCache.scoreSlot = nil
            if not okScore then
              job.pendingLoad = true
              if dungeonLog then
                dungeonLog("error", "解析" .. tostring(slotLabelOf(slot)) .. "失败: " .. tostring(up), true)
              end
            elseif up then
              local keep = false
              for _, d in ipairs(job.sources[itemID] or {}) do
                local live = cache.dungeonLive and cache.dungeonLive[d.id]
                local prev = live and live.byId and live.byId[itemID]
                if type(prev) == "table" and (tonumber(prev.gain) or 0) > (tonumber(up.gain) or 0) then
                  keep = true
                end
              end
              if not keep then dungeonScoreCache.writeSlotResult(job.sources, itemID, up) end
            elseif why == "loading" then
              job.pendingLoad = true
              itemParseCache[itemID] = nil
            else
              local had = false
              for _, d in ipairs(job.sources[itemID] or {}) do
                local live = cache.dungeonLive and cache.dungeonLive[d.id]
                local prev = live and live.byId and live.byId[itemID]
                if type(prev) == "table" then had = true end
              end
              if not had then dungeonScoreCache.writeSlotResult(job.sources, itemID, false) end
            end
          else
            job.slotIndex = job.slotIndex + 1
            job.scoreIds = nil
            job.scoreIndex = 1
          end
        end
      end
    end)
    if not ok and dungeonLog then
      dungeonLog("error", "按部位解析报错: " .. tostring(err), true)
    end
    pcall(dungeonScoreCache.publishSlotProgress, job)
    local order = job.slotOrder or dungeonScoreCache.visibleSlotOrder()
    local more = job.phase == "parse" or job.slotIndex <= #order
    if more then
      if C_Timer and C_Timer.After then
        C_Timer.After(DUNGEON_SLICE_GAP, step)
      else
        step()
      end
      return
    end
    dungeonScoreCache.finishSlotJob(job)
  end

  dungeonScoreCache.publishSlotProgress(job)
  local function begin()
    if token ~= dungeonJobToken or dungeonJob ~= job then return end
    job.waitingBag = false
    if C_Timer and C_Timer.After then
      C_Timer.After(0, step)
    else
      step()
    end
  end
  if bagCache.gateReady and bagCache.ready and not bagCache.dirty then
    begin()
  else
    whenBagReady(begin, { force = bagCache.dirty or not bagCache.ready })
  end
  return true
end

function WGA.UpgradeSetDungeonGroupBySlot(on)
  on = on and true or false
  if cache.dungeonGroupBySlot == on then return end
  cache.dungeonGroupBySlot = on
  if dungeonJob then abortDungeonJob() end
  local need = dungeonBaselineDirty or cache.dungeonStaleSlots or cache.dungeonScanAll
  if not need then
    for _, d in ipairs(ensureDungeonCatalogMeta()) do
      if not dungeonScoreCache.isChecked or dungeonScoreCache.isChecked(d.id) then
        local live = cache.dungeonLive and cache.dungeonLive[d.id]
        if not live or not live.parsed or live.pending then need = true end
      end
    end
  end
  cache.dungeonScanAll = need and true or false
  if need and scheduleIdleDungeonParse and upgradePageShown and upgradePageShown() then
    scheduleIdleDungeonParse()
  end
end

function WGA.UpgradeDungeonSlotScan()
  if dungeonScoreCache.ensure then dungeonScoreCache.ensure() end
  if not cache.dungeonGroupBySlot then return end
  if dungeonJob and dungeonJob.kind == "slot" then return end
  if cache.dungeonScanAll or dungeonBaselineDirty or cache.dungeonStaleSlots
    or (dungeonScoreCache.hasPending and dungeonScoreCache.hasPending()) then
    if scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
  end
end

upgradeCharKey = function()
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
    dps = up.dps,
    speed = up.speed,
    equipLoc = up.equipLoc,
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
    slot_label = slotLabelOf(group),
    gain = tonumber(row.gain) or 0,
    ilvl = row.ilvl,
    ilvl_gain = row.ilvl_gain,
    dps = row.dps,
    speed = row.speed,
    equipLoc = row.equipLoc,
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
    label = slotLabelOf(key),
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
  up.slot_label = slotLabelOf(group)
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
  for _, key in ipairs(dungeonScoreCache.visibleSlotOrder()) do
    local stored = slotStoreCount(store.slots[key])
    local live = cache.ahLiveCounts and cache.ahLiveCounts[key]
    local count = live ~= nil and live or stored
    if stored > 0 or count > 0 then
      groups[#groups + 1] = {
        key = key,
        label = slotLabelOf(key),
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
          if group ~= key and (key == "MAINHAND" or key == "OFFHAND") then
            local alt = dungeonScoreCache.furyHandUpgrade and dungeonScoreCache.furyHandUpgrade(id, key, "拍卖行")
            if alt then
              alt.price_value = item.price_value
              alt.price = item.price
              alt.itemKey = item.itemKey
              item = alt
              group = key
            end
          end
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

local DUNGEON_LOG_MAX = 80
dungeonLog = function(kind, text, echo)
  WGADB = WGADB or {}
  if type(WGADB.debug) ~= "table" then WGADB.debug = {} end
  local log = WGADB.debug.upgrade_dungeon_log
  if type(log) ~= "table" then
    log = {}
    WGADB.debug.upgrade_dungeon_log = log
  end
  local entry = {
    at = (GetTime and GetTime()) or 0,
    kind = tostring(kind or "info"),
    text = tostring(text or ""),
  }
  log[#log + 1] = entry
  while #log > DUNGEON_LOG_MAX do table.remove(log, 1) end
  if echo and print then
    print(string.format("|cff33ff99WGA地下城|r [%s] %s", entry.kind, entry.text))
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

function WGA.UpgradeDungeonLogDump(limit)
  local log = type(WGADB) == "table" and type(WGADB.debug) == "table" and WGADB.debug.upgrade_dungeon_log or nil
  if type(log) ~= "table" or #log == 0 then
    print("|cff33ff99WGA|r 地下城解析日志为空：打开地下城提升页后再试")
    return
  end
  limit = math.min(tonumber(limit) or DUNGEON_LOG_MAX, #log)
  print(string.format("|cff33ff99WGA|r 地下城解析日志（最近 %d 条）", limit))
  for i = #log - limit + 1, #log do
    local e = log[i]
    print(string.format("  [%s] %s", tostring(e.kind), tostring(e.text)))
  end
  local diag = cache.dungeonDiag or {}
  local r = diag.reasons or {}
  if next(r) then
    print(string.format("  当前统计：提升%d 未加载%d 不可用%d 无部位%d 无增益%d",
      tonumber(r.up) or 0, tonumber(r.loading) or 0, tonumber(r.usable) or 0,
      tonumber(r.slot) or 0, tonumber(r.gain) or 0))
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
  if equipLoc == "INVTYPE_SHIELD" then return canUseShield() end
  if equipLoc == "INVTYPE_HOLDABLE" then return true end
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
    -- 防战、防骑副手只搜盾牌
    if dungeonScoreCache.shieldOffhand and dungeonScoreCache.shieldOffhand() then
      return { { classID = 4, subClassID = 6, inventoryType = 14 } }
    end
    local out = {
      { classID = 2, inventoryType = 22 },
    }
    -- 狂怒副手收单手武器，不收盾和副手物品
    if dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() then
      local subs = weaponSubclassFilters(false, false)
      for _, row in ipairs(subs) do out[#out + 1] = row end
      return out
    end
    out[#out + 1] = { classID = 4, subClassID = 0, inventoryType = 23 }
    if canUseShield() then
      out[#out + 1] = { classID = 4, subClassID = 6, inventoryType = 14 }
    end
    return out
  end
  if key == "MAINHAND" then
    local subs = weaponSubclassFilters(false, false)
    if #subs > 0 then return subs end
  elseif key == "TWOHAND" then
    if dungeonScoreCache.skipTwoHand and dungeonScoreCache.skipTwoHand() then
      return {}
    end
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
    slotLabelOf(key),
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
  for _, key in ipairs(dungeonScoreCache.visibleSlotOrder()) do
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
    slotLabelOf(ahJob.currentSlot),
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
    slotLabelOf(key),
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
  if (ahJob.phase == "evaluate" or ahJob.phase == "replicate_classify" or ahJob.phase == "load" or ahJob.phase == "bag") and not upgradePageShown() then
    ahJob.paused = true
    return
  end
  ahJob.paused = false
  ensureAhQueryFrame()

  if ahJob.phase == "bag" then
    -- whenBagReady 回调会推进；此处只刷新进度
    notifyAhProgress()
    return
  end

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
    for _, key in ipairs(dungeonScoreCache.visibleSlotOrder()) do
      ahJob.slotOrder[#ahJob.slotOrder + 1] = key
    end
    ahJob.slotPos = 1
    local tok = ahJob.token
    ahJob.phase = "bag"
    ahJob.bagTries = 0
    ahLog("load", "先扫描背包底线，完成后再搜拍卖行", true)
    notifyAhProgress()
    local function beginAhScan(stillPending)
      if not ahJob or ahJob.token ~= tok then return end
      ahLog("load", string.format(
        "%s，开始按部件搜索拍卖行，共 %d 个部位，等级 %d-%d，仅可用",
        stillPending and "背包未完全加载，按已有底线继续" or "背包扫描完成",
        #ahJob.slotOrder,
        ahMinLevel(),
        playerLevel()
      ), true)
      local first = ahJob.slotOrder[1]
      if first then
        startSlotScan(first)
      else
        finishAhJob()
        return
      end
      notifyAhProgress()
      scheduleAhJob(0.05)
    end
    if bagCache.gateReady and bagCache.ready and not bagCache.dirty then
      beginAhScan(false)
    else
      whenBagReady(beginAhScan, {
        force = bagCache.dirty or not bagCache.ready,
        onWait = function(n, maxN)
          if not ahJob or ahJob.token ~= tok then return end
          ahJob.bagTries = n
          ahJob.bagMax = maxN
          notifyAhProgress()
        end,
      })
    end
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
        local hands = { slotGroupKey(up.slot) }
        if dungeonScoreCache.dualWield and dungeonScoreCache.dualWield() and up.equipLoc == "INVTYPE_WEAPON" then
          hands = { "MAINHAND", "OFFHAND" }
        end
        local stored = false
        for _, group in ipairs(hands) do
          local one = up
          if hands[2] then
            one = dungeonScoreCache.furyHandUpgrade(row.id, group, "拍卖行")
          end
          if one and group and SLOT_GROUP_LABEL[group] then
            one.price_value = row.price
            one.price = priceText(row.price)
            one.itemKey = copyItemKey(row.itemKey)
            one.slot_group = group
            one.slot_label = slotLabelOf(group)
            local bag = ahJob.pendingBySlot[group]
            if type(bag) ~= "table" then
              bag = {}
              ahJob.pendingBySlot[group] = bag
            end
            bag[#bag + 1] = one
            ahJob.found = (ahJob.found or 0) + 1
            stored = true
          end
        end
        if not stored then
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
      ahLog("query", "发送搜索失败：" .. tostring(slotLabelOf(key)), true)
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
      slotLabelOf(ahJob.currentSlot),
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
      if group ~= ahJob.currentSlot and (ahJob.currentSlot == "MAINHAND" or ahJob.currentSlot == "OFFHAND") then
        local alt, altWhy = dungeonScoreCache.furyHandUpgrade(row.id, ahJob.currentSlot, "拍卖行")
        if altWhy == "loading" then
          reason = "loading"
          up = nil
        elseif alt then
          up = alt
          group = ahJob.currentSlot
        end
      end
      if not up and reason == "loading" then
        local tries = (tonumber(row.tries) or 0) + 1
        if tries < 5 then
          row.tries = tries
          items[#items + 1] = row
          needDelay = true
        else
          ahJob.skippedLoad = (ahJob.skippedLoad or 0) + 1
        end
      elseif up and group == ahJob.currentSlot then
        up.price_value = row.price
        up.price = priceText(row.price)
        up.itemKey = copyItemKey(row.itemKey)
        up.slot_group = group
        up.slot_label = slotLabelOf(group)
        ahJob.slotOut[#ahJob.slotOut + 1] = up
        ahJob.found = (ahJob.found or 0) + 1
      elseif up then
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
  local label = key and ("搜索 " .. slotLabelOf(key)) or "搜索拍卖行"
  local pct = 0
  if totalSlots > 0 then
    pct = math.floor(100 * math.max(0, slotPos - 1) / totalSlots + 0.5)
  end
  if ahJob.phase == "load" then
    return { state = "loading", done = 0, total = totalSlots, found = 0, pct = 0, label = "准备搜索" }
  end
  if ahJob.phase == "bag" then
    local n = tonumber(ahJob.bagTries) or 0
    local maxN = tonumber(ahJob.bagMax) or BAG_READY_MAX_TRIES
    return {
      state = "loading",
      done = n,
      total = maxN,
      found = 0,
      pct = math.min(15, math.floor(15 * n / math.max(1, maxN))),
      label = "正在扫描背包",
      detail = string.format("%d / %d · 完成后搜索拍卖行", n, maxN),
    }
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
    label = "对照 " .. (slotLabelOf(key) ~= "" and slotLabelOf(key) or "部件"),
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
  -- 副本页开着时不要去扫拍卖行，避免聊天里刷「拍卖行未打开」
  local ahUi = (WGA.IsUpgradeAHNativeVisible and WGA.IsUpgradeAHNativeVisible())
    or (WGA.IsUpgradeAHMode and WGA.IsUpgradeAHMode())
  if not ahUi then return end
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
    local key = dungeonScoreCache.visibleSlotOrder()[index]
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
-- 购买相关函数挂在同一张表上，避免主文件局部变量超过 200 个
local buyHelp = {}

function buyHelp.say(text)
  print("|cff33ff99WGA|r " .. tostring(text))
end

function buyHelp.itemKeyText(key)
  if type(key) ~= "table" then return "" end
  return string.format("%d:%d:%d:%d", tonumber(key.itemID) or 0, tonumber(key.itemLevel) or 0, tonumber(key.itemSuffix) or 0, tonumber(key.battlePetSpeciesID) or 0)
end

function buyHelp.sorts()
  local sorts = {}
  if Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price then
    sorts[1] = { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }
  end
  return sorts
end

function buyHelp.itemKeyCached(key)
  if not C_AuctionHouse or not C_AuctionHouse.GetItemKeyInfo then return true end
  local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, key)
  return ok and info ~= nil
end

function buyHelp.searchResultCount(key)
  if not C_AuctionHouse or not C_AuctionHouse.GetNumItemSearchResults then return 0 end
  local ok, n = pcall(C_AuctionHouse.GetNumItemSearchResults, key)
  return (ok and tonumber(n)) or 0
end

function buyHelp.resultsReady(key)
  local n = buyHelp.searchResultCount(key)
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

function buyHelp.ensurePopup()
  if not StaticPopupDialogs then return end
  StaticPopupDialogs.WGA_UPGRADE_AH_BUY = StaticPopupDialogs.WGA_UPGRADE_AH_BUY or {
    text = "%s",
    button1 = BUYOUT or "购买",
    button2 = CANCEL or "取消",
    OnAccept = function(self, data)
      data = data or (self and self.data)
      if type(data) ~= "table" or not data.auctionID or not data.price then return end
      if not C_AuctionHouse or not C_AuctionHouse.PlaceBid then
        buyHelp.say("当前拍卖行不能直接购买")
        return
      end
      -- 确认按钮是硬件点击，必须直接 PlaceBid，不能包进 pcall
      C_AuctionHouse.PlaceBid(data.auctionID, data.price)
      buyHelp.say("已提交购买 " .. tostring(data.name or ""))
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

function buyHelp.cheapestBuyable(itemKey)
  if not C_AuctionHouse or not C_AuctionHouse.GetNumItemSearchResults then return nil end
  local n = buyHelp.searchResultCount(itemKey)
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

function buyHelp.showConfirm(offer, item)
  buyHelp.ensurePopup()
  if not StaticPopup_Show then
    buyHelp.say("无法打开购买确认")
    return
  end
  if GameTooltip then GameTooltip:Hide() end
  local name = offer.link or (item and (item.link or item.name)) or "装备"
  local function popupMoney(copper)
    copper = math.floor((tonumber(copper) or 0) + 0.5)
    if WGA.EnchantFormatMoney then return WGA.EnchantFormatMoney(copper) end
    if GetCoinTextureString then
      local okCoin, coinText = pcall(GetCoinTextureString, copper)
      if okCoin and type(coinText) == "string" and coinText:find("|T", 1, true) then return coinText end
    end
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

function buyHelp.finishSearch()
  if not buyJob then return end
  local offer = buyHelp.cheapestBuyable(buyJob.itemKey)
  local item = buyJob.item
  buyJob = nil
  if not offer then
    buyHelp.say("这件装备当前没有可购买的一口价，请刷新后再试")
    return
  end
  if GetMoney and offer.price > (GetMoney() or 0) then
    buyHelp.say("金币不足，无法购买")
    return
  end
  buyHelp.showConfirm(offer, item)
end

function buyHelp.trySendSearch()
  if not buyJob or buyJob.sent then return false end
  if not auctionHouseOpen() then
    buyJob = nil
    buyHelp.say("拍卖行已关闭，购买取消")
    return false
  end
  if not canSendAhQuery() then return false end
  if not buyHelp.itemKeyCached(buyJob.itemKey) then
    if buyJob.item and buyJob.item.id and C_Item and C_Item.RequestLoadItemDataByID then
      pcall(C_Item.RequestLoadItemDataByID, buyJob.item.id)
    end
    return false
  end
  local ok, err = pcall(C_AuctionHouse.SendSearchQuery, buyJob.itemKey, buyHelp.sorts(), false)
  if not ok then
    buyJob = nil
    buyHelp.say("查询拍卖失败：" .. tostring(err))
    return false
  end
  buyJob.sent = true
  buyJob.deadline = ((GetTime and GetTime()) or 0) + 8
  return true
end

function buyHelp.ensureFrame()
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
      if buyHelp.itemKeyText(itemKey) ~= buyHelp.itemKeyText(buyJob.itemKey)
        and tonumber(itemKey.itemID) ~= tonumber(buyJob.itemKey.itemID) then
        return
      end
    end
    if not buyHelp.resultsReady(buyJob.itemKey) then
      buyJob.sent = false
      return
    end
    buyHelp.finishSearch()
  end)
  buyFrame:SetScript("OnUpdate", function()
    if not buyJob then return end
    if not buyJob.sent then
      buyHelp.trySendSearch()
    end
    if not buyJob then return end
    if ((GetTime and GetTime()) or 0) < (buyJob.deadline or 0) then return end
    if buyJob.sent and buyHelp.resultsReady(buyJob.itemKey) then
      buyHelp.finishSearch()
      return
    end
    buyJob = nil
    buyHelp.say("查询这件装备超时，请再点一次")
  end)
end

--- 点击提升列表中的装备：查询当前最低一口价并确认购买
function WGA.UpgradeAHBuy(item)
  if type(item) ~= "table" then return end
  if not auctionHouseOpen() then
    buyHelp.say("请先打开拍卖行再购买")
    return
  end
  if ahJob then
    buyHelp.say("正在搜索拍卖行，完成后再购买")
    return
  end
  if not C_AuctionHouse or not C_AuctionHouse.SendSearchQuery or not C_AuctionHouse.PlaceBid then
    buyHelp.say("当前拍卖行不能直接购买")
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
    buyHelp.say("这件装备缺少拍卖信息，请刷新后再购买")
    return
  end
  buyHelp.ensureFrame()
  buyJob = {
    item = item,
    itemKey = key,
    sent = false,
    deadline = ((GetTime and GetTime()) or 0) + 12,
  }
  buyHelp.say("正在查询 " .. tostring(item.name or "装备") .. " 的当前一口价…")
  buyHelp.trySendSearch()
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
  local function wipeDungeonScoreCache()
    abortDungeonJob()
    cache.dungeon = nil
    cache.dungeonAt = 0
    cache.dungeonDiag = nil
    cache.dungeonStale = false
    cache.dungeonStaleId = nil
    cache.dungeonStaleSlots = nil
    cache.dungeonLive = nil
    cache.dungeonGroups = nil
    cache.dungeonStaleMeta = true
    cache.dungeonStoreLoaded = false
    cache.dungeonScanAll = true
    dungeonBaselineDirty = false
    if dungeonScoreCache.clear then dungeonScoreCache.clear() end
  end
  local function invalidateAh(reason)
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
  f:SetScript("OnEvent", function(_, event, arg1)
    if event == "GET_ITEM_INFO_RECEIVED" then
      -- 页面没开时，别人加载物品也会刷这个事件；这里直接返回，避免跟着空转
      if not upgradePageShown() and not (WGA.BgOn and WGA.BgOn("upgrade")) then
        bagCache.dirty = true
        cache.ahLiveStale = true
        cache.dungeonLiveStale = true
        return
      end
      local itemId = tonumber(arg1)
      if itemId and itemParseCache[itemId] and not itemParseCache[itemId].ready then
        itemParseCache[itemId] = nil
      end
      -- 打分过程会狂刷该事件：不要每次都 markBag 重扫；有 pending 时防抖补扫一次
      if dungeonJob or ahJob then
        if bagCache.pending and scheduleBagCacheRefresh then
          scheduleBagCacheRefresh(0.8)
        end
        return
      end
      if bagCache.pending and scheduleBagCacheRefresh then
        scheduleBagCacheRefresh(0.4)
      end
      if not upgradePageShown() then
        cache.ahLiveStale = true
        return
      end
      scheduleAhRescore()
      local live = cache.selectedDungeonId and cache.dungeonLive and cache.dungeonLive[cache.selectedDungeonId]
      if live and live.pending and (tonumber(live.loadTries) or 0) < 3 and scheduleDungeonRefresh then
        scheduleDungeonRefresh(1.2, cache.selectedDungeonId, { retryOnly = true })
      end
      return
    end
    if event == "BAG_UPDATE" then
      markBagCacheDirty()
      dungeonBaselineDirty = true
      if not upgradePageShown() and not (WGA.BgOn and WGA.BgOn("upgrade")) then
        cache.ahLiveStale = true
        cache.dungeonLiveStale = true
        return
      end
      if ahJob then
        scheduleAhRescore()
      else
        invalidateAh("bag")
      end
      -- 背包底线变了：已解析的地下城只重比分
      scheduleDungeonSlotRescore(0.2, { ALL = true })
      return
    end
    if event == "PLAYER_EQUIPMENT_CHANGED" then
      local invSlot = tonumber(arg1)
      local groups = (invSlot and INV_SLOT_TO_GROUPS[invSlot]) or nil
      markWornSlotsDirty(groups)
      markBagCacheDirty()
      invalidateAh("equip")
      if not upgradePageShown() and not (WGA.BgOn and WGA.BgOn("upgrade")) then
        dungeonBaselineDirty = true
        cache.dungeonLiveStale = true
        cache.dungeonStaleSlots = mergeDirtyGroups(cache.dungeonStaleSlots, groups or { ALL = true })
        return
      end
      if groups then
        scheduleDungeonSlotRescore(0.1, groups)
      else
        markWornSlotsDirty(nil)
        scheduleDungeonSlotRescore(0.1, { ALL = true })
      end
      return
    end
    -- PLAYER_LEVEL_UP：等级门槛/权重可能变，清解析与比分
    clearItemParseScores()
    markWornSlotsDirty(nil)
    markBagCacheDirty()
    wipeDungeonScoreCache()
    invalidateAh("level")
    if upgradePageShown() and scheduleDungeonRefresh then
      scheduleDungeonRefresh(0.2, cache.selectedDungeonId)
    end
  end)
end

-- 装备提升页重新显示后，补上隐藏期间欠下的重算
function WGA.UpgradeResumeLive()
  if ahJob and ahJob.paused and upgradePageShown() then
    ahJob.paused = false
    scheduleAhJob(0)
  end
  if not upgradePageShown() then return end
  if cache.dungeonStale and cache.dungeonScanAll and scheduleDungeonRefresh then
    scheduleDungeonRefresh(0.2, cache.selectedDungeonId)
  end
  if cache.dungeonLiveStale and scheduleDungeonSlotRescore then
    cache.dungeonLiveStale = false
    scheduleDungeonSlotRescore(0.1, cache.dungeonStaleSlots or { ALL = true })
  end
  -- 重新打开时，只补还没试满次数的未加载装备，不把次数清零后整页重扫
  if dungeonScoreCache.hasPending and dungeonScoreCache.hasPending() then
    if scheduleIdleDungeonParse then scheduleIdleDungeonParse() end
  end
  if not cache.ahLiveStale then return end
  if ahJob then
    cache.ahLiveStale = true
    return
  end
  if scheduleAhCountRefresh then scheduleAhCountRefresh() end
end

function WGA.UpgradeRuleProfileKey()
  return upgradeRuleProfileKey()
end

function WGA.UpgradeDefaultWeights()
  return defaultSpecWeights()
end

function WGA.UpgradeCurrentWeights()
  return specWeights()
end

function WGA.UpgradeMinGain()
  local n = tonumber(upgradeRuleRow().min_gain)
  if n and n >= 0 then return n end
  return 1
end

function WGA.UpgradeRuleRoleLabel()
  local role = specRole()
  local spec = activeSpecName()
  local roleCn = ({ heal = "治疗", tank = "坦克", caster = "法系", melee = "物理" })[role] or role
  if spec ~= "" then return spec .. " · " .. roleCn end
  return roleCn
end

function WGA.UpgradeSetRuleWeight(stat, value)
  local defaults = defaultSpecWeights()
  if defaults[stat] == nil then return false end
  local n = tonumber(value)
  if not n or n < 0 or n > 100 then return false end
  local row = upgradeRuleRow()
  row.weights = type(row.weights) == "table" and row.weights or {}
  if math.abs(n - (tonumber(defaults[stat]) or 0)) < 0.0001 then
    row.weights[stat] = nil
  else
    row.weights[stat] = n
  end
  return true
end

function WGA.UpgradeSetMinGain(value)
  local n = tonumber(value)
  if not n or n < 0 or n > 1000 then return false end
  upgradeRuleRow().min_gain = n
  return true
end

function WGA.UpgradeResetRules()
  local key = upgradeRuleProfileKey()
  if WGADB and type(WGADB.upgrade_rules) == "table" then
    WGADB.upgrade_rules[key] = nil
  end
end

function WGA.UpgradeRulesChanged()
  clearItemParseScores()
  markWornSlotsDirty(nil)
  markBagCacheDirty()
  if dungeonScoreCache and dungeonScoreCache.clear then dungeonScoreCache.clear() end
  cache.dungeonLive = {}
  cache.dungeonGroups = nil
  cache.dungeonStale = true
  cache.dungeonStaleMeta = true
  clearAhCharStore()
  cache.at = 0
  if WGA.UpgradeDungeonRefresh and upgradePageShown and upgradePageShown() then
    WGA.UpgradeDungeonRefresh()
  end
  if WGA.UpgradeAHBlockReason and not WGA.UpgradeAHBlockReason() and WGA.UpgradeAHRefresh then
    WGA.UpgradeAHRefresh()
  end
  if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
  if WGA.RefreshUpgradeAHNative then pcall(WGA.RefreshUpgradeAHNative) end
  if WGA.RefreshBagUpgradeMarks then pcall(WGA.RefreshBagUpgradeMarks) end
end
