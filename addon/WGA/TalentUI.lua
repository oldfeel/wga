--[[ 天赋面板：对齐游戏天赋界面 / 桌面 TalentPanel（三系分栏 + 坐标网格）]]

WGA = WGA or {}
local Theme = WGA.Theme
local Widgets = WGA.Widgets

local NODE_SIZE = 42
local NODE_GAP = 12
local PAD = 12

local function tipColor(c)
  if type(c) ~= "table" then return 1, 1, 1 end
  local r = tonumber(c.r) or 1
  local g = tonumber(c.g) or 1
  local b = tonumber(c.b) or 1
  if r > 1 or g > 1 or b > 1 then
    return r / 255, g / 255, b / 255
  end
  return r, g, b
end

local function showNodeTip(owner, node)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  if type(node) ~= "table" then
    GameTooltip:SetText("天赋", 0.7, 0.7, 0.7)
    GameTooltip:Show()
    return
  end
  local lines = node.tooltip_lines
  if type(lines) == "table" and #lines > 0 then
    for _, line in ipairs(lines) do
      local left = tostring(line.left or "")
      local right = tostring(line.right or "")
      local r, g, b = tipColor(line.color)
      if right ~= "" then
        GameTooltip:AddDoubleLine(left, right, r, g, b, r, g, b)
      elseif left ~= "" then
        GameTooltip:AddLine(left, r, g, b, true)
      end
    end
    local rank = tonumber(node.rank) or 0
    local maxr = tonumber(node.max_rank) or rank
    GameTooltip:AddLine(string.format("等级 %d/%d", rank, maxr), 0.75, 0.75, 0.75)
  else
    GameTooltip:AddLine(tostring(node.name or "天赋"), 1, 0.82, 0)
    local rank = tonumber(node.rank) or 0
    local maxr = tonumber(node.max_rank) or 0
    if maxr > 0 then
      GameTooltip:AddLine(string.format("等级 %d/%d", rank, maxr), 0.8, 0.8, 0.8)
    end
    if node.description and node.description ~= "" then
      GameTooltip:AddLine(tostring(node.description), 0.7, 0.7, 0.7, true)
    end
    local sid = tonumber(node.spell_id)
    if sid and sid > 0 and GameTooltip.SetSpellByID then
      pcall(function() GameTooltip:SetSpellByID(sid) end)
    end
  end
  GameTooltip:Show()
end

local function setIcon(tex, fileId)
  if not tex then return end
  local fid = tonumber(fileId)
  if fid and fid > 0 then
    tex:SetTexture(fid)
  else
    tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  end
  tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
end

