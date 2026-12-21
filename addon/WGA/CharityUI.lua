--[[ 公益界面：主窗口目录、设置、值班浮层 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets
local panel
local overlay
local settingsHost
local settingsChecks = {}
local syntaxBox
local filterMode = "all"

local function db()
  return WGA.CharityDB and WGA.CharityDB() or {}
end

local function serviceText(csv)
  local names = {}
  local defs = WGA.CharityServices and WGA.CharityServices() or {}
  for id in string.gmatch(tostring(csv or ""), "[^,]+") do
    local def = defs[id]
    names[#names + 1] = def and def.label or id
  end
  if #names == 0 then return "未公开服务" end
  return table.concat(names, " / ")
end

function WGA.MountCharitySettings(page)
  if not page or not Widgets then return end
  settingsHost = page
  settingsChecks = {}
  local scroll = Widgets:ScrollArea(page, 400, 400)
  scroll:SetPoint("TOPLEFT", 0, -28)
  scroll:SetPoint("BOTTOMRIGHT", 0, 0)
  scroll:SetContentHeight(680)
  page = scroll.child
  local y = -8
  local function check(label, getter, setter)
    local row = Widgets:Check(page, label)
    row:SetPoint("TOPLEFT", 0, y)
    row.getter = getter
    row:SetChecked(getter() and true or false)
    row:SetOnClick(function(self)
      setter(self:GetChecked() and true or false)
      if WGA.RefreshCharityOverlay then WGA.RefreshCharityOverlay() end
    end)
    settingsChecks[#settingsChecks + 1] = row
    y = y - 28
    return row
  end
  check("开启公益值班", function() return db().enabled end, function(v)
    db().enabled = v
    if WGA.RefreshCharityOverlay then WGA.RefreshCharityOverlay() end
  end)
  check("显示值班浮层", function() return db().show_overlay end, function(v)
    db().show_overlay = v
    if WGA.RefreshCharityOverlay then WGA.RefreshCharityOverlay() end
  end)
  check("公开值班（向公益频道广播自己）", function() return db().public_duty end, function(v)
    db().public_duty = v
    if v and WGA.CharityJoinChannel then WGA.CharityJoinChannel() end
    if v and WGA.CharityHeartbeat then WGA.CharityHeartbeat() end
  end)
  check("只接受本会请求", function() return db().scope == "guild" end, function(v)
    db().scope = v and "guild" or "all"
  end)
  local labels = {
    buff = "Buff",
    portal = "开门",
    teleport = "传送",
    lockbox = "免费开箱子",
    layer = "愿意帮人切位面",
  }
  local ids = WGA.CharityClassServiceIds and WGA.CharityClassServiceIds() or { "layer" }
  for _, id in ipairs(ids) do
    check(labels[id] or id, function() return db().services[id] end, function(v) db().services[id] = v end)
  end
  local syntaxLabel = Widgets:Text(page, "body", "密语语法前缀", "text")
  syntaxLabel:SetPoint("TOPLEFT", 0, y - 4)
  local box = Widgets:Input(page, 120, 22)
  box:SetPoint("LEFT", syntaxLabel, "RIGHT", 12, 0)
  box:SetText(db().syntax or "公益")
  box:SetScript("OnEnterPressed", function(self)
    local v = tostring(self:GetText() or ""):match("^%s*(.-)%s*$") or ""
    if v == "" then v = "公益" end
    db().syntax = v
    self:SetText(v)
    self:ClearFocus()
  end)
  syntaxBox = box
  y = y - 36
  local example = "公益 位面"
  local words = { buff = "buff", portal = "开门", teleport = "传送", lockbox = "开锁", layer = "位面" }
  if ids[1] and words[ids[1]] then example = "公益 " .. words[ids[1]] end
  local hint = Widgets:Text(page, "small",
    "对方密语「" .. example .. "」等会进入队列。入队后自动回复前面人数和预计时间。默认不加入、不广播；打开公益页签才加入频道，只有勾选公开值班才广播角色名、区域、值班状态和公益内容。不广播坐标，也不广播别人的信息。频道人数有上限，列表可能不全。频道名后面的数字是聊天实例，同一区域也不等于在同一个公益频道。",
    "muted")
  hint:SetPoint("TOPLEFT", 0, y)
  hint:SetPoint("TOPRIGHT", 0, y)
  hint:SetJustifyH("LEFT")
  if hint.SetWordWrap then hint:SetWordWrap(true) end
  y = y - 78
  if WGA.CharityServiceAllowed and WGA.CharityServiceAllowed("lockbox") then
    local lock = Widgets:Text(page, "small",
      "免费开箱子只接受免费请求。潜行者开锁技能会显示在公益页。自 2026 年 11 月 22 日起，锁箱预览和部分拾取被临时关闭；现在开锁后物品会直接进入开锁者背包，箱子无法按原样退回。当前帮人开箱，物品会进你的背包，需要当面退还。建议等预览恢复后再公开这项服务。预览恢复前请保持关闭。",
      "muted")
    lock:SetPoint("TOPLEFT", 0, y)
    lock:SetPoint("TOPRIGHT", 0, y)
    lock:SetJustifyH("LEFT")
    if lock.SetWordWrap then lock:SetWordWrap(true) end
    y = y - 78
  end
  local layer = Widgets:Text(page, "small",
    "切位面：双方应在同一区域。请求方点「请他邀请我」，提供者点「邀请」。请求方自己接受邀请并点「立即刷新」。战斗中、死亡、副本内、排队中会先停接。切位面有每小时次数限制，切太勤会失败。第一期不列位面编号。",
    "muted")
  layer:SetPoint("TOPLEFT", 0, y)
  layer:SetPoint("TOPRIGHT", 0, y)
  layer:SetJustifyH("LEFT")
  if layer.SetWordWrap then layer:SetWordWrap(true) end
end

function WGA.RefreshCharitySettings()
  for _, row in ipairs(settingsChecks) do
    if row.getter then row:SetChecked(row.getter() and true or false) end
  end
  if syntaxBox and syntaxBox.SetText then
    syntaxBox:SetText(db().syntax or "公益")
  end
end

local function ensureOverlay()
  if overlay or not Widgets or not Theme then return overlay end
  local f = Widgets:Panel(UIParent)
  f:SetSize(260, 118)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    db().overlay = { point = point, rel = rel, x = x, y = y }
  end)
  local pos = db().overlay or {}
  f:SetPoint(pos.point or "CENTER", UIParent, pos.rel or "CENTER", pos.x or 0, pos.y or 180)
  f.title = Widgets:Text(f, "body", "公益队列", "text")
  f.title:SetPoint("TOPLEFT", 10, -8)
  f.close = Widgets:Button(f, "关闭", 48, 20)
  f.close:SetPoint("TOPRIGHT", -8, -6)
  f.close:SetScript("OnClick", function()
    db().show_overlay = false
    f:Hide()
    if WGA.RefreshCharitySettings then WGA.RefreshCharitySettings() end
  end)
  f.body = Widgets:Text(f, "small", "", "muted")
  f.body:SetPoint("TOPLEFT", 10, -30)
  f.body:SetPoint("TOPRIGHT", -10, -30)
  f.body:SetJustifyH("LEFT")
  if f.body.SetWordWrap then f.body:SetWordWrap(true) end
  f.go = Widgets:Button(f, "处理当前", 88, 24)
  f.go:SetContained(true)
  f.go:SetPoint("BOTTOMLEFT", 10, 8)
  f.go:SetScript("OnClick", function()
    if WGA.CharityHandleCurrent then WGA.CharityHandleCurrent() end
  end)
  f:Hide()
  overlay = f
  return f
end

function WGA.RefreshCharityOverlay()
  local c = db()
  local f = ensureOverlay()
  if not f then return end
  local q = WGA.CharityQueue and WGA.CharityQueue() or {}
  if not c.enabled or not c.show_overlay then
    f:Hide()
    return
  end
  if #q == 0 then
    f.body:SetText("当前没有排队")
    if f.go then f.go:SetLabel("处理当前") end
    f:Show()
    return
  end
  local cur = q[1]
  local defs = WGA.CharityServices and WGA.CharityServices() or {}
  local label = defs[cur.service] and defs[cur.service].label or cur.service
  f.body:SetText(string.format("%s\n%s\n前面还有 %d 人", tostring(cur.name), tostring(label), math.max(0, #q - 1)))
  if f.go then f.go:SetLabel(cur.service == "layer" and "邀请" or "处理当前") end
  f:Show()
end

local function paintList()
  if not panel then return end
  for _, line in ipairs(panel.lines or {}) do line:Hide() end
  local rows = WGA.CharityPeers and WGA.CharityPeers(filterMode) or {}
  if #rows == 0 then
    panel.empty:SetText("还没有听到其他公益玩家。打开本页会加入公益频道；只有自愿公开值班的人才会出现在这里。列表可能不全。")
    panel.empty:Show()
    panel.list:SetContentHeight(1)
    return
  end
  panel.empty:Hide()
  panel.lines = panel.lines or {}
  local listW = (panel.list.child and panel.list.child:GetWidth()) or 500
  for i, peer in ipairs(rows) do
    local line = panel.lines[i]
    if not line then
      line = Widgets:Row(panel.list.child, listW, 44)
      line:SetScript("OnClick", function(self)
        local d = self.data
        if d and d.name and ChatFrame_SendTell then
          ChatFrame_SendTell(d.name)
        elseif d and d.name and ChatFrame_OpenChat then
          ChatFrame_OpenChat("/w " .. d.name .. " ")
        end
      end)
      line.ask = Widgets:Button(line, "请他邀请我", 96, 22)
      line.ask:SetPoint("RIGHT", -8, 0)
      line.ask:SetScript("OnClick", function(self)
        local parent = self:GetParent()
        local d = parent and parent.data
        if d and d.name and WGA.CharityRequestLayer then
          WGA.CharityRequestLayer(d.name)
        end
      end)
      panel.lines[i] = line
    end
    line.data = peer
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 48))
    line:SetWidth(listW)
    line.title:SetText(tostring(peer.name or "?"))
    local bits = {
      peer.zone ~= "" and peer.zone or "区域未知",
      peer.duty and "值班中" or "未值班",
      serviceText(peer.services),
    }
    line.sub:SetText(table.concat(bits, " · "))
    local wantsLayer = tostring(peer.services or ""):find("layer", 1, true)
    local myZone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    local sameZone = myZone == "" or peer.zone == "" or peer.zone == myZone
    if wantsLayer and sameZone and peer.duty then line.ask:Show() else line.ask:Hide() end
    line:Show()
  end
  panel.list:SetContentHeight(math.max(40, #rows * 48))
end

function WGA.MountCharityPanel(parent)
  if panel then return panel end
  if not Widgets or not Theme or not parent then return nil end
  local p = Widgets:Panel(parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()
  p.title = Widgets:Text(p, "heading", "公益", "text")
  p.title:SetPoint("TOPLEFT", 12, -10)
  p.note = Widgets:Text(p, "small", "", "muted")
  p.note:SetPoint("TOPLEFT", 12, -34)
  p.note:SetPoint("TOPRIGHT", -12, -34)
  p.note:SetJustifyH("LEFT")
  local allBtn = Widgets:Button(p, "全部", 64, 24)
  allBtn:SetPoint("TOPLEFT", 12, -58)
  allBtn:SetScript("OnClick", function()
    filterMode = "all"
    paintList()
  end)
  local guildBtn = Widgets:Button(p, "本会", 64, 24)
  guildBtn:SetPoint("LEFT", allBtn, "RIGHT", 6, 0)
  guildBtn:SetScript("OnClick", function()
    filterMode = "guild"
    paintList()
  end)
  p.allBtn = allBtn
  p.guildBtn = guildBtn
  p.list = Widgets:ScrollArea(p, 600, 360)
  p.list:SetPoint("TOPLEFT", 12, -92)
  p.list:SetPoint("BOTTOMRIGHT", -12, 12)
  p.empty = Widgets:Text(p.list, "small", "", "muted")
  p.empty:SetPoint("TOPLEFT", 8, -8)
  p.empty:SetPoint("RIGHT", p.list, "RIGHT", -8, 0)
  p.empty:SetJustifyH("LEFT")
  if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end
  p.lines = {}
  panel = p
  return p
end

function WGA.ShowCharityPanel(parent)
  local p = WGA.MountCharityPanel(parent)
  if not p then return end
  if WGA.CharityJoinChannel then WGA.CharityJoinChannel() end
  if WGA.CharityHeartbeat then WGA.CharityHeartbeat() end
  p:Show()
  WGA.RefreshCharityPanel()
  WGA.RefreshCharityOverlay()
end

function WGA.HideCharityPanel()
  if panel then panel:Hide() end
end

function WGA.RefreshCharityPanel()
  if not panel or not panel:IsShown() then
    WGA.RefreshCharityOverlay()
    return
  end
  local c = db()
  local lock = WGA.CharityLockpickingRank and WGA.CharityLockpickingRank() or 0
  local _, classFile = UnitClass("player")
  local bits = {
    c.enabled and "值班已开" or "值班未开",
  }
  if classFile == "ROGUE" then
    bits[#bits + 1] = "开锁 " .. tostring(lock)
  end
  bits[#bits + 1] = "只写区域，不承诺走过去就能找到"
  panel.note:SetText(table.concat(bits, " · "))
  if panel.allBtn then panel.allBtn:SetSelected(filterMode == "all") end
  if panel.guildBtn then panel.guildBtn:SetSelected(filterMode == "guild") end
  paintList()
  WGA.RefreshCharityOverlay()
end
