--[[ 打开商人时：按设置自动修理，并只卖灰色非任务垃圾 ]]

local M = {}

local function ensureDB()
  WGADB = WGADB or {}
  if type(WGADB.merchant) ~= "table" then
    WGADB.merchant = {}
  end
  local db = WGADB.merchant
  if db.repair == nil then db.repair = false end
  if db.guild_repair == nil then db.guild_repair = false end
  if db.sell_gray == nil then db.sell_gray = false end
  if db.auto_sell == nil then db.auto_sell = false end
  if db.auto_buy == nil then db.auto_buy = false end
  if db.bag_processing == nil then db.bag_processing = true end
  return db
end

function WGA.BagProcessingOn()
  return ensureDB().bag_processing and true or false
end

function WGA.SetBagProcessing(on)
  local db = ensureDB()
  if type(InCombatLockdown) == "function" and InCombatLockdown() then
    print("|cffff6666WGA|r 战斗中不能更改背包处理设置")
    return db.bag_processing
  end
  db.bag_processing = on and true or false
  if not on and M.stopBagProcessing then M.stopBagProcessing() end
  if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
  if WGA.RefreshBagListEntries then WGA.RefreshBagListEntries() end
  if WGA.RefreshSettingsPanel then WGA.RefreshSettingsPanel() end
  return db.bag_processing
end

function WGA.MerchantOn(key)
  local db = ensureDB()
  if key == "repair" or key == "guild_repair" or key == "sell_gray" or key == "auto_sell" or key == "auto_buy" then
    return db[key] and true or false
  end
  return false
end

function WGA.SetMerchant(key, on)
  local db = ensureDB()
  if key ~= "repair" and key ~= "guild_repair" and key ~= "sell_gray" and key ~= "auto_sell" and key ~= "auto_buy" then
    return false
  end
  db[key] = on and true or false
  if key == "auto_sell" and not on and WGA.BagSellAutoStop then WGA.BagSellAutoStop() end
  if key == "auto_buy" and not on and WGA.BagBuyAutoStop then WGA.BagBuyAutoStop() end
  return db[key]
end

function M.tryPrintSummary()
  if M.summaryPrinted then return end
  local wantRepair = WGA.MerchantOn("repair")
  local wantSell = WGA.BagProcessingOn() and WGA.MerchantOn("auto_sell") and WGA.MerchantOn("sell_gray")
  if not wantRepair and not wantSell then return end
  if wantRepair and not M.repairSettled then return end
  if wantSell and not M.sellSettled then return end
  M.summaryPrinted = true
  print("|cff33ff99WGA|r 商人摘要")
  if wantRepair then
    print("  修理：" .. tostring(M.repairSummary or "没有结果"))
  end
  if wantSell then
    print("  售卖：" .. tostring(M.sellSummary or "没有结果"))
  end
end

function M.settleRepair(text)
  if M.repairSettled then return end
  M.repairSettled = true
  M.repairDone = true
  M.repairSummary = text
  M.tryPrintSummary()
  if M.tryStartAutoList then M.tryStartAutoList() end
end

function M.settleSell(text)
  if M.sellSettled then return end
  M.sellSettled = true
  M.sellSummary = text
  M.tryPrintSummary()
  if M.tryStartAutoList then M.tryStartAutoList() end
end

