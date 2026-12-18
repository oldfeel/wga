--[[ 附魔订单页签：我发起的 / 公会订单（只读缓存 + 本地操作，消息只走公会频道）]]

WGA = WGA or {}
local Theme = WGA.Theme
local Widgets = WGA.Widgets

local panel
local selectedOrderId
local refreshPanel
local renderOrderDetail
local layoutOrders

local ROW_H = 64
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

local copyBox

--- 复制文本到剪贴板（隐藏 EditBox + 全选）
local function copyToClipboard(text)
  if type(text) ~= "string" or text == "" then return false end
  if type(CreateFrame) ~= "function" or not UIParent then return false end
  if not copyBox then
    copyBox = CreateFrame("EditBox", nil, UIParent)
    copyBox:SetSize(1, 1)
    copyBox:SetAutoFocus(false)
    copyBox:Hide()
  end
  copyBox:SetText(text)
  copyBox:Show()
  copyBox:SetFocus()
  if copyBox.HighlightText then copyBox:HighlightText() end
  copyBox:ClearFocus()
  copyBox:Hide()
  return true
end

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

local function inCombat()
  return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player"))
end

local function setEnabled(btn, on, tip)
  btn._tip = tip
  if on then
    btn:Enable()
  else
    btn:Disable()
  end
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
  if type(recipe) == "table" and recipe.w == "2H" then
    GameTooltip:AddLine("双手武器附魔：会覆盖副手", 0.88, 0.66, 0.36)
  end
  GameTooltip:AddLine("订单：" .. tostring(order.id), 0.6, 0.64, 0.7)
  if order.test then
    GameTooltip:AddLine("测试订单：只走 SAY 频道，仅本机附近可见", 0.9, 0.7, 0.4)
  end
  if order.author and order.author ~= "" then
    GameTooltip:AddLine("发起：" .. tostring(order.author), 0.72, 0.78, 0.85)
  end
  local st = statusOf(order)
  GameTooltip:AddLine(string.format("状态：%s · %s", st, fmtAgo(order.received_at or order.created_at)), 0.72, 0.78, 0.85)
  if order.mine then
    GameTooltip:AddLine(string.format("广播次数：%d", tonumber(order.broadcasts) or 0), 0.72, 0.78, 0.85)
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

