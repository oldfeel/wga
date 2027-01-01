--[[ 背包与商人扫描、拍卖价、按角色保存的勾选。 ]]

WGA = WGA or {}

local S = {}
WGA.BagScan = S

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

function S.secret(v)
  return isSecret(v)
end

function S.plainNumber(v)
  if v == nil or isSecret(v) then return nil end
  local ok, n = pcall(tonumber, v)
  if ok then return n end
  return nil
end

function S.say(msg)
  print("|cff33ff99WGA|r " .. tostring(msg))
end

function S.moneyText(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then return "0铜" end
  if WGA.EnchantFormatMoney then
    local text = WGA.EnchantFormatMoney(copper)
    if text and text ~= "—" then return text end
  end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "金" end
  if s > 0 then parts[#parts + 1] = s .. "银" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "铜" end
  return table.concat(parts, "")
end

function S.priceText(copper)
  copper = tonumber(copper)
  if not copper or copper <= 0 then return "无报价" end
  return S.moneyText(copper)
end

function S.inCombat()
  if type(UnitAffectingCombat) ~= "function" then return false end
  local ok, fighting = pcall(UnitAffectingCombat, "player")
  if not ok or isSecret(fighting) then return false end
  return fighting and true or false
end

function S.cursorBusy()
  if type(GetCursorInfo) ~= "function" then return false end
  local ok, kind = pcall(GetCursorInfo)
  return ok and kind ~= nil
end

function S.playerMoney()
  if type(GetMoney) ~= "function" then return 0 end
  local ok, n = pcall(GetMoney)
  n = ok and S.plainNumber(n) or nil
  return n or 0
end

function S.charKey()
  local name = UnitName and UnitName("player") or "unknown"
  local realm = GetRealmName and GetRealmName() or ""
  if isSecret(name) then name = "unknown" end
  if isSecret(realm) then realm = "" end
  return string.lower(tostring(name) .. "@" .. tostring(realm))
end

function S.ensureDB()
  WGADB = WGADB or {}
  if type(WGADB.merchant) ~= "table" then WGADB.merchant = {} end
  local db = WGADB.merchant
  if type(db.chars) ~= "table" then db.chars = {} end
  if db.discard_silver == nil then db.discard_silver = 15 end
  if db.sell_cat_marked == nil then db.sell_cat_marked = true end
  if db.sell_cat_checked == nil then db.sell_cat_checked = true end
  if db.de_cat_all == nil then db.de_cat_all = true end
  if db.de_cat_checked == nil then db.de_cat_checked = true end
  if db.discard_cat_rule == nil then db.discard_cat_rule = true end
  if db.discard_cat_checked == nil then db.discard_cat_checked = true end
  if db.buy_cat_bag == nil then db.buy_cat_bag = true end
  if db.discard_auto == nil then db.discard_auto = false end
  return db
end

function S.discardTitle()
  if S.catFlag("discard_auto", false) then return "自动丢弃" end
  return "一键丢弃"
end

function S.catFlag(key, defaultOn)
  local db = S.ensureDB()
  if db[key] == nil then return defaultOn and true or false end
  return db[key] and true or false
end

function S.setCatFlag(key, on)
  S.ensureDB()[key] = on and true or false
  return S.catFlag(key, false)
end

function S.charDB()
  local db = S.ensureDB()
  local key = S.charKey()
  if type(db.chars[key]) ~= "table" then db.chars[key] = {} end
  local c = db.chars[key]
  if type(c.sell) ~= "table" then c.sell = {} end
  if type(c.de) ~= "table" then c.de = {} end
  if type(c.discard) ~= "table" then c.discard = {} end
  if type(c.buy) ~= "table" then c.buy = {} end
  return c
end

function S.checked(kind, itemId)
  itemId = tonumber(itemId)
  if not itemId then return false end
  local c = S.charDB()
  local bag = c[kind]
  return bag and bag[itemId] and true or false
end

function S.setChecked(kind, itemId, on)
  itemId = tonumber(itemId)
  if not itemId then return end
  local c = S.charDB()
  if type(c[kind]) ~= "table" then c[kind] = {} end
  c[kind][itemId] = on and true or nil
end

function S.discardSilver()
  local n = tonumber(S.ensureDB().discard_silver) or 15
  if n < 0 then n = 0 end
  return n
end

function S.setDiscardSilver(n)
  n = tonumber(n)
  if not n or n < 0 then n = 0 end
  S.ensureDB().discard_silver = n
  return n
end

function S.buyEntry(itemId)
  itemId = tonumber(itemId)
  if not itemId then return nil end
  local buy = S.charDB().buy
  local row = buy[itemId] or buy[tostring(itemId)]
  if type(row) ~= "table" then return nil end
  return row
end

function S.setBuyEntry(itemId, qty, checked, name)
  itemId = tonumber(itemId)
  if not itemId then return end
  qty = math.max(1, math.floor(tonumber(qty) or 1))
  local buy = S.charDB().buy
  buy[itemId] = {
    qty = qty,
    checked = checked and true or false,
    name = name,
  }
end

function S.removeBuyEntry(itemId)
  itemId = tonumber(itemId)
  if not itemId then return end
  S.charDB().buy[itemId] = nil
end

function S.itemIdOf(link)
  if type(link) == "number" then return link end
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

local requestedAt = {}

function S.requestItem(itemId)
  itemId = tonumber(itemId)
  if not itemId then return end
  local now = (GetTime and GetTime()) or 0
  local last = requestedAt[itemId]
  if last and now - last < 2 then return end
  requestedAt[itemId] = now
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, itemId)
  end
end

function S.noteItemReady(itemId)
  itemId = tonumber(itemId)
  if itemId then requestedAt[itemId] = nil end
end

function S.itemInfo(linkOrId)
  if linkOrId == nil then return nil end
  local name, link, quality, ilvl, _, _, _, _, equipLoc, icon, sell, classID, _, bindType
  local fn = C_Item and C_Item.GetItemInfo
  if type(fn) == "function" then
    local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n = pcall(fn, linkOrId)
    if ok and a then
      name, link, quality, ilvl, equipLoc, icon, sell, classID, bindType = a, b, c, d, i, j, k, l, n
    end
  end
  if not name and type(GetItemInfo) == "function" then
    local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n = pcall(GetItemInfo, linkOrId)
    if ok and a then
      name, link, quality, ilvl, equipLoc, icon, sell, classID, bindType = a, b, c, d, i, j, k, l, n
    end
  end
  if not name then
    local id = S.itemIdOf(linkOrId)
    S.requestItem(id)
    return nil
  end
  if not classID or not equipLoc then
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(instant) == "function" then
      local ok, a, b, c, d, e, f = pcall(instant, link or linkOrId)
      if ok and type(a) == "table" then
        classID = classID or a.classID or a.itemClassID
        equipLoc = equipLoc or a.inventoryTypeName or a.equipLoc or a.itemEquipLoc
        icon = icon or a.icon or a.iconFileID
      elseif ok then
        -- 旧接口：itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subclassID
        equipLoc = equipLoc or d
        icon = icon or e
        classID = classID or f
      end
    end
  end
  return {
    name = name,
    link = link,
    quality = tonumber(quality),
    ilvl = tonumber(ilvl) or 0,
    equipLoc = equipLoc,
    icon = icon,
    sell = tonumber(sell) or 0,
    classID = tonumber(classID),
    bindType = tonumber(bindType),
    id = S.itemIdOf(link) or S.itemIdOf(linkOrId),
  }
end

local scanGen = 0
local ahCache = {}
local upgradeCache = {}

function S.markScanDirty()
  scanGen = scanGen + 1
  ahCache = {}
  upgradeCache = {}
end

local function readAhPrice(link, id)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if type(api) ~= "table" then return nil end
  if link and type(api.GetAuctionPriceByItemLink) == "function" then
    local ok, price = pcall(api.GetAuctionPriceByItemLink, "WGA", link)
    price = ok and tonumber(price) or nil
    if price and price > 0 then return price end
  end
  if id and type(api.GetAuctionPriceByItemID) == "function" then
    local ok, price = pcall(api.GetAuctionPriceByItemID, "WGA", id)
    price = ok and tonumber(price) or nil
    if price and price > 0 then return price end
  end
  return nil
end

function S.ahPrice(link, id)
  local key = tostring(link or "") .. ":" .. tostring(id or "")
  local hit = ahCache[key]
  if hit ~= nil then
    if hit == false then return nil end
    return hit
  end
  local price = readAhPrice(link, id)
  ahCache[key] = price or false
  return price
end

function S.isUpgrade(link)
  if not link or not WGA.UpgradeBagGain then return false end
  local hit = upgradeCache[link]
  if hit ~= nil then return hit end
  local gain = WGA.UpgradeBagGain(link)
  local yes = type(gain) == "number" and gain > 0
  upgradeCache[link] = yes
  return yes
end

function S.bagIds()
  local ids = {}
  local maxBag = tonumber(NUM_BAG_SLOTS) or 4
  if maxBag < 4 then maxBag = 4 end
  for bag = 0, maxBag do
    ids[#ids + 1] = bag
  end
  local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  reagent = tonumber(reagent)
  if reagent and reagent > maxBag then
    ids[#ids + 1] = reagent
  end
  return ids
end

function S.containerNumSlots(bag)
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

function S.containerInfo(bag, slot)
  if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" then return info end
  end
  if type(GetContainerItemInfo) == "function" then
    local ok, _, count, locked, quality, _, _, link, _, noValue, itemId = pcall(GetContainerItemInfo, bag, slot)
    if ok and (link or itemId) then
      return {
        stackCount = count,
        isLocked = locked,
        quality = quality,
        hyperlink = link,
        hasNoValue = noValue,
        itemID = itemId,
      }
    end
  end
  return nil
end

function S.isQuestSlot(bag, slot)
  if C_Container and type(C_Container.GetContainerItemQuestInfo) == "function" then
    local ok, info = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
    if ok and type(info) == "table" and (info.isQuestItem or info.questID) then
      return true
    end
  end
  if type(GetContainerItemQuestInfo) == "function" then
    local ok, a, b, c = pcall(GetContainerItemQuestInfo, bag, slot)
    if ok then
      if a == true or b == true or (type(b) == "number" and b > 0) or (type(c) == "number" and c > 0) then
        return true
      end
    end
  end
  return false
end

local bagSnap
local bagSnapGen = -1

function S.markBagsDirty()
  bagSnap = nil
  bagSnapGen = -1
  S.markScanDirty()
end

local function bagSnapshot()
  if bagSnap and bagSnapGen == scanGen then return bagSnap end
  local snap = {}
  local bags = S.bagIds()
  for i = 1, #bags do
    local bag = bags[i]
    local slots = S.containerNumSlots(bag)
    for slot = 1, slots do
      local info = S.containerInfo(bag, slot)
      if info and (info.itemID or info.hyperlink) then
        snap[#snap + 1] = { bag = bag, slot = slot, info = info }
      end
    end
  end
  bagSnap = snap
  bagSnapGen = scanGen
  return snap
end

function S.eachBagSlot(fn)
  local snap = bagSnapshot()
  for i = 1, #snap do
    local row = snap[i]
    fn(row.bag, row.slot, row.info)
  end
end

function S.freeSlots()
  local n = 0
  local bags = S.bagIds()
  for i = 1, #bags do
    local bag = bags[i]
    local slots = S.containerNumSlots(bag)
    for slot = 1, slots do
      local info = S.containerInfo(bag, slot)
      if not info or not (info.itemID or info.hyperlink) then
        n = n + 1
      end
    end
  end
  return n
end

function S.hasEnchanting()
  if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
    local a, b = GetProfessions()
    for _, idx in ipairs({ a, b }) do
      if idx then
        local ok, name, _, _, _, _, _, skillLine = pcall(GetProfessionInfo, idx)
        if ok then
          if tonumber(skillLine) == 333 then return true end
          if type(name) == "string" and (name:find("附魔", 1, true) or name:find("Enchant", 1, true)) then
            return true
          end
        end
      end
    end
  end
  if IsPlayerSpell then
    local ok, yes = pcall(IsPlayerSpell, 13262)
    if ok and yes then return true end
  end
  if IsSpellKnown then
    local ok, yes = pcall(IsSpellKnown, 13262)
    if ok and yes then return true end
  end
  return false
end

function S.disenchantSpell()
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, 13262)
    if ok and type(name) == "string" and name ~= "" then return 13262, name end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, 13262)
    if ok and type(name) == "string" and name ~= "" then return 13262, name end
    ok, name = pcall(GetSpellInfo, "分解")
    if ok and name then return 13262, "分解" end
    ok, name = pcall(GetSpellInfo, "Disenchant")
    if ok and name then return 13262, "Disenchant" end
  end
  return 13262, "分解"
end

local CATEGORY_ORDER = { "垃圾", "武器", "护甲", "消耗品", "材料", "配方", "其它" }

function S.bagCategory(item, quality)
  local q = tonumber(quality) or (item and item.quality)
  if q == 0 then return "垃圾" end
  local classID = item and tonumber(item.classID)
  if classID == 2 then return "武器" end
  if classID == 4 then return "护甲" end
  if classID == 0 then return "消耗品" end
  if classID == 7 then return "材料" end
  if classID == 9 then return "配方" end
  return "其它"
end

function S.bagCategoryOrder()
  return CATEGORY_ORDER
end

function S.canDisenchantItem(info, item)
  if not item then return false end
  local q = tonumber(info and info.quality) or item.quality
  if not q or q < 2 or q > 4 then return false end
  local classID = item.classID
  if classID ~= 2 and classID ~= 4 then return false end
  local loc = item.equipLoc
  if loc == "INVTYPE_BAG" or loc == "INVTYPE_BODY" or loc == "INVTYPE_TABARD" or loc == "INVTYPE_NON_EQUIP" then
    return false
  end
  return true
end

function S.disenchantValue(item)
  if not item or not WGA.DisenchantYield then return nil end
  local yields = WGA.DisenchantYield(item.quality, item.ilvl)
  if type(yields) ~= "table" then return nil end
  local total = 0
  for i = 1, #yields do
    local id, qty = yields[i][1], yields[i][2]
    local price = S.ahPrice(nil, id)
    if not price then return nil end
    total = total + price * (tonumber(qty) or 0)
  end
  if total <= 0 then return nil end
  return math.floor(total + 0.5)
end

function S.merchantOpen()
  if WGA.MerchantIsOpen then return WGA.MerchantIsOpen() end
  if MerchantFrame and MerchantFrame.IsShown then
    local ok, shown = pcall(MerchantFrame.IsShown, MerchantFrame)
    if ok and not isSecret(shown) then return shown and true or false end
  end
  return false
end

function S.merchantBusy()
  if WGA.MerchantBusy then return WGA.MerchantBusy() end
  return false
end

function S.useContainerItem(bag, slot)
  if C_Container and type(C_Container.UseContainerItem) == "function" then
    return pcall(C_Container.UseContainerItem, bag, slot)
  end
  if type(UseContainerItem) == "function" then
    return pcall(UseContainerItem, bag, slot)
  end
  return false
end

function S.pickupContainerItem(bag, slot)
  if C_Container and type(C_Container.PickupContainerItem) == "function" then
    return pcall(C_Container.PickupContainerItem, bag, slot)
  end
  if type(PickupContainerItem) == "function" then
    return pcall(PickupContainerItem, bag, slot)
  end
  return false
end

function S.deleteCursorItem()
  if C_Item and type(C_Item.DeleteCursorItem) == "function" then
    return pcall(C_Item.DeleteCursorItem)
  end
  if type(DeleteCursorItem) == "function" then
    return pcall(DeleteCursorItem)
  end
  return false
end

function S.clearCursor()
  if type(ClearCursor) == "function" then pcall(ClearCursor) end
end

function S.merchantItemCount()
  if C_MerchantFrame and C_MerchantFrame.GetNumItems then
    local ok, n = pcall(C_MerchantFrame.GetNumItems)
    if ok and tonumber(n) then return tonumber(n) end
  end
  if type(GetMerchantNumItems) == "function" then
    local ok, n = pcall(GetMerchantNumItems)
    if ok and tonumber(n) then return tonumber(n) end
  end
  return 0
end

function S.merchantItem(index)
  index = tonumber(index)
  if not index then return nil end
  local name, texture, price, stack, avail, purchasable, _, extended
  if type(GetMerchantItemInfo) == "function" then
    local ok, a, b, c, d, e, f, g, h = pcall(GetMerchantItemInfo, index)
    if ok then
      name, texture, price, stack, avail, purchasable, extended = a, b, c, d, e, f, h
    end
  end
  local link
  if type(GetMerchantItemLink) == "function" then
    local ok, l = pcall(GetMerchantItemLink, index)
    if ok then link = l end
  end
  local id
  if type(GetMerchantItemID) == "function" then
    local ok, n = pcall(GetMerchantItemID, index)
    if ok then id = tonumber(n) end
  end
  if not id then id = S.itemIdOf(link) end
  if not name and not id then return nil end
  return {
    index = index,
    name = name,
    icon = texture,
    price = tonumber(price) or 0,
    stack = math.max(1, tonumber(stack) or 1),
    avail = tonumber(avail),
    purchasable = purchasable and true or false,
    extended = extended and true or false,
    link = link,
    id = id,
  }
end

function S.buyMerchantItem(index, qty)
  qty = math.max(1, math.floor(tonumber(qty) or 1))
  if type(BuyMerchantItem) == "function" then
    return pcall(BuyMerchantItem, index, qty)
  end
  return false
end
