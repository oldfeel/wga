WGA = WGA or {}
local Theme, Widgets = WGA.Theme, WGA.Widgets

local panel
local minimizedPanel
local minimized = false
local sharedPosition
local windowStateLoaded = false
local rows = {}
local headers = {}
local bagDirty = true
local dismissed = false
local manualOpen = false
local enteringCombat = false
local elapsed = 0
local bagVersion = 0
local selectedMissingDirty = true
local selectedMissing = {}
local selectedMissingRequests = {}
local selectionWarning = false
local driverWarning = false
local items = {}
local scanInfo = {}
local resources = {}
local previousHealthLow = false
local previousManaLow = false
local resourceUnreadableSince
local resourceUnreadableKey
local resourceWarning = false
local pendingFood
local pendingBuff
local pendingWeapon
local sawFoodBuff = false
local previousAlert
local paintedAlert
local quickButtons = {}
local quickMenu
local quickDisableWarning = false
local minimizedDisableWarning = false

local FOOD_WARN_SECONDS = 30
local FOOD_CONFIRM_SECONDS = 45
local REST_UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local REST_READY_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"
local REST_BUTTON_SIZE, REST_ALERT_SIZE, REST_ICON_INSET = 44, 60, 3
local requestedAlertIcons = {}

local knownConsumables, consumableGroups, consumableLevels = {}, {}, {}
for _, category in ipairs(WGA.ConsumableCategories) do
  local kind = category.key == "food" and "食物"
    or category.key == "weapon" and "武器强化"
    or category.key == "armor" and "护甲片"
    or category.key == "other" and "其他消耗品" or "增益物品"
  for _, item in ipairs(category.items) do
    knownConsumables[item[1]] = kind
    consumableGroups[item[1]] = item[3]
    consumableLevels[item[1]] = item[2]
  end
end
for _, id in ipairs(WGA.RestWeaponConsumables) do knownConsumables[id] = "武器强化" end

local function secret(value)
  if type(value) == "nil" then return false end
  if type(issecretvalue) ~= "function" then return false end
  local ok, result = pcall(issecretvalue, value)
  return not ok or result == true
end

local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d, e, f, g, h, i, j, k, l, m = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c, d, e, f, g, h, i, j, k, l, m
end

local function db()
  WGADB = WGADB or {}
  if type(WGADB.rest_assistant) ~= "table" then WGADB.rest_assistant = {} end
  local cfg = WGADB.rest_assistant
  if cfg.enabled == nil then cfg.enabled = true end
  local n = tonumber(cfg.threshold)
  cfg.threshold = n and math.max(1, math.min(100, math.floor(n))) or 80
  return cfg
end

local function restoreWindowState()
  if windowStateLoaded then return end
  local cfg = db()
  local position = cfg.position
  if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
    and position.x == position.x and position.y == position.y
    and math.abs(position.x) < 100000 and math.abs(position.y) < 100000 then
    sharedPosition = { x = position.x, y = position.y }
  end
  minimized = cfg.minimized == true
  windowStateLoaded = true
end

function WGA.RestAssistantOn()
  return db().enabled == true
end

function WGA.RestAssistantThreshold()
  return db().threshold
end

function WGA.SetRestAssistant(on)
  db().enabled = on and true or false
  dismissed = false
  if not on then manualOpen = false end
  if WGA.RefreshRestAssistant then WGA.RefreshRestAssistant() end
end

function WGA.SetRestAssistantThreshold(value)
  local n = tonumber(value)
  if not n then return db().threshold end
  db().threshold = math.max(1, math.min(100, math.floor(n)))
  dismissed = false
  if WGA.RefreshRestAssistant then WGA.RefreshRestAssistant() end
  return db().threshold
end

local function inCombat()
  if enteringCombat then return true, "player_combat" end
  if type(InCombatLockdown) ~= "function" then return true, "lockdown_unavailable" end
  local ok, locked = pcall(InCombatLockdown)
  if not ok or secret(locked) then return true, "lockdown_unreadable" end
  if locked == true or locked == 1 then return true, "lockdown" end
  if locked ~= false and locked ~= nil then return true, "lockdown_unreadable" end
  local fighting = call(UnitAffectingCombat, "player")
  if not secret(fighting) and (fighting == true or fighting == 1) then return true, "player_combat" end
  return false
end

local function percent(current, maximum, percentFn, ...)
  if not secret(current) and not secret(maximum)
    and type(current) == "number" and type(maximum) == "number" then
    if maximum <= 0 then return nil end
    return current * 100 / maximum
  end
  local fraction = call(percentFn, ...)
  if secret(fraction) or type(fraction) ~= "number" or fraction < 0 or fraction > 1 then return nil end
  return fraction * 100
end

local function resourceStatus(threshold)
  local health, maxHealth = call(UnitHealth, "player"), call(UnitHealthMax, "player")
  local mana, maxMana = call(UnitPower, "player", 0), call(UnitPowerMax, "player", 0)
  local _, class = call(UnitClass, "player")
  local noManaClass = not secret(class) and (class == "WARRIOR" or class == "ROGUE"
    or class == "DEATHKNIGHT" or class == "DEMONHUNTER")
  local hasMana = not noManaClass
    and (secret(maxMana) or type(maxMana) ~= "number" or maxMana > 0)
  local hp = percent(health, maxHealth, UnitHealthPercent, "player")
  local mp = hasMana and percent(mana, maxMana, UnitPowerPercent, "player", 0) or nil
  resources.healthPercent = hp and math.floor(hp) or nil
  resources.manaPercent = mp and math.floor(mp) or nil
  resources.healthReadable = hp ~= nil
  resources.manaReadable = not hasMana or mp ~= nil
  return hp ~= nil and hp < threshold, mp ~= nil and mp < threshold,
    resources.healthReadable, resources.manaReadable, hasMana
end

local function diagnose(status)
  local cfg = db()
  local diagnostics = cfg.diagnostics
  if type(diagnostics) ~= "table" or (diagnostics == cfg.lastProblem and diagnostics.status ~= status) then
    diagnostics = {}
    cfg.diagnostics = diagnostics
  end
  diagnostics.status = status
  diagnostics.scanned = scanInfo.scanned or 0
  diagnostics.consumables = scanInfo.consumables or 0
  diagnostics.uncached = scanInfo.uncached or 0
  diagnostics.foodCandidates = scanInfo.foodCandidates or 0
  diagnostics.buffCandidates = scanInfo.buffCandidates or 0
  diagnostics.unusable = scanInfo.unusable or 0
  diagnostics.food = #items
  diagnostics.healthPercent = resources.healthPercent
  diagnostics.manaPercent = resources.manaPercent
  diagnostics.healthReadable = resources.healthReadable
  diagnostics.manaReadable = resources.manaReadable
  diagnostics.candidates = scanInfo.candidates
  if status == "shown_no_food" or status == "resource_unreadable" or status == "missing_state_driver"
    or status:find("^cannot_rest:") then
    cfg.lastProblem = cfg.diagnostics
  end
end

local function canRest()
  local dead = call(UnitIsDeadOrGhost, "player")
  local mounted = call(IsMounted)
  local taxi = call(UnitOnTaxi, "player")
  if inCombat() then return false, "combat" end
  if secret(dead) or secret(mounted) or secret(taxi) then return false, "state_unreadable" end
  if dead == true then return false, "dead" end
  if mounted == true then return false, "mounted" end
  if taxi == true then return false, "taxi" end
  local speed = call(GetUnitSpeed, "player")
  if secret(speed) then return false, "speed_unreadable" end
  if type(speed) == "number" and speed > 0 then return false, "moving" end
  local casting = call(UnitCastingInfo, "player")
  local channeling = call(UnitChannelInfo, "player")
  if secret(casting) or secret(channeling) then return false, "casting_unreadable" end
  if casting ~= nil or channeling ~= nil then return false, "casting" end
  return true
end

local function spellName(id)
  local name = call(C_Spell and C_Spell.GetSpellName, id)
  if not secret(name) and not name then name = call(GetSpellInfo, id) end
  if secret(name) or type(name) ~= "string" then return nil end
  return name
end

local function characterDB()
  local id = call(UnitGUID, "player")
  if secret(id) or type(id) ~= "string" or id == "" then return nil end
  local cfg = db()
  if type(cfg.characters) ~= "table" then cfg.characters = {} end
  if type(cfg.characters[id]) ~= "table" then cfg.characters[id] = {} end
  return cfg.characters[id]
end

local function playerBuffs()
  local blocked = call(C_Secrets and C_Secrets.ShouldAurasBeSecret)
  if secret(blocked) or blocked == true then return nil end
  local getAura = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
  if type(getAura) ~= "function" then return nil end
  local found = {}
  for i = 1, 255 do
    local ok, aura = pcall(getAura, "player", i, "HELPFUL")
    if not ok or secret(aura) then return nil end
    if not aura then return found end
    if type(aura) ~= "table" then return nil end
    local id, name, expires, instance = aura.spellId, aura.name, aura.expirationTime, aura.auraInstanceID
    if secret(id) or secret(name) then return nil end
    if type(id) ~= "number" or secret(expires) or secret(instance) then return nil end
    found[id] = {
      name = name,
      expires = type(expires) == "number" and expires > 0 and expires or nil,
      instance = instance,
    }
  end
  return nil
