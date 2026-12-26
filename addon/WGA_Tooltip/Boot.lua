WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("tooltip")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.tooltip = true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Tooltip" then
    if IsLoggedIn and IsLoggedIn() and WGA.InitTooltip then pcall(WGA.InitTooltip) end
  elseif event == "PLAYER_LOGIN" then
    if WGA.InitTooltip then pcall(WGA.InitTooltip) end
  end
end)
