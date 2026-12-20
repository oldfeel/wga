--[[ 装备提升：只看当前角色。地下城走冒险指南，拍卖行走装绑目录。 ]]

WGA = WGA or {}

local INV_SLOT = {
  [1] = "HEAD", [2] = "NECK", [3] = "SHOULDER", [5] = "CHEST", [6] = "WAIST",
  [7] = "LEGS", [8] = "FEET", [9] = "WRIST", [10] = "HANDS", [11] = "FINGER",
  [12] = "TRINKET", [13] = "MAINHAND", [14] = "OFFHAND", [15] = "RELIC",
  [16] = "BACK", [17] = "MAINHAND", [20] = "CHEST", [21] = "MAINHAND",
  [22] = "OFFHAND", [23] = "HOLDABLE", [25] = "RELIC", [26] = "RELIC",
}

local CLASS_STATS = {
  WARRIOR = { STRENGTH = 3, STAMINA = 2, AGILITY = 1, CRIT = 1, HIT = 1 },
  PALADIN = { STRENGTH = 2, INTELLECT = 2, STAMINA = 2, SPELL_POWER = 2, HEAL = 2 },
  HUNTER = { AGILITY = 3, STAMINA = 2, INTELLECT = 1, HIT = 1, CRIT = 1 },
  ROGUE = { AGILITY = 3, STRENGTH = 1, STAMINA = 1, HIT = 1, CRIT = 1 },
  PRIEST = { INTELLECT = 2, SPIRIT = 2, STAMINA = 1, SPELL_POWER = 3, HEAL = 3 },
  SHAMAN = { INTELLECT = 2, AGILITY = 2, STAMINA = 1, SPELL_POWER = 2, HEAL = 2 },
  MAGE = { INTELLECT = 2, STAMINA = 1, SPELL_POWER = 3, CRIT = 1, HIT = 1 },
  WARLOCK = { INTELLECT = 2, STAMINA = 2, SPELL_POWER = 3, HIT = 1 },
  DRUID = { INTELLECT = 2, AGILITY = 2, STRENGTH = 1, SPELL_POWER = 2, HEAL = 2 },
}

local STAT_ALIAS = {
  ITEM_MOD_STRENGTH_SHORT = "STRENGTH",
  ITEM_MOD_AGILITY_SHORT = "AGILITY",
  ITEM_MOD_INTELLECT_SHORT = "INTELLECT",
  ITEM_MOD_STAMINA_SHORT = "STAMINA",
  ITEM_MOD_SPIRIT_SHORT = "SPIRIT",
  ITEM_MOD_CRIT_RATING_SHORT = "CRIT",
  ITEM_MOD_HIT_RATING_SHORT = "HIT",
  ITEM_MOD_SPELL_POWER_SHORT = "SPELL_POWER",
  ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SPELL_POWER",
  ITEM_MOD_SPELL_HEALING_DONE_SHORT = "HEAL",
}

local cache = { at = 0, dungeon = nil, ah = nil }

local function playerLevel()
  return (UnitLevel and tonumber(UnitLevel("player"))) or 1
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
  local name, quality, ilvl, req, equipLoc, className, subclass
  if GetItemInfo then
    local ok, n, l, q, lvl, r, _, _, _, loc = pcall(GetItemInfo, link)
    if ok then
      name, quality, ilvl, req, equipLoc = n, q, lvl, r, loc
    end
  end
  if (not name) and C_Item and C_Item.GetItemInfo then
    local ok, n, l, q, lvl, r, _, _, _, loc = pcall(C_Item.GetItemInfo, id)
    if ok then name, link, quality, ilvl, req, equipLoc = n, l or link, q, lvl, r, loc end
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

local function statsOf(link)
  local raw
  if GetItemStats then
    local ok, t = pcall(GetItemStats, link)
    if ok then raw = t end
  end
  local out = {}
  if type(raw) == "table" then
    for k, v in pairs(raw) do
      local alias = STAT_ALIAS[k] or k
      out[alias] = (out[alias] or 0) + (tonumber(v) or 0)
    end
  end
  return out
end

local function specScore(stats)
  local weights = CLASS_STATS[classFile()] or CLASS_STATS.WARRIOR
  local spec = ""
  if GetSpecialization and GetSpecializationInfo then
    local idx = GetSpecialization()
    if idx then spec = tostring(select(2, GetSpecializationInfo(idx)) or "") end
  end
  if spec:find("治疗", 1, true) or spec:find("恢复", 1, true) or spec:find("神圣", 1, true) then
    weights = { INTELLECT = 2, SPIRIT = 2, HEAL = 3, SPELL_POWER = 2, STAMINA = 1 }
  elseif spec:find("防护", 1, true) or spec:find("守护", 1, true) or spec:find("熊", 1, true) then
    weights = { STAMINA = 3, STRENGTH = 2, AGILITY = 2, DEFENSE = 2 }
  end
  local score = 0
  for k, w in pairs(weights) do
    score = score + (tonumber(stats[k]) or 0) * w
  end
  return score
end

local SLOT_ID = {
  HEAD = 1, NECK = 2, SHOULDER = 3, BACK = 15, CHEST = 5, WAIST = 6, LEGS = 7,
  FEET = 8, WRIST = 9, HANDS = 10, FINGER1 = 11, FINGER2 = 12, TRINKET1 = 13,
  TRINKET2 = 14, MAINHAND = 16, OFFHAND = 17,
}

