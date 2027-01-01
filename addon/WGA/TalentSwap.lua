--[[ 天赋联动：按当前角色把主/次天赋绑到装备方案和冷却方案。
     切天赋时可自动换装、换冷却设置。换装反向切天赋默认关闭。
     战士还可以绑定姿态；切姿态需要点一次悬浮图标，因为游戏不允许插件直接施法。
     切换冷却方案后，冷却条要靠点一次按钮重载界面才会更新。 ]]

WGA = WGA or {}

local NONE = "none"
local DEFAULT_LAYOUT = 0
local events
local ready = false
local pendingGear = nil
local pendingLayout = nil
local pendingTalent = nil
local pendingStance = nil
local ourGearSwap = false
local ourTalentSwitch = false
local applying = false
local stanceBtn
local stanceHinted = false
local reloadBtn
local pendingReloadBtn = false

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

-- 冷却管理器的布局切换必须走安全调用，否则冷却条会被插件污染，时间不再刷新
local cdSecureDelegates = {}

local function invokeSecureBlizzard(fn, ...)
  if type(fn) ~= "function" then return false end
  local runner = nil
  if type(CreateSecureDelegate) == "function" then
    runner = cdSecureDelegates[fn]
    if not runner then
      local createdOk, created = pcall(CreateSecureDelegate, fn)
      if createdOk and type(created) == "function" then
        cdSecureDelegates[fn] = created
        runner = created
      end
    end
  end
  if runner then
    return pcall(runner, ...)
  end
  if type(securecallfunction) == "function" then
    return pcall(securecallfunction, fn, ...)
  end
  return false
end

local function secureBlizzardCall(fn, ...)
  local ok = invokeSecureBlizzard(fn, ...)
  return ok and true or false
end

local function secureBlizzardGet(fn, ...)
  local ok, a, b, c, d = invokeSecureBlizzard(fn, ...)
  if not ok then return nil end
  return a, b, c, d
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
  if UnitCastingInfo then
    local name = call(UnitCastingInfo, "player")
    if plain(name, "string") and name ~= "" then return true end
  end
  if UnitChannelInfo then
    local name = call(UnitChannelInfo, "player")
    if plain(name, "string") and name ~= "" then return true end
  end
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

local function playerClass()
  local _, classFile = call(UnitClass, "player")
  if plain(classFile, "string") then return classFile end
  return nil
end

function WGA.TalentSwapUsesStance()
  return playerClass() == "WARRIOR"
end

