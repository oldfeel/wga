--[[ 背包和任务奖励里可提升的装备：右下角显示提升值。算法与装备提升页相同，切换天赋后重算。 ]]

local marks = {}

local function ensureDB()
  WGADB = WGADB or {}
  if WGADB.bag_upgrade == nil then WGADB.bag_upgrade = true end
  return WGADB
end

function WGA.BagUpgradeOn()
  return ensureDB().bag_upgrade and true or false
end

function WGA.SetBagUpgrade(on)
  ensureDB().bag_upgrade = on and true or false
  WGA.RefreshBagUpgradeMarks()
  return WGADB.bag_upgrade
end

local function gainText(gain)
  gain = tonumber(gain) or 0
  if math.abs(gain - math.floor(gain + 0.05)) < 0.05 then
    return "+" .. tostring(math.floor(gain + 0.05))
  end
  return string.format("+%.1f", gain)
end

local function itemGain(link)
  if not WGA.BagUpgradeOn() then return nil end
  if not link or not WGA.UpgradeBagGain then return nil end
  local gain, why = WGA.UpgradeBagGain(link)
  if why == "loading" then return nil, true end
  return gain, false
end

local function refreshBaganator()
  local api = Baganator and Baganator.API
  if type(api) ~= "table" or type(api.RequestItemButtonsRefresh) ~= "function" then return end
  pcall(api.RequestItemButtonsRefresh)
end

