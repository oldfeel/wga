WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("charity")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.charity = true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Charity" then
    if IsLoggedIn and IsLoggedIn() and WGA.InitCharity then pcall(WGA.InitCharity) end
  elseif event == "PLAYER_LOGIN" then
    if WGA.InitCharity then pcall(WGA.InitCharity) end
  end
end)
