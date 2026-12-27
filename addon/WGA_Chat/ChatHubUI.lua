--[[ 聊天会话中心：左会话列表 + 右消息/输入（主界面「聊天」Tab）]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local chatPanel
local activeKey
local groupPane = "content"
local groupPaused = {}
local LEFT_W = 220
local PAINT_MSG_CAP = 80 -- 渲染窗口：200 条全量重建/重排会明显卡顿，只渲染最近 N 条
local channelListenerBound = false
local chatSearch = ""
local chatSearchFrozen = nil
local chatSearchSilent = false

function WGA.ChatGetActiveKey()
  return activeKey
end

local function setButtonLabel(btn, text)
  if not btn then return end
  if btn.label and btn.label.SetText then
    btn.label:SetText(text or "")
  elseif btn.SetLabel then
    btn:SetLabel(text or "")
  end
end

local function groupIsPaused(groupId)
  if not groupId then return false end
  if groupPaused[groupId] ~= nil then return true end
  return WGA.ChatGroupIsPaused and WGA.ChatGroupIsPaused(groupId) or false
end

local function refreshChatTabBadge()
  if WGA.RefreshChatTabBadge then
    WGA.RefreshChatTabBadge()
  end
end

local lastChannelSync = 0

local function syncChannelSessions(force)
  local t = (GetTime and GetTime()) or 0
  if not force and lastChannelSync > 0 and (t - lastChannelSync) < 1 then return end
  lastChannelSync = t
  if WGA.ChatSyncJoinedChannels then
    WGA.ChatSyncJoinedChannels()
  end
end

local function activeGroupId()
  if WGA.ChatGroupIdFromKey then return WGA.ChatGroupIdFromKey(activeKey) end
  return nil
end

local function chatCharBucket()
  WGADB = WGADB or {}
  if type(WGADB.chat) ~= "table" then WGADB.chat = {} end
  local key = "unknown"
  if WGA.ChatCurrentCharKey then
    local ok, cur = pcall(WGA.ChatCurrentCharKey)
    if ok and type(cur) == "string" and cur ~= "" then key = cur end
  end
  local b = WGADB.chat[key]
  if type(b) ~= "table" then
    b = { convs = {}, order = {}, listening = {}, left_order = {} }
    WGADB.chat[key] = b
  end
  return b
end

local function keyStillListed(key)
  if type(key) ~= "string" or key == "" then return false end
  if WGA.ChatGroupIdFromKey and WGA.ChatGroupIdFromKey(key) then return true end
  local conv = WGA.ChatGetConv and WGA.ChatGetConv(key)
  if not conv or conv.kind == "debug" then return false end
  return true
end

local function rememberActiveKey()
  if not activeKey then return end
  chatCharBucket().last_open = activeKey
end

local function restoreActiveKey()
  if activeKey then return end
  local saved = chatCharBucket().last_open
  if keyStillListed(saved) then
    activeKey = saved
  end
end

local function activeConv()
  if activeGroupId() then return nil end
  if not activeKey or not WGA.ChatGetConv then return nil end
  return WGA.ChatGetConv(activeKey)
end

local function isChannelJoined(name)
  if not name or name == "" then return false end
  if WGA.IsInChatChannel then
    local ok = select(1, WGA.IsInChatChannel(name))
    return ok and true or false
  end
  return false
end

local function tailSlice(list, limit)
  local n = #list
  if n <= limit then return list end
  local out = {}
  for i = n - limit + 1, n do
    out[#out + 1] = list[i]
  end
  return out
end

--- 频道优先读持久化；空则回落内存历史；均只取最近 PAINT_MSG_CAP 条
local function messagesForActive()
  if not activeKey then return {} end
  local groupId = activeGroupId()
  if groupId then
    if groupIsPaused(groupId) then
      local paused = groupPaused[groupId]
      if not paused then
        paused = {}
        groupPaused[groupId] = paused
      end
      local actionRev = (WGA.ChatGroupActionRev and WGA.ChatGroupActionRev()) or 0
      if type(paused.players) ~= "table" or actionRev ~= paused.actionRev then
        paused.players = (WGA.ChatGroupPlayers and WGA.ChatGroupPlayers(groupId, PAINT_MSG_CAP)) or {}
        paused.actionRev = actionRev
      end
      return paused.players
    end
    return (WGA.ChatGroupPlayers and WGA.ChatGroupPlayers(groupId, PAINT_MSG_CAP)) or {}
  end
  local conv = activeConv()
  local store = (WGA.ChatGetMessages and WGA.ChatGetMessages(activeKey, PAINT_MSG_CAP)) or {}
  if conv and conv.kind == "channel" then
    if #store > 0 then return store end
    local hist = (WGA.GetChannelHistory and WGA.GetChannelHistory(conv.name)) or {}
    hist = tailSlice(hist, PAINT_MSG_CAP)
    local out = {}
    for _, h in ipairs(hist) do
      out[#out + 1] = {
        t = h.t,
        at = h.at,
        dir = "in",
        text = h.text,
        author = h.author or "?",
      }
    end
    return out
  end
  return store
end

local function chatClock(m)
  local epoch = tonumber(m and m.at)
  if not epoch or epoch < 1000000000 then
    local t = tonumber(m and m.t)
    local gt = (GetTime and GetTime()) or 0
    if t and t > 0 and gt > 0 and t <= gt + 1 then
      epoch = ((type(time) == "function" and time()) or 0) - (gt - t)
    else
      epoch = nil
    end
  end
  if not epoch or epoch < 1000000000 or type(date) ~= "function" then return "" end
  if date("%Y%m%d", epoch) ~= date("%Y%m%d") then
    return date("%m-%d %H:%M", epoch) or ""
  end
  return date("%H:%M", epoch) or ""
end

local function copyPaintRows(src)
  local out = {}
  for i = 1, #(src or {}) do
    local row = src[i]
    local copy = {}
    if type(row) == "table" then
      for k, v in pairs(row) do copy[k] = v end
    end
    out[i] = copy
  end
  return out
end

local function chatRowMatches(row, needle)
  if needle == "" then return true end
  local q = string.lower(needle)
  local function hit(value)
    local text = string.lower(tostring(value or ""))
    return text ~= "" and text:find(q, 1, true) ~= nil
  end
  if hit(row.author) or hit(row.text) or hit(row.channel) or hit(row.zone) or hit(row.class) then
    return true
  end
  if WGA.ChatReadableText and hit(WGA.ChatReadableText(row.text)) then
    return true
  end
  return false
end

local function messagesForPaint()
  local src
  if chatSearch ~= "" and chatSearchFrozen and chatSearchFrozen.key == (activeKey or "") then
    src = chatSearchFrozen.rows
  else
    src = messagesForActive()
  end
  if chatSearch == "" then return src end
  local out = {}
  for i = 1, #src do
    if chatRowMatches(src[i], chatSearch) then
      out[#out + 1] = src[i]
    end
  end
  return out
end

local function clearChatSearch()
  chatSearch = ""
  chatSearchFrozen = nil
  if chatPanel and chatPanel.chatSearchBox then
    chatSearchSilent = true
    chatPanel.chatSearchBox:SetText("")
    chatSearchSilent = false
  end
end

local function updateChannelToolbar(p)
  if not p then return end
  local groupId = activeGroupId()
  local showingSettings = groupId and groupPane == "settings"
  if p.paneTabs then
    if groupId then
      p.paneTabs:Show()
      if p.paneTabs.SetSelected then
        p.paneTabs:SetSelected(groupPane == "settings" and "settings" or "content")
      end
    else
      p.paneTabs:Hide()
    end
  end
  if p.pauseBtn then
    if groupId then p.pauseBtn:Show() else p.pauseBtn:Hide() end
    p.pauseBtn:ClearAllPoints()
    p.pauseBtn:SetPoint("TOPRIGHT", -10, -6)
    local paused = groupIsPaused(groupId)
    setButtonLabel(p.pauseBtn, paused and "继续" or "暂停")
    if p.pauseBtn.SetSelected then p.pauseBtn:SetSelected(paused) end
  end
  if p.chatInput then
    if groupId then
      if p.chatInput._paper then p.chatInput._paper:Hide() else p.chatInput:Hide() end
    else
      if p.chatInput._paper then p.chatInput._paper:Show() else p.chatInput:Show() end
    end
  end
  if p.sendBtn then
    if groupId then p.sendBtn:Hide() else p.sendBtn:Show() end
  end
  local showSearch = activeKey and not showingSettings
  if p.chatSearchBox then
    local wrap = p.chatSearchBox._paper or p.chatSearchBox
    if showSearch then wrap:Show() else wrap:Hide() end
  end
  if p.msgList then
    if showingSettings then p.msgList:Hide() else p.msgList:Show() end
    p.msgList:ClearAllPoints()
    p.msgList:SetPoint("TOPLEFT", 8, showSearch and -66 or -36)
    if groupId then
      p.msgList:SetPoint("BOTTOMRIGHT", -8, 8)
    else
      p.msgList:SetPoint("BOTTOMRIGHT", -8, 44)
    end
  end
  if p.groupSettings then
    if showingSettings then p.groupSettings:Show() else p.groupSettings:Hide() end
  end
  if p.msgEmpty and showingSettings then p.msgEmpty:Hide() end

  local conv = activeConv()
  local isCh = conv and conv.kind == "channel"
  local joined = isCh and isChannelJoined(conv and conv.name)
  local left = isCh and ((conv and conv.left) or (WGA.ChatIsChannelLeft and WGA.ChatIsChannelLeft(conv.name)))
  local showLeave = isCh and joined
  local showJoin = isCh and (not joined or left)
  if p.joinBtn then
    if showJoin then
      p.joinBtn:Show()
    else
      p.joinBtn:Hide()
    end
  end
  if p.leaveBtn then
    if showLeave then
      p.leaveBtn:ClearAllPoints()
      if showJoin and p.joinBtn then
        p.leaveBtn:SetPoint("RIGHT", p.joinBtn, "LEFT", -6, 0)
      else
        p.leaveBtn:SetPoint("TOPRIGHT", -10, -6)
      end
      p.leaveBtn:Show()
    else
      p.leaveBtn:Hide()
    end
  end
  if p.listenBtn then
    -- 已退出时不显示监听开关（先加入）
    if isCh and joined and not left then
      local on = WGA.ChatIsListening and WGA.ChatIsListening(conv.name)
      setButtonLabel(p.listenBtn, on and "监听中" or "已停听")
      if p.listenBtn.SetSelected then p.listenBtn:SetSelected(on and true or false) end
      p.listenBtn:ClearAllPoints()
      local anchor = (showLeave and p.leaveBtn) or (showJoin and p.joinBtn)
      if anchor then
        p.listenBtn:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
      else
        p.listenBtn:SetPoint("TOPRIGHT", -10, -6)
      end
      p.listenBtn:Show()
    else
      p.listenBtn:Hide()
    end
  end
  if p.headTitle then
    p.headTitle:ClearAllPoints()
    p.headTitle:SetPoint("TOPLEFT", 10, -8)
    local tabsShown = p.paneTabs and p.paneTabs:IsShown()
    if tabsShown then
      if Theme and Theme.ApplyText then Theme:ApplyText(p.headTitle, "text") end
      local titleW = 36
      if p.headTitle.GetStringWidth then
        titleW = math.max(36, math.ceil((p.headTitle:GetStringWidth() or 36) + 6))
      end
      p.headTitle:SetWidth(titleW)
      p.paneTabs:ClearAllPoints()
      p.paneTabs:SetPoint("LEFT", p.headTitle, "RIGHT", 8, 0)
    else
      if Theme and Theme.ApplyText then Theme:ApplyText(p.headTitle, "text") end
      local rightAnchor = nil
      if p.listenBtn and p.listenBtn:IsShown() then
        rightAnchor = p.listenBtn
      elseif p.leaveBtn and p.leaveBtn:IsShown() then
        rightAnchor = p.leaveBtn
      elseif p.joinBtn and p.joinBtn:IsShown() then
        rightAnchor = p.joinBtn
      end
      p.headTitle:SetWidth(0)
      if rightAnchor then
        p.headTitle:SetPoint("TOPRIGHT", rightAnchor, "TOPLEFT", -8, 0)
      else
        p.headTitle:SetPoint("TOPRIGHT", -10, -8)
      end
    end
  end
end

local function hideGroupRows(p)
  for _, row in ipairs(p and p.groupRows or {}) do
    row:Hide()
  end
end

local function hideGroupTip(row)
  if GameTooltip and row and GameTooltip:IsOwned(row) then
    GameTooltip:Hide()
  end
end

local function showGroupTip(row)
  if not row or not GameTooltip then return end
  local groupId = activeGroupId()
  local author = row._author
  if not groupId or not author then return end
  local msgs = (WGA.ChatGroupPlayerMessages and WGA.ChatGroupPlayerMessages(groupId, author, 5)) or {}
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  GameTooltip:SetText(tostring(author), 1, 1, 1)
  local info = WGA.ChatPlayerInfo and WGA.ChatPlayerInfo(author, row._guid)
  if info then
    if info.level then
      GameTooltip:AddLine("等级：" .. tostring(info.level), 0.9, 0.92, 0.95, true)
    end
    if info.class and info.class ~= "" then
      GameTooltip:AddLine("职业：" .. tostring(info.class), 0.9, 0.92, 0.95, true)
    end
    if info.zone and info.zone ~= "" then
      GameTooltip:AddLine("区域：" .. tostring(info.zone), 0.88, 0.69, 0.35, true)
    elseif info.state == "pending" then
      GameTooltip:AddLine("正在查询职业、等级和区域", 0.75, 0.78, 0.82, true)
    elseif info.state == "miss" then
      GameTooltip:AddLine("这次没查到，可再点「查询区域」", 0.75, 0.78, 0.82, true)
    else
      GameTooltip:AddLine("点「查询区域」可查职业、等级和区域", 0.75, 0.78, 0.82, true)
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("────────", 0.45, 0.5, 0.56, true)
  GameTooltip:AddLine("近期聊天记录", 1, 0.82, 0.35, true)
  if #msgs == 0 then
    GameTooltip:AddLine("还没有消息", 0.75, 0.78, 0.82, true)
  else
    for i = 1, #msgs do
      local m = msgs[i]
      local text = tostring(m and m.text or "")
      if WGA.ChatReadableText then
        local readable = WGA.ChatReadableText(text)
        if readable ~= "" then text = readable end
      end
      local channel = (m and m.channel and m.channel ~= "") and tostring(m.channel) or ""
      if channel ~= "" then
        GameTooltip:AddLine(channel, 0.55, 0.68, 0.82, true)
      end
      GameTooltip:AddLine(text, 0.9, 0.92, 0.95, true)
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("────────", 0.45, 0.5, 0.56, true)
  local hours = (WGA.ChatGroupSkipHours and WGA.ChatGroupSkipHours()) or 4
  if WGA.ChatGroupIsFollowed and WGA.ChatGroupIsFollowed(author) then
    GameTooltip:AddLine("已关注，排在列表前面", 0.88, 0.69, 0.35, true)
  else
    GameTooltip:AddLine("点「关注」后会置顶", 0.75, 0.78, 0.82, true)
  end
  GameTooltip:AddLine("左键点击私聊", 0.4, 0.85, 0.55, true)
  GameTooltip:AddLine("右键点击临时跳过，" .. tostring(hours) .. " 小时内不再显示", 1, 0.35, 0.35, true)
  GameTooltip:Show()
end

local function whisperGroupPlayer(name)
  name = tostring(name or "")
  if name == "" or name == "?" then return end
  if type(ChatFrame_OpenChat) == "function" then
    pcall(ChatFrame_OpenChat, "/w " .. name .. " ")
    return
  end
  if type(ChatFrame_SendTell) == "function" then
    pcall(ChatFrame_SendTell, name)
  end
end

local function skipGroupPlayer(name)
  if not WGA.ChatGroupSkipPlayer or not WGA.ChatGroupSkipPlayer(name) then
    print("|cffff6666WGA|r 无法跳过：玩家名为空")
    return
  end
  local hours = (WGA.ChatGroupSkipHours and WGA.ChatGroupSkipHours()) or 4
  print("|cff33ff99WGA|r 已跳过 " .. tostring(name) .. "，" .. tostring(hours) .. " 小时内不再显示")
  if chatSearchFrozen and type(chatSearchFrozen.rows) == "table" then
    local keep = {}
    local want = string.lower(tostring(name or ""):match("^([^%-]+)") or tostring(name or ""))
    for i = 1, #chatSearchFrozen.rows do
      local row = chatSearchFrozen.rows[i]
      local author = string.lower(tostring(row and row.author or ""):match("^([^%-]+)") or "")
      if author ~= want then keep[#keep + 1] = row end
    end
    chatSearchFrozen.rows = keep
  end
  local pausedId = activeGroupId()
  if pausedId and groupIsPaused(pausedId) then
    if not groupPaused[pausedId] then groupPaused[pausedId] = {} end
    groupPaused[pausedId].players = (WGA.ChatGroupPlayers and WGA.ChatGroupPlayers(pausedId, PAINT_MSG_CAP)) or {}
  end
  if chatPanel then
    chatPanel.msgPaintSig = nil
    if WGA.RefreshChatHub then WGA.RefreshChatHub() end
  end
end

local function reportGroupPlayer(row)
  local name = row and row._author
  if not name or name == "" or name == "?" then
    print("|cffff6666WGA|r 无法举报：玩家名为空")
    return
  end
  local reportType = PLAYER_REPORT_TYPE_SPAM or "spam"
  local loc
  if PlayerLocation and row._lineID and PlayerLocation.CreateFromChatLineID then
    local ok, created = pcall(PlayerLocation.CreateFromChatLineID, PlayerLocation, tonumber(row._lineID) or row._lineID)
    if ok then loc = created end
  end
  if not loc and PlayerLocation and row._guid and PlayerLocation.CreateFromGUID then
    local ok, created = pcall(PlayerLocation.CreateFromGUID, PlayerLocation, row._guid)
    if ok then loc = created end
  end
  if C_ReportSystem and type(C_ReportSystem.OpenReportPlayerDialog) == "function" then
    local ok, err = pcall(C_ReportSystem.OpenReportPlayerDialog, reportType, name, loc)
    if ok then return end
    print("|cffff6666WGA|r 举报失败：" .. tostring(err))
    return
  end
  print("|cffff6666WGA|r 当前客户端没有可用的举报入口")
end

local function bindGroupRowActions(row)
  if not row or row._wgaGroupAct then return end
  row._wgaGroupAct = true
  if row.RegisterForClicks then
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  end
  row:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      skipGroupPlayer(self._author)
    else
      whisperGroupPlayer(self._author)
    end
  end)
  row.reportBtn = Widgets:Button(row, "举报", 48, 22)
  row.reportBtn:SetPoint("RIGHT", -8, 0)
  row.reportBtn:SetScript("OnClick", function(self)
    reportGroupPlayer(self:GetParent())
  end)
  row.queryBtn = Widgets:Button(row, "查询区域", 72, 22)
  row.queryBtn:SetPoint("RIGHT", row.reportBtn, "LEFT", -4, 0)
  row.queryBtn:SetScript("OnClick", function(self)
    if self.IsEnabled and not self:IsEnabled() then return end
    local parent = self:GetParent()
    if parent and WGA.ChatQueryPlayer then
      WGA.ChatQueryPlayer(parent._author, parent._guid)
    end
  end)
  row.queryBtn:Hide()
  row.followBtn = Widgets:Button(row, "关注", 48, 22)
  row.followBtn:SetPoint("RIGHT", row.reportBtn, "LEFT", -4, 0)
  row.followBtn:SetScript("OnClick", function(self)
    local parent = self:GetParent()
    local name = parent and parent._author
    if not name or not WGA.ChatGroupToggleFollow then return end
    local on = WGA.ChatGroupToggleFollow(name)
    if on then
      print("|cff33ff99WGA|r 已关注 " .. tostring(name) .. "，会排在列表前面")
    else
      print("|cff33ff99WGA|r 已取消关注 " .. tostring(name))
    end
    if chatPanel then
      chatPanel.groupPaintSig = nil
      if WGA.RefreshChatHub then WGA.RefreshChatHub() end
    end
  end)
end

local function bindGroupTip(row)
  if not row or row._wgaGroupTip or not row.HookScript then return end
  row._wgaGroupTip = true
  row:HookScript("OnEnter", function(self) showGroupTip(self) end)
  row:HookScript("OnLeave", function(self) hideGroupTip(self) end)
end

local function measureFsWidth(fs, text)
  if not fs then return 0 end
  fs:SetText(text or "")
  -- 先放开宽度再量，避免上次截断后 GetStringWidth 一直偏小
  fs:SetWidth(2000)
  local w = 0
  if fs.GetStringWidth then w = fs:GetStringWidth() or 0 end
  if w < 1 and fs.GetWidth then w = fs:GetWidth() or 0 end
  if w < 8 and type(text) == "string" and text ~= "" then
    w = math.max(24, #text * 7)
  end
  return math.ceil(w + 2)
end

local function paintGroupPlayers(p)
  if not p or not p.msgList then return end
  p.groupRows = p.groupRows or {}
  local listW = 400
  if p.msgList.SyncChildWidth then
    listW = p.msgList:SyncChildWidth()
  elseif p.msgList.GetWidth then
    listW = math.max(40, (p.msgList:GetWidth() or 400) - 8)
    if p.msgList.child then p.msgList.child:SetWidth(listW) end
  end
  local groupId = activeGroupId()
  local paintRev = (WGA.ChatGroupPaintRev and WGA.ChatGroupPaintRev()) or 0
  local groupRev = (groupId and WGA.ChatGroupRev and WGA.ChatGroupRev(groupId)) or 0
  local actionRev = (WGA.ChatGroupActionRev and WGA.ChatGroupActionRev()) or 0
  local sig = table.concat({
    tostring(activeKey or ""),
    tostring(groupId or ""),
    tostring(groupRev),
    tostring(paintRev),
    tostring(actionRev),
    tostring(listW),
    groupIsPaused(groupId) and "1" or "0",
    tostring(groupPane or ""),
    chatSearch,
    chatSearchFrozen and "1" or "0",
  }, "\1")
  if p.groupPaintSig == sig then return end
  p.groupPaintSig = sig
  for _, line in ipairs(p.msgLines or {}) do line:Hide() end
  local players = messagesForPaint()
  if #players == 0 then
    hideGroupRows(p)
    if p.msgEmpty then
      if chatSearch ~= "" then
        p.msgEmpty:SetText("没有对上「" .. chatSearch .. "」的玩家或内容\n清空搜索后恢复刷新")
      elseif activeGroupId() == "other" then
        p.msgEmpty:SetText("这个分组还没有玩家\n没有进入其他分组的公共频道消息，会出现在这里")
      else
        p.msgEmpty:SetText("这个分组还没有玩家\n公共频道里出现对应关键字后，会列出玩家和最后一句话")
      end
      p.msgEmpty:Show()
    end
    p.msgList:SetContentHeight(40)
    return
  end
  if p.msgEmpty then p.msgEmpty:Hide() end
  local y = 0
  for i = 1, #players do
    local m = players[i]
    local row = p.groupRows[i]
    if not row then
      row = Widgets:Row(p.msgList.child, listW, 56)
      bindGroupTip(row)
      bindGroupRowActions(row)
      p.groupRows[i] = row
    end
    row._author = m.author
    if type(row._author) == "string" and row._author:find("-", 1, true) then
      local first, second = row._author:match("^([^%-]+)%-(.+)$")
      if first and second and second ~= "" then row._author = first .. " " .. second end
    end
    row._guid = m.guid
    row._lineID = m.lineID
    local who = tostring(m.author or "?")
    if who:find("-", 1, true) then
      local first, second = who:match("^([^%-]+)%-(.+)$")
      if first and second and second ~= "" then who = first .. " " .. second end
    end
    local channel = (m.channel and m.channel ~= "") and tostring(m.channel) or ""
    local zoneKnown = m.zone and m.zone ~= ""
    local zone = ""
    if zoneKnown then
      zone = tostring(m.zone)
    elseif m.whoState == "miss" then
      zone = "未找到"
    end
    if zoneKnown and (m.level or (m.class and m.class ~= "")) then
      local bits = {}
      if m.level then bits[#bits + 1] = tostring(m.level) .. "级" end
      if m.class and m.class ~= "" then bits[#bits + 1] = tostring(m.class) end
      bits[#bits + 1] = zone
      zone = table.concat(bits, " ")
    end
    local showQuery = not zoneKnown
    if row._rawBody ~= m.text then
      row._rawBody = m.text
      row._bodyText = (WGA.ChatReadableText and WGA.ChatReadableText(m.text)) or tostring(m.text or "")
    end
    local body = row._bodyText or ""
    local clock = chatClock(m)
    local rowSig = table.concat({
      who,
      channel,
      zone,
      body,
      clock,
      m.followed and "1" or "0",
      m.queried and "1" or "0",
      tostring(m.whoState or ""),
      m.whoLock and "1" or "0",
      showQuery and "1" or "0",
      tostring(listW),
    }, "\1")
    if row._layoutSig == rowSig and row._listW == listW and row:IsShown() then
      if row._paintY ~= y then
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row._paintY = y
      end
      row:Show()
      y = y + (row:GetHeight() or 56) + 4
    else
    if not row.nameFs then
      row.timeFs = Widgets:Text(row, "small", "", "muted")
      row.nameFs = Widgets:Text(row, "body", "", "text")
      row.channelFs = Widgets:Text(row, "small", "", "secondary")
      row.zoneFs = Widgets:Text(row, "small", "", "warning")
      row.timeFs:SetJustifyH("LEFT")
      row.nameFs:SetJustifyH("LEFT")
      row.channelFs:SetJustifyH("LEFT")
      row.zoneFs:SetJustifyH("LEFT")
      if row.timeFs.SetWordWrap then row.timeFs:SetWordWrap(false) end
      if row.nameFs.SetWordWrap then row.nameFs:SetWordWrap(false) end
      if row.channelFs.SetWordWrap then row.channelFs:SetWordWrap(false) end
      if row.zoneFs.SetWordWrap then row.zoneFs:SetWordWrap(false) end
    end
    row.title:Hide()
    if Theme and Theme.ApplyText then
      local nameTone = "text"
      if m.followed then
        nameTone = "accent"
      elseif m.queried then
        nameTone = "warning"
      end
      Theme:ApplyText(row.nameFs, nameTone)
      Theme:ApplyText(row.channelFs, "secondary")
      Theme:ApplyText(row.zoneFs, zoneKnown and "warning" or "muted")
    end
    if row.SetPin then
      if m.followed then
        row:SetPin("follow")
      elseif m.queried then
        row:SetPin("query")
      else
        row:SetPin(nil)
      end
    end
    if row.followBtn then
      local followW = m.followed and 56 or 48
      setButtonLabel(row.followBtn, m.followed and "已关注" or "关注")
      row.followBtn:SetWidth(followW)
      row.followBtn:ClearAllPoints()
      if showQuery and row.queryBtn then
        row.followBtn:SetPoint("RIGHT", row.queryBtn, "LEFT", -4, 0)
      else
        row.followBtn:SetPoint("RIGHT", row.reportBtn, "LEFT", -4, 0)
      end
      row.followBtn:Show()
    end
    if row.queryBtn then
      if showQuery then
        row.queryBtn:Show()
        local cooling = m.whoState == "cool" or m.whoState == "pending" or m.whoLock
        local queryLabel = cooling and "冷却中" or "查询区域"
        local queryW = cooling and 56 or 72
        setButtonLabel(row.queryBtn, queryLabel)
        row.queryBtn:SetWidth(queryW)
        if cooling then
          row.queryBtn:Disable()
          row.queryBtn:SetAlpha(0.55)
          if row.queryBtn.EnableMouse then row.queryBtn:EnableMouse(false) end
        else
          row.queryBtn:Enable()
          row.queryBtn:SetAlpha(1)
          if row.queryBtn.EnableMouse then row.queryBtn:EnableMouse(true) end
        end
      else
        row.queryBtn:Hide()
      end
    end
    local timeW = clock ~= "" and measureFsWidth(row.timeFs, clock) or 0
    local nameW = measureFsWidth(row.nameFs, who)
    local channelW = channel ~= "" and measureFsWidth(row.channelFs, channel) or 0
    local zoneW = measureFsWidth(row.zoneFs, zone)
    local gap = 8
    local followReserve = (m.followed and 56 or 48) + 8
    local queryReserve = 0
    if showQuery then
      local queryW = 72
      if m.whoState == "cool" or m.whoState == "pending" or m.whoLock then
        queryW = 56
      end
      queryReserve = queryW + 8
    end
    local avail = math.max(80, listW - 12 - 64 - followReserve - queryReserve)
    local used = nameW + zoneW + gap
    if timeW > 0 then used = used + timeW + gap end
    if channelW > 0 then used = used + channelW + gap end
    if used > avail then
      local overflow = used - avail
      if channelW > 0 then
        local cut = math.min(overflow, channelW)
        channelW = channelW - cut
        overflow = overflow - cut
      end
      if overflow > 0 then
        local cut = math.min(overflow, zoneW)
        zoneW = zoneW - cut
        overflow = overflow - cut
      end
      if overflow > 0 then
        nameW = math.max(36, nameW - overflow)
      end
    end
    if channelW < 8 then
      channel = ""
      channelW = 0
    end
    if zoneW < 8 then zoneW = 0 end
    row.nameFs:ClearAllPoints()
    row.channelFs:ClearAllPoints()
    row.zoneFs:ClearAllPoints()
    if row.timeFs then row.timeFs:ClearAllPoints() end
    if clock ~= "" and row.timeFs then
      row.timeFs:SetText(clock)
      row.timeFs:SetPoint("TOPLEFT", 12, -8)
      row.timeFs:SetHeight(16)
      row.timeFs:SetWidth(math.max(28, timeW))
      row.timeFs:Show()
      row.nameFs:SetPoint("LEFT", row.timeFs, "RIGHT", gap, 0)
    else
      if row.timeFs then row.timeFs:Hide() end
      row.nameFs:SetPoint("TOPLEFT", 12, -8)
    end
    row.nameFs:SetHeight(16)
    row.nameFs:SetWidth(math.max(36, nameW))
    row.channelFs:SetPoint("LEFT", row.nameFs, "RIGHT", gap, 0)
    row.channelFs:SetHeight(16)
    row.channelFs:SetWidth(math.max(1, channelW))
    if channel == "" then row.channelFs:Hide() else row.channelFs:Show() end
    if channel ~= "" then
      row.zoneFs:SetPoint("LEFT", row.channelFs, "RIGHT", gap, 0)
    else
      row.zoneFs:SetPoint("LEFT", row.nameFs, "RIGHT", gap, 0)
    end
    row.zoneFs:SetWidth(math.max(1, zoneW))
    row.zoneFs:SetHeight(16)
    row.nameFs:Show()
    if zoneW >= 8 then row.zoneFs:Show() else row.zoneFs:Hide() end
    row.sub:SetText(body ~= "" and body or " ")
    row.sub:ClearAllPoints()
    row.sub:SetPoint("TOPLEFT", 12, -28)
    local rightPad = 64 + followReserve + queryReserve
    row.sub:SetPoint("TOPRIGHT", -rightPad, -28)
    row.sub:SetJustifyV("TOP")
    if row.sub.SetWordWrap then row.sub:SetWordWrap(true) end
    if row.sub.SetNonSpaceWrap then row.sub:SetNonSpaceWrap(true) end
    local subW = math.max(40, listW - rightPad - 12)
    row.sub:SetWidth(subW)
    local subH = 14
    if row.sub.GetStringHeight then
      subH = math.max(14, row.sub:GetStringHeight() or 14)
    end
    row.sub:SetHeight(subH)
    local rowH = math.max(50, 28 + subH + 10)
    row:SetHeight(rowH)
    row:SetWidth(listW)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    if row.SetSelected then row:SetSelected(false) end
    if row.SetPin then
      if m.followed then
        row:SetPin("follow")
      elseif m.queried then
        row:SetPin("query")
      else
        row:SetPin(nil)
      end
    end
    row:Show()
    row._layoutSig = rowSig
    row._listW = listW
    row._paintY = y
    y = y + rowH + 4
    end
  end
  for i = #players + 1, #p.groupRows do
    p.groupRows[i]:Hide()
    p.groupRows[i]._layoutSig = nil
  end
  p.msgList:SetContentHeight(math.max(40, y))
  if chatSearch == "" and p.groupScrollKey ~= activeKey then
    p.groupScrollKey = activeKey
    if p.msgList.scroll and p.msgList.scroll.SetVerticalScroll then
      p.msgList.scroll:SetVerticalScroll(0)
    end
  end
end

local function paintMessages(p)
  if not p or not p.msgList then return end
  if activeGroupId() and groupPane == "settings" then
    for _, line in ipairs(p.msgLines or {}) do line:Hide() end
    hideGroupRows(p)
    if p.msgEmpty then p.msgEmpty:Hide() end
    return
  end
  if activeGroupId() then
    paintGroupPlayers(p)
    return
  end
  hideGroupRows(p)
  p.msgLines = p.msgLines or {}
  local all = messagesForPaint()
  -- 用外框实际宽度，并同步 scroll child（避免按创建时的 400 窄宽换行）
  local listW = 400
  if p.msgList.SyncChildWidth then
    listW = p.msgList:SyncChildWidth()
  elseif p.msgList.GetWidth then
    listW = math.max(40, (p.msgList:GetWidth() or 400) - 8)
    if p.msgList.child then p.msgList.child:SetWidth(listW) end
  elseif p.msgList.child and p.msgList.child.GetWidth then
    listW = p.msgList.child:GetWidth() or 400
  end
  local textW = math.max(40, listW - 8)
  if #all == 0 then
    p.msgPaintSig = nil
    for _, line in ipairs(p.msgLines) do line:Hide() end
    if p.msgEmpty then
      local tip
      if chatSearch ~= "" then
        tip = "没有对上「" .. chatSearch .. "」的内容\n清空搜索后恢复刷新"
      elseif not activeKey then
        tip = "选择左侧分组或会话，或收到密语 / 加入活动频道后出现在此"
      elseif activeGroupId() then
        if activeGroupId() == "other" then
          tip = "这个分组还没有玩家\n没有进入其他分组的公共频道消息，会出现在这里"
        else
          tip = "这个分组还没有玩家\n公共频道里出现对应关键字后，会列出玩家和最后一句话"
        end
      else
        local conv = activeConv()
        if conv and conv.kind == "channel" then
          local left = conv.left or (WGA.ChatIsChannelLeft and WGA.ChatIsChannelLeft(conv.name))
          local on = WGA.ChatIsListening and WGA.ChatIsListening(conv.name)
          if left or not isChannelJoined(conv.name) then
            tip = "已退出该频道\n点右上角「加入频道」可重新加入（最近退出保留 10 个）"
          elseif not on then
            tip = "已停止监听该频道\n打开「监听中」后才会收录新消息"
          else
            tip = "频道已加入 · 监听中\n暂无消息，等人发言后会出现在此"
          end
        else
          tip = "暂无消息"
        end
      end
      p.msgEmpty:SetText(tip)
      p.msgEmpty:Show()
    end
    p.msgList:SetContentHeight(40)
    return
  end
  if p.msgEmpty then p.msgEmpty:Hide() end
  local conv = activeConv()
  local groupId = activeGroupId()
  local isChannel = (conv and conv.kind == "channel") or groupId ~= nil
  local convName = (conv and conv.name) or groupId or ""
  -- 内容未变化（如别的会话来消息）时跳过整段重排，避免无谓的 SetText/GetStringHeight
  local last = all[#all]
  local sig = table.concat({
    activeKey or "",
    tostring(#all),
    tostring((groupId and WGA.ChatGroupRev and WGA.ChatGroupRev(groupId)) or (conv and conv.rev) or ""),
    tostring(last and last.t or 0),
    tostring(last and last.text or ""),
    tostring(listW),
    chatSearch,
    chatSearchFrozen and "1" or "0",
  }, "\1")
  if p.msgPaintSig == sig then return end
  p.msgPaintSig = sig
  local count = #all
  local y = 0
  for i = 1, count do
    local m = all[i]
    local line = p.msgLines[i]
    if not line then
      line = CreateFrame("Frame", nil, p.msgList.child)
      line.msg = line:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
      line.msg:SetJustifyH("LEFT")
      line.msg:SetJustifyV("TOP")
      if line.msg.SetWordWrap then line.msg:SetWordWrap(true) end
      if line.msg.SetNonSpaceWrap then line.msg:SetNonSpaceWrap(true) end
      if WGA.BindChatHyperlinks then WGA.BindChatHyperlinks(line) end
      p.msgLines[i] = line
    elseif not line.msg then
      if line.head then line.head:Hide() end
      if line.body then line.body:Hide() end
      line.msg = line:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
      line.msg:SetJustifyH("LEFT")
      line.msg:SetJustifyV("TOP")
      if line.msg.SetWordWrap then line.msg:SetWordWrap(true) end
      if line.msg.SetNonSpaceWrap then line.msg:SetNonSpaceWrap(true) end
      if WGA.BindChatHyperlinks then WGA.BindChatHyperlinks(line) end
    end
    local cacheHit = line._msgRef == m
      and line._textW == textW
      and line._listW == listW
      and line._isChannel == isChannel
      and line._convName == convName
      and line._clock == chatClock(m)
    local h
    if cacheHit then
      h = line._h or 18
    else
      line:SetWidth(listW)
      line.msg:ClearAllPoints()
      line.msg:SetPoint("TOPLEFT", 4, -2)
      line.msg:SetWidth(textW)
      local who
      if isChannel then
        who = tostring(m.author or "?")
        if groupId and m.channel and m.channel ~= "" then
          who = who .. " · " .. tostring(m.channel)
        end
      elseif m.dir == "out" then
        who = (UnitName and UnitName("player")) or "我"
      else
        who = (conv and conv.name) or "?"
      end
      local formatted = (WGA.FormatChatLine and WGA.FormatChatLine(who, m.text, m.class_file))
        or string.format("[%s]: %s", who, tostring(m.text or ""))
      local clock = chatClock(m)
      if clock ~= "" then
        formatted = "|cff8a8f98[" .. clock .. "]|r " .. formatted
      end
      line.msg:SetText(formatted)
      local bodyH = 14
      if line.msg.GetStringHeight then
        bodyH = math.max(14, line.msg:GetStringHeight() or 14)
      end
      h = math.max(18, bodyH + 6)
      line._msgRef = m
      line._textW = textW
      line._listW = listW
      line._isChannel = isChannel
      line._convName = convName
      line._clock = chatClock(m)
      line._h = h
    end
    line:SetHeight(h)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -y)
    line:Show()
    y = y + h + 2
  end
  for i = count + 1, #p.msgLines do
    p.msgLines[i]:Hide()
  end
  p.msgList:SetContentHeight(math.max(40, y))
  if chatSearch == "" and p.msgList.scroll and p.msgList.scroll.SetVerticalScroll then
    if groupId then
      p.msgList.scroll:SetVerticalScroll(0)
    else
      local max = p.msgList.scroll:GetVerticalScrollRange() or 0
      p.msgList.scroll:SetVerticalScroll(max)
    end
  end
end

local LIST_SECTIONS = {
  { id = "group", label = "分组" },
  { id = "channel", label = "频道" },
  { id = "whisper", label = "私聊" },
}

local function listFoldState()
  local b = chatCharBucket()
  if type(b.list_fold) ~= "table" then b.list_fold = {} end
  return b.list_fold
end

local function sectionFolded(id)
  return listFoldState()[id] and true or false
end

local function makeSectionHead(parent, width)
  local head = CreateFrame("Button", nil, parent, "BackdropTemplate")
  if not head.SetBackdrop and BackdropTemplateMixin then
    pcall(function() Mixin(head, BackdropTemplateMixin) end)
  end
  head:SetSize(width or 200, 28)
  head:EnableMouse(true)
  head:RegisterForClicks("LeftButtonUp")
  if head.SetBackdrop then
    pcall(function()
      head:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 0, right = 0, top = 0, bottom = 0 },
      })
    end)
  end
  if Theme and Theme.RegisterPaper then Theme:RegisterPaper(head, "panelSoft") end
  head.bar = head:CreateTexture(nil, "OVERLAY")
  head.bar:SetPoint("TOPLEFT", 0, 0)
  head.bar:SetPoint("BOTTOMLEFT", 0, 0)
  head.bar:SetWidth(4)
  head.mark = Widgets:Text(head, "heading", "+", "accent")
  head.mark:SetPoint("LEFT", 12, 0)
  head.mark:SetWidth(16)
  head.label = Widgets:Text(head, "heading", "", "accent")
  head.label:SetPoint("LEFT", head.mark, "RIGHT", 4, 0)
  head.label:SetJustifyH("LEFT")
  head.meta = Widgets:Text(head, "small", "", "muted")
  head.meta:SetPoint("RIGHT", -10, 0)
  head.meta:SetJustifyH("RIGHT")
  local function paint()
    local bg = Theme:Color(head.hovered and "rowHover" or "panelSoft")
    local border = Theme:Color("accent")
    if head.SetBackdropColor then
      head:SetBackdropColor(bg[1], bg[2], bg[3], 1)
      head:SetBackdropBorderColor(border[1], border[2], border[3], 0.7)
    end
    if head.bar and Theme.SetColorTexture then
      Theme:SetColorTexture(head.bar, "accent")
    end
  end
  head:SetScript("OnEnter", function(self)
    self.hovered = true
    paint()
  end)
  head:SetScript("OnLeave", function(self)
    self.hovered = false
    paint()
  end)
  if Theme and Theme.AddPaint then Theme:AddPaint(head, paint) end
  paint()
  function head:SetHead(mark, label, meta)
    self.mark:SetText(mark or "")
    self.label:SetText(label or "")
    self.meta:SetText(meta or "")
  end
  return head
end

local function paintConvList(p)
  if not p or not p.convList then return end
  p.convLines = p.convLines or {}
  p.convHeads = p.convHeads or {}
  local convs = (WGA.ChatListConversations and WGA.ChatListConversations()) or {}
  local buckets = { group = {}, channel = {}, whisper = {} }
  local groups = (WGA.ChatGroupList and WGA.ChatGroupList()) or {}
  for i = 1, #groups do buckets.group[#buckets.group + 1] = groups[i] end
  for i = 1, #convs do
    local c = convs[i]
    if c.kind ~= "debug" then
      if c.kind == "channel" then
        buckets.channel[#buckets.channel + 1] = c
      else
        buckets.whisper[#buckets.whisper + 1] = c
      end
    end
  end
  local listW = (p.convList.child and p.convList.child:GetWidth()) or (LEFT_W - 16)
  local sigParts = {
    tostring(activeKey or ""),
    tostring(listW),
    sectionFolded("group") and "1" or "0",
    sectionFolded("channel") and "1" or "0",
    sectionFolded("whisper") and "1" or "0",
  }
  for s = 1, #LIST_SECTIONS do
    local items = buckets[LIST_SECTIONS[s].id]
    for i = 1, #items do
      local c = items[i]
      sigParts[#sigParts + 1] = tostring(c.key or "")
      sigParts[#sigParts + 1] = tostring(c.unread or 0)
      sigParts[#sigParts + 1] = tostring(c.rev or "")
      sigParts[#sigParts + 1] = tostring(c.preview or "")
      sigParts[#sigParts + 1] = c.left and "1" or "0"
    end
  end
  local sig = table.concat(sigParts, "\1")
  if p.convPaintSig == sig then return end
  p.convPaintSig = sig
  for _, line in ipairs(p.convLines) do line:Hide() end
  for _, head in ipairs(p.convHeads) do head:Hide() end
  if p.convEmpty then p.convEmpty:Hide() end
  local y = 0
  local lineIndex = 0
  for s = 1, #LIST_SECTIONS do
    local sec = LIST_SECTIONS[s]
    local items = buckets[sec.id]
    local head = p.convHeads[s]
    if not head then
      head = makeSectionHead(p.convList.child, listW)
      head:SetScript("OnClick", function(self)
        if not self._sec then return end
        local fold = listFoldState()
        fold[self._sec] = not fold[self._sec]
        if chatPanel then paintConvList(chatPanel) end
      end)
      p.convHeads[s] = head
    end
    head._sec = sec.id
    local unread = 0
    for i = 1, #items do unread = unread + (tonumber(items[i].unread) or 0) end
    local mark = sectionFolded(sec.id) and "+" or "-"
    local meta = tostring(#items)
    if unread > 0 then meta = meta .. " · " .. tostring(unread) end
    if head.SetHead then head:SetHead(mark, sec.label, meta) end
    head:SetWidth(listW)
    head:SetHeight(28)
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", 0, -y)
    head:Show()
    y = y + 32
    if not sectionFolded(sec.id) then
      for i = 1, #items do
        local c = items[i]
        lineIndex = lineIndex + 1
        local line = p.convLines[lineIndex]
        if not line then
          line = Widgets:Row(p.convList.child, listW, 48)
          line:SetScript("OnClick", function(self)
            if not self._key then return end
            if activeKey ~= self._key then clearChatSearch() end
            activeKey = self._key
            rememberActiveKey()
            groupPane = "content"
            local groupId = activeGroupId()
            if groupId and WGA.ChatGroupMarkRead then
              WGA.ChatGroupMarkRead(groupId)
            elseif WGA.ChatMarkRead then
              WGA.ChatMarkRead(activeKey)
            end
            if chatPanel then
              local conv = WGA.ChatGetConv and WGA.ChatGetConv(activeKey)
              if chatPanel.headTitle then
                local title = (conv and conv.name) or activeKey
                if groupId then
                  local defs = WGA.ChatGroupDefs and WGA.ChatGroupDefs() or {}
                  for d = 1, #defs do
                    if defs[d].id == groupId then title = defs[d].name break end
                  end
                elseif conv and conv.kind == "channel" then
                  title = "频道 · " .. title
                end
                chatPanel.headTitle:SetText(title)
              end
              updateChannelToolbar(chatPanel)
              paintConvList(chatPanel)
              paintMessages(chatPanel)
            end
            refreshChatTabBadge()
          end)
          p.convLines[lineIndex] = line
        end
        line._key = c.key
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetWidth(listW)
        local title = tostring(c.name or c.key)
        if c.kind == "group" then
          title = c.name or title
        elseif c.kind == "channel" then
          title = "#" .. title
          if c.left then title = title .. " ·退" end
        end
        if (tonumber(c.unread) or 0) > 0 then
          title = title .. " ·" .. tostring(c.unread)
        end
        line.title:SetText(title)
        line.sub:SetText(c.preview ~= "" and c.preview or " ")
        if line.SetSelected then
          line:SetSelected(activeKey == c.key)
        end
        line:Show()
        y = y + 52
      end
    end
  end
  for i = lineIndex + 1, #p.convLines do
    p.convLines[i]:Hide()
  end
  p.convList:SetContentHeight(math.max(40, y))
end

local function paintGroupSettings(p)
  if not p or not p.groupKeywordList then return end
  local id = activeGroupId()
  local rows = p.groupKeywordRows or {}
  for i = 1, #rows do rows[i]:Hide() end
  local words = (id and WGA.ChatGroupKeywords and WGA.ChatGroupKeywords(id)) or {}
  if p.gsHint then
    if id == "other" then
      p.gsHint:SetText("没有进入前面分组的公共频道消息，会进入「其他」。这一组不靠关键字。")
    else
      p.gsHint:SetText("当前分组的关键字。正文包含其中任一词就会收入这一组。")
    end
  end
  if p.groupKeywordEmpty then
    if id == "other" then
      p.groupKeywordEmpty:SetText("其他分组不靠关键字")
    else
      p.groupKeywordEmpty:SetText("还没有关键字")
    end
    if #words == 0 then p.groupKeywordEmpty:Show() else p.groupKeywordEmpty:Hide() end
  end
  if p.groupKeywordList.SyncChildWidth then p.groupKeywordList:SyncChildWidth() end
  local maxW = (p.groupKeywordList.child and p.groupKeywordList.child:GetWidth()) or 280
  if maxW < 80 then maxW = 280 end
  local chipH = 22
  local gapX = 10
  local gapY = 10
  local x = 2
  local y = -8
  for i = 1, #words do
    local word = words[i]
    local chip = rows[i]
    if not chip then
      chip = Widgets:Chip(p.groupKeywordList.child, word, "muted")
      chip:SetHeight(chipH)
      local del = Widgets:CloseButton(chip, 14)
      del:SetPoint("TOPRIGHT", chip, "TOPRIGHT", 5, 5)
      del:HookScript("OnEnter", function(self)
        if GameTooltip then
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:SetText("删除")
          GameTooltip:Show()
        end
      end)
      del:SetScript("OnClick", function(self)
        local host = self:GetParent()
        local id = activeGroupId()
        if id and host and host._word and WGA.ChatGroupRemoveKeyword then
          WGA.ChatGroupRemoveKeyword(id, host._word)
        end
        if WGA.RefreshChatHub then WGA.RefreshChatHub() end
      end)
      chip.del = del
      rows[i] = chip
    end
    chip._word = word
    if chip.SetChipText then chip:SetChipText(word, "muted") end
    local textW = (chip.label and chip.label.GetStringWidth and chip.label:GetStringWidth()) or 40
    chip:SetWidth(math.max(52, textW + 28))
    if chip.label then
      chip.label:ClearAllPoints()
      chip.label:SetPoint("LEFT", 8, 0)
      chip.label:SetPoint("RIGHT", -14, 0)
      chip.label:SetJustifyH("LEFT")
    end
    if x > 2 and (x + chip:GetWidth() + 6) > maxW then
      x = 2
      y = y - chipH - gapY
    end
    chip:ClearAllPoints()
    chip:SetPoint("TOPLEFT", x, y)
    chip:Show()
    if chip.del then chip.del:Show() end
    x = x + chip:GetWidth() + gapX
  end
  for i = #words + 1, #rows do rows[i]:Hide() end
  p.groupKeywordRows = rows
  local contentH = 40
  if #words > 0 then contentH = math.max(40, -y + chipH + 12) end
  p.groupKeywordList:SetContentHeight(contentH)
end

local function refreshChatHub()
  if not chatPanel or not chatPanel:IsShown() then
    refreshChatTabBadge()
    return
  end
  syncChannelSessions()
  restoreActiveKey()
  paintConvList(chatPanel)
  if activeKey then
    local groupId = activeGroupId()
    local conv = WGA.ChatGetConv and WGA.ChatGetConv(activeKey)
    if chatPanel.headTitle then
      local title = (conv and conv.name) or activeKey
      if groupId then
        local defs = WGA.ChatGroupDefs and WGA.ChatGroupDefs() or {}
        for i = 1, #defs do
          if defs[i].id == groupId then title = defs[i].name break end
        end
      elseif conv and conv.kind == "channel" then
        title = "频道 · " .. title
      end
      chatPanel.headTitle:SetText(title)
    end
    if groupId and WGA.ChatGroupMarkRead then
      WGA.ChatGroupMarkRead(groupId)
    elseif WGA.ChatMarkRead then
      WGA.ChatMarkRead(activeKey)
    end
  else
    if chatPanel.headTitle then chatPanel.headTitle:SetText("会话") end
  end
  updateChannelToolbar(chatPanel)
  if activeGroupId() and groupPane == "settings" then
    paintGroupSettings(chatPanel)
  end
  paintMessages(chatPanel)
  refreshChatTabBadge()
end

function WGA.RefreshChatHub()
  refreshChatHub()
end

function WGA.ChatHubShown()
  return chatPanel and chatPanel:IsShown() and true or false
end

function WGA.MountChatHubPanel(parent)
  if chatPanel then return chatPanel end
  if not Widgets or not Theme then return nil end

  local p = Widgets:Panel(parent)
  p:SetPoint("TOPLEFT", Theme.sizes.inset, -(Theme.sizes.headerHeight + 8))
  p:SetPoint("BOTTOMRIGHT", -Theme.sizes.inset, Theme.sizes.inset)
  p:Hide()
  p.convLines = {}
  p.msgLines = {}

  local left = Widgets:Panel(p)
  left:SetPoint("TOPLEFT", 8, -8)
  left:SetPoint("BOTTOMLEFT", 8, 8)
  left:SetWidth(LEFT_W)
  p.leftHost = left

  local leftHead = Widgets:Text(left, "heading", "会话", "text")
  leftHead:SetPoint("TOPLEFT", 10, -8)

  local refreshChBtn = Widgets:Button(left, "刷新", 44, 22)
  refreshChBtn:SetPoint("TOPRIGHT", -8, -6)
  refreshChBtn:SetScript("OnClick", function()
    syncChannelSessions()
    refreshChatHub()
    print("|cff33ff99WGA|r 已同步已加入的活动频道")
  end)
  p.refreshChBtn = refreshChBtn

  p.convList = Widgets:ScrollArea(left, LEFT_W - 16, 400)
  p.convList:SetPoint("TOPLEFT", 8, -32)
  p.convList:SetPoint("BOTTOMRIGHT", -8, 8)
  p.convEmpty = Widgets:Text(left, "small", "", "muted")
  p.convEmpty:SetPoint("TOPLEFT", p.convList, "TOPLEFT", 8, -8)
  p.convEmpty:SetPoint("RIGHT", p.convList, "RIGHT", -8, 0)
  p.convEmpty:SetJustifyH("LEFT")
  if p.convEmpty.SetWordWrap then p.convEmpty:SetWordWrap(true) end

  local right = Widgets:Panel(p)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT", -8, 8)
  p.rightHost = right

  p.joinBtn = Widgets:Button(right, "加入频道", 72, 22)
  p.joinBtn:SetPoint("TOPRIGHT", -10, -6)
  p.joinBtn:Hide()
  p.joinBtn:SetScript("OnClick", function()
    local conv = activeConv()
    if not conv or conv.kind ~= "channel" or not conv.name then return end
    local name = conv.name
    local ok, reason = WGA.JoinChatChannel and WGA.JoinChatChannel(name)
    if ok then
      print("|cff33ff99WGA|r 已重新加入频道：" .. tostring(name))
      if WGA.ChatOnChannelJoined then
        WGA.ChatOnChannelJoined(name)
      end
    else
      print("|cffff6666WGA|r 加入失败（" .. tostring(reason) .. "）。频道位可能已满，请先退出其它频道。")
    end
    updateChannelToolbar(p)
    paintMessages(p)
    paintConvList(p)
    if C_Timer and C_Timer.After then
      C_Timer.After(0.4, function()
        if chatPanel and chatPanel:IsShown() then
          refreshChatHub()
        end
      end)
    end
  end)

  p.leaveBtn = Widgets:Button(right, "退出频道", 72, 22)
  p.leaveBtn:SetPoint("RIGHT", p.joinBtn, "LEFT", -6, 0)
  p.leaveBtn:Hide()
  p.leaveBtn:SetScript("OnClick", function()
    local conv = activeConv()
    if not conv or conv.kind ~= "channel" or not conv.name then return end
    local name = conv.name
    local ok = WGA.LeaveChatChannel and WGA.LeaveChatChannel(name)
    if ok then
      print("|cff33ff99WGA|r 已退出频道：" .. tostring(name) .. "（最近退出保留最多 10 个）")
    else
      print("|cffff6666WGA|r 退出失败：" .. tostring(name))
    end
    -- LeaveChatChannel 内已调 ChatOnChannelLeft
    updateChannelToolbar(p)
    paintMessages(p)
    paintConvList(p)
    if C_Timer and C_Timer.After then
      C_Timer.After(0.4, function()
        if chatPanel and chatPanel:IsShown() then
          refreshChatHub()
        end
      end)
    end
  end)

  p.listenBtn = Widgets:Button(right, "监听中", 64, 22)
  p.listenBtn:SetPoint("RIGHT", p.leaveBtn, "LEFT", -6, 0)
  p.listenBtn:Hide()
  p.listenBtn:SetScript("OnClick", function()
    local conv = activeConv()
    if not conv or conv.kind ~= "channel" or not conv.name then return end
    if conv.left or (WGA.ChatIsChannelLeft and WGA.ChatIsChannelLeft(conv.name)) then
      print("|cffff6666WGA|r 请先重新加入频道再开监听")
      return
    end
    local on = WGA.ChatIsListening and WGA.ChatIsListening(conv.name)
    if WGA.ChatSetListening then
      WGA.ChatSetListening(conv.name, not on)
    end
    local nowOn = WGA.ChatIsListening and WGA.ChatIsListening(conv.name)
    print("|cff33ff99WGA|r 频道「" .. tostring(conv.name) .. "」" .. (nowOn and "开始监听" or "已停止监听"))
    updateChannelToolbar(p)
    paintConvList(p)
    paintMessages(p)
  end)

  p.chatSearchBox = Widgets:Input(right, 220, 22)
  if p.chatSearchBox._paper then
    p.chatSearchBox._paper:ClearAllPoints()
    p.chatSearchBox._paper:SetPoint("TOPLEFT", 8, -34)
    p.chatSearchBox._paper:SetPoint("TOPRIGHT", -8, -34)
    p.chatSearchBox._paper:SetHeight(28)
  else
    p.chatSearchBox:SetPoint("TOPLEFT", 8, -34)
  end
  p.chatSearchHint = Widgets:Text(p.chatSearchBox._paper or right, "small", "搜索名字或内容，搜索时暂停刷新", "muted")
  p.chatSearchHint:SetPoint("LEFT", 8, 0)
  local function syncSearchHint()
    if not p.chatSearchHint or not p.chatSearchBox then return end
    local text = tostring(p.chatSearchBox:GetText() or "")
    local focused = p.chatSearchBox.HasFocus and p.chatSearchBox:HasFocus()
    if text == "" and not focused then p.chatSearchHint:Show() else p.chatSearchHint:Hide() end
  end
  p.chatSearchBox:SetScript("OnTextChanged", function(self)
    if chatSearchSilent then
      syncSearchHint()
      return
    end
    local text = tostring(self:GetText() or ""):match("^%s*(.-)%s*$") or ""
    if text ~= "" and chatSearch == "" then
      chatSearchFrozen = { key = activeKey or "", rows = copyPaintRows(messagesForActive()) }
    end
    chatSearch = text
    if text == "" then chatSearchFrozen = nil end
    p.msgPaintSig = nil
    p.groupPaintSig = nil
    syncSearchHint()
    paintMessages(p)
  end)
  p.chatSearchBox:SetScript("OnEditFocusGained", syncSearchHint)
  p.chatSearchBox:SetScript("OnEditFocusLost", syncSearchHint)
  p.chatSearchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  if p.chatSearchBox._paper then p.chatSearchBox._paper:Hide() end

  p.headTitle = Widgets:Text(right, "title", "会话", "text")
  p.headTitle:SetPoint("TOPLEFT", 10, -8)
  p.headTitle:SetPoint("TOPRIGHT", -10, -8)
  p.headTitle:SetJustifyH("LEFT")

  p.paneTabs = Widgets:TabBar(right, {
    { id = "content", label = "内容" },
    { id = "settings", label = "设置" },
  })
  p.paneTabs:SetHeight(28)
  p.paneTabs:SetPoint("LEFT", p.headTitle, "RIGHT", 8, 0)
  p.paneTabs:Hide()
  if p.paneTabs.Layout then p.paneTabs:Layout() end
  for _, tabId in ipairs({ "content", "settings" }) do
    local tab = p.paneTabs.GetTab and p.paneTabs:GetTab(tabId)
    if tab then tab:SetHeight(28) end
  end
  p.paneTabs:OnChange(function(id)
    if id ~= "content" and id ~= "settings" then return end
    groupPane = id
    p.msgPaintSig = nil
    p.groupPaintSig = nil
    refreshChatHub()
  end)
  p.pauseBtn = Widgets:Button(right, "暂停", 52, 22)
  p.pauseBtn:SetPoint("TOPRIGHT", -10, -6)
  p.pauseBtn:Hide()
  p.pauseBtn:SetScript("OnClick", function()
    local groupId = activeGroupId()
    if not groupId then return end
    if groupIsPaused(groupId) then
      groupPaused[groupId] = nil
      if WGA.ChatGroupSetPaused then WGA.ChatGroupSetPaused(groupId, false) end
    else
      groupPaused[groupId] = {
        players = (WGA.ChatGroupPlayers and WGA.ChatGroupPlayers(groupId, PAINT_MSG_CAP)) or {},
        actionRev = (WGA.ChatGroupActionRev and WGA.ChatGroupActionRev()) or 0,
      }
      if WGA.ChatGroupSetPaused then WGA.ChatGroupSetPaused(groupId, true) end
    end
    p.msgPaintSig = nil
    p.groupPaintSig = nil
    refreshChatHub()
  end)
  p.pauseBtn:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    local groupId = activeGroupId()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    if groupIsPaused(groupId) then
      GameTooltip:SetText("继续收录", 1, 1, 1)
      GameTooltip:AddLine("只恢复当前分组。点继续后，这个分组重新收录，公共频道、说和喊里对应的消息也会再显示。", 0.75, 0.78, 0.82, true)
    else
      GameTooltip:SetText("暂停收录", 1, 1, 1)
      GameTooltip:AddLine("只对当前分组有效，效果类似设置里的屏蔽。", 0.75, 0.78, 0.82, true)
      GameTooltip:AddLine("暂停后这个分组不再收录新消息，公共频道、说和喊里对上这一组的消息也会隐藏。", 0.75, 0.78, 0.82, true)
      GameTooltip:AddLine("其他分组继续收录。", 0.75, 0.78, 0.82, true)
    end
    GameTooltip:Show()
  end)
  p.pauseBtn:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  p.groupSettings = CreateFrame("Frame", nil, right)
  p.groupSettings:SetPoint("TOPLEFT", 8, -36)
  p.groupSettings:SetPoint("BOTTOMRIGHT", -8, 8)
  p.groupSettings:Hide()
  local gsHint = Widgets:Text(p.groupSettings, "small", "当前分组的关键字。正文包含其中任一词就会收入这一组。", "muted")
  gsHint:SetPoint("TOPLEFT", 0, 0)
  gsHint:SetPoint("TOPRIGHT", 0, 0)
  gsHint:SetJustifyH("LEFT")
  if gsHint.SetWordWrap then gsHint:SetWordWrap(true) end
  p.gsHint = gsHint
  p.groupKeywordBox = Widgets:Input(p.groupSettings, 180, 22)
  p.groupKeywordBox:SetPoint("TOPLEFT", 0, -28)
  local function addGroupKeyword()
    local id = activeGroupId()
    if not id or not p.groupKeywordBox then return end
    if WGA.ChatGroupAddKeyword then WGA.ChatGroupAddKeyword(id, p.groupKeywordBox:GetText()) end
    p.groupKeywordBox:SetText("")
    refreshChatHub()
  end
  p.groupKeywordBox:SetScript("OnEnterPressed", function(self)
    addGroupKeyword()
    self:ClearFocus()
  end)
  local gsAdd = Widgets:Button(p.groupSettings, "添加", 52, 22)
  gsAdd:SetPoint("LEFT", p.groupKeywordBox._paper or p.groupKeywordBox, "RIGHT", 6, 0)
  gsAdd:SetScript("OnClick", addGroupKeyword)
  local gsClear = Widgets:Button(p.groupSettings, "清空", 52, 22)
  gsClear:SetPoint("LEFT", gsAdd, "RIGHT", 6, 0)
  gsClear:SetScript("OnClick", function()
    local id = activeGroupId()
    if id and WGA.ChatGroupClearKeywords then WGA.ChatGroupClearKeywords(id) end
    refreshChatHub()
  end)
  local gsReset = Widgets:Button(p.groupSettings, "恢复默认", 76, 22)
  gsReset:SetPoint("LEFT", gsClear, "RIGHT", 6, 0)
  gsReset:SetScript("OnClick", function()
    local id = activeGroupId()
    if id and WGA.ChatGroupResetKeywords then WGA.ChatGroupResetKeywords(id) end
    refreshChatHub()
  end)
  p.groupKeywordList = Widgets:ScrollArea(p.groupSettings, 300, 200)
  p.groupKeywordList:SetPoint("TOPLEFT", 0, -60)
  p.groupKeywordList:SetPoint("BOTTOMRIGHT", 0, 0)
  p.groupKeywordRows = {}
  p.groupKeywordEmpty = Widgets:Text(p.groupKeywordList.child, "small", "还没有关键字", "muted")
  p.groupKeywordEmpty:SetPoint("TOPLEFT", 0, -4)

  local inputH = 24
  p.chatInput = Widgets:Input(right, 200, 22)
  if p.chatInput._paper then
    p.chatInput._paper:ClearAllPoints()
    p.chatInput._paper:SetPoint("BOTTOMLEFT", 10, 8)
    p.chatInput._paper:SetPoint("BOTTOMRIGHT", -84, 8)
    p.chatInput._paper:SetHeight(inputH)
  else
    p.chatInput:ClearAllPoints()
    p.chatInput:SetPoint("BOTTOMLEFT", 10, 10)
    p.chatInput:SetPoint("BOTTOMRIGHT", -84, 10)
  end

  local sendBtn = Widgets:Button(right, "发送", 68, 24)
  sendBtn:SetContained(true)
  sendBtn:SetPoint("BOTTOMRIGHT", -10, 8)
  p.sendBtn = sendBtn
  local function doSend()
    local box = p.chatInput
    local text = box and box.GetText and tostring(box:GetText() or "") or ""
    text = text:match("^%s*(.-)%s*$") or ""
    if text == "" then return end
    if not activeKey then
      print("|cffff6666WGA|r 请先选择左侧会话")
      return
    end
    local conv = WGA.ChatGetConv and WGA.ChatGetConv(activeKey)
    if conv and conv.kind == "debug" then
      if box.SetText then box:SetText("") end
      return
    end
    if conv and conv.kind == "channel" then
      local ch = conv.name
      if not isChannelJoined(ch) then
        print("|cffff6666WGA|r 尚未加入频道，请先在活动详情加入")
        return
      end
      if WGA.ChatIsListening and not WGA.ChatIsListening(ch) then
        -- 发送时自动恢复监听，避免自己说话却看不到
        if WGA.ChatSetListening then WGA.ChatSetListening(ch, true) end
      end
      if WGA.SendChannelChat then
        local ok, err = WGA.SendChannelChat(ch, text)
        if not ok then
          print("|cffff6666WGA|r 发送失败：" .. tostring(err))
          return
        end
      end
    else
      local peer = (conv and conv.name) or activeKey
      local ok, err = WGA.ChatSendWhisper(peer, text)
      if not ok then
        print("|cffff6666WGA|r 密语失败：" .. tostring(err))
        return
      end
    end
    if box.SetText then box:SetText("") end
    refreshChatHub()
  end
  sendBtn:SetScript("OnClick", doSend)
  if p.chatInput.SetScript then
    p.chatInput:SetScript("OnEnterPressed", function()
      doSend()
    end)
  end

  p.msgList = Widgets:ScrollArea(right, 400, 400)
  p.msgList:SetPoint("TOPLEFT", 8, -36)
  p.msgList:SetPoint("BOTTOMRIGHT", -8, 44)
  p.msgEmpty = Widgets:Text(right, "small", "", "muted")
  p.msgEmpty:SetPoint("TOPLEFT", p.msgList, "TOPLEFT", 8, -8)
  p.msgEmpty:SetPoint("RIGHT", p.msgList, "RIGHT", -8, 0)
  p.msgEmpty:SetJustifyH("LEFT")
  if p.msgEmpty.SetWordWrap then p.msgEmpty:SetWordWrap(true) end

  p:SetScript("OnShow", function()
    p.msgPaintSig = nil -- 重新展示时强制重排并滚到最新
    p.groupPaintSig = nil
    p.convPaintSig = nil
    p.groupScrollKey = nil
    syncChannelSessions(true)
    refreshChatHub()
  end)

  if WGA.ChatRegisterListener then
    WGA.ChatRegisterListener(function()
      if chatPanel and chatPanel:IsShown() then
        refreshChatHub()
      else
        refreshChatTabBadge()
      end
    end)
  end

  if not channelListenerBound and WGA.RegisterChannelListener then
    channelListenerBound = true
    WGA.RegisterChannelListener(function(entry)
      if not chatPanel or not chatPanel:IsShown() then return end
      if entry and entry.kind == "notice" then
        -- 频道列表变化：重新同步
        if C_Timer and C_Timer.After then
          C_Timer.After(0.2, function()
            if chatPanel and chatPanel:IsShown() then
              refreshChatHub()
            end
          end)
        else
          refreshChatHub()
        end
        return
      end
      -- 有新频道消息时刷新（若在监听中会经 ChatStore emit；未监听仅内存）
      if entry and entry.channel then
        local key = WGA.ChatChannelKey and WGA.ChatChannelKey(entry.channel)
        if key and key == activeKey then
          paintMessages(chatPanel)
          updateChannelToolbar(chatPanel)
        end
      end
    end)
  end

  chatPanel = p
  return p
end

--- 从外部打开并选中与某人的私聊（如活动密语后）
function WGA.OpenChatWith(peerName)
  if not peerName or peerName == "" then return end
  local key = WGA.ChatEnsureWhisperConv and WGA.ChatEnsureWhisperConv(peerName)
  if not key then
    key = string.lower((tostring(peerName):match("^([^%-]+)")) or tostring(peerName))
  end
  if WGA.SetMainTab then
    WGA.SetMainTab("chat")
  end
  if activeKey ~= key then clearChatSearch() end
  activeKey = key
  rememberActiveKey()
  if WGA.ChatMarkRead then WGA.ChatMarkRead(key) end
  if chatPanel then refreshChatHub() end
end
