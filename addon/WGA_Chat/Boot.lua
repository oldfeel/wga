WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("chat")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.chat = true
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
  bootCall(WGA.InitChatStore, "InitChatStore")
  bootCall(WGA.InitChatGroup, "InitChatGroup")
  bootCall(WGA.InitChatTrade, "InitChatTrade")
  bootCall(WGA.InitChatFilter, "InitChatFilter")
  bootCall(WGA.ApplyBgListeners, "ApplyBgListeners")
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Chat" then
    bootCall(WGA.InitChatStore, "InitChatStore")
    -- 登录后才按需载入时，不会再收到 PLAYER_LOGIN
    if IsLoggedIn and IsLoggedIn() then boot() end
  elseif event == "PLAYER_LOGIN" then
    boot()
  end
end)
