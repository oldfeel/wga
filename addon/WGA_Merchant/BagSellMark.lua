--[[ 背包可售标识：卖店价不低于拍卖净收入时，左下角显示「卖」。灰色垃圾在没有拍卖价时也标。 ]]

WGA = WGA or {}

local marks = {}
local AH_CUT = 0.95
local DEPOSIT = 0.05

local function ensureDB()
  WGADB = WGADB or {}
  if type(WGADB.merchant) ~= "table" then WGADB.merchant = {} end
  if WGADB.merchant.bag_sell_mark == nil then WGADB.merchant.bag_sell_mark = true end
  return WGADB.merchant
end

function WGA.BagSellMarkOn()
  return ensureDB().bag_sell_mark and true or false
end

function WGA.SetBagSellMark(on)
  ensureDB().bag_sell_mark = on and true or false
  if WGA.RefreshBagSellMarks then WGA.RefreshBagSellMarks() end
  return WGADB.merchant.bag_sell_mark
end

local function itemInfo(linkOrId)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(fn) ~= "function" or linkOrId == nil then return nil end
  local ok, name, link, quality, _, _, _, _, _, _, _, sell, _, _, bindType = pcall(fn, linkOrId)
  if not ok or not name then return nil end
  return {
    name = name,
    link = link,
    quality = tonumber(quality),
    sell = tonumber(sell) or 0,
    bindType = tonumber(bindType),
  }
end

