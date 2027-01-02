--[[ 丢弃列表与逐件拿起删除。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local X = {
  busy = false,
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
      if which == "DELETE_ITEM" or which == "DELETE_GOOD_ITEM" or which == "DELETE_QUEST_ITEM" or which == "DELETE_GOOD_QUEST_ITEM" then
        return true, description
      end
      otherPopups[#otherPopups + 1] = description
    end
  end
  if #otherPopups > 0 then return false, table.concat(otherPopups, " | ") end
  return false, "popup=none"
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

local function ignoredStore()
  return S.ignoredStore("discard")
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
    rows[#rows + 1] = row
  end)
  return rows
end

function WGA.BagDiscardIgnoredRows()
  return S.ignoredRows("discard")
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

local function repaint()
  if WGA.RefreshBagList then WGA.RefreshBagList() end
end

local function validTarget(want)
  local info = S.containerInfo(want.bag, want.slot)
  if not info or info.isLocked or tonumber(info.itemID) ~= want.itemId
    or (tonumber(info.stackCount) or 1) ~= want.count or info.hyperlink ~= want.link then
    return false, "物品或数量已变化，请重新选择"
  end
  if not S.checked("discard", want.itemId) or ignoredStore()[want.itemId] then
    return false, "物品不再选中，请重新选择"
  end
  if S.isQuestSlot(want.bag, want.slot) then return false, "任务物品不能丢弃" end
  local item = S.itemInfo(info.hyperlink or info.itemID)
  if not item then return false, "物品信息未加载，请稍后重试" end
  if item.bindType == 4 or S.isUpgrade(item.link or info.hyperlink) then
    return false, "该物品受保护，不能丢弃"
  end
  return true
end

local function checkResult(want, attempt)
  if not X.busy then return end
  local open, popup = popupStatus()
  if open then
    if not X.waitingConfirm then
      discardLog("native-confirm", popup .. " " .. targetText(want, S.containerInfo(want.bag, want.slot)))
      X.waitingConfirm = true
    end
    C_Timer.After(DELETE_CHECK_INTERVAL, function() checkResult(want, attempt) end)
    return
  end
  X.waitingConfirm = false
  local info = S.containerInfo(want.bag, want.slot)
  local cursorOK, cursorKind = pcall(GetCursorInfo)
  if cursorOK and cursorKind == nil and (not info or tonumber(info.itemID) ~= want.itemId) then
    X.busy = false
    discardLog("postcheck", "result=removed " .. targetText(want, info) .. " " .. cursorText())
    S.say("已丢弃：" .. want.name)
    repaint()
    return
  end
  if attempt >= DELETE_CHECK_ATTEMPTS then
    X.busy = false
    discardLog("postcheck", "result=still-present " .. targetText(want, info) .. " " .. cursorText())
    S.say("未能确认丢弃；请检查背包和鼠标上的物品，再重试")
    repaint()
    return
  end
  C_Timer.After(DELETE_CHECK_INTERVAL, function() checkResult(want, attempt + 1) end)
end

function WGA.BagDiscardBusy()
  return X.busy
end

function WGA.BagDiscardChecked()
  if X.busy then S.say("丢弃处理中，请稍候") return end
  if S.inCombat() then S.say("战斗中不能丢弃") return end
  if type(GetCursorInfo) ~= "function" then
    S.say("无法检查鼠标上的物品，已停止丢弃")
    return
  end
  local cursorOK, cursorKind = pcall(GetCursorInfo)
  if not cursorOK or cursorKind ~= nil then
    S.say("请先放下鼠标上的物品，再丢弃")
    return
  end

  local want
  local rows = WGA.BagDiscardRows()
  for i = 1, #rows do
    local row = rows[i]
    if row.checked and not row.upgrade then
      local info = S.containerInfo(row.bag, row.slot)
      if info and not info.isLocked and tonumber(info.itemID) == tonumber(row.id) then
        want = {
          bag = row.bag, slot = row.slot, itemId = tonumber(row.id),
          count = tonumber(info.stackCount) or 1, link = info.hyperlink,
          name = row.name or tostring(row.id),
        }
        break
      end
    end
  end
  if not want then S.say("没有已选中的可丢弃物品") return end
  local valid, reason = validTarget(want)
  if not valid then
    discardLog("cancel", reason .. " " .. targetText(want, S.containerInfo(want.bag, want.slot)))
    S.say(reason)
    repaint()
    return
  end
  discardLog("attempt", targetText(want, S.containerInfo(want.bag, want.slot)) .. " " .. cursorText())
  local picked, pickError = S.pickupContainerItem(want.bag, want.slot)
  local cursorRead, kind, cursorId = pcall(GetCursorInfo)
  discardLog("pickup", "callOK=" .. logValue(picked) .. " result=" .. logValue(pickError) .. " " .. cursorText())
  if not picked or not cursorRead or kind ~= "item" or tonumber(cursorId) ~= want.itemId then
    S.say("拿起物品失败或物品不匹配，请检查鼠标和背包")
    repaint()
    return
  end
  local deleted, deleteError = S.deleteCursorItem()
  local _, popup = popupStatus()
  discardLog("delete", "callOK=" .. logValue(deleted) .. " result=" .. logValue(deleteError) .. " " .. popup .. " " .. cursorText())
  if not deleted then
    S.say("丢弃调用失败，请检查鼠标上的物品")
    repaint()
    return
  end
  X.busy = true
  repaint()
  C_Timer.After(DELETE_CHECK_INTERVAL, function() checkResult(want, 1) end)
end

if type(CreateFrame) == "function" then
  local logFrame = CreateFrame("Frame")
  pcall(logFrame.RegisterEvent, logFrame, "DELETE_ITEM_CONFIRM")
  logFrame:SetScript("OnEvent", function()
    local isPopupOpen, popupInfo = popupStatus()
    discardLog("event", "DELETE_ITEM_CONFIRM " .. popupInfo .. " " .. cursorText())
  end)
end