local function spellName(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.GetSpellName then
    local name = call(C_Spell.GetSpellName, spellID)
    if plain(name, "string") and name ~= "" then return name end
  end
  if GetSpellInfo then
    local name = call(GetSpellInfo, spellID)
    if plain(name, "string") and name ~= "" then return name end
  end
  return nil
end

local function stanceInfo(index)
  index = tonumber(index)
  if not index or not GetShapeshiftFormInfo then return nil end
  local icon, a, b, c, d = call(GetShapeshiftFormInfo, index)
  if secret(icon) then icon = nil end
  if secret(a) then a = nil end
  if secret(b) then b = nil end
  if secret(c) then c = nil end
  if secret(d) then d = nil end
  local name, active, spellID
  if plain(a, "string") then
    name = a
    active = b and true or false
    if plain(d, "number") then
      spellID = d
    elseif plain(c, "number") then
      spellID = c
    end
  else
    active = a and true or false
    if plain(c, "number") then spellID = c end
  end
  if (not plain(name, "string") or name == "") and spellID then
    name = spellName(spellID)
  end
  if not plain(name, "string") or name == "" then
    name = "姿态 " .. tostring(index)
  end
  return {
    index = index,
    name = name,
    active = active,
    spellID = spellID,
    icon = icon,
  }
end

local function eachStance()
  local list = {}
  if not WGA.TalentSwapUsesStance() then return list end
  local n = tonumber(call(GetNumShapeshiftForms)) or 0
  for i = 1, n do
    local info = stanceInfo(i)
    if info then list[#list + 1] = info end
  end
  return list
end

local function currentStance()
  for _, info in ipairs(eachStance()) do
    if info.active then return info end
  end
  local form = tonumber(call(GetShapeshiftForm))
  if form and form > 0 then
    return stanceInfo(form)
  end
  return nil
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
  local mgr = secureBlizzardGet(CooldownViewerSettings.GetLayoutManager, CooldownViewerSettings)
  if type(mgr) ~= "table" then return nil end
  if mgr.IsLoaded and not secureBlizzardGet(mgr.IsLoaded, mgr) then return nil end
  return mgr
end

local function currentSpecTag()
  if CooldownViewerUtil and CooldownViewerUtil.GetCurrentClassAndSpecTag then
    return secureBlizzardGet(CooldownViewerUtil.GetCurrentClassAndSpecTag)
  end
  return nil
end

local function layoutName(layout)
  if type(layout) ~= "table" then return nil end
  if CooldownManagerLayout_GetName then
    local name = secureBlizzardGet(CooldownManagerLayout_GetName, layout)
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
    local id = secureBlizzardGet(CooldownManagerLayout_GetID, layout)
    if plain(id, "number") then return id end
  end
  if plain(layout.layoutID, "number") then return layout.layoutID end
  return nil
end

local function layoutSpecTag(layout)
  if type(layout) ~= "table" then return nil end
  if CooldownManagerLayout_GetClassAndSpecTag then
    return secureBlizzardGet(CooldownManagerLayout_GetClassAndSpecTag, layout)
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
  local iter, state, first = secureBlizzardGet(mgr.EnumerateLayouts, mgr)
  if type(iter) == "function" then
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

function WGA.TalentSwapStanceOptions()
  local opts = { { id = NONE, label = "不切换" } }
  for _, info in ipairs(eachStance()) do
    opts[#opts + 1] = { id = info.spellID or info.index, label = info.name }
  end
  return opts
end

function WGA.TalentSwapGetStance(index)
  local g = groupBind(index)
  if g.stance_spell == nil and g.stance_index == nil then return NONE end
  local spellID = tonumber(g.stance_spell)
  if spellID then return spellID end
  local stanceIndex = tonumber(g.stance_index)
  if stanceIndex then return stanceIndex end
  return NONE
end

function WGA.TalentSwapStanceLabel(index)
  local g = groupBind(index)
  if g.stance_spell == nil and g.stance_index == nil then return "不切换" end
  local opts = WGA.TalentSwapStanceOptions()
  local value = WGA.TalentSwapGetStance(index)
  local hit, label = optionHas(opts, value)
  if hit then return label end
  local name = g.stance_name
  if type(name) == "string" and name ~= "" then
    return name .. "（已失效）"
  end
  return "姿态已失效"
end

function WGA.TalentSwapSetStance(index, stanceId)
  local g = groupBind(index)
  if stanceId == nil or stanceId == NONE then
    g.stance_spell = nil
    g.stance_index = nil
    g.stance_name = nil
    return
  end
  stanceId = tonumber(stanceId)
  if not stanceId then return end
  g.stance_spell = nil
  g.stance_index = nil
  g.stance_name = nil
  for _, info in ipairs(eachStance()) do
    if info.spellID == stanceId or info.index == stanceId then
      g.stance_spell = info.spellID
      g.stance_index = info.index
      g.stance_name = info.name
      return
    end
  end
  g.stance_spell = stanceId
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
    local layout = secureBlizzardGet(mgr.GetLayout, mgr, layoutId)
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
    local layout = secureBlizzardGet(mgr.GetLayout, mgr, layoutId)
    if layout then
      return layoutId, layoutName(layout) or bind.layout_name
    end
  end
  local want = bind.layout_name
  if mgr and type(want) == "string" and want ~= "" and mgr.GetLayoutByName then
    local layout = secureBlizzardGet(mgr.GetLayoutByName, mgr, want, currentSpecTag())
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
  if mgr.IsUsingDefaultLayout and secureBlizzardGet(mgr.IsUsingDefaultLayout, mgr) then
    return DEFAULT_LAYOUT
  end
  if mgr.GetActiveLayoutID then
    local id = secureBlizzardGet(mgr.GetActiveLayoutID, mgr)
    if plain(id, "number") then return id end
  end
  return nil
end

local function placeReloadButton(btn)
  if not btn then return end
  btn:ClearAllPoints()
  if stanceBtn and stanceBtn:IsShown() then
    btn:SetPoint("TOP", stanceBtn, "BOTTOM", 0, -18)
  else
    btn:SetPoint("CENTER", UIParent, "CENTER", 0, 130)
  end
end

local function hideReloadButton()
  pendingReloadBtn = false
  if reloadBtn then reloadBtn:Hide() end
end

local function ensureReloadButton()
  if reloadBtn then return reloadBtn end
  local btn = CreateFrame("Button", "WGATalentSwapReloadButton", UIParent, "BackdropTemplate")
  btn:SetSize(148, 28)
  btn:SetFrameStrata("FULLSCREEN_DIALOG")
  btn:SetFrameLevel(410)
  btn:SetToplevel(true)
  btn:SetClampedToScreen(true)
  btn:RegisterForClicks("AnyUp")
  if btn.SetBackdrop then
    btn:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    btn:SetBackdropColor(0.24, 0.61, 0.43, 0.95)
    btn:SetBackdropBorderColor(0.24, 0.61, 0.43, 1)
  end
  local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER")
  label:SetTextColor(1, 1, 1)
  label:SetText("点击重载冷却设置")
  btn.label = label
  btn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("点击重载冷却设置", 1, 0.82, 0.35)
    GameTooltip:AddLine("冷却条要重载界面后才会换成新方案，时间也才会继续走。", 0.9, 0.9, 0.85, true)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  btn:SetScript("OnClick", function()
    if InCombatLockdown and InCombatLockdown() then
      say("战斗中不能重载，脱战后点这个按钮。")
      return
    end
    say("正在重载界面以更新冷却设置…")
    if C_UI and C_UI.Reload then
      C_UI.Reload()
    elseif ReloadUI then
      ReloadUI()
    else
      say("无法重载界面，请手动 /reload")
    end
  end)
  btn:Hide()
  reloadBtn = btn
  return btn
end

local function showReloadButton()
  if InCombatLockdown and InCombatLockdown() then
    pendingReloadBtn = true
    return
  end
  pendingReloadBtn = false
  local btn = ensureReloadButton()
  placeReloadButton(btn)
  btn:Show()
  btn:Raise()
  say("冷却条需要点一次头顶按钮，重载后才会换成新方案。")
end

local function refreshCooldownViewer()
  if CooldownViewerSettings and CooldownViewerSettings.RefreshLayout then
    secureBlizzardCall(CooldownViewerSettings.RefreshLayout, CooldownViewerSettings)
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
  if activeLayoutId() == layoutId then
    hideReloadButton()
    return true
  end
  local applied = false
  if layoutId == DEFAULT_LAYOUT then
    if CooldownViewerSettings and CooldownViewerSettings.UseDefaultLayout then
      applied = secureBlizzardCall(CooldownViewerSettings.UseDefaultLayout, CooldownViewerSettings)
    elseif mgr.UseDefaultLayout then
      applied = secureBlizzardCall(mgr.UseDefaultLayout, mgr)
    end
  else
    if CooldownViewerSettings and CooldownViewerSettings.SetActiveLayoutByID then
      applied = secureBlizzardCall(CooldownViewerSettings.SetActiveLayoutByID, CooldownViewerSettings, layoutId)
    elseif mgr.SetActiveLayoutByID then
      applied = secureBlizzardCall(mgr.SetActiveLayoutByID, mgr, layoutId)
    end
  end
  refreshCooldownViewer()
  local switched = activeLayoutId() == layoutId
  if not switched and not applied then
    say("切换冷却方案失败：" .. tostring(label or layoutId))
    return false
  end
  -- 主城和野外都一样：切换当下可能只换图标，冷却时间要重载后才会恢复。
  showReloadButton()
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

local function findStance(bind)
  if type(bind) ~= "table" then return nil end
  local wantSpell = tonumber(bind.stance_spell)
  local wantIndex = tonumber(bind.stance_index)
  local wantName = bind.stance_name
  for _, info in ipairs(eachStance()) do
    if wantSpell and info.spellID == wantSpell then
      bind.stance_index = info.index
      bind.stance_name = info.name
      return info
    end
  end
  for _, info in ipairs(eachStance()) do
    if wantIndex and info.index == wantIndex then
      bind.stance_spell = info.spellID or bind.stance_spell
      bind.stance_name = info.name
      return info
    end
    if type(wantName) == "string" and wantName ~= "" and info.name == wantName then
      bind.stance_spell = info.spellID or bind.stance_spell
      bind.stance_index = info.index
      return info
    end
  end
  return nil
end

local function spellTexture(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.GetSpellTexture then
    local tex = call(C_Spell.GetSpellTexture, spellID)
    if tex and not secret(tex) then return tex end
  end
  if GetSpellTexture then
    local tex = call(GetSpellTexture, spellID)
    if tex and not secret(tex) then return tex end
  end
  return nil
end

local function stancePosStore()
  WGADB = WGADB or {}
  return WGADB
end

local function placeStanceButton(btn)
  if not btn then return end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", UIParent, "CENTER", 0, 130)
end

local function saveStanceButton(btn)
  if not btn or not UIParent then return end
  local cx, cy = btn:GetCenter()
  local ux, uy = UIParent:GetCenter()
  if not cx or not cy or not ux or not uy then return end
  local scale = (btn.GetEffectiveScale and btn:GetEffectiveScale() or 1)
    / (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1)
  stancePosStore().talent_swap_stance_pos = {
    point = "CENTER",
    rel = "CENTER",
    x = cx * scale - ux,
    y = cy * scale - uy,
  }
end

local function hideStanceButton()
  if not stanceBtn then return end
  if InCombatLockdown and InCombatLockdown() then
    stanceBtn.pendingHide = true
    return
  end
  stanceBtn.pendingHide = nil
  stanceBtn:Hide()
  if reloadBtn and reloadBtn:IsShown() then
    placeReloadButton(reloadBtn)
  end
end

local function ensureStanceButton()
  if stanceBtn then return stanceBtn end
  if InCombatLockdown and InCombatLockdown() then return nil end
  local ok, btn = pcall(CreateFrame, "Button", "WGATalentSwapStanceButton", UIParent, "SecureActionButtonTemplate")
  if not ok or not btn then
    say("姿态图标创建失败，请 /reload 后再试。")
    return nil
  end
  btn:SetSize(40, 40)
  btn:SetFrameStrata("FULLSCREEN_DIALOG")
  btn:SetFrameLevel(400)
  btn:SetToplevel(true)
  btn:SetClampedToScreen(true)
  btn:SetMovable(true)
  btn:RegisterForClicks("AnyUp", "AnyDown")
  btn:RegisterForDrag("RightButton")
  btn:SetAttribute("type", "spell")
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.75)
  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  btn.icon = icon
  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  border:SetBlendMode("ADD")
  border:SetSize(62, 62)
  border:SetPoint("CENTER")
  btn.border = border
  local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("TOP", btn, "BOTTOM", 0, -2)
  label:SetTextColor(1, 0.82, 0)
  btn.label = label
  btn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    local name = self.stanceName or "姿态"
    GameTooltip:AddLine("点击切换到" .. name, 1, 0.82, 0.35)
    GameTooltip:AddLine("右键拖动可以移动位置", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  btn:SetScript("OnDragStart", function(self)
    if InCombatLockdown and InCombatLockdown() then return end
    self:StartMoving()
  end)
  btn:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    saveStanceButton(self)
    placeStanceButton(self)
  end)
  btn:SetScript("OnHide", function(self)
    self.pendingHide = nil
    if GameTooltip then GameTooltip:Hide() end
  end)
  btn:Hide()
  placeStanceButton(btn)
  stanceBtn = btn
  return btn
end

local function showStanceButton(info)
  if not info or not info.name then return false end
  if InCombatLockdown and InCombatLockdown() then
    pendingStance = info
    return false
  end
  local btn = ensureStanceButton()
  if not btn then
    pendingStance = info
    return false
  end
  btn:SetAttribute("type", "spell")
  -- 无限服点姿态更稳的是技能名；名字没读到时再退回技能编号
  local spellAttr = info.name
  if (not plain(spellAttr, "string") or spellAttr == "" or spellAttr:find("^姿态 ")) and info.spellID then
    spellAttr = info.spellID
  end
  btn:SetAttribute("spell", spellAttr)
  btn.stanceName = info.name
  btn.stanceSpellID = info.spellID
  local tex = info.icon
  if secret(tex) then tex = nil end
  if not tex then tex = spellTexture(info.spellID) end
  if tex then
    btn.icon:SetTexture(tex)
  else
    btn.icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance")
  end
  btn.label:SetText(info.name)
  placeStanceButton(btn)
  btn:Show()
  btn:Raise()
  if reloadBtn and reloadBtn:IsShown() then
    placeReloadButton(reloadBtn)
  end
  say("姿态要手动点一次。点头顶的姿态图标切换到" .. info.name .. "。")
  return true
end

local function applyStance(info)
  if not info then return true end
  local now = currentStance()
  if now and ((info.spellID and now.spellID == info.spellID) or now.index == info.index) then
    hideStanceButton()
    pendingStance = nil
    return true
  end
  if busy() then
    pendingStance = info
    return false
  end
  return showStanceButton(info)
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
  if WGA.TalentSwapUsesStance() and (bind.stance_spell or bind.stance_index or bind.stance_name) then
    local ok, err = pcall(function()
      local info = findStance(bind)
      if info then
        applyStance(info)
      else
        say("姿态已不可用：" .. tostring(bind.stance_name or "未命名"))
      end
    end)
    if not ok then
      if WGA.ReportDebug then WGA.ReportDebug(err, "TalentSwapStance") end
      say("姿态切换提示失败，请 /reload 后再切一次天赋。")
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
  if pendingStance then
    local info = pendingStance
    pendingStance = nil
    applyStance(info)
  end
  if stanceBtn and stanceBtn.pendingHide then
    hideStanceButton()
  end
  if pendingReloadBtn then
    showReloadButton()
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
  local ok, err = pcall(applyGroup, index, row.auto_gear, row.auto_cd or fromReverse)
  applying = false
  if not ok then
    if WGA.ReportDebug then WGA.ReportDebug(err, "TalentSwap") end
    say("天赋联动执行失败，请 /reload 后再试。")
  end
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
    -- 切天赋成功后由天赋事件换冷却和姿态；若已在战斗中排队，脱战后走 flush
    if row.auto_cd or row.reverse then
      local bind = groupBind(index)
      local layoutId = findLayoutId(bind)
      if layoutId ~= nil and busy() then
        pendingLayout = layoutId
      end
    end
    if WGA.TalentSwapUsesStance() and busy() then
      local info = findStance(groupBind(index))
      if info then pendingStance = info end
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
  pcall(events.RegisterEvent, events, "UPDATE_SHAPESHIFT_FORM")
  pcall(events.RegisterEvent, events, "UPDATE_SHAPESHIFT_FORMS")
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
    if event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_SHAPESHIFT_FORMS" then
      local now = currentStance()
      if stanceBtn and stanceBtn:IsShown() and now then
        local want = stanceBtn:GetAttribute("spell")
        local wantID = stanceBtn.stanceSpellID
        if (plain(want, "string") and want == now.name)
          or (plain(want, "number") and now.spellID and want == now.spellID)
          or (wantID and now.spellID and wantID == now.spellID) then
          hideStanceButton()
        end
      end
      if WGA.RefreshTalentSwapSettings then WGA.RefreshTalentSwapSettings() end
      return
    end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
      if arg1 == "player" then flushPending() end
      return
    end
    if event == "COOLDOWN_VIEWER_DATA_LOADED" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGIN" then
      loadCooldownAddon()
      if WGA.TalentSwapUsesStance() then
        ensureStanceButton()
      end
      if pendingLayout or pendingGear or pendingTalent or pendingStance then
        flushPending()
      end
    end
  end)
end

function WGA.TalentSwapNoneId()
  return NONE
end
