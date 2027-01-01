--[[ 装备提升规则：页面展示，以及设置里的自定义权重 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local RULE_COLOR = { 1, 0.82, 0.35 }

local STAT_ORDER = {
  "STRENGTH", "AGILITY", "INTELLECT", "STAMINA", "SPIRIT",
  "ATTACK_POWER", "SPELL_POWER", "HEAL", "MP5",
  "HIT", "CRIT", "HASTE", "SPELL_PEN",
  "DEFENSE", "DODGE", "PARRY", "BLOCK", "ARMOR",
  "WEAPON_DPS",
  "ARCANE_SPELL_POWER", "FIRE_SPELL_POWER", "FROST_SPELL_POWER",
  "NATURE_SPELL_POWER", "SHADOW_SPELL_POWER", "HOLY_SPELL_POWER",
}

local STAT_LABEL = {
  STRENGTH = "力量", AGILITY = "敏捷", INTELLECT = "智力", STAMINA = "耐力", SPIRIT = "精神",
  ATTACK_POWER = "攻强", SPELL_POWER = "法伤", HEAL = "治疗", MP5 = "回蓝",
  HIT = "命中", CRIT = "爆击", HASTE = "急速", SPELL_PEN = "法穿",
  DEFENSE = "防御", DODGE = "躲闪", PARRY = "招架", BLOCK = "格挡", ARMOR = "护甲",
  WEAPON_DPS = "武器秒伤",
  ARCANE_SPELL_POWER = "奥术伤害", FIRE_SPELL_POWER = "火焰伤害", FROST_SPELL_POWER = "冰霜伤害",
  NATURE_SPELL_POWER = "自然伤害", SHADOW_SPELL_POWER = "暗影伤害", HOLY_SPELL_POWER = "神圣伤害",
}

local settingsUi

local function fmtNum(n)
  n = tonumber(n) or 0
  if math.abs(n - math.floor(n + 0.0001)) < 0.001 then
    return tostring(math.floor(n + 0.0001))
  end
  return string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")
end

local function orderedStats(weights)
  local out = {}
  local seen = {}
  for _, key in ipairs(STAT_ORDER) do
    if weights and weights[key] ~= nil then
      out[#out + 1] = key
      seen[key] = true
    end
  end
  if type(weights) == "table" then
    for key in pairs(weights) do
      if not seen[key] then out[#out + 1] = key end
    end
  end
  return out
end

function WGA.UpgradeRuleColor()
  return RULE_COLOR[1], RULE_COLOR[2], RULE_COLOR[3]
end

function WGA.UpgradeRuleSummary()
  local weights = WGA.UpgradeCurrentWeights and WGA.UpgradeCurrentWeights() or {}
  local minGain = WGA.UpgradeMinGain and WGA.UpgradeMinGain() or 1
  local role = WGA.UpgradeRuleRoleLabel and WGA.UpgradeRuleRoleLabel() or ""
  local bits = {}
  for _, key in ipairs(orderedStats(weights)) do
    bits[#bits + 1] = (STAT_LABEL[key] or key) .. " " .. fmtNum(weights[key])
  end
  local head = "装备提升规则"
  if role ~= "" then head = head .. "（" .. role .. "）" end
  return table.concat({
    head .. "：适配分 = 各属性 x 权重。提升 = 候选适配分 - 当前穿着；双持副手秒伤按一半计入，双手和双持按整套比较。防战、防骑副手只比盾牌，也不比双手武器。",
    "只列出提升至少 " .. fmtNum(minGain) .. " 分的装备。背包里已有更好的同部位装备时不再列出。",
    "当前权重：" .. table.concat(bits, "，") .. "。|cffff3030可在设置-通用里修改|r",
  }, "\n")
end

local function applyRuleChange()
  if WGA.UpgradeRulesChanged then WGA.UpgradeRulesChanged() end
  if WGA.RefreshUpgradeRuleSettings then WGA.RefreshUpgradeRuleSettings() end
end

function WGA.RefreshUpgradeRuleSettings()
  local ui = settingsUi
  if not ui then return end
  local weights = WGA.UpgradeCurrentWeights and WGA.UpgradeCurrentWeights() or {}
  local defaults = WGA.UpgradeDefaultWeights and WGA.UpgradeDefaultWeights() or {}
  if ui.roleFs then
    ui.roleFs:SetText("当前按「" .. tostring(WGA.UpgradeRuleRoleLabel and WGA.UpgradeRuleRoleLabel() or "") .. "」计算。改的是这个专精的权重。")
  end
  if ui.formulaFs then
    ui.formulaFs:SetText(WGA.UpgradeRuleSummary and WGA.UpgradeRuleSummary() or "")
    local formulaH = math.max(36, math.ceil(ui.formulaFs:GetStringHeight() or 36))
    local y = ui.baseY or -372
    if ui.roleFs then
      ui.roleFs:ClearAllPoints()
      ui.roleFs:SetPoint("TOPLEFT", 0, y - 22 - formulaH)
      ui.roleFs:SetPoint("TOPRIGHT", 0, y - 22 - formulaH)
    end
    local ctrlY = y - 46 - formulaH
    if ui.minLab then
      ui.minLab:ClearAllPoints()
      ui.minLab:SetPoint("TOPLEFT", 0, ctrlY)
    end
    if ui.minBox then
      ui.minBox:ClearAllPoints()
      ui.minBox:SetPoint("TOPLEFT", 72, ctrlY + 4)
    end
    if ui.reset then
      ui.reset:ClearAllPoints()
      ui.reset:SetPoint("TOPLEFT", 150, ctrlY + 4)
    end
    for i, key in ipairs(ui.keys or {}) do
      local col = (i - 1) % 2
      local row = math.floor((i - 1) / 2)
      local lab = ui.labels and ui.labels[key]
      local box = ui.boxes and ui.boxes[key]
      local rowY = ctrlY - 32 - row * 28
      if lab then
        lab:ClearAllPoints()
        lab:SetPoint("TOPLEFT", col * 180, rowY)
      end
      if box then
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", col * 180 + 88, rowY + 4)
      end
    end
  end
  if ui.minBox and not ui.minBox:HasFocus() then
    ui.minBox:SetText(fmtNum(WGA.UpgradeMinGain and WGA.UpgradeMinGain() or 1))
  end
  for key, box in pairs(ui.boxes or {}) do
    local shown = weights[key] ~= nil
    if box._paper then box._paper:SetShown(shown) end
    if ui.labels and ui.labels[key] then ui.labels[key]:SetShown(shown) end
    if shown and not box:HasFocus() then
      box:SetText(fmtNum(weights[key]))
    end
    if ui.labels and ui.labels[key] and defaults[key] ~= nil and weights[key] ~= nil then
      local changed = math.abs((tonumber(weights[key]) or 0) - (tonumber(defaults[key]) or 0)) >= 0.0001
      ui.labels[key]:SetText((STAT_LABEL[key] or key) .. (changed and " *" or ""))
    end
  end
end

function WGA.MountUpgradeRuleSettings(parent, y)
  if settingsUi or not parent or not Widgets then return 0 end
  y = tonumber(y) or -360
  local title = Widgets:Text(parent, "small", "装备提升规则", "muted")
  title:SetPoint("TOPLEFT", 0, y)
  local formula = Widgets:Text(parent, "small", "", "text")
  formula:SetPoint("TOPLEFT", 0, y - 18)
  formula:SetPoint("TOPRIGHT", 0, y - 18)
  formula:SetJustifyH("LEFT")
  if formula.SetWordWrap then formula:SetWordWrap(true) end
  formula:SetTextColor(RULE_COLOR[1], RULE_COLOR[2], RULE_COLOR[3], 1)

  local roleFs = Widgets:Text(parent, "small", "", "muted")
  roleFs:SetPoint("TOPLEFT", 0, y - 78)
  roleFs:SetPoint("TOPRIGHT", 0, y - 78)
  roleFs:SetJustifyH("LEFT")

  local minLab = Widgets:Text(parent, "small", "最低提升", "text")
  minLab:SetPoint("TOPLEFT", 0, y - 104)
  local minBox = Widgets:Input(parent, 56, 20)
  minBox:SetPoint("TOPLEFT", 72, y - 100)
  local function commitMin()
    if WGA.UpgradeSetMinGain and WGA.UpgradeSetMinGain(minBox:GetText()) then
      applyRuleChange()
    else
      minBox:SetText(fmtNum(WGA.UpgradeMinGain and WGA.UpgradeMinGain() or 1))
    end
  end
  minBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    commitMin()
  end)
  minBox:SetScript("OnEditFocusLost", commitMin)

  local reset = Widgets:Button(parent, "恢复默认", 88, 22)
  reset:SetPoint("TOPLEFT", 150, y - 100)
  reset:SetScript("OnClick", function()
    if WGA.UpgradeResetRules then WGA.UpgradeResetRules() end
    applyRuleChange()
  end)

  local boxes, labels = {}, {}
  local weights = WGA.UpgradeDefaultWeights and WGA.UpgradeDefaultWeights() or {}
  local keys = orderedStats(weights)
  local colW = 180
  for i, key in ipairs(keys) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local lab = Widgets:Text(parent, "small", STAT_LABEL[key] or key, "text")
    lab:SetPoint("TOPLEFT", col * colW, y - 136 - row * 28)
    local box = Widgets:Input(parent, 48, 18)
    box:SetPoint("TOPLEFT", col * colW + 88, y - 132 - row * 28)
    local function commit()
      if WGA.UpgradeSetRuleWeight and WGA.UpgradeSetRuleWeight(key, box:GetText()) then
        applyRuleChange()
      else
        local cur = WGA.UpgradeCurrentWeights and WGA.UpgradeCurrentWeights() or {}
        box:SetText(fmtNum(cur[key] or 0))
      end
    end
    box:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      commit()
    end)
    box:SetScript("OnEditFocusLost", commit)
    boxes[key] = box
    labels[key] = lab
  end
  local rows = math.ceil(math.max(#keys, 1) / 2)
  settingsUi = {
    parent = parent, baseY = y, formulaFs = formula, roleFs = roleFs,
    minLab = minLab, minBox = minBox, reset = reset,
    boxes = boxes, labels = labels, keys = keys, rows = rows,
  }
  WGA.RefreshUpgradeRuleSettings()
  local formulaH = math.ceil(formula:GetStringHeight() or 48)
  return 28 + formulaH + 56 + rows * 28 + 12
end
