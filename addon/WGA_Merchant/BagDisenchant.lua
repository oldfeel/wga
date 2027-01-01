--[[ 分解列表与下一件目标。真正施法由清单窗口里的安全按钮完成。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local D = {
  one = nil,
}

function WGA.BagDisenchantReason()
  if not S.hasEnchanting() then
    return "当前角色不会附魔，不能分解"
  end
  if S.inCombat() then return "战斗中不能分解" end
  if S.cursorBusy() then return "请先放下光标上的物品" end
  if UnitCastingInfo then
    local ok, name = pcall(UnitCastingInfo, "player")
    if ok and name and not S.secret(name) then return "正在施法" end
  end
  return nil
end

function WGA.BagDisenchantRows()
  local rows = {}
  if not S.hasEnchanting() then return rows end
  S.eachBagSlot(function(bag, slot, info)
    if info.isLocked then return end
    if S.isQuestSlot(bag, slot) then return end
    local itemId = tonumber(info.itemID)
    local item = S.itemInfo(info.hyperlink or itemId)
    if not item then
      S.requestItem(itemId)
      return
    end
    if not S.canDisenchantItem(info, item) then return end
    local count = tonumber(info.stackCount) or 1
    local upgrade = S.isUpgrade(item.link or info.hyperlink)
    rows[#rows + 1] = {
      bag = bag,
      slot = slot,
      id = item.id or itemId,
      name = item.name,
      link = item.link or info.hyperlink,
      icon = item.icon or info.iconFileID,
      count = count,
      quality = item.quality,
      classID = item.classID,
      category = S.bagCategory(item, item.quality),
      vendor = (item.sell or 0) * count,
      de = S.disenchantValue(item),
      ah = S.ahPrice(item.link or info.hyperlink, item.id or itemId),
      upgrade = upgrade,
      checked = S.checked("de", item.id or itemId),
    }
  end)
  return rows
end

function WGA.BagDisenchantSetOne(bag, slot, itemId)
  D.one = { bag = bag, slot = slot, itemId = itemId }
end

function WGA.BagDisenchantClearOne()
  D.one = nil
end

local function slotMatches(bag, slot, itemId)
  local info = S.containerInfo(bag, slot)
  if not info or info.isLocked then return false end
  if S.isQuestSlot(bag, slot) then return false end
  local id = tonumber(info.itemID)
  if itemId and id and id ~= itemId then return false end
  local item = S.itemInfo(info.hyperlink or id)
  if not item then return false end
  return S.canDisenchantItem(info, item)
end

function WGA.BagDisenchantNext()
  local reason = WGA.BagDisenchantReason()
  if reason then return nil, reason end
  if D.one and slotMatches(D.one.bag, D.one.slot, D.one.itemId) then
    local one = D.one
    return one
  end
  D.one = nil
  local rows = WGA.BagDisenchantRows()
  for i = 1, #rows do
    local row = rows[i]
    if row.checked and not row.upgrade then
      return { bag = row.bag, slot = row.slot, itemId = row.id, name = row.name }
    end
  end
  return nil, "没有已选中的可分解装备"
end

function WGA.BagDisenchantSpell()
  return S.disenchantSpell()
end