end

local function isFoodBuff(id, name, firstName, secondName)
  return id == 19705 or id == 1294007 or name == "进食充分" or name == "進食充分"
    or name == "Well Fed" or (name and firstName and name == firstName)
    or (name and secondName and name == secondName)
end

local function foodBuffs(buffs)
  if not buffs then return nil end
  local firstName, secondName = spellName(19705), spellName(1294007)
  local found = {}
  for id, aura in pairs(buffs) do
    if isFoodBuff(id, aura.name, firstName, secondName) then
      found[id] = aura
    end
  end
  return found
end

local function itemCount(id)
  local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
  local count = call(fn, id, false)
  if secret(count) or type(count) ~= "number" then return nil end
  return count
end

local function beginFoodUse(row)
  if inCombat() or row.kind == "饮料" then return end
  pendingBuff = nil
  pendingFood = nil
  pendingWeapon = nil
  local buffs, count = foodBuffs(playerBuffs()), itemCount(row.itemId)
  if not buffs or not count then return end
  pendingFood = { itemId = row.itemId, count = count, before = buffs, at = GetTime() }
end

local function beginBuffUse(row)
  if inCombat() then return end
  pendingFood = nil
  pendingBuff = nil
  pendingWeapon = nil
  local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
  local name, spellId = call(getSpell, row.itemId)
  local buffs, count = playerBuffs(), itemCount(row.itemId)
  if not buffs or not count then return end
  if secret(name) or type(name) ~= "string" then name = nil end
  if secret(spellId) or type(spellId) ~= "number" then spellId = nil end
  if not name and not spellId then return end
  pendingBuff = { itemId = row.itemId, count = count, before = buffs,
    spellId = spellId, name = name, at = GetTime() }
end

local function auraProof(aura)
  if not aura.instance or not aura.expires then return nil end
  return { instance = aura.instance, expires = aura.expires }
end

local function matchesAuraProof(aura, proof)
  return aura and type(proof) == "table" and aura.instance and aura.expires
    and type(proof.instance) == "number" and type(proof.expires) == "number"
    and aura.instance == proof.instance and math.abs(aura.expires - proof.expires) <= 1
end

local function weaponBuffs()
  if type(GetWeaponEnchantInfo) ~= "function" then return nil end
  local ok, main, mainTime, _, mainId, off, offTime, _, offId = pcall(GetWeaponEnchantInfo)
  if not ok or secret(main) or secret(off) then return nil end
  local result = {}
  for _, weapon in ipairs({ { 16, main, mainTime, mainId }, { 17, off, offTime, offId } }) do
    if weapon[2] == true or weapon[2] == 1 then
      local duration, id = weapon[3], weapon[4]
      if secret(duration) or type(duration) ~= "number" then duration = nil end
      if secret(id) or type(id) ~= "number" or id <= 0 then id = nil end
      result[weapon[1]] = { expires = duration and GetTime() + duration / 1000, id = id }
    elseif weapon[2] ~= false and weapon[2] ~= nil then
      return nil
    end
  end
  return result
end

local function beginWeaponUse(row)
  if inCombat() then return end
  pendingFood, pendingBuff, pendingWeapon = nil, nil, nil
  local weapons, count = weaponBuffs(), itemCount(row.itemId)
  if not weapons or count == nil or type(GetInventoryItemID) ~= "function" then return end
  local equipped = {}
  for _, slot in ipairs({ 16, 17 }) do
    local id = call(GetInventoryItemID, "player", slot)
    if secret(id) then return end
    if type(id) == "number" then equipped[slot] = id end
  end
  pendingWeapon = { itemId = row.itemId, count = count, before = weapons, equipped = equipped, at = GetTime() }
end

local function beginItemUse(row)
  if row.kind == "增益物品" then beginBuffUse(row)
  elseif row.kind == "武器强化" then beginWeaponUse(row)
  elseif row.kind == "食物" or row.kind == "食物和饮料" then beginFoodUse(row) end
end

local function updateWeaponBuffs(weapons)
  if pendingWeapon and GetTime() - pendingWeapon.at > FOOD_CONFIRM_SECONDS then pendingWeapon = nil end
  if not pendingWeapon or not weapons then return end
  local count = itemCount(pendingWeapon.itemId)
  if count == nil or count >= pendingWeapon.count then return end
  local changed, changedCount = nil, 0
  for _, slot in ipairs({ 16, 17 }) do
    local weapon, old = weapons[slot], pendingWeapon.before[slot]
    local equipped = call(GetInventoryItemID, "player", slot)
    if not secret(equipped) and equipped and equipped == pendingWeapon.equipped[slot] and weapon and weapon.id
      and (not old or (old.id and weapon.id ~= old.id)
        or (weapon.expires and old.expires and weapon.expires > old.expires + 1)) then
      changed, changedCount = weapon, changedCount + 1
    end
  end
  if changedCount == 1 then
    local character = characterDB()
    if character then
      if type(character.weaponBuffItems) ~= "table" then character.weaponBuffItems = {} end
      character.weaponBuffItems[changed.id] = pendingWeapon.itemId
      pendingWeapon = nil
    end
  end
end

local function updateTrackedBuffs(buffs, food)
  if not buffs then return {} end
  local now, character = GetTime(), characterDB()
  if pendingBuff and now - pendingBuff.at > FOOD_CONFIRM_SECONDS then pendingBuff = nil end
  if pendingBuff then
    local count = itemCount(pendingBuff.itemId)
    if count and count < pendingBuff.count and character then
      for id, aura in pairs(buffs) do
        local old = pendingBuff.before[id]
        local changed = not old or (aura.instance and old.instance and aura.instance ~= old.instance)
          or (aura.expires and old.expires and aura.expires > old.expires + 1)
        if changed and (id == pendingBuff.spellId or (pendingBuff.name and aura.name == pendingBuff.name)) then
          if type(character.itemBuffs) ~= "table" then character.itemBuffs = {} end
          if type(character.itemBuffProofs) ~= "table" then character.itemBuffProofs = {} end
          local group = consumableGroups[pendingBuff.itemId]
          for oldId, oldItem in pairs(character.itemBuffs) do
            oldItem = tonumber(oldItem)
            if tonumber(oldId) ~= id and (oldItem == pendingBuff.itemId
              or (group and consumableGroups[oldItem] == group)) then
              character.itemBuffs[oldId] = nil
              character.itemBuffProofs[oldId] = nil
            end
          end
          character.itemBuffs[id] = pendingBuff.itemId
          character.itemBuffProofs[id] = auraProof(aura)
          pendingBuff = nil
          break
        end
      end
    end
  end
  local alerts = {}
  local tracked = character and character.itemBuffs
  local proofs = character and character.itemBuffProofs
  local foodActive = food and next(food) ~= nil
  local firstFoodName, secondFoodName
  if foodActive then firstFoodName, secondFoodName = spellName(19705), spellName(1294007) end
  local bagFood
  if foodActive and type(tracked) == "table" and next(tracked) then
    bagFood = {}
    for _, item in ipairs(items) do
      if item.kind == "食物" or item.kind == "食物和饮料" then bagFood[item.id] = true end
    end
  end
  if type(tracked) == "table" then
    for rawId, rawItemId in pairs(tracked) do
      local id, itemId = tonumber(rawId), tonumber(rawItemId)
      if id and itemId then
        local aura = buffs[id]
        local proof = type(proofs) == "table" and proofs[rawId]
        if aura and proof and not matchesAuraProof(aura, proof) then
          tracked[rawId], proofs[rawId] = nil, nil
        else
          local state
          if not aura then state = "missing"
          elseif aura.expires and aura.expires - now <= FOOD_WARN_SECONDS then state = "warn" end
          if state and not (foodActive and (knownConsumables[itemId] == "食物" or bagFood[itemId]
            or isFoodBuff(id, spellName(id), firstFoodName, secondFoodName)))
            and alerts[itemId] ~= "missing" then alerts[itemId] = state end
        end
      end
    end
  end
  return alerts
end

