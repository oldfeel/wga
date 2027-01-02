--[[ 与 Baganator 分类视图配合：把出售、分解、丢弃、购买物品放进对应分类。 ]]

WGA = WGA or {}

local S = WGA.BagScan
local B = { ready = false, region = false }

local CATS = {
  { id = "wga_sell", name = "自动出售", priority = 8 },
  { id = "wga_de", name = "一键分解", priority = 9 },
  { id = "wga_discard", name = "一键丢弃", priority = 10 },
  { id = "wga_buy", name = "自动购买", priority = 11 },
}

local function catName(spec)
  if spec.id == "wga_discard" and S.discardTitle then
    return S.discardTitle()
  end
  return spec.name
end

local function profile()
  local cfg = BAGANATOR_CONFIG
  if type(cfg) ~= "table" or type(cfg.Profiles) ~= "table" then return nil end
  return cfg.Profiles[BAGANATOR_CURRENT_PROFILE or "DEFAULT"] or cfg.Profiles.DEFAULT
end

local function ensureOrder(order, id)
  if type(order) ~= "table" then return false end
  for i = 1, #order do
    if order[i] == id then return false end
  end
  local at = #order + 1
  for i = 1, #order do
    if order[i] == "default_junk" then
      at = i
      break
    end
  end
  table.insert(order, at, id)
  return true
end

local function ensureCategories(prof)
  if type(prof.custom_categories) ~= "table" then prof.custom_categories = {} end
  if type(prof.category_modifications) ~= "table" then prof.category_modifications = {} end
  if type(prof.category_display_order) ~= "table" then prof.category_display_order = {} end
  local changed = false
  for i = 1, #CATS do
    local spec = CATS[i]
    local name = catName(spec)
    local cat = prof.custom_categories[spec.id]
    if type(cat) ~= "table" or cat.name ~= name then
      prof.custom_categories[spec.id] = { name = name, search = type(cat) == "table" and cat.search or "" }
      cat = prof.custom_categories[spec.id]
      changed = true
    end
    if type(cat.search) == "string" and cat.search ~= "" then
      local db = S.ensureDB()
      if type(db.category_search_backup) ~= "table" then db.category_search_backup = {} end
      local profileKey = BAGANATOR_CURRENT_PROFILE or "DEFAULT"
      if type(db.category_search_backup[profileKey]) ~= "table" then db.category_search_backup[profileKey] = {} end
      db.category_search_backup[profileKey][spec.id] = cat.search
      cat.search = ""
      changed = true
      S.say(name .. "分类的自定义搜索已备份并移除，以便只显示已选物品")
    elseif type(cat.search) ~= "string" then
      cat.search = ""
      changed = true
    end
    local mods = prof.category_modifications[spec.id]
    if type(mods) ~= "table" then
      mods = {}
      prof.category_modifications[spec.id] = mods
      changed = true
    end
    if mods.priority == nil then
      mods.priority = spec.priority
      changed = true
    end
    if ensureOrder(prof.category_display_order, spec.id) then
      changed = true
    end
  end
  return changed
end

local function addItem(map, itemId)
  itemId = tonumber(itemId)
  if itemId then map["i:" .. itemId] = true end
end

local function sellItems()
  local map = {}
  local rows = WGA.BagSellRows and WGA.BagSellRows() or {}
  for i = 1, #rows do
    local row = rows[i]
    if row.checked then
      addItem(map, row.id)
    end
  end
  return map
end

local function deItems()
  local map = {}
  local rows = WGA.BagDisenchantRows and WGA.BagDisenchantRows() or {}
  for i = 1, #rows do
    local row = rows[i]
    if row.checked then
      addItem(map, row.id)
    end
  end
  return map
end

local function buyItems()
  local map = {}
  if not S then return map end
  local buy = S.charDB().buy
  S.eachBagSlot(function(_, _, info)
    local id = tonumber(info.itemID)
    local entry = id and (buy[id] or buy[tostring(id)])
    if type(entry) == "table" and entry.checked then
      addItem(map, id)
    end
  end)
  return map
