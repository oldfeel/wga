--[[ 拍卖价格变化时刷新背包处理列表。 ]]

WGA = WGA or {}

local ready
local registered

local function registerAuctionUpdates()
  if registered then return end
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not api or type(api.RegisterForDBUpdate) ~= "function" then return end
  local ok, err = pcall(api.RegisterForDBUpdate, "WGA", function()
    if WGA.BagScan and WGA.BagScan.markScanDirty then WGA.BagScan.markScanDirty() end
    if WGA.RefreshBagList then WGA.RefreshBagList() end
  end)
  if not ok then
    if WGA.ReportDebug then WGA.ReportDebug(err, "RegisterAuctionUpdates") end
    print("|cffff6666WGA|r 无法监听拍卖价格更新：" .. tostring(err))
    return
  end
  registered = true
end

function WGA.InitBagPrices()
  if ready then return end
  ready = true
  registerAuctionUpdates()
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("ADDON_LOADED")
  frame:SetScript("OnEvent", function(_, _, name)
    if name == "Auctionator" then
      registerAuctionUpdates()
      if WGA.BagScan and WGA.BagScan.markScanDirty then WGA.BagScan.markScanDirty() end
      if WGA.RefreshBagList then WGA.RefreshBagList() end
    end
  end)
end
