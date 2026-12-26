--[[ 法师解读未翻译卷轴。每次点击只尝试一张，施法走安全按钮。 ]]

local SPELL_ID = 1296017
local FALLBACK_TEXT = "A Mage can decipher this with their Comprehension skill."
local SCROLLS = {
  [211780] = 1, [211785] = 1, [211786] = 1, [211787] = 1,
  [211784] = 15, [211853] = 15, [211854] = 15, [211855] = 15,
  [213543] = 50, [213544] = 50, [213545] = 50, [213546] = 50, [213547] = 50,
  [281015] = 175, [281016] = 175, [281017] = 175, [281018] = 175,
}
local VALID_POINTS = {
  CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
  TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local button
local watchFrame
local armWatch
local hooksReady = false
local pending, elapsed, bindingsPending = false, 0, false
local requested = {}
local state = { count = 0, eligible = 0, reason = "尚未检查" }

_G.BINDING_HEADER_WGA = "WGA"
_G.BINDING_NAME_WGA_COMPREHEND = "解读下一张卷轴"

local function ensureDB()
  WGADB = WGADB or {}
  if type(WGADB.comprehend) ~= "table" then WGADB.comprehend = {} end
  local db = WGADB.comprehend
  if db.enabled == nil then db.enabled = true end
  if type(db.buttonPosition) ~= "table" then
    local old = AutoComprehendDB and AutoComprehendDB.buttonPosition
    if type(old) == "table" then
      db.buttonPosition = {
        point = old.point, relativePoint = old.relativePoint, x = old.x, y = old.y,
      }
    else
      db.buttonPosition = {}
    end
  end
  return db
end

function WGA.ComprehendOn()
  return ensureDB().enabled and true or false
end

function WGA.SetComprehend(on)
  ensureDB().enabled = on and true or false
  if WGA.RefreshComprehend then WGA.RefreshComprehend() end
  return WGADB.comprehend.enabled
end

local function secret(v)
  if type(v) == "nil" then return false end
  if type(issecretvalue) == "function" then
    local ok, yes = pcall(issecretvalue, v)
    if ok and yes then return true end
  end
  if type(canaccessvalue) == "function" then
    local ok, can = pcall(canaccessvalue, v)
    if ok and not can then return true end
  end
  return false
end

local function plain(v, kind)
  return type(v) == kind and not secret(v)
end

local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
  if ok then return a, b, c, d, e, f, g, h end
end

local function inCombat()
  return InCombatLockdown and InCombatLockdown()
end

local function otherAddonOn()
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "AutoComprehend")
    if ok and loaded then return true end
  end
  if IsAddOnLoaded then
    local ok, loaded = pcall(IsAddOnLoaded, "AutoComprehend")
    if ok and loaded then return true end
  end
  return false
end

local function playerIsMage()
  local _, classFile = call(UnitClass, "player")
  return plain(classFile, "string") and classFile == "MAGE"
end

