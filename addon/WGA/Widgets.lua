--[[ WGA 控件：观感对齐 MUI Paper / Button / ListItem（暗色 + primary 绿）]]

WGA = WGA or {}
local Theme = WGA.Theme
local Widgets = {}
WGA.Widgets = Widgets

local function ensureBackdrop(frame)
  if frame.SetBackdrop then return true end
  if BackdropTemplateMixin then
    pcall(function() Mixin(frame, BackdropTemplateMixin) end)
  end
  return frame.SetBackdrop ~= nil
end

local function setTex(tex, color)
  if tex and color then
    tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
  end
end

local function applyPaper(frame, bgName)
  if not ensureBackdrop(frame) then return end
  pcall(function()
    frame:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
      insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
  end)
  -- 登记到主题，切换皮肤时统一重刷底色与描边
  Theme:RegisterPaper(frame, bgName or "panel")
end

--- MUI Paper
function Widgets:Panel(parent, name)
  local panel = CreateFrame("Frame", name, parent, "BackdropTemplate")
  if not ensureBackdrop(panel) then
    panel = CreateFrame("Frame", name, parent)
  end
  applyPaper(panel, "panel")
  -- 轻微内阴影感（顶缘高光）
  local gloss = panel:CreateTexture(nil, "BORDER")
  gloss:SetPoint("TOPLEFT", 1, -1)
  gloss:SetPoint("TOPRIGHT", -1, -1)
  gloss:SetHeight(1)
  gloss:SetColorTexture(1, 1, 1, 0.04)
  panel.gloss = gloss
  return panel
end

function Widgets:Text(parent, fontKey, text, colorName)
  local fs = parent:CreateFontString(nil, "OVERLAY", Theme.fonts[fontKey] or Theme.fonts.body)
  fs:SetText(text or "")
  Theme:ApplyText(fs, colorName or "text")
  return fs
end

--- MUI Button：contained（主色）/ 默认 outlined 风；selected ≈ contained primary
function Widgets:Button(parent, text, width, height, name)
  local btn = CreateFrame("Button", name, parent)
  local h = height or Theme.sizes.buttonHeight
  btn:SetSize(width or 100, h)

  applyPaper(btn, "button")

  btn.label = self:Text(btn, "body", text, "text")
  btn.label:SetPoint("CENTER")
  -- MUI：无全大写，字重偏粗（暴雪字体近似）
  btn.label:SetShadowColor(0, 0, 0, 0)

  local function paint()
    local tone = btn.tone and Theme:Color(btn.tone) or nil
    local border = tone or Theme:Color("border")
    if btn.selected or btn.variant == "contained" then
      local acc = tone or Theme:Color((btn.hovered and not btn.selected) and "accentDark" or "accent")
      if btn.SetBackdropColor then
        btn:SetBackdropColor(acc[1], acc[2], acc[3], 1)
        btn:SetBackdropBorderColor(acc[1], acc[2], acc[3], 1)
      end
      Theme:ApplyText(btn.label, "textDark")
    elseif btn.hovered then
      local hv = Theme:Color("buttonHover")
      if btn.SetBackdropColor then
        btn:SetBackdropColor(hv[1], hv[2], hv[3], 1)
        btn:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      Theme:ApplyText(btn.label, btn.tone or "text")
    else
      local bg = Theme:Color("button")
      if btn.SetBackdropColor then
        btn:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        btn:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      Theme:ApplyText(btn.label, btn.tone or "text")
    end
  end

  --- 为按钮指定 Theme 调色板颜色（描边 + 文字；contained 时作为主色），用于区分主次
  function btn:SetTone(colorName)
    self.tone = colorName
    paint()
  end

  function btn:SetSelected(on)
    self.selected = on and true or false
    paint()
  end

  function btn:SetContained(on)
    self.variant = on and "contained" or nil
    paint()
  end

  function btn:SetLabel(t)
    self.label:SetText(t or "")
  end

  btn:SetScript("OnEnter", function(self)
    self.hovered = true
    paint()
  end)
  btn:SetScript("OnLeave", function(self)
    self.hovered = false
    paint()
  end)
  btn:SetSelected(false)
  Theme:AddPaint(btn, paint)
  return btn
end

