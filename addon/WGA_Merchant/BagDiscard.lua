--[[ 丢弃列表、低于阈值的规则，以及逐件拿起删除。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local X = {
  active = false,
  queue = nil,
  pending = nil,
  needClick = false,
  waitingConfirm = false,
}

local LOG_MAX = 160
local DELETE_CHECK_INTERVAL = 0.25
local DELETE_CHECK_ATTEMPTS = 32

local function logValue(value)
  if value == nil then return "nil" end
  if S.secret and S.secret(value) then return "<secret>" end
  local kind = type(value)
  if kind == "string" then
    return (value:gsub("[\r\n]", " "))
  end
  if kind == "number" or kind == "boolean" then return tostring(value) end
  return "<" .. kind .. ">"
end

local function discardLog(kind, text)
  WGADB = WGADB or {}
  if type(WGADB.debug) ~= "table" then WGADB.debug = {} end
  local log = WGADB.debug.bag_discard_log
  if type(log) ~= "table" then
    log = {}
    WGADB.debug.bag_discard_log = log
  end
  log[#log + 1] = {
    at = (time and time()) or (GetTime and GetTime()) or 0,
    kind = tostring(kind or "info"),
    text = tostring(text or ""),
  }
  while #log > LOG_MAX do table.remove(log, 1) end
end

local function targetText(want, info)
  if not want then return "target=nil" end
  return string.format(
    "bag=%s slot=%s expectedID=%s actualID=%s count=%s locked=%s name=%s",
    logValue(want.bag),
    logValue(want.slot),
    logValue(want.itemId),
    logValue(info and info.itemID),
    logValue(info and info.stackCount),
    logValue(info and info.isLocked),
    logValue(want.name)
  )
end

local function cursorText()
  if type(GetCursorInfo) ~= "function" then return "cursorAPI=missing" end
  local ok, kind, itemId = pcall(GetCursorInfo)
  if not ok then return "cursorAPI=error" end
  return "cursor=" .. logValue(kind) .. ":" .. logValue(itemId)
end

local function popupStatus()
  local otherPopups = {}
  for i = 1, 4 do
    local f = _G["StaticPopup" .. i]
    if f and f.IsShown and f:IsShown() then
      local which = f.which
      local text = f.text or f.Text
      local textValue
      if text and text.GetText then
        local ok, value = pcall(text.GetText, text)
        if ok then textValue = value end
      end
      local description = string.format("popup=%s which=%s text=%s",
        "StaticPopup" .. i, logValue(which), logValue(textValue))
      if which == "DELETE_ITEM" or which == "DELETE_GOOD_ITEM" or which == "DELETE_QUEST_ITEM" then
        return true, description
      end
      otherPopups[#otherPopups + 1] = description
    end
  end
  if #otherPopups > 0 then return false, table.concat(otherPopups, " | ") end
  return false, "popup=none"
end

local function popupOpen()
  local open = popupStatus()
  return open
end

local function logQueue(source, queue)
  discardLog("queue", string.format("source=%s count=%d", logValue(source), #queue))
  for i = 1, #queue do
    discardLog("queue-item", string.format("#%d %s", i, targetText(queue[i])))
  end
end

function WGA.BagDiscardLogDump(limit)
  local log = type(WGADB) == "table" and type(WGADB.debug) == "table" and WGADB.debug.bag_discard_log or nil
  if type(log) ~= "table" or #log == 0 then
    print("|cff33ff99WGA|r 丢弃日志为空：执行一次丢弃操作后再查看")
    return
  end
  limit = math.min(math.max(tonumber(limit) or 80, 1), #log)
  print(string.format("|cff33ff99WGA|r 丢弃诊断日志（最近 %d 条）", limit))
  for i = #log - limit + 1, #log do
    local entry = log[i]
    local stamp = WGA.FormatTime and WGA.FormatTime(entry.at) or tostring(entry.at)
    print(string.format("  %s [%s] %s", tostring(stamp), tostring(entry.kind), tostring(entry.text)))
  end
end

SLASH_WGABAGDISCARDLOG1 = "/wgadiscardlog"
SlashCmdList["WGABAGDISCARDLOG"] = function(msg)
  local limit = (msg or ""):match("^%s*(%d+)%s*$")
  WGA.BagDiscardLogDump(limit)
end

function WGA.BagDiscardRuleHit(row)
  if not row then return false end
  local limit = S.discardSilver() * 100
  local vendor = tonumber(row.vendor) or 0
  local ah = tonumber(row.ah)
  local de = tonumber(row.de)
  if not ah or ah <= 0 then return false end
  if not de or de <= 0 then return false end
  return vendor < limit and ah < limit and de < limit
end

local function ignoredStore()
  local character = S.charDB()
  if type(character.discard_ignore) ~= "table" then
    character.discard_ignore = {}
  end
  return character.discard_ignore
end

function WGA.BagDiscardRows()
  local ignored = ignoredStore()
  local rows = {}
  S.eachBagSlot(function(bag, slot, info)
    if info.isLocked then return end
    if S.isQuestSlot(bag, slot) then return end
    local itemId = tonumber(info.itemID)
    if itemId and ignored[itemId] then return end
    local item = S.itemInfo(info.hyperlink or itemId)
    if not item then
      S.requestItem(itemId)
      return
    end
    if item.bindType == 4 then return end
    local count = tonumber(info.stackCount) or 1
    local row = {
      bag = bag,
      slot = slot,
      id = item.id or itemId,
      name = item.name,
      link = item.link or info.hyperlink,
      icon = item.icon or info.iconFileID,
      count = count,
      quality = item.quality or tonumber(info.quality),
      classID = item.classID,
      category = S.bagCategory(item, item.quality or info.quality),
      vendor = (item.sell or 0) * count,
      ah = S.ahPrice(item.link or info.hyperlink, item.id or itemId),
      de = nil,
      upgrade = S.isUpgrade(item.link or info.hyperlink),
      checked = S.checked("discard", item.id or itemId),
    }
    if S.canDisenchantItem(info, item) then
      row.de = S.disenchantValue(item)
    end
    row.rule = WGA.BagDiscardRuleHit(row) and string.format("三价低于%d银", S.discardSilver()) or ""
    rows[#rows + 1] = row
  end)
  return rows
end

function WGA.BagDiscardIgnoredRows()
  local ignored = ignoredStore()
  local counts = {}
  S.eachBagSlot(function(_, _, info)
    local itemId = tonumber(info.itemID)
    if itemId then
      counts[itemId] = (counts[itemId] or 0) + (tonumber(info.stackCount) or 1)
    end
  end)

  local rows = {}
  for itemId, saved in pairs(ignored) do
    itemId = tonumber(itemId)
    if itemId then
      local item = S.itemInfo(itemId)
      if not item then S.requestItem(itemId) end
      local details = type(saved) == "table" and saved or {}
      rows[#rows + 1] = {
        id = itemId,
        name = (item and item.name) or details.name or ("物品 " .. itemId),
        link = item and item.link,
        icon = item and item.icon,
        count = counts[itemId] or 0,
        quality = item and item.quality,
        category = (item and S.bagCategory(item, item.quality)) or details.category or "其它",
        vendor = item and item.sell,
        ah = item and S.ahPrice(item.link, itemId),
        de = nil,
        upgrade = false,
        checked = false,
        ignored = true,
      }
    end
  end
  table.sort(rows, function(a, b)
    return tostring(a.name or "") < tostring(b.name or "")
  end)
  return rows
end

function WGA.BagDiscardIgnore(itemId, name, category)
  itemId = tonumber(itemId)
  if not itemId then return false end
  ignoredStore()[itemId] = {
    name = tostring(name or ""),
    category = tostring(category or ""),
  }
  S.setChecked("discard", itemId, false)
  S.say("已加入忽略列表")
  if WGA.RefreshBagList then WGA.RefreshBagList() end
  return true
end

function WGA.BagDiscardRestoreIgnore(itemId)
  itemId = tonumber(itemId)
  if not itemId then return false end
  ignoredStore()[itemId] = nil
  S.say("已从忽略列表恢复")
  if WGA.RefreshBagList then WGA.RefreshBagList() end
  return true
end

function WGA.BagDiscardCheckRuleHits()
  local rows = WGA.BagDiscardRows()
  local n = 0
  for i = 1, #rows do
    local row = rows[i]
    if row.rule ~= "" and not row.upgrade then
      S.setChecked("discard", row.id, true)
      n = n + 1
    end
  end
  S.say(n > 0 and string.format("已选中 %d 件命中规则的物品", n) or "没有命中丢弃规则的物品")
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

local function finish(msg)
  discardLog("finish", string.format(
    "message=%s active=%s remaining=%s needClick=%s waitingConfirm=%s %s",
    logValue(msg),
    logValue(X.active),
    logValue(X.queue and #X.queue or 0),
    logValue(X.needClick),
    logValue(X.waitingConfirm),
    cursorText()
  ))
  X.active = false
  X.queue = nil
  X.pending = nil
  X.waitingConfirm = false
  if not X.needClick then X.one = nil end
  if msg then S.say(msg) end
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

local function nextTarget()
  if X.one then
    local one = X.one
    X.one = nil
    return one
  end
  local queue = X.queue
  if type(queue) ~= "table" then return nil end
  while #queue > 0 do
    local want = table.remove(queue, 1)
    local info = S.containerInfo(want.bag, want.slot)
    if not info or not (info.itemID or info.hyperlink) then
      discardLog("queue-skip", targetText(want, info) .. " reason=slot-empty")
    elseif info.isLocked then
      discardLog("queue-skip", targetText(want, info) .. " reason=locked")
    elseif S.isQuestSlot(want.bag, want.slot) then
      discardLog("queue-skip", targetText(want, info) .. " reason=quest-slot")
    else
      local itemId = tonumber(info.itemID)
      if not want.itemId or not itemId or itemId == want.itemId then
        local item = S.itemInfo(info.hyperlink or itemId)
        if not item then
          discardLog("queue-skip", targetText(want, info) .. " reason=item-info-unavailable")
        elseif item.bindType == 4 then
          discardLog("queue-skip", targetText(want, info) .. " reason=bind-on-pickup")
        elseif S.isUpgrade(item.link or info.hyperlink) then
          discardLog("queue-skip", targetText(want, info) .. " reason=upgrade")
        else
          discardLog("queue-target", targetText(want, info))
          return want
        end
      else
        discardLog("queue-skip", targetText(want, info) .. " reason=item-id-changed")
      end
    end
  end
  return nil
end

local function deleteOne(want)
  local before = S.containerInfo(want.bag, want.slot)
  discardLog("attempt", targetText(want, before) .. " " .. cursorText())
  if S.cursorBusy() then
    discardLog("cursor-clear", "reason=cursor-busy-before-pickup " .. cursorText())
    S.clearCursor()
  end
  local okPick, pickResult = S.pickupContainerItem(want.bag, want.slot)
  discardLog("pickup", string.format(
    "%s callOK=%s result=%s %s",
    targetText(want, S.containerInfo(want.bag, want.slot)),
    logValue(okPick),
    logValue(pickResult),
    cursorText()
  ))
  if not okPick then return false, "拿不起这件物品" end
  local okDel, deleteResult = S.deleteCursorItem()
  local isPopupOpen, popupInfo = popupStatus()
  discardLog("delete", string.format(
    "callOK=%s result=%s %s %s",
    logValue(okDel),
    logValue(deleteResult),
    popupInfo,
    cursorText()
  ))
  if isPopupOpen then
    X.waitingConfirm = true
    X.pending = want
    return true, "confirm"
  end
  if not okDel then
    S.clearCursor()
    X.needClick = true
    X.one = want
    discardLog("retry-required", targetText(want, S.containerInfo(want.bag, want.slot)) .. " reason=delete-call-failed " .. cursorText())
    return false, "删除需要再点一次"
  end
  return true
end

local function watchDeleteConfirmation()
  if not X.waitingConfirm then return end
  if popupOpen() then
    C_Timer.After(DELETE_CHECK_INTERVAL, watchDeleteConfirmation)
    return
  end
  WGA.BagDiscardContinue()
end

local function waitForDeleteResult(want, attempt)
  if not X.active then return end
  local isPopupOpen, popupInfo = popupStatus()
  if isPopupOpen then
    X.waitingConfirm = true
    X.pending = want
    discardLog("postcheck", string.format(
      "after=%.2fs waiting-for-confirm %s %s",
      attempt * DELETE_CHECK_INTERVAL,
      popupInfo,
      cursorText()
    ))
    C_Timer.After(DELETE_CHECK_INTERVAL, watchDeleteConfirmation)
    return
  end

  local info = S.containerInfo(want.bag, want.slot)
  local itemId = tonumber(info and info.itemID)
  if not info or itemId ~= tonumber(want.itemId) then
    discardLog("postcheck", string.format(
      "result=removed after=%.2fs %s %s",
      attempt * DELETE_CHECK_INTERVAL,
      targetText(want, info),
      cursorText()
    ))
    X.pending = nil
    WGA.BagDiscardContinue()
    return
  end

  if attempt >= DELETE_CHECK_ATTEMPTS then
    X.needClick = true
    X.one = want
    X.active = false
    discardLog("postcheck", string.format(
      "result=still-present after=%.2fs %s %s",
      attempt * DELETE_CHECK_INTERVAL,
      targetText(want, info),
      cursorText()
    ))
    discardLog("retry-required", targetText(want, info) .. " reason=delete-timeout")
    S.say("请再点一次丢弃下一件")
    if WGA.RefreshBagList then WGA.RefreshBagList() end
    return
  end

  C_Timer.After(DELETE_CHECK_INTERVAL, function()
    waitForDeleteResult(want, attempt + 1)
  end)
end

function WGA.BagDiscardContinue()
  if X.waitingConfirm then
    local isPopupOpen, popupInfo = popupStatus()
    discardLog("confirm-check", popupInfo .. " pending=" .. targetText(X.pending, X.pending and S.containerInfo(X.pending.bag, X.pending.slot)))
    if isPopupOpen then return end
    local pending = X.pending
    X.waitingConfirm = false
    X.pending = nil
    if pending then
      waitForDeleteResult(pending, 0)
      return
    end
  end
  if not X.active then return end
  if S.inCombat() then
    discardLog("blocked", "reason=in-combat")
    finish("战斗中，丢弃已停止")
    return
  end
  local want = nextTarget()
  if not want then
    finish("丢弃完成")
    return
  end
  local ok, why = deleteOne(want)
  if why == "confirm" then
    S.say("请确认删除这件物品")
    C_Timer.After(DELETE_CHECK_INTERVAL, watchDeleteConfirmation)
    return
  end
  if not ok then
    finish(why or "丢弃失败")
    return
  end
  if X.needClick then
    X.active = false
    S.say("请再点一次丢弃下一件")
    if WGA.RefreshBagList then WGA.RefreshBagList() end
    return
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(DELETE_CHECK_INTERVAL, function()
      waitForDeleteResult(want, 1)
    end)
  else
    WGA.BagDiscardContinue()
  end
end

local function buildQueue(onlyChecked, one)
  local rows = WGA.BagDiscardRows()
  local queue = {}
  for i = 1, #rows do
    local row = rows[i]
    local take = false
    if one then
      take = row.bag == one.bag and row.slot == one.slot
    elseif onlyChecked then
      take = row.checked and not row.upgrade
    end
    if take then
      queue[#queue + 1] = { bag = row.bag, slot = row.slot, itemId = row.id, name = row.name }
    end
  end
  return queue
end

function WGA.BagDiscardStart(queue)
  if S.inCombat() then
    discardLog("start-blocked", "reason=in-combat source=unknown")
    S.say("战斗中不能丢弃")
    return false
  end
  if type(queue) ~= "table" or #queue == 0 then
    discardLog("start-blocked", "reason=empty-queue")
    S.say("没有要丢弃的物品")
    return false
  end
  logQueue("start", queue)
  X.queue = queue
  X.active = true
  X.needClick = false
  X.one = nil
  X.waitingConfirm = false
  WGA.BagDiscardContinue()
  return true
end

function WGA.BagDiscardChecked()
  if X.active or X.waitingConfirm then
    discardLog("button", "action=discard-checked ignored=processing")
    S.say("丢弃处理中，请稍候")
    return false
  end
  if X.needClick then
    discardLog("button", "action=discard-next-click")
    return WGA.BagDiscardNext()
  end
  local queue = buildQueue(true)
  if #queue == 0 then
    discardLog("button", "action=discard-checked result=empty-selection")
    S.say("没有已选中的可丢弃物品")
    return
  end
  logQueue("button-discard-checked", queue)
  if not StaticPopupDialogs then
    WGA.BagDiscardStart(queue)
    return
  end
  StaticPopupDialogs.WGA_BAG_DISCARD = StaticPopupDialogs.WGA_BAG_DISCARD or {
    text = "确定丢弃已选中的 %d 件物品？",
    button1 = "丢弃",
    button2 = "取消",
    OnAccept = function(_, data)
      discardLog("addon-confirm", string.format("result=accepted count=%s", logValue(data and #data)))
      WGA.BagDiscardStart(data)
    end,
    OnCancel = function(_, data)
      discardLog("addon-confirm", string.format("result=cancelled count=%s", logValue(data and #data)))
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
  StaticPopup_Show("WGA_BAG_DISCARD", #queue, nil, queue)
end

function WGA.BagDiscardNext()
  if not X.needClick or type(X.one) ~= "table" then
    discardLog("button", "action=discard-next result=no-pending-item")
    S.say("没有待丢弃的物品")
    return false
  end
  local one = X.one
  discardLog("button", "action=discard-next " .. targetText(one, S.containerInfo(one.bag, one.slot)))
  discardLog("retry-queue", string.format(
    "remainingBeforeRetry=%s retryTarget=%s",
    logValue(X.queue and #X.queue or 0),
    targetText(one, S.containerInfo(one.bag, one.slot))
  ))
  local queue = type(X.queue) == "table" and X.queue or {}
  table.insert(queue, 1, one)
  X.queue = queue
  X.one = nil
  X.needClick = false
  X.active = true
  X.pending = nil
  X.waitingConfirm = false
  WGA.BagDiscardContinue()
  return true
end

function WGA.BagDiscardOne(bag, slot, itemId)
  if X.active or X.waitingConfirm then
    discardLog("button", "action=discard-row ignored=processing")
    S.say("丢弃处理中，请稍候")
    return false
  end
  local info = S.containerInfo(bag, slot)
  local item = S.itemInfo(info and (info.hyperlink or info.itemID) or itemId)
  discardLog("button", "action=discard-row " .. targetText({
    bag = bag,
    slot = slot,
    itemId = itemId,
    name = item and item.name,
  }, info))
  WGA.BagDiscardStart({ { bag = bag, slot = slot, itemId = itemId } })
end

function WGA.BagDiscardOnEvent()
  if X.waitingConfirm and not popupOpen() then
    discardLog("confirm-closed", "native-popup-closed pending=" .. targetText(X.pending, X.pending and S.containerInfo(X.pending.bag, X.pending.slot)) .. " " .. cursorText())
    if X.active or X.queue then
      WGA.BagDiscardContinue()
    end
  end
end

function WGA.BagDiscardNeedsClick()
  return X.needClick and true or false
end

function WGA.BagDiscardBusy()
  return X.active or X.waitingConfirm
end

function WGA.BagDiscardAutoTry()
  if not S.catFlag("discard_auto", false) then return end
  if X.active or X.waitingConfirm or X.needClick then
    discardLog("auto-skip", string.format("active=%s waitingConfirm=%s needClick=%s",
      logValue(X.active), logValue(X.waitingConfirm), logValue(X.needClick)))
    return
  end
  if S.inCombat() then
    discardLog("auto-skip", "reason=in-combat")
    return
  end
  local rows = WGA.BagDiscardRows()
  local queue = {}
  for i = 1, #rows do
    local row = rows[i]
    if row.rule ~= "" and not row.upgrade then
      queue[#queue + 1] = { bag = row.bag, slot = row.slot, itemId = row.id, name = row.name }
    end
  end
  if #queue == 0 then
    discardLog("auto", "result=no-rule-matches")
    return
  end
  logQueue("auto", queue)
  WGA.BagDiscardStart(queue)
end

if type(CreateFrame) == "function" then
  local logFrame = CreateFrame("Frame")
  pcall(logFrame.RegisterEvent, logFrame, "DELETE_ITEM_CONFIRM")
  logFrame:SetScript("OnEvent", function()
    local isPopupOpen, popupInfo = popupStatus()
    discardLog("event", "DELETE_ITEM_CONFIRM " .. popupInfo .. " " .. cursorText())
  end)
end