local function bagInfo(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local info = call(C_Container.GetContainerItemInfo, bag, slot)
    if plain(info, "table") then return info end
    return nil
  end
  local _, count, locked, _, _, _, link, _, _, id = call(GetContainerItemInfo, bag, slot)
  if plain(id, "number") then
    return { stackCount = count, isLocked = locked, itemID = id, hyperlink = link }
  end
end

local function itemName(id)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local name = call(fn, id)
  if not plain(name, "string") and not requested[id] then
    requested[id] = true
    if C_Item and C_Item.RequestLoadItemDataByID then call(C_Item.RequestLoadItemDataByID, id) end
  end
  if plain(name, "string") then return name end
end

local function readTooltip(bag, slot)
  local lines, readable, red = {}, true, false
  if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return lines, false, false end
  local data = call(C_TooltipInfo.GetBagItem, bag, slot)
  if not plain(data, "table") or not plain(data.lines, "table") then return lines, false, false end
  for _, line in ipairs(data.lines) do
    if not plain(line, "table") then
      readable = false
    else
      for _, side in ipairs({ "left", "right" }) do
        local text = line[side .. "Text"]
        local color = line[side .. "Color"]
        if secret(text) then
          readable = false
        elseif plain(text, "string") and text ~= "" then
          lines[#lines + 1] = text
          if plain(color, "table") and plain(color.r, "number") and plain(color.g, "number") and plain(color.b, "number") then
            if color.r > 0.8 and color.g < 0.3 and color.b < 0.3 then red = true end
          else
            readable = false
          end
        end
      end
    end
  end
  return lines, readable and #lines >= 2, red
end

local function spellReady()
  if not playerIsMage() then return false, "当前角色不是法师" end
  local known
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    known = call(C_SpellBook.IsSpellKnown, SPELL_ID)
  else
    known = call(IsPlayerSpell or IsSpellKnown, SPELL_ID)
  end
  if secret(known) or known ~= true then return false, "尚未学会解读，或暂时无法确认" end
  return true, "已学会解读"
end

local function scan()
  local result = { count = 0, eligible = 0 }
  local slotsAPI = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local maxBag = plain(NUM_BAG_SLOTS, "number") and NUM_BAG_SLOTS or 4
  for bag = 0, maxBag do
    local slots = call(slotsAPI, bag)
    if plain(slots, "number") then
      for slot = 1, slots do
        local info = bagInfo(bag, slot)
        if info and plain(info.itemID, "number") then
          local name = itemName(info.itemID)
          local lines, readable, red = readTooltip(bag, slot)
          local recognized = SCROLLS[info.itemID] ~= nil
          if not recognized and readable then
            for i = 1, #lines do
              if lines[i]:find(FALLBACK_TEXT, 1, true) then
                recognized = true
                break
              end
            end
          end
          if recognized then
            local count = plain(info.stackCount, "number") and info.stackCount or 1
            local unlocked = not secret(info.isLocked) and info.isLocked == false
            result.count = result.count + count
            if readable and not red and unlocked and name then
              result.eligible = result.eligible + count
              result.next = result.next or { bag = bag, slot = slot, id = info.itemID, name = name }
            end
          end
        end
      end
    end
  end
  return result
end

local function disarm()
  if not button then return end
  button:SetAttribute("*type1", nil)
  button:SetAttribute("*spell1", nil)
  button:SetAttribute("*target-bag1", nil)
  button:SetAttribute("*target-slot1", nil)
end

local function applyBindings()
  if not button then return end
  if inCombat() then bindingsPending = true; return end
  if not ClearOverrideBindings or not SetOverrideBindingClick or not GetBindingKey then return end
  ClearOverrideBindings(button)
  if WGA.ComprehendOn() and playerIsMage() and not otherAddonOn() then
    for _, key in ipairs({ GetBindingKey("WGA_COMPREHEND") }) do
      SetOverrideBindingClick(button, false, key, "WGAComprehendButton", "LeftButton")
    end
  end
  bindingsPending = false
end

local function positionButton()
  if not button then return end
  local p = ensureDB().buttonPosition
  button:ClearAllPoints()
  if type(p) == "table" and VALID_POINTS[p.point] and VALID_POINTS[p.relativePoint]
      and plain(p.x, "number") and plain(p.y, "number") then
    button:SetPoint(p.point, UIParent, p.relativePoint, p.x, p.y)
  else
    button:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
  end
end

local function setLabel(text)
  if button and button.label then button.label:SetText(text) end
end

function WGA.RefreshComprehend()
  if not button then return end
  if inCombat() then
    pending = true
    setLabel("解读 (战斗中)")
    button:SetAlpha(0.45)
    return
  end
  pending, elapsed = false, 0
  disarm()
  local show = WGA.ComprehendOn() and playerIsMage() and not otherAddonOn()
  if not show then
    button:Hide()
    applyBindings()
    return
  end
  button:Show()
  state = scan()
  local known, spellReason = spellReady()
  state.reason = spellReason
  local busy = call(UnitCastingInfo, "player")
  local channel = call(UnitChannelInfo, "player")
  local cursor = call(SpellIsTargeting)
  local ready = known and state.next ~= nil
  if secret(busy) or busy ~= nil or secret(channel) or channel ~= nil then
    ready, state.reason = false, "正在施法"
  elseif secret(cursor) or cursor == true then
    ready, state.reason = false, "正在选择目标，请先取消"
  elseif known and not state.next then
    state.reason = "没有符合条件的卷轴"
  end
  if not RegisterStateDriver or not C_Container or not C_Container.UseContainerItem then
    ready, state.reason = false, "当前客户端缺少安全施法支持"
  end
  if ready then
    button:SetAttribute("*spell1", SPELL_ID)
    button:SetAttribute("*target-bag1", state.next.bag)
    button:SetAttribute("*target-slot1", state.next.slot)
    button:SetAttribute("*type1", "spell")
    state.reason = "就绪"
  end
  state.ready = ready
  setLabel("解读 (" .. tostring(state.eligible) .. ")")
  if button.label and button.label.GetStringWidth then
    button:SetWidth(math.max(120, (button.label:GetStringWidth() or 80) + 28))
  end
  button:SetAlpha(ready and 1 or 0.45)
  if bindingsPending then applyBindings() end
end

local function createButton()
  if button or inCombat() then
    pending = true
    return
  end
  ensureDB()
  button = CreateFrame("Button", "WGAComprehendButton", UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
  button:SetSize(120, 34)
  button:SetMovable(true)
  button:SetClampedToScreen(true)
  button:RegisterForClicks("AnyUp")
  button:RegisterForDrag("RightButton")
  button:SetAttribute("useOnKeyDown", false)
  button:SetFrameStrata("MEDIUM")
  local border = button:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(button)
  border:SetColorTexture(0.48, 0.39, 0.23, 1)
  local background = button:CreateTexture(nil, "BORDER")
  background:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
  background:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
  background:SetColorTexture(0.055, 0.065, 0.085, 0.96)
  local highlight = button:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints(background)
  highlight:SetColorTexture(0.85, 0.70, 0.38, 0.14)
  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  button.label:SetPoint("CENTER")
  button.label:SetTextColor(1, 0.88, 0.60)
  button.label:SetShadowColor(0, 0, 0, 1)
  button.label:SetShadowOffset(1, -1)
  if button.label.SetWordWrap then button.label:SetWordWrap(false) end
  positionButton()
  button:SetAttribute("_onstate-combat", [[
    if newstate == "combat" then
      self:SetAttribute("*type1", nil)
      self:SetAttribute("*spell1", nil)
      self:SetAttribute("*target-bag1", nil)
      self:SetAttribute("*target-slot1", nil)
    end
  ]])
  if RegisterStateDriver then RegisterStateDriver(button, "combat", "[combat] combat; peace") end
  button:SetScript("PreClick", function(_, mouseButton)
    if not inCombat() and mouseButton == "LeftButton" then WGA.RefreshComprehend() end
  end)
  button:SetScript("PostClick", function(_, mouseButton)
    if not inCombat() and mouseButton == "LeftButton" then
      pending = true
      armWatch()
    end
  end)
  button:SetScript("OnDragStart", function(self)
    if not inCombat() then self:StartMoving() end
  end)
  button:SetScript("OnDragStop", function(self)
    if inCombat() then return end
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    ensureDB().buttonPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
  end)
  button:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("解读卷轴")
    GameTooltip:AddLine(inCombat() and "战斗中不能解读" or (state.reason or ""), 1, 1, 1, true)
    if not inCombat() and state.next and state.next.name then
      GameTooltip:AddLine(state.next.name, 0.4, 1, 0.4)
    end
    GameTooltip:AddLine("左键点击尝试一次。右键拖动可移动。", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  button:Hide()
  applyBindings()
  WGA.RefreshComprehend()
end

local function onWatchUpdate(_, delta)
  if not pending or inCombat() then
    if watchFrame then watchFrame:SetScript("OnUpdate", nil) end
    return
  end
  elapsed = elapsed + delta
  if elapsed < 0.12 then return end
  if not button and playerIsMage() then createButton() end
  WGA.RefreshComprehend()
  if not pending and watchFrame then
    watchFrame:SetScript("OnUpdate", nil)
  end
end

armWatch = function()
  if not watchFrame or not pending or inCombat() then return end
  if watchFrame:GetScript("OnUpdate") then return end
  elapsed = 0
  watchFrame:SetScript("OnUpdate", onWatchUpdate)
end

function WGA.InitComprehend()
  ensureDB()
  if hooksReady then
    if playerIsMage() and not button then createButton() end
    WGA.RefreshComprehend()
    return
  end
  hooksReady = true
  local frame = CreateFrame("Frame")
  watchFrame = frame
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterEvent("SPELLS_CHANGED")
  frame:RegisterEvent("PLAYER_REGEN_DISABLED")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:RegisterEvent("UPDATE_BINDINGS")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  frame:RegisterEvent("ITEM_LOCK_CHANGED")
  frame:RegisterEvent("SKILL_LINES_CHANGED")
  frame:RegisterEvent("UNIT_SPELLCAST_STOP")
  frame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
  frame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_REGEN_DISABLED" then
      pending = true
      if button then
        setLabel("解读 (战斗中)")
        button:SetAlpha(0.45)
      end
      if watchFrame then watchFrame:SetScript("OnUpdate", nil) end
      return
    end
    if event == "PLAYER_REGEN_ENABLED" then
      if not button and playerIsMage() then createButton() end
      pending = true
      armWatch()
      return
    end
    if event == "UPDATE_BINDINGS" then
      applyBindings()
      return
    end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_SUCCEEDED" then
      if secret(unit) or unit ~= "player" then return end
    end
    if not playerIsMage() or not WGA.ComprehendOn() then return end
    if event == "GET_ITEM_INFO_RECEIVED" then
      local itemID = plain(unit, "number") and unit or nil
      if not itemID or (not requested[itemID] and not SCROLLS[itemID]) then return end
    end
    pending = true
    armWatch()
  end)
  if playerIsMage() then createButton() end
end
