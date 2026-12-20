--[[ 附魔订单页签：我发起的 / 公会订单（只读缓存 + 本地操作，消息只走公会频道）]]

WGA = WGA or {}
local Theme = WGA.Theme
local Widgets = WGA.Widgets

local panel
local selectedOrderId
local refreshPanel
local renderOrderDetail
local layoutOrders
local hookAuctionHouse
local commitMessageBox
local customPartOf
local renderMessageEditor
local startTrade

local ROW_H = 52
local ROW_GAP = 6
local PAGE_SIZE = 50

--- 本客户端部分对象不支持某些脚本类型（Frame 不支持 OnClick，会抛
--- "script type not supported by this object"）；统一 pcall 兜底，避免整块面板创建失败
local function safeScript(frame, event, fn)
  if not frame or type(frame.SetScript) ~= "function" then return false end
  local ok = pcall(frame.SetScript, frame, event, fn)
  return ok
end

local STATUS_TEXT = {
  draft = { "待广播", "warning" },
  sent = { "已广播", "success" },
  failed = { "发送失败", "danger" },
  open = { "进行中", "muted" },
  done = { "已完成", "success" },
  expired = { "已过期", "muted" },
}

-- 订单筛选选项（存档：db.ui.filter）
local FILTER_SLOTS = {
  { id = "ALL", label = "全部部位" },
  { id = "BACK", label = "背部" }, { id = "CHEST", label = "胸部" },
  { id = "WRIST", label = "手腕" }, { id = "HANDS", label = "手" },
  { id = "FEET", label = "脚" }, { id = "NECK", label = "颈部" },
  { id = "MAINHAND", label = "主手" }, { id = "OFFHAND", label = "副手" },
  { id = "SHIELD", label = "盾牌" }, { id = "HOLDABLE", label = "副手物品" },
}
local FILTER_MATS = {
  { id = "ALL", label = "材料：全部" },
  { id = "SELF", label = "自带材料" },
  { id = "NEED", label = "需材料" },
}
local FILTER_STATUS = {
  { id = "ALL", label = "状态：全部" },
  { id = "draft", label = "待广播" },
  { id = "active", label = "已广播/进行中" },
  { id = "expired", label = "已过期" },
}

local function getFilter()
  local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
  local saved = db and db.ui and db.ui.filter or nil
  local f = {
    slot = "ALL",
    mats = "ALL",
    status = "ALL",
    q = "",
  }
  if type(saved) == "table" then
    if type(saved.slot) == "string" and saved.slot ~= "" then f.slot = saved.slot end
    if type(saved.mats) == "string" and saved.mats ~= "" then f.mats = saved.mats end
    if type(saved.status) == "string" and saved.status ~= "" then f.status = saved.status end
    if type(saved.q) == "string" then f.q = saved.q end
  end
  return f
end

local function filterActive(f)
  return f.slot ~= "ALL" or f.mats ~= "ALL" or f.status ~= "ALL" or (f.q or "") ~= ""
end

--- 订单是否命中筛选（供列表与自动化使用）
function WGA.EnchantOrderMatches(order, filter)
  if type(order) ~= "table" then return false end
  filter = filter or getFilter()
  if filter.slot ~= "ALL" and order.slot ~= filter.slot then return false end
  if filter.mats == "SELF" and not order.mats then return false end
  if filter.mats == "NEED" and order.mats then return false end
  local status = tostring(order.status or "")
  if filter.status == "draft" and status ~= "draft" then return false end
  if filter.status == "expired" and status ~= "expired" then return false end
  if filter.status == "active" and (status == "draft" or status == "expired" or status == "done") then
    return false
  end
  local q = filter.q
  if type(q) == "string" and q ~= "" then
    local display = WGA.EnchantOrderDisplay(order)
    local name = tostring(display and display.name or ""):lower()
    if not name:find(q, 1, true) then return false end
  end
  return true
end

local function timeNow()
  if WGA.NowEpoch then return WGA.NowEpoch() end
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and tonumber(t) then return tonumber(t) end
  end
  return 0
end

local function fmtAgo(t)
  t = tonumber(t) or 0
  if t <= 0 then return "—" end
  local d = timeNow() - t
  if d < 60 then return "刚刚" end
  if d < 3600 then return string.format("%d 分钟前", math.floor(d / 60)) end
  if d < 86400 then return string.format("%d 小时前", math.floor(d / 3600)) end
  return WGA.FormatTime and WGA.FormatTime("%m-%d %H:%M", t) or tostring(t)
end

local function statusOf(order)
  local item = STATUS_TEXT[order.status] or STATUS_TEXT.open
  return item[1], item[2]
end

local function slotLabel(slot)
  local label = WGA.SLOT_LABEL and WGA.SLOT_LABEL[slot]
  return label or tostring(slot or "?")
end

--- 留言里的订单协议行（WGAE1/WGAE2）展开成人能读的句子；普通聊天内容原样返回
local function noteDisplayText(text)
  local raw = tostring(text or "")
  if type(WGA.EnchantIsOrderText) ~= "function" or not WGA.EnchantIsOrderText(raw) then
    return raw
  end
  local parsed = WGA.EnchantParseOrder and WGA.EnchantParseOrder(raw) or nil
  if type(parsed) ~= "table" then return raw end
  local display = WGA.EnchantOrderDisplay and WGA.EnchantOrderDisplay(parsed) or nil
  local kindLabel = parsed.kind == "item" and "物品强化" or "附魔"
  local name = (type(display) == "table" and display.name)
    or (kindLabel .. " #" .. tostring(parsed.item_id or parsed.enchant_id))
  -- 协议段前的自定义说明（旧版协议在前时，后置说明由 customPartOf 一并取回）
  local custom = customPartOf and customPartOf(raw) or ""
  local sentence = string.format("订单广播：%s「%s」· 部位 %s · %s",
    kindLabel, tostring(name), slotLabel(parsed.slot),
    parsed.mats and "自带材料" or "需要制作者提供材料")
  if custom ~= "" then return custom .. "（" .. sentence .. "）" end
  return sentence
end

-- ---------------------------------------------------------------- 材料是否齐（背包）

--- 背包格子数：正式服只有 C_Container.GetContainerNumSlots，旧客户端才有全局版本
local function containerNumSlots(bag)
  local best = 0
  if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
    local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
    if ok and tonumber(slots) and tonumber(slots) > best then best = tonumber(slots) end
  end
  if type(GetContainerNumSlots) == "function" then
    local ok, slots = pcall(GetContainerNumSlots, bag)
    if ok and tonumber(slots) and tonumber(slots) > best then best = tonumber(slots) end
  end
  return best
end

--- 拿起背包格子里的物品（交易用）：优先 C_Container
local function pickupContainerItem(bag, slot)
  if C_Container and type(C_Container.PickupContainerItem) == "function" then
    local ok = pcall(C_Container.PickupContainerItem, bag, slot)
    if ok then return true end
  end
  if type(PickupContainerItem) == "function" then
    return (pcall(PickupContainerItem, bag, slot))
  end
  return false
end

--- 单个格子里的物品 ID（兼容 C_Container / 旧 API / 物品链接三种来源）
local function slotItemId(bag, slot)
  local itemId
  if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" then itemId = tonumber(info.itemID) end
  end
  if not itemId or itemId <= 0 then
    local getters = {
      type(GetContainerItemID) == "function" and GetContainerItemID or nil,
      C_Container and type(C_Container.GetContainerItemID) == "function" and C_Container.GetContainerItemID or nil,
    }
    for _, fn in ipairs(getters) do
      local ok, id = pcall(fn, bag, slot)
      if ok then itemId = tonumber(id) end
      if itemId and itemId > 0 then break end
    end
  end
  if (not itemId or itemId <= 0) and type(GetContainerItemLink) == "function" then
    local ok, link = pcall(GetContainerItemLink, bag, slot)
    if ok and type(link) == "string" then itemId = tonumber(link:match("item:(%d+)")) end
  end
  if not itemId or itemId <= 0 then return nil end
  return itemId
end

--- 单个格子里的堆叠数量
local function slotStackCount(bag, slot)
  if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" and tonumber(info.stackCount) then
      return tonumber(info.stackCount)
    end
  end
  if type(GetContainerItemInfo) == "function" then
    local ok, _, count = pcall(GetContainerItemInfo, bag, slot)
    if ok and tonumber(count) then return tonumber(count) end
  end
  return 1
end

