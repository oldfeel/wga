--[[ 本会活动 UI：自研 Theme/Widgets（观感参考 DF LibHUI）]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local frame
local listHost
local filterMode = "open"
local selectedId
local createOpen = false
local createPanel
local detailPanel
local statusText
local filterButtons = {}
local rowButtons = {}
local selectedRow

local function categoryLabel(c)
  if c == "dungeon" then return "地下城" end
  if c == "quest" then return "任务" end
  if c == "battleground" then return "战场" end
  return "自定义"
end

local function instanceNames(ids)
  if type(ids) ~= "table" or #ids == 0 then return "" end
  local map = {}
  for _, d in ipairs(WGA.ACTIVITY_DUNGEONS or {}) do
    map[d.id] = d.name
  end
  local names = {}
  for _, id in ipairs(ids) do
    names[#names + 1] = map[id] or id
  end
  return table.concat(names, "、")
end

local function syncPlain(row)
  if row.pending or row.sync == "pending" then return "待上传" end
  if row.sync == "error" then return "失败" end
  return "已同步"
end

local function syncColor(row)
  if row.pending or row.sync == "pending" then return "warning" end
  if row.sync == "error" then return "danger" end
  return "success"
end

local function clearRows()
  for _, b in ipairs(rowButtons) do
    b:Hide()
    b:SetSelected(false)
  end
  selectedRow = nil
end

local function ensureCreatePanel(parent)
  if createPanel then return createPanel end
  local p = Widgets:Panel(parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 36))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()

  local title = Widgets:Text(p, "title", "创建本会活动", "text")
  title:SetPoint("TOPLEFT", 14, -12)

  local y = -42
  local function field(label, default, w)
    local lb = Widgets:Text(p, "small", label, "muted")
    lb:SetPoint("TOPLEFT", 14, y)
    y = y - 16
    local box = Widgets:Input(p, w or 380, 22)
    box:SetPoint("TOPLEFT", 16, y)
    if default then box:SetText(default) end
    y = y - 30
    return box
  end

  p.titleBox = field("标题", "")
  p.descBox = field("说明（可选）", "")
  p.catBox = field("类别 dungeon / quest / battleground / custom", "dungeon", 200)
  p.instBox = field("副本 id（逗号分隔，如 the-deadmines）", "the-deadmines")
  p.modeBox = field("模式 fill（组满开）或 scheduled（预约）", "fill", 160)
  p.startsBox = field("开始时间（预约必填，如 2026-12-05T20:00:00Z）", "", 300)
  p.slotsBox = field("名额 T/H/D", "1/1/3", 120)
  Widgets:LinkTabOrder({
    p.titleBox, p.descBox, p.catBox, p.instBox, p.modeBox, p.startsBox, p.slotsBox,
  })

  local tip = Widgets:Text(p, "small", "Tab 切换输入框 · Shift+Tab 反向。主持人=当前角色；提交后 Reload 由桌面上传。", "muted")
  tip:SetPoint("TOPLEFT", 14, y - 4)
  tip:SetPoint("RIGHT", -14, 0)
  tip:SetJustifyH("LEFT")

  local submit = Widgets:Button(p, "提交并重载", 120, 32)
  submit:SetContained(true)
  submit:SetPoint("BOTTOMLEFT", 14, 14)
  submit:SetScript("OnClick", function()
    if WGA.CheckGuildScope then WGA.CheckGuildScope() end
    if not (WGA.GuildScopeReady and WGA.GuildScopeReady()) then
      print("|cffff6666WGA|r 公会信息尚未载入，请打开公会面板或先 /wga snapshot")
      return
    end
    local cat = (p.catBox:GetText() or "custom"):lower():match("^%s*(.-)%s*$")
    local mode = (p.modeBox:GetText() or "fill"):lower():match("^%s*(.-)%s*$")
    local instRaw = p.instBox:GetText() or ""
    local instances = {}
    for id in instRaw:gmatch("[^,]+") do
      id = id:match("^%s*(.-)%s*$")
      if id ~= "" then instances[#instances + 1] = id end
    end
    local t, h, d = (p.slotsBox:GetText() or "1/1/3"):match("(%d+)%s*/%s*(%d+)%s*/%s*(%d+)")
    local entry, err = WGA.ActivityCreate({
      title = p.titleBox:GetText(),
      description = p.descBox:GetText(),
      category = cat,
      instances = instances,
      schedule_mode = mode,
      starts_at = p.startsBox:GetText(),
      slots = { tank = tonumber(t) or 1, healer = tonumber(h) or 1, dps = tonumber(d) or 3 },
    })
    if not entry then
      print("|cffff6666WGA|r " .. tostring(err))
      return
    end
    print("|cff33ff99WGA|r 活动已加入待上传队列，正在重载写入磁盘…")
    if WGA.FlushToDisk then WGA.FlushToDisk("本会活动") else ReloadUI() end
  end)

  local back = Widgets:Button(p, "返回", 80, 28)
  back:SetPoint("LEFT", submit, "RIGHT", 8, 0)
  back:SetScript("OnClick", function()
    createOpen = false
    p:Hide()
    if listHost then listHost:Show() end
    if detailPanel then detailPanel:Show() end
    WGA.RefreshActivityUI()
  end)

  createPanel = p
  return p
end

local function ensureDetail(parent)
  if detailPanel then return detailPanel end
  local p = Widgets:Panel(parent)
  p:SetPoint("TOPRIGHT", -Theme.sizes.inset, -(Theme.sizes.headerHeight + 36))
  p:SetSize(Theme.sizes.sidebarWidth, Theme.sizes.frameHeight - Theme.sizes.headerHeight - 50)

  p.titleFs = Widgets:Text(p, "heading", "详情", "text")
  p.titleFs:SetPoint("TOPLEFT", 12, -12)
  p.titleFs:SetPoint("TOPRIGHT", -12, -12)
  p.titleFs:SetJustifyH("LEFT")

  p.syncChip = Widgets:Chip(p, "—", "muted")
  p.syncChip:SetPoint("TOPLEFT", p.titleFs, "BOTTOMLEFT", 0, -8)

  p.bodyFs = Widgets:Text(p, "small", "选择左侧活动", "muted")
  p.bodyFs:SetPoint("TOPLEFT", 12, -52)
  p.bodyFs:SetPoint("TOPRIGHT", -12, -48)
  p.bodyFs:SetJustifyH("LEFT")
  p.bodyFs:SetSpacing(3)

  p.roleBox = Widgets:Input(p, 90, 20)
  p.roleBox:SetPoint("BOTTOMLEFT", 12, 52)
  p.roleBox:SetText("dps")
  local roleHint = Widgets:Text(p, "small", "tank / healer / dps", "muted")
  roleHint:SetPoint("LEFT", p.roleBox, "RIGHT", 8, 0)

  local signBtn = Widgets:Button(p, "报名", 100, 32)
  signBtn:SetContained(true)
  signBtn:SetPoint("BOTTOMLEFT", 12, 14)
  signBtn:SetScript("OnClick", function()
    if not selectedId or tostring(selectedId):match("^c") then
      print("|cffff6666WGA|r 请选择已同步的本会活动后再报名")
      return
    end
    local role = (p.roleBox:GetText() or "dps"):lower():match("^%s*(.-)%s*$")
    local entry, err = WGA.ActivitySignup(selectedId, role, "signed", "")
    if not entry then
      print("|cffff6666WGA|r " .. tostring(err))
      return
    end
    print("|cff33ff99WGA|r 报名已排队，重载落盘…")
    WGA.FlushToDisk("活动报名")
  end)

  local checkBtn = Widgets:Button(p, "签到", 100, 26)
  checkBtn:SetPoint("LEFT", signBtn, "RIGHT", 8, 0)
  checkBtn:SetScript("OnClick", function()
    if not selectedId or tostring(selectedId):match("^c") then
      print("|cffff6666WGA|r 请选择已同步活动")
      return
    end
    local entry, err = WGA.ActivityCheckIn(selectedId)
    if not entry then
      print("|cffff6666WGA|r " .. tostring(err))
      return
    end
    print("|cff33ff99WGA|r 签到已排队，重载落盘…")
    WGA.FlushToDisk("活动签到")
  end)

  detailPanel = p
  return p
end

local function selectRow(row, rowBtn)
  selectedId = row and row.id or nil
  if selectedRow and selectedRow ~= rowBtn then
    selectedRow:SetSelected(false)
  end
  selectedRow = rowBtn
  if rowBtn then rowBtn:SetSelected(true) end

  local p = ensureDetail(frame)
  if not row then
    p.titleFs:SetText("详情")
    if p.syncChip then p.syncChip:SetChipText("—", "muted") end
    p.bodyFs:SetText("选择左侧活动")
    return
  end
  p.titleFs:SetText(tostring(row.title or "?"))
  if p.syncChip then p.syncChip:SetChipText(syncPlain(row), syncColor(row)) end
  local lines = {
    "状态：" .. tostring(row.status or "?"),
    "类别：" .. categoryLabel(row.category),
    "模式：" .. tostring(row.schedule_mode or "?"),
    "时间：" .. tostring(row.starts_at or (row.schedule_mode == "fill" and "组满即开" or "?")),
    "副本：" .. (instanceNames(row.instances) ~= "" and instanceNames(row.instances) or "—"),
  }
  if row.slots then
    lines[#lines + 1] = string.format(
      "名额 T%d / H%d / D%d",
      tonumber(row.slots.tank) or 0,
      tonumber(row.slots.healer) or 0,
      tonumber(row.slots.dps) or 0
    )
  end
  if row.host and row.host.name then
    lines[#lines + 1] = "主持：" .. tostring(row.host.name)
  end
  if row.error then
    lines[#lines + 1] = "错误：" .. tostring(row.error)
  end
  if row.my_signup then
    lines[#lines + 1] = "我的报名：" .. tostring(row.my_signup.status or "") .. " " .. tostring(row.my_signup.role or "")
  end
  p.bodyFs:SetText(table.concat(lines, "\n"))
end

local function setFilter(mode)
  filterMode = mode
  for key, btn in pairs(filterButtons) do
    btn:SetSelected(key == mode)
  end
  WGA.RefreshActivityUI()
end

function WGA.RefreshActivityUI()
  if not frame or not frame:IsShown() then return end
  if statusText then
    statusText:SetText(WGA.ActivityMetaLine and WGA.ActivityMetaLine() or "")
  end
  if createOpen then return end
  clearRows()
  local rows = WGA.ActivityListRows and WGA.ActivityListRows(filterMode) or {}
  local listW = Theme.sizes.frameWidth - Theme.sizes.sidebarWidth - Theme.sizes.inset * 3
  local y = -2
  for i, row in ipairs(rows) do
    local b = rowButtons[i]
    if not b then
      b = Widgets:Row(listHost, listW, Theme.sizes.rowHeight)
      b:SetScript("OnClick", function(self)
        selectRow(self._row, self)
      end)
      rowButtons[i] = b
    end
    b._row = row
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, y)
    b:SetWidth(listW)
    b.title:SetText(tostring(row.title or "?"))
    b.sub:SetText(string.format(
      "%s · %s · %s · %s",
      syncPlain(row),
      categoryLabel(row.category),
      tostring(row.starts_at or "组满开"),
      instanceNames(row.instances)
    ))
    b:Show()
    y = y - (Theme.sizes.rowHeight + Theme.sizes.gap)
  end
  if #rows == 0 then
    selectRow(nil, nil)
  end
end

local function createFrame()
  if frame then return frame end
  if not Theme or not Widgets then
    print("|cffff6666WGA|r 主题未加载")
    return nil
  end

  local f = Widgets:Shell("WGAActivityFrame", UIParent)
  f.title:SetText("WGA 本会活动")
  f:Hide()

  statusText = Widgets:Text(f, "small", "", "muted")
  statusText:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight - 18))
  statusText:SetPoint("TOPRIGHT", -Theme.sizes.inset - 40, -(Theme.sizes.headerHeight - 18))
  statusText:SetJustifyH("LEFT")

  local toolbarY = -(Theme.sizes.headerHeight + 6)
  local openBtn = Widgets:Button(f, "开放", 64, 24)
  openBtn:SetPoint("TOPLEFT", Theme.sizes.inset, toolbarY)
  openBtn:SetScript("OnClick", function() setFilter("open") end)
  filterButtons.open = openBtn

  local mineBtn = Widgets:Button(f, "我发起的", 80, 24)
  mineBtn:SetPoint("LEFT", openBtn, "RIGHT", 6, 0)
  mineBtn:SetScript("OnClick", function() setFilter("mine") end)
  filterButtons.mine = mineBtn

  local allBtn = Widgets:Button(f, "全部", 52, 24)
  allBtn:SetPoint("LEFT", mineBtn, "RIGHT", 6, 0)
  allBtn:SetScript("OnClick", function() setFilter("all") end)
  filterButtons.all = allBtn

  local settingsBtn = Widgets:Button(f, "设置", 60, 24)
  settingsBtn:SetPoint("TOPRIGHT", -Theme.sizes.inset, toolbarY)
  settingsBtn:SetScript("OnClick", function()
    f:Hide()
    if WGA.ToggleConfig and not (WGAConfigFrame and WGAConfigFrame:IsShown()) then
      WGA.ToggleConfig()
    end
  end)

  local createBtn = Widgets:Button(f, "创建活动", 100, 32)
  createBtn:SetContained(true)
  createBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -6, 0)
  createBtn:SetScript("OnClick", function()
    if WGA.CheckGuildScope then WGA.CheckGuildScope() end
    if not (WGA.GuildScopeReady and WGA.GuildScopeReady()) then
      local why = WGA.GuildScopeReason and WGA.GuildScopeReason() or nil
      local hint = "公会信息尚未载入"
      if why == "realm_not_ready" then
        hint = "服务器名尚未就绪，请稍后再试或先 /wga snapshot"
      end
      print("|cffff6666WGA|r " .. hint .. "（可先打开公会面板或 /wga snapshot 后再试）")
      return
    end
    createOpen = true
    if listHost then listHost:Hide() end
    if detailPanel then detailPanel:Hide() end
    ensureCreatePanel(f):Show()
  end)

  listHost = CreateFrame("Frame", nil, f)
  listHost:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 36))
  listHost:SetPoint("BOTTOMLEFT", Theme.sizes.inset, Theme.sizes.inset)
  listHost:SetWidth(Theme.sizes.frameWidth - Theme.sizes.sidebarWidth - Theme.sizes.inset * 3)

  ensureDetail(f)
  openBtn:SetSelected(true)

  f:SetScript("OnShow", function()
    if WGA.CheckGuildScope then WGA.CheckGuildScope() end
    createOpen = false
    if createPanel then createPanel:Hide() end
    listHost:Show()
    if detailPanel then detailPanel:Show() end
    WGA.RefreshActivityUI()
  end)

  if UISpecialFrames then
    local found = false
    for _, n in ipairs(UISpecialFrames) do
      if n == "WGAActivityFrame" then found = true break end
    end
    if not found then table.insert(UISpecialFrames, "WGAActivityFrame") end
  end

  frame = f
  return f
end

function WGA.ToggleActivityUI()
  local f = createFrame()
  if not f then return end
  if f:IsShown() then
    f:Hide()
  else
    f:Show()
  end
end

function WGA.InitActivityUI()
  if WGA.OnGuildScopeChanged then
    WGA.OnGuildScopeChanged(function()
      if frame and frame:IsShown() then
        WGA.RefreshActivityUI()
      end
    end)
  end
end