local function moneyText(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then return "0铜" end
  if WGA.EnchantFormatMoney then
    local text = WGA.EnchantFormatMoney(copper)
    if text and text ~= "—" then return text end
  end
  return tostring(copper) .. "铜"
end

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

local function plainNumber(v)
  if v == nil or isSecret(v) then return nil end
  local ok, n = pcall(tonumber, v)
  if ok then return n end
  return nil
end

local function plainFlag(v)
  if v == nil or isSecret(v) then return false end
  return v and true or false
end

local function playerMoney()
  if type(GetMoney) ~= "function" then return nil end
  local ok, n = pcall(GetMoney)
  if not ok then return nil end
  return plainNumber(n)
end

local function merchantShown()
  if M.open then return true end
  if MerchantFrame and MerchantFrame.IsShown then
    local ok, shown = pcall(MerchantFrame.IsShown, MerchantFrame)
    if ok and not isSecret(shown) then return shown and true or false end
  end
  return false
end

local function inCombat()
  if type(UnitAffectingCombat) ~= "function" then return false end
  local ok, fighting = pcall(UnitAffectingCombat, "player")
  if not ok or isSecret(fighting) then return false end
  return fighting and true or false
end

local function repairCost()
  if type(GetRepairAllCost) ~= "function" then return nil, false end
  local ok, cost, canRepair = pcall(GetRepairAllCost)
  if not ok then return nil, false end
  return plainNumber(cost), plainFlag(canRepair)
end

local function canMerchantRepair()
  if type(CanMerchantRepair) == "function" then
    local ok, can = pcall(CanMerchantRepair)
    if ok and not isSecret(can) then return can and true or false end
  end
  local _, can = repairCost()
  return can
end

local function canGuildRepair()
  if type(CanGuildBankRepair) ~= "function" then return false end
  local ok, can = pcall(CanGuildBankRepair)
  if not ok then return false end
  return plainFlag(can)
end

local function repairAll(useGuild)
  if type(RepairAllItems) ~= "function" then return false end
  local ok
  if useGuild then
    -- Forever 上的自动修理用 1 表示走公会资金
    ok = pcall(RepairAllItems, 1)
    if not ok then ok = pcall(RepairAllItems, true) end
  else
    ok = pcall(RepairAllItems)
  end
  return ok and true or false
end

function M.repair()
  if M.repairDone then return true end
  if not WGA.MerchantOn("repair") then
    M.settleRepair(nil)
    return true
  end
  if not merchantShown() or inCombat() then return false end
  -- 商人刚打开时，能否修理和费用可能还没就绪，留给后面的重试
  if not canMerchantRepair() then return false end
  local cost = repairCost()
  if cost == nil then return false end
  -- 费用还是 0 时再等一会儿：商人刚打开，耐久费用可能尚未写上
  if cost <= 0 then return false end

  local usedGuild = false
  if WGA.MerchantOn("guild_repair") and canGuildRepair() then
    if repairAll(true) then
      usedGuild = true
    end
    cost = repairCost()
    if cost ~= nil and cost <= 0 then
      M.settleRepair("已用公会资金修理装备")
      return true
    end
    if cost == nil then return false end
  end

  local money = playerMoney()
  if money and money < cost then
    M.settleRepair("失败，金币不足，还差 " .. moneyText(cost - money))
    return true
  end
  local before = money
  if not repairAll(false) then
    return false
  end
  local left = repairCost()
  if left ~= nil and left > 0 then
    return false
  end
  local after = playerMoney()
  local spent = cost
  if before and after and before > after then
    spent = before - after
  end
  if usedGuild then
    M.settleRepair("已修理，公会资金不够，自己花费 " .. moneyText(spent))
  else
    M.settleRepair("已修理，花费 " .. moneyText(spent))
  end
  return true
end

function M.scheduleRepair(delay)
  if not WGA.MerchantOn("repair") or M.repairDone or M.repairWait then return end
  local token = M.repairToken
  local function later()
    M.repairWait = false
    if token ~= M.repairToken or not M.open then return end
    local ok, err = pcall(M.repair)
    if not ok then
      M.settleRepair("出错，" .. tostring(err))
      return
    end
    if not M.repairDone and (M.repairTries or 0) < 6 then
      M.repairTries = (M.repairTries or 0) + 1
      M.scheduleRepair(0.2)
    elseif not M.repairDone then
      if not canMerchantRepair() then
        M.settleRepair("这个商人不能修理")
      else
        local cost = repairCost()
        if cost and cost > 0 then
          M.settleRepair("失败")
        elseif cost == 0 then
          M.settleRepair("装备无需修理")
        else
          M.settleRepair("没读到修理费用")
        end
      end
    end
  end
  if delay and delay > 0 and C_Timer and type(C_Timer.After) == "function" then
    M.repairWait = true
    C_Timer.After(delay, later)
  else
    later()
  end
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

local function containerInfo(bag, slot)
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

local function itemSellInfo(item)
  if item == nil then return nil, nil end
  local fn = C_Item and C_Item.GetItemInfo
  if type(fn) == "function" then
    local ok, name, _, quality, _, _, _, _, _, _, _, sell, _, _, bindType = pcall(fn, item)
    if ok and name then return tonumber(quality), tonumber(sell), tonumber(bindType) end
  end
  if type(GetItemInfo) == "function" then
    local ok, name, _, quality, _, _, _, _, _, _, _, sell, _, _, bindType = pcall(GetItemInfo, item)
    if ok and name then return tonumber(quality), tonumber(sell), tonumber(bindType) end
  end
  return nil, nil
end

local function isQuestSlot(bag, slot)
  if C_Container and type(C_Container.GetContainerItemQuestInfo) == "function" then
    local ok, info = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
    if ok and type(info) == "table" and (info.isQuestItem or info.questID) then
      return true
    end
  end
  if type(GetContainerItemQuestInfo) == "function" then
    local ok, a, b, c = pcall(GetContainerItemQuestInfo, bag, slot)
    if ok then
      -- 旧接口：isQuestItem, questId, isActive；Details 一类模拟会把布尔放在第二位
      if a == true or b == true or (type(b) == "number" and b > 0) or (type(c) == "number" and c > 0) then
        return true
      end
    end
  end
  return false
end

local function requestItem(itemId)
  if itemId and C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, itemId)
  end
