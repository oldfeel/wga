--[[
  WGA — WoW Guild Assistant (Forever)
  仅写本地 SavedVariables，无网络请求。
  免责：非官方工具，账号风险使用者自担；禁止有偿代练、交易。
]]

local ADDON_NAME = ...
WGA = WGA or {}
WGA.VERSION = "1.1.44"

local DEFAULT_AUTO_MINUTES = 2
local MIN_AUTO_MINUTES = 1
local MAX_AUTO_MINUTES = 120
local POLL_SEC = 30

local pollTicker = nil
local capturing = false
local dirty = false
local dirtyAt = 0

local function now()
  return (GetTime and GetTime()) or 0
end

--- 沙盒没有 os 库：统一时间入口（优先 time()，其次服务器时间/运行秒数）
function WGA.NowEpoch()
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and tonumber(t) then return tonumber(t) end
  end
  if type(GetServerTime) == "function" then
    local ok, t = pcall(GetServerTime)
    if ok and tonumber(t) then return tonumber(t) end
  end
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and tonumber(t) then return tonumber(t) end
  end
  return 0
end

--- 沙盒没有 os.date：统一日期格式化（date 全局由客户端提供）
function WGA.FormatTime(fmt, t)
  if type(date) == "function" then
    local ok, s = pcall(date, fmt, t)
    if ok and type(s) == "string" then return s end
  end
  return tostring(t or "")
end

local function defaults()
  WGADB = WGADB or {}
  WGADB.snapshots = nil
  WGADB.chat_archive = nil
  WGADB.last = WGADB.last or nil
  WGADB.chars = WGADB.chars or {}
  -- 与桌面同源：chars 空时从 chars_json 还原
  do
    local empty = true
    for _ in pairs(WGADB.chars) do
      empty = false
      break
    end
    if empty and type(WGADB.chars_json) == "string" and WGADB.chars_json ~= "" and WGA.DecodeJson then
      local ok, decoded = pcall(WGA.DecodeJson, WGADB.chars_json)
      if ok and type(decoded) == "table" then
        WGADB.chars = decoded
        empty = false
      end
    end
    -- 旧版只有 last：迁入 chars
    if WGADB.last and type(WGADB.last) == "table" and WGADB.last.character and WGA.CharStorageKey then
      local key = WGADB.last_char_key or WGA.CharStorageKey(WGADB.last)
      if key and WGADB.chars[key] == nil then
        WGADB.chars[key] = WGADB.last
        WGADB.last_char_key = key
        empty = false
      end
    end
    if not empty and WGA.EncodeJson and (type(WGADB.chars_json) ~= "string" or WGADB.chars_json == "") then
      WGADB.chars_json = WGA.EncodeJson(WGADB.chars)
    end
  end
  WGADB.disclaimer_seen = WGADB.disclaimer_seen or false
  if type(WGADB.bg) ~= "table" then
    WGADB.bg = {}
  end
  -- 窗口关闭后的后台工作：默认关闭，打开对应页面时仍照常运行
  if WGADB.bg.upgrade == nil then WGADB.bg.upgrade = false end
  if WGADB.bg.orders == nil then WGADB.bg.orders = false end
  if WGADB.bg.whisper == nil then WGADB.bg.whisper = false end
  if WGADB.bg.activity == nil then WGADB.bg.activity = false end
  -- 一次性改默认：已保存的自动快照也先关掉，需要时再在设置里打开
  if WGADB.bg_defaults_v1 ~= true then
    WGADB.auto_save = false
    WGADB.bg.upgrade = false
    WGADB.bg.orders = false
    WGADB.bg.whisper = false
    WGADB.bg.activity = false
    WGADB.bg_defaults_v1 = true
  end
  -- 默认勾选：有变化后自动保存快照。之后再关掉的保持关闭。
  if WGADB.bg_snapshot_default_on ~= true then
    WGADB.auto_save = true
    WGADB.bg_snapshot_default_on = true
  end
  if WGADB.auto_save == nil then
    WGADB.auto_save = true
  end
  if type(WGADB.auto_interval_min) ~= "number" then
    WGADB.auto_interval_min = DEFAULT_AUTO_MINUTES
  end
  -- 旧默认 10：改为「变化后延迟」语义后，过大则降到 2
  if WGADB.auto_interval_min == 10 and WGADB.auto_debounce_migrated ~= true then
    WGADB.auto_interval_min = DEFAULT_AUTO_MINUTES
    WGADB.auto_debounce_migrated = true
  end
  WGADB.auto_interval_min = math.max(
    MIN_AUTO_MINUTES,
    math.min(MAX_AUTO_MINUTES, WGADB.auto_interval_min)
  )
  if type(WGADB.minimap) ~= "table" then
    WGADB.minimap = {}
  end
  -- 小地图按钮改由 LibDBIcon 绘制：旧 angle（度，拖动时可能是负数）迁到 minimapPos（0–360）
  local mmPos = tonumber(WGADB.minimap.minimapPos)
  if not mmPos or mmPos ~= mmPos then
    mmPos = tonumber(WGADB.minimap.angle) or 220
  end
  if mmPos ~= mmPos then
    mmPos = 220
  end
  WGADB.minimap.minimapPos = mmPos % 360
  WGADB.minimap.angle = nil
  if WGADB.minimap.hide == nil then
    WGADB.minimap.hide = false
  end
  -- 旧版「自动 Reload」改为悬浮按钮；已有存档也迁一次
  if WGADB.flush_prompt_migrated ~= true then
    WGADB.auto_reload_on_snap = false
    WGADB.auto_reload_on_activity = false
    WGADB.flush_prompt_migrated = true
  end
  if WGADB.auto_reload_on_snap == nil then
    WGADB.auto_reload_on_snap = false
  end
  if WGADB.auto_reload_on_activity == nil then
    WGADB.auto_reload_on_activity = false
  end
  WGADB.activity_outbox = WGADB.activity_outbox or {}
  WGADB.activity_cache = WGADB.activity_cache or {}
  WGADB.activity_meta = WGADB.activity_meta or {}
  if type(WGADB.chat) ~= "table" then
    WGADB.chat = {}
  end
  if type(WGADB.lfg) ~= "table" then
    WGADB.lfg = {}
  end
  if type(WGADB.merchant) ~= "table" then
    WGADB.merchant = {}
  end
  if WGADB.merchant.repair == nil then WGADB.merchant.repair = false end
  if WGADB.merchant.guild_repair == nil then WGADB.merchant.guild_repair = false end
  if WGADB.merchant.sell_gray == nil then WGADB.merchant.sell_gray = false end
  if WGADB.merchant.bag_sell_mark == nil then WGADB.merchant.bag_sell_mark = true end
  if WGADB.bag_upgrade == nil then WGADB.bag_upgrade = true end
  if WGADB.mouse_tip == nil then WGADB.mouse_tip = true end
  if WGADB.debug == nil then WGADB.debug = false end
  if type(WGADB.comprehend) ~= "table" then WGADB.comprehend = {} end
  if WGADB.comprehend.enabled == nil then WGADB.comprehend.enabled = true end
  if type(WGADB.chat_filter) ~= "table" then WGADB.chat_filter = {} end
  if WGADB.chat_filter.enabled == nil then WGADB.chat_filter.enabled = true end
