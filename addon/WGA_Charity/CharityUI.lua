--[[ 公益界面：主窗口目录、设置、值班浮层 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets
local panel
local overlay
local settingsHost
local settingsChecks = {}
local syntaxBox
local noteBox
local layerWhisperBox
local whoSearchBox
local whoSearch = ""
local filterMode = "all"
local category = "buff"
local CAT_ORDER = { "buff", "portal", "teleport", "lockbox", "layer" }
local CAT_LABEL = {
  buff = "Buff",
  portal = "开门",
  teleport = "传送",
  lockbox = "开箱子",
  layer = "切位面",
}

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
  scroll:SetContentHeight(720)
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
  -- 前期不显示「只接受本会请求」，入口以后再恢复。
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
  local noteLabel = Widgets:Text(page, "body", "备注", "text")
  noteLabel:SetPoint("TOPLEFT", 0, y - 4)
  local note = Widgets:Input(page, 280, 22)
  note:SetPoint("LEFT", noteLabel, "RIGHT", 12, 0)
  note:SetText((WGA.CharityNote and WGA.CharityNote()) or db().note or "")
  local function saveNote(self)
    local v = tostring(self:GetText() or "")
    if WGA.CharitySetNote then
      v = WGA.CharitySetNote(v) or ""
    else
      db().note = v
    end
    self:SetText(v)
  end
  note:SetScript("OnEnterPressed", function(self)
    saveNote(self)
    self:ClearFocus()
  end)
  note:SetScript("OnEditFocusLost", saveNote)
  noteBox = note
  y = y - 36
  local example = "公益 位面"
  local words = { buff = "buff", portal = "开门", teleport = "传送", lockbox = "开锁", layer = "位面" }
  if ids[1] and words[ids[1]] then example = "公益 " .. words[ids[1]] end
  local hint = Widgets:Text(page, "small",
    "对方密语「" .. example .. "」等会进入队列。入队后自动回复前面人数和预计时间。默认不加入、不广播；打开公益页签才加入频道，只有勾选公开值班才广播角色名、区域、值班状态、公益内容和备注。不广播坐标，也不广播别人的信息。频道人数有上限，列表可能不全。频道名后面的数字是聊天实例，同一区域也不等于在同一个公益频道。",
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
    "切位面：双方应在同一区域。请求方在切位面页查询本区并点「询问切位面」，提供者点「邀请」。请求方自己接受邀请并点「立即刷新」。战斗中、死亡、副本内、排队中会先停接。切位面有每小时次数限制，切太勤会失败。第一期不列位面编号。",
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
  if noteBox and noteBox.SetText then
    noteBox:SetText((WGA.CharityNote and WGA.CharityNote()) or db().note or "")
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

local function openTell(name)
  if not name or name == "" then return end
  if ChatFrame_SendTell then
    ChatFrame_SendTell(name)
  elseif ChatFrame_OpenChat then
    ChatFrame_OpenChat("/w " .. name .. " ")
  end
end

local function myPlace()
  local sub = ""
  if GetSubZoneText then
    local ok, text = pcall(GetSubZoneText)
    if ok and type(text) == "string" then sub = text end
  end
  sub = tostring(sub or ""):match("^%s*(.-)%s*$") or ""
  if sub ~= "" then return sub end
  if GetRealZoneText then
    local ok, text = pcall(GetRealZoneText)
    if ok and type(text) == "string" then
      return tostring(text):match("^%s*(.-)%s*$") or ""
    end
  end
  return ""
end

local function whoMatches(who, query)
  if query == "" then return true end
  local q = string.lower(query)
  local function hit(value)
    local text = string.lower(tostring(value or ""))
    return text:find(q, 1, true) ~= nil
  end
  return hit(who.zone) or hit(who.name) or hit(who.className)
end

local function paintCats()
  if not panel or not panel.catLines then return end
  for i, id in ipairs(CAT_ORDER) do
    local line = panel.catLines[i]
    if line then
      line:SetSelected(category == id)
    end
  end
end

local function paintList()
  if not panel then return end
  for _, line in ipairs(panel.lines or {}) do line:Hide() end
  for _, line in ipairs(panel.whoLines or {}) do line:Hide() end
  panel.lines = panel.lines or {}
  panel.whoLines = panel.whoLines or {}
  local listW = (panel.list.child and panel.list.child:GetWidth()) or 420
  local y = 0
  local layer = category == "layer"
  if panel.dutyHead then panel.dutyHead:Hide() end
  if panel.whoHead then panel.whoHead:Hide() end
  if panel.whoStatus then panel.whoStatus:Hide() end
  if not layer then
    panel.empty:Hide()
    local rows = WGA.CharityPeers and WGA.CharityPeers(category) or {}
    if panel.dutyHead then
      panel.dutyHead:ClearAllPoints()
      panel.dutyHead:SetPoint("TOPLEFT", 4, 0)
      panel.dutyHead:SetText((CAT_LABEL[category] or category) .. " · 公开值班")
      panel.dutyHead:Show()
    end
    y = 20
    if #rows == 0 then
      panel.empty:ClearAllPoints()
      panel.empty:SetPoint("TOPLEFT", 8, -y)
      panel.empty:SetPoint("RIGHT", panel.list.child, "RIGHT", -8, 0)
      panel.empty:SetText("还没有听到公开这项服务的值班玩家。打开本页会加入公益频道；只有自愿公开值班的人才会出现在这里。列表可能不全。")
      panel.empty:Show()
      y = y + 36
    else
      for i, peer in ipairs(rows) do
        local line = panel.lines[i]
        if not line then
          line = Widgets:Row(panel.list.child, listW, 44)
          line:SetScript("OnClick", function(self)
            local d = self.data
            if d then openTell(d.name) end
          end)
          panel.lines[i] = line
        end
        if line.ask then line.ask:Hide() end
        line.data = peer
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetWidth(listW)
        line.title:SetText(tostring(peer.name or "?"))
        local bits = {
          peer.zone ~= "" and peer.zone or "区域未知",
          serviceText(peer.services),
        }
        if peer.note and peer.note ~= "" then bits[#bits + 1] = peer.note end
        line.sub:SetText(table.concat(bits, " · "))
        line:Show()
        y = y + 48
      end
    end
  else
    panel.empty:Hide()
    if panel.whoHead then
      panel.whoHead:ClearAllPoints()
      panel.whoHead:SetPoint("TOPLEFT", 4, 0)
      panel.whoHead:Show()
    end
    y = 20
    local status = WGA.CharityWhoStatus and WGA.CharityWhoStatus() or ""
    if status == "" then
      status = "点「查询本区」查看当前区域的玩家。"
    end
    if panel.whoStatus then
      panel.whoStatus:ClearAllPoints()
      panel.whoStatus:SetPoint("TOPLEFT", 8, -y)
      panel.whoStatus:SetPoint("RIGHT", panel.list.child, "RIGHT", -8, 0)
      panel.whoStatus:SetText(status)
      panel.whoStatus:Show()
    end
    y = y + 28
    local whoRows = WGA.CharityWhoRows and WGA.CharityWhoRows() or {}
    local shownRows = whoRows
    if whoSearch ~= "" then
      shownRows = {}
      for _, who in ipairs(whoRows) do
        if whoMatches(who, whoSearch) then
          shownRows[#shownRows + 1] = who
        end
      end
      if panel.whoStatus then
        local extra = "搜索「" .. whoSearch .. "」后剩 " .. tostring(#shownRows) .. " 人。"
        panel.whoStatus:SetText((panel.whoStatus:GetText() or "") .. " " .. extra)
      end
    end
    if #whoRows > 0 and #shownRows == 0 then
      panel.empty:ClearAllPoints()
      panel.empty:SetPoint("TOPLEFT", 8, -y)
      panel.empty:SetPoint("RIGHT", panel.list.child, "RIGHT", -8, 0)
      panel.empty:SetText("没有位置、名字或职业对上「" .. whoSearch .. "」的玩家。")
      panel.empty:Show()
      y = y + 36
    end
    for i, who in ipairs(shownRows) do
      local line = panel.whoLines[i]
      if not line then
        line = Widgets:Row(panel.list.child, listW, 44)
        line:SetScript("OnClick", function(self)
          local d = self.data
          if d then openTell(d.name) end
        end)
        line.title:ClearAllPoints()
        line.title:SetPoint("TOPLEFT", 12, -5)
        line.title:SetPoint("TOPRIGHT", -120, -5)
        line.sub:ClearAllPoints()
        line.sub:SetPoint("BOTTOMLEFT", 12, 5)
        line.sub:SetPoint("BOTTOMRIGHT", -120, 5)
        line.ask = Widgets:Button(line, "询问切位面", 104, 22)
        line.ask:SetPoint("RIGHT", -8, 0)
        line.ask:SetScript("OnClick", function(self)
          local parent = self:GetParent()
          local d = parent and parent.data
          if not (d and d.name) or d.asked then return end
          if WGA.CharityRequestLayer then
            WGA.CharityRequestLayer(d.name)
          end
          if WGA.CharityMarkWhoAsked then
            WGA.CharityMarkWhoAsked(d.name)
          end
          paintList()
        end)
        panel.whoLines[i] = line
      end
      line.data = who
      line:ClearAllPoints()
      line:SetPoint("TOPLEFT", 0, -y)
      line:SetWidth(listW)
      line.title:SetText(tostring(who.name or "?"))
      local bits = {}
      if who.level then bits[#bits + 1] = tostring(who.level) .. "级" end
      bits[#bits + 1] = (who.className and who.className ~= "") and who.className or "职业未知"
      bits[#bits + 1] = (who.zone and who.zone ~= "") and who.zone or "区域未知"
      if who.nearby then bits[#bits + 1] = "附近可见" end
      if who.asked then bits[#bits + 1] = "已询问" end
      if who.note and who.note ~= "" then bits[#bits + 1] = who.note end
      line.sub:SetText(table.concat(bits, " · "))
      if line.SetWhispered then line:SetWhispered(who.asked) end
      if who.asked then
        line.ask:SetLabel("已询问")
        if line.ask.Disable then line.ask:Disable() end
      else
        line.ask:SetLabel("询问切位面")
        if line.ask.Enable then line.ask:Enable() end
      end
      line.ask:Show()
      line:Show()
      y = y + 48
    end
  end
  panel.list:SetContentHeight(math.max(40, y + 8))
  paintCats()
end

function WGA.MountCharityPanel(parent)
  if panel then return panel end
  if not Widgets or not Theme or not parent then return nil end
  local p = Widgets:Panel(parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()
  local side = Widgets:Panel(p)
  side:SetPoint("TOPLEFT", 8, -8)
  side:SetPoint("BOTTOMLEFT", 8, 8)
  side:SetWidth(128)
  p.side = side
  p.sideTitle = Widgets:Text(side, "small", "分类", "muted")
  p.sideTitle:SetPoint("TOPLEFT", 10, -10)
  p.catLines = {}
  for i, id in ipairs(CAT_ORDER) do
    local line = Widgets:Row(side, 112, 36)
    line:SetPoint("TOPLEFT", 8, -28 - (i - 1) * 40)
    line.title:SetText(CAT_LABEL[id] or id)
    line.sub:SetText("")
    line.sub:Hide()
    line:SetScript("OnClick", function()
      category = id
      paintList()
      if WGA.RefreshCharityPanel then WGA.RefreshCharityPanel() end
    end)
    p.catLines[i] = line
  end
  p.title = Widgets:Text(p, "heading", "公益", "text")
  p.title:SetPoint("TOPLEFT", 148, -10)
  p.note = Widgets:Text(p, "small", "", "muted")
  p.note:SetPoint("TOPLEFT", 148, -34)
  p.note:SetPoint("TOPRIGHT", -12, -34)
  p.note:SetJustifyH("LEFT")
  -- 前期不创建「全部 / 本会」。filterMode 留着，以后恢复入口再用。
  local whoBtn = Widgets:Button(p, "查询本区", 88, 24)
  whoBtn:SetPoint("TOPLEFT", 148, -58)
  whoBtn:SetScript("OnClick", function()
    -- SendWho 必须留在这次点击里
    if WGA.CharityQueryZone then WGA.CharityQueryZone() end
  end)
  p.whoBtn = whoBtn
  local searchBox = Widgets:Input(p, 180, 22)
  searchBox:SetPoint("TOPLEFT", 244, -58)
  searchBox:SetScript("OnTextChanged", function(self)
    whoSearch = tostring(self:GetText() or ""):match("^%s*(.-)%s*$") or ""
    if category == "layer" then paintList() end
  end)
  searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  whoSearchBox = searchBox
  p.whoSearchBox = searchBox
  if searchBox._paper then searchBox._paper:Hide() else searchBox:Hide() end
  local sameBtn = Widgets:Button(p, "同一位置", 80, 24)
  sameBtn:SetPoint("LEFT", searchBox._paper or searchBox, "RIGHT", 8, 0)
  sameBtn:SetScript("OnClick", function()
    local place = myPlace()
    if place == "" then return end
    whoSearch = place
    if whoSearchBox then whoSearchBox:SetText(place) end
    paintList()
  end)
  sameBtn:Hide()
  p.samePlaceBtn = sameBtn
  p.whoNote = Widgets:Text(p, "small", "最多显示 50 人。地址是小区域，可搜索位置；点「同一位置」只看和自己同一处的人。", "muted")
  p.whoNote:SetPoint("TOPLEFT", 148, -86)
  p.whoNote:SetPoint("TOPRIGHT", -12, -86)
  p.whoNote:SetJustifyH("LEFT")
  if p.whoNote.SetWordWrap then p.whoNote:SetWordWrap(true) end
  p.whisperLabel = Widgets:Text(p, "small", "密语模板", "muted")
  p.whisperLabel:SetPoint("TOPLEFT", 148, -118)
  local whisperBox = Widgets:Input(p, 360, 22)
  whisperBox:SetPoint("TOPLEFT", 210, -114)
  if whisperBox._paper then
    whisperBox._paper:SetPoint("RIGHT", p, "RIGHT", -12, 0)
  end
  whisperBox:SetText((WGA.CharityLayerWhisper and WGA.CharityLayerWhisper()) or "我想请你邀请我，方便切到你所在的位面。")
  local function saveLayerWhisper(self)
    local v = tostring(self:GetText() or "")
    if WGA.CharitySetLayerWhisper then
      v = WGA.CharitySetLayerWhisper(v) or v
    else
      db().layer_whisper = v
    end
    self:SetText(v)
  end
  whisperBox:SetScript("OnEnterPressed", function(self)
    saveLayerWhisper(self)
    self:ClearFocus()
  end)
  whisperBox:SetScript("OnEditFocusLost", saveLayerWhisper)
  layerWhisperBox = whisperBox
  p.layerWhisperBox = whisperBox
  p.whisperLabel:Hide()
  if whisperBox._paper then whisperBox._paper:Hide() else whisperBox:Hide() end
  p.list = Widgets:ScrollArea(p, 480, 360)
  p.list:SetPoint("TOPLEFT", 148, -58)
  p.list:SetPoint("BOTTOMRIGHT", -12, 12)
  p.empty = Widgets:Text(p.list.child, "small", "", "muted")
  p.empty:SetPoint("TOPLEFT", 8, -20)
  p.empty:SetPoint("RIGHT", p.list.child, "RIGHT", -8, 0)
  p.empty:SetJustifyH("LEFT")
  if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end
  p.dutyHead = Widgets:Text(p.list.child, "small", "公开值班", "muted")
  p.dutyHead:SetPoint("TOPLEFT", 4, 0)
  p.whoHead = Widgets:Text(p.list.child, "small", "本区玩家", "muted")
  p.whoHead:SetPoint("TOPLEFT", 4, -20)
  p.whoStatus = Widgets:Text(p.list.child, "small", "", "muted")
  p.whoStatus:SetPoint("TOPLEFT", 8, -40)
  p.whoStatus:SetPoint("RIGHT", p.list.child, "RIGHT", -8, 0)
  p.whoStatus:SetJustifyH("LEFT")
  if p.whoStatus.SetWordWrap then p.whoStatus:SetWordWrap(true) end
  p.lines = {}
  p.whoLines = {}
  panel = p
  paintCats()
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
  local layer = category == "layer"
  if panel.whoBtn then
    if layer then panel.whoBtn:Show() else panel.whoBtn:Hide() end
  end
  if panel.whoNote then
    if layer then panel.whoNote:Show() else panel.whoNote:Hide() end
  end
  if panel.whoSearchBox then
    local wrap = panel.whoSearchBox._paper or panel.whoSearchBox
    if layer then wrap:Show() else wrap:Hide() end
  end
  if panel.samePlaceBtn then
    if layer then panel.samePlaceBtn:Show() else panel.samePlaceBtn:Hide() end
  end
  if panel.whisperLabel then
    if layer then panel.whisperLabel:Show() else panel.whisperLabel:Hide() end
  end
  if panel.layerWhisperBox then
    local wrap = panel.layerWhisperBox._paper or panel.layerWhisperBox
    if layer then wrap:Show() else wrap:Hide() end
    if layer and not (panel.layerWhisperBox.HasFocus and panel.layerWhisperBox:HasFocus()) then
      panel.layerWhisperBox:SetText((WGA.CharityLayerWhisper and WGA.CharityLayerWhisper()) or "")
    end
  end
  if panel.list then
    panel.list:ClearAllPoints()
    if layer then
      panel.list:SetPoint("TOPLEFT", 148, -148)
    else
      panel.list:SetPoint("TOPLEFT", 148, -58)
    end
    panel.list:SetPoint("BOTTOMRIGHT", -12, 12)
  end
  if panel.title then
    panel.title:SetText(CAT_LABEL[category] or "公益")
  end
  paintList()
  WGA.RefreshCharityOverlay()
end