end

local function useContainerItem(bag, slot)
  if C_Container and type(C_Container.UseContainerItem) == "function" then
    return pcall(C_Container.UseContainerItem, bag, slot)
  end
  if type(UseContainerItem) == "function" then
    return pcall(UseContainerItem, bag, slot)
  end
  return false
end

local function cursorBusy()
  if type(GetCursorInfo) ~= "function" then return false end
  local ok, kind = pcall(GetCursorInfo)
  return ok and kind ~= nil
end

local function bagIds()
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

-- 找到下一件可卖的灰色垃圾。返回 bag, slot, count, value；信息未就绪时 pending 为 true
local function nextGray()
  local pending = false
  local protectedItems, err = WGA.BagScan.sellProtectedItems()
  if not protectedItems then return nil, nil, nil, nil, false, err end
  local bags = bagIds()
  for i = 1, #bags do
    local bag = bags[i]
    local slots = containerNumSlots(bag)
    for slot = 1, slots do
      local info = containerInfo(bag, slot)
      if info and (info.itemID or info.hyperlink) then
        if info.isLocked then
          pending = true
        elseif not isQuestSlot(bag, slot) and not info.hasNoValue then
          local itemId = tonumber(info.itemID)
            or (type(info.hyperlink) == "string" and tonumber(info.hyperlink:match("item:(%d+)")))
          local quality = tonumber(info.quality)
          local infoQuality, sell, bindType = itemSellInfo(info.hyperlink or itemId)
          if quality == nil then quality = infoQuality end
          if not itemId then
            pending = true
          elseif bindType ~= 4 and not protectedItems[itemId] and not WGA.BagScan.isSellIgnored(itemId) then
            if quality == nil then
              requestItem(itemId)
              pending = true
            elseif quality == 0 then
              if sell == nil then
                requestItem(itemId)
                pending = true
              elseif sell > 0 then
                local count = tonumber(info.stackCount) or 1
                return bag, slot, count, sell * count, pending
              end
            end
          end
        end
      end
    end
  end
  return nil, nil, nil, nil, pending
end

local function slotStillHas(sale)
  if not sale then return false end
  local info = containerInfo(sale.bag, sale.slot)
  if not info then return false end
  local itemId = tonumber(info.itemID)
  if sale.itemId and itemId and itemId ~= sale.itemId then return false end
  if sale.link and info.hyperlink and info.hyperlink ~= sale.link then return false end
  return (info.itemID or info.hyperlink) and true or false
end

local function settleSale()
  local sale = M.pendingSale
  if not sale then return true end
  if slotStillHas(sale) then return false end
  M.soldQty = (M.soldQty or 0) + (sale.count or 1)
  M.soldCopper = (M.soldCopper or 0) + (sale.value or 0)
  M.pendingSale = nil
  return true
