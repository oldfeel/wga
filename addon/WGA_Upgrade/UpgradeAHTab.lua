--[[ 拍卖行底部页签：装备提升 ]]

WGA = WGA or {}

local tabButton
local content
local hookedAH
local hookedClassic
local ahTabInited

local function ahParent()
  if AuctionHouseFrame then return AuctionHouseFrame end
  if AuctionFrame then return AuctionFrame end
  return nil
end

local function rightmostTab(parent)
  local best, bestRight
  local function consider(btn)
    if not btn or not btn.IsShown or not btn:IsShown() then return end
    if not btn.GetRight then return end
    local r = btn:GetRight()
    if not r then return end
    if not bestRight or r > bestRight then
      best, bestRight = btn, r
    end
  end
  if parent == AuctionHouseFrame and AuctionHouseFrame.Tabs then
    for _, t in ipairs(AuctionHouseFrame.Tabs) do consider(t) end
  end
  if parent == AuctionFrame and AuctionFrame.numTabs then
    for i = 1, AuctionFrame.numTabs do
      consider(_G["AuctionFrameTab" .. i])
    end
  end
  for _, name in ipairs({
    "AuctionatorTabs_Shopping",
    "AuctionatorTabs_Selling",
    "AuctionatorTabs_Cancelling",
    "AuctionatorTabs_Auctionator",
  }) do
    consider(_G[name])
  end
  return best
end

local function hideAuctionatorFrames()
  -- LibAHTab 只在点其它 Auctionator 页签时隐藏内容；从购物切到装备提升时要主动收起
  for _, name in ipairs({
    "AuctionatorShoppingFrame",
    "AuctionatorSellingFrame",
    "AuctionatorCancellingFrame",
    "AuctionatorConfigFrame",
  }) do
    local frame = _G[name]
    if frame and frame.Hide then frame:Hide() end
  end
end

local function deselectForeignTabs()
  if AuctionHouseFrame then
    if AuctionHouseFrame.SetDisplayMode then
      pcall(AuctionHouseFrame.SetDisplayMode, AuctionHouseFrame, {})
    end
    AuctionHouseFrame.displayMode = nil
    if AuctionHouseFrame.Tabs then
      for _, t in ipairs(AuctionHouseFrame.Tabs) do
        if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(t) end
      end
    end
  end
  if AuctionFrame and AuctionFrame.numTabs and PanelTemplates_DeselectTab then
    for i = 1, AuctionFrame.numTabs do
      local t = _G["AuctionFrameTab" .. i]
      if t and t ~= tabButton then PanelTemplates_DeselectTab(t) end
    end
  end
  for _, name in ipairs({
    "AuctionatorTabs_Shopping",
    "AuctionatorTabs_Selling",
    "AuctionatorTabs_Cancelling",
    "AuctionatorTabs_Auctionator",
  }) do
    local t = _G[name]
    if t and PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(t) end
    if t and t.DeselectTab then pcall(t.DeselectTab, t) end
  end
  hideAuctionatorFrames()
end

local function hideUpgradeTab()
  if content then content:Hide() end
  if tabButton and PanelTemplates_DeselectTab then
    PanelTemplates_DeselectTab(tabButton)
  end
  if WGA.HideUpgradeAHNative then WGA.HideUpgradeAHNative() end
end

local function showUpgradeTab()
  if not content or not tabButton then return end
  deselectForeignTabs()
  if PanelTemplates_SelectTab then PanelTemplates_SelectTab(tabButton) end
  if AuctionHouseFrame and AuctionHouseFrame.SetTitle then
    pcall(AuctionHouseFrame.SetTitle, AuctionHouseFrame, "装备提升")
  end
  content:Show()
  if content.Raise then content:Raise() end
  if WGA.ShowUpgradeAHNative then
    WGA.ShowUpgradeAHNative(content)
  end
end

local function placeTab()
  if not tabButton then return end
  local parent = ahParent()
  if not parent then return end
  tabButton:SetParent(parent)
  tabButton:ClearAllPoints()
  local anchor = rightmostTab(parent)
  if tabButton == anchor then
    -- 自己已经是最右时，退回到暴雪最后一个页签
    anchor = nil
    if parent == AuctionHouseFrame and AuctionHouseFrame.Tabs then
      anchor = AuctionHouseFrame.Tabs[#AuctionHouseFrame.Tabs]
    elseif parent == AuctionFrame and AuctionFrame.numTabs then
      anchor = _G["AuctionFrameTab" .. AuctionFrame.numTabs]
    end
  end
  local gap = (parent == AuctionHouseFrame) and 3 or -15
  if anchor and anchor ~= tabButton then
    tabButton:SetPoint("LEFT", anchor, "RIGHT", gap, 0)
  else
    tabButton:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 12, -30)
  end
end

local function ensureContent(parent)
  if content then
    content:SetParent(parent)
    content:ClearAllPoints()
    if parent == AuctionHouseFrame then
      -- 与 Auctionator 购物 tab 相同的内容区
      content:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -40)
      content:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 27)
    else
      content:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -68)
      content:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -16, 36)
    end
    content:SetFrameLevel((parent:GetFrameLevel() or 1) + 40)
    content:EnableMouse(true)
    return content
  end
  content = CreateFrame("Frame", "WGAUpgradeAHTabContent", parent)
  if parent == AuctionHouseFrame then
    content:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -40)
    content:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 27)
  else
    content:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -68)
    content:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -16, 36)
  end
  content:SetFrameLevel((parent:GetFrameLevel() or 1) + 40)
  content:EnableMouse(true)
  content:Hide()
  return content