end

local flushPrompt
local pendingFlushReason

--- 纯 ColorTexture 按钮（不依赖 Backdrop / UIPanelButtonTemplate，Forever 上与主界面一致）
local function makeFlushBtn(parent, text, w, h, contained)
  local Theme = WGA.Theme
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(w or 120, h or 28)
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  btn.bg = bg
  local edge = btn:CreateTexture(nil, "BORDER")
  edge:SetPoint("TOPLEFT", -1, 1)
  edge:SetPoint("BOTTOMRIGHT", 1, -1)
  edge:SetColorTexture(0, 0, 0, 0)
  -- 用四边线更稳
  local function edgeLine(point, w2, h2)
    local t = btn:CreateTexture(nil, "BORDER")
    t:SetColorTexture(1, 1, 1, 1)
    if point == "t" then
      t:SetPoint("TOPLEFT", 0, 0)
      t:SetPoint("TOPRIGHT", 0, 0)
      t:SetHeight(1)
    elseif point == "b" then
      t:SetPoint("BOTTOMLEFT", 0, 0)
      t:SetPoint("BOTTOMRIGHT", 0, 0)
      t:SetHeight(1)
    elseif point == "l" then
      t:SetPoint("TOPLEFT", 0, 0)
      t:SetPoint("BOTTOMLEFT", 0, 0)
      t:SetWidth(1)
    else
      t:SetPoint("TOPRIGHT", 0, 0)
      t:SetPoint("BOTTOMRIGHT", 0, 0)
      t:SetWidth(1)
    end
    return t
  end
  btn.edgeT, btn.edgeB, btn.edgeL, btn.edgeR = edgeLine("t"), edgeLine("b"), edgeLine("l"), edgeLine("r")
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("CENTER")
  fs:SetText(text or "")
  btn.label = fs
  btn.contained = contained and true or false

  local function paint(hovered)
    local accent = (Theme and Theme:Color("accent")) or { 0.24, 0.61, 0.43, 1 }
    local accentDark = (Theme and Theme:Color("accentDark")) or { 0.18, 0.48, 0.34, 1 }
    local button = (Theme and Theme:Color("button")) or { 0.14, 0.18, 0.23, 1 }
    local buttonHover = (Theme and Theme:Color("buttonHover")) or { 0.18, 0.23, 0.28, 1 }
    local border = (Theme and Theme:Color("border")) or { 0.16, 0.21, 0.27, 1 }
    local text = (Theme and Theme:Color("text")) or { 0.91, 0.93, 0.96, 1 }
    local textDark = (Theme and Theme:Color("textDark")) or { 0.04, 0.07, 0.05, 1 }
    local fill, edgeC, tc
    if btn.contained then
      fill = hovered and accentDark or accent
      edgeC = fill
      tc = textDark
    else
      fill = hovered and buttonHover or button
      edgeC = border
      tc = text
    end
    bg:SetColorTexture(fill[1], fill[2], fill[3], 1)
    for _, t in ipairs({ btn.edgeT, btn.edgeB, btn.edgeL, btn.edgeR }) do
      t:SetColorTexture(edgeC[1], edgeC[2], edgeC[3], 1)
    end
    fs:SetTextColor(tc[1], tc[2], tc[3], 1)
  end
  btn:SetScript("OnEnter", function(self)
    self._hovered = true
    paint(true)
  end)
  btn:SetScript("OnLeave", function(self)
    self._hovered = false
    paint(false)
  end)
  paint(false)
  if Theme and Theme.AddPaint then
    Theme:AddPaint(btn, function() paint(btn._hovered) end)
  end
  return btn
