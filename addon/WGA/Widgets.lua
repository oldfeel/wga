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
  local bg = Theme:Color(bgName or "panel")
  local border = Theme:Color("border")
  if not ensureBackdrop(frame) then return end
  pcall(function()
    frame:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
      insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], 1)
  end)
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
function Widgets:Button(parent, text, width, height)
  local btn = CreateFrame("Button", nil, parent)
  local h = height or Theme.sizes.buttonHeight
  btn:SetSize(width or 100, h)

  applyPaper(btn, "button")

  btn.label = self:Text(btn, "body", text, "text")
  btn.label:SetPoint("CENTER")
  -- MUI：无全大写，字重偏粗（暴雪字体近似）
  btn.label:SetShadowColor(0, 0, 0, 0)

  local function paint()
    local border = Theme:Color("border")
    if btn.selected or btn.variant == "contained" then
      local acc = (btn.hovered and not btn.selected) and Theme:Color("accentDark") or Theme:Color("accent")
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
      Theme:ApplyText(btn.label, "text")
    else
      local bg = Theme:Color("button")
      if btn.SetBackdropColor then
        btn:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        btn:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      Theme:ApplyText(btn.label, "text")
    end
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

  row.title = self:Text(row, "body", "", "text")
  row.title:SetPoint("TOPLEFT", 12, -8)
  row.title:SetPoint("TOPRIGHT", -12, -8)
  row.title:SetJustifyH("LEFT")

  row.sub = self:Text(row, "small", "", "muted")
  row.sub:SetPoint("BOTTOMLEFT", 12, 8)
  row.sub:SetPoint("BOTTOMRIGHT", -12, 8)
  row.sub:SetJustifyH("LEFT")

  local function paint()
    local border = Theme:Color("border")
    if row.selected then
      local bg = Theme:Color("rowSelected")
      if row.SetBackdropColor then
        row:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        row:SetBackdropBorderColor(border[1], border[2], border[3], 1)
      end
      row.leftBar:Show()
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

  row:SetScript("OnEnter", function(self)
    self.hovered = true
    paint()
  end)
  row:SetScript("OnLeave", function(self)
    self.hovered = false
    paint()
  end)
  row:SetSelected(false)
  return row
end

function Widgets:Input(parent, width, height)
  local h = height or 24
  local wrap = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  wrap:SetSize((width or 200) + 4, h + 6)
  applyPaper(wrap, "background")

  local box = CreateFrame("EditBox", nil, wrap)
  box:SetPoint("LEFT", 8, 0)
  box:SetPoint("RIGHT", -8, 0)
  box:SetHeight(h)
  box:SetAutoFocus(false)
  box:SetFontObject(Theme.fonts.body)
  box:SetTextInsets(0, 0, 0, 0)
  local c = Theme:Color("text")
  box:SetTextColor(c[1], c[2], c[3], 1)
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

--- MUI Chip 小标签
function Widgets:Chip(parent, text, colorName)
  local chip = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  chip:SetHeight(20)
  applyPaper(chip, "chip")
  local acc = Theme:Color(colorName or "accent")
  if chip.SetBackdropColor then
    chip:SetBackdropColor(acc[1], acc[2], acc[3], 0.2)
    chip:SetBackdropBorderColor(acc[1], acc[2], acc[3], 0.55)
  end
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
    Theme:ApplyText(self.label, cname or "accent")
    local nw = (self.label:GetStringWidth() or 40) + 16
    self:SetWidth(math.max(48, nw))
  end
  return chip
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
    if not (InCombatLockdown and InCombatLockdown()) then self:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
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
  setTex(bar, Theme:Color("border"))

  f.title = self:Text(f.header, "title", "WGA", "text")
  f.title:SetPoint("LEFT", Theme.sizes.inset, 0)

  f.close = self:Button(f.header, "✕", 36, 28)
  f.close:SetPoint("RIGHT", -10, 0)
  f.close:SetScript("OnClick", function() f:Hide() end)

  return f
end