--- MUI ListItem / Card 行
function Widgets:Row(parent, width, height)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(width or 360, height or Theme.sizes.rowHeight)
  applyPaper(row, "row")

  -- selected 左侧 3px primary（类似 ListItem selected indicator）
  row.leftBar = row:CreateTexture(nil, "OVERLAY")
  row.leftBar:SetPoint("TOPLEFT", 0, 0)
  row.leftBar:SetPoint("BOTTOMLEFT", 0, 0)
  row.leftBar:SetWidth(3)
  setTex(row.leftBar, Theme:Color("accent"))
  row.leftBar:Hide()

  -- 标题/副行分层锚点 + 固定高度，避免 Forever 大字体上下重叠
  row.title = self:Text(row, "body", "", "text")
  row.title:SetPoint("TOPLEFT", 12, -5)
  row.title:SetPoint("TOPRIGHT", -12, -5)
  row.title:SetHeight(16)
  row.title:SetJustifyH("LEFT")
  row.title:SetJustifyV("MIDDLE")
  if row.title.SetWordWrap then row.title:SetWordWrap(false) end
  if row.title.SetNonSpaceWrap then row.title:SetNonSpaceWrap(false) end

  row.sub = self:Text(row, "small", "", "muted")
  row.sub:SetPoint("BOTTOMLEFT", 12, 5)
  row.sub:SetPoint("BOTTOMRIGHT", -12, 5)
  row.sub:SetHeight(14)
  row.sub:SetJustifyH("LEFT")
  row.sub:SetJustifyV("MIDDLE")
  if row.sub.SetWordWrap then row.sub:SetWordWrap(false) end
  if row.sub.SetNonSpaceWrap then row.sub:SetNonSpaceWrap(false) end

  local function paint()
    local border = Theme:Color("border")
    if row.leftBar then setTex(row.leftBar, Theme:Color("accent")) end
    if row.selected then
      local bg = Theme:Color("rowSelected")
      if row.SetBackdropColor then
        row:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        row:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      row.leftBar:Show()
    elseif row.whispered then
      -- 已密语：整行换底色，悬停也不丢，便于区分联系过的队伍
      local bg = Theme:Color("rowWhispered")
      if row.SetBackdropColor then
        row:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        row:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      row.leftBar:Hide()
    elseif row.pin == "follow" or row.pin == "query" then
      local bg = Theme:Color(row.pin == "follow" and "rowFollowed" or "rowPinned")
      local bar = Theme:Color(row.pin == "follow" and "accent" or "warning")
      if row.SetBackdropColor then
        row:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        row:SetBackdropBorderColor(bar[1], bar[2], bar[3], 1)
      end
      if row.leftBar then
        setTex(row.leftBar, bar)
        row.leftBar:Show()
      end
    elseif row.hovered then
      local bg = Theme:Color("rowHover")
      if row.SetBackdropColor then
        row:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        row:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      row.leftBar:Hide()
    else
      local bg = Theme:Color("row")
      if row.SetBackdropColor then
        row:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        row:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      row.leftBar:Hide()
    end
  end

  function row:SetSelected(on)
    self.selected = on and true or false
    paint()
  end

  function row:SetWhispered(on)
    self.whispered = on and true or false
    paint()
  end

  function row:SetPin(kind)
    if kind == "follow" or kind == "query" then
      self.pin = kind
    else
      self.pin = nil
    end
    paint()
  end

  row:SetScript("OnEnter", function(self)
    self.hovered = true
    paint()
  end)
  row:SetScript("OnLeave", function(self)
    self.hovered = false
    paint()
  end)
  row:SetSelected(false)
  Theme:AddPaint(row, paint)
  return row
end

