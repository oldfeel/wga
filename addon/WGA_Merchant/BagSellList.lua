--[[ 清单出售：商人打开后按勾选或单件卖出。与自动卖灰互斥。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local L = {
  active = false,
  waiting = false,
  timer = false,
  token = 0,
  queue = nil,
  pending = nil,
  tries = 0,
  soldQty = 0,
  soldCopper = 0,
  moneyBefore = nil,
  onDone = nil,
}

function WGA.BagSellListActive()
  return L.active and true or false
end

function WGA.BagSellListBusy()
  return (L.active or L.autoWaiting) and true or false
end

local function say(msg)
  S.say(msg)
end

function WGA.BagSellRows()
  local rows, pending = {}, false
  local protectedItems, err = S.sellProtectedItems()
  if not protectedItems then return rows, false, err end
  S.eachBagSlot(function(bag, slot, info)
    if S.isQuestSlot(bag, slot) then return end
    if info.hasNoValue then return end
    local itemId = tonumber(info.itemID) or S.itemIdOf(info.hyperlink)
    if itemId and protectedItems[itemId] then return end
    if itemId and S.isSellIgnored(itemId) then return end
    local selected = itemId and S.checked("sell", itemId)
    local grayPossible = WGA.MerchantOn and WGA.MerchantOn("sell_gray")
      and (tonumber(info.quality) == nil or tonumber(info.quality) == 0)
    if info.isLocked then
      if selected or grayPossible then pending = true end
      return
    end
    local item = S.itemInfo(info.hyperlink or itemId)
    if not item then
      S.requestItem(itemId)
      if selected or grayPossible then pending = true end
      return
    end
    itemId = item.id or itemId
    if not itemId or protectedItems[itemId] or S.isSellIgnored(itemId) then return end
    if (item.sell or 0) <= 0 then return end
    if item.bindType == 4 then return end
    local count = tonumber(info.stackCount) or 1
    local upgrade = S.isUpgrade(item.link or info.hyperlink)
    local quality = item.quality or tonumber(info.quality)
    local autoGray = quality == 0 and WGA.MerchantOn and WGA.MerchantOn("sell_gray")
    rows[#rows + 1] = {
      bag = bag,
      slot = slot,
      id = item.id or itemId,
      name = item.name,
      link = item.link or info.hyperlink,
      icon = item.icon or info.iconFileID,
      count = count,
      quality = quality,
      classID = item.classID,
      category = S.bagCategory(item, item.quality or info.quality),
      vendor = (item.sell or 0) * count,
      vendorUnit = item.sell or 0,
      ah = S.ahPrice(item.link or info.hyperlink, item.id or itemId),
      upgrade = upgrade,
      autoGray = autoGray and true or false,
      checked = autoGray or S.checked("sell", itemId),
    }
  end)
  return rows, pending
end

local function refreshIgnored()
  if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

function WGA.BagSellIgnoredRows()
  return S.ignoredRows("sell")
end

function WGA.BagSellIgnore(itemId, name, category)
  itemId = tonumber(itemId)
  if not itemId then S.say("无法忽略：物品 ID 不可用"); return false end
  S.ignoredStore("sell")[itemId] = { name = tostring(name or ""), category = tostring(category or "") }
  S.setChecked("sell", itemId, false)
  refreshIgnored()
  S.say("已加入出售忽略列表")
  return true
end

function WGA.BagSellRestoreIgnore(itemId)
  itemId = tonumber(itemId)
  if not itemId then S.say("无法恢复：物品 ID 不可用"); return false end
  S.ignoredStore("sell")[itemId] = nil
  refreshIgnored()
  S.say("已从出售忽略列表恢复")
  return true
end

local function slotStillHas(sale)
  if not sale then return false end
  local info = S.containerInfo(sale.bag, sale.slot)
  if not info then return false end
  local itemId = tonumber(info.itemID)
  if sale.itemId and itemId and itemId ~= sale.itemId then return false end
  return (info.itemID or info.hyperlink) and true or false
end

local function finish(reason)
  if not L.active then return end
  L.active = false
  L.waiting = false
  L.pending = nil
  L.queue = nil
  local qty = tonumber(L.soldQty) or 0
  local gained = tonumber(L.soldCopper) or 0
  if gained <= 0 then
    local nowMoney = S.playerMoney()
    local before = tonumber(L.moneyBefore)
    if nowMoney and before then gained = nowMoney - before end
  end
  if reason then
    say(reason)
  elseif qty <= 0 then
    say("没有卖出物品")
  else
    say(string.format("清单出售 %d 件，获得 %s", qty, S.moneyText(gained)))
  end
  if L.onDone then
    local cb = L.onDone
    L.onDone = nil
    pcall(cb)
  end
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

local function schedule(delay)
  if L.timer then return end
  L.timer = true
  local token = L.token
  local function later()
    L.timer = false
    if token ~= L.token then return end
    L.waiting = false
    WGA.BagSellListStep()
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(delay or 0.12, later)
  else
    later()
  end
end

local function nextQueued(protectedItems)
  local queue = L.queue
  if type(queue) ~= "table" then return nil end
  while #queue > 0 do
    local want = table.remove(queue, 1)
    local info = S.containerInfo(want.bag, want.slot)
    if info and (info.itemID or info.hyperlink) and not info.isLocked then
      local itemId = tonumber(info.itemID)
      if not protectedItems[itemId or want.itemId] and not S.isSellIgnored(itemId or want.itemId)
        and (not want.itemId or not itemId or itemId == want.itemId) then
        return want, info
      end
    end
  end
  return nil
end

function WGA.BagSellListStep()
  if not L.active then return end
  if L.automatic and not WGA.MerchantOn("auto_sell") then
    finish("自动出售已关闭，清单出售已停止")
    return
  end
  if not S.merchantOpen() then
    finish("商人已关闭，清单出售没有完成")
    return
  end
  if S.inCombat() then
    finish("战斗中，清单出售已停止")
    return
  end
  if WGA.MerchantGraySellActive and WGA.MerchantGraySellActive() then
    schedule(0.2)
    return
  end
  if L.waiting then return end
  if S.cursorBusy() then
    L.tries = (L.tries or 0) + 1
    if L.tries > 25 then
      finish("光标占用，清单出售已停止")
      return
    end
    schedule(0.15)
    return
  end
  if L.pending then
    if slotStillHas(L.pending) then
      L.tries = (L.tries or 0) + 1
      if L.tries > 25 then
        L.pending = nil
        finish("有物品没有卖掉，清单出售已停止")
        return
      end
      schedule(0.15)
      return
    end
    L.soldQty = (L.soldQty or 0) + (L.pending.count or 1)
    L.soldCopper = (L.soldCopper or 0) + (L.pending.value or 0)
    L.pending = nil
  end

  local protectedItems, readError = S.sellProtectedItems()
  if not protectedItems then
    finish(readError .. "，清单出售已停止")
    return
  end
  local want, info = nextQueued(protectedItems)
  if not want then
    finish()
    return
  end
  local count = tonumber(info.stackCount) or 1
  local item = S.itemInfo(info.hyperlink or info.itemID)
  local unit = item and item.sell or 0
  L.waiting = true
  L.tries = 0
  L.pending = {
    bag = want.bag,
    slot = want.slot,
    itemId = tonumber(info.itemID),
    count = count,
    value = unit * count,
  }
  local ok = S.useContainerItem(want.bag, want.slot)
  if not ok then
    L.pending = nil
    L.waiting = false
  end
  schedule(0.15)
end

function WGA.BagSellListOnBag()
  if not L.active then return end
  L.waiting = false
  WGA.BagSellListStep()
end

local function collectTargets(onlyChecked, one)
  local rows, pending, err = WGA.BagSellRows()
  local queue = {}
  for i = 1, #rows do
    local row = rows[i]
    local take = false
    if one then
      take = row.bag == one.bag and row.slot == one.slot
    elseif onlyChecked then
      take = row.checked and true or false
    end
    if take then
      queue[#queue + 1] = { bag = row.bag, slot = row.slot, itemId = row.id }
    end
  end
  return queue, pending, err
end

local function startQueue(queue, automatic)
  if L.active then
    say("正在出售，请稍候")
    return false
  end
  if not S.merchantOpen() then
    say("请先打开商人再出售")
    return false
  end
  if S.inCombat() then
    say("战斗中不能出售")
    return false
  end
  if WGA.MerchantGraySellActive and WGA.MerchantGraySellActive() then
    say("正在自动售卖灰色垃圾，结束后再卖清单")
    return false
  end
  if S.merchantBusy and S.merchantBusy() then
    say("商人正在处理，请稍后再出售")
    return false
  end
  if type(queue) ~= "table" or #queue == 0 then
    say("没有要出售的物品")
    return false
  end
  L.token = (L.token or 0) + 1
  L.active = true
  L.automatic = automatic and true or false
  L.waiting = false
  L.timer = false
  L.queue = queue
  L.pending = nil
  L.tries = 0
  L.soldQty = 0
  L.soldCopper = 0
  L.moneyBefore = S.playerMoney()
  WGA.BagSellListStep()
  return true
end

function WGA.BagSellChecked()
  if L.autoWaiting then WGA.BagSellAutoStop() end
  local queue, _, err = collectTargets(true)
  if err then return false end
  return startQueue(queue)
end

function WGA.BagSellAuto()
  local queue, pending, err = collectTargets(true)
  if err then return false end
  if pending then
    if not C_Timer or type(C_Timer.After) ~= "function" then
      say("物品信息未就绪，自动出售未开始")
      return false
    end
    L.autoWaiting = true
    L.autoTries = 0
    L.autoToken = (L.autoToken or 0) + 1
    local token = L.autoToken
    local function retry()
      if token ~= L.autoToken or not L.autoWaiting then return end
      if not S.merchantOpen() or not WGA.MerchantOn("auto_sell") then
        L.autoWaiting = false
        return
      end
      S.markBagsDirty()
      local ready, stillPending, readError = collectTargets(true)
      if readError then L.autoWaiting = false; return end
      if not stillPending then
        L.autoWaiting = false
        if #ready > 0 then startQueue(ready, true) end
      else
        L.autoTries = L.autoTries + 1
        if L.autoTries >= 25 then
          L.autoWaiting = false
          say("物品信息未就绪，自动出售未开始")
        else
          C_Timer.After(0.2, retry)
        end
      end
    end
    C_Timer.After(0.2, retry)
    return true
  end
  if #queue == 0 then return false end
  return startQueue(queue, true)
end

function WGA.BagSellAutoStop(reason)
  if L.autoWaiting then
    L.autoWaiting = false
    L.autoToken = (L.autoToken or 0) + 1
  end
  if L.active and L.automatic then
    L.token = (L.token or 0) + 1
    finish(reason or "自动出售已关闭，清单出售已停止")
  end
end

function WGA.BagSellOne(bag, slot)
  if L.autoWaiting then WGA.BagSellAutoStop() end
  local queue, _, err = collectTargets(false, { bag = bag, slot = slot })
  if err then return false end
  return startQueue(queue)
end

function WGA.BagSellListStop(reason)
  if L.active then
    L.token = (L.token or 0) + 1
    finish(reason or "清单出售已停止")
  end
end