end

local function ensureFlushPrompt()
  -- 旧版/失败构建一律重建，避免一直留着暴雪原版按钮
  if flushPrompt and flushPrompt._wgaFlushUi == 3 then
    return flushPrompt
  end
  if flushPrompt then
    flushPrompt:Hide()
    flushPrompt:SetParent(nil)
    flushPrompt = nil
  end

  local Theme = WGA.Theme

  local f = CreateFrame("Frame", "WGAFlushPrompt", UIParent)
  f:SetSize(400, 96)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(500)
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self)
    if not (InCombatLockdown and InCombatLockdown()) then self:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

  local fill = f:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints()
  if Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(fill, "panel")
  else
    fill:SetColorTexture(0.10, 0.13, 0.18, 0.98)
  end
  f.bgFill = fill

  local function borderTex(anchor)
    local t = f:CreateTexture(nil, "BORDER")
    if Theme and Theme.SetColorTexture then
      Theme:SetColorTexture(t, "border")
    else
      t:SetColorTexture(0.16, 0.21, 0.27, 1)
    end
    if anchor == "t" then
      t:SetPoint("TOPLEFT", 0, 0)
      t:SetPoint("TOPRIGHT", 0, 0)
      t:SetHeight(1)
    elseif anchor == "b" then
      t:SetPoint("BOTTOMLEFT", 0, 0)
      t:SetPoint("BOTTOMRIGHT", 0, 0)
      t:SetHeight(1)
    elseif anchor == "l" then
      t:SetPoint("TOPLEFT", 0, 0)
      t:SetPoint("BOTTOMLEFT", 0, 0)
      t:SetWidth(1)
    else
      t:SetPoint("TOPRIGHT", 0, 0)
      t:SetPoint("BOTTOMRIGHT", 0, 0)
      t:SetWidth(1)
    end
  end
  borderTex("t")
  borderTex("b")
  borderTex("l")
  borderTex("r")

  local leftBar = f:CreateTexture(nil, "OVERLAY")
  leftBar:SetPoint("TOPLEFT", 0, 0)
  leftBar:SetPoint("BOTTOMLEFT", 0, 0)
  leftBar:SetWidth(3)
  if Theme and Theme.SetColorTexture then
    Theme:SetColorTexture(leftBar, "accent")
  else
    leftBar:SetColorTexture(0.24, 0.61, 0.43, 1)
  end

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -12)
  title:SetPoint("TOPRIGHT", -14, -12)
  title:SetJustifyH("LEFT")
  if Theme and Theme.ApplyText then Theme:ApplyText(title, "text") end
  title:SetText("WGA 有数据待写入磁盘")
  f.title = title

  local sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  sub:SetPoint("RIGHT", -14, 0)
  sub:SetJustifyH("LEFT")
  if Theme and Theme.ApplyText then Theme:ApplyText(sub, "muted") end
  sub:SetText("点下方按钮重载界面后，桌面端才能读到最新数据")
  f.sub = sub

  local reloadBtn = makeFlushBtn(f, "立即重载写入", 148, 28, true)
  reloadBtn:SetPoint("BOTTOMLEFT", 16, 12)
  reloadBtn:SetScript("OnClick", function()
    WGA.DoReloadNow()
  end)
  f.reloadBtn = reloadBtn

  local laterBtn = makeFlushBtn(f, "稍后", 72, 28, false)
  laterBtn:SetPoint("LEFT", reloadBtn, "RIGHT", 8, 0)
  laterBtn:SetScript("OnClick", function()
    f:Hide()
  end)

  f._wgaFlushUi = 3
  f:Hide()
  flushPrompt = f
  return f
