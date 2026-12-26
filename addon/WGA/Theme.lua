--[[ WGA 主题：多皮肤（默认暗色 / 浅色）
     所有色值集中在本文件；业务代码只按角色名取色（Theme:Color / ApplyText / SetColorTexture），
     皮肤切换时由本文件的登记表统一重绘，不在业务代码里散落色值。]]

WGA = WGA or {}
local Theme = {}
WGA.Theme = Theme

-- #hex → 0–1
local function hex(r, g, b, a)
  return { r / 255, g / 255, b / 255, a or 1 }
end

-- 默认：对齐桌面/Web 的 MUI 暗色（packages/wga-ui theme.ts）
local DARK = {
  background = hex(0x10, 0x15, 0x1c, 0.98),       -- #10151c
  panel = hex(0x1a, 0x22, 0x2d, 0.98),            -- paper #1a222d
  panelSoft = hex(0x14, 0x1b, 0x24, 0.98),
  row = hex(0x1e, 0x27, 0x33, 0.98),
  rowHover = hex(0x25, 0x30, 0x3e, 1),
  rowSelected = hex(0x1e, 0x3a, 0x30, 1),          -- primary 淡底
  rowWhispered = hex(0x2e, 0x25, 0x44, 1),         -- 已密语：紫调底色，与选中绿区分
  rowFollowed = hex(0x1a, 0x3d, 0x32, 1),          -- 关注置顶
  rowPinned = hex(0x3a, 0x30, 0x1c, 1),            -- 查询置顶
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
  -- 成员行底色（已报名在队 / 已报名 / 仅在队）
  memberSignedParty = hex(0x3d, 0x9b, 0x6e, 0.55),
  memberSignedOnly = hex(0x29, 0x33, 0x42, 0.92),
  memberPartyOnly = hex(0x38, 0x73, 0x9e, 0.55),
  -- 天赋树画布 / 系列底色（内容以图标为主，底色偏深）
  artWell = hex(0x0d, 0x11, 0x17, 0.60),
  artTint1 = hex(0x38, 0x29, 0x1f, 0.55),
  artTint2 = hex(0x1f, 0x2e, 0x38, 0.55),
  artTint3 = hex(0x24, 0x33, 0x24, 0.55),
}

-- 浅色：白底 + 深色文字；边框、行悬停/选中、输入框、下拉、选项卡都按可读性单独配
local LIGHT = {
  background = hex(0xe8, 0xec, 0xf2, 0.99),
  panel = hex(0xff, 0xff, 0xff, 0.99),
  panelSoft = hex(0xf3, 0xf6, 0xfa, 0.99),
  row = hex(0xff, 0xff, 0xff, 1),
  rowHover = hex(0xe9, 0xf1, 0xfb, 1),
  rowSelected = hex(0xd8, 0xe8, 0xfb, 1),
  rowWhispered = hex(0xef, 0xe7, 0xfb, 1),
  rowFollowed = hex(0xd9, 0xf0, 0xe4, 1),
  rowPinned = hex(0xfb, 0xf0, 0xd4, 1),
  button = hex(0xf4, 0xf6, 0xfa, 1),
  buttonHover = hex(0xe3, 0xea, 0xf4, 1),
  accent = hex(0x2a, 0x66, 0x94, 1),
  accentDark = hex(0x21, 0x52, 0x78, 1),
  secondary = hex(0x2f, 0x6f, 0x9a, 1),
  text = hex(0x1c, 0x25, 0x30, 1),
  textDark = hex(0xff, 0xff, 0xff, 1),
  muted = hex(0x55, 0x63, 0x73, 1),
  disabled = hex(0x93, 0x9e, 0xaa, 1),
  danger = hex(0xb0, 0x33, 0x2b, 1),
  warning = hex(0x8a, 0x5a, 0x00, 1),
  success = hex(0x1c, 0x77, 0x4b, 1),
  border = hex(0xc3, 0xce, 0xda, 1),
  chip = hex(0x2a, 0x66, 0x94, 0.16),
  memberSignedParty = hex(0x2a, 0x7a, 0x52, 0.22),
  memberSignedOnly = hex(0xf0, 0xf3, 0xf8, 0.95),
  memberPartyOnly = hex(0x2f, 0x6f, 0x9a, 0.20),
  artWell = hex(0xf1, 0xf4, 0xf9, 0.95),
  artTint1 = hex(0xf6, 0xef, 0xe8, 0.90),
  artTint2 = hex(0xea, 0xf1, 0xf8, 0.90),
  artTint3 = hex(0xec, 0xf5, 0xee, 0.90),
}

Theme.palettes = {
  dark = DARK,
  light = LIGHT,
}

-- 设置面板里的展示顺序与文案
Theme.skinOptions = {
  { id = "dark", label = "深色", hint = "当前 MUI 暗色（绿主色）" },
  { id = "light", label = "浅色", hint = "白底深字，适合亮环境" },
}

Theme.skin = "dark"
Theme.colors = DARK

Theme.sizes = {
  frameWidth = 1080,
  frameHeight = 760,
  -- 拖拽缩放的最小尺寸：大窗要容纳顶栏 Tab + 工具栏 + 详情双栏
  minFrameWidth = 900,
  minFrameHeight = 600,
  -- 窗口化小窗只留 LFG 工具栏和列表
  minCompactWidth = 560,
  minCompactHeight = 420,
  headerHeight = 56,
  footerHeight = 40,
  sidebarWidth = 260,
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
  small = "GameFontNormalSmall",
}

