--[[ 聊天/单位右键：目标、交易、邀请到公会 ]]

WGA = WGA or {}

local UNIT_MENU_TAGS = {
  "MENU_UNIT_PLAYER",
  "MENU_UNIT_PARTY",
  "MENU_UNIT_RAID_PLAYER",
  "MENU_UNIT_RAID",
  "MENU_UNIT_TARGET",
  "MENU_UNIT_FOCUS",
  "MENU_UNIT_CHAT_ROSTER",
  "MENU_UNIT_FRIEND",
  "MENU_UNIT_FRIEND_OFFLINE",
  "MENU_UNIT_GUILD",
  "MENU_UNIT_GUILD_OFFLINE",
  "MENU_UNIT_BN_FRIEND",
  "MENU_UNIT_BN_FRIEND_OFFLINE",
  "MENU_UNIT_ENEMY_PLAYER",
  "MENU_UNIT_CHAT",
  "MENU_CHAT_ROSTER",
}

local LEGACY_MENU_KEYS = {
  "FRIEND", "FRIEND_OFFLINE", "CHAT_ROSTER", "GUILD", "GUILD_OFFLINE",
  "PLAYER", "PARTY", "RAID", "RAID_PLAYER", "FOCUS",
}

local function isSecret(v)
  if v == nil then return false end
  if type(issecretvalue) == "function" then
    local ok, sec = pcall(issecretvalue, v)
    if ok and sec then return true end
  end
  if type(canaccessvalue) == "function" then
    local ok, yes = pcall(canaccessvalue, v)
    if ok and not yes then return true end
  end
  return false
end

local function anyString(v)
  if v == nil then return nil, false end
  if isSecret(v) then
    local ok, t = pcall(function() return type(v) end)
    if ok and t == "string" then return v, true end
    return nil, false
  end
  if type(v) ~= "string" or v == "" then return nil, false end
  return v, false
end

local function readableString(v)
  local s, secret = anyString(v)
  if secret then return nil end
  return s
end

local function ctxField(ctx, key)
  if type(ctx) ~= "table" then return nil, false end
  local ok, v = pcall(function() return ctx[key] end)
  if not ok then return nil, false end
  return anyString(v)
end