end

--- 真正执行 Reload（须由按钮点击等硬件事件触发）
function WGA.DoReloadNow()
  print("|cff33ff99WGA|r 正在重载界面以写入磁盘…")
  if C_UI and C_UI.Reload then
    C_UI.Reload()
  elseif ReloadUI then
    ReloadUI()
  else
    print("|cffff6666WGA|r 无法 ReloadUI，请手动 /reload")
  end
end

--- 需要落盘时弹出悬浮条，不自动 Reload（体验更好）
function WGA.RequestFlush(reason)
  defaults()
  pendingFlushReason = reason and tostring(reason) or nil
  local f = ensureFlushPrompt()
  local label = pendingFlushReason and ("待写入：" .. pendingFlushReason) or "有数据待写入磁盘"
  f.title:SetText("WGA · " .. label)
  f:Show()
  print(string.format(
    "|cff33ff99WGA|r %s已入队内存。点屏幕中间「立即重载写入」后桌面才能读取（或稍后手动 /reload）。",
    pendingFlushReason and ("（" .. pendingFlushReason .. "）") or ""
  ))
end

--- 兼容旧调用：改为请求悬浮重载，不再立刻 ReloadUI
function WGA.FlushToDisk(reason)
  WGA.RequestFlush(reason)
end

--- 是否仍立即自动 Reload（默认关；/wga flush on 可开）
function WGA.ShouldReloadAfterSnap()
  defaults()
  return WGADB.auto_reload_on_snap == true
end

function WGA.HasPendingFlush()
  return flushPrompt and flushPrompt:IsShown()
end

local function markDirty(reason)
  dirty = true
  dirtyAt = now()
  WGA._dirty_reason = reason
end

local function stopAuto()
  if pollTicker then
    pollTicker:Cancel()
    pollTicker = nil
  end
end

local function runAutoCapture()
  if capturing or not WGA.CaptureSnapshot then return end
  if not UnitIsConnected or not UnitIsConnected("player") then return end
  -- 战斗中不自动写，避免卡顿感
  if InCombatLockdown and InCombatLockdown() then return end
  if UnitAffectingCombat and UnitAffectingCombat("player") then return end

  capturing = true
  local ok, snapOrErr, why = pcall(WGA.CaptureSnapshot, {
    announce = false,
    force = false,
    skip_unchanged = true,
  })
  capturing = false

  if not ok then
    print("|cffff6666WGA|r 自动快照失败: " .. tostring(snapOrErr))
    if WGA.ReportDebug then WGA.ReportDebug(snapOrErr, "自动快照") end
    return
  end
  dirty = false
  if snapOrErr == nil and why == "unchanged" then
    return
  end
  -- 静默成功；需要时可 /wga last
end

local function onPoll()
  if not WGADB or not WGADB.auto_save then return end
  if not dirty then return end
  local waitMin = WGADB.auto_interval_min or DEFAULT_AUTO_MINUTES
  if (now() - dirtyAt) < (waitMin * 60) then
    return -- 变化后仍在抖动窗口内，合并为一次保存
  end
  runAutoCapture()
end

local function startAuto()
  stopAuto()
  defaults()
  if not WGADB.auto_save then return end
  if C_Timer and C_Timer.NewTicker then
    pollTicker = C_Timer.NewTicker(POLL_SEC, onPoll)
  end
end

--- 后台开关。snapshot 对应已有的自动保存。
function WGA.BgOn(key)
  defaults()
  if key == "snapshot" then
    return WGADB.auto_save and true or false
  end
  return WGADB.bg and WGADB.bg[key] == true
end

