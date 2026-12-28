--[[ 角色页中间的装备与幻化预览。自己用当前模型；其他角色按快照的种族、装备和幻化试穿。 ]]

WGA = WGA or {}

local SLOT_ID = {
  HEAD = 1, NECK = 2, SHOULDER = 3, SHIRT = 4, CHEST = 5, WAIST = 6,
  LEGS = 7, FEET = 8, WRIST = 9, HANDS = 10, FINGER1 = 11, FINGER2 = 12,
  TRINKET1 = 13, TRINKET2 = 14, BACK = 15, MAINHAND = 16, OFFHAND = 17,
  SHIELD = 17, HOLDABLE = 17, RELIC = 18, TABARD = 19,
}

-- Forever 角色模型。先用本版本的高模显示编号，旧编号留给回退。
local DISPLAY = {
  Human = { 57899, 56658, 49, 50 }, ["人类"] = { 57899, 56658, 49, 50 },
  Orc = { 51894, 53762, 51, 52 }, ["兽人"] = { 51894, 53762, 51, 52 },
  Dwarf = { 49242, 53768, 53, 54 }, ["矮人"] = { 49242, 53768, 53, 54 },
  NightElf = { 54918, 54439, 55, 56 }, ["暗夜精灵"] = { 54918, 54439, 55, 56 },
  Scourge = { 54041, 56327, 57, 58 }, Undead = { 54041, 56327, 57, 58 }, ["亡灵"] = { 54041, 56327, 57, 58 },
  Tauren = { 55077, 56316, 59, 60 }, ["牛头人"] = { 55077, 56316, 59, 60 },
  Gnome = { 51877, 53291, 1563, 1564 }, ["侏儒"] = { 51877, 53291, 1563, 1564 },
  Troll = { 59071, 59223, 1478, 1479 }, ["巨魔"] = { 59071, 59223, 1478, 1479 },
  Skyborne = { 139407, 139408 },
  ["高阶会天裔"] = { 139407, 139408 },
  ["塑风者天裔"] = { 139407, 139408 },
  ["天裔"] = { 139407, 139408 },
}

local RACE_ICON = {
  Human = "Interface\\Icons\\Achievement_Character_Human_Male",
  ["人类"] = "Interface\\Icons\\Achievement_Character_Human_Male",
  Orc = "Interface\\Icons\\Achievement_Character_Orc_Male",
  ["兽人"] = "Interface\\Icons\\Achievement_Character_Orc_Male",
  Dwarf = "Interface\\Icons\\Achievement_Character_Dwarf_Male",
  ["矮人"] = "Interface\\Icons\\Achievement_Character_Dwarf_Male",
  NightElf = "Interface\\Icons\\Achievement_Character_Nightelf_Male",
  ["暗夜精灵"] = "Interface\\Icons\\Achievement_Character_Nightelf_Male",
  Scourge = "Interface\\Icons\\Achievement_Character_Undead_Male",
  Undead = "Interface\\Icons\\Achievement_Character_Undead_Male",
  ["亡灵"] = "Interface\\Icons\\Achievement_Character_Undead_Male",
  Tauren = "Interface\\Icons\\Achievement_Character_Tauren_Male",
  ["牛头人"] = "Interface\\Icons\\Achievement_Character_Tauren_Male",
  Gnome = "Interface\\Icons\\Achievement_Character_Gnome_Male",
  ["侏儒"] = "Interface\\Icons\\Achievement_Character_Gnome_Male",
  Troll = "Interface\\Icons\\Achievement_Character_Troll_Male",
  ["巨魔"] = "Interface\\Icons\\Achievement_Character_Troll_Male",
  Skyborne = "Interface\\Icons\\Achievement_Character_Nightelf_Male",
  ["高阶会天裔"] = "Interface\\Icons\\Achievement_Character_Nightelf_Male",
  ["塑风者天裔"] = "Interface\\Icons\\Achievement_Character_Nightelf_Male",
  ["天裔"] = "Interface\\Icons\\Achievement_Character_Nightelf_Male",
}

local function ensureMode()
  WGADB = WGADB or {}
  if WGADB.char_preview_mode ~= "2d" and WGADB.char_preview_mode ~= "3d" then
    WGADB.char_preview_mode = "3d"
  end
  return WGADB.char_preview_mode
end

local function displayPair(character)
  local c = character or {}
  return DISPLAY[c.race_file or ""] or DISPLAY[c.race or ""] or DISPLAY.Human
end

local function displayId(character)
  local pair = displayPair(character)
  local sex = tonumber(character and character.sex)
  if sex == 3 then return pair[2] end
  return pair[1]
end