function Widgets:Input(parent, width, height)
  local h = height or 24
  local wrap = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  wrap:SetSize((width or 200) + 4, h + 6)
  wrap:EnableMouse(true)
  applyPaper(wrap, "background")

  local box = CreateFrame("EditBox", nil, wrap)
  box:SetPoint("LEFT", 8, 0)
  box:SetPoint("RIGHT", -8, 0)
  box:SetHeight(h)
  box:EnableMouse(true)
  if box.EnableKeyboard then box:EnableKeyboard(true) end
  box:SetAutoFocus(false)
  box:SetFontObject(Theme.fonts.body)
  box:SetTextInsets(0, 0, 0, 0)
  Theme:ApplyText(box, "text")
  wrap:SetScript("OnMouseDown", function()
    box:SetFocus()
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  -- Tab 由 LinkTabOrder 接线；未接线时 Tab 仅失焦
  box:SetScript("OnTabPressed", function(self)
    if self._tabNext or self._tabPrev then
      if IsShiftKeyDown and IsShiftKeyDown() then
        if self._tabPrev then self._tabPrev:SetFocus() end
      else
        if self._tabNext then self._tabNext:SetFocus() end
      end
    else
      self:ClearFocus()
    end
  end)

  -- 对外仍返回 EditBox；挂上纸面容器便于布局
  box._paper = wrap
  local oldSetPoint = box.SetPoint
  box.SetPoint = function(self, ...)
    wrap:ClearAllPoints()
    wrap:SetPoint(...)
  end
  local oldClear = box.ClearAllPoints
  box.ClearAllPoints = function(self)
    wrap:ClearAllPoints()
  end
  return box
end

--- 只读输入框：内容不可改，仍可选中复制
function Widgets:ReadOnlyInput(parent, width, height, text)
  local box = Widgets:Input(parent, width, height)
  local locked = tostring(text or "")
  box._readonlyText = locked
  box:SetText(locked)
  box:SetScript("OnTextChanged", function(self)
    if self:GetText() ~= self._readonlyText then
      self:SetText(self._readonlyText)
    end
  end)
  box:SetScript("OnChar", function() end)
  return box
end

--- 按顺序接通 Tab / Shift+Tab
function Widgets:LinkTabOrder(boxes)
  if type(boxes) ~= "table" or #boxes == 0 then return end
  for i, box in ipairs(boxes) do
    if box then
      local nextBox = boxes[i + 1] or boxes[1]
      local prevBox = boxes[i - 1] or boxes[#boxes]
      box._tabNext = nextBox
      box._tabPrev = prevBox
    end
  end
end

function Widgets:Check(parent, label)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(300, 28)
  local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  box:SetPoint("LEFT", 0, 0)
  box:SetSize(26, 26)
  local text = self:Text(row, "body", label or "", "text")
  text:SetPoint("LEFT", box, "RIGHT", 6, 0)
  row.box = box
  row.label = text
  function row:SetChecked(v) self.box:SetChecked(v and true or false) end
  function row:GetChecked() return self.box:GetChecked() end
  function row:SetOnClick(fn)
    self.box:SetScript("OnClick", function(self)
      if fn then fn(self) end
    end)
  end
  return row
end

--- 可滚动内容区（鼠标滚轮）
function Widgets:ScrollArea(parent, width, height)
  local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if not ensureBackdrop(holder) then
    holder = CreateFrame("Frame", nil, parent)
  end
  holder:SetSize(width or 400, height or 200)
  applyPaper(holder, "background")

  local scroll = CreateFrame("ScrollFrame", nil, holder)
  scroll:SetPoint("TOPLEFT", 4, -4)
  scroll:SetPoint("BOTTOMRIGHT", -4, 4)

  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize((width or 400) - 8, 1)
  scroll:SetScrollChild(child)

  -- 外框被锚点拉宽后，内容区宽度必须同步，否则文字按初始窄宽换行
  local function syncChildWidth()
    local w = holder:GetWidth() or 0
    local cw = math.max(1, w - 8)
    if math.abs((child:GetWidth() or 0) - cw) > 0.5 then
      child:SetWidth(cw)
      if scroll.UpdateScrollChildRect then
        scroll:UpdateScrollChildRect()
      end
    end
    return cw
  end
  holder:SetScript("OnSizeChanged", function()
    syncChildWidth()
  end)
  holder.SyncChildWidth = syncChildWidth

  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local cur = self:GetVerticalScroll() or 0
    local max = self:GetVerticalScrollRange() or 0
    local nextY = math.max(0, math.min(max, cur - delta * 32))
    self:SetVerticalScroll(nextY)
  end)

  holder.scroll = scroll
  holder.child = child
  function holder:SetContentHeight(h)
    syncChildWidth()
    child:SetHeight(math.max(1, h or 1))
    scroll:UpdateScrollChildRect()
  end
  return holder
end

--- 数值步进：标签 + − / 值 / +
function Widgets:Stepper(parent, label, width)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(width or 118, 44)
  local lb = self:Text(row, "small", label or "", "muted")
  lb:SetPoint("TOPLEFT", 0, 0)

  local minus = self:Button(row, "-", 26, 26)
  minus:SetPoint("BOTTOMLEFT", 0, 0)
  local valFs = self:Text(row, "body", "0", "text")
  valFs:SetPoint("LEFT", minus, "RIGHT", 6, 0)
  valFs:SetWidth(28)
  valFs:SetJustifyH("CENTER")
  local plus = self:Button(row, "+", 26, 26)
  plus:SetPoint("LEFT", valFs, "RIGHT", 6, 0)

  row.value = 0
  row.label = lb
  row.valFs = valFs
  function row:SetValue(n)
    n = math.max(0, math.floor(tonumber(n) or 0))
    self.value = n
    valFs:SetText(tostring(n))
  end
  function row:GetValue()
    return self.value
  end
  function row:SetOnChange(fn)
    minus:SetScript("OnClick", function()
      row:SetValue(row.value - 1)
      if fn then fn(row.value) end
    end)
    plus:SetScript("OnClick", function()
      row:SetValue(row.value + 1)
      if fn then fn(row.value) end
    end)
  end
  return row
end

--- MUI Chip 小标签
function Widgets:Chip(parent, text, colorName)
  local chip = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  chip:SetHeight(20)
  applyPaper(chip, "chip")
  local function paint()
    local role = chip.colorRole or "accent"
    local acc = Theme:Color(role)
    if chip.SetBackdropColor then
      chip:SetBackdropColor(acc[1], acc[2], acc[3], 0.2)
      chip:SetBackdropBorderColor(acc[1], acc[2], acc[3], 0.55)
    end
  end
  chip.colorRole = colorName or "accent"
  paint()
  local fs = self:Text(chip, "small", text or "", colorName or "accent")
  if colorName == "accent" or colorName == "success" then
    Theme:ApplyText(fs, "accent")
  else
    Theme:ApplyText(fs, colorName or "muted")
  end
  fs:SetPoint("LEFT", 8, 0)
  fs:SetPoint("RIGHT", -8, 0)
  local w = (fs:GetStringWidth() or 40) + 16
  chip:SetWidth(math.max(48, w))
  chip.label = fs
  function chip:SetChipText(t, cname)
    self.label:SetText(t or "")
    self.colorRole = cname or "accent"
    Theme:ApplyText(self.label, cname or "accent")
    paint()
    local nw = (self.label:GetStringWidth() or 40) + 16
    self:SetWidth(math.max(48, nw))
  end
  Theme:AddPaint(chip, paint)
  return chip
end

--- 关闭钮：贴图优先，否则两根 ColorTexture 画叉（不依赖 Unicode 字形）
--- 参考：集合石 iconButton(UI-StopButton) / RaidRules 双线叉 / Auctionator UIPanelCloseButton
function Widgets:CloseButton(parent, size)
  size = size or 24
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)
  applyPaper(btn, "button")

  local icon = btn:CreateTexture(nil, "ARTWORK")
  local inset = 6
  icon:SetPoint("CENTER")
  icon:SetSize(size - inset, size - inset)
  -- 集合石主窗同款：有贴图就用，没有再画叉
  icon:SetTexture("Interface\\Buttons\\UI-StopButton")
  local path = icon.GetTexture and icon:GetTexture() or nil
  if not path or path == "" then
    icon:Hide()
    local arm = math.max(10, size - 12)
    local h = btn:CreateTexture(nil, "OVERLAY")
    Theme:SetColorTexture(h, "muted")
    h:SetSize(arm, 1.5)
    h:SetPoint("CENTER")
    if h.SetRotation then h:SetRotation(math.pi / 4) end
    local v = btn:CreateTexture(nil, "OVERLAY")
    Theme:SetColorTexture(v, "muted")
    v:SetSize(arm, 1.5)
    v:SetPoint("CENTER")
    if v.SetRotation then v:SetRotation(-math.pi / 4) end
    btn._crossH, btn._crossV = h, v
  else
    btn.icon = icon
  end

  local function paint(hovered)
    local border = Theme:Color("border")
    if hovered then
      local hv = Theme:Color("buttonHover")
      if btn.SetBackdropColor then
        btn:SetBackdropColor(hv[1], hv[2], hv[3], 1)
        btn:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      if btn.icon and btn.icon.SetVertexColor then
        btn.icon:SetVertexColor(1, 1, 1, 1)
      end
    else
      local bg = Theme:Color("button")
      if btn.SetBackdropColor then
        btn:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        btn:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      if btn.icon and btn.icon.SetVertexColor then
        local muted = Theme:Color("muted")
        btn.icon:SetVertexColor(muted[1], muted[2], muted[3], 0.95)
      end
    end
  end
  Theme:AddPaint(btn, function() paint(btn.hovered) end)
  btn:SetScript("OnEnter", function()
    paint(true)
    if GameTooltip then
      GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
      GameTooltip:SetText("关闭")
      GameTooltip:Show()
    end
  end)
  btn:SetScript("OnLeave", function()
    paint(false)
    if GameTooltip and GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
  end)
  paint(false)
  return btn