-- 对齐 desktop/src/talent.ts layoutTalentTree
local function buildTalentAxis(values, mergeRatio)
  mergeRatio = mergeRatio or 0.35
  local uniq, seen = {}, {}
  for _, v in ipairs(values) do
    local n = tonumber(v) or 0
    if not seen[n] then
      seen[n] = true
      uniq[#uniq + 1] = n
    end
  end
  table.sort(uniq)
  if #uniq <= 1 then return uniq end
  local gaps = {}
  for i = 2, #uniq do
    gaps[#gaps + 1] = uniq[i] - uniq[i - 1]
  end
  table.sort(gaps)
  local med = gaps[math.max(1, math.ceil(#gaps / 2))] or 1
  local thresh = math.max(1, med * mergeRatio)
  local axis = { uniq[1] }
  for i = 2, #uniq do
    if uniq[i] - axis[#axis] > thresh then
      axis[#axis + 1] = uniq[i]
    end
  end
  return axis
end

local function nearestAxisIndex(axis, v)
  local best, bestD = 1, math.huge
  for i, a in ipairs(axis) do
    local d = math.abs(a - v)
    if d < bestD then
      bestD = d
      best = i
    end
  end
  return best
end

local function nodesHaveLayout(nodes)
  local withPos = 0
  local xs, ys = {}, {}
  for _, n in ipairs(nodes) do
    local x = tonumber(n.pos_x) or 0
    local y = tonumber(n.pos_y) or 0
    if x ~= 0 or y ~= 0 then
      withPos = withPos + 1
      xs[x] = true
      ys[y] = true
    end
  end
  if withPos < 2 then return false end
  local nx, ny = 0, 0
  for _ in pairs(xs) do nx = nx + 1 end
  for _ in pairs(ys) do ny = ny + 1 end
  return nx > 1 or ny > 1
end

--- @return mode, data
local function layoutTalentTree(nodes)
  local drawable = {}
  for _, n in ipairs(nodes or {}) do
    if type(n) == "table" then
      local maxr = tonumber(n.max_rank) or 0
      local rank = tonumber(n.rank) or 0
      if maxr > 0 or rank > 0 then
        drawable[#drawable + 1] = n
      end
    end
  end
  if #drawable == 0 then
    return "empty", nil
  end
  if not nodesHaveLayout(drawable) then
    table.sort(drawable, function(a, b)
      local ra, rb = tonumber(a.rank) or 0, tonumber(b.rank) or 0
      if ra ~= rb then return ra > rb end
      return (tonumber(a.node_id) or 0) < (tonumber(b.node_id) or 0)
    end)
    return "list", drawable
  end
  local xs, ys = {}, {}
  for _, n in ipairs(drawable) do
    xs[#xs + 1] = tonumber(n.pos_x) or 0
    ys[#ys + 1] = tonumber(n.pos_y) or 0
  end
  local axisX = buildTalentAxis(xs)
  local axisY = buildTalentAxis(ys)
  local cell = NODE_SIZE + NODE_GAP
  local cols = math.max(#axisX, 1)
  local rows = math.max(#axisY, 1)
  local cells = {}
  for _, n in ipairs(drawable) do
    local ci = nearestAxisIndex(axisX, tonumber(n.pos_x) or 0)
    local ri = nearestAxisIndex(axisY, tonumber(n.pos_y) or 0)
    cells[#cells + 1] = {
      node = n,
      left = PAD + (ci - 1) * cell,
      top = PAD + (ri - 1) * cell,
    }
  end
  return "canvas", {
    width = PAD * 2 + cols * cell - NODE_GAP,
    height = PAD * 2 + rows * cell - NODE_GAP,
    cells = cells,
  }
end

local function makeTalentNode(parent)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(NODE_SIZE, NODE_SIZE)
  btn:EnableMouse(true)

  local border = btn:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints()
  border:SetColorTexture(0.35, 0.35, 0.35, 1)
  btn.border = border

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", -2, 2)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  btn.icon = icon

  local rankFs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  rankFs:SetPoint("BOTTOMRIGHT", 1, -1)
  rankFs:SetJustifyH("RIGHT")
  btn.rankFs = rankFs

  btn:SetScript("OnEnter", function(self)
    showNodeTip(self, self._node)
  end)
  btn:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  function btn:SetNode(node)
    self._node = node
    if type(node) ~= "table" then
      self:Hide()
      return
    end
    self:Show()
    setIcon(self.icon, node.icon_file_id)
    local rank = tonumber(node.rank) or 0
    local maxr = tonumber(node.max_rank) or math.max(rank, 1)
    local on = rank > 0
    local maxed = on and rank >= maxr
    self.icon:SetDesaturated(not on)
    self:SetAlpha(on and 1 or 0.45)
    if maxed then
      self.border:SetColorTexture(0.9, 0.75, 0.2, 1)
    elseif on then
      self.border:SetColorTexture(0.35, 0.75, 0.45, 1)
    else
      self.border:SetColorTexture(0.3, 0.3, 0.3, 1)
    end
    if on then
      if maxr <= 1 then
        self.rankFs:SetText(tostring(rank))
      else
        self.rankFs:SetText(string.format("%d/%d", rank, maxr))
      end
      if maxed then
        self.rankFs:SetTextColor(1, 0.88, 0.29, 1)
      else
        self.rankFs:SetTextColor(1, 1, 1, 1)
      end
    else
      self.rankFs:SetText("")
    end
  end

  return btn
end

local function makeListRow(parent, width)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(width or 160, 26)
  row:EnableMouse(true)
  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(20, 20)
  icon:SetPoint("LEFT", 2, 0)
  row.icon = icon
  local nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameFs:SetPoint("LEFT", icon, "RIGHT", 4, 0)
  nameFs:SetPoint("RIGHT", -32, 0)
  nameFs:SetJustifyH("LEFT")
  nameFs:SetWordWrap(false)
  row.nameFs = nameFs
  local rankFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  rankFs:SetPoint("RIGHT", -2, 0)
  row.rankFs = rankFs
  row:SetScript("OnEnter", function(self) showNodeTip(self, self._node) end)
  row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  function row:SetNode(node)
    self._node = node
    if type(node) ~= "table" then self:Hide() return end
    self:Show()
    setIcon(self.icon, node.icon_file_id)
    local rank = tonumber(node.rank) or 0
    local maxr = tonumber(node.max_rank) or 0
    local on = rank > 0
    self.icon:SetDesaturated(not on)
    self:SetAlpha(on and 1 or 0.5)
    self.nameFs:SetText(tostring(node.name or "?"))
    Theme:ApplyText(self.nameFs, on and "text" or "muted")
    if maxr > 0 then
      self.rankFs:SetText(string.format("%d/%d", rank, maxr))
    else
      self.rankFs:SetText(on and tostring(rank) or "")
    end
    Theme:ApplyText(self.rankFs, "muted")
  end
  return row
end

local COL_TINT = {
  { 0.22, 0.16, 0.12, 0.55 },
  { 0.12, 0.18, 0.22, 0.55 },
  { 0.14, 0.20, 0.14, 0.55 },
}

--- 构建可复用天赋面板；panel:SetGroup(group)
function WGA.BuildTalentPanel(parent)
  local host = CreateFrame("Frame", nil, parent)
  local scroll = Widgets:ScrollArea(host, 400, 280)
  scroll:SetPoint("TOPLEFT", 0, 0)
  scroll:SetPoint("BOTTOMRIGHT", 0, 0)
  host.scroll = scroll
  host._cols = {}

  local head = CreateFrame("Frame", nil, host)
  head:SetPoint("TOPLEFT", 0, 0)
  head:SetPoint("TOPRIGHT", 0, 0)
  head:SetHeight(22)
  head:Hide()
  host._headFrame = head
  local headFs = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  headFs:SetPoint("LEFT", 4, 0)
  Theme:ApplyText(headFs, "text")
  host._headFs = headFs

  local function clearCols()
    for _, col in ipairs(host._cols) do
      col:Hide()
      col:SetParent(nil)
    end
    host._cols = {}
  end

  local function collectTabs(group)
    if type(group) ~= "table" then return {} end
    if type(group.tabs) == "table" and #group.tabs > 0 then
      return group.tabs
    end
    if type(group.nodes) == "table" and #group.nodes > 0 then
      return { { name = group.name or "天赋", points_spent = nil, nodes = group.nodes } }
    end
    return {}
  end

  local function paintTree(col, nodes, colW)
    local mode, data = layoutTalentTree(nodes)
    local y = -32
    if mode == "empty" then
      local empty = Widgets:Text(col, "small", "此系无节点", "muted")
      empty:SetPoint("TOPLEFT", 8, y)
      return 56
    end
    if mode == "list" then
      for _, n in ipairs(data) do
        local row = makeListRow(col, colW - 8)
        row:SetPoint("TOPLEFT", 4, y)
        row:SetNode(n)
        y = y - 28
      end
      return math.max(56, -y + 4)
    end
    -- canvas：按天赋界面坐标铺格子，并在系框内水平居中
    local availW = math.max(1, colW - 8)
    local canvasW = data.width
    local xOff = 4 + math.max(0, math.floor((availW - canvasW) / 2))
    local canvas = CreateFrame("Frame", nil, col)
    canvas:SetPoint("TOPLEFT", xOff, y)
    canvas:SetSize(canvasW, data.height)
    local bg = canvas:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.06, 0.08, 0.6)
    for _, cell in ipairs(data.cells) do
      local nodeBtn = makeTalentNode(canvas)
      nodeBtn:SetPoint("TOPLEFT", cell.left, -cell.top)
      nodeBtn:SetNode(cell.node)
    end
    return math.max(56, 32 + data.height + 8)
  end

  function host:SetGroup(group)
    clearCols()
    local tabs = collectTabs(group)
    local child = scroll.child
    local hw = host:GetWidth() or 0
    local hh = host:GetHeight() or 0
    if hw > 40 then
      scroll:ClearAllPoints()
      scroll:SetPoint("TOPLEFT", 0, -24)
      scroll:SetPoint("BOTTOMRIGHT", 0, 0)
      scroll:SetWidth(hw)
      child:SetWidth(math.max(80, hw - 8))
    end
    if hh > 60 then
      scroll:SetHeight(hh - 24)
    end

    local total = 0
    for _, tab in ipairs(tabs) do
      total = total + (tonumber(tab.points_spent) or 0)
    end
    local title = tostring((group and (group.name or group.config_name)) or "天赋")
    if group and group.active then title = title .. " ·当前" end
    if total > 0 then title = title .. " · 已投入 " .. tostring(total) end
    host._headFs:SetText(title)
    host._headFrame:Show()

    if #tabs == 0 then
      local empty = Widgets:Text(child, "small", "无天赋数据（请重新 /wga snapshot）", "muted")
      empty:SetPoint("TOPLEFT", 8, -8)
      host._cols[1] = empty
      scroll:SetContentHeight(40)
      return
    end

    local nTabs = math.min(#tabs, 3)
    local colW = math.max(200, math.floor(((child:GetWidth() or 600) - 8) / nTabs) - 4)
    local x = 4
    local maxH = 40
    for ti = 1, nTabs do
      local tab = tabs[ti]
      local col = CreateFrame("Frame", nil, child)
      col:SetWidth(colW)
      col:SetPoint("TOPLEFT", x, -2)

      local tint = COL_TINT[((ti - 1) % #COL_TINT) + 1]
      local colBg = col:CreateTexture(nil, "BACKGROUND")
      colBg:SetAllPoints()
      colBg:SetColorTexture(tint[1], tint[2], tint[3], tint[4])

      local h = CreateFrame("Frame", nil, col)
      h:SetPoint("TOPLEFT", 0, 0)
      h:SetPoint("TOPRIGHT", 0, 0)
      h:SetHeight(28)

      local icon = h:CreateTexture(nil, "ARTWORK")
      icon:SetSize(20, 20)
      icon:SetPoint("LEFT", 4, 0)
      setIcon(icon, tab.icon_file_id)

      local nameFs = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      nameFs:SetPoint("LEFT", icon, "RIGHT", 4, 0)
      nameFs:SetPoint("RIGHT", -28, 0)
      nameFs:SetJustifyH("LEFT")
      nameFs:SetWordWrap(false)
      nameFs:SetText(tostring(tab.name or ("系" .. ti)))
      Theme:ApplyText(nameFs, "text")

      local pts = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      pts:SetPoint("RIGHT", -6, 0)
      pts:SetText(tostring(tab.points_spent or 0))
      local acc = Theme:Color("accent")
      pts:SetTextColor(acc[1], acc[2], acc[3], 1)

      local bodyH = paintTree(col, tab.nodes or {}, colW)
      col:SetHeight(bodyH)
      if bodyH > maxH then maxH = bodyH end
      host._cols[#host._cols + 1] = col
      x = x + colW + 4
    end
    scroll:SetContentHeight(maxH + 8)
  end

  function host:Clear()
    clearCols()
    host._headFrame:Hide()
    scroll:SetContentHeight(1)
  end

  return host
end