end

local function discardItems()
  local map = {}
  local rows = WGA.BagDiscardRows and WGA.BagDiscardRows() or {}
  for i = 1, #rows do
    local row = rows[i]
    if row.checked then
      addItem(map, row.id)
    end
  end
  return map
end

local function sameMap(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for k, v in pairs(a) do
    if b[k] ~= v then return false end
  end
  for k, v in pairs(b) do
    if a[k] ~= v then return false end
  end
  return true
end

local function refreshBaganator()
  local api = Baganator and Baganator.API
  local reason = Baganator and Baganator.Constants and Baganator.Constants.RefreshReason
  if api and type(api.RequestItemButtonsRefresh) == "function" and reason then
    pcall(api.RequestItemButtonsRefresh, { reason.Searches, reason.ItemWidgets })
  elseif Baganator and Baganator.CallbackRegistry and Baganator.CallbackRegistry.TriggerEvent then
    pcall(Baganator.CallbackRegistry.TriggerEvent, Baganator.CallbackRegistry, "PluginsUpdated")
  end
end

function WGA.SyncBaganatorCategories()
  if not Baganator then return end
  local prof = profile()
  if not prof then return end
  local changed = ensureCategories(prof)
  local enabled = not WGA.BagProcessingOn or WGA.BagProcessingOn()
  local sets = {
    wga_sell = enabled and sellItems() or {},
    wga_de = enabled and deItems() or {},
    wga_discard = enabled and discardItems() or {},
    wga_buy = enabled and buyItems() or {},
  }
  -- 同一件只进一个分类：丢弃优先，然后分解，再购买，最后出售
  for key in pairs(sets.wga_discard) do
    sets.wga_de[key] = nil
    sets.wga_buy[key] = nil
    sets.wga_sell[key] = nil
  end
  for key in pairs(sets.wga_de) do
    sets.wga_buy[key] = nil
    sets.wga_sell[key] = nil
  end
  for key in pairs(sets.wga_buy) do
    sets.wga_sell[key] = nil
  end
  for i = 1, #CATS do
    local id = CATS[i].id
    local mods = prof.category_modifications[id]
    if type(mods) ~= "table" then
      mods = {}
      prof.category_modifications[id] = mods
    end
    if not sameMap(mods.addedItems, sets[id]) then
      mods.addedItems = sets[id]
      changed = true
    end
  end
  if changed then refreshBaganator() end
end

function WGA.RegisterBaganatorBagButtons(frame)
  if B.region or not frame then return end
  local api = Baganator and Baganator.API
  if type(api) ~= "table" or type(api.RegisterRegion) ~= "function" then return end
  local ok = pcall(api.RegisterRegion, "WGA 背包处理", "wga_bag_actions", "backpack", "bottom_left", frame)
  if ok then
    B.region = true
    if api.RequestLayoutUpdate then pcall(api.RequestLayoutUpdate) end
  end
end

function WGA.InitBagBaganator()
  if B.ready then return end
  B.ready = true
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("PLAYER_LOGIN")
  frame:RegisterEvent("ADDON_LOADED")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "Baganator" and name ~= "WGA_Merchant" then return end
    if event == "BAG_UPDATE_DELAYED" and S.markBagsDirty then
      S.markBagsDirty()
    elseif event == "GET_ITEM_INFO_RECEIVED" and S.markScanDirty then
      S.markScanDirty()
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(0.1, function()
        WGA.SyncBaganatorCategories()
        if WGA.RefreshBagCategorySettings then WGA.RefreshBagCategorySettings() end
      end)
    else
      WGA.SyncBaganatorCategories()
      if WGA.RefreshBagCategorySettings then WGA.RefreshBagCategorySettings() end
    end
  end)
  B.frame = frame
  if IsLoggedIn and IsLoggedIn() then
    WGA.SyncBaganatorCategories()
    if WGA.RefreshBagCategorySettings then WGA.RefreshBagCategorySettings() end
  end
end
