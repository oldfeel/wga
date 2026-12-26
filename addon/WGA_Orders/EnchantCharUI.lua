--[[ 角色附魔区块（嵌入「角色」页签，P2/P3）：按装备部位列出当前附魔，选择附魔生成草稿订单
     样式全部走 Theme / Widgets；订单可发到公会和已监听的公开频道（测试模式走 SAY）]]

WGA = WGA or {}
local Theme = WGA.Theme
local Widgets = WGA.Widgets

local SLOT_LABEL_FALLBACK = {
  HEAD = "头部", NECK = "颈部", SHOULDER = "肩部", BACK = "背部",
  CHEST = "胸部", WRIST = "手腕", HANDS = "手", WAIST = "腰部",
  LEGS = "腿部", FEET = "脚", FINGER1 = "手指", FINGER2 = "手指",
  TRINKET1 = "饰品", TRINKET2 = "饰品", MAINHAND = "主手", OFFHAND = "副手",
  SHIELD = "盾牌", HOLDABLE = "副手物品",
}

local QUALITY_RGB = {
  [0] = { 0.62, 0.62, 0.62 },
  [1] = { 1, 1, 1 },
  [2] = { 0.12, 1, 0 },
  [3] = { 0, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 },
  [5] = { 1, 0.5, 0 },
  [6] = { 0.9, 0.8, 0.5 },
  [7] = { 0, 0.8, 1 },
}

local function slotLabel(key)
  local map = (WGA and WGA.SLOT_LABEL) or SLOT_LABEL_FALLBACK
  return map[key] or SLOT_LABEL_FALLBACK[key] or tostring(key or "?")
end

local function trim(s)
  return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

--- 装备槽位 → 静态表部位码（戒指/饰品在静态表里不分左右）
local function affixSlot(key)
  if key == "FINGER1" or key == "FINGER2" then return "FINGER" end
  if key == "TRINKET1" or key == "TRINKET2" then return "TRINKET" end
  return key
end

--- 装备链接 → 物品类型信息（部位常量 / 类别 / 子类）
local function itemEquipInfo(link)
  if type(link) ~= "string" or link == "" then return nil end
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if type(instant) == "function" then
    local ok, _, _, _, equipLoc, _, classID, subclassID = pcall(instant, link)
    if ok and (equipLoc or classID) then return equipLoc, classID, subclassID end
  end
  if type(GetItemInfo) == "function" then
    local ok, _, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, link)
    if ok then return equipLoc end
  end
  return nil
end

--- 角色页装备格的实际部位码：主/副手按装备类型细分
--- 盾牌 → SHIELD；副手物品（held in off-hand）→ HOLDABLE；武器仍用主手/副手
local function equippedAffixSlot(slotKey, link)
  local base = affixSlot(slotKey)
  if base ~= "MAINHAND" and base ~= "OFFHAND" then return base end
  local equipLoc, classID, subclassID = itemEquipInfo(link)
  if equipLoc == "INVTYPE_SHIELD" then return "SHIELD" end
  if equipLoc == "INVTYPE_HOLDABLE" then return "HOLDABLE" end
  -- 部位常量取不到时退回物品类别：护甲子类 5/6 = 小盾/盾牌
  local cls, sub = tonumber(classID), tonumber(subclassID)
  if cls == 4 and (sub == 5 or sub == 6) then return "SHIELD" end
  return base
end

local function slotOptions(slotKey)
  local data = WGA.ENCHANT_DATA
  local list = type(data) == "table" and type(data.bySlot) == "table" and data.bySlot[slotKey] or nil
  if type(list) ~= "table" or #list == 0 then return nil end
  return list
end

--- 该部位是否有可用附魔或物品强化（都没有就不画标记，避免无效加号）
local function itemAllowed(entry)
  local need = type(entry) == "table" and tonumber(entry.req_level) or nil
  if not need or need <= 0 then return true end
  local lvl = (UnitLevel and tonumber(UnitLevel("player"))) or 60
  return lvl >= need
end

local function slotHasOptions(slotKey)
  local data = WGA.ENCHANT_DATA
  if type(data) ~= "table" then return false end
  local enchants = type(data.bySlot) == "table" and data.bySlot[slotKey] or nil
  if type(enchants) == "table" and #enchants > 0 then return true end
  local items = type(data.itemBySlot) == "table" and data.itemBySlot[slotKey] or nil
  if type(items) ~= "table" or #items == 0 then return false end
  local itemData = type(data.items) == "table" and data.items or nil
  for _, itemId in ipairs(items) do
    if itemAllowed(itemData and itemData[itemId]) then return true end
  end
  return false
end

--- 从物品链接解析附魔 ID（item:物品ID:附魔ID:...）
local function parseEnchantId(link)
  if type(link) ~= "string" then return nil end
  local _, enchant = link:match("item:(%d+):(%d+)")
  local id = tonumber(enchant)
  if id and id > 0 then return id end
  return nil
end

local function qualityColor(q)
  return QUALITY_RGB[tonumber(q) or 1] or QUALITY_RGB[1]
end

--- 物品链接 → { link, item_id, name, quality }
local function resolveItem(link)
  if type(link) ~= "string" or link == "" then return nil end
  local itemId = tonumber(link:match("item:(%d+)"))
  local name, quality
  if C_Item and C_Item.GetItemInfo then
    local ok, info = pcall(C_Item.GetItemInfo, link)
    if ok and type(info) == "table" then
      name = info.itemName
      quality = info.quality
    end
  end
  if not name and type(GetItemInfo) == "function" then
    local ok, n, _, q = pcall(GetItemInfo, link)
    if ok then
      name = n
      quality = q
    end
  end
  return { link = link, item_id = itemId, name = name, quality = quality }
end

local function getItemIcon(inv, itemId)
  if type(GetInventoryItemTexture) == "function" then
    local ok, tex = pcall(GetInventoryItemTexture, "player", inv)
    if ok and tex then return tex end
  end
  if itemId then
    if C_Item and C_Item.GetItemIconByID then
      local ok, tex = pcall(C_Item.GetItemIconByID, itemId)
      if ok and tex then return tex end
    end
    if type(GetItemIcon) == "function" then
      local ok, tex = pcall(GetItemIcon, itemId)
      if ok and tex then return tex end
    end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function setIcon(tex, texture)
  if not tex then return end
  tex:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
  tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
end

-- ---------------------------------------------------------------- 技能点数排序

local STAT_ORDER = {
  "STR", "AGI", "INT", "STA", "SPI", "AP", "SP", "HEAL",
  "CRIT", "HIT", "HASTE", "DEF", "DODGE", "PARRY", "BLOCK", "ARMOR", "RESIST",
}
local STAT_LABELS = {
  STR = "力量", AGI = "敏捷", INT = "智力", STA = "耐力", SPI = "精神",
  AP = "攻强", SP = "法强", HEAL = "治疗", CRIT = "暴击", HIT = "命中",
  HASTE = "急速", DEF = "防御", DODGE = "躲闪", PARRY = "招架",
  BLOCK = "格挡", ARMOR = "护甲", RESIST = "抗性",
}

