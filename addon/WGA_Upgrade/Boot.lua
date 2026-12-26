WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("upgrade")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.upgrade = true
end

local booted = false
local function boot()
  if booted then return end
  booted = true
  if WGA.InitUpgrade then pcall(WGA.InitUpgrade) end
  if WGA.InitBagUpgrade then pcall(WGA.InitBagUpgrade) end
  if WGA.ApplyBgListeners then pcall(WGA.ApplyBgListeners) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Upgrade" then
    if IsLoggedIn and IsLoggedIn() then boot() end
  elseif event == "PLAYER_LOGIN" then
    boot()
  end
end)
