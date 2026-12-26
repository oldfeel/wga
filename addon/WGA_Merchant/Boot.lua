WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("merchant")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.merchant = true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Merchant" then
    if IsLoggedIn and IsLoggedIn() and WGA.InitMerchant then pcall(WGA.InitMerchant) end
  elseif event == "PLAYER_LOGIN" then
    if WGA.InitMerchant then pcall(WGA.InitMerchant) end
  end
end)
