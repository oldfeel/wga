WGA = WGA or {}
if WGA.RegisterModule then
  WGA.RegisterModule("class")
else
  WGA._pendingModules = WGA._pendingModules or {}
  WGA._pendingModules.class = true
end

local function bootCall(fn, where)
  if type(fn) ~= "function" then return end
  local ok, err = pcall(fn)
  if not ok and WGA.ReportDebug then WGA.ReportDebug(err, where) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "WGA_Class" then
    if IsLoggedIn and IsLoggedIn() then
      bootCall(WGA.InitComprehend, "InitComprehend")
      bootCall(WGA.InitBattleShout, "InitBattleShout")
    end
  elseif event == "PLAYER_LOGIN" then
    bootCall(WGA.InitComprehend, "InitComprehend")
    bootCall(WGA.InitBattleShout, "InitBattleShout")
  end
end)
