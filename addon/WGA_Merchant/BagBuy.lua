--[[ 商人购买清单：保存常买物品和数量，当前商人有货时再买。 ]]

WGA = WGA or {}

local S = WGA.BagScan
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

local function merchantGoods()
  local list = {}
  if not S.merchantOpen() then return list end
  local n = S.merchantItemCount()
  for i = 1, n do
    local item = S.merchantItem(i)
    if item and item.id and item.purchasable and not item.extended then
      list[#list + 1] = item
    end
  end
  return list
end

function WGA.BagBuyMerchantGoods()
  return merchantGoods()
end

function WGA.BagBuyAddFromMerchant()
  if not S.merchantOpen() then
    S.say("请先打开商人，再把货物加入购买清单")
    return
  end
  local goods = merchantGoods()
  local added = 0
  for i = 1, #goods do
    local item = goods[i]
    if not S.buyEntry(item.id) then
      S.setBuyEntry(item.id, 1, false, item.name)
      added = added + 1
    end
  end
  S.say(added > 0 and string.format("已加入 %d 件商人货物", added) or "当前商人货物已在清单里")
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

function WGA.BagBuyRows()
  local rows = {}
  local buy = S.charDB().buy
  local goodsById = {}
  if S.merchantOpen() then
    local goods = merchantGoods()
    for i = 1, #goods do
      goodsById[goods[i].id] = goods[i]
    end
  end

  local function push(itemId, entry, goods)
    itemId = tonumber(itemId)
    if not itemId or type(entry) ~= "table" then return end
    local item = S.itemInfo((goods and goods.link) or itemId)
    local name = (goods and goods.name) or (item and item.name) or entry.name or ("物品 " .. itemId)
    local price = goods and goods.price or (item and item.sell) or 0
    -- 商人购买价用货物标价；没开商人时没有购买价
    if goods then price = goods.price or 0 end
    rows[#rows + 1] = {
      id = itemId,
      name = name,
      link = (goods and goods.link) or (item and item.link),
      icon = (goods and goods.icon) or (item and item.icon),
      count = math.max(1, math.floor(tonumber(entry.qty) or 1)),
      vendor = goods and price or nil,
      buyPrice = goods and price or nil,
      ah = S.ahPrice((goods and goods.link) or (item and item.link), itemId),
      checked = entry.checked and true or false,
      index = goods and goods.index or nil,
      stack = goods and goods.stack or 1,
      avail = goods and goods.avail or nil,
      onMerchant = goods and true or false,
      category = item and S.bagCategory(item, item.quality) or "其它",
    }
  end

  if S.merchantOpen() then
    for id, entry in pairs(buy) do
      local itemId = tonumber(id)
      local goods = itemId and goodsById[itemId]
      if goods then push(itemId, entry, goods) end
    end
  else
    for id, entry in pairs(buy) do
      push(id, entry, nil)
    end
  end
  return rows
end

function WGA.BagBuySetQty(itemId, qty)
  local entry = S.buyEntry(itemId)
  if not entry then return end
  S.setBuyEntry(itemId, qty, entry.checked, entry.name)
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
    B.timer = false
    if token ~= B.token then return end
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
  if not S.merchantOpen() then
    finish("商人已关闭，购买没有完成")
    return
  end
  if S.inCombat() then
    finish("战斗中，购买已停止")
    return
  end
  if (S.merchantBusy and S.merchantBusy()) or (WGA.BagSellListActive and WGA.BagSellListActive()) then
    schedule(0.2)
    return
  end
  if B.waiting then return end
  if B.pending then
    B.pending = nil
  end
  local queue = B.queue
  if type(queue) ~= "table" or #queue == 0 then
    finish("购买完成")
    return
  end
  local want = table.remove(queue, 1)
  local goods = findGoods(want.id)
  if not goods then
    S.say((want.name or "物品") .. " 这个商人没有卖")
    schedule(0.05)
    return
  end
  local wantCount = math.max(1, math.floor(tonumber(want.count) or 1))
  local stack = math.max(1, goods.stack or 1)
  local buys = math.ceil(wantCount / stack)
  if goods.avail and goods.avail >= 0 and goods.avail < buys then
    buys = goods.avail
    S.say((goods.name or "物品") .. " 商人存量不足，只买现有数量")
  end
  if buys <= 0 then
    schedule(0.05)
    return
  end
  local cost = (goods.price or 0) * buys
  if cost > 0 and S.playerMoney() < cost then
    finish("金币不足，购买已停止")
    return
  end
  if not bagHasRoom(goods.id) then
    finish("背包已满，购买已停止")
    return
  end
  B.waiting = true
  B.pending = want
  local ok = S.buyMerchantItem(goods.index, buys)
  if not ok then
    B.waiting = false
    S.say("购买失败：" .. tostring(goods.name or want.id))
  end
  schedule(0.2)
end

local function startQueue(queue)
  if B.active or (WGA.BagSellListActive and WGA.BagSellListActive()) then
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
  if S.merchantBusy and S.merchantBusy() then
    S.say("商人正在修理或售卖，请稍后再买")
    return false
  end
  if type(queue) ~= "table" or #queue == 0 then
    S.say("没有要购买的物品")
    return false
  end
  B.token = (B.token or 0) + 1
  B.active = true
  B.waiting = false
  B.timer = false
  B.queue = queue
  B.pending = nil
  WGA.BagBuyStep()
  return true
end

function WGA.BagBuyChecked()
  local rows = WGA.BagBuyRows()
  local queue = {}
  for i = 1, #rows do
    if rows[i].checked and rows[i].onMerchant then
      queue[#queue + 1] = rows[i]
    end
  end
  return startQueue(queue)
end

function WGA.BagBuyOne(itemId)
  local rows = WGA.BagBuyRows()
  for i = 1, #rows do
    if rows[i].id == tonumber(itemId) then
      return startQueue({ rows[i] })
    end
  end
  S.say("清单里没有这件物品")
  return false
end

function WGA.BagBuyStop(reason)
  if B.active then
    B.token = (B.token or 0) + 1
    finish(reason or "购买已停止")
  end
end

function WGA.BagBuyOnBag()
  if not B.active then return end
  B.waiting = false
  WGA.BagBuyStep()
end