end

--- 下拉三角图标（Media/chevron-down.tga）
local CARET_TEX = "Interface\\AddOns\\WGA\\Media\\chevron-down"

function Widgets:AttachCaret(btn, size)
  if not btn then return nil end
  if btn.caretIcon then return btn.caretIcon end
  size = size or 12
  local tex = btn:CreateTexture(nil, "ARTWORK")
  tex:SetSize(size, size)
  tex:SetPoint("RIGHT", -6, -1)
  tex:SetTexture(CARET_TEX)
  local function paintCaret()
    local muted = Theme:Color("muted")
    if muted then
      tex:SetVertexColor(muted[1], muted[2], muted[3], muted[4] or 0.95)
    end
  end
  paintCaret()
  Theme:AddPaint(btn, paintCaret)
  btn.caretIcon = tex
  if btn.label then
    btn.label:ClearAllPoints()
    btn.label:SetPoint("LEFT", 8, 0)
    btn.label:SetPoint("RIGHT", tex, "LEFT", -4, 0)
    btn.label:SetJustifyH("LEFT")
  end
  return tex
end

--- 紧凑下拉：按钮 + 弹出菜单（选项 { id, label }）
function Widgets:Dropdown(parent, width, height)
  local h = height or 22
  local w = width or 108
  local wrap = CreateFrame("Frame", nil, parent)
  wrap:SetSize(w, h)
  wrap.value = nil
  wrap.options = {}
  wrap._onChange = nil
  wrap._rows = {}

  local btn = self:Button(wrap, "", w, h)
  btn:SetPoint("TOPLEFT")
  self:AttachCaret(btn, 11)

  local menu = self:Panel(UIParent)
  menu:SetFrameStrata("TOOLTIP")
  menu:SetClampedToScreen(true)
  menu:SetWidth(w)
  menu:Hide()
  menu:EnableMouse(true)
  wrap.menu = menu
  wrap.btn = btn

  local catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:EnableMouse(true)
  catcher:Hide()
  wrap._catcher = catcher

  local function closeMenu()
    menu:Hide()
    catcher:Hide()
  end

  local function openMenu()
    if menu:IsShown() then
      closeMenu()
      return
    end
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
    menu:SetFrameLevel((UIParent:GetFrameLevel() or 1) + 50)
    catcher:SetFrameLevel(menu:GetFrameLevel() - 1)
    catcher:Show()
    menu:Show()
  end

  catcher:SetScript("OnMouseDown", function()
    closeMenu()
  end)

  local function rebuild()
    for _, row in ipairs(wrap._rows) do
      row:Hide()
    end
    wrap._rows = {}
    local y = -4
    local rowH = 22
    for _, opt in ipairs(wrap.options) do
      local row = self:Button(menu, opt.label or tostring(opt.id), w - 8, rowH)
      row:SetPoint("TOPLEFT", 4, y)
      row._optId = opt.id
      row:SetScript("OnClick", function(self)
        wrap:SetValue(self._optId)
        closeMenu()
        if wrap._onChange then wrap._onChange(wrap.value) end
      end)
      wrap._rows[#wrap._rows + 1] = row
      y = y - rowH - 2
    end
    menu:SetHeight(math.max(28, -y + 4))
  end

  function wrap:Resize(nw)
    nw = math.max(60, tonumber(nw) or w)
    if nw == w then return end
    w = nw
    wrap:SetWidth(nw)
    btn:SetWidth(nw)
    menu:SetWidth(nw)
    rebuild()
  end

  function wrap:SetOptions(opts)
    self.options = type(opts) == "table" and opts or {}
    rebuild()
  end

  function wrap:SetValue(id)
    self.value = id
    local label = tostring(id or "")
    for _, opt in ipairs(self.options) do
      if opt.id == id then
        label = opt.label or label
        break
      end
    end
    btn:SetLabel(label)
  end

  function wrap:GetValue()
    return self.value
  end

  function wrap:SetOnChange(fn)
    self._onChange = fn
  end

  function wrap:Close()
    closeMenu()
  end

  btn:SetScript("OnClick", function()
    openMenu()
  end)

  wrap:HookScript("OnHide", function()
    closeMenu()
  end)

  return wrap
end

--- MUI 风格 Tabs：连续条 + 底指示线，非独立描边按钮
function Widgets:TabBar(parent, items)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetHeight(40)
  bar.tabs = {}
  bar.order = {}
  bar.selected = nil
  bar._onChange = nil

  local function paintTab(tab, selected, hovered)
    if not tab or not tab.label then return end
    if selected then
      Theme:ApplyText(tab.label, "accent")
      if tab.indicator then
        setTex(tab.indicator, Theme:Color("accent"))
        tab.indicator:Show()
      end
    else
      Theme:ApplyText(tab.label, hovered and "text" or "muted")
      if tab.indicator then tab.indicator:Hide() end
    end
  end

  local function measureWidth(tab)
    local textW = 32
    if tab.label and tab.label.GetStringWidth then
      textW = tab.label:GetStringWidth() or 32
    end
    return math.max(48, math.floor(textW + 28))
  end

  function bar:Layout()
    local x = 0
    for _, id in ipairs(self.order) do
      local tab = self.tabs[id]
      if tab then
        local w = measureWidth(tab)
        tab:SetWidth(w)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", self, "TOPLEFT", x, 0)
        tab:SetPoint("BOTTOM", self, "BOTTOM", 0, 0)
        x = x + w
      end
    end
    self:SetWidth(math.max(1, x))
  end

  function bar:SetSelected(id)
    self.selected = id
    for tid, tab in pairs(self.tabs) do
      paintTab(tab, tid == id, false)
    end
  end

  function bar:SetTabLabel(id, text)
    local tab = self.tabs[id]
    if not tab or not tab.label then return end
    tab.label:SetText(text or "")
    self:Layout()
  end

  function bar:GetTab(id)
    return self.tabs[id]
  end

  function bar:OnChange(fn)
    self._onChange = fn
  end

  for _, opt in ipairs(items or {}) do
    if type(opt) == "table" and opt.id then
      local tab = CreateFrame("Button", nil, bar)
      tab:SetHeight(40)
      tab.id = opt.id
      tab:EnableMouse(true)
      tab:RegisterForClicks("LeftButtonUp")

      tab.label = self:Text(tab, "body", opt.label or opt.id, "muted")
      tab.label:SetPoint("CENTER", 0, 1)
      tab.label:SetJustifyH("CENTER")
      if tab.label.SetWordWrap then tab.label:SetWordWrap(false) end

      local indicator = tab:CreateTexture(nil, "OVERLAY")
      indicator:SetHeight(2)
      indicator:SetPoint("BOTTOMLEFT", 6, 2)
      indicator:SetPoint("BOTTOMRIGHT", -6, 2)
      setTex(indicator, Theme:Color("accent"))
      indicator:Hide()
      tab.indicator = indicator

      -- 兼容旧 Button API（角标等）
      function tab:SetLabel(t)
        if self.label then self.label:SetText(t or "") end
        bar:Layout()
      end
      function tab:SetSelected(on)
        paintTab(self, on and true or false, false)
      end

      tab:SetScript("OnEnter", function(self)
        if bar.selected ~= self.id then
          paintTab(self, false, true)
        end
      end)
      tab:SetScript("OnLeave", function(self)
        paintTab(self, bar.selected == self.id, false)
      end)
      tab:SetScript("OnClick", function(self)
        local id = self.id
        if bar.selected ~= id then
          bar:SetSelected(id)
        end
        if type(bar._onChange) == "function" then
          pcall(bar._onChange, id)
        end
      end)

      bar.tabs[opt.id] = tab
      bar.order[#bar.order + 1] = opt.id
    end
  end

  Theme:AddPaint(bar, function()
    for tid, tab in pairs(bar.tabs) do
      paintTab(tab, bar.selected == tid, false)
    end
  end)

  bar:Layout()
  if #bar.order > 0 then
    bar:SetSelected(bar.order[1])
  end
  return bar
end

--- 确认框：遮罩 + Paper 面板（与主界面同款）
--- opts: { title, message, confirmText, cancelText, danger, onConfirm, onCancel, parent }
function Widgets:Confirm(opts)
  opts = opts or {}
  local parent = opts.parent or UIParent
  if not self._confirmHost then
    local host = CreateFrame("Frame", "WGAConfirmDialog", UIParent)
    host:SetAllPoints(UIParent)
    host:SetFrameStrata("FULLSCREEN_DIALOG")
    host:SetFrameLevel(200)
    host:EnableMouse(true)
    host:Hide()

    local dim = host:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.55)
    host.dim = dim

    local card = self:Panel(host)
    card:SetSize(360, 168)
    card:SetPoint("CENTER", 0, 24)
    card:EnableMouse(true)
    host.card = card

    local title = self:Text(card, "heading", "", "text")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetPoint("TOPRIGHT", -16, -16)
    title:SetJustifyH("LEFT")
    host.titleFs = title

    local msg = self:Text(card, "small", "", "muted")
    msg:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    msg:SetPoint("TOPRIGHT", title, "BOTTOMRIGHT", 0, -10)
    msg:SetJustifyH("LEFT")
    msg:SetJustifyV("TOP")
    if msg.SetWordWrap then msg:SetWordWrap(true) end
    host.msgFs = msg

    local cancelBtn = self:Button(card, "返回", 96, 30)
    cancelBtn:SetPoint("BOTTOMRIGHT", -16, 14)
    host.cancelBtn = cancelBtn

    local okBtn = self:Button(card, "确定", 110, 30)
    okBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -8, 0)
    okBtn:SetContained(true)
    host.okBtn = okBtn

    host:SetScript("OnHide", function(self)
      self._onConfirm = nil
      self._onCancel = nil
    end)

    cancelBtn:SetScript("OnClick", function()
      local cb = host._onCancel
      host:Hide()
      if type(cb) == "function" then pcall(cb) end
    end)
    okBtn:SetScript("OnClick", function()
      local cb = host._onConfirm
      host:Hide()
      if type(cb) == "function" then pcall(cb) end
    end)
    host:SetScript("OnKeyDown", function(self, key)
      if key == "ESCAPE" then
        local cb = self._onCancel
        self:Hide()
        if type(cb) == "function" then pcall(cb) end
      end
    end)
    if host.EnableKeyboard then host:EnableKeyboard(true) end

    self._confirmHost = host
  end

  local host = self._confirmHost
  host:SetParent(parent)
  host:ClearAllPoints()
  host:SetAllPoints(parent)
  host:SetFrameStrata("FULLSCREEN_DIALOG")
  host:Show()
  host:Raise()

  host.titleFs:SetText(tostring(opts.title or "确认"))
  host.msgFs:SetText(tostring(opts.message or ""))
  if host.cancelBtn.SetLabel then
    host.cancelBtn:SetLabel(tostring(opts.cancelText or "返回"))
  end
  if host.okBtn.SetLabel then
    host.okBtn:SetLabel(tostring(opts.confirmText or "确定"))
  end
  if host.okBtn.SetContained then
    host.okBtn:SetContained(true)
  end
  local msgH = 40
  if host.msgFs.GetStringHeight then
    msgH = math.max(40, host.msgFs:GetStringHeight() or 40)
  end
  host.card:SetHeight(math.max(148, 16 + 22 + 10 + msgH + 16 + 30 + 14))
  host._onConfirm = opts.onConfirm
  host._onCancel = opts.onCancel
  return host