--- 选中一条订单：高亮该行并在右侧展示详情（窄窗口下右侧详情自动收起）
local function selectOrder(order)
  selectedOrderId = order and order.id or nil
  if panel then panel.selectedId = selectedOrderId end
  if refreshPanel then refreshPanel() end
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

  row.title = Widgets:Text(row, "body", "", "text")
  row.title:SetPoint("TOPLEFT", 52, -8)
  row.title:SetPoint("RIGHT", row, "RIGHT", -134, 0)
  row.title:SetHeight(16)
  row.title:SetJustifyH("LEFT")
  if row.title.SetWordWrap then row.title:SetWordWrap(false) end

  row.sub = Widgets:Text(row, "small", "", "muted")
  row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
  row.sub:SetPoint("RIGHT", row.title, "RIGHT", 0, 0)
  row.sub:SetHeight(14)
  row.sub:SetJustifyH("LEFT")
  if row.sub.SetWordWrap then row.sub:SetWordWrap(false) end

  row.noteFs = Widgets:Text(row, "small", "", "muted")
  row.noteFs:SetPoint("TOPLEFT", row.sub, "BOTTOMLEFT", 0, -2)
  row.noteFs:SetPoint("RIGHT", row.title, "RIGHT", 0, 0)
  row.noteFs:SetHeight(14)
  row.noteFs:SetJustifyH("LEFT")
  if row.noteFs.SetWordWrap then row.noteFs:SetWordWrap(false) end

  -- 右上：密语发起人 / 复制订单文本（小按钮，放在文字区右侧预留位）
  row.copyBtn = Widgets:Button(row, "复制", 42, 18)
  row.copyBtn:SetPoint("TOPRIGHT", -8, -6)
  row.copyBtn:SetScript("OnClick", function(self)
    local order = self:GetParent()._order
    if not order or not WGA.EnchantFormatOrder then return end
    if copyToClipboard(WGA.EnchantFormatOrder(order)) then
      print("|cff33ff99WGA|r 已复制订单文本 " .. tostring(order.id))
    else
      print("|cffff6666WGA|r 复制失败（客户端不支持剪贴板）")
    end
  end)
  addTip(row.copyBtn)

  row.whisperBtn = Widgets:Button(row, "密语", 42, 18)
  row.whisperBtn:SetPoint("TOPRIGHT", row.copyBtn, "TOPLEFT", -4, 0)
  row.whisperBtn:SetScript("OnClick", function(self)
    local order = self:GetParent()._order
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
  addTip(row.whisperBtn)

  row.delBtn = Widgets:Button(row, "删除", 50, 22)
  row.delBtn:SetPoint("BOTTOMRIGHT", -8, 6)
  row.delBtn:SetScript("OnClick", function(self)
    local order = self:GetParent()._order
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

  row.doneBtn = Widgets:Button(row, "完成", 50, 22)
  row.doneBtn:SetPoint("RIGHT", row.delBtn, "LEFT", -6, 0)
  row.doneBtn:SetScript("OnClick", function(self)
    local order = self:GetParent()._order
    if order then WGA.EnchantMarkDone(order.id) end
  end)

  row.bcastBtn = Widgets:Button(row, "广播", 64, 22)
  row.bcastBtn:SetPoint("RIGHT", row.delBtn, "LEFT", -6, 0)
  row.bcastBtn:SetScript("OnClick", function(self)
    local order = self:GetParent()._order
    if not order then return end
    local ok, why = WGA.EnchantBroadcast(order.id)
    if ok then
      local suffix = (WGA.EnchantIsTestMode and WGA.EnchantIsTestMode()) and "（测试/SAY）" or ""
      print("|cff33ff99WGA|r 已广播订单 " .. tostring(order.id) .. suffix)
    elseif why == "combat" then
      print("|cff33ff99WGA|r 战斗中：订单已排队，脱战后自动发送")
    elseif why == "gap" then
      print("|cff33ff99WGA|r 重新广播间隔未到")
    elseif why == "limit" then
      print("|cff33ff99WGA|r 广播次数已用尽，请新建订单")
    elseif why == "done" then
      print("|cff33ff99WGA|r 订单已完成，无需广播")
    elseif why == "no_guild" then
      print("|cffff6666WGA|r 你不在公会中，无法广播订单")
    else
      print("|cffff6666WGA|r 广播失败: " .. tostring(why))
    end
  end)
  addTip(row.bcastBtn)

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

local function populateRow(row, order, mine)
  row._order = order
  row._orderId = order.id
  if row.sel then
    if selectedOrderId == order.id then row.sel:Show() else row.sel:Hide() end
  end
  local display = WGA.EnchantOrderDisplay(order)
  row.icon:SetTexture(display.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  local kindTag = order.kind == "item" and "[物品] " or ""
  row.title:SetText(string.format("%s%s%s · %s", kindTag, order.test and "[测试] " or "", slotLabel(order.slot), display.name))

  local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
  local settings = (db and db.settings) or {}
  local maxBroadcasts = tonumber(settings.max_broadcasts) or 3

  local bits = {}
  bits[#bits + 1] = order.kind == "item" and "物品强化" or "附魔"
  bits[#bits + 1] = order.mats and "自带材料" or "需材料"
  bits[#bits + 1] = statusOf(order)
  if mine then bits[#bits + 1] = string.format("广播 %d/%d", tonumber(order.broadcasts) or 0, maxBroadcasts) end
  bits[#bits + 1] = fmtAgo(order.mine and order.created_at or order.received_at)
  if type(order.note) == "table" and #order.note > 0 then
    bits[#bits + 1] = "备注 " .. #order.note
  end
  row.sub:SetText(table.concat(bits, " · "))

  if type(order.note) == "table" and #order.note > 0 then
    local first = order.note[1]
    local when = (WGA.FormatTime and WGA.FormatTime("%H:%M", tonumber(first.t) or timeNow())) or "—"
    local tail = #order.note > 1 and " …" or ""
    row.noteFs:SetText(string.format("备注 %s：%s%s", when, tostring(first.text or ""), tail))
    row.noteFs:Show()
  else
    row.noteFs:SetText("")
    row.noteFs:Hide()
  end

  if mine then
    row.doneBtn:Hide()
  else
    row.doneBtn:Show()
  end
  row.delBtn:SetPoint("BOTTOMRIGHT", -8, 6)

  local canWhisper = false
  if not mine and WGA.EnchantCanWhisper then
    canWhisper = WGA.EnchantCanWhisper(order.author) and true or false
  end
  if canWhisper then row.whisperBtn:Show() else row.whisperBtn:Hide() end
  row.whisperBtn._tip = canWhisper
    and ("密语 " .. tostring(order.author) .. "（本服在线）")
    or nil
  row.copyBtn:Show()
  row.copyBtn._tip = "复制广播文本（附魔 WGAE1 / 物品强化 WGAE2），可手动贴到公会频道"

  if not mine then
    row.bcastBtn:Hide()
    return
  end
  row.bcastBtn:Show()
  row.bcastBtn:SetPoint("RIGHT", row.delBtn, "LEFT", -6, 0)

  local status = order.status
  if status == "expired" or status == "done" then
    row.bcastBtn:Hide()
    return
  end
  local used = tonumber(order.broadcasts) or 0
  local gap = tonumber(settings.rebroadcast_gap_sec) or 600
  local last = tonumber(order.last_broadcast_at) or 0
  local remain = last > 0 and (gap - (timeNow() - last)) or 0

  if used >= maxBroadcasts then
    row.bcastBtn:SetLabel("次数用尽")
    setEnabled(row.bcastBtn, false, string.format("最多广播 %d 次，请新建订单", maxBroadcasts))
  elseif remain > 0 then
    local minutes = math.ceil(remain / 60)
    row.bcastBtn:SetLabel(string.format("%d 分后", minutes))
    setEnabled(row.bcastBtn, false, string.format("重新广播间隔未到（还需 %d 分钟）", minutes))
  else
    row.bcastBtn:SetLabel(used > 0 and "重新广播" or "广播")
    if inCombat() then
      setEnabled(row.bcastBtn, false, "战斗中无法发送，脱战后可发送（已排队的订单会自动补发）")
    else
      setEnabled(row.bcastBtn, true, "发送到公会频道")
    end
  end
end

local function renderList(col, orders, mine, showExpired)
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
  local limit = col.limit or PAGE_SIZE
  local shown = math.min(total, limit)
  for i = 1, shown do
    local row = acquireRow(col, i)
    populateRow(row, visible[i], mine)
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
    col.empty:SetText(mine and "还没有我发起的订单。" or "还没有收到公会订单。")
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
  renderList(panel.mineCol, WGA.EnchantListOrders(true), true, showExpired)
  renderList(panel.guildCol, WGA.EnchantListOrders(false), false, showExpired)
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
  if panel.detail and panel.detail:IsShown() and renderOrderDetail then renderOrderDetail() end
end

local function makeColumn(parent, titleText)
  local col = Widgets:Panel(parent)
  col.head = Widgets:Text(col, "body", titleText, "text")
  col.head:SetPoint("TOPLEFT", 10, -8)
  col.count = Widgets:Text(col, "small", "0 条", "muted")
  col.count:SetPoint("LEFT", col.head, "RIGHT", 8, 0)

  col.list = Widgets:ScrollArea(col, 200, 200)
  col.list:SetPoint("TOPLEFT", 8, -30)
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

--- 右侧订单详情面板（选中行后展示；窄窗口由 layoutOrders 收起）
local function makeDetail(parent)
  local d = Widgets:Panel(parent)
  d.head = Widgets:Text(d, "body", "订单详情", "text")
  d.head:SetPoint("TOPLEFT", 10, -8)
  d.scroll = Widgets:ScrollArea(d, 200, 200)
  d.scroll:SetPoint("TOPLEFT", 8, -30)
  d.scroll:SetPoint("BOTTOMRIGHT", -8, 8)
  d.lines = {}
  return d
end

local function detailAdd(list, text, color, wrap)
  list[#list + 1] = { text = tostring(text or ""), color = color or "text", wrap = wrap == true }
end

renderOrderDetail = function()
  local d = panel and panel.detail
  if not d then return end
  local child = d.scroll.child
  local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
  local order = selectedOrderId and db and type(db.orders) == "table" and db.orders[selectedOrderId] or nil
  local lines = {}
  if not order then
    detailAdd(lines, "未选择订单", "accent")
    detailAdd(lines, "在列表里点任意一条订单，这里显示附魔 / 部位 / 材料 / 状态 / 发起人 / 时间 / 备注与订单 ID。", "muted", true)
  else
    local display = WGA.EnchantOrderDisplay(order)
    detailAdd(lines, display.name or ("订单 " .. tostring(order.id)), "accent", true)
    detailAdd(lines, string.format("%s · %s",
      order.kind == "item" and "物品强化" or "附魔", slotLabel(order.slot)), "muted")
    detailAdd(lines, "状态：" .. statusOf(order), "text")
    detailAdd(lines, "发起人：" .. (order.mine and "自己" or tostring(order.author or "?")), "text")
    detailAdd(lines, "时间：" .. fmtAgo(order.mine and order.created_at or order.received_at), "muted")
    detailAdd(lines, "材料：" .. (order.mats and "发布者自带" or "需要制作者提供"), "muted")
    local recipe = display.recipe
    if type(recipe) == "table" and type(recipe.mats) == "table" and #recipe.mats > 0 then
      detailAdd(lines, "材料清单：", "muted")
      for _, mat in ipairs(recipe.mats) do
        local id, count = tonumber(mat[1]), tonumber(mat[2]) or 1
        local name = (WGA.EnchantItemName and WGA.EnchantItemName(id)) or ("物品 #" .. tostring(id))
        local unit
        if type(WGA.EnchantGetPrice) == "function" then
          local ok, price = pcall(WGA.EnchantGetPrice, id)
          unit = ok and tonumber(price) or nil
        end
        local priceText
        if unit and unit > 0 then
          priceText = (WGA.EnchantFormatMoneyIcon and WGA.EnchantFormatMoneyIcon(unit, 12)) or tostring(unit)
        elseif type(WGA.EnchantMatBound) == "function" and WGA.EnchantMatBound(id) then
          priceText = "绑定 · 不可交易"
        else
          priceText = "无报价"
        end
        detailAdd(lines, string.format("  %s ×%d · %s", name, count, priceText), "muted", true)
      end
    else
      detailAdd(lines, "材料清单：无数据", "disabled")
    end
    if type(order.note) == "table" and #order.note > 0 then
      detailAdd(lines, "备注：", "muted")
      for _, note in ipairs(order.note) do
        local when = (WGA.FormatTime and WGA.FormatTime("%H:%M", tonumber(note.t) or 0)) or "—"
        detailAdd(lines, string.format("  %s  %s", when, tostring(note.text or "")), "muted", true)
      end
      if order.note_truncated then detailAdd(lines, "（部分留言已截断）", "disabled", true) end
    end
    detailAdd(lines, "订单 ID：" .. tostring(order.id), "disabled", true)
    if order.test then detailAdd(lines, "测试订单：只走 SAY 频道", "warning", true) end
  end

  local y = 0
  local width = d:GetWidth() or 260
  local charsPerLine = math.max(8, math.floor((width - 24) / 11))
  for i, line in ipairs(lines) do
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
  d.scroll:SetContentHeight(math.max(1, -y + 6))
end

--- 自适应布局：宽窗口右侧留详情栏；窄窗口收起详情，列表继续占满
layoutOrders = function()
  if not panel then return end
  local p = panel
  local w = p:GetWidth() or 0
  local h = p:GetHeight() or 0
  local colH = math.max(120, h - 88)
  local detailW = 0
  if w >= 880 then
    detailW = math.max(240, math.min(300, math.floor(w * 0.28)))
  end
  local avail = w - 16 - (detailW > 0 and (detailW + 8) or 0)
  local colW = math.max(150, (avail - 8) / 2)
  p.mineCol:SetWidth(colW)
  p.mineCol:SetHeight(colH)
  p.guildCol:ClearAllPoints()
  p.guildCol:SetPoint("TOPLEFT", p.mineCol, "TOPRIGHT", 8, 0)
  p.guildCol:SetWidth(colW)
  p.guildCol:SetHeight(colH)
  if detailW > 0 then
    p.detail:SetWidth(detailW)
    p.detail:SetHeight(colH)
    p.detail:Show()
    renderOrderDetail()
  else
    p.detail:Hide()
  end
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

  local copy = Widgets:Button(f, "复制清单", 92, 26)
  copy:SetContained(true)
  copy:SetPoint("BOTTOMLEFT", 10, 10)
  copy:SetScript("OnClick", function()
    if copyToClipboard(f._copyText) then
      print("|cff33ff99WGA|r 材料清单已复制到剪贴板")
    else
      print("|cffff6666WGA|r 复制失败（客户端不支持剪贴板）")
    end
  end)
  f.copyBtn = copy

  local refresh = Widgets:Button(f, "刷新价格", 92, 26)
  refresh:SetContained(true)
  refresh:SetPoint("LEFT", copy, "RIGHT", 6, 0)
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
    f._copyText = WGA.EnchantMaterialTextWithPrices()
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
  f._copyText = WGA.EnchantMaterialTextWithPrices()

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
  clearFilter:SetScript("OnClick", function()
    local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
    if not db then return end
    db.ui.filter = { slot = "ALL", mats = "ALL", status = "ALL", q = "" }
    slotDrop:SetValue("ALL")
    matsDrop:SetValue("ALL")
    statusDrop:SetValue("ALL")
    search:SetText("")
    refreshPanel()
  end)

  local left = makeColumn(p, "我发起的")
  left:SetPoint("TOPLEFT", 8, -80)
  p.mineCol = left

  local right = makeColumn(p, "公会订单")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  p.guildCol = right

  local detail = makeDetail(p)
  detail:SetPoint("TOPRIGHT", -8, -80)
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
  p:Show()
  refreshPanel()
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
