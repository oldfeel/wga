--[[ 商人购买清单：保存常买物品和数量，当前商人有货时再买。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local AMMO = {
  { 2512, "劣质箭", "弹药" }, { 2515, "锋利的箭", "弹药" },
  { 3030, "锐锋箭", "弹药" }, { 11285, "锯齿箭", "弹药" },
  { 2516, "轻弹丸", "弹药" }, { 2519, "重弹丸", "弹药" },
  { 3033, "实心子弹", "弹药" }, { 11284, "精准弹丸", "弹药" },
}
local CLASS_SUPPLIES = {
  DRUID = {
    { 17021, "野生浆果", "施法材料" }, { 17026, "野生棘根草", "施法材料" },
    { 17034, "枫树种子", "施法材料" }, { 17035, "荆棘种子", "施法材料" },
    { 17036, "灰木种子", "施法材料" }, { 17037, "角树种子", "施法材料" },
    { 17038, "铁木种子", "施法材料" },
  },
  MAGE = {
    { 17020, "魔粉", "施法材料" }, { 17031, "传送符文", "施法材料" },
    { 17032, "传送门符文", "施法材料" },
  },
  PALADIN = {
    { 17033, "神圣符印", "施法材料" }, { 21177, "王者印记", "施法材料" },
  },
  PRIEST = {
    { 17028, "圣洁蜡烛", "施法材料" }, { 17029, "神圣蜡烛", "施法材料" },
  },
  ROGUE = {
    { 5140, "闪光粉", "施法材料" },
    { 2928, "蚀骨灰", "毒药材料" }, { 2930, "痛苦精华", "毒药材料" },
    { 5173, "丧命草", "毒药材料" }, { 8924, "堕落之尘", "毒药材料" },
    { 8923, "苦楚精华", "毒药材料" }, { 3371, "空瓶", "毒药材料" },
    { 3372, "铅瓶", "毒药材料" }, { 8925, "水晶瓶", "毒药材料" },
  },
  SHAMAN = { { 17030, "十字章", "施法材料" } },
  WARLOCK = {
    { 5565, "地狱火石", "施法材料" }, { 16583, "恶魔雕像", "施法材料" },
  },
}
local classWarning = false

local function suggestedSupplies()
  local _, class
  if type(UnitClass) == "function" then _, class = UnitClass("player") end
  if type(class) ~= "string" then
    if not classWarning then
      classWarning = true
      S.say("无法读取当前职业，购买建议暂不可用")
    end
    return {}
  end
  local suggestions = {}
  for _, item in ipairs(CLASS_SUPPLIES[class] or {}) do suggestions[#suggestions + 1] = item end
  if class == "HUNTER" or class == "WARRIOR" or class == "ROGUE" then
    for _, item in ipairs(AMMO) do suggestions[#suggestions + 1] = item end
  end
  return suggestions
end

local B = {
  active = false,
  waiting = false,
  timer = false,
  token = 0,
  queue = nil,
  pending = nil,
  tries = 0,
}

function WGA.BagBuyActive()
  return B.active and true or false
end

local goodsWarning = false

local function merchantGoods()
  local list = {}
  if not S.merchantOpen() then goodsWarning = false; return list end
  local n = S.merchantItemCount()
  local incomplete = n == nil
  for i = 1, n or 0 do
    local item = S.merchantItem(i)
    if not item then
      incomplete = true
    elseif item.purchasable and not item.extended then
      if item.id then list[#list + 1] = item else incomplete = true end
    end
  end
  if incomplete and not goodsWarning then
    S.say("部分商人货物尚未加载或无法读取，请稍后重试")
    goodsWarning = true
  elseif not incomplete then
    goodsWarning = false
  end
  return list, incomplete
end

function WGA.BagBuyMerchantGoods()
  return merchantGoods()
end

function WGA.BagBuyAddFromMerchant()
  if not S.merchantOpen() then
    S.say("请先打开商人，再把货物加入购买清单")
    return
  end
  local goods, incomplete = merchantGoods()
  local added = 0
  for i = 1, #goods do
    local item = goods[i]
    if not S.buyEntry(item.id) then
      S.setBuyEntry(item.id, 1, false, item.name)
      added = added + 1
    end
  end
  local message
  if added > 0 then
    message = string.format("已加入 %d 件商人货物", added)
    if incomplete then message = message .. "；部分货物尚未加载" end
  elseif incomplete then
    message = "商人货物尚未全部加载，请稍后重试"
  elseif #goods == 0 then
    message = "当前没有可购买的普通商人货物，或货物尚未加载"
  else
    message = "当前商人货物已在清单里"
  end
  S.say(message)
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

function WGA.BagBuyRows()
  local rows = {}
  local buy = S.charDB().buy
  local suggestions = suggestedSupplies()
  local suggestedById = {}
  for _, item in ipairs(suggestions) do suggestedById[item[1]] = item end
  local goodsById, goods, incomplete = {}, {}, false
  if S.merchantOpen() then
    goods, incomplete = merchantGoods()
    for i = 1, #goods do
      goodsById[goods[i].id] = goods[i]
    end
  end

  local function push(itemId, entry, goods)
    itemId = tonumber(itemId)
    if not itemId or type(entry) ~= "table" then return end
    local item = S.itemInfo((goods and goods.link) or itemId)
    local suggestion = suggestedById[itemId]
    local name = (goods and goods.name) or (item and item.name) or entry.name
      or (suggestion and suggestion[2]) or ("物品 " .. itemId)
    local price = goods and goods.price or (item and item.sell) or 0
    -- 商人购买价用货物标价；没开商人时没有购买价
    if goods then price = goods.price or 0 end
    rows[#rows + 1] = {
      id = itemId,
      name = name,
      link = (goods and goods.link) or (item and item.link),
      icon = (goods and goods.icon) or (item and item.icon),
      quality = item and item.quality,
      count = math.max(1, math.floor(tonumber(entry.qty) or 1)),
      vendor = goods and price or nil,
      buyPrice = goods and price or nil,
      ah = S.ahPrice((goods and goods.link) or (item and item.link), itemId),
      checked = entry.checked and true or false,
      index = goods and goods.index or nil,
      stack = goods and goods.stack or 1,
      avail = goods and goods.avail or nil,
      onMerchant = goods and true or false,
      category = (suggestion and suggestion[3]) or (item and S.bagCategory(item, item.quality)) or "其它",
    }
  end

  local seen = {}
  for id in pairs(buy) do
    local itemId = tonumber(id)
    local entry = itemId and S.buyEntry(itemId)
    if entry and not seen[itemId] then
      seen[itemId] = true
      push(itemId, entry, goodsById[itemId])
    end
  end
  for _, item in ipairs(suggestions) do
    local itemId = item[1]
    if not seen[itemId] then
      seen[itemId] = true
      push(itemId, { qty = 1, checked = false }, goodsById[itemId])
    end
  end
  for _, item in ipairs(goods) do
    if not seen[item.id] then
      seen[item.id] = true
      push(item.id, { qty = 1, checked = false }, item)
    end
  end
  return rows, incomplete
end

function WGA.BagBuySetQty(itemId, qty)
  local entry = S.buyEntry(itemId)
  S.setBuyEntry(itemId, qty, entry and entry.checked, entry and entry.name)
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

function WGA.BagBuySetChecked(itemId, on)
  local entry = S.buyEntry(itemId)
  if not entry then
    S.setBuyEntry(itemId, 1, on)
  else
    S.setBuyEntry(itemId, entry.qty, on, entry.name)
  end
end

local function bagHasRoom(itemId)
  if S.freeSlots() > 0 then return true end
  local found = false
  S.eachBagSlot(function(_, _, info)
    if tonumber(info.itemID) == itemId then found = true end
  end)
  return found
end

local function finish(msg)
  B.active = false
  B.waiting = false
  B.timer = false
  B.queue = nil
  B.pending = nil
  if msg then S.say(msg) end
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

local function schedule(delay)
  if B.timer then return end
  B.timer = true
  local token = B.token
  local function later()
    if token ~= B.token then return end
    B.timer = false
    B.waiting = false
    WGA.BagBuyStep()
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(delay or 0.15, later)
  else
    later()
  end
end

local function findGoods(itemId)
  local goods = merchantGoods()
  for i = 1, #goods do
    if goods[i].id == itemId then return goods[i] end
  end
  return nil
end

function WGA.BagBuyStep()
  if not B.active then return end
  if B.automatic and (not WGA.BagProcessingOn() or not WGA.MerchantOn("auto_buy")) then
    finish("自动购买已关闭，购买已停止")
    return
  end
  if not S.merchantOpen() then
    finish("商人已关闭，购买没有完成")
    return
  end
  if S.inCombat() then
    finish("战斗中，购买已停止")
    return
  end
  if (S.merchantBusy and S.merchantBusy()) or (WGA.BagSellListBusy and WGA.BagSellListBusy())
    or (WGA.BagSellListActive and WGA.BagSellListActive()) then
    schedule(0.2)
    return
  end
  if B.waiting then return end
  if B.pending then
    local count = S.bagItemCount(B.pending.id)
    if not count then
      finish("无法读取背包数量，购买已停止，请检查已购买物品")
      return
    end
    if count - B.pending.before < B.pending.quantity then
      B.tries = (B.tries or 0) + 1
      if B.tries >= 15 then
        finish("未能确认购买数量，购买已停止，请检查背包")
      else
        schedule(0.2)
      end
      return
    end
    B.tries = 0
    B.pending = nil
  end
  local queue = B.queue
  if type(queue) ~= "table" or #queue == 0 then
    finish("购买完成")
    return
  end
  local want = table.remove(queue, 1)
  if B.automatic then
    local entry = S.buyEntry(want.id)
    if not entry or not entry.checked then
      schedule(0.05)
      return
    end
  end
  local goods = findGoods(want.id)
  if not goods then
    S.say((want.name or "物品") .. " 这个商人没有卖")
    schedule(0.05)
    return
  end
  local wantCount = math.max(1, math.floor(tonumber(want.count) or 1))
  local stack = math.max(1, goods.stack or 1)
  local remaining = want.remaining or math.ceil(wantCount / stack) * stack
  if goods.avail and goods.avail >= 0 and goods.avail < remaining then
    remaining = math.floor(goods.avail / stack) * stack
    S.say((goods.name or "物品") .. " 商人存量不足，只买现有数量")
  end
  if remaining <= 0 then
    schedule(0.05)
    return
  end
  local maxItems = stack
  if type(GetMerchantItemMaxStack) == "function" then
    local ok, limit = pcall(GetMerchantItemMaxStack, goods.index)
    if not ok or S.secret and S.secret(limit) or type(limit) ~= "number" or limit < stack then
      finish("无法读取商人单次购买上限，购买已停止")
      return
    end
    maxItems = math.floor(limit / stack) * stack
  end
  local quantity = math.min(remaining, maxItems)
  local cost = (goods.price or 0) * (quantity / stack)
  if cost > 0 and S.playerMoney() < cost then
    finish("金币不足，购买已停止")
    return
  end
  if not bagHasRoom(goods.id) then
    finish("背包已满，购买已停止")
    return
  end
  local before = S.bagItemCount(goods.id)
  if not before then
    finish("无法读取背包数量，购买已停止")
    return
  end
  B.waiting = true
  B.tries = 0
  B.pending = { id = goods.id, before = before, quantity = quantity }
  local ok = S.buyMerchantItem(goods.index, quantity)
  if not ok then
    B.waiting = false
    finish("购买失败：" .. tostring(goods.name or want.id))
    return
  end
  want.remaining = remaining - quantity
  if want.remaining > 0 then
    table.insert(queue, 1, want)
  end
  schedule(0.2)
end

local function startQueue(queue, automatic)
  if B.active or (not automatic and WGA.BagSellListBusy and WGA.BagSellListBusy())
    or (not automatic and WGA.BagSellListActive and WGA.BagSellListActive()) then
    S.say("正在处理商人操作，请稍候")
    return false
  end
  if not S.merchantOpen() then
    S.say("请先打开商人再购买")
    return false
  end
  if S.inCombat() then
    S.say("战斗中不能购买")
    return false
  end
  if not automatic and S.merchantBusy and S.merchantBusy() then
    S.say("商人正在修理或售卖，请稍后再买")
    return false
  end
  if type(queue) ~= "table" or #queue == 0 then
    S.say("没有要购买的物品")
    return false
  end
  B.token = (B.token or 0) + 1
  B.active = true
  B.automatic = automatic and true or false
  B.waiting = false
  B.timer = false
  B.queue = queue
  B.pending = nil
  WGA.BagBuyStep()
  return true
end

function WGA.BagBuyAuto()
  if not WGA.BagProcessingOn() or not WGA.MerchantOn("auto_buy") or not S.merchantOpen() then return false end
  local selected = false
  for _, entry in pairs(S.charDB().buy) do
    if type(entry) == "table" and entry.checked then selected = true; break end
  end
  if not selected then return false end
  B.autoToken = (B.autoToken or 0) + 1
  local token, tries = B.autoToken, 0
  B.autoWaiting = true
  local function attempt()
    if token ~= B.autoToken or not B.autoWaiting then return end
    if not WGA.BagProcessingOn() or not WGA.MerchantOn("auto_buy") or not S.merchantOpen() then
      B.autoWaiting = false
      return
    end
    local rows, incomplete = WGA.BagBuyRows()
    if incomplete or S.merchantItemCount() == 0 then
      tries = tries + 1
      if tries >= 25 or not C_Timer or type(C_Timer.After) ~= "function" then
        B.autoWaiting = false
        S.say("商人货物未就绪，自动购买未开始")
      else
        C_Timer.After(0.2, attempt)
      end
      return
    end
    B.autoWaiting = false
    local queue = {}
    for _, row in ipairs(rows) do
      if row.checked and row.onMerchant then queue[#queue + 1] = row end
    end
    if #queue > 0 then startQueue(queue, true) end
  end
  attempt()
  return true
end

function WGA.BagBuyChecked()
  if B.autoWaiting then WGA.BagBuyAutoStop() end
  local rows = WGA.BagBuyRows()
  local queue = {}
  local unavailable = false
  for i = 1, #rows do
    if rows[i].checked then
      if rows[i].onMerchant then queue[#queue + 1] = rows[i]
      else unavailable = true end
    end
  end
  if S.merchantOpen() and unavailable then
    if #queue == 0 then
      S.say("当前商人没有出售已选物品")
      return false
    end
    S.say("当前商人未出售的已选物品将跳过")
  end
  return startQueue(queue)
end

function WGA.BagBuyOne(itemId)
  if B.autoWaiting then WGA.BagBuyAutoStop() end
  local rows = WGA.BagBuyRows()
  for i = 1, #rows do
    if rows[i].id == tonumber(itemId) then
      if S.merchantOpen() and not rows[i].onMerchant then
        S.say("当前商人没有出售 " .. tostring(rows[i].name or itemId))
        return false
      end
      return startQueue({ rows[i] })
    end
  end
  S.say("清单里没有这件物品")
  return false
end

function WGA.BagBuyStop(reason)
  if B.autoWaiting then
    B.autoWaiting = false
    B.autoToken = (B.autoToken or 0) + 1
  end
  if B.active then
    B.token = (B.token or 0) + 1
    finish(reason or "购买已停止")
  end
end

function WGA.BagBuyAutoStop()
  if B.autoWaiting or (B.active and B.automatic) then
    WGA.BagBuyStop("自动购买已关闭，购买已停止")
  end
end

function WGA.BagBuyOnBag()
  if not B.active then return end
  B.waiting = false
  WGA.BagBuyStep()
end