end

local function finishSell(reason)
  if not M.sellActive then return end
  settleSale()
  M.sellActive = false
  M.waiting = false
  M.pendingSale = nil
  local qty = tonumber(M.soldQty) or 0
  local gained = tonumber(M.soldCopper) or 0
  if gained <= 0 then
    local nowMoney = playerMoney()
    local before = tonumber(M.moneyBefore)
    if nowMoney and before then gained = nowMoney - before end
  end
  if reason then
    M.settleSell(reason)
  elseif qty <= 0 then
    M.settleSell("没有可卖的灰色垃圾")
  else
    M.settleSell(string.format("灰色垃圾 %d 件，获得 %s", qty, moneyText(gained)))
  end
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

function M.stopBagProcessing()
  M.autoPending = false
  if M.sellActive then
    M.sellToken = (M.sellToken or 0) + 1
    finishSell("背包处理已关闭，灰色垃圾出售已停止")
  end
  if WGA.BagSellAutoStop then WGA.BagSellAutoStop("背包处理已关闭，清单出售已停止") end
  if WGA.BagSellListStop then WGA.BagSellListStop("背包处理已关闭，清单出售已停止") end
  if WGA.BagBuyStop then WGA.BagBuyStop("背包处理已关闭，购买已停止") end
  if WGA.BagDiscardBusy and WGA.BagDiscardBusy() then
    print("|cffffcc00WGA|r 已发出的丢弃请求仍需在游戏中确认")
  end
  if WGA.BagDisenchantClearOne then WGA.BagDisenchantClearOne() end
  if WGA.HideBagList then WGA.HideBagList(true) end
end

local function scheduleSell(delay)
  if M.timer then return end
  M.timer = true
  local token = M.sellToken
  local function later()
    M.timer = false
    if token ~= M.sellToken then return end
    -- 背包更新没来时，也靠这次延迟继续卖下一格
    M.waiting = false
    M.sellStep()
  end
  if C_Timer and type(C_Timer.After) == "function" then
    C_Timer.After(delay or 0.12, later)
  else
    later()
  end
end

function M.sellStep()
  if not M.sellActive then return end
  if not WGA.BagProcessingOn() or not WGA.MerchantOn("auto_sell") or not WGA.MerchantOn("sell_gray") then
    finishSell()
    return
  end
  if not merchantShown() or inCombat() then
    finishSell()
    return
  end
  if M.waiting then return end
  if cursorBusy() then
    M.pendingTries = (M.pendingTries or 0) + 1
    if M.pendingTries > 25 then
      finishSell()
      return
    end
    scheduleSell(0.15)
    return
  end

  if M.pendingSale and not settleSale() then
    M.pendingTries = (M.pendingTries or 0) + 1
    if M.pendingTries > 25 then
      M.pendingSale = nil
      finishSell()
      return
    end
    scheduleSell(0.15)
    return
  end

  local bag, slot, count, value, pending, readError = nextGray()
  if readError then
    finishSell(readError .. "，灰色垃圾出售已停止")
    return
  end
  if bag then
    local info = containerInfo(bag, slot)
    M.waiting = true
    M.pendingTries = 0
    M.pendingSale = {
      bag = bag,
      slot = slot,
      itemId = info and tonumber(info.itemID) or nil,
      link = info and info.hyperlink or nil,
      count = count or 1,
      value = value or 0,
    }
    local ok = useContainerItem(bag, slot)
    if not ok then
      M.pendingSale = nil
      M.waiting = false
    end
    scheduleSell(0.15)
    return
  end

  if pending then
    M.pendingTries = (M.pendingTries or 0) + 1
    if M.pendingTries > 25 then
      finishSell()
      return
    end
    scheduleSell(0.2)
    return
  end

  finishSell()
end

function WGA.MerchantIsOpen()
  return merchantShown()
end

function WGA.MerchantGraySellActive()
  return M.sellActive and true or false
end

