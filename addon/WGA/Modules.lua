--[[ 功能模块：插件列表里单独开关。模块按需加载，用到或后台需要时再载入。 ]]

WGA = WGA or {}

local loaded = {}

local TAB_MODULE = {
  lfg = "lfg",
  charity = "charity",
  orders = "orders",
  chat = "chat",
  guild = "guild",
}

local SETTINGS_MODULE = {
  lfg = "lfg",
  charity = "charity",
  orders = "orders",
  chat = "chat",
  guild = "guild",
  class = "class",
}

local MODULE_ADDON = {
  chat = "WGA_Chat",
  orders = "WGA_Orders",
  upgrade = "WGA_Upgrade",
  lfg = "WGA_Lfg",
  charity = "WGA_Charity",
  guild = "WGA_Guild",
  tooltip = "WGA_Tooltip",
  merchant = "WGA_Merchant",
  class = "WGA_Class",
}

local function addonIsLoaded(name)
  if type(name) ~= "string" or name == "" then return false end
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, on = pcall(C_AddOns.IsAddOnLoaded, name)
    if ok and on then return true end
  end
  if IsAddOnLoaded then
    local ok, on = pcall(IsAddOnLoaded, name)
    if ok and on then return true end
  end
  return false
end

-- 勾选且文件夹在，就算开启。按需加载的模块此时可能还没进内存。
local function addonEnabled(name)
  if addonIsLoaded(name) then return true end
  local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
  if not getInfo then return false end
  local ok, addonName, _, _, _, reason = pcall(getInfo, name)
  if not ok or type(addonName) ~= "string" or addonName == "" then return false end
  if reason == "DISABLED" or reason == "MISSING" then return false end
  return true
end

local function loadAddon(name)
  if addonIsLoaded(name) then return true end
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if not load then return false end
  local ok, loaded, reason = pcall(load, name)
  if not ok then
    if WGA.ReportDebug then WGA.ReportDebug(loaded, "LoadAddOn " .. tostring(name)) end
  elseif not loaded and not addonIsLoaded(name) then
    if WGA.ReportDebug then
      WGA.ReportDebug(reason or "load failed", "LoadAddOn " .. tostring(name))
    end
  end
  return addonIsLoaded(name)
end

function WGA.RegisterModule(id)
  if type(id) ~= "string" or id == "" then return end
  loaded[id] = true
end

if type(WGA._pendingModules) == "table" then
  for id, on in pairs(WGA._pendingModules) do
    if on and type(id) == "string" and id ~= "" then
      loaded[id] = true
    end
  end
  WGA._pendingModules = nil
end

function WGA.ModuleLoaded(id)
  if loaded[id] == true then return true end
  local addon = MODULE_ADDON[id]
  if addon and addonIsLoaded(addon) then
    loaded[id] = true
    return true
  end
  return false
end

function WGA.ModuleOn(id)
  local addon = MODULE_ADDON[id]
  if not addon then return false end
  return addonEnabled(addon)
end

function WGA.EnsureModule(id)
  if WGA.ModuleLoaded(id) then return true end
  if not WGA.ModuleOn(id) then return false end
  local addon = MODULE_ADDON[id]
  if not addon or not loadAddon(addon) then return false end
  loaded[id] = true
  return true
end

function WGA.EnsureMainTab(tabId)
  if tabId == "chars" then
    if WGA.ModuleOn("upgrade") then WGA.EnsureModule("upgrade") end
    if WGA.ModuleOn("orders") then WGA.EnsureModule("orders") end
    return true
  end
  if tabId == "settings" then
    return WGA.EnsureSettingsModules()
  end
  local mod = TAB_MODULE[tabId]
  if not mod then return true end
  return WGA.EnsureModule(mod)
end

function WGA.EnsureSettingsModules()
  local ids = { "chat", "charity", "lfg", "orders", "guild", "upgrade", "merchant", "tooltip", "class" }
  for i = 1, #ids do
    if WGA.ModuleOn(ids[i]) then WGA.EnsureModule(ids[i]) end
  end
  return true
end

-- 登录后立刻要工作的模块：聊天记录与净化、组队邀请、鼠标提示、商人、职业按钮。
-- 背包提升值默认开启，登录后就要载入装备提升模块。订单、公会活动只在对应后台打开时提前载入。
function WGA.LoadStartupModules()
  local always = { "chat", "lfg", "tooltip", "merchant", "class" }
  for i = 1, #always do
    if WGA.ModuleOn(always[i]) then WGA.EnsureModule(always[i]) end
  end
  if WGA.ModuleOn("upgrade") then
    local bagMarks = not WGADB or WGADB.bag_upgrade ~= false
    if bagMarks or (WGA.BgOn and WGA.BgOn("upgrade")) then
      WGA.EnsureModule("upgrade")
    end
  end
  if WGA.BgOn then
    if WGA.BgOn("orders") then WGA.EnsureModule("orders") end
    if WGA.BgOn("activity") then WGA.EnsureModule("guild") end
    if WGA.BgOn("whisper") then WGA.EnsureModule("chat") end
  end
end

function WGA.MainTabEnabled(tabId)
  if tabId == "chars" or tabId == "settings" then return true end
  local mod = TAB_MODULE[tabId]
  if not mod then return false end
  return WGA.ModuleOn(mod)
end

function WGA.SettingsGroupEnabled(groupId)
  if groupId == "general" or groupId == "about" or groupId == "chars" then return true end
  local mod = SETTINGS_MODULE[groupId]
  if not mod then return false end
  return WGA.ModuleOn(mod)
end

-- 装备提升是按需模块。打开拍卖行时先载入，底部「装备提升」页签才会出现。
local function ensureUpgradeForAuction()
  if not WGA.ModuleOn("upgrade") then return end
  WGA.EnsureModule("upgrade")
  if WGA.EnsureUpgradeAHTab then WGA.EnsureUpgradeAHTab() end
end

if CreateFrame then
  local ahLoad = CreateFrame("Frame")
  ahLoad:RegisterEvent("AUCTION_HOUSE_SHOW")
  pcall(ahLoad.RegisterEvent, ahLoad, "ADDON_LOADED")
  ahLoad:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "Blizzard_AuctionHouseUI" and name ~= "Blizzard_AuctionUI" then
      return
    end
    ensureUpgradeForAuction()
  end)
end

function WGA.FirstMainTab()
  local order = { "lfg", "charity", "chars", "orders", "chat", "guild", "settings" }
  for i = 1, #order do
    if WGA.MainTabEnabled(order[i]) then return order[i] end
  end
  return "chars"
end

function WGA.VisibleMainTabs(allTabs)
  local out = {}
  if type(allTabs) ~= "table" then return out end
  for i = 1, #allTabs do
    local tab = allTabs[i]
    if tab and WGA.MainTabEnabled(tab.id) then
      out[#out + 1] = tab
    end
  end
  return out
end
