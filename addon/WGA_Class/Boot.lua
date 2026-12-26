WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("class")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.class = true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Class" then
    if IsLoggedIn and IsLoggedIn() then
      if WGA.InitComprehend then pcall(WGA.InitComprehend) end
      if WGA.InitBattleShout then pcall(WGA.InitBattleShout) end
    end
  elseif event == "PLAYER_LOGIN" then
    if WGA.InitComprehend then pcall(WGA.InitComprehend) end
    if WGA.InitBattleShout then pcall(WGA.InitBattleShout) end
  end
end)