local function paintMark(btn, gain, withValue)
  if not btn then return end
  if btn.WGAUpgradeArrow then btn.WGAUpgradeArrow:Hide() end
  if btn.WGAUpgradeBg then btn.WGAUpgradeBg:Hide() end
  local fs = btn.WGAGainText
  if not gain or not withValue then
    if fs then fs:Hide() end
    return
  end
  if not fs then
    fs = btn:CreateFontString(nil, "OVERLAY")
    fs:SetFont((STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"), 11, "OUTLINE")
    btn.WGAGainText = fs
  end
  local icon = btn.icon or btn.Icon
  if not icon and btn.GetName then
    local name = btn:GetName()
    if name then icon = _G[name .. "IconTexture"] end
  end
  fs:ClearAllPoints()
  fs:SetPoint("BOTTOMRIGHT", icon or btn, "BOTTOMRIGHT", -1, 1)
  fs:SetText(gainText(gain))
  fs:SetTextColor(0.35, 1, 0.4)
  fs:Show()
end

local function paintDefaultButton(btn, bag, slot)
  if not btn then return end
  local link
  if C_Container and C_Container.GetContainerItemLink then
    local ok, got = pcall(C_Container.GetContainerItemLink, bag, slot)
    if ok then link = got end
  end
  if not link and GetContainerItemLink then
    local ok, got = pcall(GetContainerItemLink, bag, slot)
    if ok then link = got end
  end
  if not link then
    paintMark(btn, nil, true)
    return
  end
  paintMark(btn, itemGain(link), true)
end

local function paintDefaultBags()
  local maxBag = tonumber(NUM_BAG_SLOTS) or 4
  if maxBag < 4 then maxBag = 4 end
  for bag = 0, maxBag do
    local slots = 0
    if C_Container and C_Container.GetContainerNumSlots then
      local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
      if ok then slots = tonumber(n) or 0 end
    elseif GetContainerNumSlots then
      local ok, n = pcall(GetContainerNumSlots, bag)
      if ok then slots = tonumber(n) or 0 end
    end
    for slot = 1, slots do
      local btn = _G["ContainerFrame" .. (bag + 1) .. "Item" .. slot]
      if not btn and bag == 0 then
        btn = _G["ContainerFrame1Item" .. slot]
      end
      if btn and btn.IsShown and btn:IsShown() then
        local parent = btn.GetParent and btn:GetParent()
        local bagId = bag
        local slotId = slot
        if parent and parent.GetID then
          local ok, id = pcall(parent.GetID, parent)
          if ok and tonumber(id) then bagId = tonumber(id) end
        end
        if btn.GetID then
          local ok, id = pcall(btn.GetID, btn)
          if ok and tonumber(id) then slotId = tonumber(id) end
        end
        paintDefaultButton(btn, bagId, slotId)
      end
    end
  end
end

local function questButtonLink(btn)
  if not btn or not btn.type or not btn.GetID then return nil end
  local kind = btn.type
  if kind ~= "reward" and kind ~= "choice" then return nil end
  local index = btn:GetID()
  local questLog = QuestInfoFrame and QuestInfoFrame.questLog
  local getter = questLog and GetQuestLogItemLink or GetQuestItemLink
  if type(getter) ~= "function" then return nil end
  local ok, link = pcall(getter, kind, index)
  if ok and type(link) == "string" and link ~= "" then return link end
  return nil
end

local function paintQuestButton(btn)
  if not btn then return end
  if btn.IsShown and not btn:IsShown() then
    paintMark(btn, nil, true)
    return
  end
  paintMark(btn, itemGain(questButtonLink(btn)), true)
end

local function paintQuestRewards()
  local seen = {}
  local function add(btn)
    if btn and not seen[btn] then
      seen[btn] = true
      paintQuestButton(btn)
    end
  end
  for i = 1, 12 do
    add(_G["QuestInfoItem" .. i])
    add(_G["QuestProgressItem" .. i])
  end
  local hosts = {
    QuestInfoRewardsFrame,
    MapQuestInfoRewardsFrame,
    QuestInfoFrame and QuestInfoFrame.rewardsFrame,
  }
  for i = 1, #hosts do
    local host = hosts[i]
    if host and type(host.RewardButtons) == "table" then
      for _, btn in pairs(host.RewardButtons) do
        add(btn)
      end
    end
  end
end

function WGA.RefreshBagUpgradeMarks()
  ensureDB()
  refreshBaganator()
  paintDefaultBags()
  paintQuestRewards()
end

local function removeCornerId(list, id)
  if type(list) ~= "table" then return false end
  local changed = false
  for i = #list, 1, -1 do
    if list[i] == id then
      table.remove(list, i)
      changed = true
    end
  end
  return changed
end

local function placeBaganatorMark()
  local cfg = BAGANATOR_CONFIG
  if type(cfg) ~= "table" or type(cfg.Profiles) ~= "table" then return end
  local profile = cfg.Profiles[BAGANATOR_CURRENT_PROFILE or "DEFAULT"] or cfg.Profiles.DEFAULT
  if type(profile) ~= "table" then return end
  local changed = false
  if removeCornerId(profile.icon_top_left_corner_array, "wga_upgrade") then changed = true end
  if removeCornerId(profile.icon_top_right_corner_array, "wga_upgrade") then changed = true end
  if removeCornerId(profile.icon_bottom_left_corner_array, "wga_upgrade") then changed = true end
  local bottom = profile.icon_bottom_right_corner_array
  if type(bottom) ~= "table" then
    bottom = {}
    profile.icon_bottom_right_corner_array = bottom
    changed = true
  end
  if bottom[1] ~= "wga_upgrade" then
    removeCornerId(bottom, "wga_upgrade")
    table.insert(bottom, 1, "wga_upgrade")
    changed = true
  end
  if changed and Baganator and Baganator.CallbackRegistry and Baganator.CallbackRegistry.TriggerEvent then
    pcall(Baganator.CallbackRegistry.TriggerEvent, Baganator.CallbackRegistry, "PluginsUpdated")
  end
end

local function registerBaganator()
  if marks.baganator then
    placeBaganatorMark()
    return true
  end
  local api = Baganator and Baganator.API
  if type(api) ~= "table" or type(api.RegisterCornerWidget) ~= "function" then return false end
  local ok = pcall(api.RegisterCornerWidget, "WGA 提升", "wga_upgrade", function(text, details)
    local btn = text and text.WGAOwner
    local link = type(details) == "table" and details.itemLink or nil
    local gain, loading = itemGain(link)
    if loading then
      paintMark(btn, nil, false)
      return nil
    end
    if not gain then
      paintMark(btn, nil, false)
      return false
    end
    paintMark(btn, gain, false)
    text:SetText(gainText(gain))
    text:SetTextColor(0.35, 1, 0.4)
    return true
  end, function(itemButton)
    local text = itemButton:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    text.sizeFont = true
    text.WGAOwner = itemButton
    return text
  end, { corner = "bottom_right", priority = 1 })
  if ok then
    marks.baganator = true
    placeBaganatorMark()
  end
  return ok and true or false
end

local function rescoreForTalent()
  if WGA.UpgradeRulesChanged then
    pcall(WGA.UpgradeRulesChanged)
  else
    WGA.RefreshBagUpgradeMarks()
  end
end

function WGA.InitBagUpgrade()
  if marks.ready then return end
  marks.ready = true
  ensureDB()
  registerBaganator()
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("PLAYER_LOGIN")
  frame:RegisterEvent("ADDON_LOADED")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  frame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
  frame:RegisterEvent("PLAYER_TALENT_UPDATE")
  frame:RegisterEvent("CHARACTER_POINTS_CHANGED")
  frame:RegisterEvent("QUEST_DETAIL")
  frame:RegisterEvent("QUEST_COMPLETE")
  frame:RegisterEvent("QUEST_PROGRESS")
  frame:RegisterEvent("QUEST_FINISHED")
  frame:RegisterEvent("QUEST_LOG_UPDATE")
  pcall(frame.RegisterEvent, frame, "TRAIT_CONFIG_UPDATED")
  pcall(frame.RegisterEvent, frame, "TRAIT_CONFIG_CREATED")
  local function hookQuestUi()
    if marks.questHooked or type(hooksecurefunc) ~= "function" then return end
    local hooked = false
    if type(QuestInfo_ShowRewards) == "function" then
      hooksecurefunc("QuestInfo_ShowRewards", paintQuestRewards)
      hooked = true
    end
    if type(QuestInfo_Display) == "function" then
      hooksecurefunc("QuestInfo_Display", paintQuestRewards)
      hooked = true
    end
    if hooked then marks.questHooked = true end
  end
  hookQuestUi()
  marks.hookQuestUi = hookQuestUi
  frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == "Baganator" then
      registerBaganator()
      WGA.RefreshBagUpgradeMarks()
      return
    end
    if event == "PLAYER_LOGIN" then
      registerBaganator()
      if marks.hookQuestUi then marks.hookQuestUi() end
      WGA.RefreshBagUpgradeMarks()
      return
    end
    if event == "QUEST_DETAIL" or event == "QUEST_COMPLETE" or event == "QUEST_PROGRESS"
      or event == "QUEST_FINISHED" or event == "QUEST_LOG_UPDATE" then
      if marks.hookQuestUi then marks.hookQuestUi() end
    end
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED"
      or event == "PLAYER_TALENT_UPDATE" or event == "CHARACTER_POINTS_CHANGED"
      or event == "TRAIT_CONFIG_UPDATED" or event == "TRAIT_CONFIG_CREATED" then
      if marks.talentWait then return end
      marks.talentWait = true
      local function go()
        marks.talentWait = false
        rescoreForTalent()
      end
      if C_Timer and C_Timer.After then
        C_Timer.After(0.2, go)
      else
        go()
      end
      return
    end
    if marks.refreshWait then return end
    marks.refreshWait = true
    local function go()
      marks.refreshWait = false
      WGA.RefreshBagUpgradeMarks()
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(0.05, go)
    else
      go()
    end
  end)
  marks.frame = frame
  -- 按需载入发生在登录之后时，补一次登录时才会做的背包标记
  if IsLoggedIn and IsLoggedIn() then
    registerBaganator()
    if marks.hookQuestUi then marks.hookQuestUi() end
    WGA.RefreshBagUpgradeMarks()
  end
end