local function statsText(entry, limit)
  local stats = type(entry) == "table" and entry.stats
  if type(stats) ~= "table" then return nil end
  local bits = {}
  -- 五维全等（全属性）时合并成一条，避免整行挤满
  local primary = { "STR", "AGI", "INT", "STA", "SPI" }
  local first = tonumber(stats[primary[1]])
  local allSame = first ~= nil and first > 0
  if allSame then
    for _, code in ipairs(primary) do
      if tonumber(stats[code]) ~= first then
        allSame = false
        break
      end
    end
  end
  if allSame then
    bits[#bits + 1] = string.format("全属性+%d", first)
  else
    for _, code in ipairs(STAT_ORDER) do
      local value = tonumber(stats[code])
      if value and value > 0 then
        bits[#bits + 1] = string.format("%s+%d", STAT_LABELS[code] or code, value)
        if limit and #bits >= limit then break end
      end
    end
  end
  if #bits == 0 then return nil end
  return table.concat(bits, " · ")
end

--- 静态数据里的效果说明（scripts/gen-enchant-data.mjs 由 SpellItemEnchantment 效果字段推导）
--- 注意：附魔配方法术的客户端说明（C_Spell.GetSpellDescription）是「把某材料附加到某部位」这类
--- 配方文案，不能当效果用；这里只用生成器写进 EnchantData 的效果文本。
local function entryEffectText(entry)
  if type(entry) ~= "table" then return nil end
  local eff = entry.eff
  if type(eff) == "string" and eff ~= "" then return eff end
  return nil
end

--- 选择器行内效果摘要：效果文本优先，没有就用属性，最后给类别说明
local function effectSummary(display, kind)
  local entry = display and display.entry
  local eff = entryEffectText(entry)
  if eff then return eff end
  local stats = statsText(entry, 6)
  if stats then return stats end
  if kind == "item" then return "永久强化" end
  return "附魔效果"
end

-- 静态数据里确实没有结构化效果时，按名称关键词归类成一句自有文案（不复制任何第三方插件的文本）
local EFFECT_KEYWORDS = {
  { "威胁", "提高造成的威胁值" },
  { "武器伤害", "提高武器伤害" },
  { "瞄准镜", "提高远程命中与伤害" },
  { "马刺", "提高坐骑移动速度" },
  { "护甲片", "提高护甲值" },
  { "符文", "附加符文强化效果" },
  { "生命偷取", "吸取生命" },
  { "吸血", "吸取生命" },
  { "速度", "提高移动速度" },
  { "骑乘", "提高骑乘速度" },
  { "钓鱼", "提高钓鱼技能" },
  { "剥皮", "提高剥皮技能" },
  { "采矿", "提高采矿技能" },
  { "采药", "提高采药技能" },
  { "锻造", "提高锻造技能" },
  { "抗性", "提高对应抗性" },
  { "躲闪", "提高躲闪等级" },
  { "招架", "提高招架等级" },
  { "格挡", "提高格挡值" },
  { "护甲", "提高护甲值" },
  { "生命", "提高生命值" },
  { "法力", "提高法力值" },
  { "全属性", "提高所有属性" },
  { "力量", "提高力量" },
  { "敏捷", "提高敏捷" },
  { "耐力", "提高耐力" },
  { "智力", "提高智力" },
  { "精神", "提高精神" },
  { "暴击", "提高暴击等级" },
  { "命中", "提高命中等级" },
  { "急速", "提高急速等级" },
  { "治疗", "提高治疗法术效果" },
  { "法术强度", "提高法术强度" },
  { "火焰", "附加火焰伤害" },
  { "冰霜", "附加冰霜伤害" },
  { "暗影", "附加暗影伤害" },
  { "自然", "附加自然伤害" },
  { "奥术", "附加奥术伤害" },
  { "神圣", "附加神圣伤害" },
  { "伤害", "提高伤害" },
}

--- 效果说明：静态数据里的效果文本优先（如「+5 武器伤害」「耐力+8」），
--- 没有才按属性 / 名称关键词 / 部位生成一句兜底，绝不退回配方或材料文案
local function effectTextOf(display, slotKey, kind)
  local entry = display.entry
  local eff = entryEffectText(entry)
  if eff then return eff end
  local slot = slotLabel(slotKey)
  local statsLine = statsText(entry, 8)
  if statsLine then
    return string.format("永久为%s提高 %s。", slot, statsLine)
  end
  local name = tostring(display.name or "")
  for _, pair in ipairs(EFFECT_KEYWORDS) do
    if name:find(pair[1], 1, true) then
      return string.format("永久为%s%s。", slot, pair[2])
    end
  end
  if kind == "item" then
    return string.format("永久强化%s，效果在装备该部位时生效。", slot)
  end
  return string.format("在%s上附加永久附魔效果。", slot)
end

--- 效果说明（订单页等复用）：保留换行，供多行详情完整展示
function WGA.EnchantEffectText(display, slotKey, kind)
  if type(display) ~= "table" then return nil end
  return effectTextOf(display, slotKey, kind)
end

--- 技能点数文本：数据里为 { 所需技能, 所需技能 }，兼容旧的区间写法
local function skillText(skill)
  if type(skill) ~= "table" then return nil end
  local low, high = tonumber(skill[1]), tonumber(skill[2])
  if not low and not high then return nil end
  if low and high and low ~= high then return string.format("%d–%d", low, high) end
  return tostring(low or high)
end

--- 配方技能点数（排序用），缺失返回 nil（置底）
local function recipeLevel(entry, slotKey)
  if type(entry) ~= "table" then return nil end
  local recipe = entry.recipes and entry.recipes[slotKey] or entry
  local skill = type(recipe) == "table" and recipe.skill or nil
  if type(skill) ~= "table" then return nil end
  local high = tonumber(skill[2])
  local low = tonumber(skill[1])
  return high or low
end

--- 按技能点数排序的可用项（附魔 + 物品强化）：点数高的在前，等值保持原顺序
--- @return table ordered（{ kind, id, level, index }）
function WGA.EnchantOptionsForSlot(slotKey)
  local enchants = slotOptions(slotKey)
  local data = WGA.ENCHANT_DATA
  local items = type(data) == "table" and type(data.itemBySlot) == "table" and data.itemBySlot[slotKey] or nil
  if (not enchants or #enchants == 0) and (not items or #items == 0) then return {} end
  local byId = type(data) == "table" and data.byId or nil
  local itemData = type(data) == "table" and data.items or nil

  local ordered = {}
  local index = 0
  local function add(kind, id, entry)
    index = index + 1
    ordered[#ordered + 1] = {
      kind = kind, id = id, level = recipeLevel(entry, slotKey), index = index,
    }
  end
  for _, enchantId in ipairs(enchants or {}) do
    add("enchant", enchantId, type(byId) == "table" and byId[enchantId] or nil)
  end
  for _, itemId in ipairs(items or {}) do
    local entry = type(itemData) == "table" and itemData[itemId] or nil
    if itemAllowed(entry) then
      add("item", itemId, entry)
    end
  end

  table.sort(ordered, function(a, b)
    local la, lb = a.level or -1, b.level or -1
    if la ~= lb then return la > lb end
    return a.index < b.index
  end)
  return ordered
end

--- 当前装备上的附魔 ID 可能是附魔或物品强化，解析不到附魔时回查物品强化
--- 命中物品强化时返回的 display 带 item_id（装备上看到的是 ench，不是物品 ID）
local function displayForEnchantId(enchantId, slotKey)
  local display = WGA.EnchantGetDisplay(enchantId, slotKey, "enchant")
  if display.known and display.entry then return display end
  local items = WGA.ENCHANT_DATA and WGA.ENCHANT_DATA.items
  if type(items) == "table" then
    for itemId, item in pairs(items) do
      if type(item) == "table" and item.ench == enchantId then
        return WGA.EnchantGetDisplay(itemId, slotKey, "item")
      end
    end
  end
  return display
end

--- 附魔/物品强化详情（名称 / 部位 / 技能区间 / 材料）；调用方负责 SetOwner 与 ClearLines
--- 单个材料的缓存价文本（不会主动扫拍卖行）
local function materialPriceText(id)
  if type(WGA.EnchantGetPrice) ~= "function" then return nil end
  local ok, unit = pcall(WGA.EnchantGetPrice, id)
  unit = ok and tonumber(unit) or nil
  if not unit or unit <= 0 then
    -- 没有缓存价：绑定材料直接说明不可交易，避免和「拍卖行没货」混淆
    if type(WGA.EnchantMatBound) == "function" and WGA.EnchantMatBound(id) then
      return "|cffa0a0a8材料绑定 · 不可交易|r"
    end
    return nil
  end
  if type(WGA.EnchantFormatMoneyIcon) == "function" then
    return WGA.EnchantFormatMoneyIcon(unit, 12)
  end
  if type(WGA.EnchantFormatMoney) == "function" then
    return WGA.EnchantFormatMoney(unit)
  end
  return string.format("%d铜", unit)
end

--- 配方详情内容（自绘详情面板与装备格 tooltip 共用）：{ { text, color, wrap }, ... }
local function enchantDetailLines(enchantId, slotKey, kind, hint)
  local display = kind == "item" and WGA.EnchantGetDisplay(enchantId, slotKey, "item") or displayForEnchantId(enchantId, slotKey)
  local entry = display.entry
  local recipe = display.recipe
  local out = {}
  local function add(text, color, wrap)
    out[#out + 1] = { text = tostring(text), color = color or "text", wrap = wrap == true }
  end
  add(display.name, "accent")
  add("类型：" .. (display.kind == "item" and "物品强化" or "附魔"), "muted")
  -- 效果：静态表里由附魔效果字段推导；没有结构化效果就按属性/关键词给一句兜底
  local effectLine = effectTextOf(display, slotKey, kind)
  if effectLine and effectLine ~= "" then add("效果：" .. effectLine, "text", true) end
  add("部位：" .. slotLabel(slotKey), "muted")
  if entry and type(entry.slots) == "table" then
    local names = {}
    for _, s in ipairs(entry.slots) do names[#names + 1] = slotLabel(s) end
    if #names > 0 then add("可附：" .. table.concat(names, " / "), "muted", true) end
  end
  if recipe then
    local skill = skillText(recipe.skill)
    if skill then add("技能：" .. skill, "muted") end
    if recipe.w == "2H" then add("双手武器附魔：会覆盖副手", "warning") end
    if type(recipe.mats) == "table" and #recipe.mats > 0 then
      add("材料：", "muted")
      for _, m in ipairs(recipe.mats) do
        local id, count = tonumber(m[1]), tonumber(m[2]) or 1
        local name = id and (WGA.EnchantItemName and WGA.EnchantItemName(id)) or nil
        local price = id and materialPriceText(id) or nil
        add(string.format("  %s ×%d · %s", name or ("物品 #" .. tostring(id or "?")), count, price or "无报价"), "muted")
      end
    else
      add("材料：无数据", "disabled")
    end
  else
    add("静态表无此配方：只显示附魔 ID", "disabled", true)
  end
  if not display.known then
    add((display.kind == "item" and "名称取不到：显示物品 ID " or "名称取不到：显示附魔 ID ") .. tostring(enchantId), "disabled")
  end
  if hint and hint ~= "" then add(hint, "disabled", true) end
  return out, display
end

--- 原生 tooltip 版本（装备格详情用）：把同一套内容喂给 GameTooltip
local function addEnchantLines(enchantId, slotKey, kind, hint)
  if not GameTooltip then return end
  local lines = enchantDetailLines(enchantId, slotKey, kind, hint)
  for _, line in ipairs(lines) do
    local c = (Theme and Theme.Color) and Theme:Color(line.color) or { 0.72, 0.78, 0.85, 1 }
    GameTooltip:AddLine(line.text, c[1], c[2], c[3], line.wrap)
  end
end

-- ---------------------------------------------------------------- 配方详情面板
-- 与列表同一套 Widgets/Theme Paper 样式（同样的背景、边框、标题层级），
-- 层级压在列表与浮框之上，锚点按屏幕空间自适应，避免被列表盖住。

local DETAIL_WIDTH = 300
local DETAIL_TITLE_H = 26
local detailPanel

local function ensureDetailPanel()
  if detailPanel then return detailPanel end
  if not Widgets or not Theme then return nil end
  local p = Widgets:Panel(UIParent)
  -- 与列表拉开对比：更深的纸面（panelSoft）+ 主色描边 + 标题底色（chip，两套皮肤都有层次）
  Theme:RegisterPaper(p, "panelSoft")
  p:SetFrameStrata("TOOLTIP")
  p:SetWidth(DETAIL_WIDTH)
  p:SetClampedToScreen(true)
  p:EnableMouse(false)
  p:Hide()

  p.band = p:CreateTexture(nil, "ARTWORK")
  p.band:SetPoint("TOPLEFT", 1, -1)
  p.band:SetPoint("TOPRIGHT", -1, -1)
  p.band:SetHeight(DETAIL_TITLE_H)

  p.title = Widgets:Text(p, "body", "", "accent")
  p.title:SetPoint("TOPLEFT", 10, -5)
  p.title:SetPoint("TOPRIGHT", -10, -5)
  p.title:SetHeight(16)
  p.title:SetJustifyH("LEFT")
  if p.title.SetWordWrap then p.title:SetWordWrap(false) end
  if p.title.SetNonSpaceWrap then p.title:SetNonSpaceWrap(false) end

  p.sep = p:CreateTexture(nil, "ARTWORK")
  p.sep:SetHeight(1)
  p.sep:SetPoint("TOPLEFT", 1, -DETAIL_TITLE_H)
  p.sep:SetPoint("TOPRIGHT", -1, -DETAIL_TITLE_H)
  p.lines = {}

  -- 1px 主色描边（四边），深/浅皮肤都靠主色与列表区分
  local function edge()
    local tex = p:CreateTexture(nil, "OVERLAY")
    tex:SetColorTexture(1, 1, 1, 1)
    return tex
  end
  p.edgeTop, p.edgeBottom = edge(), edge()
  p.edgeLeft, p.edgeRight = edge(), edge()
  p.edgeTop:SetPoint("TOPLEFT", 0, 0)
  p.edgeTop:SetPoint("TOPRIGHT", 0, 0)
  p.edgeTop:SetHeight(1)
  p.edgeBottom:SetPoint("BOTTOMLEFT", 0, 0)
  p.edgeBottom:SetPoint("BOTTOMRIGHT", 0, 0)
  p.edgeBottom:SetHeight(1)
  p.edgeLeft:SetPoint("TOPLEFT", 0, 0)
  p.edgeLeft:SetPoint("BOTTOMLEFT", 0, 0)
  p.edgeLeft:SetWidth(1)
  p.edgeRight:SetPoint("TOPRIGHT", 0, 0)
  p.edgeRight:SetPoint("BOTTOMRIGHT", 0, 0)
  p.edgeRight:SetWidth(1)

  local function paint()
    if p.sep and Theme.SetColorTexture then Theme:SetColorTexture(p.sep, "border") end
    if p.band and Theme.SetColorTexture then Theme:SetColorTexture(p.band, "rowSelected") end
    for _, tex in ipairs({ p.edgeTop, p.edgeBottom, p.edgeLeft, p.edgeRight }) do
      if Theme.SetColorTexture then Theme:SetColorTexture(tex, "accent") end
    end
    if p.title then Theme:ApplyText(p.title, "accent") end
  end
  Theme:AddPaint(p, paint)
  Theme:OnSkinChange(function()
    if detailPanel and detailPanel:IsShown() then paint() end
  end)
  paint()
  detailPanel = p
  return p
end

--- 把内容渲染进详情面板（行按需创建、多余的隐藏；换行行自动撑高，不出现省略号）
local function renderDetail(lines)
  local p = ensureDetailPanel()
  if not p then return nil end
  local y = -32
  -- 面板宽 300，左右各 10px 内边距：按约 20 个汉字/行估算兜底
  local charsPerLine = 20
  for i, line in ipairs(lines) do
    local fs = p.lines[i]
    if not fs then
      fs = Widgets:Text(p, line.color == "muted" and "small" or "body", "", line.color or "text")
      fs:SetJustifyH("LEFT")
      fs:SetJustifyV("TOP")
      if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
      p.lines[i] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", 10, y)
    fs:SetPoint("TOPRIGHT", -10, y)
    fs:SetText(line.text)
    if fs.SetWordWrap then fs:SetWordWrap(line.wrap == true) end
    Theme:ApplyText(fs, line.color or "text")
    if line.wrap then
      -- 先给足高度让它换行，再按实际需要的高度收紧，整段完整显示
      fs:SetHeight(600)
      local measured = 0
      if fs.GetStringHeight then
        local ok, value = pcall(fs.GetStringHeight, fs)
        if ok and tonumber(value) then measured = tonumber(value) end
      end
      if measured <= 0 then
        local chars = 0
        for _ in line.text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars = chars + 1 end
        measured = 15 * math.max(1, math.ceil(chars / charsPerLine))
      end
      fs:SetHeight(measured + 2)
      y = y - measured - 5
    else
      fs:SetHeight(15)
      y = y - 15
    end
  end
  for i = #lines + 1, #p.lines do
    p.lines[i]:Hide()
  end
  p:SetHeight(math.max(56, -y + 10))
  return p
end

--- 锚点自适应：优先左上方、其次下方、最后左侧，不压住列表
local function placeDetail(owner)
  local p = detailPanel
  if not p or not owner then return end
  p:ClearAllPoints()
  p:SetFrameLevel((owner:GetFrameLevel() or 1) + 50)
  local h = p:GetHeight() or 120
  local screenH = 768
  if type(GetScreenHeight) == "function" then
    local ok, value = pcall(GetScreenHeight)
    if ok and tonumber(value) then screenH = tonumber(value) end
  end
  local top = owner:GetTop() or screenH
  local bottom = owner:GetBottom() or 0
  if top + h + 10 <= screenH then
    p:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 6)
  elseif bottom - h - 10 >= 0 then
    p:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -6)
  else
    p:SetPoint("TOPRIGHT", owner, "TOPLEFT", -6, 0)
  end
end

local function showRowDetail(owner, enchantId, slotKey, kind, hint)
  local lines = enchantDetailLines(enchantId, slotKey, kind, hint)
  local p = renderDetail(lines)
  if not p then return end
  placeDetail(owner)
  p:Show()
end

local function hideRowDetail()
  if detailPanel then detailPanel:Hide() end
end

local function showItemTip(owner, slotKey, inv, info, enchantId)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  if info and info.link and GameTooltip.SetHyperlink then
    pcall(GameTooltip.SetHyperlink, GameTooltip, info.link)
  end
  if not (info and info.name) then
    GameTooltip:SetText(slotLabel(slotKey), 0.7, 0.7, 0.7)
    GameTooltip:AddLine(info and ("物品 #" .. tostring(info.item_id or "?")) or "未装备物品", 0.62, 0.66, 0.72)
  end
  GameTooltip:AddLine(" ", 0, 0, 0)
  if enchantId then
    addEnchantLines(enchantId, affixSlot(slotKey))
  else
    GameTooltip:AddLine("当前附魔：无", 0.6, 0.62, 0.66)
    local options = slotOptions(affixSlot(slotKey))
    if options then
      GameTooltip:AddLine(string.format("该部位可用附魔 %d 种", #options), 0.6, 0.64, 0.7)
    end
  end
  GameTooltip:AddLine("点击右侧按钮生成订单草稿", 0.55, 0.6, 0.66)
  GameTooltip:Show()
end

-- ---------------------------------------------------------------- 选择附魔浮层

local picker, pickerCatcher, pickerRows = nil, nil, {}
local pickerDecor = {}   -- 浮框内的分割线等装饰帧（随行一起清理）
local syncRowButtons     -- 前置声明：滚动/重排后同步按钮可见性
local openPicker         -- 前置声明：隐藏/取消隐藏后重建列表
local applyPickerQuery   -- 前置声明：搜索框输入后按关键字重建列表
local closePicker

local PICKER_WIDTH = 420
local PICKER_TITLE_H = 26  -- 标题行高度
local PICKER_SEARCH_H = 22 -- 搜索框高度（标题下方独占一行）
local PICKER_HEADER = PICKER_TITLE_H + 4 + PICKER_SEARCH_H + 6 -- 标题 + 搜索框与滚动区之间的留白
local ROW_H = 54           -- 三行：名称 / 效果摘要 / 价格
local ROW_STEP = 58        -- 行间距（含 4px 间隔）
local ROW_ORDER_W = 76     -- 每行「下单」按钮宽度
local ROW_ORDER_RIGHT = 6  -- 按钮组最右到行右缘的距离
local ROW_ICON_BTN = 22    -- 行的按钮组统一尺寸：下单按钮高度 + 两个图标按钮边长
local ROW_ICON_INSET = 1   -- 图标贴图统一内缩 1px，抵消素材自带留白（不做裁剪）
local ROW_BUTTON_H = ROW_ICON_BTN
local ROW_HIDE_SIZE = ROW_ICON_BTN
local ROW_HIDE_GAP = 5
-- 按钮组从右到左：隐藏（最右）→ 收藏 → 下单；文本块要整组让开
local ROW_TEXT_RIGHT = ROW_ORDER_RIGHT + ROW_HIDE_SIZE + ROW_HIDE_GAP + ROW_HIDE_SIZE
  + ROW_HIDE_GAP + ROW_ORDER_W + 8
local ROW_TITLE_RIGHT = ROW_TEXT_RIGHT
local HIDE_ICON_TEX = "Interface\\Buttons\\UI-Panel-MinimizeButton-Up"

-- 收藏图标：优先用客户端真实存在的收藏 / 星标贴图（先探活再用），
-- 都不存在时退回自绘星形（纯 SetColorTexture，不依赖任何贴图文件）
local FAVORITE_ICON_CANDIDATES = {
  "Interface\\Common\\FavoritesIcon",
  "Interface\\Common\\FavoritesIcon-Active",
  "Interface\\Common\\ReputationStar",
}

local function textureFileID(path)
  if type(GetFileIDFromPath) ~= "function" then return nil end
  local ok, id = pcall(GetFileIDFromPath, path)
  id = ok and tonumber(id) or nil
  if id and id > 0 then return id end
  return nil
end

local favoriteIconProbed, favoriteIconPath, favoriteIconFileID

--- @return string|nil 可用的收藏贴图路径, number|nil 文件 ID
local function favoriteIconAsset()
  if favoriteIconProbed then return favoriteIconPath, favoriteIconFileID end
  favoriteIconProbed = true
  for _, path in ipairs(FAVORITE_ICON_CANDIDATES) do
    local id = textureFileID(path)
    if id then
      favoriteIconPath, favoriteIconFileID = path, id
      return favoriteIconPath, favoriteIconFileID
    end
  end
  return nil
end

--- 纯图标按钮：不带底图/边框，图标在按钮内统一内缩 ROW_ICON_INSET 后居中铺满
local function iconButton(parent, size)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)
  btn:EnableMouse(true)
  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", ROW_ICON_INSET, -ROW_ICON_INSET)
  icon:SetPoint("BOTTOMRIGHT", -ROW_ICON_INSET, ROW_ICON_INSET)
  btn.icon = icon
  return btn
end

--- 界面事件日志（写入 WGADB.debug.ui_log，便于重载后核对点击是否到达回调）
local function uiLog(kind, text)
  if type(WGA.EnchantUiLog) == "function" then pcall(WGA.EnchantUiLog, kind, text) end
end

--- 当前鼠标焦点帧的可读名称（日志用）
local function mouseFocusName()
  if type(GetMouseFocus) ~= "function" then return "n/a" end
  local ok, frame = pcall(GetMouseFocus)
  if not ok or not frame then return "nil" end
  local name
  if frame.GetName then
    local okName, value = pcall(frame.GetName, frame)
    if okName then name = value end
  end
  if type(name) == "string" and name ~= "" then return name end
  return "frame:" .. tostring(frame)
end

--- 单行文本适配：超出宽度时截断并加省略号（优先实测宽度，取不到时按字符估算）
local function setFittedText(fs, text, maxWidth)
  text = tostring(text or "")
  if not maxWidth or maxWidth <= 0 then
    fs:SetText(text)
    return text
  end
  local function measure(value)
    fs:SetText(value)
    if type(fs.GetStringWidth) ~= "function" then return nil end
    local ok, width = pcall(fs.GetStringWidth, fs)
    if ok and type(width) == "number" then return width end
    return nil
  end
  local exact = measure(text)
  if exact and exact <= maxWidth then return text end
  local chars = {}
  for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = c end
  local suffix = "..."
  local function estimate(value)
    local total = 0
    for c in value:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
      total = total + (#c == 1 and 6 or 10)
    end
    return total
  end
  for n = #chars - 1, 0, -1 do
    local candidate = table.concat(chars, "", 1, n) .. suffix
    local width = measure(candidate) or estimate(candidate)
    if width <= maxWidth then
      fs:SetText(candidate)
      return candidate
    end
  end
  fs:SetText(suffix)
  return suffix
end

local function ensurePicker()
  if picker then return picker end
  if not Widgets or not Theme then return nil end
  picker = Widgets:Panel(UIParent)
  picker:SetFrameStrata("TOOLTIP")
  picker:SetWidth(PICKER_WIDTH)
  picker:SetClampedToScreen(true)
  picker:EnableMouse(true)
  picker:Hide()

  picker.title = Widgets:Text(picker, "small", "", "muted")
  picker.title:SetPoint("TOPLEFT", 10, -6)
  picker.title:SetPoint("TOPRIGHT", -10, -6)
  picker.title:SetHeight(16)
  picker.title:SetJustifyH("LEFT")
  picker.title:SetJustifyV("MIDDLE")
  if picker.title.SetWordWrap then picker.title:SetWordWrap(false) end
  if picker.title.SetNonSpaceWrap then picker.title:SetNonSpaceWrap(false) end

  -- 标题下方独占一行的搜索框：按名称关键字过滤（输入即筛，清空恢复）
  picker.searchBg = Widgets:Panel(picker)
  picker.searchBg:SetPoint("TOPLEFT", 10, -PICKER_TITLE_H)
  picker.searchBg:SetPoint("TOPRIGHT", -10, -PICKER_TITLE_H)
  picker.searchBg:SetHeight(PICKER_SEARCH_H)
  Theme:RegisterPaper(picker.searchBg, "panelSoft")

  local search = CreateFrame("EditBox", nil, picker.searchBg)
  search:SetPoint("TOPLEFT", 8, -4)
  search:SetPoint("TOPRIGHT", -8, -4)
  search:SetHeight(14)
  -- 客户端的 EditBox API 差异较大，逐个 pcall 兜底（缺失只影响外观，不影响输入）
  if search.SetAutoFocus then pcall(search.SetAutoFocus, search, false) end
  if search.SetMaxLetters then pcall(search.SetMaxLetters, search, 40) end
  if search.SetTextInsets then pcall(search.SetTextInsets, search, 0, 0, 0, 0) end
  if search.SetFontObject and Theme.fonts and Theme.fonts.body then
    pcall(search.SetFontObject, search, Theme.fonts.body)
  end
  if search.SetTextColor then pcall(Theme.ApplyText, Theme, search, "text") end
  search:SetText("")
  picker.search = search

  picker.searchHint = Widgets:Text(picker.searchBg, "small", "搜索附魔 / 物品强化名称…", "muted")
  picker.searchHint:SetPoint("LEFT", search, "LEFT", 2, 0)
  picker.searchHint:SetHeight(14)

  local function getSearchText()
    if not search.GetText then return "" end
    local ok, text = pcall(search.GetText, search)
    if ok and type(text) == "string" then return text end
    return ""
  end

  local function refreshSearchHint()
    if getSearchText() ~= "" then
      picker.searchHint:Hide()
    else
      picker.searchHint:Show()
    end
  end

  search:SetScript("OnTextChanged", function(_, userInput)
    refreshSearchHint()
    -- 只处理用户输入，避免 SetText 触发递归重建
    if not userInput then return end
    picker._query = getSearchText()
    if applyPickerQuery then applyPickerQuery() end
  end)
  search:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  search:SetScript("OnEnterPressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
    if applyPickerQuery then applyPickerQuery() end
  end)
  picker.refreshSearchHint = refreshSearchHint

  picker.scroll = Widgets:ScrollArea(picker, PICKER_WIDTH - 16, 300)
  picker.scroll:SetPoint("TOPLEFT", 8, -PICKER_HEADER)
  picker.scroll:SetPoint("BOTTOMRIGHT", -8, 8)

  -- 按钮挂在浮框上（不在滚动区内），滚动后要同步显隐，避免浮到滚动区外
  local scrollFrame = picker.scroll.scroll
  if scrollFrame then
    local function sync() if syncRowButtons then syncRowButtons() end end
    if scrollFrame.HookScript then
      pcall(scrollFrame.HookScript, scrollFrame, "OnVerticalScroll", sync)
      pcall(scrollFrame.HookScript, scrollFrame, "OnMouseWheel", sync)
      pcall(scrollFrame.HookScript, scrollFrame, "OnScrollRangeChanged", sync)
    elseif scrollFrame.SetScript then
      scrollFrame:SetScript("OnVerticalScroll", sync)
    end
  end

  pickerCatcher = CreateFrame("Button", nil, UIParent)
  pickerCatcher:SetAllPoints(UIParent)
  pickerCatcher:SetFrameStrata("FULLSCREEN_DIALOG")
  pickerCatcher:EnableMouse(true)
  pickerCatcher:Hide()
  pickerCatcher:SetScript("OnMouseDown", function() closePicker() end)
  return picker
end

closePicker = function()
  if picker then picker:Hide() end
  if pickerCatcher then pickerCatcher:Hide() end
  if detailPanel then detailPanel:Hide() end
end

local function clearPickerRows()
  for _, row in ipairs(pickerRows) do
    -- 「下单」「收藏」「隐藏」按钮挂在浮框上（与行同级不同父），要一起销毁
    for _, key in ipairs({ "orderButton", "favoriteButton", "hideButton" }) do
      local button = row[key]
      if button then
        button:Hide()
        button:SetParent(nil)
        row[key] = nil
      end
    end
    row:Hide()
    row:SetParent(nil)
  end
  pickerRows = {}
  for _, frame in ipairs(pickerDecor) do
    frame:Hide()
    frame:SetParent(nil)
  end
  pickerDecor = {}
end

--- 金额文本（图标版，取不到图标时退回纯文字）
local function moneyText(copper)
  if type(WGA.EnchantFormatMoneyIcon) == "function" then
    return WGA.EnchantFormatMoneyIcon(copper, 12)
  end
  if type(WGA.EnchantFormatMoney) == "function" then
    return WGA.EnchantFormatMoney(copper)
  end
  return string.format("%d铜", copper)
end

--- 绑定材料显示名（取不到物品名时退回物品 ID）
local function boundMaterialName(id)
  if type(WGA.EnchantItemName) == "function" then
    local name = WGA.EnchantItemName(id)
    if type(name) == "string" and name ~= "" then return name end
  end
  return "物品 #" .. tostring(id)
end

--- 价格文本：复用 EnchantPrices 缓存 / Auctionator，不触发拍卖行扫描
--- 有绑定材料时只汇总「可交易部分」的金额，再列出绑定材料实名（如「5金 + 暗影之皮」）
--- （绑定材料本就不可能上拍卖行，无价是正常结果，不当作取价失败）
local function priceLabel(mats, priceMap)
  if type(mats) ~= "table" or #mats == 0 then return "无材料", "muted" end
  local total, noQuote = 0, 0
  local boundOrder, boundSeen = {}, {}
  for _, m in ipairs(mats) do
    local id, count = tonumber(m[1]), tonumber(m[2]) or 1
    local unit = id and priceMap[id] or nil
    local isBound = id ~= nil and type(WGA.EnchantMatBound) == "function" and WGA.EnchantMatBound(id)
    if isBound then
      local name = boundMaterialName(id)
      if not boundSeen[name] then
        boundSeen[name] = true
        boundOrder[#boundOrder + 1] = name
      end
    end
    if unit and unit > 0 then
      total = total + unit * count
    elseif not isBound then
      noQuote = noQuote + 1
    end
  end
  if #boundOrder > 0 then
    local label = " + " .. table.concat(boundOrder, "、")
    if noQuote > 0 or total <= 0 then return "无报价" .. label, "muted" end
    return moneyText(total) .. label, "accent"
  end
  if noQuote > 0 then
    if noQuote == 1 then return "该材料无报价", "muted" end
    return string.format("%d 种材料无报价", noQuote), "muted"
  end
  return "≈" .. moneyText(total), "accent"
end

local DRAFT_STATUS_TEXT = {
  draft = "待广播", sent = "已广播", failed = "发送失败", open = "进行中",
}

--- 生成草稿订单（整行点击与「下单」按钮共用）
--- 整条链路每一跳都用 pcall 包住：失败写 WGADB.debug.ui_log + 聊天报「下单失败：<错误>」；
--- 成功后记录每跳入参与返回（订单 ID、去重命中、存档是否真的写入）
local function createDraftFor(enhanceId, slotKey, kind, source)
  source = tostring(source or "row")
  local ctx = string.format("source=%s kind=%s id=%s slot=%s", source, tostring(kind), tostring(enhanceId), tostring(slotKey))

  local okDraft, order, err, existed = pcall(WGA.EnchantCreateDraft, enhanceId, slotKey, true, kind)
  if not okDraft then
    uiLog("draft-fail", ctx .. " step=create err=" .. tostring(order))
    print(string.format("|cffff6666WGA|r 下单失败：%s", tostring(order)))
    return nil
  end
  if not order then
    uiLog("draft-fail", ctx .. " step=create reason=" .. tostring(err))
    print(string.format("|cffff6666WGA|r 下单失败：%s", tostring(err)))
    return nil
  end

  -- 订单是否真的进了存档（防「链路走完但没落库」）
  local db = type(WGA.EnchantGetDB) == "function" and WGA.EnchantGetDB() or nil
  local stored = db and type(db.orders) == "table" and db.orders[order.id] or nil
  uiLog(existed and "draft-existing" or "draft-created", string.format(
    "%s order=%s existed=%s stored=%s status=%s mats=%s",
    ctx, tostring(order.id), tostring(existed == true), stored and "yes" or "no",
    tostring(order.status), tostring(order.mats)))

  local status = DRAFT_STATUS_TEXT[order.status] or tostring(order.status or "未完成")
  local okSay, sayErr = pcall(function()
    if existed then
      print(string.format("|cff33ff99WGA|r 已有同附魔订单 %s（%s），不重复生成，已打开「订单」页签",
        tostring(order.id), status))
    else
      local suffix = (WGA.EnchantIsTestMode and WGA.EnchantIsTestMode()) and "（测试/SAY）" or ""
      print(string.format("|cff33ff99WGA|r 已生成订单 %s%s（%s），已打开「订单」页签广播",
        tostring(order.id), suffix, status))
    end
  end)
  if not okSay then uiLog("draft-step-fail", ctx .. " step=chat err=" .. tostring(sayErr)) end

  local function step(name, fn)
    local ok, stepErr = pcall(fn)
    if not ok then
      uiLog("draft-step-fail", ctx .. " step=" .. name .. " err=" .. tostring(stepErr))
      print(string.format("|cffff6666WGA|r 下单后续步骤失败：%s（%s）", tostring(stepErr), name))
    end
    return ok
  end

  step("close-picker", closePicker)
  step("refresh-markers", function()
    if WGA.RefreshEnchantMarkers then WGA.RefreshEnchantMarkers() end
  end)
  step("refresh-badge", function()
    if WGA.RefreshEnchantTabBadge then WGA.RefreshEnchantTabBadge() end
  end)
  -- 小窗会先自动切回大窗（SetMainTab 内部处理）
  step("switch-tab", function()
    if WGA.SetMainTab then WGA.SetMainTab("orders") end
  end)
  -- 切到订单页后选中刚生成的这一单（被筛选挡住时由它清筛选）
  step("select-order", function()
    if WGA.EnchantSelectOrder then WGA.EnchantSelectOrder(order.id) end
  end)
  uiLog("draft-done", ctx .. " order=" .. tostring(order.id) .. " steps=ok")
  return order
end

--- 同一次点击只处理一次（避免行与按钮同时派发导致重复提示）
local lastPressAt = 0
local function singlePress(fn)
  local now = 0
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and tonumber(t) then now = tonumber(t) end
  end
  if now > 0 and now - lastPressAt < 0.3 then return end
  lastPressAt = now
  fn()
end

--- 「下单」按钮悬停提示
local function orderButtonTip(btn, existing, enhanceName)
  if not GameTooltip then return end
  GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  GameTooltip:AddLine(existing and "已有订单" or "下单", 1, 0.82, 0)
  if enhanceName and enhanceName ~= "" then
    GameTooltip:AddLine(enhanceName, 0.72, 0.78, 0.85)
  end
  if existing then
    local status = DRAFT_STATUS_TEXT[existing.status] or tostring(existing.status or "未完成")
    GameTooltip:AddLine(string.format("已有未完成订单 %s（%s）", tostring(existing.id), status), 0.88, 0.72, 0.36)
    GameTooltip:AddLine("点击会打开「订单」页签，不会重复生成", 0.6, 0.66, 0.72, true)
  else
    GameTooltip:AddLine("点击生成草稿订单（自带材料）并打开「订单」页签", 0.6, 0.66, 0.72, true)
    GameTooltip:AddLine("订单只发公会频道，测试模式走 SAY", 0.6, 0.66, 0.72)
  end
  GameTooltip:Show()
end

--- 行内点击分区：按钮万一没命中，行自身也能按坐标分发，保证点了有反应
local function rowZone(row)
  if type(GetCursorPosition) ~= "function" then return "body" end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return "body" end
  local scale = 1
  if UIParent and UIParent.GetEffectiveScale then
    local okScale, value = pcall(UIParent.GetEffectiveScale, UIParent)
    if okScale and tonumber(value) and tonumber(value) > 0 then scale = tonumber(value) end
  end
  x, y = x / scale, y / scale
  local left, right = row:GetLeft(), row:GetRight()
  local top, bottom = row:GetTop(), row:GetBottom()
  if not (left and right and top and bottom) then return "body" end
  if x < left or x > right or y < bottom or y > top then return "outside" end
  -- 右侧按钮组（垂直居中），从右到左：隐藏 → 收藏 → 下单；左侧区块 = 整行下单
  local hideLeft = right - ROW_ORDER_RIGHT - ROW_HIDE_SIZE
  local favLeft = hideLeft - ROW_HIDE_GAP - ROW_HIDE_SIZE
  local orderLeft = favLeft - ROW_HIDE_GAP - ROW_ORDER_W
  local center = (top + bottom) / 2
  local inButtonBand = math.abs(y - center) <= ROW_BUTTON_H / 2 + 1
  if inButtonBand then
    if x >= hideLeft then return "hide" end
    if x >= favLeft then return "fav" end
    if x >= orderLeft then return "order" end
  end
  return "body"
end

local function createPickerRow(display, kind, enhanceId, slotKey, y, priceText, priceColor, hidden, favorite)
  local child = picker.scroll.child
  local row = Widgets:Row(child, nil, ROW_H)
  row.enhanceId, row.recipeKind = enhanceId, kind
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", child, "TOPLEFT", 2, y)
  row:SetPoint("TOPRIGHT", child, "TOPRIGHT", -2, y)

  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(24, 24)
  icon:SetPoint("TOPLEFT", 6, -6)
  setIcon(icon, display.icon)
  icon:SetDesaturated(not display.known)

  -- 三行布局：名称 / 效果摘要 / 价格（价格独占一行，不与右侧按钮抢空间）
  local summary = effectSummary(display, kind)
  local rowWidth = PICKER_WIDTH - 16 - 4
  local textWidth = rowWidth - 36 - ROW_TEXT_RIGHT - 4

  row.title:ClearAllPoints()
  row.title:SetPoint("TOPLEFT", 36, -4)
  row.title:SetPoint("TOPRIGHT", -ROW_TITLE_RIGHT, -4)
  row.title:SetHeight(16)
  row.title:SetJustifyH("LEFT")
  row.title:SetJustifyV("MIDDLE")
  setFittedText(row.title, display.name, textWidth)

  row.sub:ClearAllPoints()
  row.sub:SetPoint("TOPLEFT", 36, -21)
  row.sub:SetPoint("TOPRIGHT", -ROW_TEXT_RIGHT, -21)
  row.sub:SetHeight(14)
  row.sub:SetJustifyH("LEFT")
  row.sub:SetJustifyV("MIDDLE")
  if row.sub.SetWordWrap then row.sub:SetWordWrap(false) end
  if row.sub.SetNonSpaceWrap then row.sub:SetNonSpaceWrap(false) end
  setFittedText(row.sub, summary, textWidth)

  if priceText then
    local price = Widgets:Text(row, "small", priceText, priceColor or "muted")
    price:SetPoint("TOPLEFT", 36, -37)
    price:SetPoint("TOPRIGHT", -ROW_TEXT_RIGHT, -37)
    price:SetHeight(14)
    price:SetJustifyH("LEFT")
    price:SetJustifyV("MIDDLE")
    -- 金额用 |T 图标拼接，单行显示不换行；绑定材料名可能较长，超出宽度时截断
    if price.SetWordWrap then price:SetWordWrap(false) end
    if price.SetNonSpaceWrap then price:SetNonSpaceWrap(false) end
    setFittedText(price, priceText, textWidth)
    row.price = price
  end

  -- 隐藏项样式弱化：文字变灰、整体半透明
  if hidden then
    if row.title.SetTextColor then row.title:SetTextColor(0.55, 0.57, 0.6) end
    if row.sub.SetTextColor then row.sub:SetTextColor(0.44, 0.46, 0.5) end
    if icon.SetAlpha then icon:SetAlpha(0.4) end
    if row.price and row.price.SetAlpha then row.price:SetAlpha(0.5) end
    if row.SetAlpha then row:SetAlpha(0.72) end
  end

  local existing = type(WGA.EnchantFindDraft) == "function"
    and WGA.EnchantFindDraft(enhanceId, slotKey, kind) or nil
  -- 物品强化且物品名还没加载：收到 GET_ITEM_INFO_RECEIVED 后需要重绘这一行
  row._needsItemInfo = kind == "item" and display.item_name_loaded == false

  local function logRow(action, extra)
    uiLog(action, string.format(
      "kind=%s id=%s slot=%s hidden=%s zone=%s focus=%s rowLevel=%s btnLevel=%s btnSize=%sx%s %s",
      tostring(kind), tostring(enhanceId), tostring(slotKey), hidden and "1" or "0",
      tostring(rowZone(row)), mouseFocusName(),
      tostring(row:GetFrameLevel()), tostring(row._btnLevel),
      tostring(ROW_ORDER_W), tostring(ROW_BUTTON_H), tostring(extra or "")))
  end

  local function pressOrder(source)
    source = tostring(source or "row")
    local ok, runErr = pcall(function()
      if existing then
        local status = DRAFT_STATUS_TEXT[existing.status] or tostring(existing.status or "未完成")
        uiLog("order-existing", string.format("source=%s id=%s order=%s status=%s",
          source, tostring(enhanceId), tostring(existing.id), status))
        print(string.format("|cff33ff99WGA|r 已有同附魔订单 %s（%s），不重复生成，已打开「订单」页签",
          tostring(existing.id), status))
        closePicker()
        if WGA.SetMainTab then WGA.SetMainTab("orders") end
        return
      end
      uiLog("order-create", string.format("source=%s id=%s slot=%s kind=%s",
        source, tostring(enhanceId), tostring(slotKey), tostring(kind)))
      createDraftFor(enhanceId, slotKey, kind, source)
    end)
    if not ok then
      uiLog("draft-fail", string.format("source=%s kind=%s id=%s slot=%s step=press err=%s",
        source, tostring(kind), tostring(enhanceId), tostring(slotKey), tostring(runErr)))
      print(string.format("|cffff6666WGA|r 下单失败：%s", tostring(runErr)))
    end
  end

  -- 切换隐藏/收藏后重建列表（置顶、置底与分割线都要重排）
  local function rebuildPicker()
    local anchor, slot = picker and picker._anchor, picker and picker._slot
    if not (anchor and slot and picker:IsShown()) then return end
    if C_Timer and C_Timer.After then
      C_Timer.After(0, function()
        if picker and picker:IsShown() and picker._slot == slot then openPicker(anchor, slot) end
      end)
    else
      openPicker(anchor, slot)
    end
  end

  local function pressHide()
    local nowHidden = false
    if type(WGA.EnchantToggleHidden) == "function" then
      nowHidden = WGA.EnchantToggleHidden(kind, enhanceId) == true
    end
    uiLog("hide-toggle", string.format("kind=%s id=%s hidden=%s", tostring(kind), tostring(enhanceId), tostring(nowHidden)))
    print(string.format("|cff33ff99WGA|r 已%s「%s」%s", nowHidden and "隐藏" or "取消隐藏",
      tostring(display.name or enhanceId),
      nowHidden and "（移到列表底部，可随时恢复）" or ""))
    rebuildPicker()
  end

  local function pressFavorite()
    local nowFavorite = false
    if type(WGA.EnchantToggleFavorite) == "function" then
      nowFavorite = WGA.EnchantToggleFavorite(kind, enhanceId) == true
    end
    uiLog("favorite-toggle", string.format("kind=%s id=%s favorite=%s",
      tostring(kind), tostring(enhanceId), tostring(nowFavorite)))
    print(string.format("|cff33ff99WGA|r 已%s「%s」%s", nowFavorite and "收藏" or "取消收藏",
      tostring(display.name or enhanceId),
      nowFavorite and "（置顶显示）" or ""))
    rebuildPicker()
  end

  -- 「下单」按钮：挂在浮框上（不在滚动区内），层级压过行；最终锚点由按钮组统一排
  local orderBtn = Widgets:Button(picker, existing and "已有订单" or "下单", ROW_ORDER_W, ROW_BUTTON_H)
  orderBtn:SetPoint("RIGHT", row, "RIGHT", -ROW_ORDER_RIGHT, 0)
  orderBtn:SetFrameLevel((picker:GetFrameLevel() or 1) + 30)
  orderBtn:EnableMouse(true)
  row.orderButton = orderBtn
  row._btnLevel = orderBtn:GetFrameLevel()
  if existing then
    -- 已有未完成同款订单：按钮置灰并说明原因，避免重复下单
    orderBtn.existing = existing
    local function paintExisting()
      if orderBtn.label then Theme:ApplyText(orderBtn.label, "muted") end
      local bg = Theme:Color("button")
      if orderBtn.SetBackdropColor then
        orderBtn:SetBackdropColor(bg[1], bg[2], bg[3], 0.5)
      end
    end
    orderBtn:HookScript("OnEnter", paintExisting)
    orderBtn:HookScript("OnLeave", paintExisting)
    paintExisting()
  else
    orderBtn:SetContained(true)
  end
  orderBtn:SetScript("OnMouseDown", function()
    logRow("order-btn-mousedown")
  end)
  orderBtn:SetScript("OnClick", function()
    logRow("order-btn-click")
    singlePress(function() pressOrder("button") end)
  end)
  orderBtn:HookScript("OnEnter", function(self)
    orderButtonTip(self, existing, display.name)
  end)
  orderBtn:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  -- 「隐藏 / 取消隐藏」纯图标按钮（22×22，无底图，按钮组最右，垂直居中）
  local hideBtn = iconButton(picker, ROW_HIDE_SIZE)
  hideBtn:SetPoint("RIGHT", row, "RIGHT", -ROW_ORDER_RIGHT, 0)
  hideBtn:SetFrameLevel((picker:GetFrameLevel() or 1) + 31)
  local hideIcon = hideBtn.icon
  -- 两个状态共用同一张已验证存在的图标，靠颜色区分；贴图默认坐标，铺满按钮
  hideIcon:SetTexture(HIDE_ICON_TEX)
  local function paintHideIcon(hover)
    if not hideIcon.SetVertexColor then return end
    if hidden then
      -- 已隐藏：强调色（恢复态），悬停更亮
      if hover then hideIcon:SetVertexColor(1, 0.95, 0.6) else hideIcon:SetVertexColor(0.55, 0.9, 0.55) end
    elseif hover then
      hideIcon:SetVertexColor(1, 0.9, 0.55)
    else
      hideIcon:SetVertexColor(0.72, 0.74, 0.78)
    end
  end
  hideBtn.icon = hideIcon
  hideBtn.hiddenState = hidden and true or false
  paintHideIcon(false)
  row.hideButton = hideBtn
  hideBtn:SetScript("OnMouseDown", function()
    logRow("hide-btn-mousedown")
  end)
  hideBtn:SetScript("OnClick", function()
    logRow("hide-btn-click")
    pressHide()
  end)
  hideBtn:HookScript("OnEnter", function(self)
    paintHideIcon(true)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(hidden and "取消隐藏" or "隐藏这条配方", 1, 0.82, 0)
    if display.name and display.name ~= "" then
      GameTooltip:AddLine(tostring(display.name), 0.72, 0.78, 0.85)
    end
    GameTooltip:AddLine(hidden and "点击恢复到正常列表" or "点击移到列表底部并弱化显示", 0.6, 0.66, 0.72, true)
    GameTooltip:AddLine("隐藏状态按角色保存，不影响已有订单", 0.6, 0.66, 0.72)
    GameTooltip:Show()
  end)
  hideBtn:HookScript("OnLeave", function()
    paintHideIcon(false)
    if GameTooltip then GameTooltip:Hide() end
  end)

  -- 「收藏 / 取消收藏」纯图标按钮（与隐藏同尺寸，直接锚到行，垂直居中）
  local favBtn = iconButton(picker, ROW_HIDE_SIZE)
  favBtn:SetPoint("RIGHT", row, "RIGHT",
    -(ROW_ORDER_RIGHT + ROW_HIDE_SIZE + ROW_HIDE_GAP), 0)
  favBtn:SetFrameLevel((picker:GetFrameLevel() or 1) + 31)
  -- 收藏图标：真实贴图探活成功才用，否则自绘八角星（仍然只用颜色区分两态）
  local favPath, favFileID = favoriteIconAsset()
  local favMarks = {}
  if favPath then
    local tex = favBtn.icon
    if favFileID and tex.SetTexture then
      pcall(tex.SetTexture, tex, favFileID)
    else
      tex:SetTexture(favPath)
    end
    if tex.SetDesaturated then tex:SetDesaturated(not favorite) end
    favMarks[#favMarks + 1] = tex
  else
    -- 自绘星形：4 根细条交叉成八角星，居中铺满按钮，不依赖任何贴图文件
    local blank = favBtn.icon
    if blank.SetAlpha then blank:SetAlpha(0) end
    if blank.Hide then pcall(blank.Hide, blank) end
    for _, angle in ipairs({ 0, 45, 90, 135 }) do
      local bar = favBtn:CreateTexture(nil, "ARTWORK")
      bar:SetColorTexture(1, 1, 1, 1)
      bar:SetSize(ROW_HIDE_SIZE - ROW_ICON_INSET * 2, 3)
      bar:SetPoint("CENTER", favBtn, "CENTER", 0, 0)
      if bar.SetRotation then pcall(bar.SetRotation, bar, math.rad(angle)) end
      favMarks[#favMarks + 1] = bar
    end
  end
  local function paintFavIcon(hover)
    for _, tex in ipairs(favMarks) do
      if tex.SetVertexColor then
        if favorite then
          if hover then tex:SetVertexColor(1, 0.98, 0.72) else tex:SetVertexColor(1, 0.84, 0.25) end
        elseif hover then
          tex:SetVertexColor(0.95, 0.95, 0.98)
        else
          tex:SetVertexColor(0.7, 0.72, 0.76)
        end
      end
    end
  end
  favBtn.icon = favMarks[1]
  favBtn.iconAsset = favPath
  favBtn.favoriteState = favorite and true or false
  paintFavIcon(false)
  row.favoriteButton = favBtn
  favBtn:SetScript("OnMouseDown", function()
    logRow("fav-btn-mousedown")
  end)
  favBtn:SetScript("OnClick", function()
    logRow("fav-btn-click")
    pressFavorite()
  end)
  favBtn:HookScript("OnEnter", function(self)
    paintFavIcon(true)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(favorite and "取消收藏" or "收藏这条配方", 1, 0.82, 0)
    if display.name and display.name ~= "" then
      GameTooltip:AddLine(tostring(display.name), 0.72, 0.78, 0.85)
    end
    GameTooltip:AddLine(favorite and "点击取消收藏，回到普通列表" or "点击置顶到「已收藏」区", 0.6, 0.66, 0.72, true)
    GameTooltip:AddLine("收藏状态按角色保存，不影响已有订单", 0.6, 0.66, 0.72)
    GameTooltip:AddLine("聊天里常喊的附魔会先默认收藏，可随时取消", 0.6, 0.66, 0.72, true)
    GameTooltip:AddLine("护甲片只默认收藏最高一档", 0.6, 0.66, 0.72, true)
    GameTooltip:Show()
  end)
  favBtn:HookScript("OnLeave", function()
    paintFavIcon(false)
    if GameTooltip then GameTooltip:Hide() end
  end)

  -- 按钮组贴行右端，从右到左：隐藏 → 收藏 → 下单
  orderBtn:ClearAllPoints()
  orderBtn:SetPoint("RIGHT", favBtn, "LEFT", -ROW_HIDE_GAP, 0)

  -- 点整行也能下单；按钮若被其它控件挡住没收到点击，行会按坐标兜底分发
  row:SetScript("OnMouseDown", function()
    logRow("row-mousedown")
  end)
  row:SetScript("OnClick", function()
    local zone = rowZone(row)
    logRow("row-click", "dispatch=" .. zone)
    if zone == "hide" then
      pressHide()
    elseif zone == "fav" then
      pressFavorite()
    else
      singlePress(function() pressOrder(zone == "order" and "row-order-zone" or "row") end)
    end
  end)
  local hint
  if existing then
    local status = DRAFT_STATUS_TEXT[existing.status] or tostring(existing.status or "未完成")
    hint = string.format("已有未完成订单 %s（%s）：点「已有订单」查看，不会重复生成",
      tostring(existing.id), status)
  else
    hint = "点「下单」或整行生成草稿订单（自带材料）"
  end
  row:HookScript("OnEnter", function(self)
    showRowDetail(self, enhanceId, slotKey, kind, hint)
  end)
  row:HookScript("OnLeave", function()
    hideRowDetail()
    if GameTooltip then GameTooltip:Hide() end
  end)
  return row
end

--- 滚动 / 重排后同步按钮显隐：只显示与滚动区可视范围重叠的行
syncRowButtons = function()
  if not picker or not picker:IsShown() then return end
  local scroll = picker.scroll and picker.scroll.scroll
  local top = scroll and scroll:GetTop() or nil
  local bottom = scroll and scroll:GetBottom() or nil
  for _, row in ipairs(pickerRows) do
    local shown = row:IsShown()
    if shown and top and bottom then
      local rt, rb = row:GetTop(), row:GetBottom()
      -- 与视口有任何重叠就显示按钮；完全滚出视口才隐藏
      shown = rt ~= nil and rb ~= nil and rt > bottom and rb < top
    end
    for _, key in ipairs({ "orderButton", "favoriteButton", "hideButton" }) do
      local btn = row[key]
      if btn then
        if shown then btn:Show() else btn:Hide() end
      end
    end
  end
end

openPicker = function(anchor, slotKey)
  local ordered = WGA.EnchantOptionsForSlot(slotKey)
  if not ordered or #ordered == 0 then
    print(string.format("|cff33ff99WGA|r %s没有可用的附魔或物品强化", slotLabel(slotKey)))
    return
  end
  if not ensurePicker() then return end
  -- 换部位时清空搜索；同一部位重建（收藏/隐藏/价格刷新）保留关键字
  if picker._slot ~= slotKey and picker.search then
    picker._query = ""
    pcall(picker.search.SetText, picker.search, "")
    if picker.refreshSearchHint then picker.refreshSearchHint() end
  end
  clearPickerRows()

  -- 先解析所有行，材料价格一次性批量读取（Auctionator / 客户端缓存；缓存缺失时后台分帧补扫）
  local displays = {}
  local matIds, seenMats = {}, {}
  for _, item in ipairs(ordered) do
    local display = WGA.EnchantGetDisplay(item.id, slotKey, item.kind)
    displays[#displays + 1] = display
    local mats = type(display.recipe) == "table" and display.recipe.mats or nil
    for _, m in ipairs(type(mats) == "table" and mats or {}) do
      local id = tonumber(m[1])
      if id and not seenMats[id] then
        seenMats[id] = true
        matIds[#matIds + 1] = id
      end
    end
  end
  local priceMap = {}
  if type(WGA.EnchantGetPrice) == "function" then
    for _, id in ipairs(matIds) do
      -- 取价接口任何异常都只影响价格，不允许阻断列表打开
      local ok, price = pcall(WGA.EnchantGetPrice, id)
      if ok then priceMap[id] = tonumber(price) end
    end
  end

  -- 搜索关键字过滤：名称包含匹配（大小写不敏感），空关键字显示全部
  local needle = string.lower(trim(type(picker._query) == "string" and picker._query or ""))
  local entries = {}
  for i, item in ipairs(ordered) do
    local display = displays[i]
    local name = string.lower(tostring(display and display.name or ""))
    if needle == "" or name:find(needle, 1, true) then
      entries[#entries + 1] = { item = item, display = display }
    end
  end

  -- 分三组：收藏置顶 → 普通 → 隐藏置底，组间用分割线隔开
  local favorites, shown, hiddenItems = {}, {}, {}
  local y = -2
  for _, entry in ipairs(entries) do
    local item = entry.item
    if type(WGA.EnchantIsHidden) == "function" and WGA.EnchantIsHidden(item.kind, item.id) then
      hiddenItems[#hiddenItems + 1] = entry
    elseif type(WGA.EnchantIsFavorite) == "function" and WGA.EnchantIsFavorite(item.kind, item.id) then
      favorites[#favorites + 1] = entry
    else
      shown[#shown + 1] = entry
    end
  end
  local sepH = 24
  local restAfterFav = #shown + #hiddenItems
  local withFavSep = #favorites > 0 and restAfterFav > 0
  local withHideSep = #hiddenItems > 0 and (#shown + #favorites) > 0
  local totalRows = #entries + (withFavSep and 1 or 0) + (withHideSep and 1 or 0)
  local function addRows(list, isHidden)
    for _, entry in ipairs(list) do
      local display = entry.display
      local mats = type(display.recipe) == "table" and display.recipe.mats or nil
      local okPrice, priceText, priceColor = pcall(priceLabel, mats, priceMap)
      if not okPrice then
        priceText, priceColor = "价格未知", "muted"
      end
      local isFav = WGA.EnchantIsFavorite and WGA.EnchantIsFavorite(entry.item.kind, entry.item.id) or false
      local row = createPickerRow(display, entry.item.kind, entry.item.id, slotKey, y,
        priceText, priceColor, isHidden, isFav)
      pickerRows[#pickerRows + 1] = row
      y = y - ROW_STEP
    end
  end
  -- 组间分割线（纯装饰，不接收鼠标）
  local function addSeparator(text)
    local sep = CreateFrame("Frame", nil, picker.scroll.child)
    sep:SetHeight(sepH)
    sep:SetPoint("TOPLEFT", picker.scroll.child, "TOPLEFT", 2, y + 4)
    sep:SetPoint("TOPRIGHT", picker.scroll.child, "TOPRIGHT", -2, y + 4)
    local label = Widgets:Text(sep, "small", text, "muted")
    label:SetPoint("LEFT", 6, 0)
    label:SetHeight(14)
    label:SetJustifyV("MIDDLE")
    local line = sep:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("LEFT", label, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", -8, 0)
    line:SetColorTexture(1, 1, 1, 0.12)
    pickerDecor[#pickerDecor + 1] = sep
    y = y - sepH + 4
  end
  addRows(favorites, false)
  if withFavSep then addSeparator(string.format("已收藏（%d）", #favorites)) end
  addRows(shown, false)
  if withHideSep then addSeparator(string.format("已隐藏的配方（%d）", #hiddenItems)) end
  addRows(hiddenItems, true)

  -- 搜索无结果：列表里给明确提示，而不是空白
  if #entries == 0 then
    local tip = CreateFrame("Frame", nil, picker.scroll.child)
    tip:SetHeight(44)
    tip:SetPoint("TOPLEFT", picker.scroll.child, "TOPLEFT", 2, y)
    tip:SetPoint("TOPRIGHT", picker.scroll.child, "TOPRIGHT", -2, y)
    local label = Widgets:Text(tip, "small",
      string.format("没有匹配「%s」的配方\n清空搜索框恢复完整列表", needle), "muted")
    label:SetPoint("TOPLEFT", 4, -6)
    label:SetPoint("TOPRIGHT", -4, -6)
    label:SetJustifyH("LEFT")
    pickerDecor[#pickerDecor + 1] = tip
    y = y - 46
  end

  local bits = {}
  if #favorites > 0 then bits[#bits + 1] = string.format("收藏 %d", #favorites) end
  if #hiddenItems > 0 then bits[#bits + 1] = string.format("隐藏 %d", #hiddenItems) end
  local titleText
  if needle ~= "" then
    titleText = string.format("附魔 / 物品强化 · %s（匹配 %d / 共 %d%s）", slotLabel(slotKey),
      #entries, #ordered, #bits > 0 and ("，" .. table.concat(bits, "，")) or "")
  else
    titleText = string.format("附魔 / 物品强化 · %s（%d 种%s）", slotLabel(slotKey), #ordered,
      #bits > 0 and ("，" .. table.concat(bits, "，")) or "")
  end
  setFittedText(picker.title, titleText, PICKER_WIDTH - 20)
  picker.scroll:SetContentHeight(math.max(#entries == 0 and 50 or 1, totalRows * ROW_STEP + 6))

  local innerH = math.min(math.max(totalRows, 2) * ROW_STEP + 8, 340)
  picker:SetHeight(PICKER_HEADER + innerH + 8)
  picker:ClearAllPoints()
  picker:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
  local level = (anchor:GetFrameLevel() or 1) + 40
  picker:SetFrameLevel(level)
  pickerCatcher:SetFrameLevel(level - 1)
  pickerCatcher:Show()
  picker._anchor, picker._slot = anchor, slotKey
  if WGA.EnchantPriceSetReadyHandler then
    WGA.EnchantPriceSetReadyHandler(function()
      if picker and picker:IsShown() and picker._slot then
        openPicker(picker._anchor, picker._slot)
      end
    end)
  end
  picker:Show()
  if picker.scroll.scroll and picker.scroll.scroll.SetVerticalScroll then
    pcall(picker.scroll.scroll.SetVerticalScroll, picker.scroll.scroll, 0)
  end
  syncRowButtons()
  -- 布局落定后再同步一次：底部（含隐藏区）的按钮此前可能因视口判定被暂时隐藏
  if C_Timer and C_Timer.After then C_Timer.After(0, function() if syncRowButtons then syncRowButtons() end end) end
  local probe = pickerRows[1]
  local probeBtn = probe and probe.orderButton
  uiLog("picker-open", string.format(
    "slot=%s total=%d hidden=%d q=%d picker=%sx%s level=%s btn=%sx%s level=%s mouse=%s",
    tostring(slotKey), #ordered, #hiddenItems, #needle,
    tostring(picker:GetWidth() or 0), tostring(picker:GetHeight() or 0), tostring(picker:GetFrameLevel()),
    tostring(probeBtn and probeBtn:GetWidth() or 0), tostring(probeBtn and probeBtn:GetHeight() or 0),
    tostring(probeBtn and probeBtn:GetFrameLevel() or "nil"),
    tostring(probeBtn ~= nil)))
end

--- 搜索框输入后即时重建列表（保留收藏/隐藏分组与分割线）
applyPickerQuery = function()
  local anchor, slot = picker and picker._anchor, picker and picker._slot
  if not (anchor and slot and picker:IsShown()) then return end
  openPicker(anchor, slot)
end

-- ---------------------------------------------------------------- 装备格附魔标记

-- 角色页签装备格（ArmoryUI 槽位码）→ 背包槽位
local INV_BY_SLOT = {
  HEAD = 1, NECK = 2, SHOULDER = 3, BACK = 15, CHEST = 5,
  WRIST = 9, HANDS = 10, WAIST = 6, LEGS = 7, FEET = 8,
  FINGER1 = 11, FINGER2 = 12, TRINKET1 = 13, TRINKET2 = 14,
  MAINHAND = 16, OFFHAND = 17,
}

local markers = {}
local eventsHooked = false
local eventFrame

local function updateMarker(m)
  local link
  if type(GetInventoryItemLink) == "function" then
    local ok, l = pcall(GetInventoryItemLink, "player", m._inv)
    if ok then link = l end
  end
  local info = resolveItem(link)
  local enchantId = parseEnchantId(link)
  -- 主手/副手按当前装备的实际类型取部位码（盾牌 / 副手物品 / 武器），
  -- 否则副手格装盾牌时仍会按 OFFHAND 列出武器附魔
  local affix = equippedAffixSlot(m._slot, link)
  m._affix = affix
  m._info = info
  m._enchantId = enchantId
  -- 没有可附魔 / 可强化的候选部位（肩、饰品、戒指、衬衫、战袍、圣物等）不画标记
  if not enchantId and not slotHasOptions(affix) then
    m._enchantName = nil
    m._enchantKind = nil
    m._applicable = false
    m:Hide()
    return
  end
  m._applicable = true
  m:Show()
  if enchantId then
    local display = displayForEnchantId(enchantId, m._affix)
    m._enchantKind = display.kind
    -- 物品强化在装备链接里是附魔 ID，详情要用解析后的物品 ID
    m._enhanceId = display.item_id or enchantId
    setIcon(m.icon, display.icon)
    m.icon:SetDesaturated(not display.known)
    m._enchantName = display.name
    m.icon:Show()
    m.plus:Hide()
  else
    m._enchantName = nil
    m._enchantKind = nil
    m.icon:Hide()
    m.plus:Show()
  end
  if m._flash then
    Theme:SetColorTexture(m.bg, "accent")
    m.bg:SetAlpha(0.6)
  else
    Theme:SetColorTexture(m.bg, enchantId and "button" or "panelSoft")
    m.bg:SetAlpha(1)
  end
  m:SetAlpha(enchantId and 1 or 0.7)
end

local function showMarkerTip(m)
  if not GameTooltip then return end
  if m._enchantId then
    -- 装备格仍用原生 tooltip（与装备详情连排），内容来自同一套详情行
    GameTooltip:SetOwner(m, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    addEnchantLines(m._enhanceId or m._enchantId, m._affix, m._enchantKind, "点击可选择该部位可用的附魔与物品强化")
    GameTooltip:Show()
    return
  end
  GameTooltip:SetOwner(m, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  GameTooltip:SetText(slotLabel(m._slot) .. " · 未附魔", 0.7, 0.72, 0.76)
  local options = WGA.EnchantOptionsForSlot(m._affix)
  if options and #options > 0 then
    GameTooltip:AddLine(string.format("点击选择可用附魔 / 物品强化（%d 种）", #options), 0.6, 0.64, 0.7, true)
  else
    GameTooltip:AddLine("该部位没有可用的附魔或物品强化", 0.55, 0.58, 0.62)
  end
  GameTooltip:AddLine("选中后生成草稿订单（只走公会频道）", 0.55, 0.6, 0.66)
  GameTooltip:Show()
end

local function flashMarker(m)
  if not m then return end
  m._flash = true
  updateMarker(m)
  if C_Timer and C_Timer.After then
    C_Timer.After(1.2, function()
      m._flash = false
      updateMarker(m)
    end)
  else
    m._flash = false
  end
end

local function createMarker(row, slotCode, inv)
  local m = CreateFrame("Button", nil, row)
  m:SetSize(22, 22)
  -- 按列区分，且都不压住物品图标本体
  if row._side == "weapon" then
    -- 底部武器 / 副手 / 远程：贴在图标正下方，水平居中
    m:SetPoint("TOP", row.border, "BOTTOM", 0, -2)
  elseif row._side == "left" then
    -- 左列图标靠行右缘：标记贴图标右侧
    m:SetPoint("LEFT", row.border, "RIGHT", 4, 0)
  else
    -- 右列图标靠行左缘：标记贴图标左侧
    m:SetPoint("RIGHT", row.border, "LEFT", -4, 0)
  end
  m._slot = slotCode
  m._inv = inv
  m._affix = affixSlot(slotCode)

  local bg = m:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  m.bg = bg

  local icon = m:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", -2, 2)
  m.icon = icon

  m.plus = Widgets:Text(m, "small", "+", "muted")
  m.plus:SetPoint("CENTER")
  m.plus:SetJustifyH("CENTER")
  m.plus:SetScale(1.35)

  m:SetScript("OnEnter", function(self) showMarkerTip(self) end)
  m:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  m:SetScript("OnClick", function(self)
    -- 不再只按附魔数据判断：有些部位（腿/远程）只有物品强化
    openPicker(self, self._affix)
  end)
  m.Update = function(self) updateMarker(self) end
  return m
end

local function refreshMarkers()
  -- 隐藏状态由 updateMarker 决定（无候选部位会保持隐藏），这里不能跳过已隐藏的标记
  -- 主窗关掉后标记自己可能仍是 Show，要用 IsVisible 判断，避免物品信息事件在后台反复刷新
  for _, m in ipairs(markers) do
    local host = m.GetParent and m:GetParent()
    local visible = host and ((host.IsVisible and host:IsVisible()) or (not host.IsVisible and host:IsShown()))
    if m._selfView and visible then
      updateMarker(m)
    elseif not m._selfView then
      m:Hide()
    end
  end
end

local pickerRepaintPending = false

--- 物品数据异步到达后：刷新浮框图标/名称（分帧合并，避免连续事件反复重建）
--- 仅当有行的物品名还没加载时才重绘，避免普通物品提示也触发重建
local function repaintPickerSoon()
  local p = picker
  local pickerVisible = p and ((p.IsVisible and p:IsVisible()) or (not p.IsVisible and p:IsShown()))
  if not pickerVisible or not p._slot then return end
  local needs = false
  for _, row in ipairs(pickerRows) do
    if row._needsItemInfo then
      needs = true
      break
    end
  end
  if not needs or pickerRepaintPending then return end
  pickerRepaintPending = true
  local function run()
    pickerRepaintPending = false
    if picker and picker:IsShown() and picker._anchor and picker._slot then
      openPicker(picker._anchor, picker._slot)
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, run)
  else
    run()
  end
end

local function ensureEvents()
  if eventsHooked or type(CreateFrame) ~= "function" then return end
  eventsHooked = true
  local ev = CreateFrame("Frame")
  eventFrame = ev
  if not ev.RegisterEvent then return end
  pcall(ev.RegisterEvent, ev, "PLAYER_EQUIPMENT_CHANGED")
  pcall(ev.RegisterEvent, ev, "UNIT_INVENTORY_CHANGED")
  pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED")
  ev:SetScript("OnEvent", function(_, event, unit)
    if event == "GET_ITEM_INFO_RECEIVED" then
      repaintPickerSoon()
      refreshMarkers()
      return
    end
    if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
    refreshMarkers()
  end)
end

--- 由 ArmoryUI.doll:SetEquipment 调用：查看自己时贴标记，查看他人时全部隐藏
--- @param doll table BuildArmoryDoll 返回的 doll（含 slots）
--- @param character table|nil { is_self = boolean, ... }
function WGA.UpdateEnchantMarkers(doll, character)
  if type(doll) ~= "table" or type(doll.slots) ~= "table" then return end
  local selfView = type(character) == "table" and character.is_self == true
  for slotCode, row in pairs(doll.slots) do
    local inv = INV_BY_SLOT[slotCode]
    if inv and type(row) == "table" then
      local m = row._enchantMarker
      if not m then
        m = createMarker(row, slotCode, inv)
        row._enchantMarker = m
        markers[#markers + 1] = m
      end
      m._selfView = selfView
      if selfView then
        updateMarker(m)
      else
        m:Hide()
      end
    end
  end
  ensureEvents()
end

--- 装备变化后手动刷新（事件已自动处理）
function WGA.RefreshEnchantMarkers()
  refreshMarkers()
end

--- /wga enchant 与设置页入口：切到「角色」页签并高亮装备格附魔标记
function WGA.OpenEnchantMarks()
  if WGA.SetMainTab then WGA.SetMainTab("chars") end
  local function focus()
    local any = false
    for _, m in ipairs(markers) do
      if m:IsShown() then
        any = true
        flashMarker(m)
      end
    end
    if not any then
      print("|cff33ff99WGA|r 附魔标记只在查看本角色时显示；小窗模式请切回完整窗口")
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, focus)
  else
    focus()
  end
  return markers[1]
end

--- 选择附魔浮层是否打开（调试 / 自动化用）
function WGA.IsEnchantPickerShown()
  return picker ~= nil and picker:IsShown()
end

--- 浮层当前的行（调试 / 自动化用；行上有 orderButton、hideButton、enhanceId）
function WGA.EnchantPickerRows()
  return pickerRows
end

--- 浮层本体（调试 / 自动化用；含 search 搜索框与 _query 关键字）
function WGA.EnchantPickerFrame()
  return picker
end

--- 行内金额文案（调试 / 自动化用）：mats = { {物品ID, 数量}, ... }，priceMap = { [物品ID] = 铜币 }
function WGA.EnchantPickerPriceLabel(mats, priceMap)
  return priceLabel(mats, priceMap or {})
end

function WGA.CloseEnchantPicker()
  closePicker()
end