local function updateFoodBuffs(buffs)
  if not buffs then return nil, nil end
  local now = GetTime()
  local character = characterDB()
  if pendingFood and now - pendingFood.at > FOOD_CONFIRM_SECONDS then pendingFood = nil end
  if pendingFood then
    local count = itemCount(pendingFood.itemId)
    if count and count < pendingFood.count then
      local changed, proofs = {}, {}
      for id, aura in pairs(buffs) do
        local old = pendingFood.before[id]
        if not old or (aura.instance and old.instance and aura.instance ~= old.instance)
          or (aura.expires and old.expires and aura.expires > old.expires + 1) then
          changed[id] = true
          proofs[id] = auraProof(aura)
        end
      end
      if next(changed) and character then
        character.lastFood = { itemId = pendingFood.itemId, buffs = changed, proofs = proofs }
        pendingFood = nil
      end
    end
  end
  local last = character and character.lastFood
  local hasBuff, soon = false, false
  for id, aura in pairs(buffs) do
    hasBuff = true
    local isMatching = type(last) == "table" and type(last.buffs) == "table" and last.buffs[id] == true
    if isMatching and type(last.proofs) == "table" then
      isMatching = matchesAuraProof(aura, last.proofs[id])
    end
    if aura.expires and aura.expires - now <= FOOD_WARN_SECONDS then
      soon = true
      if isMatching then return "warn", last.itemId end
    end
  end
  if hasBuff then
    sawFoodBuff = true
    if soon then return "warn", nil end
    return nil, nil
  end
  if sawFoodBuff or (type(last) == "table" and type(last.itemId) == "number") then
    return "missing", type(last) == "table" and last.itemId or nil
  end
end

local function itemStates(buffs, weapons, food)
  local states, activeGroups = {}, {}
  if food and next(food) then activeGroups.fed = true end
  local character = characterDB()
  local function active(itemId, aura, proof)
    if type(itemId) ~= "number" or not matchesAuraProof(aura, proof) then return end
    states[itemId] = "active"
    local group = consumableGroups[itemId]
    if group then activeGroups[group] = true end
  end
  local last = buffs and character and character.lastFood
  if type(last) == "table" and type(last.proofs) == "table" then
    for id, proof in pairs(last.proofs) do active(last.itemId, buffs[tonumber(id)], proof) end
  end
  local tracked, proofs = buffs and character and character.itemBuffs, buffs and character and character.itemBuffProofs
  if type(tracked) == "table" and type(proofs) == "table" then
    for id, itemId in pairs(tracked) do active(tonumber(itemId), buffs[tonumber(id)], proofs[id]) end
  end
  local weaponActive = weapons and next(weapons) ~= nil
  local weaponItems = character and character.weaponBuffItems
  if weaponActive and type(weaponItems) == "table" then
    for _, weapon in pairs(weapons) do
      local itemId = weapon.id and tonumber(weaponItems[weapon.id])
      if itemId then states[itemId] = "active" end
    end
  end
  for _, item in ipairs(items) do
    local group = consumableGroups[item.id]
    if not states[item.id] and group and activeGroups[group] then states[item.id] = "conflict" end
    if not states[item.id] and item.kind == "武器强化" and weaponActive then states[item.id] = "weapon" end
  end
  return states
end

local function itemKind(bag, slot, id, foodName, drinkName, getTip)
  local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
  local name, spellId = call(getSpell, id)
  local spellKind
  if not secret(spellId) and spellId == 433 then spellKind = "食物" end
  if not secret(spellId) and spellId == 430 then spellKind = "饮料" end
  if not secret(name) and type(name) == "string" then
    if foodName and name == foodName then spellKind = "食物" end
    if drinkName and name == drinkName then spellKind = "饮料" end
  end
  local tip = getTip(bag, slot)
  if secret(tip) or type(tip) ~= "table" or secret(tip.lines) or type(tip.lines) ~= "table" then return spellKind end
  local health, mana = false, false
  for _, line in ipairs(tip.lines) do
    local text = type(line) == "table" and line.leftText
    if not secret(text) and type(text) == "string" then
      local lower = text:lower()
      local recovery = (text:find("恢复", 1, true) and text:find("秒", 1, true))
        or (lower:find("restores", 1, true) and lower:find("sec", 1, true))
      if recovery then
        if text:find("生命值", 1, true) or lower:find("health", 1, true) then health = true end
        if text:find("法力值", 1, true) or lower:find("mana", 1, true) then mana = true end
      end
    end
  end
  if health and mana then return "食物和饮料" end
  if health then return spellKind == "饮料" and "食物和饮料" or "食物" end
  if mana then return spellKind == "食物" and "食物和饮料" or "饮料" end
  return spellKind
end

local foodAttributes = {
  { "攻击强度", { "攻击强度", "攻擊強度", "attack power" } },
  { "法术强度", { "法术强度", "法術強度", "spell power", "spell damage" } },
  { "全属性", { "所有属性", "所有屬性", "all stats", "all attributes" } },
  { "力量", { "力量", "strength" } },
  { "敏捷", { "敏捷", "agility" } },
  { "耐力", { "耐力", "stamina" } },
  { "智力", { "智力", "intellect" } },
  { "精神", { "精神", "spirit" } },
  { "暴击", { "暴击", "暴擊", "critical", "crit rating" } },
  { "命中", { "命中", "hit rating" } },
  { "急速", { "急速", "haste" } },
  { "精通", { "精通", "mastery" } },
  { "经验", { "经验", "經驗", "experience" } },
}