--- 对应页面正显示，或该后台开关已打开
function WGA.BgLive(key)
  if key == "upgrade" and not (WGA.ModuleOn and WGA.ModuleOn("upgrade")) then return false end
  if key == "orders" and not (WGA.ModuleOn and WGA.ModuleOn("orders")) then return false end
  if key == "whisper" and not (WGA.ModuleOn and WGA.ModuleOn("chat")) then return false end
  if key == "activity" and not (WGA.ModuleOn and WGA.ModuleOn("guild")) then return false end
  if WGA.BgOn(key) then return true end
  if key == "upgrade" then
    if WGA.IsUpgradePanelVisible and WGA.IsUpgradePanelVisible() then return true end
    if WGA.IsUpgradeAHNativeVisible and WGA.IsUpgradeAHNativeVisible() then return true end
    return false
  end
  if key == "orders" then
    return WGA.IsMainTabVisible and WGA.IsMainTabVisible("orders") or false
  end
  if key == "whisper" then
    return WGA.IsMainTabVisible and WGA.IsMainTabVisible("chat") or false
  end
  if key == "activity" then
    return WGA.IsMainTabVisible and WGA.IsMainTabVisible("guild") or false
  end
  return false
end

function WGA.ApplyBgListeners()
  if WGA.ApplyEnchantListen then pcall(WGA.ApplyEnchantListen) end
  if WGA.ApplyWhisperListen then pcall(WGA.ApplyWhisperListen) end
  if WGA.ApplyActivityListen then pcall(WGA.ApplyActivityListen) end
end

function WGA.SetBg(key, on)
  defaults()
  on = on and true or false
  if key == "snapshot" then
    WGA.SetAutoEnabled(on)
    return
  end
  if key ~= "upgrade" and key ~= "orders" and key ~= "whisper" and key ~= "activity" then
    return
  end
  WGADB.bg[key] = on
  if on and WGA.EnsureModule then
    if key == "orders" then WGA.EnsureModule("orders") end
    if key == "activity" then WGA.EnsureModule("guild") end
    if key == "upgrade" then WGA.EnsureModule("upgrade") end
    if key == "whisper" then WGA.EnsureModule("chat") end
  end
  WGA.ApplyBgListeners()
end

local DIRTY_EVENTS = {
  "PLAYER_EQUIPMENT_CHANGED",
  "PLAYER_AVG_ITEM_LEVEL_UPDATE",
  "PLAYER_SPECIALIZATION_CHANGED",
  "ACTIVE_TALENT_GROUP_CHANGED",
  "PLAYER_TALENT_UPDATE",
  "CHARACTER_POINTS_CHANGED",
  "TRAIT_CONFIG_UPDATED",
  "TRAIT_CONFIG_CREATED",
  "QUEST_LOG_UPDATE",
  "UNIT_QUEST_LOG_CHANGED",
  "UPDATE_INSTANCE_INFO",
  "SKILL_LINES_CHANGED",
  "TRANSMOG_COLLECTION_UPDATED",
  "PLAYER_TRANSMOG_OUTFIT_CHANGED",
  "TRANSMOG_OUTFIT_APPLIED",
}

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
for _, ev in ipairs(DIRTY_EVENTS) do
  pcall(frame.RegisterEvent, frame, ev)
end

local function callReported(fn, where)
  if type(fn) ~= "function" then return end
  local ok, err = pcall(fn)
  if not ok and WGA.ReportDebug then WGA.ReportDebug(err, where) end
end

frame:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
    defaults()
  elseif event == "PLAYER_LOGIN" then
    defaults()
    callReported(WGA.InitGuildScope, "InitGuildScope")
    callReported(WGA.LoadStartupModules, "LoadStartupModules")
    callReported(WGA.InitActivityUI, "InitActivityUI")
    callReported(WGA.ApplyBgListeners, "ApplyBgListeners")
    markDirty("login")
    startAuto()
    callReported(WGA.InitUI, "InitUI")
    callReported(WGA.InitInstanceLock, "InitInstanceLock")
    callReported(WGA.InitTalentSwap, "InitTalentSwap")
    callReported(WGA.RefreshChatTabBadge, "RefreshChatTabBadge")
    if WGADB.auto_save then
      print(string.format(
        "|cff33ff99WGA|r 自动快照：有变化后约 %d 分钟写入。小地图按钮可配置（或 /wga）。本会活动：/wga activity · 聊天：/wga chat",
        WGADB.auto_interval_min or DEFAULT_AUTO_MINUTES
      ))
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    -- 小地图可能晚于 LOGIN 才建好：注册是幂等的，这里再补一次（不强制摆位）
    callReported(WGA.InitUI, "InitUI")
  elseif event == "PLAYER_LOGOUT" then
    stopAuto()
    if WGA.SaveLfgPicks then pcall(WGA.SaveLfgPicks) end
    if WGA.CaptureSnapshot then
      pcall(WGA.CaptureSnapshot, {
        announce = false,
        force = true,
        skip_unchanged = false,
      })
    end
  elseif event == "PLAYER_REGEN_ENABLED" then
    -- 脱战后若仍 dirty，由 poll 处理；此处加速一次检查窗口
    if dirty then dirtyAt = math.min(dirtyAt, now() - ((WGADB.auto_interval_min or DEFAULT_AUTO_MINUTES) * 60)) end
  elseif event == "UNIT_QUEST_LOG_CHANGED" then
    if arg1 == "player" then markDirty(event) end
  else
    -- 其余已注册的脏事件
    for _, ev in ipairs(DIRTY_EVENTS) do
      if event == ev then
        markDirty(event)
        break
      end
    end
  end