local function addNameCandidate(list, seen, value)
  local s = readableString(value)
  if not s then return end
  s = s:gsub("[%c\r\n]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" or seen[s] then return end
  seen[s] = true
  list[#list + 1] = s
end

-- 无限服 UnitFullName 两段都是姓名：相连、空格、单段都试，对齐发起交易的私聊候选
local function nameCandidatesFromParts(first, second)
  local list, seen = {}, {}
  first = readableString(first)
  second = readableString(second)
  if first and second and second ~= "" then
    addNameCandidate(list, seen, first .. second)
    addNameCandidate(list, seen, first .. " " .. second)
  end
  addNameCandidate(list, seen, first)
  return list
end

local function nameCandidatesFromText(name)
  local list, seen = {}, {}
  name = readableString(name)
  if not name then return list end
  name = name:match("^([^%-]+)") or name
  addNameCandidate(list, seen, name)
  local compact = name:gsub("%s+", "")
  addNameCandidate(list, seen, compact)
  local a, b = name:match("^(%S+)%s+(%S+)$")
  if a and b then
    addNameCandidate(list, seen, a .. b)
    addNameCandidate(list, seen, a)
  end
  return list
end

local function unitNameCandidates(unit)
  unit = readableString(unit)
  if not unit then return {} end
  local first, second
  if type(UnitFullName) == "function" then
    local ok, a, b = pcall(UnitFullName, unit)
    if ok then first, second = a, b end
  end
  local list = nameCandidatesFromParts(first, second)
  if type(UnitName) == "function" then
    local ok, n, sur = pcall(UnitName, unit)
    if ok then
      local extra = nameCandidatesFromParts(n, sur)
      local seen = {}
      for _, s in ipairs(list) do seen[s] = true end
      for _, s in ipairs(extra) do
        if not seen[s] then
          seen[s] = true
          list[#list + 1] = s
        end
      end
    end
  end
  return list
end

local function unitDisplayName(unit)
  unit = readableString(unit)
  if not unit or type(UnitName) ~= "function" then return nil, false end
  local ok, n = pcall(UnitName, unit)
  local name, secret = anyString(ok and n or nil)
  if not name then return nil, false end
  if secret then return name, true end
  local cands = unitNameCandidates(unit)
  if cands[1] then return cands[1], false end
  return name, false
end

local function fullName(name, server, secret)
  if not name then return nil, false end
  if secret then return name, true end
  server = readableString(server)
  if server and not name:find("-", 1, true) then
    local mine = GetNormalizedRealmName and GetNormalizedRealmName()
      or (GetRealmName and GetRealmName())
    mine = readableString(mine)
    if not mine or server ~= mine then
      return name .. "-" .. server, false
    end
  end
  return name, false
end

local function namesEqual(a, b)
  if not a or not b or isSecret(a) or isSecret(b) then return false end
  local function norm(s)
    s = s:gsub("%s+", " ")
    return (s:match("^([^%-]+)") or s):lower()
  end
  return norm(a) == norm(b)
end

local function playerDisplayName()
  local name = unitDisplayName("player")
  return name
end

local function isSelfName(name)
  if not name or isSecret(name) then return false end
  local me = playerDisplayName()
  if me and namesEqual(name, me) then return true end
  local ok, n = pcall(UnitName, "player")
  n = ok and readableString(n) or nil
  return n and namesEqual(name, n) or false
end

local function nameFromContext(ctx)
  if type(ctx) ~= "table" then return nil, false end
  local unit = ctxField(ctx, "unit")
  if not unit then unit = ctxField(ctx, "unitToken") end
  if unit then
    local n, secret = unitDisplayName(unit)
    if n then return n, secret end
  end
  local name, secret = ctxField(ctx, "name")
  local server = ctxField(ctx, "server")
  return fullName(name, server, secret)
end

local function nameFromLegacyDropdown(dropdown)
  if type(dropdown) ~= "table" then return nil, false end
  local name, secret = anyString(dropdown.name)
  local server = readableString(dropdown.server)
  if dropdown.unit then
    local n, sec = unitDisplayName(dropdown.unit)
    if n then return n, sec end
  end
  return fullName(name, server, secret)
end

local function sayName(prefix, name, suffix)
  if name and not isSecret(name) then
    print(prefix .. name .. (suffix or ""))
  else
    print(prefix:gsub("%s+$", "") .. (suffix or ""))
  end
end

local function targetByName(name)
  if type(TargetUnit) ~= "function" then
    print("|cffff6666WGA|r 客户端不支持选中目标")
    return false
  end
  local ok, err = pcall(TargetUnit, name)
  if not ok then
    print("|cffff6666WGA|r 选中失败：" .. tostring(err))
    return false
  end
  if UnitExists and not UnitExists("target") then
    sayName("|cffff6666WGA|r 未能选中 ", name, "，对方可能不在附近")
    return false
  end
  return true
end

local tradeTargetCandidates = {}
local openActionPopup

local function rememberTargetCandidates(name, unit)
  local list, seen = {}, {}
  if unit then
    for _, s in ipairs(unitNameCandidates(unit)) do
      addNameCandidate(list, seen, s)
    end
  end
  for _, s in ipairs(nameCandidatesFromText(name)) do
    addNameCandidate(list, seen, s)
  end
  tradeTargetCandidates = list
  return list
end

local function targetMacroLines()
  local lines = {}
  for _, n in ipairs(tradeTargetCandidates) do
    lines[#lines + 1] = "/targetexact " .. n
  end
  if #lines == 0 and tradeTargetName then
    lines[1] = "/targetexact " .. tradeTargetName
  end
  return table.concat(lines, "\n")
end

-- 目标按钮：先清掉旧目标再选中，成功后打星星并协助提示，避免人堆里找不到
local function targetMarkMacroLines()
  local lines = { "/cleartarget" }
  local body = targetMacroLines()
  if body ~= "" then
    lines[#lines + 1] = body
  end
  lines[#lines + 1] = "/tm !1"
  -- 4 是协助提示；用数字，避免中文客户端认不出 Assist
  lines[#lines + 1] = "/ping [@target,exists] 4"
  return table.concat(lines, "\n")
end

local function doTarget(name, unit)
  openActionPopup(name, unit)
end

-- 右键菜单点击不算有效硬件操作，选中/交易/施法必须再点一次安全按钮
local MAGE_TRADE_COMBOS = {
  { water = 6, bread = 0, label = "6水" },
  { water = 5, bread = 1, label = "5水1面包" },
  { water = 4, bread = 2, label = "4水2面包" },
  { water = 3, bread = 3, label = "3水3面包" },
  { water = 2, bread = 4, label = "2水4面包" },
  { water = 1, bread = 5, label = "1水5面包" },
  { water = 0, bread = 6, label = "6面包" },
}

local TRADE_BTN_MAX = 8
local CHARITY_BTN_MAX = 8

-- 等级从低到高；放入时取背包里最高档
local WATER_RANK = { 5350, 2288, 2136, 3772, 8077, 8078, 8079 }
local BREAD_RANK = { 5349, 1114, 1113, 1487, 8075, 8076, 22895 }

local tradePopup
local tradeTargetName
local tradeTargetLevel
local pendingFill
local fillTries = 0
local fillDeadline = 0

local function comboLabel(water, bread)
  if water > 0 and bread > 0 then return water .. "水" .. bread .. "面包" end
  if water > 0 then return water .. "水" end
  return bread .. "面包"
end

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

local function tradeWindowOpen()
  if TradeFrame and TradeFrame.IsShown then
    local ok, shown = pcall(TradeFrame.IsShown, TradeFrame)
    if ok and shown then return true end
  end
  return false
end

local function tradePartnerName()
  local cands = unitNameCandidates("NPC")
  if cands[1] then return cands[1] end
  cands = unitNameCandidates("npc")
  return cands[1]
end

local function slotLocked(bag, slot)
  if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" then return info.isLocked and true or false end
  end
  if type(GetContainerItemInfo) == "function" then
    local ok, _, _, locked = pcall(GetContainerItemInfo, bag, slot)
    if ok then return locked and true or false end
  end
  return false
end

local function slotItemId(bag, slot)
  if C_Container and type(C_Container.GetContainerItemID) == "function" then
    local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
    if ok and tonumber(id) then return tonumber(id) end
  end
  if type(GetContainerItemID) == "function" then
    local ok, id = pcall(GetContainerItemID, bag, slot)
    if ok and tonumber(id) then return tonumber(id) end
  end
  return nil
end

local function pickupBagItem(bag, slot)
  if C_Container and type(C_Container.PickupContainerItem) == "function" then
    local ok = pcall(C_Container.PickupContainerItem, bag, slot)
    if ok then return true end
  end
  if type(PickupContainerItem) == "function" then
    return pcall(PickupContainerItem, bag, slot)
  end
  return false
end

local function itemDisplayName(id)
  if C_Item and type(C_Item.GetItemNameByID) == "function" then
    local ok, n = pcall(C_Item.GetItemNameByID, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  if type(GetItemInfo) == "function" then
    local ok, n = pcall(GetItemInfo, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return nil
end

local function rankOf(id, ranks)
  for i, known in ipairs(ranks) do
    if known == id then return i end
  end
  return nil
end

local function scanBestAndSlots(ranks, namePred)
  local bestId, bestRank = nil, 0
  local slotsById = {}
  local maxBag = tonumber(NUM_BAG_SLOTS) or 4
  if maxBag < 4 then maxBag = 4 end
  for bag = 0, maxBag do
    for slot = 1, containerNumSlots(bag) do
      local id = slotItemId(bag, slot)
      if id and not slotLocked(bag, slot) then
        local rank = rankOf(id, ranks)
        if not rank then
          local name = itemDisplayName(id)
          if name and namePred(name) then
            rank = 0.5
          end
        end
        if rank then
          slotsById[id] = slotsById[id] or {}
          slotsById[id][#slotsById[id] + 1] = { bag = bag, slot = slot }
          if rank > bestRank or (rank == bestRank and (not bestId or id > bestId)) then
            bestRank = rank
            bestId = id
          end
        end
      end
    end
  end
  return bestId, bestId and slotsById[bestId] or {}
end

local function isWaterName(name)
  if name:find("药水", 1, true) or name:find("药剂", 1, true) then return false end
  return name:find("水", 1, true) ~= nil or name:find("Water", 1, true) ~= nil
end

local function isBreadName(name)
  return name:find("面包", 1, true) or name:find("饼", 1, true)
    or name:find("Bread", 1, true) or name:find("Muffin", 1, true)
    or name:find("Roll", 1, true) or name:find("Rye", 1, true)
    or name:find("Sourdough", 1, true) or name:find("Pumpernickel", 1, true)
end

local function tradeSlotLink(index)
  if type(GetTradePlayerItemLink) ~= "function" then return nil end
  local ok, link = pcall(GetTradePlayerItemLink, index)
  if ok and type(link) == "string" and link ~= "" then return link end
  return nil
end

local function tradeSlotItemId(index)
  local link = tradeSlotLink(index)
  if not link then return nil end
  return tonumber(link:match("item:(%d+)"))
end

local function freeTradeSlot()
  local maxSlots = math.min(tonumber(TRADE_SLOT_COUNT) or 6, 6)
  for i = 1, maxSlots do
    if not tradeSlotLink(i) then return i end
  end
  return nil
end

local function countTradeItem(itemId)
  if not itemId then return 0 end
  local n = 0
  local maxSlots = math.min(tonumber(TRADE_SLOT_COUNT) or 6, 6)
  for i = 1, maxSlots do
    if tradeSlotItemId(i) == itemId then n = n + 1 end
  end
  return n
end

-- 整组放入空交易格。拆开放进交易格时，客户端仍会交易原来那一整组。
local function placeStacks(slots, need)
  local placed = 0
  for _, loc in ipairs(slots) do
    if placed >= need then break end
    local tradeSlot = freeTradeSlot()
    if not tradeSlot then break end
    if slotLocked(loc.bag, loc.slot) then
      -- 这一格还锁着，留给下一次物品锁定变化再放
    elseif pickupBagItem(loc.bag, loc.slot) then
      local okPlace = type(ClickTradeButton) == "function" and pcall(ClickTradeButton, tradeSlot)
      if okPlace and tradeSlotLink(tradeSlot) then
        placed = placed + 1
      elseif type(ClearCursor) == "function" then
        pcall(ClearCursor)
        break
      end
    end
  end
  return placed
end

local function fillPendingTrade()
  local job = pendingFill
  if not job then return end
  if (tonumber(job.water) or 0) <= 0 and (tonumber(job.bread) or 0) <= 0 then
    pendingFill = nil
    fillTries = 0
    return
  end
  if not tradeWindowOpen() then return end
  local waterId, waterSlots = scanBestAndSlots(WATER_RANK, isWaterName)
  local breadId, breadSlots = scanBestAndSlots(BREAD_RANK, isBreadName)
  local placedWater, placedBread = 0, 0
  if job.water > 0 then
    local already = countTradeItem(waterId)
    local need = math.max(0, job.water - already)
    placedWater = already + placeStacks(waterSlots, need)
  end
  if job.bread > 0 then
    local already = countTradeItem(breadId)
    local need = math.max(0, job.bread - already)
    placedBread = already + placeStacks(breadSlots, need)
  end
  local missing = (job.water - placedWater) + (job.bread - placedBread)
  local now = (GetTime and GetTime()) or 0
  if missing > 0 and (fillDeadline == 0 or now < fillDeadline) then
    if fillDeadline == 0 then fillDeadline = now + 5 end
    fillTries = fillTries + 1
    -- 锁格或客户端稍后再允许移动时，等物品锁定变化再放；定时只做兜底
    if C_Timer and C_Timer.After then
      C_Timer.After(0.2, fillPendingTrade)
    end
    return
  end
  pendingFill = nil
  fillTries = 0
  fillDeadline = 0
  local waterName = waterId and (itemDisplayName(waterId) or "水") or "水"
  local breadName = breadId and (itemDisplayName(breadId) or "面包") or "面包"
  if placedWater + placedBread > 0 then
    print(string.format("|cff33ff99WGA|r 已放入 %d组%s、%d组%s",
      placedWater, waterName, placedBread, breadName))
  end
  if placedWater < job.water or placedBread < job.bread then
    print(string.format("|cffffcc33WGA|r 背包不足或未能放入：需要 %s，实际 %d水 %d面包",
      comboLabel(job.water, job.bread), placedWater, placedBread))
  end
end

local function macroName(name)
  name = readableString(name)
  if not name then return nil end
  name = name:gsub("[%c\r\n]", "")
  if name == "" then return nil end
  return name
end

local function skinTradeButton(btn, text)
  if BackdropTemplateMixin and not btn.SetBackdrop then
    pcall(Mixin, btn, BackdropTemplateMixin)
  end
  if btn.SetBackdrop then
    pcall(btn.SetBackdrop, btn, {
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    local Theme = WGA.Theme
    local bg = Theme and Theme.Color and Theme:Color("button") or { 0.14, 0.18, 0.23, 1 }
    local border = Theme and Theme.Color and Theme:Color("border") or { 0.16, 0.21, 0.27, 1 }
    btn:SetBackdropColor(bg[1], bg[2], bg[3], 1)
    btn:SetBackdropBorderColor(border[1], border[2], border[3], 1)
  end
  btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  btn.label:SetPoint("CENTER")
  btn.label:SetText(text)
end

local function playerClassFile()
  if type(UnitClass) ~= "function" then return "" end
  local ok, _, cf = pcall(UnitClass, "player")
  if ok and type(cf) == "string" then return cf:upper() end
  return ""
end

local function playerFaction()
  if type(UnitFactionGroup) ~= "function" then return "Alliance" end
  local ok, faction = pcall(UnitFactionGroup, "player")
  if ok and type(faction) == "string" and faction ~= "" then return faction end
  return "Alliance"
end

local function clientSpellName(spellId, fallback)
  spellId = tonumber(spellId)
  if spellId then
    if C_Spell and type(C_Spell.GetSpellName) == "function" then
      local ok, n = pcall(C_Spell.GetSpellName, spellId)
      if ok and type(n) == "string" and n ~= "" then return n end
    end
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
      local ok, info = pcall(C_Spell.GetSpellInfo, spellId)
      if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
        return info.name
      end
    end
    if type(GetSpellInfo) == "function" then
      local ok, n = pcall(GetSpellInfo, spellId)
      if ok and type(n) == "string" and n ~= "" then return n end
    end
  end
  return fallback
end

local function spellLabel(zh, en, spellId)
  local named = clientSpellName(spellId, nil)
  if named then return named end
  if type(GetSpellInfo) == "function" then
    local ok, n = pcall(GetSpellInfo, zh)
    if ok and type(n) == "string" and n ~= "" then return n end
    ok, n = pcall(GetSpellInfo, en)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  local loc = GetLocale and GetLocale() or ""
  if loc == "zhCN" or loc == "zhTW" then return zh end
  return en
end

local function tradeActionsForClass(classFile)
  local actions = {
    { label = "交易", water = 0, bread = 0 },
  }
  if classFile == "MAGE" then
    for _, combo in ipairs(MAGE_TRADE_COMBOS) do
      actions[#actions + 1] = combo
    end
  end
  return actions
end

-- 等级从低到高。对方至少要到「学习等级 - 10」才能接这一级。
local BUFF_RANKS = {
  intellect = {
    { id = 1459, level = 1 },
    { id = 1460, level = 14 },
    { id = 1461, level = 28 },
    { id = 10156, level = 42 },
    { id = 10157, level = 56 },
  },
  fortitude = {
    { id = 1243, level = 1 },
    { id = 1244, level = 12 },
    { id = 1245, level = 24 },
    { id = 2791, level = 36 },
    { id = 10937, level = 48 },
    { id = 10938, level = 60 },
  },
  spirit = {
    { id = 14752, level = 30 },
    { id = 14818, level = 40 },
    { id = 14819, level = 50 },
    { id = 27841, level = 60 },
  },
  wild = {
    { id = 1126, level = 1 },
    { id = 5232, level = 10 },
    { id = 6756, level = 20 },
    { id = 5234, level = 30 },
    { id = 8907, level = 40 },
    { id = 9884, level = 50 },
    { id = 9885, level = 60 },
  },
  might = {
    { id = 19740, level = 4 },
    { id = 19834, level = 12 },
    { id = 19835, level = 22 },
    { id = 19836, level = 32 },
    { id = 19837, level = 42 },
    { id = 19838, level = 52 },
    { id = 25291, level = 60 },
  },
}

local function spellKnown(spellId, learnLevel)
  spellId = tonumber(spellId)
  if not spellId then return false end
  local sawApi = false
  local function ask(fn)
    if type(fn) ~= "function" then return false end
    sawApi = true
    local ok, known = pcall(fn, spellId)
    return ok and not isSecret(known) and known and true or false
  end
  if ask(IsSpellKnown) or ask(IsPlayerSpell) then return true end
  if C_SpellBook and ask(C_SpellBook.IsSpellKnown) then return true end
  if sawApi then return false end
  local mine = UnitLevel and tonumber(UnitLevel("player")) or 0
  return (tonumber(learnLevel) or 0) <= mine
end

local function rankCastText(spellId, zh, en)
  local name = clientSpellName(spellId, nil)
  local sub
  if C_Spell and type(C_Spell.GetSpellSubtext) == "function" then
    local ok, text = pcall(C_Spell.GetSpellSubtext, spellId)
    if ok and type(text) == "string" and text ~= "" and not isSecret(text) then
      sub = text
    end
  end
  if name and sub then return name .. "(" .. sub .. ")" end
  if spellId then return tostring(spellId) end
  return spellLabel(zh, en, spellId)
end

local function readUnitLevel(unit)
  if type(UnitLevel) ~= "function" or not unit then return nil end
  local ok, lv = pcall(UnitLevel, unit)
  if not ok or isSecret(lv) then return nil end
  lv = tonumber(lv)
  if not lv then return nil end
  -- -1 表示对方等级明显高于可见范围，按最高级处理
  if lv < 0 then return 999 end
  if lv < 1 then return nil end
  return lv
end

local function unitMatchesTradeTarget(unit)
  local cands = unitNameCandidates(unit)
  for _, a in ipairs(cands) do
    if tradeTargetName and a == tradeTargetName then return true end
    for _, b in ipairs(tradeTargetCandidates) do
      if a == b then return true end
    end
  end
  return false
end

local function levelOfUnit(unit)
  if type(UnitExists) == "function" then
    local ok, exists = pcall(UnitExists, unit)
    if not ok or isSecret(exists) or not exists then return nil end
  end
  if not unitMatchesTradeTarget(unit) then return nil end
  return readUnitLevel(unit)
end

local function findTradeTargetLevel()
  local units = { "target", "mouseover", "focus", "npc" }
  local nParty = (GetNumGroupMembers and GetNumGroupMembers()) or (GetNumPartyMembers and GetNumPartyMembers()) or 0
  if IsInRaid and IsInRaid() then
    for i = 1, nParty do units[#units + 1] = "raid" .. i end
  else
    for i = 1, nParty do units[#units + 1] = "party" .. i end
  end
  for _, unit in ipairs(units) do
    local lv = levelOfUnit(unit)
    if lv then return lv end
  end
  if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
      for _, plate in ipairs(plates) do
        local unit = plate and (plate.namePlateUnitToken or plate.UnitFrame and plate.UnitFrame.unit)
        local lv = unit and levelOfUnit(unit)
        if lv then return lv end
      end
    end
  end
  return nil
end

local function pickBuffRank(ranks)
  local known = {}
  for _, rank in ipairs(ranks or {}) do
    if spellKnown(rank.id, rank.level) then
      known[#known + 1] = rank
    end
  end
  if #known == 0 then return nil end
  local targetLevel = tradeTargetLevel
  if not targetLevel or targetLevel < 0 then
    return known[#known]
  end
  for i = #known, 1, -1 do
    local need = (tonumber(known[i].level) or 1) - 10
    if need < 1 then need = 1 end
    if targetLevel >= need then
      return known[i]
    end
  end
  return known[1]
end

local function rankedBuffSpell(ranks, zh, en, maxId)
  local rank = pickBuffRank(ranks)
  if not rank then return spellLabel(zh, en, maxId) end
  return rankCastText(rank.id, zh, en)
end

local function charityActionsForClass(classFile, faction)
  local actions = {}
  if classFile == "MAGE" then
    actions[#actions + 1] = {
      label = "奥术智慧",
      spell = rankedBuffSpell(BUFF_RANKS.intellect, "奥术智慧", "Arcane Intellect", 10157),
      needTarget = true,
    }
    local cities
    if faction == "Horde" then
      cities = {
        { label = "奥格瑞玛", zh = "传送门：奥格瑞玛", en = "Portal: Orgrimmar", id = 11417 },
        { label = "幽暗城", zh = "传送门：幽暗城", en = "Portal: Undercity", id = 11418 },
        { label = "雷霆崖", zh = "传送门：雷霆崖", en = "Portal: Thunder Bluff", id = 11420 },
      }
    else
      cities = {
        { label = "暴风城", zh = "传送门：暴风城", en = "Portal: Stormwind", id = 10059 },
        { label = "铁炉堡", zh = "传送门：铁炉堡", en = "Portal: Ironforge", id = 11416 },
        { label = "达纳苏斯", zh = "传送门：达纳苏斯", en = "Portal: Darnassus", id = 11419 },
      }
    end
    for _, city in ipairs(cities) do
      actions[#actions + 1] = {
        label = city.label,
        spell = spellLabel(city.zh, city.en, city.id),
        needTarget = false,
      }
    end
  elseif classFile == "PRIEST" then
    actions[#actions + 1] = { label = "真言术：韧", spell = rankedBuffSpell(BUFF_RANKS.fortitude, "真言术：韧", "Power Word: Fortitude", 10938), needTarget = true }
    actions[#actions + 1] = { label = "神圣之灵", spell = rankedBuffSpell(BUFF_RANKS.spirit, "神圣之灵", "Divine Spirit", 27841), needTarget = true }
  elseif classFile == "DRUID" then
    actions[#actions + 1] = { label = "野性印记", spell = rankedBuffSpell(BUFF_RANKS.wild, "野性印记", "Mark of the Wild", 9885), needTarget = true }
  elseif classFile == "PALADIN" then
    actions[#actions + 1] = { label = "王者祝福", spell = spellLabel("王者祝福", "Blessing of Kings", 20217), needTarget = true }
    actions[#actions + 1] = { label = "力量祝福", spell = rankedBuffSpell(BUFF_RANKS.might, "力量祝福", "Blessing of Might", 25291), needTarget = true }
  end
  return actions
end

local function makeSecureBtn(parent, name)
  local btn = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
  btn:SetSize(168, 26)
  -- Forever 安全按钮默认按下触发；只注册抬起会导致点击无响应
  btn:RegisterForClicks("AnyDown", "AnyUp")
  if btn.SetAttribute then
    -- Forever 安全按钮在按下时施法；抬起再藏窗，避免施法被取消
    btn:SetAttribute("useOnKeyDown", true)
  end
  skinTradeButton(btn, "")
  btn:HookScript("PostClick", function(self, _, down)
    if self._keepOpen or down then return end
    if tradePopup then tradePopup:Hide() end
  end)
  btn:Hide()
  return btn
end

local function ensureTradePopup()
  if tradePopup then return tradePopup end
  if InCombatLockdown and InCombatLockdown() then
    print("|cffff6666WGA|r 战斗中无法打开交易面板")
    return nil
  end
  local p = CreateFrame("Frame", "WGATradePopup", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  p:SetSize(380, 340)
  p:SetPoint("CENTER", 80, 40)
  p:SetFrameStrata("DIALOG")
  p:SetClampedToScreen(true)
  p:EnableMouse(true)
  p:SetMovable(true)
  p:RegisterForDrag("LeftButton")
  p:SetScript("OnDragStart", p.StartMoving)
  p:SetScript("OnDragStop", p.StopMovingOrSizing)
  if p.SetBackdrop then
    p:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    local Theme = WGA.Theme
    local bg = Theme and Theme.Color and Theme:Color("panel") or { 0.10, 0.13, 0.18, 0.98 }
    local border = Theme and Theme.Color and Theme:Color("border") or { 0.16, 0.21, 0.27, 1 }
    p:SetBackdropColor(bg[1], bg[2], bg[3], 0.98)
    p:SetBackdropBorderColor(border[1], border[2], border[3], 1)
  end
  p.who = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.who:SetPoint("TOPLEFT", 12, -10)
  p.who:SetPoint("RIGHT", -28, 0)
  p.who:SetJustifyH("LEFT")
  p.targetBtn = makeSecureBtn(p, "WGATradeTarget")
  p.targetBtn:SetSize(168, 26)
  p.targetBtn:SetPoint("TOPLEFT", 16, -34)
  p.targetBtn._keepOpen = true
  if p.targetBtn.label then p.targetBtn.label:SetText("目标") end
  p.targetBtn:HookScript("PreClick", function()
    pendingFill = nil
  end)
  p.targetBtn:Show()
  p.tradeTitle = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.tradeTitle:SetPoint("TOPLEFT", 16, -66)
  p.tradeTitle:SetText("交易")
  p.charityTitle = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.charityTitle:SetPoint("TOPLEFT", 196, -66)
  p.charityTitle:SetText("公益")
  local close = CreateFrame("Button", nil, p)
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -6, -6)
  close:SetNormalFontObject("GameFontNormal")
  close:SetText("×")
  close:SetScript("OnClick", function() p:Hide() end)
  p.tradeBtns = {}
  p.charityBtns = {}
  for i = 1, TRADE_BTN_MAX do
    local btn = makeSecureBtn(p, "WGATradeCombo" .. i)
    btn:HookScript("PreClick", function(self)
      pendingFill = {
        water = self._water or 0,
        bread = self._bread or 0,
        name = tradeTargetName,
      }
      fillTries = 0
      fillDeadline = 0
      -- 交易框已经打开时，这次点击就是放入物品的硬件操作
      if tradeWindowOpen() then fillPendingTrade() end
    end)
    p.tradeBtns[i] = btn
  end
  for i = 1, CHARITY_BTN_MAX do
    local btn = makeSecureBtn(p, "WGACharityAct" .. i)
    btn:HookScript("PreClick", function()
      pendingFill = nil
    end)
    p.charityBtns[i] = btn
  end
  p:Hide()
  tradePopup = p
  return p
end

local function layoutActionButtons(buttons, actions, x, tradeMacro, targetName)
  local shown = 0
  for i, btn in ipairs(buttons) do
    local act = actions[i]
    btn:ClearAllPoints()
    if act then
      shown = shown + 1
      btn:SetPoint("TOPLEFT", x, -84 - (shown - 1) * 30)
      if btn.label then btn.label:SetText(act.label or "") end
      if act.spell then
        if act.needTarget then
          btn:SetAttribute("type", "macro")
          btn:SetAttribute("spell", nil)
          btn:SetAttribute("macrotext", targetMacroLines() .. "\n/cast " .. act.spell)
        else
          -- 开门不走宏，直接施放客户端法术名
          btn:SetAttribute("type", "spell")
          btn:SetAttribute("macrotext", nil)
          btn:SetAttribute("spell", act.spell)
          btn:SetAttribute("unit", nil)
        end
      elseif tradeMacro == "" then
        -- 交易已打开：点击只负责放入，不再重新发起交易
        btn:SetAttribute("type", nil)
        btn:SetAttribute("macrotext", nil)
        btn:SetAttribute("spell", nil)
        btn._water = act.water or 0
        btn._bread = act.bread or 0
        btn._keepOpen = true
      else
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("spell", nil)
        btn:SetAttribute("macrotext", tradeMacro)
        btn._water = act.water or 0
        btn._bread = act.bread or 0
        btn._keepOpen = false
      end
      btn:Show()
    else
      btn:SetAttribute("type", nil)
      btn:SetAttribute("macrotext", nil)
      btn:Hide()
    end
  end
  return shown
end

local function showTradePopup(name)
  if not name or isSelfName(name) then return end
  if InCombatLockdown and InCombatLockdown() then
    print("|cffff6666WGA|r 战斗中无法打开面板")
    return
  end
  local safe = macroName(name)
  if not safe then
    print("|cffff6666WGA|r 读不到对方名字，无法操作")
    return
  end
  local p = ensureTradePopup()
  if not p then return end
  tradeTargetName = safe
  rememberTargetCandidates(safe, nil)
  tradeTargetLevel = findTradeTargetLevel()
  if p.who then
    p.who:SetText(safe)
  end
  if p.targetBtn then
    p.targetBtn:SetAttribute("type", "macro")
    p.targetBtn:SetAttribute("macrotext", targetMarkMacroLines())
    p.targetBtn:Show()
  end
  local classFile = playerClassFile()
  local tradeOpen = tradeWindowOpen()
  local tradeMacro = tradeOpen and "" or (targetMacroLines() .. "\n/trade")
  local tradeN = layoutActionButtons(p.tradeBtns, tradeActionsForClass(classFile), 16, tradeMacro, safe)
  if p.tradeTitle then
    if classFile == "MAGE" then
      local _, waterSlots = scanBestAndSlots(WATER_RANK, isWaterName)
      local _, breadSlots = scanBestAndSlots(BREAD_RANK, isBreadName)
      p.tradeTitle:SetText(string.format("交易  水%d  面包%d", #waterSlots, #breadSlots))
    else
      p.tradeTitle:SetText("交易")
    end
  end
  local charityActs = charityActionsForClass(classFile, playerFaction())
  local charityN = layoutActionButtons(p.charityBtns, charityActs, 196, tradeMacro, safe)
  if p.charityTitle then
    p.charityTitle:SetShown(charityN > 0)
  end
  local rows = math.max(tradeN, charityN, 1)
  p:SetHeight(96 + rows * 30)
  p:SetWidth(charityN > 0 and 380 or 200)
  if charityN == 0 and p.tradeTitle then
    p.tradeTitle:SetPoint("TOPLEFT", 16, -66)
  end
  p:ClearAllPoints()
  if tradeOpen and TradeFrame then
    p:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 8, 0)
  else
    p:SetPoint("CENTER", UIParent, "CENTER", 80, 40)
  end
  p:Show()
  p:Raise()
end

local function showIncomingTradePopup()
  if playerClassFile() ~= "MAGE" then return end
  local name = tradePartnerName() or tradeTargetName or "交易对象"
  showTradePopup(name)
end

local function doTrade(name)
  showTradePopup(name)
end

-- nameFromContext 只能拿到显示名；打开面板前尽量用单位再补姓名候选
openActionPopup = function(name, unit)
  if unit then
    local cands = unitNameCandidates(unit)
    if cands[1] then name = cands[1] end
  end
  showTradePopup(name)
  if name then rememberTargetCandidates(name, unit) end
  if unit then
    local lv = readUnitLevel(unit)
    if lv then tradeTargetLevel = lv end
  elseif not tradeTargetLevel then
    tradeTargetLevel = findTradeTargetLevel()
  end
  if tradePopup and tradePopup:IsShown() then
    local classFile = playerClassFile()
    if not tradeWindowOpen() then
      local tradeMacro = targetMacroLines() .. "\n/trade"
      if tradePopup.targetBtn then
        tradePopup.targetBtn:SetAttribute("macrotext", targetMarkMacroLines())
      end
      layoutActionButtons(tradePopup.tradeBtns, tradeActionsForClass(classFile), 16, tradeMacro, tradeTargetName)
      layoutActionButtons(tradePopup.charityBtns, charityActionsForClass(classFile, playerFaction()), 196, tradeMacro, tradeTargetName)
    else
      layoutActionButtons(tradePopup.charityBtns, charityActionsForClass(classFile, playerFaction()), 196, "", tradeTargetName)
    end
  end
end

local function doGuildInvite(name)
  if not name or isSelfName(name) then return end
  if not (IsInGuild and IsInGuild()) then
    print("|cffff6666WGA|r 你还不在公会，无法邀请")
    return
  end
  if CanGuildInvite then
    local okCan, can = pcall(CanGuildInvite)
    if okCan and can == false then
      print("|cffff6666WGA|r 当前没有邀请入会权限")
      return
    end
  end
  local invite = GuildInvite
  if type(invite) ~= "function" and C_GuildInfo and type(C_GuildInfo.Invite) == "function" then
    invite = C_GuildInfo.Invite
  end
  if type(invite) ~= "function" then
    print("|cffff6666WGA|r 客户端不支持公会邀请")
    return
  end
  local ok, err = pcall(invite, name)
  if not ok then
    print("|cffff6666WGA|r 邀请入会失败：" .. tostring(err))
    return
  end
  sayName("|cff33ff99WGA|r 已邀请 ", name, " 加入公会")
end

local menuAdded = setmetatable({}, { __mode = "k" })

local function otherGroupTitles()
  local titles = {
    ["其他选项"] = true,
    ["其它选项"] = true,
    ["Other Options"] = true,
  }
  local g = UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_OTHER
  if type(g) == "string" and g ~= "" then titles[g] = true end
  return titles
end

local function elementText(desc)
  if type(desc) ~= "table" then return nil end
  if MenuUtil and type(MenuUtil.GetElementText) == "function" then
    local ok, text = pcall(MenuUtil.GetElementText, desc)
    if ok and type(text) == "string" and text ~= "" then return text end
  end
  if type(desc.GetText) == "function" then
    local ok, text = pcall(desc.GetText, desc)
    if ok and type(text) == "string" and text ~= "" then return text end
  end
  if type(desc.GetData) == "function" then
    local ok, data = pcall(desc.GetData, desc)
    if ok and type(data) == "table" and type(data.text) == "string" then return data.text end
  end
  return nil
end

local function findOtherGroupIndex(description)
  if type(description) ~= "table" or type(description.EnumerateElementDescriptions) ~= "function" then
    return nil
  end
  local titles = otherGroupTitles()
  local found
  local ok = pcall(function()
    for index, desc in description:EnumerateElementDescriptions() do
      local text = elementText(desc)
      if text and titles[text] then
        found = index
        return
      end
    end
  end)
  if ok then return found end
  return nil
end

local function makeMenuButton(text, fn)
  if MenuUtil and type(MenuUtil.CreateButton) == "function" then
    local ok, btn = pcall(MenuUtil.CreateButton, text, fn)
    if ok and type(btn) == "table" then return btn end
  end
  return nil
end

local function muteMenuLabel(name)
  if WGA.ChatFilterMuted and WGA.ChatFilterMuted(name) then
    return "取消屏蔽此人发言"
  end
  return "屏蔽此人频道发言"
end

local function toggleMute(name)
  if WGA.ToggleChatFilterMute then WGA.ToggleChatFilterMute(name) end
end

local function insertIntoOtherGroup(description, name, unit)
  local otherIndex = findOtherGroupIndex(description)
  if not otherIndex or type(description.Insert) ~= "function" then return false end
  local items = {
    makeMenuButton("wga 目标", function() doTarget(name, unit) end),
    makeMenuButton("邀请到公会", function() doGuildInvite(name) end),
    makeMenuButton(muteMenuLabel(name), function() toggleMute(name) end),
  }
  if not items[1] or not items[2] or not items[3] then return false end
  local insertAt = otherIndex + 1
  local inserted = 0
  for i = #items, 1, -1 do
    local ok = pcall(description.Insert, description, items[i], insertAt)
    if ok then inserted = inserted + 1 end
  end
  return inserted > 0
end

local function appendWgaGroup(description, name, unit)
  if type(description.CreateDivider) == "function" then
    pcall(description.CreateDivider, description)
  end
  if type(description.CreateTitle) == "function" then
    pcall(description.CreateTitle, description, "WGA")
  end
  pcall(description.CreateButton, description, "wga 目标", function()
    doTarget(name, unit)
  end)
  pcall(description.CreateButton, description, "邀请到公会", function()
    doGuildInvite(name)
  end)
  pcall(description.CreateButton, description, muteMenuLabel(name), function()
    toggleMute(name)
  end)
end

local function appendModernButtons(_, description, contextData)
  if type(description) ~= "table" or type(description.CreateButton) ~= "function" then return end
  if menuAdded[description] then return end
  local name = nameFromContext(contextData)
  if not name or isSelfName(name) then return end
  local unit = ctxField(contextData, "unit")
  if not unit then unit = ctxField(contextData, "unitToken") end
  unit = readableString(unit)
  menuAdded[description] = true
  -- 「其他选项」是游戏默认分组；找不到时再自建 WGA 分组
  if not insertIntoOtherGroup(description, name, unit) then
    appendWgaGroup(description, name, unit)
  end
end

local registeredTags = {}
local function registerTag(tag)
  tag = readableString(tag)
  if not tag or registeredTags[tag] then return end
  if type(Menu) ~= "table" or type(Menu.ModifyMenu) ~= "function" then return end
  registeredTags[tag] = true
  pcall(Menu.ModifyMenu, tag, appendModernButtons)
end

local function installModernMenus()
  if type(Menu) ~= "table" or type(Menu.ModifyMenu) ~= "function" then
    return false
  end
  for _, tag in ipairs(UNIT_MENU_TAGS) do
    registerTag(tag)
  end
  return true
end

local function menuHas(menu, key)
  for _, v in ipairs(menu) do
    if v == key then return true end
  end
  return false
end

local function insertLegacyGroup(menu)
  if type(menu) ~= "table" then return end
  if menuHas(menu, "WGA_TARGET") then return end
  local pos
  for i, v in ipairs(menu) do
    if v == "OTHER_SUBSECTION_TITLE" then
      pos = i + 1
      break
    end
  end
  if not pos then
    for i, v in ipairs(menu) do
      if v == "CANCEL" then
        pos = i
        break
      end
    end
  end
  pos = pos or (#menu + 1)
  table.insert(menu, pos, "WGA_TARGET")
  table.insert(menu, pos + 1, "WGA_GUILD")
end

local function installLegacyMenus()
  if type(UnitPopupButtons) ~= "table" or type(UnitPopupMenus) ~= "table" then return end
  UnitPopupButtons.WGA_TARGET = { text = "wga 目标", dist = 0 }
  UnitPopupButtons.WGA_TRADE = UnitPopupButtons.WGA_TRADE or { text = "交易", dist = 0 }
  UnitPopupButtons.WGA_GUILD = UnitPopupButtons.WGA_GUILD or { text = "邀请到公会", dist = 0 }
  for _, which in ipairs(LEGACY_MENU_KEYS) do
    insertLegacyGroup(UnitPopupMenus[which])
  end
end

local clickHooked = false
local function hookLegacyClicks()
  if clickHooked then return end
  if type(hooksecurefunc) ~= "function" or type(UnitPopup_OnClick) ~= "function" then return end
  clickHooked = true
  hooksecurefunc("UnitPopup_OnClick", function(self)
    if not self then return end
    local value = self.value
    if value ~= "WGA_TARGET" and value ~= "WGA_GUILD" then return end
    local dropdown = UIDROPDOWNMENU_INIT_MENU
    local name = nameFromLegacyDropdown(dropdown)
    if not name then return end
    local unit = dropdown and readableString(dropdown.unit)
    if value == "WGA_TARGET" then doTarget(name, unit)
    else doGuildInvite(name) end
  end)
end

local openHooked = false
local function hookOpenMenu()
  if openHooked or type(hooksecurefunc) ~= "function" then return end
  if type(UnitPopupManager) == "table" and type(UnitPopupManager.OpenMenu) == "function" then
    openHooked = true
    hooksecurefunc(UnitPopupManager, "OpenMenu", function()
      installModernMenus()
      if type(Menu) == "table" and type(Menu.GetOpenMenuTags) == "function" then
        local ok, tags = pcall(Menu.GetOpenMenuTags)
        if ok and type(tags) == "table" then
          for _, tag in ipairs(tags) do
            registerTag(tag)
          end
        end
      end
    end)
  end
end

local retries = 0
local function tryInstall()
  retries = retries + 1
  local modernOk = installModernMenus()
  installLegacyMenus()
  hookLegacyClicks()
  hookOpenMenu()
  if (not modernOk or not openHooked) and retries < 25 and C_Timer and C_Timer.After then
    C_Timer.After(1, tryInstall)
  end
end

function WGA.InitChatTrade()
  tryInstall()
end

local f = CreateFrame and CreateFrame("Frame")
if f then
  f:RegisterEvent("PLAYER_LOGIN")
  f:RegisterEvent("ADDON_LOADED")
  f:RegisterEvent("TRADE_SHOW")
  f:RegisterEvent("TRADE_CLOSED")
  f:RegisterEvent("ITEM_LOCK_CHANGED")
  f:RegisterEvent("BAG_UPDATE_DELAYED")
  f:SetScript("OnEvent", function(_, event, name)
    if event == "TRADE_SHOW" then
      fillPendingTrade()
      showIncomingTradePopup()
      return
    end
    if event == "ITEM_LOCK_CHANGED" or event == "BAG_UPDATE_DELAYED" then
      if pendingFill then fillPendingTrade() end
      return
    end
    if event == "TRADE_CLOSED" then
      pendingFill = nil
      fillTries = 0
      fillDeadline = 0
      if tradePopup then tradePopup:Hide() end
      return
    end
    if event == "ADDON_LOADED" and name ~= "Blizzard_UnitPopup" and name ~= "Blizzard_Menu" and name ~= "WGA" then
      return
    end
    WGA.InitChatTrade()
    if event == "PLAYER_LOGIN" then
      pcall(ensureTradePopup)
    end
  end)
end

WGA.InitChatTrade()