function WGA.MerchantBusy()
  if M.sellActive then return true end
  if M.open and WGA.MerchantOn("repair") and not M.repairSettled then return true end
  return false
end

function M.tryStartAutoList()
  if not M.autoPending or not M.open then return end
  if not WGA.BagProcessingOn() then M.autoPending = false; return end
  if not M.repairSettled or not M.sellSettled then return end
  M.autoPending = false
  if WGA.BagScan and WGA.BagScan.markBagsDirty then WGA.BagScan.markBagsDirty() end
  if WGA.MerchantOn("auto_sell") and WGA.BagSellAuto then WGA.BagSellAuto() end
  if WGA.MerchantOn("auto_buy") and WGA.BagBuyAuto then WGA.BagBuyAuto() end
end

function M.onBagChanged()
  if M.sellActive then
    M.waiting = false
    M.sellStep()
  end
  if WGA.BagSellListOnBag then WGA.BagSellListOnBag() end
  if WGA.BagBuyOnBag then WGA.BagBuyOnBag() end
end

function M.onMerchantShow()
  -- MERCHANT_SHOW 和商人窗口 OnShow 可能各来一次，同一次打开只开一轮
  if M.open then
    M.scheduleRepair(0.05)
    return
  end
  M.open = true
  M.sellToken = (M.sellToken or 0) + 1
  M.repairToken = (M.repairToken or 0) + 1
  M.repairDone = false
  M.repairTries = 0
  M.repairWait = false
  M.sellActive = false
  M.waiting = false
  M.timer = false
  M.soldQty = 0
  M.soldCopper = 0
  M.pendingTries = 0
  M.pendingSale = nil
  M.autoPending = false
  M.summaryPrinted = false
  M.repairSettled = not WGA.MerchantOn("repair")
  local sellGray = WGA.BagProcessingOn() and WGA.MerchantOn("auto_sell") and WGA.MerchantOn("sell_gray")
  M.sellSettled = not sellGray
  M.repairSummary = nil
  M.sellSummary = nil
  M.scheduleRepair(0)
  if sellGray and merchantShown() and not inCombat() then
    M.moneyBefore = playerMoney()
    M.sellActive = true
    M.sellStep()
  elseif sellGray then
    M.settleSell("这次没有开始售卖")
  end
  M.autoPending = WGA.BagProcessingOn() and (WGA.MerchantOn("auto_sell") or WGA.MerchantOn("auto_buy"))
  M.tryStartAutoList()
end

function M.onMerchantClosed()
  M.open = false
  M.autoPending = false
  if WGA.BagSellAutoStop then WGA.BagSellAutoStop("商人已关闭，清单出售没有完成") end
  if WGA.BagBuyStop then WGA.BagBuyStop("商人已关闭，购买没有完成") end
  finishSell()
  if WGA.MerchantOn("repair") and not M.repairSettled then
    M.settleRepair("商人已关闭，修理没有完成")
  end
  if not M.sellSettled then
    M.settleSell("商人已关闭，售卖没有完成")
  end
  M.sellToken = (M.sellToken or 0) + 1
  M.repairToken = (M.repairToken or 0) + 1
  M.repairWait = false
  M.waiting = false
  M.pendingSale = nil
end

function WGA.InitMerchant()
  if M.ready then return end
  ensureDB()
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("MERCHANT_SHOW")
  frame:RegisterEvent("MERCHANT_CLOSED")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  if MerchantFrame and MerchantFrame.HookScript then
    pcall(MerchantFrame.HookScript, MerchantFrame, "OnShow", function()
      M.onMerchantShow()
    end)
    pcall(MerchantFrame.HookScript, MerchantFrame, "OnHide", function()
      M.onMerchantClosed()
    end)
  end
  frame:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_SHOW" then
      M.onMerchantShow()
    elseif event == "MERCHANT_CLOSED" then
      M.onMerchantClosed()
    elseif event == "BAG_UPDATE_DELAYED" then
      M.onBagChanged()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
      if M.sellActive and not M.waiting then
        M.sellStep()
      end
      if WGA.RefreshBagList then WGA.RefreshBagList() end
    end
  end)
  M.frame = frame
  M.ready = true
end