end

--- 主窗口缩放：显式拖拽条。四边 + 四角，自己算尺寸，不依赖 StartSizing/SetResizable
-- 旧实现把尺寸交给客户端 StartSizing：它既要求 SetMovable + SetResizable 同时生效，
-- 结束又依赖拖拽条自身的 OnMouseUp（鼠标一离开 6px 细条就收不到），
-- 在 1.12/1.16 这类客户端上表现不稳定，所以改为显式计算。
local resizeState

-- 拖拽条横跨窗口边缘：向外 OUT，向内 IN。
-- 只贴在窗口内侧时会被窗口里的内容（列表、滚动区、面板背景）盖住：横向那几条 6px 细条
-- 被压住后一次鼠标事件都收不到，只剩上/下两条能拖，表现就是"只能改高度"。
-- 所以让每条拖拽条有一半露在窗口外面，四角再放大一点、后建压住边条。
local GRIP_OUT, GRIP_IN, GRIP_CORNER = 4, 6, 14

-- 1.16 有 GetEffectiveScale，1.12 只有 GetScale；优先按主窗口自己的缩放换算光标位移
local function uiScale(frame)
  local scale
  if frame and frame.GetEffectiveScale then
    local ok, v = pcall(frame.GetEffectiveScale, frame)
    if ok then scale = v end
  end
  if not scale and UIParent then
    if UIParent.GetEffectiveScale then
      local ok, v = pcall(UIParent.GetEffectiveScale, UIParent)
      if ok then scale = v end
    end
    if not scale and UIParent.GetScale then scale = UIParent:GetScale() end
  end
  if not scale or scale <= 0 then scale = 1 end
  return scale
