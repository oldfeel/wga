--[[ WGA 主题：对齐桌面/Web 的 MUI 暗色（packages/wga-ui theme.ts）]]

WGA = WGA or {}
local Theme = {}
WGA.Theme = Theme

-- #hex → 0–1
local function hex(r, g, b, a)
  return { r / 255, g / 255, b / 255, a or 1 }
end

-- 与 @wga/ui createTheme palette 一致
Theme.colors = {
  background = hex(0x10, 0x15, 0x1c, 0.98),       -- #10151c
  panel = hex(0x1a, 0x22, 0x2d, 0.98),            -- paper #1a222d
  panelSoft = hex(0x14, 0x1b, 0x24, 0.98),
  row = hex(0x1e, 0x27, 0x33, 0.98),
  rowHover = hex(0x25, 0x30, 0x3e, 1),
  rowSelected = hex(0x1e, 0x3a, 0x30, 1),          -- primary 淡底
  button = hex(0x24, 0x2e, 0x3a, 1),              -- outlined 底
  buttonHover = hex(0x2e, 0x3a, 0x48, 1),
  accent = hex(0x3d, 0x9b, 0x6e, 1),              -- primary #3d9b6e
  accentDark = hex(0x2f, 0x7a, 0x56, 1),
  secondary = hex(0x2f, 0x6f, 0x9a, 1),           -- #2f6f9a
  text = hex(0xe8, 0xee, 0xf6, 1),                -- #e8eef6
  textDark = hex(0x0a, 0x12, 0x0e, 1),
  muted = hex(0x95, 0xa6, 0xb8, 1),               -- #95a6b8
  disabled = hex(0x5a, 0x68, 0x78, 1),
  danger = hex(0xe0, 0x8a, 0x8a, 1),              -- #e08a8a
  warning = hex(0xe0, 0xb0, 0x5a, 1),
  success = hex(0x3d, 0x9b, 0x6e, 1),
  border = hex(0x2a, 0x35, 0x44, 1),              -- divider #2a3544
  chip = hex(0x3d, 0x9b, 0x6e, 0.18),
}

Theme.sizes = {
  frameWidth = 780,
  frameHeight = 560,
  headerHeight = 56,
  footerHeight = 40,
  sidebarWidth = 268,
  rowHeight = 52,
  gap = 8,          -- MUI 8px grid
  inset = 16,
  radius = 8,       -- shape.borderRadius（视觉用边距近似）
  buttonHeight = 32,
}

Theme.fonts = {
  title = "GameFontNormalLarge",
  heading = "GameFontNormal",
  body = "GameFontHighlight",
  small = "GameFontDisableSmall",
}

function Theme:Color(name)
  return self.colors[name] or self.colors.text
end

function Theme:SetColorTexture(tex, colorName)
  if not tex then return end
  local c = self:Color(colorName)
  tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

function Theme:ApplyText(fs, colorName)
  if not fs then return end
  local c = self:Color(colorName or "text")
  fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end
