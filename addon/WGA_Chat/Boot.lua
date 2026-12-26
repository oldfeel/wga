WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("chat")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.chat = true
end

local booted = false
local function boot()
  if booted then return end
  booted = true
  if WGA.InitChatStore then pcall(WGA.InitChatStore) end
  if WGA.InitChatGroup then pcall(WGA.InitChatGroup) end
  if WGA.InitChatTrade then pcall(WGA.InitChatTrade) end
  if WGA.InitChatFilter then pcall(WGA.InitChatFilter) end
  if WGA.ApplyBgListeners then pcall(WGA.ApplyBgListeners) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Chat" then
    if WGA.InitChatStore then pcall(WGA.InitChatStore) end
    -- 登录后才按需载入时，不会再收到 PLAYER_LOGIN
    if IsLoggedIn and IsLoggedIn() then boot() end
  elseif event == "PLAYER_LOGIN" then
    boot()
  end
end)