end

-- 尺寸上下限：大小窗切换 / 存档可能把上限压到当前尺寸，那样宽度就再也拖不动了；
-- 这里保证当前尺寸一定可缩，并且还能继续放大。
local function sizeLimits(f, width, height)
  local minW = f._minW or 320
  local minH = f._minH or 240
  local maxW = f._maxW or 4096
  local maxH = f._maxH or 4096
  local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 0
  local uiH = (UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 0
  if uiW > 0 then maxW = math.max(maxW, uiW) end
  if uiH > 0 then maxH = math.max(maxH, uiH) end
  if maxW <= width then maxW = width + 480 end
  if maxH <= height then maxH = height + 480 end
  if minW > width then minW = width end
  if minH > height then minH = height end
  return minW, minH, maxW, maxH
end

local function stopResize(frame)
  local st = resizeState
  if not st then return end
  if frame and st.frame ~= frame then return end
  resizeState = nil
  if st.ticker then st.ticker:Hide() end
  local f = st.frame
  if f._onResizeDone then pcall(f._onResizeDone) end
end

local function updateResize(ticker)
  local st = resizeState
  if not st then ticker:Hide() return end
  if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
    stopResize(st.frame)
    return
  end
  local f = st.frame
  local scale = uiScale(f)
  local cx, cy = GetCursorPosition()
  if not cx then return end
  cx, cy = cx / scale, cy / scale
  local dx, dy = cx - st.cursorX, cy - st.cursorY
  local point = st.point or "BOTTOMRIGHT"
  local w, h = st.width, st.height
  local left, bottom = st.left, st.bottom
  if string.find(point, "RIGHT", 1, true) then
    w = st.width + dx
  elseif string.find(point, "LEFT", 1, true) then
    w = st.width - dx
  end
  if string.find(point, "TOP", 1, true) then
    h = st.height + dy
  elseif string.find(point, "BOTTOM", 1, true) then
    h = st.height - dy
  end
  w = math.max(st.minW, math.min(w, st.maxW))
  h = math.max(st.minH, math.min(h, st.maxH))
  -- 拖左边 / 下边时保持右边 / 上边不动
  if string.find(point, "LEFT", 1, true) then left = st.left + (st.width - w) end
  if string.find(point, "BOTTOM", 1, true) then bottom = st.bottom + (st.height - h) end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, bottom + h)
  f:SetSize(w, h)
