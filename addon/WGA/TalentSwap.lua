--[[ 天赋联动：按当前角色把主/次天赋绑到装备方案和冷却方案。
     切天赋时可自动换装、换冷却设置。换装反向切天赋默认关闭。 ]]

WGA = WGA or {}

local NONE = "none"
local DEFAULT_LAYOUT = 0
local events
local ready = false
local pendingGear = nil
local pendingLayout = nil
local pendingTalent = nil
local ourGearSwap = false
local ourTalentSwitch = false
local applying = false
local reloadHinted = false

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
  local ok, a, b, c, d, e, f, g, h, i = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c, d, e, f, g, h, i
end

local function say(msg)
  print("|cff33ff99WGA|r " .. tostring(msg))
end

local function inCombat()
  if InCombatLockdown and InCombatLockdown() then return true end
  if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  return false
end

local function casting()
  if UnitCastingInfo and UnitCastingInfo("player") then return true end
  if UnitChannelInfo and UnitChannelInfo("player") then return true end
  return false
end

local function busy()
  return inCombat() or casting()
end

local function charKey()
  if WGA.CharStorageKey then
    local key = WGA.CharStorageKey()
    if type(key) == "string" and key ~= "" then return key end
  end
  local name = call(UnitName, "player")
  local realm = call(GetNormalizedRealmName) or call(GetRealmName) or ""
  if plain(name, "string") and name ~= "" then
    return tostring(realm) .. "|" .. name
  end
  return nil
end

local function ensureStore()
  WGADB = WGADB or {}
  if type(WGADB.talent_swap) ~= "table" then
    WGADB.talent_swap = {}
  end
  return WGADB.talent_swap
end

local function defaultCfg()
  return {
    auto_gear = true,
    auto_cd = true,
    reverse = false,
    groups = {},
  }
end

local function cfg()
  local store = ensureStore()
  local key = charKey()
  if not key then return defaultCfg() end
  local row = store[key]
  if type(row) ~= "table" then
    row = defaultCfg()
    store[key] = row
  end
  if row.auto_gear == nil then row.auto_gear = true end
  if row.auto_cd == nil then row.auto_cd = true end
  if row.reverse == nil then row.reverse = false end
  if type(row.groups) ~= "table" then row.groups = {} end
  return row
end

local function groupBind(index)
  local row = cfg()
  local g = row.groups[index]
  if type(g) ~= "table" then
    g = {}
    row.groups[index] = g
  end
  return g
end

local function numSpecGroups()
  local n = call(C_SpecializationInfo and C_SpecializationInfo.GetNumSpecGroups)
    or call(GetNumSpecGroups)
    or 1
  n = tonumber(n) or 1
  if n < 1 then n = 1 end
  if n > 2 then n = 2 end
  return n
end

local function activeSpecGroup()
  local a = call(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup)
    or call(GetActiveSpecGroup)
    or 1
  a = tonumber(a) or 1
  if a < 1 then a = 1 end
  if a > 2 then a = 2 end
  return a
end

local function groupLabel(index, total)
  total = total or numSpecGroups()
  if total >= 2 then
    return (index == 1) and "主天赋" or "次天赋"
  end
  return "天赋"
end

local function loadCooldownAddon()
  local loaded = false
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    loaded = call(C_AddOns.IsAddOnLoaded, "Blizzard_CooldownViewer") and true or false
  elseif IsAddOnLoaded then
    loaded = call(IsAddOnLoaded, "Blizzard_CooldownViewer") and true or false
  end
  if loaded then return true end
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if load then pcall(load, "Blizzard_CooldownViewer") end
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    return call(C_AddOns.IsAddOnLoaded, "Blizzard_CooldownViewer") and true or false
  end
  if IsAddOnLoaded then
    return call(IsAddOnLoaded, "Blizzard_CooldownViewer") and true or false
  end
  return false
end

local function cooldownAvailable()
  if not (C_CooldownViewer and C_CooldownViewer.IsCooldownViewerAvailable) then
    return false, "当前客户端没有冷却管理器"
  end
  local ok, reason = call(C_CooldownViewer.IsCooldownViewerAvailable)
  if ok then return true end
  if plain(reason, "string") and reason ~= "" then
    return false, reason
  end
  return false, "请先在高级选项打开「启用冷却管理器」"
end