local function equipped(slot)
  local id = SLOT_ID[slot]
  if not id or not GetInventoryItemLink then return nil end
  local link = GetInventoryItemLink("player", id)
  if not link then return { name = nil, score = 0, ilvl = 0 } end
  local name = GetItemInfo and select(1, GetItemInfo(link)) or nil
  local ilvl = GetInventoryItemID and WGA.ResolveItemLevel and WGA.ResolveItemLevel({ item_id = GetInventoryItemID("player", id) }, link) or 0
  return { name = name, score = specScore(statsOf(link)), ilvl = tonumber(ilvl) or 0, link = link }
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
  if q ~= 3 and q ~= 4 then return false end
  if (tonumber(info.req) or 0) > playerLevel() then return false end
  if IsUsableItem then
    local ok, can = pcall(IsUsableItem, info.link or info.id)
    if ok and can == false then return false end
  end
  return true
end

local function upgradeAgainst(info, slot)
  local worn = equipped(slot)
  if worn and worn.name and info.name and worn.name == info.name then
    return nil
  end
  local score = specScore(statsOf(info.link))
  local base = worn and worn.score or 0
  local ilvlGain = (tonumber(info.ilvl) or 0) - (worn and worn.ilvl or 0)
  if score > base or (score == base and ilvlGain > 0) then
    return {
      id = info.id,
      name = info.name,
      link = info.link,
      quality = info.quality,
      slot = slot,
      score = score,
      gain = score - base,
      ilvl = info.ilvl,
      ilvl_gain = ilvlGain,
    }
  end
  return nil
end

local function consider(id, source)
  local info = itemInfo(id)
  if not usable(info) then return nil end
  local inv
  if info.equipLoc and INV_SLOT then
    -- equipLoc 是 INVTYPE_*，下面用目录或客户端部位
  end
  local slot
  if info.equipLoc == "INVTYPE_FINGER" then
    slot = worseSlot("FINGER1", "FINGER2")
  elseif info.equipLoc == "INVTYPE_TRINKET" then
    slot = worseSlot("TRINKET1", "TRINKET2")
  else
    local map = {
      INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER",
      INVTYPE_CLOAK = "BACK", INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "CHEST",
      INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET",
      INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HANDS", INVTYPE_WEAPON = "MAINHAND",
      INVTYPE_2HWEAPON = "MAINHAND", INVTYPE_WEAPONMAINHAND = "MAINHAND",
      INVTYPE_WEAPONOFFHAND = "OFFHAND", INVTYPE_SHIELD = "OFFHAND",
      INVTYPE_HOLDABLE = "OFFHAND", INVTYPE_RANGED = "RELIC", INVTYPE_RANGEDRIGHT = "RELIC",
      INVTYPE_RELIC = "RELIC",
    }
    slot = map[info.equipLoc or ""]
  end
  if not slot then return nil end
  local up = upgradeAgainst(info, slot)
  if up then up.source = source end
  return up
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

local function priceText(id)
  if WGA.EnchantGetPrice then
    local unit = WGA.EnchantGetPrice(id)
    if type(unit) == "number" and unit > 0 then
      if GetCoinTextureString then return GetCoinTextureString(unit) end
      return tostring(unit)
    end
  end
  return "无报价"
end

function WGA.UpgradeAHList()
  local data = WGA.UPGRADE_DATA
  local items = type(data) == "table" and data.items or {}
  local out = {}
  local lvl = playerLevel()
  for _, row in ipairs(items) do
    if (tonumber(row.lvl) or 0) <= lvl then
      if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, row.id)
      end
      local up = consider(row.id, "拍卖行")
      if up then
        up.price = priceText(row.id)
        local unit = WGA.EnchantGetPrice and select(1, WGA.EnchantGetPrice(row.id)) or nil
        up.price_value = tonumber(unit) or 0
        out[#out + 1] = up
      end
    end
  end
  table.sort(out, function(a, b)
    if a.gain ~= b.gain then return a.gain > b.gain end
    local pa = a.price_value > 0 and a.price_value or 1e15
    local pb = b.price_value > 0 and b.price_value or 1e15
    if pa ~= pb then return pa < pb end
    return tostring(a.name) < tostring(b.name)
  end)
  cache.ah = out
  return out
end

function WGA.InitUpgrade()
  if not CreateFrame then return end
  local f = CreateFrame("Frame")
  local itemWait = false
  f:RegisterEvent("PLAYER_LEVEL_UP")
  f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  local function invalidate()
    cache.dungeon = nil
    cache.ah = nil
    cache.at = 0
    if WGA.RefreshUpgradePanel then pcall(WGA.RefreshUpgradePanel) end
  end
  f:SetScript("OnEvent", function(_, event)
    if event == "GET_ITEM_INFO_RECEIVED" then
      if itemWait then return end
      itemWait = true
      local function later()
        itemWait = false
        invalidate()
      end
      if C_Timer and C_Timer.After then C_Timer.After(0.5, later) else later() end
      return
    end
    invalidate()
  end)
end