end

local function startResize(f, point)
  if InCombatLockdown and InCombatLockdown() then return end
  stopResize()
  if f.StopMovingOrSizing then pcall(f.StopMovingOrSizing, f) end
  local left, bottom = f:GetLeft(), f:GetBottom()
  local width, height = f:GetWidth(), f:GetHeight()
  if not left or not bottom or not width or not height then return end
  local scale = uiScale(f)
  local cx, cy = GetCursorPosition()
  if not cx then return end
  local minW, minH, maxW, maxH = sizeLimits(f, width, height)
  local ticker = f._resizeTicker
  if not ticker then
    ticker = CreateFrame("Frame", nil, UIParent)
    ticker:Hide()
    ticker:SetScript("OnUpdate", updateResize)
    f._resizeTicker = ticker
  end
  resizeState = {
    frame = f,
    point = point,
    ticker = ticker,
    left = left,
    bottom = bottom,
    width = width,
    height = height,
    minW = minW,
    minH = minH,
    maxW = maxW,
    maxH = maxH,
    cursorX = cx / scale,
    cursorY = cy / scale,
  }
  ticker:Show()
end

-- 拖拽条不设置鼠标光标：客户端只有斜向双箭头那几张缩放光标，用在四边和四角上都不对，
-- 所以统一保留默认箭头，缩放功能本身不受影响。
-- a1 / a2 = { 拖拽条自己的点, 主窗口上的点, x 偏移, y 偏移 }
local function addResizeGrip(f, point, a1, a2)
  local g = CreateFrame("Button", nil, f)
  g:SetPoint(a1[1], f, a1[2], a1[3], a1[4])
  g:SetPoint(a2[1], f, a2[2], a2[3], a2[4])
  if g.SetFrameStrata then g:SetFrameStrata(f:GetFrameStrata()) end
  g:SetFrameLevel((f:GetFrameLevel() or 1) + 100)
  g:EnableMouse(true)
  g:SetScript("OnMouseDown", function(_, button)
    if button and button ~= "LeftButton" then return end
    startResize(f, point)
  end)
  g:SetScript("OnMouseUp", function() stopResize(f) end)
  f._resizeGrips = f._resizeGrips or {}
  table.insert(f._resizeGrips, g)
  return g
end