local function foodEffects(bag, slot, getTip)
  local tip = getTip(bag, slot)
  if secret(tip) or type(tip) ~= "table" or secret(tip.lines) or type(tip.lines) ~= "table" then
    return "效果未知"
  end
  local effects, seen, hasAttribute = {}, {}, false
  local function add(effect)
    if not seen[effect] then effects[#effects + 1] = effect; seen[effect] = true end
  end
  for _, line in ipairs(tip.lines) do
    local text = type(line) == "table" and line.leftText
    if not secret(text) and type(text) == "string" then
      local lower = text:lower()
      local recovery = lower:find("恢复", 1, true) or lower:find("恢復", 1, true)
        or lower:find("回复", 1, true) or lower:find("回復", 1, true)
        or lower:find("restore", 1, true)
      if recovery then
        if lower:find("生命", 1, true) or lower:find("health", 1, true) then add("回血") end
        if lower:find("法力", 1, true) or lower:find("mana", 1, true) then add("回蓝") end
      end
      local beneficial = lower:find("提高", 1, true) or lower:find("提升", 1, true)
        or lower:find("增加", 1, true) or lower:find("获得", 1, true)
        or lower:find("獲得", 1, true) or lower:find("increas", 1, true)
        or lower:find("improv", 1, true) or lower:find("grant", 1, true)
        or lower:find("gain", 1, true)
      if beneficial then
        for _, attribute in ipairs(foodAttributes) do
          for _, keyword in ipairs(attribute[2]) do
            if lower:find(keyword, 1, true) then
              add(attribute[1])
              hasAttribute = true
              break
            end
          end
        end
      end
    end
  end
  return #effects > 0 and table.concat(effects, "、") or "效果未知", hasAttribute
end

local function isBuffItem(bag, slot, getTip)
  local tip = getTip(bag, slot)
  if secret(tip) or type(tip) ~= "table" or secret(tip.lines) or type(tip.lines) ~= "table" then return false end
  local lines = {}
  for _, line in ipairs(tip.lines) do
    local text = type(line) == "table" and line.leftText
    if not secret(text) and type(text) == "string" then lines[#lines + 1] = text:lower() end
  end
  local text = table.concat(lines, " ")
  local duration = text:find("秒", 1, true) or text:find("分钟", 1, true)
    or text:find("小时", 1, true) or text:find(" sec", 1, true)
    or text:find(" min", 1, true) or text:find(" hour", 1, true)
  local beneficial = text:find("提高", 1, true) or text:find("提升", 1, true)
    or text:find("增加", 1, true) or text:find("获得", 1, true)
    or text:find("increas", 1, true) or text:find("improv", 1, true)
    or text:find("grant", 1, true)
  local attribute = text:find("力量", 1, true) or text:find("敏捷", 1, true)
    or text:find("耐力", 1, true) or text:find("智力", 1, true)
    or text:find("精神", 1, true) or text:find("护甲", 1, true)
    or text:find("防御", 1, true) or text:find("抗性", 1, true)
    or text:find("攻击", 1, true) or text:find("法术", 1, true)
    or text:find("暴击", 1, true) or text:find("命中", 1, true)
    or text:find("速度", 1, true) or text:find("经验", 1, true)
    or text:find("strength", 1, true) or text:find("agility", 1, true)
    or text:find("stamina", 1, true) or text:find("intellect", 1, true)
    or text:find("spirit", 1, true) or text:find("armor", 1, true)
    or text:find("defense", 1, true) or text:find("resistance", 1, true)
    or text:find("attack", 1, true) or text:find("spell", 1, true)
    or text:find("critical", 1, true) or text:find("speed", 1, true)
    or text:find("experience", 1, true)
  return duration and beneficial and attribute and true or false
end

local function isBuffPotion(bag, slot, getTip)
  if isBuffItem(bag, slot, getTip) then return true end
  local tip = getTip(bag, slot)
  if secret(tip) or type(tip) ~= "table" or secret(tip.lines) or type(tip.lines) ~= "table" then return false end
  local lines = {}
  for _, line in ipairs(tip.lines) do
    local text = type(line) == "table" and line.leftText
    if not secret(text) and type(text) == "string" then lines[#lines + 1] = text:lower() end
  end
  local text = table.concat(lines, " ")
  local duration = text:find("秒", 1, true) or text:find("分钟", 1, true)
    or text:find("小时", 1, true) or text:find(" sec", 1, true)
    or text:find(" min", 1, true) or text:find(" hour", 1, true)
  local protection = text:find("免疫", 1, true) or text:find("吸收", 1, true)
    or text:find("隐形", 1, true) or text:find("invisibility", 1, true)
    or text:find("immune", 1, true) or text:find("absorb", 1, true)
  local periodic = (text:find("每", 1, true) and text:find("恢复", 1, true))
    or (text:find("every", 1, true) and text:find("regenerat", 1, true))
  return duration and (protection or periodic) and true or false
end

local function sortItems(a, b)
  if a.level ~= b.level then return a.level > b.level end
  if a.kind ~= b.kind then return a.kind < b.kind end
  return a.name < b.name
end

local function scanItems()
  local found, seen = {}, {}
  local cachedTip, cachedBag, cachedSlot
  local function getTip(bag, slot)
    if bag ~= cachedBag or slot ~= cachedSlot then
      cachedBag, cachedSlot = bag, slot
      cachedTip = call(C_TooltipInfo and C_TooltipInfo.GetBagItem, bag, slot)
    end
    return cachedTip
  end
  local stats = { scanned = 0, consumables = 0, uncached = 0, foodCandidates = 0,
    buffCandidates = 0, unusable = 0, candidates = {} }
  local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getSlot = C_Container and C_Container.GetContainerItemInfo
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local usable = (C_Item and C_Item.IsUsableItem) or IsUsableItem
  local level = call(UnitLevel, "player")
  if secret(level) or type(level) ~= "number" then return found, stats end
  local foodName, drinkName = spellName(433), spellName(430)
  local numBags = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0)
  for bag = 0, numBags do
    local count = call(getSlots, bag)
    if not secret(count) and type(count) == "number" then
      for slot = 1, count do
        local info = call(getSlot, bag, slot)
        if not secret(info) and type(info) == "table" then
          stats.scanned = stats.scanned + 1
          local id = info.itemID
          if not secret(id) and type(id) == "number"
            and not secret(info.isLocked) and not info.isLocked then
            local name, link, _, _, required, _, _, _, _, icon, _, classId, subClassId = call(getInfo, id)
            local diagnostic
            if not secret(classId) and classId == 0 and #stats.candidates < 30 then
              diagnostic = { id = id }
              if not secret(name) and type(name) == "string" then diagnostic.name = name end
              if not secret(subClassId) and type(subClassId) == "number" then diagnostic.subclass = subClassId end
              if not secret(required) and type(required) == "number" then diagnostic.level = required end
              stats.candidates[#stats.candidates + 1] = diagnostic
            end
            if not secret(name) and not name then
              stats.uncached = stats.uncached + 1
              if C_Item and C_Item.RequestLoadItemDataByID then call(C_Item.RequestLoadItemDataByID, id) end
            elseif not secret(name) and type(name) == "string" and not secret(link)
              and not secret(classId) and not secret(subClassId)
              and type(classId) == "number" and type(subClassId) == "number"
              and not secret(required) and type(required) == "number" and required <= level
              and (classId == 0 or knownConsumables[id]) then
              stats.consumables = stats.consumables + 1
              local n = not secret(info.stackCount) and tonumber(info.stackCount) or 1
              local kind
              if subClassId == 5 or subClassId == 0 then
                kind = itemKind(bag, slot, id, foodName, drinkName, getTip)
              end
              if not kind then kind = knownConsumables[id] end
              if classId == 0 and subClassId == 1 then
                if isBuffPotion(bag, slot, getTip) then kind = kind or "增益物品" else kind = nil end
              elseif not kind and classId == 0 and isBuffItem(bag, slot, getTip) then
                kind = "增益物品"
              end
              if kind then
                if diagnostic then diagnostic.kind = kind end
                if kind == "食物" or kind == "饮料" or kind == "食物和饮料" then
                  stats.foodCandidates = stats.foodCandidates + 1
                else
                  stats.buffCandidates = stats.buffCandidates + 1
                end
                local available = usable and call(usable, id)
                if diagnostic and not secret(available) and type(available) == "boolean" then
                  diagnostic.usable = available
                end
                if not usable or (not secret(available) and available == true) then
                  if seen[id] then
                    seen[id].count = seen[id].count + n
                  else
                    local row = { id = id, name = name, link = link, bag = bag, slot = slot, level = required,
                      icon = icon or info.iconFileID, kind = kind, count = n }
                    if kind == "食物" or kind == "饮料" or kind == "食物和饮料" then
                      row.effects, row.hasBuff = foodEffects(bag, slot, getTip)
                      row.hasBuff = row.hasBuff or isBuffItem(bag, slot, getTip)
                    end
                    seen[id] = row
                    found[#found + 1] = row
                  end
                else
                  stats.unusable = stats.unusable + 1
                end
              end
            end
          end
        end
      end
    end
  end
  table.sort(found, sortItems)
  return found, stats
end

local function missingSelections()
  if not selectedMissingDirty then return selectedMissing end
  selectedMissingDirty = false
  selectedMissing = {}
  paintedAlert = nil
  local store = type(WGADB) == "table" and WGADB.consumable_choices
  if store == nil then selectionWarning = false; return selectedMissing end
  local guid = call(UnitGUID, "player")
  local choices
  if not secret(store) and type(store) == "table" and not secret(guid) and type(guid) == "string" and guid ~= "" then
    choices = store[guid]
  end
  if secret(store) or type(store) ~= "table" or secret(guid) or type(guid) ~= "string" or guid == ""
    or secret(choices) or (choices ~= nil and type(choices) ~= "table") then
    selectedMissingDirty = true
    if not selectionWarning then
      print("|cffff6666WGA|r 无法读取角色消耗品配置，缺货物品无法列出")
      selectionWarning = true
    end
    return selectedMissing
  end
  selectionWarning = false
  for rawId, selected in pairs(choices or {}) do
    local id = not secret(rawId) and (type(rawId) == "number" or type(rawId) == "string") and tonumber(rawId) or nil
    if not secret(selected) and selected and id and id > 0 then
      local count = itemCount(id)
      if not count or count ~= count or count <= 0 then
        local name, link, _, _, required, _, _, _, _, icon = call((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
        if secret(name) or type(name) ~= "string" or name == "" then
          name = "物品 #" .. id
          if not selectedMissingRequests[id] and C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
            selectedMissingRequests[id] = true
            call(C_Item.RequestLoadItemDataByID, id)
          end
        end
        if secret(icon) or (type(icon) ~= "number" and type(icon) ~= "string") then
          icon = call(C_Item and C_Item.GetItemIconByID, id)
        end
        if secret(icon) or (type(icon) ~= "number" and type(icon) ~= "string") then
          icon = "Interface\\Icons\\INV_Misc_QuestionMark"
        end
        if secret(required) or type(required) ~= "number" then required = consumableLevels[id] or 0 end
        selectedMissing[#selectedMissing + 1] = {
          id = id, name = name, link = not secret(link) and link or nil,
          level = required, icon = icon, kind = knownConsumables[id] or "消耗品",
          count = 0, unavailable = count == 0 and "missing" or "unknown",
        }
      end
    end
  end
  return selectedMissing
end

function WGA.ConsumableSelectionChanged()
  selectedMissingDirty = true
  if panel and panel:IsShown() and WGA.RefreshRestAssistant then WGA.RefreshRestAssistant() end
end

local function quickItems(kind)
  local found = {}
  for _, item in ipairs(items) do
    if item.kind == kind or item.kind == "食物和饮料" then found[#found + 1] = item end
  end
  return found
end

local function quickSelection(kind, candidates)
  local character = characterDB()
  local saved = character and character.quickItems
  local selected = type(saved) == "table" and saved[kind]
  for _, item in ipairs(candidates) do
    if item.id == selected then return item end
  end
  return candidates[1]
end

local function refreshQuickButton(button)
  local item = quickSelection(button.kind, quickItems(button.kind))
  local id = item and item.id or nil
  if button.itemId ~= id then
    button:SetAttribute("*type1", id and "item" or nil)
    button:SetAttribute("*item1", id and ("item:" .. id) or nil)
    button.itemId = id
  end
  button.icon:SetTexture(item and item.icon or nil)
  button.count:SetText(item and tostring(item.count) or "")
  button.label:SetText(item and "" or button.kind)
  button.bagVersion = bagVersion
end

local function showQuickMenu(button)
  if inCombat() then
    print("|cffff6666WGA|r 战斗中不能更换吃喝物品")
    return
  end
  if quickMenu and quickMenu:IsShown() and quickMenu.owner == button then
    quickMenu:Hide()
    return
  end
  if not quickMenu then
    quickMenu = Widgets:Panel(UIParent, "WGARestQuickMenu")
    quickMenu:SetSize(250, 250)
    quickMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    quickMenu:SetClampedToScreen(true)
    quickMenu.title = Widgets:Text(quickMenu, "body", "", "text")
    quickMenu.title:SetPoint("TOPLEFT", 10, -10)
    quickMenu.empty = Widgets:Text(quickMenu, "small", "背包中没有可用物品", "muted")
    quickMenu.empty:SetPoint("TOPLEFT", 12, -42)
    quickMenu.close = Widgets:CloseButton(quickMenu, 22)
    quickMenu.close:SetPoint("TOPRIGHT", -5, -5)
    quickMenu.close:SetScript("OnClick", function() quickMenu:Hide() end)
    quickMenu.scroll = CreateFrame("ScrollFrame", nil, quickMenu)
    quickMenu.scroll:SetPoint("TOPLEFT", 8, -35)
    quickMenu.scroll:SetPoint("BOTTOMRIGHT", -8, 8)
    quickMenu.child = CreateFrame("Frame", nil, quickMenu.scroll)
    quickMenu.child:SetSize(234, 1)
    quickMenu.scroll:SetScrollChild(quickMenu.child)
    quickMenu.scroll:EnableMouseWheel(true)
    quickMenu.scroll:SetScript("OnMouseWheel", function(self, delta)
      local maxScroll = math.max(0, quickMenu.child:GetHeight() - self:GetHeight())
      self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 36)))
    end)
    quickMenu.rows = {}
  end
  quickMenu.owner = button
  local x, y = button:GetCenter()
  local ux, uy = UIParent:GetCenter()
  if not x or not y or not ux or not uy then
    print("|cffff6666WGA|r 无法读取吃喝按钮位置，请稍后重试")
    return
  end
  local scale = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
  quickMenu:ClearAllPoints()
  quickMenu:SetPoint("BOTTOMLEFT", UIParent, "CENTER", x * scale - ux - 22, y * scale - uy + 26)
  quickMenu.title:SetText("选择" .. button.kind .. "（按等级排序）")
  for _, row in ipairs(quickMenu.rows) do row:Hide() end
  local candidates = quickItems(button.kind)
  if #candidates == 0 then quickMenu.empty:Show() else quickMenu.empty:Hide() end
  for index, item in ipairs(candidates) do
    local row = quickMenu.rows[index]
    if not row then
      row = Widgets:Button(quickMenu.child, "", 230, 32)
      row.label:ClearAllPoints()
      row.label:SetPoint("LEFT", 34, 0)
      row.label:SetPoint("RIGHT", -5, 0)
      row.label:SetJustifyH("LEFT")
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(24, 24)
      row.icon:SetPoint("LEFT", 5, 0)
      row:SetScript("OnClick", function(self)
        if inCombat() then
          print("|cffff6666WGA|r 战斗中不能更换吃喝物品")
          return
        end
        local character = characterDB()
        if not character then
          print("|cffff6666WGA|r 无法保存吃喝物品，请稍后重试")
          return
        end
        if type(character.quickItems) ~= "table" then character.quickItems = {} end
        character.quickItems[quickMenu.owner.kind] = self.itemId
        refreshQuickButton(quickMenu.owner)
        quickMenu:Hide()
      end)
      quickMenu.rows[index] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 34)
    row.itemId = item.id
    row.icon:SetTexture(item.icon)
    row.label:SetText(string.format("%s  ×%d", item.name, item.count))
    row:SetSelected(item.id == button.itemId)
    row:Show()
  end
  quickMenu.child:SetHeight(math.max(1, #candidates * 34))
  quickMenu.scroll:SetVerticalScroll(0)
  quickMenu:Show()
end

local function createQuickButton(kind)
  local name = kind == "食物" and "WGARestFoodButton" or "WGARestDrinkButton"
  local button = CreateFrame("Button", name, UIParent, "BackdropTemplate,SecureActionButtonTemplate")
  button.kind = kind
  button:SetSize(44, 44)
  button:SetFrameStrata("HIGH")
  button:SetClampedToScreen(true)
  button:SetMovable(true)
  button:EnableMouse(true)
  button:RegisterForDrag("LeftButton")
  button:RegisterForClicks("AnyUp")
  button:SetAttribute("useOnKeyDown", false)
  button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  Theme:RegisterPaper(button, "button")
  local positions = db().quickPositions
  local position = type(positions) == "table" and positions[kind]
  if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
    and position.x == position.x and position.y == position.y
    and math.abs(position.x) < 100000 and math.abs(position.y) < 100000 then
    button:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
  else
    button:SetPoint("CENTER", UIParent, "CENTER", kind == "食物" and 200 or 250, -100)
  end
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetPoint("TOPLEFT", 3, -3)
  button.icon:SetPoint("BOTTOMRIGHT", -3, 3)
  button.label = Widgets:Text(button, "small", "", "text")
  button.label:SetPoint("CENTER")
  button.count = Widgets:Text(button, "small", "", "text")
  button.count:SetPoint("BOTTOMRIGHT", -3, 3)
  button:SetScript("OnDragStart", function(self)
    if not inCombat() then self:StartMoving() end
  end)
  button:SetScript("OnDragStop", function(self)
    if inCombat() then return end
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not x or not y or not ux or not uy then
      print("|cffff6666WGA|r 无法读取吃喝按钮位置，请稍后重试")
      return
    end
    local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local cfg = db()
    if type(cfg.quickPositions) ~= "table" then cfg.quickPositions = {} end
    cfg.quickPositions[self.kind] = { x = x * scale - ux, y = y * scale - uy }
  end)
  button:SetScript("PreClick", function(self, mouseButton)
    if mouseButton == "LeftButton" and self.itemId then beginFoodUse(self) end
  end)
  button:HookScript("OnClick", function(self, mouseButton)
    if mouseButton == "RightButton" then showQuickMenu(self) end
  end)
  button:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.itemId then GameTooltip:SetItemByID(self.itemId)
    else GameTooltip:SetText("背包中没有可用的" .. self.kind) end
    GameTooltip:AddLine("左键使用；右键选择；拖动移动（脱战）", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  quickButtons[kind] = button
  return button
end

local function updateQuickButtons(enabled, fighting, hasMana)
  if fighting then
    if not enabled and not quickDisableWarning
      and ((quickButtons["食物"] and quickButtons["食物"]:IsShown())
        or (quickButtons["饮料"] and quickButtons["饮料"]:IsShown())) then
      quickDisableWarning = true
      print("|cffffcc00WGA|r 吃喝按钮将在战斗结束后隐藏")
    end
    return
  end
  quickDisableWarning = false
  for _, kind in ipairs({ "食物", "饮料" }) do
    local button = quickButtons[kind]
    if enabled and (kind ~= "饮料" or hasMana) then
      if not button then button = createQuickButton(kind) end
      if button.bagVersion ~= bagVersion then refreshQuickButton(button) end
      if button.itemId then
        if not button:IsShown() then button:Show() end
      else
        if button:IsShown() then button:Hide() end
        if quickMenu and quickMenu.owner == button and quickMenu:IsShown() then quickMenu:Hide() end
      end
    elseif button and button:IsShown() then
      button:Hide()
    end
  end
  if quickMenu and (not enabled or (quickMenu.owner.kind == "饮料" and not hasMana)) then quickMenu:Hide() end
end

local function makeRow(index)
  local row = rows[index]
  if row then return row end
  row = CreateFrame("Button", nil, panel.child, "SecureActionButtonTemplate")
  row:SetSize(328, 40)
  row:RegisterForClicks("AnyUp")
  row:SetAttribute("useOnKeyDown", false)
  row.background = row:CreateTexture(nil, "BACKGROUND")
  row.background:SetAllPoints()
  Theme:SetColorTexture(row.background, "row")
  local divider = row:CreateTexture(nil, "BORDER")
  divider:SetPoint("BOTTOMLEFT")
  divider:SetPoint("BOTTOMRIGHT")
  divider:SetHeight(1)
  Theme:SetColorTexture(divider, "border")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(24, 24)
  row.icon:SetPoint("LEFT", 4, 0)
  row.glow = row:CreateTexture(nil, "OVERLAY")
  row.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  row.glow:SetBlendMode("ADD")
  row.glow:SetSize(44, 44)
  row.glow:SetPoint("CENTER", row.icon, "CENTER")
  row.glow:Hide()
  row.label = Widgets:Text(row, "body", "", "text")
  row.label:SetPoint("TOPLEFT", 50, -3)
  row.label:SetPoint("TOPRIGHT", -80, -3)
  row.label:SetHeight(16)
  row.label:SetJustifyH("LEFT")
  row.label:SetWordWrap(false)
  row.effect = Widgets:Text(row, "small", "", "muted")
  row.effect:SetPoint("TOPLEFT", 50, -20)
  row.effect:SetPoint("TOPRIGHT", -4, -20)
  row.effect:SetHeight(14)
  row.effect:SetJustifyH("LEFT")
  row.effect:SetWordWrap(false)
  row.state = Widgets:Text(row, "small", "", "muted")
  row.state:SetPoint("TOPRIGHT", -4, -3)
  row.state:SetWidth(74)
  row.state:SetJustifyH("RIGHT")
  row.state:SetWordWrap(false)
  row:SetScript("PreClick", function(self, button)
    if button == "LeftButton" and not self.unavailable then beginItemUse(self) end
  end)
  row:SetScript("OnEnter", function(self)
    Theme:SetColorTexture(self.background, "rowHover")
    if GameTooltip and self.itemId then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.itemId)
      if self.unavailable == "missing" then
        GameTooltip:AddLine("背包缺货，暂不检测此物品", 1, 0.75, 0.2, true)
      elseif self.unavailable == "unknown" then
        GameTooltip:AddLine("无法读取背包数量，暂不检测此物品", 1, 0.75, 0.2, true)
      elseif self.itemState == "conflict" then
        GameTooltip:AddLine("可能覆盖当前同类增益，请确认效果", 1, 0.75, 0.2, true)
      elseif self.itemState == "active" then
        GameTooltip:AddLine("已确认此物品的增益正在生效", 0.3, 0.8, 0.45, true)
      elseif self.itemState == "weapon" then
        GameTooltip:AddLine("武器已有临时强化，无法确认是否由此物品提供", 1, 0.75, 0.2, true)
      end
      GameTooltip:Show()
    end
  end)
  row:SetScript("OnLeave", function(self)
    Theme:SetColorTexture(self.background, "row")
    if GameTooltip then GameTooltip:Hide() end
  end)
  rows[index] = row
  return row
end

local function paintItems(items, highlights, states)
  for _, row in ipairs(rows) do row:Hide() end
  for _, header in ipairs(headers) do header:Hide() end
  local y, group, lastLevel, firstHighlight = 0, 0, nil, nil
  for i, item in ipairs(items) do
    if item.level ~= lastLevel then
      lastLevel = item.level
      group = group + 1
      local header = headers[group]
      if not header then
        header = Widgets:Text(panel.child, "small", "", "muted")
        headers[group] = header
      end
      header:ClearAllPoints()
      header:SetPoint("TOPLEFT", 4, -y)
      header:SetText(item.level > 0 and (item.level .. "级可用") or "无等级要求")
      header:Show()
      y = y + 22
    end
    local row = makeRow(i)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    row.itemId = item.id
    row.kind = item.kind
    row.unavailable = item.unavailable
    row.icon:SetTexture(item.icon)
    row.label:SetText(item.unavailable == "unknown" and (item.name .. "  ×?")
      or string.format("%s  ×%d", item.name, item.count))
    row.effect:SetText(item.effects and (item.kind .. " · " .. item.effects) or item.kind)
    local alert = highlights[item.id]
    local state = states[item.id]
    row.itemState = state
    local stateText, stateColor
    if item.unavailable == "missing" then stateText, stateColor = "缺货", "muted"
    elseif item.unavailable == "unknown" then stateText, stateColor = "数量未知", "warning"
    elseif alert == "warn" then stateText, stateColor = "即将到期", "warning"
    elseif state == "active" then stateText, stateColor = "生效中", "success"
    elseif state == "conflict" then stateText, stateColor = "可能覆盖", "warning"
    elseif state == "weapon" then stateText, stateColor = "武器已强化", "warning"
    elseif alert == "missing" then stateText, stateColor = "已失效", "danger"
    else stateText, stateColor = "", "muted" end
    row.state:SetText(stateText)
    Theme:ApplyText(row.state, stateColor)
    row.label:ClearAllPoints()
    row.label:SetPoint("TOPLEFT", 50, -3)
    row.label:SetPoint("TOPRIGHT", stateText == "" and -4 or -80, -3)
    if alert then
      if not firstHighlight then firstHighlight = y end
      row.icon:SetSize(40, 40)
      row.glow:SetSize(74, 74)
      if alert == "warn" then row.glow:SetVertexColor(1, 0.82, 0.15)
      else row.glow:SetVertexColor(1, 0.18, 0.12) end
      row.glow:Show()
    else
      row.icon:SetSize(24, 24)
      row.glow:Hide()
    end
    row:SetAttribute("*type1", not item.unavailable and "item" or nil)
    row:SetAttribute("*item1", not item.unavailable and ("item:" .. item.id) or nil)
    row:Show()
    y = y + 46
  end
  panel.child:SetHeight(math.max(y, 1))
  local maxScroll = math.max(0, y - panel.scroll:GetHeight())
  panel.scroll:SetVerticalScroll(firstHighlight and math.min(maxScroll, math.max(0, firstHighlight - 22)) or 0)
end

local function addEnabledCheck(parent)
  local check = Widgets:Check(parent, "启用消耗品")
  check:SetPoint("TOPLEFT", 8, -44)
  check:SetChecked(WGA.RestAssistantOn())
  check:SetOnClick(function(self)
    WGA.SetRestAssistant(self:GetChecked() and true or false)
    if WGA.RefreshSettingsPanel then WGA.RefreshSettingsPanel() end
    if not WGA.RestAssistantOn() then
      print("|cffffcc00WGA|r 消耗品已停用，可在设置-通用-消耗品重新启用")
    end
  end)
  local hint = Widgets:Text(parent, "small", "可在 设置-通用-消耗品 重新打开", "muted")
  hint:SetPoint("TOPLEFT", 14, -77)
  return check
end

local function addHeader(parent, text)
  local header = Widgets:Panel(parent)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(40)
  local title = Widgets:Text(header, "heading", text, "text")
  title:SetPoint("LEFT", 14, 0)
  return header
end

local function rememberPosition(frame)
  local x, y = frame:GetCenter()
  local ux, uy = UIParent:GetCenter()
  if not x or not y or not ux or not uy then
    print("|cffff6666WGA|r 无法读取消耗品窗口位置，请稍后重试")
    return false
  end
  local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
  sharedPosition = { x = x * scale - ux, y = y * scale - uy }
  db().position = { x = sharedPosition.x, y = sharedPosition.y }
  return true
end

local function applyPosition(frame)
  if not sharedPosition then return end
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", sharedPosition.x, sharedPosition.y)
end

local function applyPanelPosition(frame)
  if not sharedPosition then return end
  local x, y = frame:GetCenter()
  local bx, by = frame.minimize:GetCenter()
  if not x or not y or not bx or not by then
    print("|cffff6666WGA|r 无法读取消耗品窗口位置，请稍后重试")
    return
  end
  local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER",
    sharedPosition.x - (bx - x) * scale, sharedPosition.y - (by - y) * scale)
end

local function alertItemIcon(id)
  local function valid(icon)
    return not secret(icon) and (type(icon) == "number" or (type(icon) == "string" and icon ~= ""))
  end
  for _, item in ipairs(items) do
    if item.id == id and valid(item.icon) then return item.icon end
  end
  local icon = call(C_Item and C_Item.GetItemIconByID, id)
  if not valid(icon) then icon = call(GetItemIcon, id) end
  if not valid(icon) then
    local _, _, _, _, _, _, _, _, _, infoIcon = call((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
    icon = infoIcon
  end
  if valid(icon) then return icon end
  if not requestedAlertIcons[id] and C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
    requestedAlertIcons[id] = true
    call(C_Item.RequestLoadItemDataByID, id)
  end
end

local function refreshMinimizedIcon(buffs, highlights, unknownCount)
  if not minimizedPanel then return end
  local icon, description, alert, itemId = REST_UNKNOWN_ICON, "当前无法读取增益状态", nil, nil
  if buffs then
    local missingId, warningId
    for id, state in pairs(highlights) do
      if state == "missing" and (not missingId or id < missingId) then missingId = id end
      if state == "warn" and (not warningId or id < warningId) then warningId = id end
    end
    if missingId then
      alert = "missing"
      itemId = missingId
      icon = alertItemIcon(missingId)
      description = "有增益已消失"
    elseif warningId then
      alert = "warn"
      itemId = warningId
      icon = alertItemIcon(warningId)
      description = "有增益即将消失"
    elseif unknownCount then
      description = "无法确认部分提醒物品的背包数量"
    else
      icon, description = REST_READY_ICON, "背包中没有需要提醒的消耗品；未识别的效果不在检测范围内"
    end
  end
  minimizedPanel.icon:SetTexture(icon or REST_UNKNOWN_ICON)
  minimizedPanel.description = description
  if minimizedPanel.itemId ~= itemId then
    minimizedPanel.itemId = itemId
    minimizedPanel:SetAttribute("*type2", itemId and "item" or nil)
    minimizedPanel:SetAttribute("*item2", itemId and ("item:" .. itemId) or nil)
  end
  minimizedPanel.kind = itemId and knownConsumables[itemId] or nil
  if itemId then
    for _, item in ipairs(items) do
      if item.id == itemId then minimizedPanel.kind = item.kind; break end
    end
  end
  if minimizedPanel.alert ~= alert then
    minimizedPanel.alert = alert
    local size = alert and REST_ALERT_SIZE or REST_BUTTON_SIZE
    minimizedPanel:SetSize(size, size)
    minimizedPanel.glow:SetSize((size - REST_ICON_INSET * 2) * 1.85, (size - REST_ICON_INSET * 2) * 1.85)
    if alert then
      if alert == "warn" then minimizedPanel.glow:SetVertexColor(1, 0.82, 0.15)
      else minimizedPanel.glow:SetVertexColor(1, 0.18, 0.12) end
      minimizedPanel.glow:Show()
    else
      minimizedPanel.glow:Hide()
    end
  end
end

local function showMinimizedItemTooltip(id)
  local link
  for _, item in ipairs(items) do
    if item.id == id then
      link = item.link
      local info = call(C_Container and C_Container.GetContainerItemInfo, item.bag, item.slot)
      if not secret(info) and type(info) == "table" and not secret(info.itemID) and info.itemID == id
        and type(GameTooltip.SetBagItem) == "function" then
        local ok = pcall(GameTooltip.SetBagItem, GameTooltip, item.bag, item.slot)
        if ok then return true end
      end
      break
    end
  end
  if type(GameTooltip.SetHyperlink) == "function" then
    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link or ("item:" .. id))
    if ok then return true end
  end
  if type(GameTooltip.SetItemByID) == "function" then
    local ok = pcall(GameTooltip.SetItemByID, GameTooltip, id)
    if ok then return true end
  end
  GameTooltip:SetText("物品 #" .. id .. " 的详情暂时不可用")
  return false
end

local function createMinimizedPanel()
  if minimizedPanel then return end
  minimizedPanel = CreateFrame("Button", "WGARestAssistantMinimized", UIParent, "BackdropTemplate,SecureActionButtonTemplate")
  minimizedPanel:SetSize(REST_BUTTON_SIZE, REST_BUTTON_SIZE)
  minimizedPanel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  Theme:RegisterPaper(minimizedPanel, "button")
  minimizedPanel:SetPoint("CENTER", UIParent, "CENTER", 250, 0)
  minimizedPanel:SetFrameStrata("FULLSCREEN_DIALOG")
  minimizedPanel:SetClampedToScreen(true)
  minimizedPanel:SetMovable(true)
  minimizedPanel:EnableMouse(true)
  minimizedPanel:RegisterForDrag("LeftButton")
  minimizedPanel:RegisterForClicks("AnyUp")
  minimizedPanel:SetAttribute("useOnKeyDown", false)
  local icon = minimizedPanel:CreateTexture(nil, "ARTWORK")
  minimizedPanel.icon = icon
  icon:SetPoint("TOPLEFT", REST_ICON_INSET, -REST_ICON_INSET)
  icon:SetPoint("BOTTOMRIGHT", -REST_ICON_INSET, REST_ICON_INSET)
  icon:SetTexture(REST_UNKNOWN_ICON)
  minimizedPanel.description = "增益状态尚未读取"
  icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  minimizedPanel.glow = minimizedPanel:CreateTexture(nil, "OVERLAY")
  minimizedPanel.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  minimizedPanel.glow:SetBlendMode("ADD")
  minimizedPanel.glow:SetPoint("CENTER", icon, "CENTER")
  minimizedPanel.glow:Hide()
  minimizedPanel:SetScript("OnDragStart", function(self) if not inCombat() then self:StartMoving() end end)
  minimizedPanel:SetScript("OnDragStop", function(self)
    if inCombat() then return end
    self:StopMovingOrSizing()
    rememberPosition(self)
  end)
  minimizedPanel:SetScript("PreClick", function(self, button)
    if button == "RightButton" and self.itemId then beginItemUse(self) end
  end)
  minimizedPanel:HookScript("OnClick", function(_, button)
    if button == "LeftButton" then WGA.ShowRestAssistant() end
  end)
  minimizedPanel:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.itemId then
      showMinimizedItemTooltip(self.itemId)
      GameTooltip:AddLine(self.description, 1, 0.82, 0.15, true)
      if itemCount(self.itemId) == 0 then GameTooltip:AddLine("背包中没有此物品", 1, 0.35, 0.25, true) end
      GameTooltip:AddLine("右键使用此物品", 1, 1, 1, true)
    else
      GameTooltip:SetText("消耗品：" .. self.description)
      GameTooltip:AddLine("当前没有可直接使用的物品", 1, 1, 1, true)
    end
    GameTooltip:AddLine("左键显示列表；拖动移动（脱战）", 1, 1, 1, true)
    if inCombat() then GameTooltip:AddLine("战斗中显示进战前的状态，列表将在脱战后可用", 1, 0.82, 0.15, true) end
    if not WGA.RestAssistantOn() then GameTooltip:AddLine("消耗品已关闭，战斗结束后隐藏", 1, 0.35, 0.25, true) end
    GameTooltip:Show()
  end)
  minimizedPanel:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  minimizedPanel:Hide()
end

local function createPanel()
  panel = CreateFrame("Frame", "WGARestAssistant", UIParent, "BackdropTemplate,SecureHandlerStateTemplate")
  panel:SetSize(360, 380)
  panel:SetPoint("CENTER", UIParent, "CENTER", 250, 0)
  panel:SetFrameStrata("FULLSCREEN_DIALOG")
  panel:SetClampedToScreen(true)
  panel:SetMovable(true)
  panel:EnableMouse(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  Theme:RegisterPaper(panel, "background")
  panel:SetScript("OnDragStart", function(self) if not inCombat() then self:StartMoving() end end)
  panel:SetScript("OnDragStop", function(self)
    if not inCombat() then
      self:StopMovingOrSizing()
      rememberPosition(self.minimize)
    end
  end)
  panel:SetScript("OnShow", function(self)
    if not inCombat() then applyPanelPosition(self) end
  end)
  panel.header = addHeader(panel, "消耗品 · 点击物品使用")
  panel.status = Widgets:Text(panel, "small", "", "muted")
  panel.status:SetPoint("TOPLEFT", 14, -98)
  panel.status:SetPoint("TOPRIGHT", -14, -98)
  panel.status:SetJustifyH("LEFT")
  panel.close = Widgets:CloseButton(panel.header, 24)
  panel.close:SetPoint("RIGHT", -8, 0)
  panel.close:SetScript("OnClick", function()
    dismissed = true
    manualOpen = false
    panel:Hide()
  end)
  panel.minimize = Widgets:Button(panel.header, "-", 24, 24)
  panel.minimize:SetPoint("RIGHT", panel.close, "LEFT", -6, 0)
  panel.minimize:SetScript("OnClick", function()
    if inCombat() then return end
    if not rememberPosition(panel.minimize) then return end
    createMinimizedPanel()
    applyPosition(minimizedPanel)
    minimized = true
    db().minimized = true
    panel:Hide()
    minimizedPanel:Show()
    WGA.RefreshRestAssistant()
  end)
  panel.enabledCheck = addEnabledCheck(panel)
  panel.scroll = CreateFrame("ScrollFrame", nil, panel)
  panel.scroll:SetPoint("TOPLEFT", 12, -118)
  panel.scroll:SetPoint("BOTTOMRIGHT", -12, 12)
  panel.child = CreateFrame("Frame", nil, panel.scroll)
  panel.child:SetSize(330, 1)
  panel.scroll:SetScrollChild(panel.child)
  panel.scroll:EnableMouseWheel(true)
  panel.scroll:SetScript("OnMouseWheel", function(self, delta)
    local maxScroll = math.max(0, panel.child:GetHeight() - self:GetHeight())
    self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 40)))
  end)
  panel:SetAttribute("_onstate-combat", [[
    if newstate == "combat" then self:Hide() end
  ]])
  RegisterStateDriver(panel, "combat", "[combat] combat; peace")
  panel:Hide()
end

function WGA.ShowRestAssistant()
  restoreWindowState()
  if not WGA.RestAssistantOn() then
    print("|cffff6666WGA|r 请先启用消耗品")
    return
  end
  local fighting, reason = inCombat()
  if fighting then
    db().lastManualProblem = reason
    if reason == "lockdown" or reason == "player_combat" then
      print("|cffff6666WGA|r 战斗中不能打开消耗品窗口")
    else
      print("|cffff6666WGA|r 无法读取战斗状态，消耗品窗口无法安全打开")
    end
    return
  end
  if minimized then
    createMinimizedPanel()
    if not minimizedPanel:IsShown() then applyPosition(minimizedPanel) end
    if not rememberPosition(minimizedPanel) then return end
  end
  db().lastManualProblem = nil
  manualOpen = true
  dismissed = false
  minimized = false
  db().minimized = false
  if minimizedPanel then minimizedPanel:Hide() end
  WGA.RefreshRestAssistant()
end

function WGA.RefreshRestAssistant()
  restoreWindowState()
  local fighting = inCombat()
  local enabled = WGA.RestAssistantOn()
  if panel and not fighting then panel.enabledCheck:SetChecked(enabled) end
  if not enabled then
    updateQuickButtons(false, fighting, false)
    if panel and not fighting then panel:Hide() end
    if minimizedPanel then
      if not fighting then
        minimizedPanel:Hide()
      elseif minimizedPanel:IsShown() and not minimizedDisableWarning then
        minimizedDisableWarning = true
        print("|cffffcc00WGA|r 消耗品提示按钮将在战斗结束后隐藏，右键使用仍然有效")
      end
    end
    resourceUnreadableSince, resourceUnreadableKey, resourceWarning = nil, nil, false
    diagnose("disabled")
    return
  end
  minimizedDisableWarning = false
  if minimized and not fighting then
    createMinimizedPanel()
    if not minimizedPanel:IsShown() then
      applyPosition(minimizedPanel)
      minimizedPanel:Show()
    end
  end
  if fighting then
    resourceUnreadableSince = nil
    diagnose("combat")
    return
  end
  if bagDirty then
    items, scanInfo = scanItems()
    bagVersion = bagVersion + 1
    selectedMissingDirty = true
    bagDirty = false
    paintedAlert = nil
    if quickMenu then quickMenu:Hide() end
  end
  local buffs = playerBuffs()
  local weapons = pendingWeapon and weaponBuffs() or nil
  updateWeaponBuffs(weapons)
  local food = foodBuffs(buffs)
  local foodAlert, foodId = updateFoodBuffs(food)
  local highlights = updateTrackedBuffs(buffs, food)
  if foodAlert and foodId and highlights[foodId] ~= "missing" then highlights[foodId] = foodAlert end
  local unknownCount = false
  for itemId in pairs(highlights) do
    local count = itemCount(itemId)
    if not count or count ~= count or count < 0 then unknownCount = true end
    if not count or not (count > 0) then highlights[itemId] = nil end
  end
  if not foodId or not highlights[foodId] then foodAlert, foodId = nil, nil end
  refreshMinimizedIcon(buffs, highlights, unknownCount)
  local keys = {}
  for itemId, state in pairs(highlights) do keys[#keys + 1] = tostring(itemId) .. ":" .. state end
  table.sort(keys)
  local alertKey = (foodAlert or "") .. ":" .. tostring(foodId or "") .. ":" .. table.concat(keys, ",")
  local hasAlert = foodAlert ~= nil or next(highlights) ~= nil
  if alertKey ~= previousAlert then
    dismissed = false
    previousAlert = alertKey
  end
  local healthLow, manaLow, healthReadable, manaReadable, hasMana = resourceStatus(WGA.RestAssistantThreshold())
  updateQuickButtons(true, false, hasMana)
  if healthReadable and manaReadable then
    resourceUnreadableSince, resourceUnreadableKey, resourceWarning = nil, nil, false
  else
    local now = GetTime()
    local unreadable = not healthReadable and (not manaReadable and "血量和法力" or "血量") or "法力"
    if resourceUnreadableKey ~= unreadable then
      resourceUnreadableKey, resourceUnreadableSince, resourceWarning = unreadable, now, false
    elseif not resourceUnreadableSince then
      resourceUnreadableSince = now
    end
    if not resourceWarning and now - resourceUnreadableSince >= 3 then
      resourceWarning = true
      print("|cffffcc00WGA|r 无法读取" .. unreadable .. "，无法按对应阈值自动显示消耗品；请在设置中手动打开")
    end
  end
  if (healthLow and not previousHealthLow) or (manaLow and not previousManaLow) then dismissed = false end
  previousHealthLow, previousManaLow = healthLow, manaLow
  if minimized then
    diagnose("minimized")
    return
  end
  local needed = manualOpen or healthLow or manaLow or hasAlert
  if not needed then dismissed = false end
  local restAllowed, restReason = canRest()
  if not needed or dismissed or (not manualOpen and not restAllowed) then
    if panel then panel:Hide() end
    if not healthReadable or not manaReadable then diagnose("resource_unreadable")
    elseif not needed then diagnose("not_needed")
    elseif dismissed then diagnose("dismissed")
    else diagnose("cannot_rest:" .. tostring(restReason)) end
    return
  end
  if not panel then
    if type(RegisterStateDriver) ~= "function" then
      if not driverWarning then
        driverWarning = true
        if WGA.ReportDebug then WGA.ReportDebug("缺少安全状态驱动，消耗品窗口无法显示", "RestAssistant") end
        print("|cffff6666WGA|r 当前客户端缺少安全状态驱动，无法显示消耗品窗口")
      end
      diagnose("missing_state_driver")
      return
    end
    createPanel()
  end
  if not weapons then weapons = weaponBuffs() end
  local states = itemStates(buffs, weapons, food)
  local missing = missingSelections()
  local stateKeys = {}
  for itemId, state in pairs(states) do stateKeys[#stateKeys + 1] = tostring(itemId) .. ":" .. state end
  table.sort(stateKeys)
  local paintKey = alertKey .. ":" .. tostring(hasMana) .. ":" .. table.concat(stateKeys, ",")
  if paintedAlert ~= paintKey then
    local visibleItems = {}
    panel.presentItems = {}
    for _, item in ipairs(items) do
      local foodOrDrink = item.kind == "食物" or item.kind == "饮料" or item.kind == "食物和饮料"
      if (hasMana or item.kind ~= "饮料") and (not foodOrDrink or item.hasBuff) then
        visibleItems[#visibleItems + 1] = item
        panel.presentItems[item.id] = true
      end
    end
    for _, item in ipairs(missing) do
      if not panel.presentItems[item.id] then visibleItems[#visibleItems + 1] = item end
    end
    if #missing > 0 then table.sort(visibleItems, sortItems) end
    panel.hasItems = #visibleItems > 0
    paintItems(visibleItems, highlights, states)
    paintedAlert = paintKey
  end
  if hasAlert then
    local missing = foodAlert == "missing"
    local noSource = foodAlert ~= nil and not foodId
    for itemId, state in pairs(highlights) do
      if state == "missing" then missing = true end
      if not panel.presentItems[itemId] then noSource = true end
    end
    if not missing then
      panel.status:SetText(noSource and "增益即将消失；对应物品暂未显示在列表" or "增益即将消失")
      Theme:ApplyText(panel.status, "warning")
    else
      panel.status:SetText(noSource and "增益已消失；对应物品暂未显示在列表" or "有增益已消失")
      Theme:ApplyText(panel.status, "danger")
    end
  else
    if not panel.hasItems then
      panel.status:SetText("未识别到当前可用的增益消耗品")
      Theme:ApplyText(panel.status, "warning")
    elseif not healthReadable or not manaReadable then
      local unreadable = not healthReadable and (not manaReadable and "血量和法力" or "血量") or "法力"
      panel.status:SetText("无法读取" .. unreadable .. "，请手动查看消耗品")
      Theme:ApplyText(panel.status, "warning")
    else
      panel.status:SetText("")
    end
  end
  for _, row in ipairs(rows) do
    if row.glow:IsShown() then row.glow:SetAlpha(0.7 + 0.3 * math.sin(GetTime() * 6)) end
  end
  panel:Show()
  diagnose(panel.hasItems and "shown" or "shown_no_food")
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("UNIT_AURA")
events:SetScript("OnEvent", function(_, event, unit)
  if event == "UNIT_AURA" and (secret(unit) or unit ~= "player") then return end
  if event == "PLAYER_REGEN_DISABLED" then
    enteringCombat = true
    if quickMenu then quickMenu:Hide() end
    dismissed = false
    manualOpen = false
    previousHealthLow, previousManaLow = false, false
  elseif event == "PLAYER_REGEN_ENABLED" then
    enteringCombat = false
  end
  if event == "BAG_UPDATE_DELAYED" or event == "GET_ITEM_INFO_RECEIVED" or event == "PLAYER_LEVEL_UP"
    or event == "PLAYER_REGEN_ENABLED" then
    bagDirty = true
  end
  WGA.RefreshRestAssistant()
end)
events:SetScript("OnUpdate", function(_, dt)
  if minimizedPanel and minimizedPanel:IsShown() and minimizedPanel.alert then
    local wave = 0.5 + 0.5 * math.sin(GetTime() * 6)
    minimizedPanel.glow:SetAlpha(0.4 + 0.6 * wave)
  end
  elapsed = elapsed + dt
  if elapsed < 0.5 then return end
  elapsed = 0
  WGA.RefreshRestAssistant()
end)
