--[[ 调试：默认关闭。打开后把 WGA 的错误放到可复制的输入框里。 ]]

WGA = WGA or {}

local ADDON_FOLDERS = {
  "WGA",
  "WGA_Chat",
  "WGA_Orders",
  "WGA_Upgrade",
  "WGA_Lfg",
  "WGA_Charity",
  "WGA_Guild",
  "WGA_Tooltip",
  "WGA_Merchant",
  "WGA_Class",
  "WGA_Bridge",
}

local seen = {}
local frame
local edit
local scroll
local title
local prevHandler
local ourHandler
local handling = false

local function debugOn()
  return WGADB and WGADB.debug == true
end

function WGA.DebugOn()
  return debugOn()
end

function WGA.SetDebug(on)
  WGADB = WGADB or {}
  WGADB.debug = on and true or false
end

local function safeText(value)
  local ok, text = pcall(tostring, value)
  if ok and type(text) == "string" then return text end
  return ""
end

local function mentionsWga(text)
  if type(text) ~= "string" or text == "" then return false end
  local normalized = text:gsub("\\", "/")
  for i = 1, #ADDON_FOLDERS do
    local folder = ADDON_FOLDERS[i]
    if normalized:find("AddOns/" .. folder .. "/", 1, true) or normalized:find("AddOns/" .. folder .. ":", 1, true) then
      return true
    end
  end
  return false
end

local function captureStack()
  if type(debugstack) ~= "function" then return "" end
  local ok, stack = pcall(debugstack, 3)
  if ok and type(stack) == "string" then return stack end
  ok, stack = pcall(debugstack, 2)
  if ok and type(stack) == "string" then return stack end
  return ""
end

local function captureLocals()
  if type(debuglocals) ~= "function" then return "" end
  local ok, locals = pcall(debuglocals, 4)
  if ok and type(locals) == "string" then return locals end
  ok, locals = pcall(debuglocals, 3)
  if ok and type(locals) == "string" then return locals end
  return ""
end

local function formatReport(count, message, stack, locals, where)
  local lines = {
    tostring(count or 1) .. "x " .. safeText(message),
  }
  if type(where) == "string" and where ~= "" then
    lines[#lines + 1] = "位置: " .. where
  end
  if WGA.VERSION then
    lines[#lines + 1] = "版本: " .. tostring(WGA.VERSION)
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "--debugstack--"
  lines[#lines + 1] = (type(stack) == "string" and stack ~= "") and stack or "无"
  lines[#lines + 1] = ""
  lines[#lines + 1] = "--debuglocals--"
  lines[#lines + 1] = (type(locals) == "string" and locals ~= "") and locals or "无"
  return table.concat(lines, "\n")
end

local function ensureFrame()
  if frame then return frame end
  local parent = UIParent or WorldFrame
  frame = CreateFrame("Frame", "WGADebugFrame", parent, "BackdropTemplate")
  frame:SetSize(560, 360)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  if frame.SetBackdrop then
    frame:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    frame:SetBackdropColor(0.08, 0.09, 0.11, 0.96)
    frame:SetBackdropBorderColor(0.25, 0.28, 0.32, 1)
  end

  title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 12, -10)
  title:SetText("WGA 调试")

  local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  hint:SetText("点进输入框后可全选复制。")

  local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  close:SetSize(72, 22)
  close:SetPoint("TOPRIGHT", -10, -8)
  close:SetText("关闭")
  close:SetScript("OnClick", function() frame:Hide() end)

  local selectAll = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  selectAll:SetSize(72, 22)
  selectAll:SetPoint("RIGHT", close, "LEFT", -6, 0)
  selectAll:SetText("全选")
  selectAll:SetScript("OnClick", function()
    if not edit then return end
    edit:SetFocus()
    edit:HighlightText()
  end)

  scroll = CreateFrame("ScrollFrame", "WGADebugScroll", frame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 12, -52)
  scroll:SetPoint("BOTTOMRIGHT", -32, 12)

  edit = CreateFrame("EditBox", nil, scroll)
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  edit:SetFontObject(ChatFontNormal or GameFontHighlight)
  edit:SetWidth(500)
  scroll:SetScript("OnSizeChanged", function(self, width)
    if edit and width and width > 20 then edit:SetWidth(width - 8) end
  end)
  edit:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    frame:Hide()
  end)
  edit:SetScript("OnTextChanged", function(self)
    local height = 280
    if self.GetStringHeight then
      local ok, textHeight = pcall(self.GetStringHeight, self)
      if ok and tonumber(textHeight) then
        height = math.max(280, tonumber(textHeight) + 16)
      end
    end
    self:SetHeight(height)
    if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
  end)
  scroll:SetScrollChild(edit)
  frame:Hide()
  return frame
end

local function showReport(key, text, reopen)
  local box = ensureFrame()
  if not box then return end
  edit:SetText(text or "")
  edit:SetCursorPosition(0)
  if title then
    title:SetText("WGA 调试")
  end
  if reopen or not box:IsShown() then
    box:Show()
    edit:SetFocus()
    edit:HighlightText()
  end
  seen[key] = seen[key] or { count = 1 }
  seen[key].text = text
end

local function present(message, stack, locals, where)
  if not debugOn() then return end
  local msg = safeText(message)
  if msg == "" then return end
  local key = msg .. "\n" .. safeText(where)
  local item = seen[key]
  local first = item == nil
  if not item then
    item = { count = 1 }
    seen[key] = item
  else
    item.count = (item.count or 1) + 1
  end
  local text = formatReport(item.count, msg, stack, locals, where)
  item.text = text
  -- 同一条错误只加次数。窗口还开着就刷新；已经关掉则不再弹。
  if first then
    showReport(key, text, true)
  elseif frame and frame:IsShown() then
    showReport(key, text, false)
  end
end

function WGA.ReportDebug(err, where)
  if not debugOn() then return end
  if handling then return end
  handling = true
  local ok, fail = pcall(present, err, captureStack(), "", where)
  handling = false
  if not ok then
    -- 弹窗自己失败时不要再进调试，避免套娃。
    return fail
  end
end

ourHandler = function(message)
  if not handling and debugOn() then
    local msg = safeText(message)
    local stack = captureStack()
    if mentionsWga(msg) or mentionsWga(stack) then
      handling = true
      pcall(present, msg, stack, captureLocals(), nil)
      handling = false
    end
  end
  if type(prevHandler) == "function" and prevHandler ~= ourHandler then
    return prevHandler(message)
  end
end

local function hookHandler()
  if type(geterrorhandler) ~= "function" or type(seterrorhandler) ~= "function" then return end
  local current = geterrorhandler()
  if current == ourHandler then return end
  prevHandler = current
  seterrorhandler(ourHandler)
end

hookHandler()

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
  hookHandler()
end)