--- 主窗口 Shell ≈ MUI Dialog / App shell
function Widgets:Shell(name, parent)
  local f = CreateFrame("Frame", name, parent or UIParent, "BackdropTemplate")
  f:SetSize(Theme.sizes.frameWidth, Theme.sizes.frameHeight)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self)
    -- 拖拽条正在改尺寸时，别让主框的移动抢走这次拖拽
    if resizeState and resizeState.frame == self then return end
    if not (InCombatLockdown and InCombatLockdown()) then self:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

  -- 尺寸约束：同时兼容 SetResizeBounds / SetMinResize / SetMaxResize
  -- 上限只约束用户拖拽，不允许把当前窗口强行缩到上限以下
  function f:SetSizeBounds(minW, minH, maxW, maxH)
    minW = tonumber(minW) or 320
    minH = tonumber(minH) or 240
    maxW = tonumber(maxW) or 4096
    maxH = tonumber(maxH) or 4096
    local w, h = self:GetWidth(), self:GetHeight()
    maxW = math.max(maxW, minW, w or 0)
    maxH = math.max(maxH, minH, h or 0)
    self._minW, self._minH, self._maxW, self._maxH = minW, minH, maxW, maxH
    if self.SetResizeBounds then
      pcall(self.SetResizeBounds, self, minW, minH, maxW, maxH)
    end
    if self.SetMinResize then pcall(self.SetMinResize, self, minW, minH) end
    if self.SetMaxResize then pcall(self.SetMaxResize, self, maxW, maxH) end
    if w and h then
      local nw = math.max(minW, w)
      local nh = math.max(minH, h)
      if nw ~= w or nh ~= h then self:SetSize(nw, nh) end
    end
  end

  if f.SetResizable then pcall(f.SetResizable, f, true) end
  f:SetSizeBounds(Theme.sizes.minFrameWidth or 900, Theme.sizes.minFrameHeight or 600)

  -- 四边 + 四角：每条都横跨窗口边缘（外 OUT、内 IN），四角 14px 后建压住边条
  local OUT, IN, C = GRIP_OUT, GRIP_IN, GRIP_CORNER
  addResizeGrip(f, "TOP",
    { "TOPLEFT", "TOPLEFT", 0, OUT }, { "BOTTOMRIGHT", "TOPRIGHT", 0, -IN })
  addResizeGrip(f, "BOTTOM",
    { "TOPLEFT", "BOTTOMLEFT", 0, IN }, { "BOTTOMRIGHT", "BOTTOMRIGHT", 0, -OUT })
  addResizeGrip(f, "LEFT",
    { "TOPLEFT", "TOPLEFT", -OUT, 0 }, { "BOTTOMRIGHT", "BOTTOMLEFT", IN, 0 })
  addResizeGrip(f, "RIGHT",
    { "TOPLEFT", "TOPRIGHT", -IN, 0 }, { "BOTTOMRIGHT", "BOTTOMRIGHT", OUT, 0 })
  addResizeGrip(f, "TOPLEFT",
    { "TOPLEFT", "TOPLEFT", -OUT, OUT }, { "BOTTOMRIGHT", "TOPLEFT", C, -C })
  addResizeGrip(f, "TOPRIGHT",
    { "TOPLEFT", "TOPRIGHT", -C, OUT }, { "BOTTOMRIGHT", "TOPRIGHT", OUT, -C })
  addResizeGrip(f, "BOTTOMLEFT",
    { "TOPLEFT", "BOTTOMLEFT", -OUT, C }, { "BOTTOMRIGHT", "BOTTOMLEFT", C, -OUT })
  addResizeGrip(f, "BOTTOMRIGHT",
    { "TOPLEFT", "BOTTOMRIGHT", -C, C }, { "BOTTOMRIGHT", "BOTTOMRIGHT", OUT, -OUT })
  -- 兜底：拖拽条万一还是被内容盖住，主框自己收到按下时也按"离哪条边最近"判断是否缩放，
  -- 否则按在边上会被当成移动，表现就是"边缘拖不动宽度"
  f:SetScript("OnMouseDown", function(self, button)
    if button and button ~= "LeftButton" then return end
    if resizeState and resizeState.frame == self then return end
    local scale = uiScale(self)
    local x, y = GetCursorPosition()
    if not x then return end
    x, y = x / scale, y / scale
    local left, bottom = self:GetLeft(), self:GetBottom()
    local w, h = self:GetWidth(), self:GetHeight()
    if not left or not bottom or not w or not h then return end
    local dxl, dxr = x - left, left + w - x
    local dyt, dyb = bottom + h - y, y - bottom
    local nearL = dxl >= 0 and dxl <= GRIP_IN
    local nearR = dxr >= 0 and dxr <= GRIP_IN
    local nearT = dyt >= 0 and dyt <= GRIP_IN
    local nearB = dyb >= 0 and dyb <= GRIP_IN
    if not (nearL or nearR or nearT or nearB) then return end
    local point
    if (nearL or nearR) and (nearT or nearB) then
      point = (nearT and "TOP" or "BOTTOM") .. (nearL and "LEFT" or "RIGHT")
    elseif nearT then
      point = "TOP"
    elseif nearB then
      point = "BOTTOM"
    elseif nearL then
      point = "LEFT"
    else
      point = "RIGHT"
    end
    startResize(self, point)
  end)
  f:SetScript("OnMouseUp", function(self) stopResize(self) end)
  -- 主框被点过会被 Raise（SetToplevel），之后新建的内容层级可能追上来盖住拖拽条，
  -- 所以每次显示时都重新把拖拽条抬到最上面
  f:HookScript("OnShow", function()
    local grips = f._resizeGrips
    if not grips then return end
    local lv = (f:GetFrameLevel() or 1) + 100
    for i = 1, #grips do grips[i]:SetFrameLevel(lv) end
  end)
  f:HookScript("OnHide", function() stopResize(f) end)

  applyPaper(f, "background")

  -- AppBar
  f.header = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.header:SetPoint("TOPLEFT", 0, 0)
  f.header:SetPoint("TOPRIGHT", 0, 0)
  f.header:SetHeight(Theme.sizes.headerHeight)
  applyPaper(f.header, "panel")
  -- 顶部分割线
  local bar = f.header:CreateTexture(nil, "OVERLAY")
  bar:SetPoint("BOTTOMLEFT")
  bar:SetPoint("BOTTOMRIGHT")
  bar:SetHeight(1)
  Theme:SetColorTexture(bar, "border")

  -- 品牌 Logo + 标题（LEFT/RIGHT 锚点默认相对父级垂直居中）
  local logoSize = 28
  local logo = f.header:CreateTexture(nil, "ARTWORK")
  logo:SetSize(logoSize, logoSize)
  logo:SetPoint("LEFT", f.header, "LEFT", Theme.sizes.inset, 0)
  logo:SetTexture("Interface\\AddOns\\WGA\\Media\\logo")
  logo:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  f.logo = logo

  f.title = self:Text(f.header, "title", "WGA", "text")
  f.title:SetHeight(logoSize)
  f.title:SetJustifyV("MIDDLE")
  f.title:ClearAllPoints()
  f.title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
  f.title:SetPoint("TOP", logo, "TOP", 0, 0)
  f.title:SetPoint("BOTTOM", logo, "BOTTOM", 0, 0)

  f.close = self:CloseButton(f.header, 24)
  f.close:SetPoint("RIGHT", -12, 0)
  f.close:SetScript("OnClick", function() f:Hide() end)

  return f
end