local function displayFallbacks(character)
  local pair = displayPair(character)
  local sex = tonumber(character and character.sex)
  local female = sex == 3
  local ids = {}
  if female then
    ids[1], ids[2] = pair[2], pair[4]
  else
    ids[1], ids[2] = pair[1], pair[3]
  end
  return ids
end

local function normName(s)
  s = tostring(s or ""):gsub("%s+", ""):lower()
  return (s:match("^[^-]+")) or s
end

local function sameName(a, b)
  if type(a) ~= "string" or type(b) ~= "string" or a == "" or b == "" then return false end
  if normName(a) == normName(b) then return true end
  local af = a:match("^(%S+)")
  local bf = b:match("^(%S+)")
  return af and bf and normName(af) == normName(bf)
end

local function isPlayerCharacter(character)
  local c = character or {}
  if c.is_self then return true end
  local full = UnitFullName and UnitFullName("player")
  local short = UnitName and UnitName("player")
  return sameName(c.name, full) or sameName(c.name, short)
end

local function findUnit(character)
  local c = character or {}
  if isPlayerCharacter(c) then return "player" end
  local want = c.name
  if type(want) ~= "string" or want == "" then return nil end
  local tokens = { "target", "focus", "mouseover" }
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do tokens[#tokens + 1] = "raid" .. i end
  elseif IsInGroup and IsInGroup() then
    for i = 1, 4 do tokens[#tokens + 1] = "party" .. i end
  end
  for i = 1, #tokens do
    local unit = tokens[i]
    if UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit) then
      local name, realm = UnitName(unit)
      if UnitFullName then
        local full, fullRealm = UnitFullName(unit)
        if full then name = full end
        if fullRealm and fullRealm ~= "" then realm = fullRealm end
      end
      if sameName(name, want) then
        local wantRealm = c.realm
        if type(wantRealm) ~= "string" or wantRealm == "" or not realm or realm == "" or realm == wantRealm then
          return unit
        end
      end
    end
  end
  return nil
end

local function itemLink(item)
  if type(item) ~= "table" then return nil end
  if type(item.link) == "string" and item.link ~= "" then
    local bare = item.link:match("|H(item:[^|]+)|h") or item.link:match("(item:[%d:%-]+)")
    if bare then return bare end
    return item.link
  end
  local id = tonumber(item.item_id)
  if id and id > 0 then return "item:" .. tostring(id) end
  return nil
end

local function requestItem(item)
  local id = item and tonumber(item.item_id)
  if id and C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
end

local function sourceFromVisual(visualId)
  visualId = tonumber(visualId)
  if not visualId or visualId <= 0 then return nil end
  if C_TransmogCollection and C_TransmogCollection.GetAllAppearanceSources then
    local ok, sources = pcall(C_TransmogCollection.GetAllAppearanceSources, visualId)
    if ok and type(sources) == "table" and sources[1] then
      return tonumber(sources[1])
    end
  end
  return nil
end

local function transmogSource(tm)
  if type(tm) ~= "table" then return nil end
  local src = tonumber(tm.source_id)
  if src and src > 0 then return src end
  return sourceFromVisual(tm.appearance_id)
end

local function makeTransmogInfo(appearanceID, illusionID)
  appearanceID = tonumber(appearanceID) or 0
  illusionID = tonumber(illusionID) or 0
  if ItemUtil and ItemUtil.CreateItemTransmogInfo then
    local ok, info = pcall(ItemUtil.CreateItemTransmogInfo, appearanceID, 0, illusionID)
    if ok and info then return info end
  end
  return { appearanceID = appearanceID, secondaryAppearanceID = 0, illusionID = illusionID }
end

local function handSlot(slot)
  if slot == "MAINHAND" then return "MAINHANDSLOT" end
  if slot == "OFFHAND" or slot == "SHIELD" or slot == "HOLDABLE" then return "SECONDARYHANDSLOT" end
  return nil
end

local function notePending(model, result)
  local pending = Enum and Enum.ItemTryOnReason and Enum.ItemTryOnReason.DataPending or 3
  if result == pending then
    model.dressPending = true
  end
end

local function tryOnItem(model, item, slot)
  local tm = item and item.transmog
  local slotId = SLOT_ID[slot or ""]
  if tm and tm.is_hidden and slotId and model.UndressSlot then
    pcall(model.UndressSlot, model, slotId)
    return
  end
  requestItem(item)
  local link = itemLink(item)
  local hand = handSlot(slot)
  local illusion = tm and tonumber(tm.illusion_id) or nil
  if model.TryOn then
    local result
    if link then
      local ok, reason = pcall(model.TryOn, model, link, hand, illusion)
      if ok then result = reason end
    end
    local failed = result ~= nil and result ~= 0 and result ~= (Enum and Enum.ItemTryOnReason and Enum.ItemTryOnReason.Success or 0)
    local itemId = tonumber(item.item_id)
    if (not link or failed or result == nil) and itemId and itemId > 0 then
      local ok, reason = pcall(model.TryOn, model, "item:" .. tostring(itemId), hand, illusion)
      if ok then result = reason end
    end
    notePending(model, result)
  end
  local source = transmogSource(tm)
  if source and source > 0 then
    if model.SetItemTransmogInfo and slotId then
      local info = makeTransmogInfo(source, illusion)
      local ok, result = pcall(model.SetItemTransmogInfo, model, info, slotId)
      if ok then notePending(model, result) end
    elseif model.TryOn then
      local ok, result = pcall(model.TryOn, model, source, hand, illusion)
      if ok then notePending(model, result) end
    end
  elseif tm and tonumber(tm.appearance_id) and tonumber(tm.appearance_id) > 0 and model.SetItemAppearance then
    pcall(model.SetItemAppearance, model, tonumber(tm.appearance_id), illusion)
  end
end

local function dressItems(model, equipment)
  model.dressPending = false
  if model.Undress then pcall(model.Undress, model) end
  if type(equipment) ~= "table" then return end
  local list = {}
  for _, item in pairs(equipment) do
    if type(item) == "table" and item.slot and (item.link or item.item_id or (item.transmog and (item.transmog.is_hidden or item.transmog.source_id or item.transmog.appearance_id))) then
      list[#list + 1] = item
    end
  end
  table.sort(list, function(a, b)
    return (SLOT_ID[a.slot] or 99) < (SLOT_ID[b.slot] or 99)
  end)
  for i = 1, #list do
    tryOnItem(model, list[i], list[i].slot)
  end
end

local function applyCamera(model)
  if not model then return end
  local facing = model.facing or 0.4
  if model.SetPosition then pcall(model.SetPosition, model, 0, 0, 0) end
  if model.SetRotation then
    pcall(model.SetRotation, model, facing, false)
  end
  if model.SetFacing then
    pcall(model.SetFacing, model, facing)
  end
  local scale = model.camScale or 1
  if model.SetCamDistanceScale then
    pcall(model.SetCamDistanceScale, model, scale)
  elseif model.SetPortraitZoom then
    pcall(model.SetPortraitZoom, model, math.max(0, math.min(1, 1 / scale)))
  end
end

local function modelHasBody(model)
  if not model or not model.GetDisplayInfo then return true end
  local ok, display = pcall(model.GetDisplayInfo, model)
  if not ok then return true end
  return type(display) == "number" and display ~= 0
end

local function sizeModel(preview)
  local model = preview and preview.model
  if not model then return false end
  local w = preview:GetWidth() or 0
  local h = preview:GetHeight() or 0
  if w < 8 or h < 8 then return false end
  model:ClearAllPoints()
  model:SetPoint("TOPLEFT", preview, "TOPLEFT", 0, 0)
  model:SetSize(w, h)
  return true
end

local function applyPendingDress(model)
  local pending = model and model.pendingDress
  if not pending or not model:IsShown() then return end
  -- Dress / TryOn 会同步触发 OnModelLoaded，再进这里会把调用栈撑爆。
  if model.dressing then return end
  if not model.loaded then
    model.needDress = true
    return
  end
  model.needDress = false
  model.dressing = true
  local ok, err = pcall(function()
    if pending.live and model.Dress then
      pcall(model.Dress, model)
      local dressed = false
      if model.GetItemTransmogInfo then
        for _, slotId in ipairs({ 5, 7, 20, 4 }) do
          local infoOk, info = pcall(model.GetItemTransmogInfo, model, slotId)
          if infoOk and type(info) == "table" and tonumber(info.appearanceID) and tonumber(info.appearanceID) ~= 0 then
            dressed = true
            break
          end
        end
      end
      if not dressed then
        dressItems(model, pending.equipment)
      end
    else
      dressItems(model, pending.equipment)
    end
    applyCamera(model)
    model.dressTries = (model.dressTries or 0) + 1
    if model.dressPending and model.dressTries < 8 and C_Timer and C_Timer.After then
      C_Timer.After(0.2, function()
        if model.pendingDress == pending and model:IsShown() then
          applyPendingDress(model)
        end
      end)
    end
  end)
  model.dressing = false
  if not ok then error(err) end
end

local function paintButtons(preview)
  local mode = ensureMode()
  if preview.btn2d and preview.btn2d.SetSelected then preview.btn2d:SetSelected(mode == "2d") end
  if preview.btn3d and preview.btn3d.SetSelected then preview.btn3d:SetSelected(mode == "3d") end
end

local function raceIcon(character)
  local c = character or {}
  return RACE_ICON[c.race_file or ""] or RACE_ICON[c.race or ""] or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function showFlat(preview, character, unit, display)
  preview.bodyKey = nil
  preview.model:Hide()
  preview.model.pendingDress = nil
  preview.flat:Show()
  preview.flat:SetTexture(nil)
  local shown = false
  if unit and SetPortraitTexture then
    shown = pcall(SetPortraitTexture, preview.flat, unit)
  end
  if not shown and display and SetPortraitTextureFromCreatureDisplayID then
    shown = pcall(SetPortraitTextureFromCreatureDisplayID, preview.flat, display)
  end
  if not shown then
    preview.flat:SetTexture(raceIcon(character))
  end
end

local function wantsLiveDress(character, unit)
  local c = character or {}
  return unit == "player" and isPlayerCharacter(c) and c.wearing and true or false
end

local function loadBody(model, character, unit, display, live)
  if model.SetKeepModelOnHide then pcall(model.SetKeepModelOnHide, model, true) end
  if model.SetAutoDress then pcall(model.SetAutoDress, model, live and true or false) end
  model:Show()
  local dressedLive = false
  if unit and model.SetUnit then
    local ok, success = pcall(model.SetUnit, model, unit, false)
    dressedLive = ok and success ~= false
  end
  if (not dressedLive or model.forceDisplay) and model.SetDisplayInfo then
    local ids = displayFallbacks(character)
    local id = display or ids[1]
    if model.displayTry and ids[model.displayTry] then id = ids[model.displayTry] end
    if id then pcall(model.SetDisplayInfo, model, id) end
    dressedLive = false
  end
  return dressedLive
end

local function showModel(preview, character, equipment, unit, display)
  if preview.applying then return end
  preview.applying = true
  preview.flat:Hide()
  local model = preview.model
  preview.wantModel = {
    character = character,
    equipment = equipment,
    unit = unit,
    display = display,
  }
  if not sizeModel(preview) then
    preview.needLayout = true
    model:Show()
    preview.applying = false
    return
  end
  preview.needLayout = false
  local live = wantsLiveDress(character, unit)
  local bodyKey = table.concat({
    tostring(unit or ""),
    tostring(display or ""),
    live and "live" or "snap",
    tostring(character and character.name or ""),
    tostring(model.displayTry or 1),
    model.forceDisplay and "display" or "unit",
  }, ":")
  local dressedLive = false
  if preview.bodyKey == bodyKey and model:IsShown() and model.loaded then
    dressedLive = live
  else
    model.loaded = false
    dressedLive = loadBody(model, character, unit, display, live)
    preview.bodyKey = bodyKey
  end
  model.dressTries = 0
  model.pendingDress = {
    live = live and dressedLive,
    equipment = equipment,
  }
  if model.loaded then applyPendingDress(model) end
  preview.applying = false
  preview.loadTries = (preview.loadTries or 0) + 1
  if C_Timer and C_Timer.After then
    C_Timer.After(0.25, function()
      if preview.model ~= model or ensureMode() ~= "3d" or not preview.wantModel then return end
      if model.loaded then
        if model.pendingDress then applyPendingDress(model) end
        return
      end
      if preview.loadTries < 4 then
        local want = preview.wantModel
        if model.forceDisplay or not want.unit then
          model.displayTry = (model.displayTry or 1) + 1
        else
          model.forceDisplay = true
        end
        preview.bodyKey = nil
        showModel(preview, want.character, want.equipment, want.unit, want.display)
        return
      end
      model.loaded = true
      applyPendingDress(model)
    end)
  end
end

function WGA.RefreshCharPreview(doll, equipment, character)
  local preview = doll and doll.preview
  if not preview then return end
  paintButtons(preview)
  if not character or not character.name or character.name == "" then
    preview.model.pendingDress = nil
    preview.model:Hide()
    preview.flat:Hide()
    return
  end
  if isPlayerCharacter(character) then
    character.is_self = true
  end
  local unit = findUnit(character)
  local display = displayId(character)
  if unit and UnitSex then
    local sex = UnitSex(unit)
    if sex == 2 or sex == 3 then
      character.sex = sex
      display = displayId(character) or display
    end
  end
  if ensureMode() == "2d" then
    preview.wantModel = nil
    preview.tries = 0
    showFlat(preview, character, unit, display)
  else
    local viewKey = tostring(character.name or "") .. ":" .. tostring(unit or "") .. ":" .. tostring(character.wearing and "1" or "0")
    if preview.viewKey ~= viewKey then
      preview.viewKey = viewKey
      preview.loadTries = 0
      preview.model.displayTry = 1
      preview.model.forceDisplay = false
      preview.model.loaded = false
      preview.bodyKey = nil
    end
    showModel(preview, character, equipment, unit, display)
  end
end

function WGA.AttachCharPreview(doll, center)
  if not doll or not center or doll.preview then return end
  local preview = CreateFrame("Frame", nil, center)
  preview:SetPoint("TOPLEFT", 0, -62)
  preview:SetPoint("BOTTOMRIGHT", 0, 26)
  doll.preview = preview

  local flat = preview:CreateTexture(nil, "ARTWORK")
  flat:SetPoint("CENTER")
  flat:SetSize(96, 96)
  flat:Hide()
  preview.flat = flat

  local model = CreateFrame("DressUpModel", nil, preview)
  model:SetPoint("TOPLEFT", preview, "TOPLEFT", 0, 0)
  model:SetSize(180, 220)
  model:EnableMouse(true)
  model:EnableMouseWheel(true)
  if model.SetKeepModelOnHide then pcall(model.SetKeepModelOnHide, model, true) end
  model.facing = 0.4
  model.camScale = 1
  model:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    self.dragging = true
    self.lastX = GetCursorPosition()
  end)
  model:SetScript("OnMouseUp", function(self)
    self.dragging = false
  end)
  model:SetScript("OnHide", function(self)
    self.dragging = false
  end)
  pcall(model.SetScript, model, "OnModelLoaded", function(self)
    self.loaded = true
    if self.dressing then return end
    applyPendingDress(self)
  end)
  model:SetScript("OnUpdate", function(self)
    if self.needDress and self.loaded and not self.dressing then
      applyPendingDress(self)
    end
    if not self.dragging then return end
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
      self.dragging = false
      return
    end
    local x = GetCursorPosition()
    local scale = self:GetEffectiveScale() or 1
    local dx = (x - (self.lastX or x)) / scale
    self.lastX = x
    self.facing = (self.facing or 0) + dx * 0.02
    applyCamera(self)
  end)
  model:SetScript("OnMouseWheel", function(self, delta)
    local scale = self.camScale or 1
    if delta > 0 then scale = scale / 1.15 else scale = scale * 1.15 end
    if scale < 0.45 then scale = 0.45 end
    if scale > 2.4 then scale = 2.4 end
    self.camScale = scale
    applyCamera(self)
  end)
  preview.model = model
  preview:SetScript("OnSizeChanged", function()
    if preview.applying then
      sizeModel(preview)
      return
    end
    sizeModel(preview)
    local want = preview.wantModel
    if want and ensureMode() == "3d" and preview.needLayout then
      showModel(preview, want.character, want.equipment, want.unit, want.display)
    end
  end)
  preview:SetScript("OnShow", function()
    local want = preview.wantModel
    if want and ensureMode() == "3d" then
      preview.bodyKey = nil
      preview.loadTries = 0
      preview.model.loaded = false
      showModel(preview, want.character, want.equipment, want.unit, want.display)
    end
  end)

  local Widgets = WGA.Widgets
  local function modeButton(text, mode)
    local btn
    if Widgets and Widgets.Button then
      btn = Widgets:Button(center, text, 44, 20)
    else
      btn = CreateFrame("Button", nil, center, "UIPanelButtonTemplate")
      btn:SetSize(44, 20)
      btn:SetText(text)
    end
    btn:SetPoint("BOTTOM", center, "BOTTOM", mode == "2d" and -26 or 26, 2)
    btn:SetScript("OnClick", function()
      WGADB = WGADB or {}
      WGADB.char_preview_mode = mode
      WGA.RefreshCharPreview(doll, doll._lastEquipment, doll._lastCharacter)
    end)
    return btn
  end
  preview.btn2d = modeButton("2D", "2d")
  preview.btn3d = modeButton("3D", "3d")

  local watch = CreateFrame("Frame")
  watch:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  watch:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  watch:SetScript("OnEvent", function(_, event)
    local visible = doll.IsVisible and doll:IsVisible() or doll:IsShown()
    if not visible then return end
    local c = doll._lastCharacter
    if event == "PLAYER_EQUIPMENT_CHANGED" and c and c.is_self then
      WGA.RefreshCharPreview(doll, doll._lastEquipment, c)
    elseif event == "GET_ITEM_INFO_RECEIVED" and preview.model.dressPending and preview.model.loaded then
      applyPendingDress(preview.model)
    end
  end)
  preview.watch = watch
end