local function layoutManager()
  loadCooldownAddon()
  if not CooldownViewerSettings or not CooldownViewerSettings.GetLayoutManager then
    return nil
  end
  local mgr = call(CooldownViewerSettings.GetLayoutManager, CooldownViewerSettings)
  if type(mgr) ~= "table" then return nil end
  if mgr.IsLoaded and not call(mgr.IsLoaded, mgr) then return nil end
  return mgr
end

local function currentSpecTag()
  if CooldownViewerUtil and CooldownViewerUtil.GetCurrentClassAndSpecTag then
    return call(CooldownViewerUtil.GetCurrentClassAndSpecTag)
  end
  return nil
end

local function layoutName(layout)
  if type(layout) ~= "table" then return nil end
  if CooldownManagerLayout_GetName then
    local name = call(CooldownManagerLayout_GetName, layout)
    if plain(name, "string") and name ~= "" then return name end
  end
  if plain(layout.layoutName, "string") and layout.layoutName ~= "" then
    return layout.layoutName
  end
  return nil
end

local function layoutIdOf(layout)
  if type(layout) ~= "table" then return nil end
  if CooldownManagerLayout_GetID then
    local id = call(CooldownManagerLayout_GetID, layout)
    if plain(id, "number") then return id end
  end
  if plain(layout.layoutID, "number") then return layout.layoutID end
  return nil
end

local function layoutSpecTag(layout)
  if type(layout) ~= "table" then return nil end
  if CooldownManagerLayout_GetClassAndSpecTag then
    return call(CooldownManagerLayout_GetClassAndSpecTag, layout)
  end
  return layout.classAndSpecTag
end

function WGA.TalentSwapCharText()
  local name = call(UnitName, "player")
  if not plain(name, "string") or name == "" then name = "当前角色" end
  local total = numSpecGroups()
  local active = activeSpecGroup()
  return string.format("当前角色：%s    当前天赋：%s", name, groupLabel(active, total))
end

function WGA.TalentSwapGroupCount()
  return numSpecGroups()
end

function WGA.TalentSwapGroupLabel(index)
  return groupLabel(index, numSpecGroups())
end