--- 背包总扫描（绿勾与交易放材料共用这一套）：
--- 覆盖所有有格子的背包（含材料包等特殊背包），物品 ID 三级回退，数量取 stackCount
--- @return table counts { [itemId] = 总数 }, table locations { [itemId] = { {bag, slot, count}, ... } }
local function bagScan()
  local counts, locations = {}, {}
  local maxBag = tonumber(NUM_BAG_SLOTS) or 4
  if maxBag < 4 then maxBag = 4 end
  if maxBag < 11 then maxBag = 11 end   -- 材料/特殊背包可能挂在 5 号及之后
  for bag = 0, maxBag do
    local slots = containerNumSlots(bag)
    for slot = 1, slots do
      local itemId = slotItemId(bag, slot)
      if itemId then
        local count = slotStackCount(bag, slot) or 1
        counts[itemId] = (counts[itemId] or 0) + count
        local list = locations[itemId]
        if not list then
          list = {}
          locations[itemId] = list
        end
        list[#list + 1] = { bag = bag, slot = slot, count = count }
      end
    end
  end
  return counts, locations
end

--- 统计背包里各物品数量（交易、绿勾、材料清单都走这里）
local function bagItemCounts()
  local counts = bagScan()
  return counts
end

--- 订单材料 vs 背包：返回 是否齐全（nil = 该订单没有材料数据）, 首个缺口描述
local function orderMaterialBagStatus(order, counts)
  local display = WGA.EnchantOrderDisplay(order)
  local recipe = display and display.recipe
  if type(recipe) ~= "table" or type(recipe.mats) ~= "table" or #recipe.mats == 0 then
    return nil
  end
  counts = counts or bagItemCounts()
  local enough = true
  local firstMissing
  for _, mat in ipairs(recipe.mats) do
    local id, need = tonumber(mat[1]), tonumber(mat[2]) or 1
    local have = counts[id] or 0
    if have < need then
      enough = false
      if not firstMissing then
        local name = (WGA.EnchantItemName and WGA.EnchantItemName(id)) or ("物品 #" .. tostring(id))
        firstMissing = string.format("还差 %d 个 %s", need - have, name)
      end
    end
  end
  return enough, firstMissing
end

--- 材料已齐的小勾：优先客户端自带绿色对勾（GetFileIDFromPath 探活），找不到就自绘
local CHECK_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"
local checkIconPath
local function checkTexturePath()
  if checkIconPath ~= nil then return checkIconPath end
  checkIconPath = false
  if type(GetFileIDFromPath) == "function" then
    local ok, id = pcall(GetFileIDFromPath, CHECK_ICON)
    if ok and tonumber(id) and tonumber(id) > 0 then checkIconPath = CHECK_ICON end
  end
  return checkIconPath
end

local function createMaterialCheckIcon(row)
  local path = checkTexturePath()
  if path then
    local tex = row:CreateTexture(nil, "OVERLAY")
    tex:SetSize(14, 14)
    tex:SetTexture(path)
    return tex
  end
  -- 自绘绿勾：两段旋转色块；不支持旋转时退化为绿色竖条
  local holder = CreateFrame("Frame", nil, row)
  holder:SetSize(14, 14)
  local a = holder:CreateTexture(nil, "OVERLAY")
  a:SetColorTexture(0.25, 0.9, 0.4, 1)
  local b = holder:CreateTexture(nil, "OVERLAY")
  b:SetColorTexture(0.25, 0.9, 0.4, 1)
  if a.SetRotation then
    a:SetSize(3, 8)
    a:SetPoint("BOTTOMLEFT", 2, 0)
    a:SetRotation(math.rad(-45))
    b:SetSize(3, 12)
    b:SetPoint("BOTTOMLEFT", 4, 2)
    b:SetRotation(math.rad(40))
  else
    a:SetSize(3, 12)
    a:SetPoint("LEFT", 0, 0)
    b:Hide()
  end
  return holder
end

--- 置灰但保留悬停提示：真正的 Disable() 会让按钮收不到 OnEnter，改用 _blocked 拦截点击
local function setBlocked(btn, on, tip)
  btn._tip = tip
  btn._blocked = not on
  btn:Enable()
  btn:SetAlpha(on and 1 or 0.45)
end

local function addTip(btn)
  btn:HookScript("OnEnter", function(self)
    if not self._tip or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self._tip, 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
  end)
  btn:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
end

local function showRowTip(row)
  local order = row._order
  if not order or not GameTooltip then return end
  local display = WGA.EnchantOrderDisplay(order)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  local kindLabel = order.kind == "item" and "物品强化" or "附魔"
  GameTooltip:AddLine(display.name, 1, 1, 1)
  GameTooltip:AddLine("类型：" .. kindLabel, 0.72, 0.78, 0.85)
  GameTooltip:AddLine("部位：" .. slotLabel(order.slot), 0.72, 0.78, 0.85)
  GameTooltip:AddLine("材料：" .. (order.mats and "发布者自带" or (order.kind == "item" and "需要制作者提供" or "需要附魔师提供")), 0.72, 0.78, 0.85)

  local recipe = display.recipe
  if type(recipe) == "table" and type(recipe.mats) == "table" and #recipe.mats > 0 then
    for _, mat in ipairs(recipe.mats) do
      local name = (WGA.EnchantItemName and WGA.EnchantItemName(mat[1])) or ("物品 #" .. tostring(mat[1]))
      GameTooltip:AddDoubleLine(name, "x" .. tostring(mat[2]), 0.8, 0.85, 0.9, 0.8, 0.85, 0.9)
    end
  end
  if type(recipe) == "table" and type(recipe.skill) == "table" then
    GameTooltip:AddLine(string.format("技能区间：%d–%d", tonumber(recipe.skill[1]) or 0, tonumber(recipe.skill[2]) or 0),
      0.72, 0.78, 0.85)
  end
  if type(recipe) == "table" and type(recipe.mats) == "table" and #recipe.mats > 0 then
    local enough, missing = orderMaterialBagStatus(order)
    if enough == true then
      GameTooltip:AddLine("材料已齐", 0.35, 0.85, 0.45)
    elseif enough == false then
      GameTooltip:AddLine(missing or "材料不足", 0.9, 0.65, 0.35)
    end
  end
  if type(recipe) == "table" and recipe.w == "2H" then
    GameTooltip:AddLine("双手武器附魔：会覆盖副手", 0.88, 0.66, 0.36)
  end
  GameTooltip:AddLine("订单：" .. tostring(order.id), 0.6, 0.64, 0.7)
  if order.test then
    GameTooltip:AddLine("测试订单：由测试模式生成，仅用于本地验证", 0.9, 0.7, 0.4)
  end
  if order.author and order.author ~= "" then
    GameTooltip:AddLine("发起：" .. tostring(order.author), 0.72, 0.78, 0.85)
  end
  local st = statusOf(order)
  GameTooltip:AddLine(string.format("状态：%s · %s", st, fmtAgo(order.received_at or order.created_at)), 0.72, 0.78, 0.85)
  if order.mine then
    local last = tonumber(order.last_send_at) or tonumber(order.last_broadcast_at) or 0
    if order.last_result == "combat" then
      GameTooltip:AddLine("排队中：" .. tostring(order.last_channel or "公会频道") .. "，脱战后自动发送", 0.88, 0.66, 0.36)
    elseif last > 0 then
      GameTooltip:AddLine(string.format("最近发送：%s · %s", order.last_channel or "未知频道", fmtAgo(last)),
        0.72, 0.78, 0.85)
    else
      GameTooltip:AddLine("未发送", 0.72, 0.78, 0.85)
    end
  end
  if type(order.note) == "table" and #order.note > 0 then
    GameTooltip:AddLine("备注（同作者公会留言）：", 0.72, 0.78, 0.85)
    for _, note in ipairs(order.note) do
      local when = (WGA.FormatTime and WGA.FormatTime("%H:%M", tonumber(note.t) or timeNow())) or "—"
      GameTooltip:AddLine(string.format("%s  %s", when, tostring(note.text or "")), 0.66, 0.72, 0.8, true)
    end
    if order.note_truncated then
      GameTooltip:AddLine("（部分留言已截断）", 0.55, 0.6, 0.66)
    end
  end
  GameTooltip:Show()
end

--- 选中一条订单：高亮该行并在右侧展示详情
local function selectOrder(order)
  selectedOrderId = order and order.id or nil
  if panel then panel.selectedId = selectedOrderId end
  if refreshPanel then refreshPanel() end
end

--- 当前选中的订单（详情区按钮都以它为目标）
local function currentOrder()
  local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
  if not selectedOrderId or not db or type(db.orders) ~= "table" then return nil end
  return db.orders[selectedOrderId]
end

local function onCreateRow(col)
  local row = Widgets:Panel(col.list.child)
  row:SetHeight(ROW_H)
  row:EnableMouse(true)

  -- 选中态底色：ARTWORK 层（压在背景之上、文字之下）
  row.sel = row:CreateTexture(nil, "ARTWORK")
  row.sel:SetAllPoints()
  if Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(row.sel, "rowSelected")
    row.sel:SetAlpha(0.55)
  end
  row.sel:Hide()

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(36, 36)
  row.icon:SetPoint("LEFT", 8, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")

  -- 两行：第一行名字，第二行价格
  row.title = Widgets:Text(row, "body", "", "text")
  row.title:SetPoint("TOPLEFT", 52, -8)
  row.title:SetPoint("RIGHT", row, "RIGHT", -26, 0)
  row.title:SetHeight(16)
  row.title:SetJustifyH("LEFT")
  if row.title.SetWordWrap then row.title:SetWordWrap(false) end

  row.price = Widgets:Text(row, "small", "", "text")
  row.price:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
  row.price:SetPoint("RIGHT", row, "RIGHT", -10, 0)
  row.price:SetHeight(14)
  row.price:SetJustifyH("LEFT")
  if row.price.SetWordWrap then row.price:SetWordWrap(false) end

  -- 材料已齐标记：14×14，右上角
  row.matIcon = createMaterialCheckIcon(row)
  row.matIcon:SetPoint("TOPRIGHT", -8, -6)
  row.matIcon:Hide()

  -- 选中：行是普通 Frame，本客户端不支持 OnClick，用 OnMouseUp 选中
  safeScript(row, "OnMouseUp", function(self, button)
    if button and button ~= "LeftButton" then return end
    local order = self._order
    if order then selectOrder(order) end
  end)
  safeScript(row, "OnEnter", function(self) showRowTip(self) end)
  safeScript(row, "OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  -- 行内按钮/行本身会吃掉滚轮，手动转给列滚动区
  pcall(row.EnableMouseWheel, row, true)
  safeScript(row, "OnMouseWheel", function(_, delta)
    local scroll = col.list and col.list.scroll
    if not scroll then return end
    local cur = scroll:GetVerticalScroll() or 0
    local max = scroll:GetVerticalScrollRange() or 0
    scroll:SetVerticalScroll(math.max(0, math.min(max, cur - delta * 32)))
  end)

  return row
end

local function acquireRow(col, index)
  local rows = col.list._rows
  if not rows then
    rows = {}
    col.list._rows = rows
  end
  local row = rows[index]
  if not row then
    row = onCreateRow(col)
    rows[index] = row
  end
  return row
end

--- 该订单的成品（物品强化本身，如护甲片）：只有物品强化单可以买成品，数量按这一单需要的件数（默认 1）
local function orderProductEntry(order)
  if type(order) ~= "table" or order.kind ~= "item" then return nil end
  local id = tonumber(order.item_id or order.enchant_id)
  if not id or id <= 0 then return nil end
  local count = tonumber(order.count or order.qty or order.quantity) or 1
  if count <= 0 then count = 1 end
  return { id = id, count = count, isProduct = true }
end

--- 订单购物条目：物品强化单 = 成品（数量 1）+ 材料；纯附魔单 = 仅材料
local function orderShopEntries(order)
  local entries = {}
  local product = orderProductEntry(order)
  if product then entries[#entries + 1] = product end
  local display = WGA.EnchantOrderDisplay(order)
  local recipe = display and display.recipe
  if type(recipe) == "table" and type(recipe.mats) == "table" then
    for _, mat in ipairs(recipe.mats) do
      local id, count = tonumber(mat[1]), tonumber(mat[2]) or 1
      if id and count > 0 then entries[#entries + 1] = { id = id, count = count } end
    end
  end
  return entries
end

--- 订单材料总价（按当前缓存价估算；含物品强化成品；未知材料用省略号提示，全无报价时显示占位）
local function orderPriceText(order)
  local entries = orderShopEntries(order)
  if #entries == 0 then return "—", "disabled" end
  local total, missing = 0, 0
  for _, entry in ipairs(entries) do
    local id, count = tonumber(entry.id), tonumber(entry.count) or 1
    local unit
    if type(WGA.EnchantGetPrice) == "function" then
      local ok, price = pcall(WGA.EnchantGetPrice, id)
      unit = ok and tonumber(price) or nil
    end
    if unit and unit > 0 then
      total = total + unit * count
    elseif not (type(WGA.EnchantMatBound) == "function" and WGA.EnchantMatBound(id)) then
      missing = missing + 1
    end
  end
  if total <= 0 then return "无报价", "disabled" end
  local text = (WGA.EnchantFormatMoneyIcon and WGA.EnchantFormatMoneyIcon(total, 12)) or tostring(total)
  if missing > 0 then text = text .. "…" end
  return text, "text"
end

--- 历史价的时间标注（Auctionator 记录的扫描天数；nil = 未见过/超过 21 天）
local function priceAgeSuffix(itemId)
  local age = WGA.EnchantPriceAge and WGA.EnchantPriceAge(itemId) or nil
  if age == nil then return "（历史价 · 时间未知）" end
  age = tonumber(age) or 0
  if age <= 0 then return "（历史价 · 今天扫描）" end
  return string.format("（历史价 · %d 天前扫描）", age)
end

--- 材料判定摘要（写 ui_log 用：需要/实际/背包物品总数）
local function matBagSummary(order, counts)
  local display = WGA.EnchantOrderDisplay(order)
  local recipe = display and display.recipe
  if type(recipe) ~= "table" or type(recipe.mats) ~= "table" then return "no-recipe" end
  counts = counts or {}
  local parts, bagTotal = {}, 0
  for _, value in pairs(counts) do bagTotal = bagTotal + (tonumber(value) or 0) end
  for _, mat in ipairs(recipe.mats) do
    local id, need = tonumber(mat[1]), tonumber(mat[2]) or 1
    parts[#parts + 1] = string.format("%s need %d have %d", tostring(id), need, counts[id] or 0)
  end
  return table.concat(parts, "; ") .. string.format(" | bagItems=%d", bagTotal)
end

local lastMatLog = {}

local function populateRow(row, order, bagCounts)
  row._order = order
  row._orderId = order.id
  if row.sel then
    if selectedOrderId == order.id then row.sel:Show() else row.sel:Hide() end
  end
  local display = WGA.EnchantOrderDisplay(order)
  row.icon:SetTexture(display.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  local kindTag = order.kind == "item" and "[物品] " or ""
  local source = (WGA.EnchantOrderSourceText and WGA.EnchantOrderSourceText(order)) or ""
  row.title:SetText(string.format("%s%s%s · %s%s", kindTag, order.test and "[测试] " or "", slotLabel(order.slot), display.name, source ~= "" and (" · " .. source) or ""))

  local enough = orderMaterialBagStatus(order, bagCounts)
  row._matEnough = enough
  if row.matIcon then
    if enough == true then row.matIcon:Show() else row.matIcon:Hide() end
  end
  -- 材料不足时记录一次判定依据（同一订单同一结论不重复写）
  if enough == false and WGA.EnchantUiLog then
    local summary = matBagSummary(order, bagCounts)
    if lastMatLog[order.id] ~= summary then
      lastMatLog[order.id] = summary
      WGA.EnchantUiLog("order-mat", tostring(order.id) .. " " .. summary)
    end
  end

  local priceText, priceColor = orderPriceText(order)
  row.price:SetText(priceText)
  Theme:ApplyText(row.price, priceColor)
end

local function renderList(col, orders, mine, showExpired, autoFirst)
  local bagCounts = bagItemCounts()
  -- 已完成订单不占列表位置；过期默认折叠；一次最多画 PAGE_SIZE 条，其余「加载更多」
  local visible = {}
  local filter = getFilter()
  for _, order in ipairs(orders or {}) do
    if order.status ~= "done" and (showExpired or order.status ~= "expired")
      and WGA.EnchantOrderMatches(order, filter) then
      visible[#visible + 1] = order
    end
  end
  local total = #visible
  -- 打开订单页 / 切换 Tab 后默认选中第一条（原选中不在本 Tab 可见列表里时重置）
  if autoFirst and total > 0 then
    local keep = false
    for i = 1, total do
      if visible[i].id == selectedOrderId then
        keep = true
        break
      end
    end
    if not keep then
      selectedOrderId = visible[1].id
      if panel then panel.selectedId = selectedOrderId end
    end
  end
  local limit = col.limit or PAGE_SIZE
  local shown = math.min(total, limit)
  for i = 1, shown do
    local row = acquireRow(col, i)
    populateRow(row, visible[i], bagCounts)
    row:ClearAllPoints()
    local y = -((i - 1) * (ROW_H + ROW_GAP))
    row:SetPoint("TOPLEFT", col.list.child, "TOPLEFT", 0, y)
    row:SetPoint("TOPRIGHT", col.list.child, "TOPRIGHT", 0, y)
    row:Show()
  end
  local rows = col.list._rows or {}
  for i = shown + 1, #rows do
    if rows[i] then rows[i]:Hide() end
  end

  local contentHeight = math.max(1, shown * (ROW_H + ROW_GAP))
  if total > shown then
    local y = -(shown * (ROW_H + ROW_GAP))
    col.moreBtn:ClearAllPoints()
    col.moreBtn:SetPoint("TOPLEFT", col.list.child, "TOPLEFT", 0, y)
    col.moreBtn:SetPoint("TOPRIGHT", col.list.child, "TOPRIGHT", 0, y)
    col.moreBtn:SetLabel(string.format("加载更多（剩余 %d）", total - shown))
    col.moreBtn:Show()
    contentHeight = contentHeight + 32
  else
    col.moreBtn:Hide()
  end
  col.list:SetContentHeight(contentHeight)

  if total > shown then
    col.count:SetText(string.format("%d/%d 条", shown, total))
  else
    col.count:SetText(string.format("%d 条", total))
  end
  if total == 0 then
    local emptyText = "还没有收到公会订单。"
    if mine == "channel" or col._channel then emptyText = "还没有从交易、大脚、订单、说、喊听到订单。"
    elseif mine then emptyText = "还没有我发起的订单。" end
    col.empty:SetText(emptyText)
    col.empty:Show()
  else
    col.empty:Hide()
  end
end

refreshPanel = function()
  if not panel then return end
  local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
  if not db then return end
  local showExpired = db.ui.show_expired == true
  if hookAuctionHouse then hookAuctionHouse() end
  -- 左侧列表用 Tab 切换：同一时间只显示当前 Tab 的列表，右侧详情固定显示
  local activeTab = db.ui.orders_tab
  if activeTab ~= "guild" and activeTab ~= "channel" then activeTab = "mine" end
  renderList(panel.mineCol, WGA.EnchantListOrders("mine"), true, showExpired, activeTab == "mine")
  renderList(panel.guildCol, WGA.EnchantListOrders("guild"), false, showExpired, activeTab == "guild")
  if panel.channelCol then
    panel.channelCol._channel = true
    renderList(panel.channelCol, WGA.EnchantListOrders("channel"), "channel", showExpired, activeTab == "channel")
  end
  local testMode = db.settings and db.settings.test_mode == true
  local f = getFilter()
  panel.sub:SetText(string.format("进行中 %d 条%s%s",
    (WGA.EnchantActiveCount and WGA.EnchantActiveCount()) or 0,
    testMode and " · 测试模式（SAY）" or "",
    filterActive(f) and " · 已筛选" or ""))
  if panel.matBtn and WGA.EnchantMaterialSummary then
    local list = WGA.EnchantMaterialSummary()
    panel.matBtn:SetLabel(#list > 0 and string.format("材料清单(%d)", #list) or "材料清单")
  end
  panel.showExpired:SetChecked(showExpired)
  if panel.tabs then panel.tabs:SetSelected(activeTab) end
  panel.mineCol:Hide()
  panel.guildCol:Hide()
  if panel.channelCol then panel.channelCol:Hide() end
  if activeTab == "guild" then
    panel.guildCol:Show()
  elseif activeTab == "channel" and panel.channelCol then
    panel.channelCol:Show()
  else
    panel.mineCol:Show()
  end
  if renderOrderDetail then renderOrderDetail() end
end

--- 订单列表（Tab 内容区）：头条数在右上角，下面滚动列表
local function makeColumn(parent)
  local col = Widgets:Panel(parent)
  col.count = Widgets:Text(col, "small", "0 条", "muted")
  col.count:SetPoint("TOPRIGHT", -10, -6)

  col.list = Widgets:ScrollArea(col, 200, 200)
  col.list:SetPoint("TOPLEFT", 8, -24)
  col.list:SetPoint("BOTTOMRIGHT", -8, 8)

  col.empty = Widgets:Text(col.list, "small", "", "muted")
  col.empty:SetPoint("TOPLEFT", 10, -10)
  col.empty:SetPoint("RIGHT", col.list, "RIGHT", -10, 0)
  col.empty:SetJustifyH("LEFT")
  if col.empty.SetWordWrap then col.empty:SetWordWrap(true) end

  col.limit = PAGE_SIZE
  col.moreBtn = Widgets:Button(col.list.child, "加载更多", 120, 24)
  col.moreBtn:SetScript("OnClick", function()
    col.limit = (col.limit or PAGE_SIZE) + PAGE_SIZE
    refreshPanel()
  end)
  col.moreBtn:Hide()

  col.list._rows = {}
  return col
end

--- 把当前选中订单发到指定频道；失败时在聊天里说明原因
local function sendCurrentOrder(channelKey)
  local order = currentOrder()
  if not order then return end
  if type(WGA.EnchantSay) ~= "function" then
    print("|cffff6666WGA|r 发送失败：EnchantOrders 未加载")
    return
  end
  local ok, info, label = WGA.EnchantSay(order.id, channelKey)
  if ok then
    -- 客户端不保证回显自己发出的 SAY 文本，这里主动把完整正文打到聊天框
    local sent = WGA.EnchantOrderMessage and WGA.EnchantOrderMessage(order) or nil
    local human = sent and customPartOf(sent) or ""
    if human ~= "" then
      print(string.format("|cff33ff99WGA|r 已发到%s：%s", tostring(label or "频道"), human))
    else
      print("|cff33ff99WGA|r 已发送到" .. tostring(label or "频道"))
    end
  elseif info == "combat" then
    print("|cff33ff99WGA|r 战斗中：已排队，脱战后自动发送到" .. tostring(label or "频道"))
  elseif info == "cooldown" then
    print("|cff33ff99WGA|r 刚发送过，请稍后再点")
  elseif info == "too_long" then
    print("|cffff6666WGA|r 发送内容过长（最多 255 字符），请精简自定义内容后再发送")
  elseif info == "no_trade" then
    print("|cffff6666WGA|r 未加入交易频道，请先 /join 交易")
  elseif info == "no_dajiao" then
    print("|cffff6666WGA|r 未找到大脚频道，请先加入大脚世界频道")
  elseif info == "no_order" then
    print("|cffff6666WGA|r 还没加入订单频道，请先加入 WGA订单")
  elseif info == "no_guild" then
    print("|cffff6666WGA|r 你不在公会中，无法发送到公会频道")
  elseif info == "not_mine" then
    print("|cffff6666WGA|r 只有自己的订单可以发送")
  elseif info == "done" then
    print("|cff33ff99WGA|r 订单已完成，无需再发送")
  else
    print("|cffff6666WGA|r 发送失败：" .. tostring(info))
  end
end

--- 搜索状态提示（按钮下方小字；不再往聊天框刷）
local function setSearchHint(text, color)
  local d = panel and panel.detail
  if not d or not d.searchHint then return end
  d.searchHint:SetText(text or "")
  Theme:ApplyText(d.searchHint, color or "danger")
  if text and text ~= "" then d.searchHint:Show() else d.searchHint:Hide() end
end

--- 右侧订单详情面板（固定显示；选中列表行后即时刷新为该单详情）
--- 行内操作按钮统一放在这里，作用于当前选中的订单
local function makeDetail(parent)
  local d = Widgets:Panel(parent)
  d.head = Widgets:Text(d, "body", "订单详情", "text")
  d.head:SetPoint("TOPLEFT", 10, -8)
  d.scroll = Widgets:ScrollArea(d, 200, 200)
  d.scroll:SetPoint("TOPLEFT", 8, -30)
  d.scroll:SetPoint("BOTTOMRIGHT", -8, 42)
  d.lines = {}

  -- 发送内容编辑：用户只编辑前面给人看的部分，协议段由插件追加在结尾（位于发送按钮行上方）
  d.msgLabel = Widgets:Text(d, "small", "发送内容（回车或点别处生效；协议段由插件自动附加，不显示）", "muted")
  d.msgLabel:SetPoint("BOTTOMLEFT", 10, 94)
  d.msgBox = Widgets:Input(d, 260, 44)
  -- Input 的 SetPoint 会清空上一次锚点，这里直接操作纸面容器，让输入框左右都贴边
  local msgPaper = d.msgBox._paper or d.msgBox
  msgPaper:ClearAllPoints()
  msgPaper:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 8, 40)
  msgPaper:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -8, 40)
  if d.msgBox.SetMultiLine then d.msgBox:SetMultiLine(true) end
  if d.msgBox.SetMaxLetters then d.msgBox:SetMaxLetters(255) end
  if d.msgBox.SetJustifyH then d.msgBox:SetJustifyH("LEFT") end
  if d.msgBox.SetJustifyV then d.msgBox:SetJustifyV("TOP") end
  d.msgBox:SetScript("OnEnterPressed", function(self)
    if self.IsMultiLine and self:IsMultiLine() and IsShiftKeyDown and IsShiftKeyDown() then
      self:Insert("\n")
      return
    end
    self:ClearFocus()
    if commitMessageBox then commitMessageBox() end
  end)
  d.msgBox:SetScript("OnEditFocusLost", function()
    if commitMessageBox then commitMessageBox() end
  end)

  -- 发送频道：说 / 喊 / 公会 / 交易 / 大脚（颜色区分主次：公会为主色，交易/大脚次色，说/喊弱化）
  d.sendBtns = {}
  for _, def in ipairs({
    { key = "SAY", text = "说", width = 40, tone = "muted", tip = "发到本地说话频道（仅附近可见）" },
    { key = "YELL", text = "喊", width = 40, tone = "danger", tip = "发到本地喊话频道（范围更大）" },
    { key = "GUILD", text = "公会", width = 48, tone = "accent", contained = true, tip = "发到公会频道" },
    { key = "TRADE", text = "交易", width = 48, tone = "secondary", tip = "按频道名「交易」查找并发送（需已加入交易频道）" },
    { key = "DAJIAO", text = "大脚", width = 48, tone = "secondary", tip = "按频道名「大脚」查找并发送（需已加入大脚世界频道）" },
    { key = "ORDER", text = "订单", width = 48, tone = "secondary", tip = "发到自建频道 WGA订单。没加入时会先尝试加入。" },
  }) do
    local btn = Widgets:Button(d, def.text, def.width, 22)
    btn:SetTone(def.tone)
    if def.contained then btn:SetContained(true) end
    btn._tip = def.tip
    btn:SetScript("OnClick", function()
      sendCurrentOrder(def.key)
    end)
    addTip(btn)
    d.sendBtns[#d.sendBtns + 1] = btn
  end

  local done = Widgets:Button(d, "完成", 50, 22)
  done:SetTone("success")
  done:SetScript("OnClick", function()
    local order = currentOrder()
    if order then WGA.EnchantMarkDone(order.id) end
  end)
  d.doneBtn = done

  local del = Widgets:Button(d, "删除", 50, 22)
  del:SetTone("danger")
  del:SetPoint("TOPRIGHT", -8, -6)
  del:SetScript("OnClick", function()
    local order = currentOrder()
    if not order then return end
    Widgets:Confirm({
      title = "删除订单",
      message = string.format("确定删除订单 %s？只删本地记录，不会发送任何消息。", tostring(order.id)),
      confirmText = "删除",
      onConfirm = function()
        WGA.EnchantRemove(order.id)
      end,
    })
  end)
  d.delBtn = del

  local whisper = Widgets:Button(d, "密语", 42, 22)
  whisper:SetTone("muted")
  whisper:SetScript("OnClick", function()
    local order = currentOrder()
    if not order or not order.author or order.author == "" then return end
    local display = WGA.EnchantOrderDisplay(order)
    local label = order.kind == "item" and "WGA物品强化订单" or "WGA附魔订单"
    local text = string.format("%s %s：%s（%s）",
      label, tostring(order.id), tostring(display.name),
      order.mats and "自带材料" or "需材料")
    if SendChatMessage then
      SendChatMessage(text, "WHISPER", nil, tostring(order.author))
    end
  end)
  addTip(whisper)
  d.whisperBtn = whisper

  local copyBtn = Widgets:Button(d, "复制", 42, 22)
  copyBtn:SetScript("OnClick", function()
    local order = currentOrder()
    if not order then return end
    local text = WGA.EnchantOrderMessage and WGA.EnchantOrderMessage(order) or ""
    if text == "" then return end
    if ChatFrameUtil and ChatFrameUtil.OpenChat then
      ChatFrameUtil.OpenChat(text)
    elseif ChatFrame_OpenChat then
      ChatFrame_OpenChat(text)
    else
      print(text)
    end
  end)
  copyBtn._tip = "把订单原文放到聊天输入框，方便复制"
  addTip(copyBtn)
  d.copyBtn = copyBtn

  -- 发起交易：当前目标是玩家时可用；材料自动放入受限时在聊天里逐条说明
  local trade = Widgets:Button(d, "发起交易", 64, 22)
  trade:SetTone("accent")
  trade:SetContained(true)
  trade:SetScript("OnClick", function()
    local dd = panel and panel.detail
    if dd and dd.tradeBtn and dd.tradeBtn._blocked then
      print("|cff33ff99WGA|r " .. tostring(dd.tradeBtn._tip))
      return
    end
    if startTrade then startTrade() end
  end)
  addTip(trade)
  d.tradeBtn = trade

  -- 搜索：跟在「材料清单」标题右侧（随详情滚动），拍卖行打开后按当前订单材料生成 Auctionator 临时购物清单
  local search = Widgets:Button(d.scroll.child, "搜索", 48, 18)
  search:SetTone("warning")
  search:SetScript("OnClick", function()
    if search._blocked then
      if WGA.EnchantUiLog then WGA.EnchantUiLog("order-search", "blocked tip=" .. tostring(search._tip)) end
      return
    end
    local order = currentOrder()
    if not order then return end
    local entries = orderShopEntries(order)
    if WGA.EnchantUiLog then
      WGA.EnchantUiLog("order-search", string.format("click kind=%s entries=%d",
        tostring(order.kind), #entries))
    end
    if #entries == 0 or type(WGA.EnchantAuctionatorShopMaterials) ~= "function" then
      updateSearchButton(order)
      return
    end
    -- 参考 Auctionator 制作页搜索按钮：MultiSearchAdvanced 建临时清单并按数量搜索
    local ok, why = WGA.EnchantAuctionatorShopMaterials(entries)
    if ok then
      setSearchHint(nil)   -- 可用状态下不显示提示
    elseif why == "nosupport" then
      setSearchHint("未安装 Auctionator", "danger")
    elseif why == "empty" then
      setSearchHint("材料名称未知，无法搜索", "danger")
    elseif why == "notemp" then
      setSearchHint("该 Auctionator 版本不支持临时清单，请手动搜索", "danger")
    else
      setSearchHint("生成购物清单失败：" .. tostring(why), "danger")
    end
  end)
  addTip(search)
  d.searchBtn = search

  -- 搜索状态提示：按钮下方的红色小字（未开拍卖行/未装 Auctionator/无材料/可生成）
  d.searchHint = Widgets:Text(d.scroll.child, "small", "", "danger")
  d.searchHint:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -2)
  d.searchHint:SetWidth(170)
  d.searchHint:SetJustifyH("RIGHT")
  d.searchHint:Hide()

  -- 自带材料：勾选状态即协议里的材料标识，改完发送文本与详情同步（左对齐，位于材料清单标题上方）
  local matCheck = Widgets:Check(d.scroll.child, "自带材料")
  matCheck:SetWidth(90)
  matCheck:SetPoint("TOPLEFT", 2, 0)
  matCheck:SetOnClick(function(box)
    local order = currentOrder()
    if not order or not order.mine then
      if order then matCheck:SetChecked(order.mats and true or false) end
      return
    end
    order.mats = box and box:GetChecked() and true or false
    refreshPanel()
  end)
  d.matCheck = matCheck

  for _, btn in ipairs({ done, del, copy, whisper, trade, search }) do btn:Hide() end
  for _, btn in ipairs(d.sendBtns) do btn:Hide() end
  return d
end

--- 从编辑框文本里剥掉协议段，只返回用户自定义部分
customPartOf = function(text)
  local raw = tostring(text or "")
  local lower = string.lower(raw)
  local s = lower:find("wgae2 ", 1, true)
  local tokens = 6
  if not s then
    s = lower:find("wgae1 ", 1, true)
    tokens = 5
  end
  if not s then return (raw:match("^%s*(.-)%s*$") or "") end
  local before = raw:sub(1, s - 1)
  local rest = raw:sub(s)
  local pos, counted = 1, 0
  while counted < tokens do
    local _, b = rest:find("%S+", pos)
    if not b then break end
    counted = counted + 1
    pos = b + 1
  end
  return ((before .. " " .. rest:sub(pos)):match("^%s*(.-)%s*$") or "")
end

--- 把输入框内容保存到订单（协议段不可改坏：只取自定义部分；与默认文案相同则视为未修改）
commitMessageBox = function()
  local d = panel and panel.detail
  local order = currentOrder()
  if not d or not d.msgBox or not order or not order.mine then return end
  local custom = customPartOf(d.msgBox:GetText())
  local default = WGA.EnchantDefaultMessage and WGA.EnchantDefaultMessage(order) or ""
  order.message = (custom ~= "" and custom ~= default) and custom or nil
  renderMessageEditor(order)
end

--- 发送内容编辑区：只显示人话（协议段由插件自动重建，用户看不到）；聚焦时不回填
renderMessageEditor = function(order)
  local d = panel and panel.detail
  if not d or not d.msgBox then return end
  if not order or not order.mine then
    d.msgLabel:Hide()
    d.msgBox:Hide()
    return
  end
  d.msgLabel:Show()
  d.msgBox:Show()
  local focused = d.msgBox.HasFocus and d.msgBox:HasFocus()
  if not focused then
    local custom = type(order.message) == "string" and order.message or ""
    if custom == "" and WGA.EnchantDefaultMessage then
      custom = WGA.EnchantDefaultMessage(order) or ""
    end
    if (d.msgBox:GetText() or "") ~= custom then d.msgBox:SetText(custom) end
  end
end

--- 拍卖行是否已打开（现代客户端的 AuctionHouseFrame，兼容旧名 / Auctionator）
local AUCTION_FRAMES = { "AuctionHouseFrame", "AuctionFrame", "AuctionatorFrame" }
local function auctionHouseOpen()
  for _, name in ipairs(AUCTION_FRAMES) do
    local f = _G[name]
    if f and type(f.IsShown) == "function" and f:IsShown() then return true end
  end
  return false
end

--- 拍卖行开关时刷新详情（搜索按钮可用状态跟着变；Auctionator 晚加载也能补挂）
local auctionHooks = {}
local auctionEventFrame
hookAuctionHouse = function()
  for _, name in ipairs(AUCTION_FRAMES) do
    local f = _G[name]
    if not auctionHooks[name] and f and type(f.HookScript) == "function" then
      auctionHooks[name] = true
      f:HookScript("OnShow", function()
        if panel and panel:IsShown() then refreshPanel() end
      end)
      f:HookScript("OnHide", function()
        if panel and panel:IsShown() then refreshPanel() end
      end)
    end
  end
  -- 现代客户端用事件通知更可靠（帧名可能拿不到）
  if not auctionEventFrame and type(CreateFrame) == "function" then
    auctionEventFrame = CreateFrame("Frame")
    auctionEventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
    auctionEventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
    auctionEventFrame:SetScript("OnEvent", function()
      if panel and panel:IsShown() then refreshPanel() end
    end)
  end
end

--- 搜索按钮：装了 Auctionator + 有材料 + 拍卖行已打开时才可点
local function updateSearchButton(order)
  local d = panel and panel.detail
  if not d or not d.searchBtn then return end
  if not order then
    if d.searchHint then d.searchHint:Hide() end
    return
  end
  local entries = orderShopEntries(order)
  local hasApi = (type(WGA.EnchantAuctionatorShoppingAvailable) == "function")
    and WGA.EnchantAuctionatorShoppingAvailable() or false
  if not hasApi then
    setBlocked(d.searchBtn, false, "未安装 Auctionator，无法生成购物清单")
    setSearchHint("未安装 Auctionator", "danger")
  elseif #entries == 0 then
    setBlocked(d.searchBtn, false, "该订单没有可购买的材料或成品，无法生成购物清单")
    setSearchHint("该订单没有可购买的材料或成品", "danger")
  elseif not auctionHouseOpen() then
    setBlocked(d.searchBtn, false, "打开拍卖行")
    setSearchHint("未打开拍卖行", "danger")
  else
    setBlocked(d.searchBtn, true, string.format("生成 Auctionator 临时购物清单（%d 项，物品强化含成品）", #entries))
    setSearchHint(nil)   -- 按钮可用时下方留空，只在有问题时提示
  end
end

-- ---------------------------------------------------------------- 发起交易

local tradeHintOrderId   -- 正在交易的订单（材料行高亮）
local tradeHintIds       -- { [itemId] = count }
local tradeWatcher

--- 交易目标状态：目标必须是玩家、不在队伍里、非战斗、活着
local function tradeReady()
  if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then
    return false, "战斗中无法发起交易"
  end
  if type(UnitExists) ~= "function" or not UnitExists("target") then
    return false, "请先选中一个玩家作为交易目标"
  end
  if type(UnitIsPlayer) == "function" and not UnitIsPlayer("target") then
    return false, "交易目标必须是玩家"
  end
  if type(UnitInParty) == "function" and UnitInParty("target") then
    return false, "目标在你的队伍里，暂不支持发起交易"
  end
  if type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("target") then
    return false, "目标已死亡，无法交易"
  end
  return true, "向目标发起交易，并按材料清单提示放入材料"
end

--- 订单材料需求（去重前先按条目保留数量）
local function tradeNeeds(order)
  local out = {}
  local display = WGA.EnchantOrderDisplay(order)
  local recipe = display and display.recipe
  if type(recipe) ~= "table" or type(recipe.mats) ~= "table" then return out end
  for _, mat in ipairs(recipe.mats) do
    local id, count = tonumber(mat[1]), tonumber(mat[2]) or 1
    if id and count > 0 then out[#out + 1] = { id = id, count = count } end
  end
  return out
end

local function tradeNeedsText(needs)
  local parts = {}
  for _, need in ipairs(needs) do
    local name = (WGA.EnchantItemName and WGA.EnchantItemName(need.id)) or ("物品 #" .. tostring(need.id))
    parts[#parts + 1] = string.format("%s ×%d", name, need.count)
  end
  return table.concat(parts, "、")
end

--- 订单部位 → 装备栏位号（1 头 / 5 胸 / 15 背 / 16 主手 / 17 副手 …）
local EQUIP_SLOTS = {
  HEAD = 1, NECK = 2, SHOULDER = 3, SHIRT = 4, CHEST = 5,
  WAIST = 6, LEGS = 7, FEET = 8, WRIST = 9, HANDS = 10,
  FINGER1 = 11, FINGER2 = 12, TRINKET1 = 13, TRINKET2 = 14,
  BACK = 15, MAINHAND = 16, OFFHAND = 17, SHIELD = 17,
  HOLDABLE = 17, RELIC = 18, TABARD = 19,
}

--- 「不会被交易」格（对方附魔完会还回来）：优先找具名按钮，退化为第 7 格索引
local function findNoTradeButton()
  local names = { "TradeFrameGiveTradeButton", "TradeFrameWillNotBeTradedButton", "TradeFrameTradeButton7" }
  for _, name in ipairs(names) do
    local w = _G and _G[name]
    if type(w) == "table" and type(w.Click) == "function" then return w, name end
  end
  return nil, nil
end

--- 普通交易格是 1..6；「不会被交易」格是本客户端交易框的最后一格
local function noTradeSlotIndex()
  return (tonumber(TRADE_SLOT_COUNT) or 6) + 1
end

--- 某格是否真的有物品（链接 / 物品信息两种 API 都试）
local function tradeSlotHasItem(index)
  if type(GetTradePlayerItemLink) == "function" then
    local ok, link = pcall(GetTradePlayerItemLink, index)
    if ok and type(link) == "string" and link ~= "" then return true end
  end
  if type(GetTradePlayerItemInfo) == "function" then
    local ok, _, count = pcall(GetTradePlayerItemInfo, index)
    if ok and count then return true end
  end
  return false
end

--- 把自己身上该订单部位的装备放进「不会被交易」格（逐格核实，失败如实提示）
--- 返回 放入件数(0/1), 带颜色的提示文本（没有装备 / 已绑定 / 成功）
local function tryTradeEquipment(order)
  local invSlot = EQUIP_SLOTS[tostring(order and order.slot or "")]
  if not invSlot or type(GetInventoryItemLink) ~= "function" or type(PickupInventoryItem) ~= "function" then
    return 0, nil
  end
  local link = GetInventoryItemLink("player", invSlot)
  if type(link) ~= "string" or link == "" then
    if WGA.EnchantUiLog then
      WGA.EnchantUiLog("trade-equip", string.format("slot=%s inv=%d result=empty", tostring(order.slot), invSlot))
    end
    return 0, string.format("|cffffcc33WGA|r 该部位（%s）没有装备，未放入装备",
      slotLabel(order and order.slot))
  end
  local itemName = tostring(link:match("%[(.-)%]") or link)
  local specialIndex = noTradeSlotIndex()
  local widget, widgetName = findNoTradeButton()
  local function finish(result, text)
    if WGA.EnchantUiLog then
      WGA.EnchantUiLog("trade-equip", string.format("slot=%s inv=%d noTrade=%s result=%s",
        tostring(order.slot), invSlot, widgetName or ("index" .. tostring(specialIndex)), result))
    end
    return text
  end
  local function cursorHolding()
    if type(GetCursorInfo) ~= "function" then return nil end
    local ok, kind = pcall(GetCursorInfo)
    if not ok then return nil end
    return kind ~= nil and kind ~= ""
  end
  local okPick = pcall(PickupInventoryItem, invSlot)
  if not okPick or cursorHolding() == false then
    if type(ClearCursor) == "function" then pcall(ClearCursor) end
    return 0, finish("pickup_failed",
      string.format("|cffff6666WGA|r 该装备已绑定，无法交易，请手动处理：%s", itemName))
  end
  if widget then
    pcall(widget.Click, widget)
  elseif type(ClickTradeButton) == "function" then
    pcall(ClickTradeButton, specialIndex)
  end
  -- 逐格核实：该格有物品，或光标里的物品已被放下
  local verified = tradeSlotHasItem(specialIndex) or cursorHolding() == false
  if verified then
    return 1, finish("ok", string.format("|cff33ff99WGA|r 已把装备放进「不会被交易」格：%s", itemName))
  end
  if type(ClearCursor) == "function" then pcall(ClearCursor) end
  return 0, finish("place_failed",
    string.format("|cffff6666WGA|r 装备放不进「不会被交易」格（可能已绑定），请手动拖入：%s", itemName))
end

--- 尝试把背包里的材料放进普通交易格（1–6）；返回 放入种数, 是否被客户端限制/放不下
local function tryFillTrade(needs)
  local counts, locations = bagScan()
  local parts, total = {}, 0
  for _, value in pairs(counts) do total = total + (tonumber(value) or 0) end
  for _, need in ipairs(needs) do
    parts[#parts + 1] = string.format("%d:%d/%d", need.id, counts[need.id] or 0, need.count)
  end
  local function logScan(extra)
    if WGA.EnchantUiLog then
      WGA.EnchantUiLog("trade-scan", string.format("items=%d need/have(cap)=%s %s",
        total, table.concat(parts, " "), extra or ""))
    end
  end

  if type(ClickTradeButton) ~= "function" then
    logScan("reason=no_ClickTradeButton")
    return 0, true
  end
  local hasPickup = (C_Container and type(C_Container.PickupContainerItem) == "function")
    or type(PickupContainerItem) == "function"
  if not hasPickup then
    logScan("reason=no_PickupContainerItem")
    return 0, true
  end
  -- 材料只放普通交易格 1–6；最后一格留给「不会被交易」的装备
  local maxSlots = math.min(tonumber(TRADE_SLOT_COUNT) or 6, 6)
  local tradeSlot, placed, blocked = 1, 0, false
  for _, need in ipairs(needs) do
    local remain = need.count
    for _, loc in ipairs(locations[need.id] or {}) do
      if remain <= 0 or blocked then break end
      if tradeSlot > maxSlots then
        blocked = true
        break
      end
      if not pickupContainerItem(loc.bag, loc.slot) then
        blocked = true
      else
        local okPlace = pcall(ClickTradeButton, tradeSlot)
        local link
        if type(GetTradePlayerItemLink) == "function" then
          local okLink, value = pcall(GetTradePlayerItemLink, tradeSlot)
          if okLink then link = value end
        end
        if okPlace and link then
          placed = placed + 1
          tradeSlot = tradeSlot + 1
          remain = remain - (loc.count or 1)
        else
          blocked = true
        end
      end
      if blocked and type(ClearCursor) == "function" then pcall(ClearCursor) end
    end
  end
  logScan(string.format("placed=%d blocked=%s", placed, tostring(blocked)))
  return placed, blocked
end

--- 交易窗口打开后先放装备、再放材料，并如实说明哪些需要手动处理
local function onTradeOpened()
  local db = WGA.EnchantGetDB and WGA.EnchantGetDB() or nil
  local order = db and db.orders and tradeHintOrderId and db.orders[tradeHintOrderId] or nil
  if not order then return end
  local _, equipNote = tryTradeEquipment(order)
  if equipNote then print(equipNote) end
  local needs = tradeNeeds(order)
  if #needs == 0 then
    print("|cff33ff99WGA|r 交易已打开；该订单没有材料清单，请手动放置")
    return
  end
  local placed, blocked = tryFillTrade(needs)
  if placed > 0 then
    print(string.format("|cff33ff99WGA|r 已自动放入 %d 种材料；请核对交易栏清单：%s",
      placed, tradeNeedsText(needs)))
  elseif blocked then
    print("|cffff6666WGA|r 客户端限制无法自动放入交易栏，请手动放入：" .. tradeNeedsText(needs))
  else
    print("|cffff6666WGA|r 背包里没找到订单材料，请手动放入：" .. tradeNeedsText(needs))
  end
end

local function ensureTradeWatcher()
  if tradeWatcher or type(CreateFrame) ~= "function" then return end
  tradeWatcher = CreateFrame("Frame")
  tradeWatcher:RegisterEvent("TRADE_SHOW")
  tradeWatcher:RegisterEvent("TRADE_CLOSED")
  tradeWatcher:SetScript("OnEvent", function(_, event)
    if event == "TRADE_SHOW" then
      onTradeOpened()
    else
      tradeHintOrderId, tradeHintIds = nil, nil
    end
    if panel and panel:IsShown() then refreshPanel() end
  end)
end

--- 私聊目标名候选：无限服没有服务器/规则集概念，UnitFullName 的两段都是姓名
--- 顺序：两段直接相连（如「后山人」）→ 空格分隔（「后山 人」）→ 只有第一段
--- @return table 候选名字列表（按尝试顺序）
local function whisperTargetNames()
  local first, second
  if type(UnitFullName) == "function" then
    local ok, familyName, givenName = pcall(UnitFullName, "target")
    if ok then
      first, second = familyName, givenName
    end
  end
  if type(first) ~= "string" or first == "" then
    first = nil
    if type(UnitName) == "function" then
      local ok, simple = pcall(UnitName, "target")
      if ok and type(simple) == "string" and simple ~= "" then first = simple end
    end
  end
  if not first then return {} end
  local names = {}
  if type(second) == "string" and second ~= "" then
    names[#names + 1] = first .. second
    names[#names + 1] = first .. " " .. second
  end
  names[#names + 1] = first
  return names
end

startTrade = function()
  local order = currentOrder()
  if not order then return end
  local ready, tip = tradeReady()
  if not ready then
    print("|cff33ff99WGA|r " .. tostring(tip))
    return
  end
  if type(InitiateTrade) ~= "function" then
    print("|cffff6666WGA|r 客户端不支持自动发起交易，请右键目标选择「交易」")
    return
  end
  tradeHintOrderId, tradeHintIds = order.id, {}
  for _, need in ipairs(tradeNeeds(order)) do tradeHintIds[need.id] = need.count end
  ensureTradeWatcher()
  local ok, err = pcall(InitiateTrade, "target")
  if not ok then
    tradeHintOrderId, tradeHintIds = nil, nil
    print("|cffff6666WGA|r 发起交易失败：" .. tostring(err))
    return
  end
  print("|cff33ff99WGA|r 已向目标发起交易，等待对方确认…")
  -- 同时私聊对方这单的发送文本（人话 + 末尾协议）；失败/不在线必须说出来
  local text = WGA.EnchantOrderMessage and WGA.EnchantOrderMessage(order) or nil
  local targetNames = whisperTargetNames()
  local targetName = targetNames[1] or ""
  local function whisperFail(reason, tried)
    if WGA.EnchantUiLog then
      WGA.EnchantUiLog("trade-whisper", string.format("fail tried=%s reason=%s",
        tried and table.concat(tried, ",") or targetName, tostring(reason)))
    end
    print("|cffff6666WGA|r 私聊未发送：" .. tostring(reason))
  end
  if not text then
    whisperFail("订单文本过长（最多 255 字符）")
  elseif type(SendChatMessage) ~= "function" then
    whisperFail("客户端不支持私聊")
  elseif #targetNames == 0 then
    whisperFail("读不到交易目标的名字")
  elseif type(UnitIsConnected) == "function" and not UnitIsConnected("target") then
    whisperFail(targetName .. " 不在线")
  else
    -- 依次尝试（跨服先带服务器）；把实际使用的名字写进 ui_log
    local tried, lastErr = {}, nil
    local used
    for _, candidate in ipairs(targetNames) do
      tried[#tried + 1] = candidate
      local okWhisper, whisperErr = pcall(SendChatMessage, text, "WHISPER", nil, candidate)
      if okWhisper then
        used = candidate
        break
      end
      lastErr = whisperErr
    end
    if used then
      if WGA.EnchantUiLog then
        WGA.EnchantUiLog("trade-whisper", "ok target=" .. used .. " len=" .. #text)
      end
      print(string.format("|cff33ff99WGA|r 已私聊 %s：订单文本", used))
    else
      whisperFail(string.format("按名字「%s」发送失败：%s", table.concat(tried, "、"), tostring(lastErr)), tried)
    end
  end
  refreshPanel()
end

--- 交易按钮状态：可用时主色实心，不可用时灰色描边（可悬停看原因）
local function updateTradeButton(order)
  local d = panel and panel.detail
  if not d or not d.tradeBtn then return end
  local ready, tip = tradeReady()
  d.tradeBtn._tip = tip
  d.tradeBtn._blocked = not ready
  d.tradeBtn:Enable()
  if ready then
    d.tradeBtn:SetContained(true)
    d.tradeBtn:SetTone("accent")
    d.tradeBtn:SetAlpha(1)
  else
    d.tradeBtn:SetContained(false)
    d.tradeBtn:SetTone("muted")
    d.tradeBtn:SetAlpha(0.45)
  end
end

--- 材料清单的「自带材料」勾选框（只对本人订单可改）
local function renderMaterialCheck(order)
  local d = panel and panel.detail
  if not d or not d.matCheck then return end
  if not order or not order.mine then
    d.matCheck:Hide()
    return
  end
  d.matCheck:Show()
  d.matCheck:SetChecked(order.mats and true or false)
end

--- 详情区按钮：按当前选中订单显示（左：说/喊/公会/交易/大脚；右：密语；搜索在材料清单栏，删除在右上角）
local function updateDetailActions()
  local d = panel and panel.detail
  if not d then return end
  for _, btn in ipairs(d.sendBtns) do btn:Hide() end
  d.doneBtn:Hide()
  d.delBtn:Hide()
  d.whisperBtn:Hide()
  if d.copyBtn then d.copyBtn:Hide() end
  d.searchBtn:Hide()
  if d.searchHint then d.searchHint:Hide() end
  d.tradeBtn:Hide()
  local order = currentOrder()
  if order then
    d.delBtn:Show()
    if d.copyBtn then d.copyBtn:Show() end
    d.tradeBtn:Show()
    updateTradeButton(order)
    d.searchBtn:Show()
    updateSearchButton(order)
    if not order.mine then
      d.doneBtn:Show()
      local canWhisper = (WGA.EnchantCanWhisper and WGA.EnchantCanWhisper(order.author)) and true or false
      if canWhisper then
        d.whisperBtn:Show()
        d.whisperBtn._tip = "密语 " .. tostring(order.author) .. "（本服在线）"
      end
    elseif order.status ~= "expired" and order.status ~= "done" then
      for _, btn in ipairs(d.sendBtns) do btn:Show() end
    end
  end

  local x = 8
  for _, btn in ipairs(d.sendBtns) do
    if btn:IsShown() then
      btn:ClearAllPoints()
      btn:SetPoint("BOTTOMLEFT", x, 10)
      x = x + (btn:GetWidth() or 48) + 4
    end
  end
  for _, btn in ipairs({ d.doneBtn }) do
    if btn:IsShown() then
      btn:ClearAllPoints()
      btn:SetPoint("BOTTOMLEFT", x, 10)
      x = x + (btn:GetWidth() or 50) + 6
    end
  end
  local r = 8
  for _, btn in ipairs({ d.tradeBtn, d.whisperBtn, d.copyBtn }) do
    if btn:IsShown() then
      btn:ClearAllPoints()
      btn:SetPoint("BOTTOMRIGHT", -r, 10)
      r = r + (btn:GetWidth() or 42) + 6
    end
  end
end

local function detailAdd(list, text, color, wrap)
  list[#list + 1] = { text = tostring(text or ""), color = color or "text", wrap = wrap == true }
end

--- 发送状态：自己的订单显示最近一次发送的频道与时间；收到的公会订单只能是对方发送后才收到
local function broadcastState(order)
  if not order.mine then
    return string.format("对方已广播（本机 %s 收到）", fmtAgo(order.received_at)), "success"
  end
  if order.last_result == "combat" then
    return string.format("战斗中排队：脱战后自动发送到%s", order.last_channel or "公会频道"), "warning"
  end
  local last = tonumber(order.last_send_at) or tonumber(order.last_broadcast_at) or 0
  if last > 0 then
    return string.format("最近发送：%s · %s", order.last_channel or "未知频道", fmtAgo(last)), "success"
  end
  if order.status == "failed" then
    return "发送失败，消息未发出", "danger"
  end
  return "未发送（草稿）", "warning"
end

renderOrderDetail = function()
  local d = panel and panel.detail
  if not d then return end
  local child = d.scroll.child
  local order = currentOrder()
  local lines = {}
  local matHeadIndex
  local mine = order and order.mine and true or false
  -- 编辑区在底部按钮行上方（仅本人订单），内容区相应让出底部空间
  d.scroll:ClearAllPoints()
  d.scroll:SetPoint("TOPLEFT", 8, -30)
  d.scroll:SetPoint("BOTTOMRIGHT", -8, mine and 112 or 42)
  if not order then
    detailAdd(lines, "未选择订单", "accent")
    detailAdd(lines, "在左侧列表里点任意一条订单，这里显示这一单的订单内容、材料清单、发起人留言与广播状态。", "muted", true)
  else
    local display = WGA.EnchantOrderDisplay(order)
    local kindLabel = order.kind == "item" and "物品强化" or "附魔"
    detailAdd(lines, display.name or ("订单 " .. tostring(order.id)), "accent", true)
    detailAdd(lines, string.format("%s · 部位：%s", kindLabel, slotLabel(order.slot)), "muted")
    detailAdd(lines, "状态：" .. statusOf(order), "text")
    detailAdd(lines, "发起人：" .. (order.mine and "自己" or tostring(order.author or "?")), "text")
    detailAdd(lines, "来源频道：" .. ((WGA.EnchantOrderSourceText and WGA.EnchantOrderSourceText(order)) or "公会"), "muted")
    detailAdd(lines, "时间：" .. fmtAgo(order.mine and order.created_at or order.received_at), "muted")
    detailAdd(lines, "自带材料：" .. (order.mats and "是（发布者自带）" or "否（需要制作者提供）"),
      order.mats and "text" or "warning", true)
    local bcastText, bcastColor = broadcastState(order)
    detailAdd(lines, "广播：" .. bcastText, bcastColor, true)
    if order.test then detailAdd(lines, "测试订单：由测试模式生成，仅用于本地验证", "warning", true) end

    detailAdd(lines, "效果说明", "accent")
    local effect = WGA.EnchantEffectText and WGA.EnchantEffectText(display, order.slot, order.kind) or nil
    if effect and effect ~= "" then
      -- 按原文换行逐行展示，长句靠自动换行，不截断；绿色沿用 Theme 的 success
      for piece in tostring(effect):gmatch("[^\r\n]+") do
        detailAdd(lines, piece, "success", true)
      end
    else
      detailAdd(lines, "  无说明数据", "disabled", true)
    end

    if mine then
      -- 预留两行给「自带材料」勾选框（放在材料清单标题上方，左对齐）
      detailAdd(lines, " ", "text")
      detailAdd(lines, " ", "text")
    end
    detailAdd(lines, "材料清单", "accent")
    matHeadIndex = #lines
    -- 材料清单标题下留一行给「搜索状态提示」小字，避免压住第一条材料
    detailAdd(lines, " ", "text")
    local recipe = display.recipe
    local product = orderProductEntry(order)
    local function rowPrice(id)
      local unit
      if type(WGA.EnchantGetPrice) == "function" then
        local ok, price = pcall(WGA.EnchantGetPrice, id)
        unit = ok and tonumber(price) or nil
      end
      if unit and unit > 0 then
        return ((WGA.EnchantFormatMoneyIcon and WGA.EnchantFormatMoneyIcon(unit, 12)) or tostring(unit))
          .. priceAgeSuffix(id)
      elseif type(WGA.EnchantMatBound) == "function" and WGA.EnchantMatBound(id) then
        return "绑定 · 不可交易"
      end
      return "无报价"
    end
    local hasMats = type(recipe) == "table" and type(recipe.mats) == "table" and #recipe.mats > 0
    if product then
      -- 物品强化成品：拍卖行可直接买，价格与材料一起计入合计
      local name = (WGA.EnchantItemName and WGA.EnchantItemName(product.id))
        or (type(display.name) == "string" and display.name ~= "" and display.name)
        or ("物品 #" .. tostring(product.id))
      detailAdd(lines, string.format("  成品 %s ×%d · %s", tostring(name), product.count, rowPrice(product.id)),
        "success", true)
    end
    if hasMats then
      for _, mat in ipairs(recipe.mats) do
        local id, count = tonumber(mat[1]), tonumber(mat[2]) or 1
        local name = (WGA.EnchantItemName and WGA.EnchantItemName(id)) or ("物品 #" .. tostring(id))
        local pending = tradeHintOrderId == order.id and tradeHintIds and tradeHintIds[id]
        detailAdd(lines, string.format("  材料 %s ×%d · %s%s", name, count, rowPrice(id),
          pending and "（待放入）" or ""), pending and "warning" or "muted", true)
      end
      detailAdd(lines, "  价格为 Auctionator 历史扫描最低价；购物页显示当前挂单，二者可能不同", "disabled", true)
    elseif product then
      detailAdd(lines, "  该单只需成品，可直接在拍卖行购买，无需材料", "disabled", true)
    else
      detailAdd(lines, "  无材料数据", "disabled", true)
    end

    detailAdd(lines, "说话内容（发起人前后留言）", "accent")
    local notes = type(order.note) == "table" and order.note or {}
    if #notes == 0 then
      detailAdd(lines, "  未捕获到发起人留言（只收录发起前后各几句公会发言）", "disabled", true)
    else
      local base = tonumber(order.created_at) or tonumber(order.received_at) or 0
      for _, note in ipairs(notes) do
        local t = tonumber(note.t) or 0
        local when = (WGA.FormatTime and WGA.FormatTime("%H:%M", t)) or "—"
        local phase = (base > 0 and t <= base) and "前" or "后"
        detailAdd(lines, string.format("  %s · %s  %s", phase, when, noteDisplayText(note.text)), "muted", true)
      end
      if order.note_truncated then detailAdd(lines, "  （部分留言已截断）", "disabled", true) end
    end

    detailAdd(lines, "订单 ID：" .. tostring(order.id), "disabled", true)
  end

  local y = 0
  local width = d:GetWidth() or 260
  local charsPerLine = math.max(8, math.floor((width - 24) / 11))
  local matHeadY
  for i, line in ipairs(lines) do
    if i == matHeadIndex then matHeadY = y end
    local fs = d.lines[i]
    if not fs then
      fs = Widgets:Text(child, line.color == "muted" and "small" or "body", "", line.color or "text")
      fs:SetJustifyH("LEFT")
      fs:SetJustifyV("TOP")
      if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
      d.lines[i] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", child, "TOPLEFT", 2, y)
    fs:SetPoint("TOPRIGHT", child, "TOPRIGHT", -2, y)
    fs:SetText(line.text)
    if fs.SetWordWrap then fs:SetWordWrap(line.wrap == true) end
    Theme:ApplyText(fs, line.color or "text")
    local h = 15
    if line.wrap then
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
      h = measured + 3
    end
    fs:SetHeight(h - 1)
    fs:Show()
    y = y - h
  end
  for i = #lines + 1, #d.lines do d.lines[i]:Hide() end
  if d.searchBtn then
    if matHeadY then
      d.searchBtn:ClearAllPoints()
      d.searchBtn:SetPoint("TOPRIGHT", child, "TOPRIGHT", -2, matHeadY + 2)
    end
  end
  if d.matCheck and matHeadY and mine then
    d.matCheck:ClearAllPoints()
    d.matCheck:SetPoint("TOPLEFT", 2, matHeadY + 29)
  end
  d.scroll:SetContentHeight(math.max(1, -y + 6))
  renderMaterialCheck(order)
  renderMessageEditor(order)
  updateDetailActions()
end

--- 自适应布局：左侧 = Tab 切换的订单列表，右侧 = 固定详情栏（始终显示）
layoutOrders = function()
  if not panel then return end
  local p = panel
  local w = p:GetWidth() or 0
  local h = p:GetHeight() or 0
  local listTop = 122          -- Tab 条（-78，高 40）下方的列表起点
  local detailTop = 78         -- 详情栏顶部与 Tab 条对齐
  local listH = math.max(120, h - listTop - 8)
  local detailH = math.max(120, h - detailTop - 8)
  -- 列表再收一档（仍能放下图标 + 名字 + 价格），余量全部给右侧详情
  local listW = math.min(360, math.max(260, math.floor(w * 0.4)))
  local detailW = math.max(320, w - 16 - listW - 8)

  if p.tabs then
    p.tabs:ClearAllPoints()
    p.tabs:SetPoint("TOPLEFT", 12, -detailTop)
  end
  p.detail:ClearAllPoints()
  p.detail:SetPoint("TOPRIGHT", -8, -detailTop)
  p.detail:SetWidth(detailW)
  p.detail:SetHeight(detailH)
  p.detail:Show()

  for _, col in ipairs({ p.mineCol, p.guildCol, p.channelCol }) do
    col:ClearAllPoints()
    col:SetPoint("TOPLEFT", 8, -listTop)
    col:SetWidth(listW)
    col:SetHeight(listH)
  end
  renderOrderDetail()
end

local matPopup
local renderMaterials
local refreshPrices

local function priceReason(code)
  local map = {
    nosupport = "客户端不支持拍卖行查询",
    combat = "战斗中无法查询拍卖行，请脱战后重试",
    instance = "副本内无法查询拍卖行",
    ah_closed = "请先打开拍卖行再刷新价格",
    empty = "没有需要询价的材料",
    busy = "正在查询中，请稍候",
    db = "存档未就绪",
  }
  return map[code] or ("查询失败：" .. tostring(code))
end

local function ensureMatPopup()
  if matPopup then return matPopup end
  if not Widgets or not Theme then return nil end
  local f = Widgets:Panel(UIParent)
  f:SetFrameStrata("DIALOG")
  f:SetSize(400, 420)
  f:SetPoint("CENTER")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:Hide()

  local title = Widgets:Text(f, "heading", "材料汇总", "text")
  title:SetPoint("TOPLEFT", 12, -10)
  f.sub = Widgets:Text(f, "small", "", "muted")
  f.sub:SetPoint("TOPLEFT", 12, -32)
  f.sub:SetPoint("RIGHT", f, "RIGHT", -40, -32)
  f.sub:SetJustifyH("LEFT")

  local close = Widgets:CloseButton(f, 24)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() f:Hide() end)

  f.scroll = Widgets:ScrollArea(f, 376, 300)
  f.scroll:SetPoint("TOPLEFT", 10, -54)
  f.scroll:SetPoint("BOTTOMRIGHT", -10, 52)

  f.text = Widgets:Text(f.scroll.child, "small", "", "text")
  f.text:SetPoint("TOPLEFT", 4, -4)
  f.text:SetPoint("TOPRIGHT", -4, -4)
  f.text:SetJustifyH("LEFT")
  if f.text.SetWordWrap then f.text:SetWordWrap(true) end

  local refresh = Widgets:Button(f, "刷新价格", 92, 26)
  refresh:SetContained(true)
  refresh:SetPoint("BOTTOMLEFT", 10, 10)
  refresh:SetScript("OnClick", function() if refreshPrices then refreshPrices() end end)
  f.refreshBtn = refresh

  local shop = Widgets:Button(f, "加入 Auctionator 清单", 150, 26)
  shop:SetContained(true)
  shop:SetPoint("LEFT", refresh, "RIGHT", 6, 0)
  shop:SetScript("OnClick", function()
    local list = WGA.EnchantMaterialSummary()
    local ids = {}
    for _, row in ipairs(list) do ids[#ids + 1] = row.id end
    if #ids == 0 then
      print("|cff33ff99WGA|r 暂无材料可加入")
      return
    end
    local ok, why = WGA.EnchantAddToAuctionatorShoppingList("WGA 附魔材料", ids)
    if ok then
      print(string.format("|cff33ff99WGA|r 已加入 Auctionator 购物清单（%d 种材料）", #ids))
    else
      print("|cffff6666WGA|r 无法加入 Auctionator 清单：" .. tostring(why))
    end
  end)
  f.shopBtn = shop
  if not WGA.EnchantAuctionatorShoppingAvailable() then shop:Hide() end

  matPopup = f
  return f
end

renderMaterials = function()
  local f = matPopup
  if not f then return end
  local list, orders = WGA.EnchantMaterialSummary()
  if #list == 0 then
    f.sub:SetText("暂无进行中的订单材料")
    f.text:SetText("生成草稿订单后，这里会合并附魔所需材料。")
    f.scroll:SetContentHeight(48)
    return
  end

  local lines, total, unknown, kinds = WGA.EnchantMaterialPriceLines()
  local totalText = type(WGA.EnchantFormatMoneyIcon) == "function"
    and WGA.EnchantFormatMoneyIcon(total) or WGA.EnchantFormatMoney(total)
  f.sub:SetText(string.format("%d 单 · %d 种 · 合计 %s%s",
    orders, kinds, totalText,
    unknown > 0 and string.format(" · %d 种未知", unknown) or ""))

  local out = {}
  for _, line in ipairs(lines) do out[#out + 1] = line.display or line.text end
  out[#out + 1] = ""
  out[#out + 1] = "来源：Auctionator 缓存价 / 当前拍卖行扫价 / 未知（逐行标注）"
  out[#out + 1] = "缓存 30 分钟；点「刷新价格」重新询价"
  f.text:SetText(table.concat(out, "\n"))
  f.scroll:SetContentHeight(math.max(40, #out * 16 + 12))

  if f.shopBtn then
    if WGA.EnchantAuctionatorShoppingAvailable() then f.shopBtn:Show() else f.shopBtn:Hide() end
  end
  if f.refreshBtn then
    if WGA.EnchantIsPriceScanning() then
      f.refreshBtn:SetAlpha(0.5)
      if f.refreshBtn.Disable then f.refreshBtn:Disable() end
    else
      f.refreshBtn:SetAlpha(1)
      if f.refreshBtn.Enable then f.refreshBtn:Enable() end
    end
  end
end

refreshPrices = function()
  local f = matPopup
  if not f then return end
  local list = WGA.EnchantMaterialSummary()
  local ids = {}
  for _, row in ipairs(list) do ids[#ids + 1] = row.id end
  if #ids == 0 then
    f.sub:SetText("暂无材料需要询价")
    return
  end

  f._priceFinished = false
  local function finish(_, reason, failed)
    if f._priceFinished then return end
    f._priceFinished = true
    renderMaterials()
    if reason ~= "done" and reason ~= "auctionator" then
      f.sub:SetText("价格刷新受限：" .. priceReason(reason))
      print("|cffff6666WGA|r 价格刷新受限：" .. priceReason(reason))
      if f.refreshBtn then
        f.refreshBtn:SetAlpha(1)
        if f.refreshBtn.Enable then f.refreshBtn:Enable() end
      end
    elseif failed and failed > 0 then
      f.sub:SetText(string.format("已更新，%d 种未取到价格", failed))
    end
  end

  local ok, reason = WGA.EnchantRefreshPrices(ids, function(i, n, nm)
    if f.sub then
      f.sub:SetText(string.format("正在扫拍卖行 %d/%d：%s…", i, n, tostring(nm or "")))
    end
  end, finish)

  if not ok then
    finish(nil, reason or "error", 0)
    return
  end
  if WGA.EnchantIsPriceScanning() then
    f.sub:SetText("正在查询价格…")
    if f.refreshBtn then
      f.refreshBtn:SetAlpha(0.5)
      if f.refreshBtn.Disable then f.refreshBtn:Disable() end
    end
  end
end

--- 打开材料汇总（合并「我发起的」进行中订单的附魔材料，带价格）
local function openMaterials()
  local f = ensureMatPopup()
  if not f then return end
  renderMaterials()
  f:Show()
end

function WGA.MountEnchantOrdersPanel(parent)
  if panel then return panel end
  if not Widgets or not Theme then return nil end

  local p = Widgets:Panel(parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()

  local title = Widgets:Text(p, "heading", "附魔订单", "text")
  title:SetPoint("TOPLEFT", 12, -10)
  p.title = title

  p.sub = Widgets:Text(p, "small", "", "muted")
  p.sub:SetPoint("LEFT", title, "RIGHT", 10, 0)

  local function setFilter(key, value)
    local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
    if not db then return end
    db.ui.filter = getFilter()
    db.ui.filter[key] = value
    refreshPanel()
  end

  local matBtn = Widgets:Button(p, "材料清单", 84, 26)
  matBtn:SetPoint("TOPRIGHT", -10, -8)
  matBtn:SetScript("OnClick", function() openMaterials() end)
  p.matBtn = matBtn

  local clearBtn = Widgets:Button(p, "清理过期", 84, 26)
  clearBtn:SetPoint("RIGHT", matBtn, "LEFT", -4, 0)
  clearBtn:SetScript("OnClick", function()
    Widgets:Confirm({
      title = "清理过期订单",
      message = "确定删除所有已过期的本地订单记录？只删本地数据，不会发送任何消息。",
      confirmText = "清理",
      onConfirm = function()
        local removed = WGA.EnchantCleanupExpired()
        print(string.format("|cff33ff99WGA|r 已清理 %d 条过期订单", removed or 0))
      end,
    })
  end)
  p.clearBtn = clearBtn

  local chk = Widgets:Check(p, "显示过期")
  chk:SetWidth(120)
  chk:SetPoint("RIGHT", clearBtn, "LEFT", -4, 0)
  chk:SetOnClick(function(self)
    local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
    if not db then return end
    db.ui.show_expired = self:GetChecked() and true or false
    refreshPanel()
  end)
  p.showExpired = chk

  -- 筛选栏：搜索附魔名 / 部位 / 材料 / 状态（写入存档 db.ui.filter）
  local saved = getFilter()
  local searchLb = Widgets:Text(p, "small", "搜索", "muted")
  searchLb:SetPoint("TOPLEFT", 12, -50)

  local search = Widgets:Input(p, 140, 22)
  search:SetPoint("LEFT", searchLb, "RIGHT", 6, 0)
  search:SetText(saved.q or "")
  search:SetScript("OnEnterPressed", function(self)
    setFilter("q", string.lower(self:GetText() or ""))
    self:ClearFocus()
  end)
  search:SetScript("OnEditFocusLost", function(self)
    setFilter("q", string.lower(self:GetText() or ""))
  end)
  p.searchBox = search

  local slotDrop = Widgets:Dropdown(p, 108, 22)
  slotDrop:SetPoint("LEFT", search, "RIGHT", 10, 0)
  slotDrop:SetOptions(FILTER_SLOTS)
  slotDrop:SetValue(saved.slot)
  slotDrop:SetOnChange(function(id) setFilter("slot", id) end)
  p.slotDrop = slotDrop

  local matsDrop = Widgets:Dropdown(p, 108, 22)
  matsDrop:SetPoint("LEFT", slotDrop, "RIGHT", 8, 0)
  matsDrop:SetOptions(FILTER_MATS)
  matsDrop:SetValue(saved.mats)
  matsDrop:SetOnChange(function(id) setFilter("mats", id) end)
  p.matsDrop = matsDrop

  local statusDrop = Widgets:Dropdown(p, 124, 22)
  statusDrop:SetPoint("LEFT", matsDrop, "RIGHT", 8, 0)
  statusDrop:SetOptions(FILTER_STATUS)
  statusDrop:SetValue(saved.status)
  statusDrop:SetOnChange(function(id) setFilter("status", id) end)
  p.statusDrop = statusDrop

  local clearFilter = Widgets:Button(p, "清空筛选", 72, 22)
  clearFilter:SetPoint("LEFT", statusDrop, "RIGHT", 8, 0)
  --- 清空筛选（存档 + 控件显示）；跳转选中订单时也会复用
  local function resetFilters()
    local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
    if db then db.ui.filter = { slot = "ALL", mats = "ALL", status = "ALL", q = "" } end
    slotDrop:SetValue("ALL")
    matsDrop:SetValue("ALL")
    statusDrop:SetValue("ALL")
    search:SetText("")
  end
  p.resetFilters = resetFilters
  clearFilter:SetScript("OnClick", function()
    resetFilters()
    refreshPanel()
  end)

  -- 左侧列表：Tab 切换「我发起的」/「公会订单」，只显示当前 Tab 的列表
  local db0 = WGA.EnchantGetDB and WGA.EnchantGetDB()
  local tabId = db0 and db0.ui and db0.ui.orders_tab or "mine"
  if tabId ~= "guild" and tabId ~= "channel" then tabId = "mine" end
  local tabs = Widgets:TabBar(p, {
    { id = "mine", label = "我发起的" },
    { id = "guild", label = "公会订单" },
    { id = "channel", label = "频道订单" },
  })
  tabs:SetPoint("TOPLEFT", 12, -78)
  tabs:SetSelected(tabId)
  tabs:OnChange(function(id)
    local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
    if db then db.ui.orders_tab = id end
    refreshPanel()
  end)
  p.tabs = tabs

  local mineCol = makeColumn(p)
  p.mineCol = mineCol

  local guildCol = makeColumn(p)
  p.guildCol = guildCol

  local channelCol = makeColumn(p)
  channelCol._channel = true
  p.channelCol = channelCol

  local detail = makeDetail(p)
  p.detail = detail
  p.selectedId = selectedOrderId

  panel = p
  if p.SetScript then
    p:SetScript("OnSizeChanged", function() layoutOrders() end)
  end
  layoutOrders()
  refreshPanel()
  return p
end

function WGA.ShowEnchantOrdersPanel(frame)
  local p = WGA.MountEnchantOrdersPanel(frame or (UIParent and UIParent))
  if not p then return end
  if WGA.EnchantJoinOrderChannel then WGA.EnchantJoinOrderChannel() end
  p:Show()
  refreshPanel()
end

--- 打开订单页并选中指定订单：切到「我发起的」，被筛选挡住时清掉筛选
function WGA.EnchantSelectOrder(orderId)
  orderId = tostring(orderId or "")
  if orderId == "" then return false end
  local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
  if not db or type(db.orders) ~= "table" or not db.orders[orderId] then return false end
  db.ui.orders_tab = "mine"
  if not WGA.EnchantOrderMatches(db.orders[orderId], getFilter()) then
    if panel and panel.resetFilters then
      panel.resetFilters()
    else
      db.ui.filter = { slot = "ALL", mats = "ALL", status = "ALL", q = "" }
    end
  end
  selectedOrderId = orderId
  if panel then panel.selectedId = orderId end
  refreshPanel()
  return true
end

function WGA.HideEnchantOrdersPanel()
  if panel then panel:Hide() end
end

function WGA.RefreshEnchantOrders()
  if panel and panel:IsShown() then
    local ok, err = pcall(refreshPanel)
    if not ok and type(err) == "string" and err ~= "" then
      print("|cffff6666WGA|r 订单列表刷新失败: " .. err)
    end
  end
end

--- 顶栏角标：订单 / 订单·N（ActivityUI 提供 SetMainTabLabel）
function WGA.RefreshEnchantTabBadge()
  if not WGA.SetMainTabLabel then return end
  local n = (WGA.EnchantActiveCount and WGA.EnchantActiveCount()) or 0
  local label = n > 0 and ("订单·" .. tostring(math.min(n, 99))) or "订单"
  WGA.SetMainTabLabel("orders", label)
end
