WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("upgrade")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.upgrade = true
end

local function bootCall(fn, where)
  if type(fn) ~= "function" then return end
  local ok, err = pcall(fn)
  if not ok and WGA.ReportDebug then WGA.ReportDebug(err, where) end
end

local booted = false
local function boot()
  if booted then return end
  booted = true
  bootCall(WGA.InitUpgrade, "InitUpgrade")
  bootCall(WGA.InitBagUpgrade, "InitBagUpgrade")
  bootCall(WGA.ApplyBgListeners, "ApplyBgListeners")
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
