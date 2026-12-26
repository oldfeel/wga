WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("lfg")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.lfg = true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Lfg" then
    if IsLoggedIn and IsLoggedIn() and WGA.InitLfgUI then pcall(WGA.InitLfgUI) end
  elseif event == "PLAYER_LOGIN" then
    if WGA.InitLfgUI then pcall(WGA.InitLfgUI) end
  end
end)