--[[ 皮肤切换的重绘登记表：
     - _papers  : 背景框（Backdrop）→ 底色角色名
     - _texts   : 文字 → 颜色角色名
     - _textures: 纯色/着色贴图 → 颜色角色名
     - _paints  : 控件自己的 paint 回调（按钮 / 行 / 选项卡等状态色）
     全部用弱键，控件销毁后自动从表里消失，不会越积越多。]]
Theme._papers = setmetatable({}, { __mode = "k" })
Theme._texts = setmetatable({}, { __mode = "k" })
Theme._textures = setmetatable({}, { __mode = "k" })
Theme._paints = setmetatable({}, { __mode = "k" })
Theme._skinHandlers = {}

function Theme:Color(name)
  return self.colors[name] or self.colors.text
end

function Theme:IsLight()
  return self.skin == "light"
end

function Theme:SetColorTexture(tex, colorName)
  if not tex then return end
  local c = self:Color(colorName)
  tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  self._textures[tex] = colorName or "text"
end

function Theme:ApplyText(fs, colorName)
  if not fs then return end
  local key = colorName or "text"
  local c = self:Color(key)
  fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
  self._texts[fs] = key
end

--- 背景框登记（Widgets 里建 Paper 时调用）
function Theme:RegisterPaper(frame, bgName)
  if not frame then return end
  local key = bgName or "panel"
  self._papers[frame] = key
  self:PaintPaper(frame, key)
end

function Theme:PaintPaper(frame, bgName)
  if not frame or not frame.SetBackdropColor then return end
  local bg = self:Color(bgName or "panel")
  local border = self:Color("border")
  pcall(function()
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], 1)
  end)
end

--- 控件状态色回调登记（按钮 / 行 / 关闭钮 / 选项卡等）；同一控件可登记多个
--- 回调挂在控件自己的表上，登记表只存 true，避免弱键表被值反向引用而无法回收
function Theme:AddPaint(frame, fn)
  if not frame or type(fn) ~= "function" then return end
  local list = frame._themePaints
  if not list then
    list = {}
    frame._themePaints = list
  end
  for i = 1, #list do
    if list[i] == fn then return end
  end
  list[#list + 1] = fn
  self._paints[frame] = true
end

--- 皮肤切换后的额外刷新（业务面板重画）
function Theme:OnSkinChange(fn)
  if type(fn) == "function" then
    self._skinHandlers[#self._skinHandlers + 1] = fn
  end
end

local function snapshotKeys(t)
  local out = {}
  for k in pairs(t) do out[#out + 1] = k end
  return out
end

--- 按当前皮肤重绘所有登记过的控件
function Theme:RepaintAll()
  local papers = snapshotKeys(self._papers)
  for i = 1, #papers do
    local f = papers[i]
    local bgName = self._papers[f]
    if f and bgName then self:PaintPaper(f, bgName) end
  end
  local textures = snapshotKeys(self._textures)
  for i = 1, #textures do
    local tex = textures[i]
    local colorName = self._textures[tex]
    if tex and colorName then self:SetColorTexture(tex, colorName) end
  end
  local texts = snapshotKeys(self._texts)
  for i = 1, #texts do
    local fs = texts[i]
    local colorName = self._texts[fs]
    if fs and colorName then self:ApplyText(fs, colorName) end
  end
  local paints = snapshotKeys(self._paints)
  for i = 1, #paints do
    local frame = paints[i]
    local list = frame and frame._themePaints
    if type(list) == "table" then
      for j = 1, #list do
        pcall(list[j])
      end
    end
  end
end

local function savedSkinId()
  local id = type(WGADB) == "table" and type(WGADB.ui) == "table" and WGADB.ui.skin
  if type(id) == "string" and Theme.palettes[id] then return id end
  return nil
end

--- 立即切换皮肤并持久化（SavedVariables: WGADB.ui.skin）
function Theme:SetSkin(id)
  if type(id) ~= "string" or not self.palettes[id] then return false end
  self.skin = id
  self.colors = self.palettes[id]
  if type(WGADB) == "table" then
    WGADB.ui = type(WGADB.ui) == "table" and WGADB.ui or {}
    WGADB.ui.skin = id
  end
  self:RepaintAll()
  for i = 1, #self._skinHandlers do
    local ok, err = pcall(self._skinHandlers[i], id)
    if not ok then
      print("|cffff6666WGA|r 皮肤刷新失败: " .. tostring(err))
    end
  end
  return true
end

function Theme:GetSkinOptions()
  return self.skinOptions
end

--- 启动时按存档选择皮肤（不写回、不重绘）
function Theme:LoadSkin()
  local id = savedSkinId() or "dark"
  self.skin = id
  self.colors = self.palettes[id] or DARK
  return id
end

Theme:LoadSkin()

--- 供设置面板调用：切皮肤 + 刷新设置面板选中态
function WGA.SetSkin(id)
  local ok = Theme:SetSkin(id)
  if ok and WGA.RefreshSettingsPanel then WGA.RefreshSettingsPanel() end
  return ok
end