local function configIDForGroup(index)
  index = tonumber(index) or 1
  local cid = call(C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup, index)
  if plain(cid, "number") and cid > 0 then return cid end
  if index == activeSpecGroup() then
    cid = call(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    if plain(cid, "number") and cid > 0 then return cid end
  end
  return nil
end

local function hintFromConfig(configID)
  if not configID or not (C_Traits and C_Traits.GetConfigInfo) then return "" end
  local info = call(C_Traits.GetConfigInfo, configID)
  if type(info) ~= "table" or secret(info) or type(info.treeIDs) ~= "table" then return "" end
  local treeID = info.treeIDs[1]
  if not treeID or secret(treeID) or not C_Traits.GetGroupDisplayInfoByTreeID then return "" end
  local groups = call(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
  if type(groups) ~= "table" or secret(groups) then return "" end
  local ordered, gids = {}, {}
  for _, g in ipairs(groups) do
    if type(g) == "table" and not secret(g) then
      local gid = g.groupID or g.ID or g.traitNodeGroupID
      local name = ""
      if plain(g.displayName, "string") then name = g.displayName
      elseif plain(g.name, "string") then name = g.name end
      if gid and not secret(gid) then
        ordered[#ordered + 1] = { id = gid, name = name, order = tonumber(g.orderIndex) or 0 }
      end
    end
  end
  table.sort(ordered, function(a, b) return a.order < b.order end)
  for i = 1, #ordered do gids[i] = ordered[i].id end
  if #gids == 0 or not C_Traits.GetGroupCurrencyInfo then return "" end
  local infos = call(C_Traits.GetGroupCurrencyInfo, configID, gids)
  if type(infos) ~= "table" then return "" end
  local spent = {}
  for _, row in ipairs(infos) do
    if type(row) == "table" then
      local gid = row.traitNodeGroupID or row.groupID
      local n = 0
      if type(row.currencyInfos) == "table" then
        local first = row.currencyInfos[1]
        if type(first) == "table" then
          n = tonumber(first.spent) or tonumber(first.spentInTree) or 0
        else
          for _, c in ipairs(row.currencyInfos) do
            n = n + (tonumber(c.spent) or 0)
          end
        end
      end
      if gid then spent[gid] = n end
    end
  end
  local bestName, bestPts, bits = "", -1, {}
  for i = 1, math.min(3, #ordered) do
    local pts = spent[ordered[i].id] or 0
    bits[#bits + 1] = tostring(pts)
    if pts > bestPts then
      bestPts = pts
      bestName = ordered[i].name
    end
  end
  if bestPts <= 0 or bestName == "" or #bits == 0 then return "" end
  return string.format("%s(%s)", bestName, table.concat(bits, "/"))
end

local function hintFromSnapshot(index)
  local key = charKey()
  local snap = key and WGADB and WGADB.chars and WGADB.chars[key]
  local groups = snap and snap.talents and snap.talents.groups
  if type(groups) ~= "table" then return "" end
  local g = groups[index]
  if type(g) ~= "table" then
    for _, row in ipairs(groups) do
      if type(row) == "table" and tonumber(row.index) == index then
        g = row
        break
      end
    end
  end
  local tabs = g and g.tabs
  if type(tabs) ~= "table" or #tabs == 0 then return "" end
  local ordered = {}
  for i, tab in ipairs(tabs) do
    if type(tab) == "table" then
      ordered[#ordered + 1] = {
        name = plain(tab.name, "string") and tab.name or "",
        pts = tonumber(tab.points_spent) or 0,
        order = tonumber(tab.order_index) or i,
      }
    end
  end
  table.sort(ordered, function(a, b) return a.order < b.order end)
  local bestName, bestPts, bits = "", -1, {}
  for i = 1, math.min(3, #ordered) do
    bits[#bits + 1] = tostring(ordered[i].pts)
    if ordered[i].pts > bestPts then
      bestPts = ordered[i].pts
      bestName = ordered[i].name
    end
  end
  if bestPts <= 0 or bestName == "" or #bits == 0 then return "" end
  return string.format("%s(%s)", bestName, table.concat(bits, "/"))
end

function WGA.TalentSwapGroupHint(index)
  local hint = hintFromConfig(configIDForGroup(index))
  if hint ~= "" then return hint end
  return hintFromSnapshot(index)
end

function WGA.TalentSwapGet()
  local row = cfg()
  return {
    auto_gear = row.auto_gear and true or false,
    auto_cd = row.auto_cd and true or false,
    reverse = row.reverse and true or false,
  }
end

function WGA.TalentSwapSetFlag(key, on)
  local row = cfg()
  if key ~= "auto_gear" and key ~= "auto_cd" and key ~= "reverse" then return end
  row[key] = on and true or false
end

function WGA.TalentSwapCooldownHint()
  local ok, reason = cooldownAvailable()
  if ok then return nil end
  return reason or "请先在高级选项打开「启用冷却管理器」"
end

function WGA.TalentSwapGearOptions()
  local opts = { { id = NONE, label = "不切换" } }
  if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs) then
    return opts
  end
  local ids = call(C_EquipmentSet.GetEquipmentSetIDs)
  if type(ids) ~= "table" then return opts end
  for _, setId in ipairs(ids) do
    if plain(setId, "number") then
      local name = call(C_EquipmentSet.GetEquipmentSetInfo, setId)
      if not plain(name, "string") or name == "" then
        name = "方案 " .. tostring(setId)
      end
      opts[#opts + 1] = { id = setId, label = name }
    end
  end
  return opts
end

function WGA.TalentSwapCooldownOptions()
  local opts = { { id = NONE, label = "不切换" } }
  local ok = cooldownAvailable()
  if not ok then return opts end
  opts[#opts + 1] = { id = DEFAULT_LAYOUT, label = "默认方案" }
  local mgr = layoutManager()
  if not mgr or not mgr.EnumerateLayouts then return opts end
  local tag = currentSpecTag()
  local list = {}
  local enumOk, iter, state, first = pcall(mgr.EnumerateLayouts, mgr)
  if enumOk and type(iter) == "function" then
    for layoutID, layout in iter, state, first do
      if plain(layoutID, "number") and layoutID ~= DEFAULT_LAYOUT then
        local specTag = layoutSpecTag(layout)
        if (not tag) or (not specTag) or specTag == tag then
          list[#list + 1] = {
            id = layoutID,
            label = layoutName(layout) or ("方案 " .. tostring(layoutID)),
          }
        end
      end
    end
  end
  table.sort(list, function(a, b)
    return tostring(a.label) < tostring(b.label)
  end)
  for _, row in ipairs(list) do
    opts[#opts + 1] = row
  end
  return opts
end

local function optionHas(opts, id)
  for _, opt in ipairs(opts or {}) do
    if opt.id == id then return true, opt.label end
  end
  return false
end

function WGA.TalentSwapGetGear(index)
  local g = groupBind(index)
  local setId = tonumber(g.set_id)
  if not setId then return NONE end
  local opts = WGA.TalentSwapGearOptions()
  if optionHas(opts, setId) then return setId end
  return setId
end

function WGA.TalentSwapGetCooldown(index)
  local g = groupBind(index)
  if g.layout_id == nil then return NONE end
  local layoutId = tonumber(g.layout_id)
  if layoutId == nil then return NONE end
  return layoutId
end

function WGA.TalentSwapGearLabel(index)
  local g = groupBind(index)
  local setId = tonumber(g.set_id)
  if not setId then return "不切换" end
  local opts = WGA.TalentSwapGearOptions()
  local hit, label = optionHas(opts, setId)
  if hit then return label end
  local name = g.set_name
  if type(name) == "string" and name ~= "" then
    return name .. "（已失效）"
  end
  return "方案已失效"
end

function WGA.TalentSwapCooldownLabel(index)
  local g = groupBind(index)
  if g.layout_id == nil then return "不切换" end
  local layoutId = tonumber(g.layout_id)
  local opts = WGA.TalentSwapCooldownOptions()
  local hit, label = optionHas(opts, layoutId)
  if hit then return label end
  local name = g.layout_name
  if type(name) == "string" and name ~= "" then
    return name .. "（已失效）"
  end
  return "方案已失效"
end

function WGA.TalentSwapSetGear(index, setId)
  local g = groupBind(index)
  if setId == nil or setId == NONE then
    g.set_id = nil
    g.set_name = nil
    return
  end
  setId = tonumber(setId)
  if not setId then return end
  g.set_id = setId
  local name = call(C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo, setId)
  g.set_name = plain(name, "string") and name or g.set_name
end

function WGA.TalentSwapSetCooldown(index, layoutId)
  local g = groupBind(index)
  if layoutId == nil or layoutId == NONE then
    g.layout_id = nil
    g.layout_name = nil
    return
  end
  layoutId = tonumber(layoutId)
  if layoutId == nil then return end
  g.layout_id = layoutId
  if layoutId == DEFAULT_LAYOUT then
    g.layout_name = "默认方案"
    return
  end
  local mgr = layoutManager()
  if mgr and mgr.GetLayout then
    local layout = call(mgr.GetLayout, mgr, layoutId)
    g.layout_name = layoutName(layout) or g.layout_name
  end
end

local function findSetId(bind)
  if type(bind) ~= "table" then return nil end
  local setId = tonumber(bind.set_id)
  if setId and C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo then
    local name = call(C_EquipmentSet.GetEquipmentSetInfo, setId)
    if plain(name, "string") and name ~= "" then
      return setId, name
    end
  end
  local want = bind.set_name
  if type(want) == "string" and want ~= "" and C_EquipmentSet and C_EquipmentSet.GetEquipmentSetID then
    local id = call(C_EquipmentSet.GetEquipmentSetID, want)
    if plain(id, "number") then
      bind.set_id = id
      return id, want
    end
  end
  return nil, want
end

local function findLayoutId(bind)
  if type(bind) ~= "table" or bind.layout_id == nil then return nil end
  local layoutId = tonumber(bind.layout_id)
  if layoutId == DEFAULT_LAYOUT then return DEFAULT_LAYOUT, "默认方案" end
  local mgr = layoutManager()
  if mgr and layoutId and mgr.GetLayout then
    local layout = call(mgr.GetLayout, mgr, layoutId)
    if layout then
      return layoutId, layoutName(layout) or bind.layout_name
    end
  end
  local want = bind.layout_name
  if mgr and type(want) == "string" and want ~= "" and mgr.GetLayoutByName then
    local layout = call(mgr.GetLayoutByName, mgr, want, currentSpecTag())
    local id = layoutIdOf(layout)
    if id then
      bind.layout_id = id
      return id, want
    end
  end
  return nil, want
end

local function gearEquipped(setId)
  if not setId or not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo) then
    return false
  end
  local name, _, _, equipped = call(C_EquipmentSet.GetEquipmentSetInfo, setId)
  return plain(name, "string") and equipped and true or false
end

local function applyGear(setId, label)
  if not setId then return true end
  if gearEquipped(setId) then return true end
  if not (C_EquipmentSet and C_EquipmentSet.UseEquipmentSet) then
    say("当前客户端不能换装")
    return false
  end
  if C_EquipmentSet.GetEquipmentSetInfo then
    local name, _, _, _, _, _, _, numLost = call(C_EquipmentSet.GetEquipmentSetInfo, setId)
    if not plain(name, "string") then
      say("装备方案已不存在：" .. tostring(label or setId))
      return false
    end
    if plain(numLost, "number") and numLost > 0 then
      say(string.format("装备方案「%s」有 %d 件不在背包，能换上的会先换上", name, numLost))
    end
  end
  ourGearSwap = true
  local ok = call(C_EquipmentSet.UseEquipmentSet, setId)
  if ok == false then
    ourGearSwap = false
    say("换装失败：" .. tostring(label or setId))
    return false
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(3, function()
      ourGearSwap = false
    end)
  end
  return true
end

local function activeLayoutId()
  local mgr = layoutManager()
  if not mgr then return nil end
  if mgr.IsUsingDefaultLayout and call(mgr.IsUsingDefaultLayout, mgr) then
    return DEFAULT_LAYOUT
  end
  if mgr.GetActiveLayoutID then
    local id = call(mgr.GetActiveLayoutID, mgr)
    if plain(id, "number") then return id end
  end
  return nil
end

local function refreshCooldownViewer()
  if CooldownViewerSettings then
    if CooldownViewerSettings.SaveCurrentLayout then
      pcall(CooldownViewerSettings.SaveCurrentLayout, CooldownViewerSettings)
    end
    if CooldownViewerSettings.RefreshLayout then
      pcall(CooldownViewerSettings.RefreshLayout, CooldownViewerSettings)
    end
  end
  local mgr = layoutManager()
  if mgr and mgr.SaveLayouts then
    pcall(mgr.SaveLayouts, mgr)
  end
  if EventRegistry and EventRegistry.TriggerEvent then
    pcall(EventRegistry.TriggerEvent, EventRegistry, "CooldownViewerSettings.OnDataChanged")
  end
end

local function applyCooldown(layoutId, label)
  if layoutId == nil then return true end
  local ok, reason = cooldownAvailable()
  if not ok then
    say(reason or "冷却管理器未开启")
    return false
  end
  local mgr = layoutManager()
  if not mgr then
    say("冷却方案还在载入，稍后再试")
    pendingLayout = layoutId
    return false
  end
  if activeLayoutId() == layoutId then return true end
  local applied = false
  if layoutId == DEFAULT_LAYOUT then
    if CooldownViewerSettings and CooldownViewerSettings.UseDefaultLayout then
      applied = pcall(CooldownViewerSettings.UseDefaultLayout, CooldownViewerSettings)
    elseif mgr.UseDefaultLayout then
      applied = pcall(mgr.UseDefaultLayout, mgr)
    end
  else
    if CooldownViewerSettings and CooldownViewerSettings.SetActiveLayoutByID then
      applied = pcall(CooldownViewerSettings.SetActiveLayoutByID, CooldownViewerSettings, layoutId)
    elseif mgr.SetActiveLayoutByID then
      applied = pcall(mgr.SetActiveLayoutByID, mgr, layoutId)
    end
  end
  refreshCooldownViewer()
  if activeLayoutId() == layoutId then
    reloadHinted = false
    return true
  end
  if not applied then
    say("切换冷却方案失败：" .. tostring(label or layoutId))
    return false
  end
  if not reloadHinted then
    reloadHinted = true
    say("冷却方案已保存。若屏幕上的冷却条没变，输入 /reload 后生效。")
  end
  return true
end

local function switchTalent(index)
  index = tonumber(index)
  if not index then return false end
  if activeSpecGroup() == index then return true end
  if busy() then
    pendingTalent = index
    say("战斗或施法中，脱战后切换到" .. groupLabel(index))
    return false
  end
  local setFn = (C_SpecializationInfo and C_SpecializationInfo.SetActiveSpecGroup) or SetActiveSpecGroup
  if type(setFn) ~= "function" then
    say("当前客户端不能切换天赋")
    return false
  end
  ourTalentSwitch = true
  local ok = pcall(setFn, index)
  if not ok then
    ourTalentSwitch = false
    say("切换天赋失败")
    return false
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(8, function()
      ourTalentSwitch = false
    end)
  end
  return true
end

local function applyGroup(index, doGear, doCd)
  local bind = groupBind(index)
  if doGear then
    local setId, setName = findSetId(bind)
    if bind.set_id or bind.set_name then
      if setId then
        if busy() then
          pendingGear = setId
        else
          applyGear(setId, setName)
        end
      else
        say("装备方案已不存在：" .. tostring(bind.set_name or "未命名"))
      end
    end
  end
  if doCd then
    local layoutId, layoutNameValue = findLayoutId(bind)
    if bind.layout_id ~= nil then
      if layoutId ~= nil then
        if busy() then
          pendingLayout = layoutId
        else
          applyCooldown(layoutId, layoutNameValue)
        end
      else
        say("冷却方案已不存在：" .. tostring(bind.layout_name or "未命名"))
      end
    end
  end
end

local function flushPending()
  if busy() then return end
  if applying then return end
  applying = true
  if pendingTalent then
    local index = pendingTalent
    pendingTalent = nil
    switchTalent(index)
  end
  if pendingGear then
    local setId = pendingGear
    pendingGear = nil
    applyGear(setId)
  end
  if pendingLayout then
    local layoutId = pendingLayout
    pendingLayout = nil
    applyCooldown(layoutId)
  end
  applying = false
end

local function uniqueGroupForSet(setId)
  setId = tonumber(setId)
  if not setId then return nil end
  local hit = nil
  local total = numSpecGroups()
  for i = 1, total do
    local bind = groupBind(i)
    local id = findSetId(bind)
    if id == setId then
      if hit then return nil end
      hit = i
    end
  end
  return hit
end

local function onTalentChanged()
  if applying then return end
  local fromReverse = ourTalentSwitch
  ourTalentSwitch = false
  local row = cfg()
  local index = activeSpecGroup()
  applying = true
  applyGroup(index, row.auto_gear, row.auto_cd or fromReverse)
  applying = false
  if C_Timer and C_Timer.After then
    C_Timer.After(0, flushPending)
  end
end

local function onGearSwapped(result, setID)
  if applying then return end
  if ourGearSwap then
    ourGearSwap = false
    return
  end
  if not result then return end
  local row = cfg()
  if not row.reverse then return end
  local index = uniqueGroupForSet(setID)
  if not index then return end
  if activeSpecGroup() ~= index then
    switchTalent(index)
    -- 切天赋成功后由天赋事件换冷却；若已在战斗中排队，脱战后走 flush
    if row.auto_cd or row.reverse then
      local bind = groupBind(index)
      local layoutId = findLayoutId(bind)
      if layoutId ~= nil and busy() then
        pendingLayout = layoutId
      end
    end
    return
  end
  applyGroup(index, false, true)
end

function WGA.InitTalentSwap()
  ensureStore()
  if ready then return end
  ready = true
  events = CreateFrame("Frame")
  events:RegisterEvent("PLAYER_LOGIN")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
  events:RegisterEvent("PLAYER_REGEN_ENABLED")
  events:RegisterEvent("UNIT_SPELLCAST_STOP")
  events:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
  pcall(events.RegisterEvent, events, "EQUIPMENT_SWAP_FINISHED")
  pcall(events.RegisterEvent, events, "COOLDOWN_VIEWER_DATA_LOADED")
  pcall(events.RegisterEvent, events, "PLAYER_SPECIALIZATION_CHANGED")
  events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ACTIVE_TALENT_GROUP_CHANGED" then
      onTalentChanged()
      return
    end
    if event == "EQUIPMENT_SWAP_FINISHED" then
      if secret(arg1) or secret(arg2) then return end
      onGearSwapped(arg1, arg2)
      return
    end
    if event == "PLAYER_REGEN_ENABLED" then
      flushPending()
      return
    end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
      if arg1 == "player" then flushPending() end
      return
    end
    if event == "COOLDOWN_VIEWER_DATA_LOADED" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGIN" then
      loadCooldownAddon()
      if pendingLayout or pendingGear or pendingTalent then
        flushPending()
      end
    end
  end)
end

function WGA.TalentSwapNoneId()
  return NONE
end
