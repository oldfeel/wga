--[[ 聊天会话中心：左会话列表 + 右消息/输入（主界面「聊天」Tab）]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local chatPanel
local activeKey
local LEFT_W = 220
local PAINT_MSG_CAP = 80 -- 渲染窗口：200 条全量重建/重排会明显卡顿，只渲染最近 N 条
local channelListenerBound = false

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

local function refreshChatTabBadge()
  if WGA.RefreshChatTabBadge then
    WGA.RefreshChatTabBadge()
  end
end

local function syncChannelSessions()
  if WGA.ChatSyncJoinedChannels then
    WGA.ChatSyncJoinedChannels()
  end
end

local function activeConv()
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
        dir = "in",
        text = h.text,
        author = h.author or "?",
      }
    end
    return out
  end
  return store
end

local function updateChannelToolbar(p)
  if not p then return end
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
    local rightAnchor = nil
    if p.listenBtn and p.listenBtn:IsShown() then
      rightAnchor = p.listenBtn
    elseif p.leaveBtn and p.leaveBtn:IsShown() then
      rightAnchor = p.leaveBtn
    elseif p.joinBtn and p.joinBtn:IsShown() then
      rightAnchor = p.joinBtn
    end
    if rightAnchor then
      p.headTitle:SetPoint("TOPRIGHT", rightAnchor, "TOPLEFT", -8, 0)
    else
      p.headTitle:SetPoint("TOPRIGHT", -10, -8)
    end
  end
end

local function paintMessages(p)
  if not p or not p.msgList then return end
  p.msgLines = p.msgLines or {}
  local all = messagesForActive()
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
      if not activeKey then
        tip = "选择左侧会话，或收到密语 / 加入活动频道后出现在此"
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
  local isChannel = conv and conv.kind == "channel"
  local convName = conv and conv.name or ""
  -- 内容未变化（如别的会话来消息）时跳过整段重排，避免无谓的 SetText/GetStringHeight
  local last = all[#all]
  local sig = table.concat({
    activeKey or "",
    tostring(#all),
    tostring(conv and conv.rev or ""),
    tostring(last and last.t or 0),
    tostring(last and last.text or ""),
    tostring(listW),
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
      elseif m.dir == "out" then
        who = (UnitName and UnitName("player")) or "我"
      else
        who = (conv and conv.name) or "?"
      end
      local formatted = (WGA.FormatChatLine and WGA.FormatChatLine(who, m.text, m.class_file))
        or string.format("[%s]: %s", who, tostring(m.text or ""))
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
  if p.msgList.scroll and p.msgList.scroll.SetVerticalScroll then
    local max = p.msgList.scroll:GetVerticalScrollRange() or 0
    p.msgList.scroll:SetVerticalScroll(max)
  end
end

local function paintConvList(p)
  if not p or not p.convList then return end
  for _, line in ipairs(p.convLines or {}) do line:Hide() end
  p.convLines = p.convLines or {}
  local list = (WGA.ChatListConversations and WGA.ChatListConversations()) or {}
  local listW = (p.convList.child and p.convList.child:GetWidth()) or (LEFT_W - 16)
  if #list == 0 then
    if p.convEmpty then
      p.convEmpty:SetText("尚无会话\n密语或加入活动频道后会出现在此\n（活动详情 → 频道 → 加入）")
      p.convEmpty:Show()
    end
    p.convList:SetContentHeight(40)
    return
  end
  if p.convEmpty then p.convEmpty:Hide() end
  for i, c in ipairs(list) do
    local line = p.convLines[i]
    if not line then
      line = Widgets:Row(p.convList.child, listW, 48)
      line:SetScript("OnClick", function(self)
        if not self._key then return end
        activeKey = self._key
        if WGA.ChatMarkRead then WGA.ChatMarkRead(activeKey) end
        if chatPanel then
          local conv = WGA.ChatGetConv and WGA.ChatGetConv(activeKey)
          if chatPanel.headTitle then
            local title = (conv and conv.name) or activeKey
            if conv and conv.kind == "debug" then
              title = "调试日志"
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
      p.convLines[i] = line
    end
    line._key = c.key
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 52))
    line:SetWidth(listW)
    local title = tostring(c.name or c.key)
    if (tonumber(c.unread) or 0) > 0 then
      title = title .. " ·" .. tostring(c.unread)
    end
    if c.kind == "debug" then
      title = "调试日志"
    elseif c.kind == "channel" then
      title = "#" .. title
      if c.left then title = title .. " ·退" end
    end
    line.title:SetText(title)
    line.sub:SetText(c.preview ~= "" and c.preview or " ")
    if line.SetSelected then
      line:SetSelected(activeKey == c.key)
    end
    line:Show()
  end
  for i = #list + 1, #p.convLines do
    p.convLines[i]:Hide()
  end
  p.convList:SetContentHeight(math.max(40, #list * 52))
end

local function refreshChatHub()
  if not chatPanel or not chatPanel:IsShown() then
    refreshChatTabBadge()
    return
  end
  syncChannelSessions()
  paintConvList(chatPanel)
  if activeKey then
    local conv = WGA.ChatGetConv and WGA.ChatGetConv(activeKey)
    if chatPanel.headTitle then
      local title = (conv and conv.name) or activeKey
      if conv and conv.kind == "debug" then
        title = "调试日志"
      elseif conv and conv.kind == "channel" then
        title = "频道 · " .. title
      end
      chatPanel.headTitle:SetText(title)
    end
    if WGA.ChatMarkRead then WGA.ChatMarkRead(activeKey) end
  else
    if chatPanel.headTitle then chatPanel.headTitle:SetText("会话") end
  end
  updateChannelToolbar(chatPanel)
  paintMessages(chatPanel)
  refreshChatTabBadge()
end

function WGA.RefreshChatHub()
  refreshChatHub()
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

  p.headTitle = Widgets:Text(right, "heading", "会话", "text")
  p.headTitle:SetPoint("TOPLEFT", 10, -8)
  p.headTitle:SetPoint("TOPRIGHT", -10, -8)
  p.headTitle:SetJustifyH("LEFT")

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
  activeKey = key
  if WGA.ChatMarkRead then WGA.ChatMarkRead(key) end
  if chatPanel then refreshChatHub() end
end