end)

SLASH_WGA1 = "/wga"
SlashCmdList["WGA"] = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "" or msg == "show" or msg == "open" then
    if WGA.ToggleActivityUI then
      WGA.ToggleActivityUI()
    else
      print("|cffff6666WGA|r 活动界面未加载")
    end
    return
  end
  if msg == "help" then
    print("|cff33ff99WGA|r /wga — 打开本会活动（默认）")
    print("|cff33ff99WGA|r /wga config — 打开设置")
    print("|cff33ff99WGA|r /wga snapshot — 立即采集并刷新界面写入磁盘")
    print("|cff33ff99WGA|r /wga snapshot noreload — 只采集到内存，不 Reload")
    print("|cff33ff99WGA|r /wga auto — 查看自动状态")
    print("|cff33ff99WGA|r /wga auto on|off — 开关")
    print("|cff33ff99WGA|r /wga auto 2 — 变化后延迟写入的分钟数（1–120）")
    print("|cff33ff99WGA|r /wga flush on|off — 手动快照后是否自动 Reload（默认 on）")
    print("|cff33ff99WGA|r /wga last — 最近快照摘要")
    print("|cff33ff99WGA|r /wga roster — 打印在线会员（不写盘）")
    print("|cff33ff99WGA|r /wga roster all — 打印全部会员（不写盘）")
    print("|cff33ff99WGA|r /wga roster save — 手动保存组织+名册到本地（千人公会可能稍卡）")
    print("|cff33ff99WGA|r /wga alts — 同版本其它角色（本地 chars）")
    print("|cff33ff99WGA|r /wga activity — 打开本会活动")
    print("|cff33ff99WGA|r /wga chat — 打开聊天会话中心")
    print("|cff33ff99WGA|r /wga orders — 打开附魔订单")
    print("|cff33ff99WGA|r /wga enchant — 切到「角色」页签的装备格附魔标记（help 查看调试与测试模式）")
    print("|cff33ff99WGA|r /wga minimap — 重置并显示小地图按钮")
    print("|cff33ff99WGA|r /wga upgrade log [条数] — 打印拍卖行提升处理日志")
    print("|cff33ff99WGA|r /wga upgrade dungeon [条数] — 打印地下城解析日志")
    print("|cff33ff99WGA|r /wga export — 打印最近 JSON")
    print("|cff33ff99WGA|r /wga bag — 打开背包出售、分解、丢弃和购买清单")
    return
  end
  if msg == "bag" or msg == "bags" then
    if WGA.EnsureModule then WGA.EnsureModule("merchant") end
    if WGA.ShowBagList then
      WGA.ShowBagList()
    else
      print("|cffff6666WGA|r 商人模块未加载")
    end
    return
  end
  if msg == "upgrade" or msg:match("^upgrade%s") then
    if WGA.EnsureModule then WGA.EnsureModule("upgrade") end
    local arg = msg:match("^upgrade%s*(.*)$") or ""
    arg = arg:match("^%s*(.-)%s*$") or ""
    if arg == "dungeon" or arg:match("^dungeon%s") then
      local n = arg:match("^dungeon%s+(%d+)$")
      if WGA.UpgradeDungeonLogDump then
        WGA.UpgradeDungeonLogDump(n)
      else
        print("|cffff6666WGA|r 装备提升模块未加载")
      end
    elseif arg == "" or arg == "log" or arg:match("^log%s") then
      local n = arg:match("^log%s+(%d+)$")
      if WGA.UpgradeAHLogDump then
        WGA.UpgradeAHLogDump(n)
      else
        print("|cffff6666WGA|r 装备提升模块未加载")
      end
    else
      print("|cff33ff99WGA|r 用法：/wga upgrade log|dungeon [条数]")
    end
    return
  end
  if msg == "chat" or msg == "whisper" or msg == "msg" then
    if WGA.ModuleOn and not WGA.ModuleOn("chat") then
      print("|cffff6666WGA|r 聊天模块未启用")
    elseif WGA.SetMainTab then
      WGA.SetMainTab("chat")
    else
      print("|cffff6666WGA|r 聊天界面未加载")
    end
    return
  end
  if msg == "orders" then
    if WGA.ModuleOn and not WGA.ModuleOn("orders") then
      print("|cffff6666WGA|r 订单模块未启用")
    elseif WGA.SetMainTab then
      WGA.SetMainTab("orders")
    else
      print("|cffff6666WGA|r 订单界面未加载")
    end
    return
  end
  if msg == "enchant" or msg:match("^enchant%s") then
    if WGA.EnsureModule then WGA.EnsureModule("orders") end
    if WGA.EnchantCommand then
      WGA.EnchantCommand(msg:match("^enchant%s*(.*)$"))
    else
      print("|cffff6666WGA|r 附魔订单模块未加载")
    end
    return
  end
  if msg == "minimap" or msg == "mm" or msg == "icon" then
    if WGA.ResetMinimapButton then
      WGA.ResetMinimapButton({ unhide = true, resetAngle = true })
    elseif WGA.InitUI then
      pcall(WGA.InitUI)
      print("|cff33ff99WGA|r 已尝试重新创建小地图按钮")
    else
      print("|cffff6666WGA|r 小地图按钮模块未加载")
    end
    return
  end
  if msg == "activity" or msg == "activities" or msg == "act" or msg == "raid" then
    if WGA.ModuleOn and not WGA.ModuleOn("guild") then
      print("|cffff6666WGA|r 公会模块未启用")
    elseif WGA.ShowActivityList then
      WGA.ShowActivityList()
    elseif WGA.ToggleActivityUI then
      WGA.ToggleActivityUI()
    else
      print("|cffff6666WGA|r 活动界面未加载")
    end
    return
  end
  if msg == "roster" or msg:match("^roster%s") then
    local arg = msg:match("^roster%s+(.+)$")
    if arg == "save" or arg == "snap" or arg == "capture" then
      if not WGA.CaptureGuildRoster then
        print("|cffff6666WGA|r 名册保存未加载")
        return
      end
      local ok, payloadOrErr = pcall(WGA.CaptureGuildRoster, {
        announce = true,
        will_reload = false,
      })
      if not ok then
        print("|cffff6666WGA|r 保存名册失败: " .. tostring(payloadOrErr))
        return
      end
      if not payloadOrErr then
        print("|cff33ff99WGA|r 未入会，无法保存名册")
        return
      end
      WGA.RequestFlush("公会名册")
      return
    end
    if WGA.PrintGuildRoster then
      WGA.PrintGuildRoster({
        online_only = not (arg == "all" or arg == "full"),
        limit = (arg == "all" or arg == "full") and 500 or 80,
      })
    else
      print("|cffff6666WGA|r 名册功能未加载")
    end
    return
  end
  if msg == "config" or msg == "ui" or msg == "options" then
    if WGA.ToggleConfig then
      WGA.ToggleConfig()
    else
      print("|cffff6666WGA|r 配置界面未加载")
    end
    return
  end
  if msg == "alts" or msg == "chars" or msg == "characters" then
    defaults()
    if WGA.ToggleAlts then
      WGA.ToggleAlts()
    else
      local list = WGA.ListAltSummaries and select(1, WGA.ListAltSummaries(true)) or {}
      if #list == 0 then
        print("|cff33ff99WGA|r 尚无其它角色存档（各号 /wga snapshot 后会累加）")
        return
      end
      print(string.format("|cff33ff99WGA|r 同版本角色 %d 个：", #list))
      for _, a in ipairs(list) do
        print(string.format(
          "  %s-%s · %s · ilvl %s · %s",
          tostring(a.name), tostring(a.realm),
          tostring(a.guild_name or "无公会"),
          tostring(a.item_level or "?"),
          tostring(a.captured_at or "?")
        ))
      end
    end
    return
  end
  if msg == "snapshot" or msg == "snap" or msg:match("^snapshot%s") or msg:match("^snap%s") then
    local ok, err = pcall(WGA.CaptureSnapshot, {
      announce = true,
      force = true,
      skip_unchanged = false,
      will_reload = false,
    })
    if not ok then
      print("|cffff6666WGA|r 采集失败: " .. tostring(err))
      return
    end
    dirty = false
    WGA.RequestFlush("手动快照")
    return
  end
  if msg == "flush" or msg == "reload" or msg:match("^flush%s") then
    defaults()
    local arg = msg:match("^flush%s+(.+)$") or msg:match("^reload%s+(.+)$")
    if arg == "now" or arg == "go" or msg == "reload" then
      WGA.DoReloadNow()
      return
    end
    if WGA.HasPendingFlush and WGA.HasPendingFlush() then
      print("|cff33ff99WGA|r 有待写入数据。点屏幕中间按钮，或 /wga reload")
    else
      print("|cff33ff99WGA|r 当前无待写入提示。需要时可用 /wga reload 强制重载")
    end
    return
  end
  if msg == "auto" or msg:match("^auto%s") then
    defaults()
    local arg = msg:match("^auto%s+(.+)$")
    if not arg then
      print(string.format(
        "|cff33ff99WGA|r 自动：%s；变化后延迟 %d 分钟；当前待写入：%s",
        WGADB.auto_save and "开" or "关",
        WGADB.auto_interval_min or DEFAULT_AUTO_MINUTES,
        dirty and "是" or "否"
      ))
      return
    end
    if arg == "on" or arg == "1" or arg == "true" then
      WGADB.auto_save = true
      markDirty("manual_on")
      startAuto()
      print(string.format(
        "|cff33ff99WGA|r 已开启：有变化后约 %d 分钟写入",
        WGADB.auto_interval_min
      ))
      return
    end
    if arg == "off" or arg == "0" or arg == "false" then
      WGADB.auto_save = false
      stopAuto()
      dirty = false
      print("|cff33ff99WGA|r 已关闭自动快照")
      return
    end
    local minutes = tonumber(arg)
    if minutes then
      minutes = math.floor(minutes + 0.5)
      if minutes < MIN_AUTO_MINUTES or minutes > MAX_AUTO_MINUTES then
        print(string.format(
          "|cffff6666WGA|r 延迟需在 %d–%d 分钟",
          MIN_AUTO_MINUTES, MAX_AUTO_MINUTES
        ))
        return
      end
      WGADB.auto_interval_min = minutes
      WGADB.auto_debounce_migrated = true
      if WGADB.auto_save then
        startAuto()
      end
      print(string.format("|cff33ff99WGA|r 变化后延迟已设为 %d 分钟", minutes))
      return
    end
    print("|cffff6666WGA|r 用法：/wga auto on|off|<分钟>")
    return
  end
  if msg == "last" then
    local last = WGADB and WGADB.last
    if not last or not last.character then
      print("|cff33ff99WGA|r 尚无快照，先执行 /wga snapshot")
      return
    end
    local c = last.character
    print(string.format(
      "|cff33ff99WGA|r %s-%s  Lv%d %s/%s  ilvl=%s  @ %s",
      tostring(c.name), tostring(c.realm), tonumber(c.level) or 0,
      tostring(c.class), tostring(c.spec),
      tostring(c.item_level or "?"),
      tostring(last.captured_at or "?")
    ))
    return
  end
  if msg == "export" then
    if not WGADB or not WGADB.last_json or WGADB.last_json == "" then
      print("|cff33ff99WGA|r 无 JSON，先 /wga snapshot")
      return
    end
    local json = WGADB.last_json
    local chunk = 210
    print("|cff33ff99WGA|r ----- JSON BEGIN -----")
    for i = 1, #json, chunk do
      print(json:sub(i, i + chunk - 1))
    end
    print("|cff33ff99WGA|r ----- JSON END -----")
    return
  end
  print("|cff33ff99WGA|r 未知命令，输入 /wga help")
end

-- 供小地图 / 配置面板调用
function WGA.GetAutoState()
  defaults()
  return {
    enabled = WGADB.auto_save and true or false,
    interval_min = WGADB.auto_interval_min or DEFAULT_AUTO_MINUTES,
    dirty = dirty and true or false,
    min_interval = MIN_AUTO_MINUTES,
    max_interval = MAX_AUTO_MINUTES,
  }
end

function WGA.SetAutoEnabled(on)
  defaults()
  WGADB.auto_save = on and true or false
  if WGADB.auto_save then
    markDirty("ui")
    startAuto()
  else
    stopAuto()
    dirty = false
  end
end

function WGA.SetAutoInterval(minutes)
  defaults()
  minutes = math.floor(tonumber(minutes) or DEFAULT_AUTO_MINUTES)
  minutes = math.max(MIN_AUTO_MINUTES, math.min(MAX_AUTO_MINUTES, minutes))
  WGADB.auto_interval_min = minutes
  WGADB.auto_debounce_migrated = true
  if WGADB.auto_save then
    startAuto()
  end
  return minutes
end

function WGA.DoSnapshot(announce)
  local ok, err = pcall(WGA.CaptureSnapshot, {
    announce = announce ~= false,
    force = true,
    skip_unchanged = false,
    will_reload = false,
  })
  if ok then
    dirty = false
    WGA.RequestFlush("手动快照")
  end
  return ok, err
end