local function itemIdOf(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

local function ahPrice(link, id)
  if WGA.BagScan and WGA.BagScan.ahPrice then
    return WGA.BagScan.ahPrice(link, id)
  end
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if type(api) == "table" then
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
  end
  return nil
end

function WGA.BagAuctionPrice(link, id)
  return ahPrice(link, id)
end

local function isUpgrade(link)
  if WGA.BagScan and WGA.BagScan.isUpgrade then
    return WGA.BagScan.isUpgrade(link)
  end
  if not link or not WGA.UpgradeBagGain then return false end
  local gain = WGA.UpgradeBagGain(link)
  return type(gain) == "number" and gain > 0
end

function WGA.BagSellWorthVendor(link)
  if not WGA.BagSellMarkOn() then return false end
  if type(link) ~= "string" or link == "" then return false end
  local info = itemInfo(link)
  if not info then
    local id = itemIdOf(link)
    if id and C_Item and C_Item.RequestLoadItemDataByID then
      pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return false
  end
  if info.bindType == 4 then return false end
  if (info.sell or 0) <= 0 then return false end
  if isUpgrade(link) then return false end
  local ah = ahPrice(info.link or link, itemIdOf(info.link or link))
  if not ah then
    return info.quality == 0
  end
  local net = math.floor(ah * AH_CUT) - math.floor(info.sell * DEPOSIT)
  return net <= info.sell
end

local function paintMark(btn, show)
  if not btn then return end
  local fs = btn.WGASellText
  if not show then
    if fs then fs:Hide() end
    return
  end
  if not fs then
    fs = btn:CreateFontString(nil, "OVERLAY")
    fs:SetFont((STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"), 11, "OUTLINE")
    btn.WGASellText = fs
  end
  local icon = btn.icon or btn.Icon
  if not icon and btn.GetName then
    local name = btn:GetName()
    if name then icon = _G[name .. "IconTexture"] end
  end
  fs:ClearAllPoints()
  fs:SetPoint("BOTTOMLEFT", icon or btn, "BOTTOMLEFT", 1, 1)
  fs:SetText("卖")
  fs:SetTextColor(1, 0.82, 0.2)
  fs:Show()
end

local function buttonLink(bag, slot)
  if C_Container and C_Container.GetContainerItemLink then
    local ok, link = pcall(C_Container.GetContainerItemLink, bag, slot)
    if ok and link then return link end
  end
  if GetContainerItemLink then
    local ok, link = pcall(GetContainerItemLink, bag, slot)
    if ok then return link end
  end
  return nil
end

local function paintDefaultBags()
  local maxBag = tonumber(NUM_BAG_SLOTS) or 4
  if maxBag < 4 then maxBag = 4 end
  for bag = 0, maxBag do
    local slots = 0
    if C_Container and C_Container.GetContainerNumSlots then
      local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
      if ok then slots = tonumber(n) or 0 end
    elseif GetContainerNumSlots then
      local ok, n = pcall(GetContainerNumSlots, bag)
      if ok then slots = tonumber(n) or 0 end
    end
    for slot = 1, slots do
      local btn = _G["ContainerFrame" .. (bag + 1) .. "Item" .. slot]
      if not btn and bag == 0 then
        btn = _G["ContainerFrame1Item" .. slot]
      end
      if btn and btn.IsShown and btn:IsShown() then
        local parent = btn.GetParent and btn:GetParent()
        local bagId, slotId = bag, slot
        if parent and parent.GetID then
          local ok, id = pcall(parent.GetID, parent)
          if ok and tonumber(id) then bagId = tonumber(id) end
        end
        if btn.GetID then
          local ok, id = pcall(btn.GetID, btn)
          if ok and tonumber(id) then slotId = tonumber(id) end
        end
        paintMark(btn, WGA.BagSellWorthVendor(buttonLink(bagId, slotId)))
      end
    end
  end
end

local function refreshBaganator()
  local api = Baganator and Baganator.API
  if type(api) ~= "table" or type(api.RequestItemButtonsRefresh) ~= "function" then return end
  pcall(api.RequestItemButtonsRefresh)
end

function WGA.RefreshBagSellMarks()
  ensureDB()
  refreshBaganator()
  paintDefaultBags()
end

local function removeCornerId(list, id)
  if type(list) ~= "table" then return false end
  local changed = false
  for i = #list, 1, -1 do
    if list[i] == id then
      table.remove(list, i)
      changed = true
    end
  end
  return changed
end

local function placeBaganatorMark()
  local cfg = BAGANATOR_CONFIG
  if type(cfg) ~= "table" or type(cfg.Profiles) ~= "table" then return end
  local profile = cfg.Profiles[BAGANATOR_CURRENT_PROFILE or "DEFAULT"] or cfg.Profiles.DEFAULT
  if type(profile) ~= "table" then return end
  local changed = false
  if removeCornerId(profile.icon_top_left_corner_array, "wga_sell") then changed = true end
  if removeCornerId(profile.icon_top_right_corner_array, "wga_sell") then changed = true end
  if removeCornerId(profile.icon_bottom_right_corner_array, "wga_sell") then changed = true end
  local bottom = profile.icon_bottom_left_corner_array
  if type(bottom) ~= "table" then
    bottom = {}
    profile.icon_bottom_left_corner_array = bottom
    changed = true
  end
  if bottom[1] ~= "wga_sell" then
    removeCornerId(bottom, "wga_sell")
    table.insert(bottom, 1, "wga_sell")
    changed = true
  end
  if changed and Baganator and Baganator.CallbackRegistry and Baganator.CallbackRegistry.TriggerEvent then
    pcall(Baganator.CallbackRegistry.TriggerEvent, Baganator.CallbackRegistry, "PluginsUpdated")
  end
end

local function registerBaganator()
  if marks.baganator then
    placeBaganatorMark()
    return true
  end
  local api = Baganator and Baganator.API
  if type(api) ~= "table" or type(api.RegisterCornerWidget) ~= "function" then return false end
  local ok = pcall(api.RegisterCornerWidget, "WGA 卖店", "wga_sell", function(text, details)
    local link = type(details) == "table" and details.itemLink or nil
    if WGA.BagSellWorthVendor(link) then
      text:SetText("卖")
      text:SetTextColor(1, 0.82, 0.2)
      return true
    end
    return false
  end, function(itemButton)
    local text = itemButton:CreateFontString(nil, "OVERLAY")
    text:SetFont((STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"), 11, "OUTLINE")
    return text
  end, { corner = "bottom_left", priority = 1 })
  if ok then
    marks.baganator = true
    placeBaganatorMark()
  end
  return ok and true or false
end

function WGA.InitBagSellMark()
  if marks.ready then return end
  marks.ready = true
  ensureDB()
  registerBaganator()
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if api and type(api.RegisterForDBUpdate) == "function" then
    pcall(api.RegisterForDBUpdate, "WGA", function()
      if WGA.BagScan and WGA.BagScan.markScanDirty then WGA.BagScan.markScanDirty() end
      WGA.RefreshBagSellMarks()
      if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
    end)
  end
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("PLAYER_LOGIN")
  frame:RegisterEvent("ADDON_LOADED")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and (arg1 == "Baganator" or arg1 == "Auctionator") then
      registerBaganator()
      if arg1 == "Auctionator" and api == nil then
        local later = Auctionator and Auctionator.API and Auctionator.API.v1
        if later and type(later.RegisterForDBUpdate) == "function" then
          pcall(later.RegisterForDBUpdate, "WGA", function()
            if WGA.BagScan and WGA.BagScan.markScanDirty then WGA.BagScan.markScanDirty() end
            WGA.RefreshBagSellMarks()
            if WGA.SyncBaganatorCategories then WGA.SyncBaganatorCategories() end
          end)
        end
      end
      WGA.RefreshBagSellMarks()
      return
    end
    if event == "PLAYER_LOGIN" then
      registerBaganator()
      WGA.RefreshBagSellMarks()
      return
    end
    if marks.wait then return end
    marks.wait = true
    local function go()
      marks.wait = false
      WGA.RefreshBagSellMarks()
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(0.2, go)
    else
      go()
    end
  end)
  marks.frame = frame
  if IsLoggedIn and IsLoggedIn() then
    registerBaganator()
    WGA.RefreshBagSellMarks()
  end
end