end

local function hookAuctionatorTabs()
  for _, name in ipairs({
    "AuctionatorTabs_Shopping",
    "AuctionatorTabs_Selling",
    "AuctionatorTabs_Cancelling",
    "AuctionatorTabs_Auctionator",
  }) do
    local t = _G[name]
    if t and not t._wgaUpgradeHooked and t.HookScript then
      t._wgaUpgradeHooked = true
      t:HookScript("OnClick", function()
        if content and content:IsShown() then hideUpgradeTab() end
      end)
    end
  end
end

local function ensureTab()
  local parent = ahParent()
  if not parent or not CreateFrame then return end
  ensureContent(parent)
  hookAuctionatorTabs()
  if tabButton then
    placeTab()
    return
  end
  local template = "AuctionHouseFrameDisplayModeTabTemplate"
  if parent == AuctionFrame then
    template = "AuctionTabTemplate"
    if not _G[template] then template = "CharacterFrameTabButtonTemplate" end
  end
  local ok, btn = pcall(CreateFrame, "Button", "WGAUpgradeAHTab", parent, template)
  if not ok or not btn then
    btn = CreateFrame("Button", "WGAUpgradeAHTab", parent, "UIPanelButtonTemplate")
    btn:SetSize(88, 22)
  end
  tabButton = btn
  if tabButton.SetText then tabButton:SetText("装备提升") end
  if not tabButton.wgaLogo then
    local logo = tabButton:CreateTexture(nil, "OVERLAY")
    logo:SetSize(14, 14)
    logo:SetPoint("LEFT", tabButton, "LEFT", 6, 0)
    logo:SetTexture("Interface\\AddOns\\WGA\\Media\\logo")
    logo:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    tabButton.wgaLogo = logo
    local fs = tabButton.GetFontString and tabButton:GetFontString()
    if fs then
      fs:ClearAllPoints()
      fs:SetPoint("LEFT", logo, "RIGHT", 3, 0)
      fs:SetPoint("RIGHT", tabButton, "RIGHT", -8, 0)
    end
  end
  if PanelTemplates_TabResize then
    pcall(PanelTemplates_TabResize, tabButton, 18, nil, 88)
  end
  tabButton:SetScript("OnClick", function()
    showUpgradeTab()
  end)
  placeTab()
  if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tabButton) end
end

local function hookModernAH()
  if hookedAH or not AuctionHouseFrame then return end
  hookedAH = true
  if AuctionHouseFrame.SetDisplayMode then
    hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", function(_, mode)
      if mode ~= nil and type(mode) == "table" and #mode > 0 then
        if content and content:IsShown() then hideUpgradeTab() end
      end
    end)
  end
  AuctionHouseFrame:HookScript("OnHide", function()
    hideUpgradeTab()
  end)
  AuctionHouseFrame:HookScript("OnShow", function()
    ensureTab()
    placeTab()
  end)
end

local function hookClassicAH()
  if hookedClassic or not AuctionFrame then return end
  hookedClassic = true
  if AuctionFrameTab_OnClick then
    hooksecurefunc("AuctionFrameTab_OnClick", function()
      if content and content:IsShown() then hideUpgradeTab() end
    end)
  end
  AuctionFrame:HookScript("OnHide", function()
    hideUpgradeTab()
  end)
  AuctionFrame:HookScript("OnShow", function()
    ensureTab()
    placeTab()
  end)
end

function WGA.EnsureUpgradeAHTab()
  if not CreateFrame then return end
  hookModernAH()
  hookClassicAH()
  if AuctionHouseFrame or AuctionFrame then
    ensureTab()
    placeTab()
    hookAuctionatorTabs()
  end
end

function WGA.InitUpgradeAHTab()
  if not CreateFrame then return end
  if ahTabInited then
    WGA.EnsureUpgradeAHTab()
    return
  end
  ahTabInited = true
  local f = CreateFrame("Frame")
  f:RegisterEvent("AUCTION_HOUSE_SHOW")
  f:RegisterEvent("AUCTION_HOUSE_CLOSED")
  pcall(f.RegisterEvent, f, "ADDON_LOADED")
  f:SetScript("OnEvent", function(_, event, arg1)
    if event == "AUCTION_HOUSE_CLOSED" then
      hideUpgradeTab()
      return
    end
    if event == "ADDON_LOADED" and arg1 ~= "Blizzard_AuctionHouseUI" and arg1 ~= "Blizzard_AuctionUI" then
      return
    end
    hookModernAH()
    hookClassicAH()
    if event == "AUCTION_HOUSE_SHOW" or AuctionHouseFrame or AuctionFrame then
      ensureTab()
      -- Auctionator 页签可能稍晚创建，再摆一次
      if C_Timer and C_Timer.After then
        C_Timer.After(0.2, function()
          hookAuctionatorTabs()
          placeTab()
        end)
        C_Timer.After(0.8, function()
          hookAuctionatorTabs()
          placeTab()
        end)
      end
    end
  end)
  -- 拍卖行已经打开时再载入模块，收不到刚才那次 AUCTION_HOUSE_SHOW
  WGA.EnsureUpgradeAHTab()
end
