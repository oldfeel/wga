--[[ 聊天设置：频道净化、关键词、屏蔽名单 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets

local host
local pages = {}
local bar
local checks = {}
local channelChecks = {}
local keywordRows = {}
local muteRows = {}
local keywordBox
local muteBox
local hintText
local dedupLabel
local selectedKeyword
local keywordEmpty
local muteEmpty
local keywordList
local muteList
local keywordListHost
local muteListHost
local rowBin
local rulesText
local rulesHost
local dedupButtons = {}
local channelTitle
local masterOn = true
local levelTitle
local clearAutoBtn
local editLevel = "normal"
local ruleChecks = {}
local ruleBoxes = {}
local ruleLevelButtons = {}
local ruleHint
local saveRuleBtn
local resetRuleBtn

local function db()
  return WGA.ChatFilterDB and WGA.ChatFilterDB() or {}
end

local function showTab(id)
  if not pages[id] then id = "filter" end
  for key, page in pairs(pages) do
    if key == id then page:Show() else page:Hide() end
  end
  if bar then bar:SetSelected(id) end
end

local function setRowEnabled(row, on)
  if not row then return end
  row:SetAlpha(on and 1 or 0.45)
  if row.box then
    if on then row.box:Enable() else row.box:Disable() end
  end
  if row.label and Theme and Theme.ApplyText then
    Theme:ApplyText(row.label, on and "text" or "muted")
  end
end

local function setButtonEnabled(btn, on)
  if not btn then return end
  btn:SetAlpha(on and 1 or 0.45)
  if on then btn:Enable() else btn:Disable() end
  if btn.EnableMouse then btn:EnableMouse(on and true or false) end
end

local function paintChecks()
  local st = db()
  masterOn = st.enabled ~= false
  for key, row in pairs(checks) do
    local on = st[key]
    if on == nil then on = key ~= "mute_on" end
    row:SetChecked(on and true or false)
  end
  for name, row in pairs(channelChecks) do
    row:SetChecked(st.channels and st.channels[name] and true or false)
  end
  for key, row in pairs(checks) do
    if key ~= "enabled" then setRowEnabled(row, masterOn) end
  end
  for _, row in pairs(channelChecks) do
    setRowEnabled(row, masterOn)
  end
  local lv = WGA.ChatFilterLevel and WGA.ChatFilterLevel() or { id = "normal", label = "标准" }
  for i = 1, #dedupButtons do
    local btn = dedupButtons[i]
    setButtonEnabled(btn, masterOn)
    if btn.SetSelected then btn:SetSelected(btn.levelId == lv.id) end
  end
  if levelTitle then
    levelTitle:SetAlpha(masterOn and 1 or 0.45)
  end
  if dedupLabel then
    local tip = WGA.ChatFilterLevelTip and WGA.ChatFilterLevelTip(lv.id) or ""
    local one = tip:gsub("\n", "。")
    dedupLabel:SetText(one)
    dedupLabel:SetAlpha(masterOn and 1 or 0.45)
  end
  if channelTitle then
    channelTitle:SetAlpha(masterOn and 1 or 0.45)
  end
  if hintText then
    if WGA.ChatFilterOtherOn and WGA.ChatFilterOtherOn() then
      hintText:SetText("检测到艾泽拉斯净化器仍在加载。先关闭它并重载界面，WGA 才会接管频道过滤。关键词需要你自己添加，默认是空的。")
    else
      hintText:SetText("只过滤公共频道、说和喊。小队、团队、公会、私聊照常显示。关键词默认为空。读不到的聊天内容会直接放行。")
    end
  end
end

local function clearRows(rows)
  if not rowBin then
    rowBin = CreateFrame("Frame")
    rowBin:Hide()
  end
  for i = 1, #rows do
    rows[i]:Hide()
    rows[i]:SetParent(rowBin)
  end
  for i = #rows, 1, -1 do rows[i] = nil end
end

local function refreshKeywords()
  if not keywordList then return end
  clearRows(keywordRows)
  local list = db().keywords or {}
  if keywordEmpty then
    if #list == 0 then keywordEmpty:Show() else keywordEmpty:Hide() end
  end
  local y = -4
  for i = 1, #list do
    local word = list[i]
    local row = Widgets:Button(keywordList, word, 240, 26)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetScript("OnClick", function()
      selectedKeyword = word
      if WGA.RefreshChatFilterSettings then WGA.RefreshChatFilterSettings() end
    end)
    if row.SetSelected then row:SetSelected(selectedKeyword == word) end
    keywordRows[#keywordRows + 1] = row
    y = y - 30
  end
  if keywordListHost then
    keywordListHost:SetContentHeight(math.max(40, -y + 8))
  end
end

local function refreshMutes()
  if not muteList then return end
  clearRows(muteRows)
  local list = WGA.ChatFilterMuteNames and WGA.ChatFilterMuteNames() or {}
  if muteEmpty then
    if #list == 0 then muteEmpty:Show() else muteEmpty:Hide() end
  end
  local y = -4
  for i = 1, #list do
    local name = list[i]
    local kind = WGA.ChatFilterMuteKind and WGA.ChatFilterMuteKind(name)
    local label = name .. "  解除"
    if kind == "auto" then label = name .. "  自动  解除" end
    local row = Widgets:Button(muteList, label, 240, 26)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetScript("OnClick", function()
      if WGA.RemoveChatFilterMute then WGA.RemoveChatFilterMute(name) end
      if WGA.RefreshChatFilterSettings then WGA.RefreshChatFilterSettings() end
    end)
    muteRows[#muteRows + 1] = row
    y = y - 30
  end
  if muteListHost then
    muteListHost:SetContentHeight(math.max(40, -y + 8))
  end
end

local function onOff(v)
  if v == false then return "关" end
  return "开"
end

local function ruleBoxFocused()
  for _, box in pairs(ruleBoxes) do
    if box and box.HasFocus and box:HasFocus() then return true end
  end
  return false
end

local function paintRules()
  local lv = WGA.ChatFilterLevelConfig and WGA.ChatFilterLevelConfig(editLevel)
  if not lv then return end
  for i = 1, #ruleLevelButtons do
    local btn = ruleLevelButtons[i]
    if btn.SetSelected then btn:SetSelected(btn.levelId == lv.id) end
  end
  if ruleChecks.compact then ruleChecks.compact:SetChecked(lv.compact and true or false) end
  if ruleChecks.spam then ruleChecks.spam:SetChecked(lv.spam and true or false) end
  local nums = {
    dedup_sec = lv.dedup_sec,
    author_sec = lv.author_sec,
    spam_same = lv.spam_same,
    spam_window = lv.spam_window,
    spam_burst = lv.spam_burst,
    spam_burst_sec = lv.spam_burst_sec,
  }
  local editing = ruleBoxFocused()
  for key, box in pairs(ruleBoxes) do
    if box and not editing then
      box:SetText(tostring(nums[key] or 0))
    end
  end
  if ruleHint then
    ruleHint:SetText("正在编辑「" .. tostring(lv.label) .. "」。数字 0 表示关闭该项。")
  end
  if rulesText then
    local st = db()
    rulesText:SetText("当前使用档次：" .. tostring((WGA.ChatFilterLevel and WGA.ChatFilterLevel().label) or "标准")
      .. "。总开关 " .. onOff(st.enabled)
      .. "，去重 " .. onOff(st.dedup)
      .. "，关键词 " .. onOff(st.keywords_on)
      .. "，屏蔽 " .. onOff(st.mute_on)
      .. "。小队、团队、公会、私聊和自己的发言始终显示。")
  end
end

local applyingRules = false
local ruleSaveGen = 0

local function applyRuleEdits()
  if applyingRules or not WGA.SetChatFilterLevelField then return end
  applyingRules = true
  if ruleChecks.compact then
    WGA.SetChatFilterLevelField(editLevel, "compact", ruleChecks.compact:GetChecked() and true or false)
  end
  if ruleChecks.spam then
    WGA.SetChatFilterLevelField(editLevel, "spam", ruleChecks.spam:GetChecked() and true or false)
  end
  for key, box in pairs(ruleBoxes) do
    if box then WGA.SetChatFilterLevelField(editLevel, key, box:GetText()) end
  end
  paintChecks()
  paintRules()
  applyingRules = false
end

local function scheduleRuleSave(box)
  local gen = ruleSaveGen
  local function later()
    if gen ~= ruleSaveGen then return end
    if box and box.HasFocus and box:HasFocus() then return end
    if ruleBoxFocused() then return end
    applyRuleEdits()
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, later)
  else
    later()
  end
end

function WGA.RefreshChatFilterSettings()
  if not host then return end
  local st = db()
  if st.level then editLevel = editLevel or st.level end
  paintChecks()
  paintRules()
  refreshKeywords()
  refreshMutes()
end

local function addCheck(page, key, label, x, y)
  local row = Widgets:Check(page, label)
  row:SetPoint("TOPLEFT", x or 0, y)
  row:SetOnClick(function(self)
    if key ~= "enabled" and not masterOn then
      paintChecks()
      return
    end
    if WGA.SetChatFilterFlag then
      WGA.SetChatFilterFlag(key, self:GetChecked() and true or false)
    end
    paintChecks()
    paintRules()
  end)
  checks[key] = row
  return row
end

function WGA.MountChatFilterSettings(page)
  if host or not page or not Widgets then return end
  host = page

  local tabs = {
    { id = "filter", label = "净化" },
    { id = "rules", label = "规则" },
    { id = "keywords", label = "关键词" },
    { id = "mute", label = "屏蔽" },
  }
  bar = Widgets:TabBar(page, tabs)
  bar:SetPoint("TOPLEFT", 0, -88)
  bar:SetHeight(40)

  for i = 1, #tabs do
    local frame = CreateFrame("Frame", nil, page)
    frame:SetPoint("TOPLEFT", 0, -136)
    frame:SetPoint("BOTTOMRIGHT", 0, 0)
    frame:Hide()
    pages[tabs[i].id] = frame
  end

  local filterScroll = Widgets:ScrollArea(pages.filter, 400, 400)
  filterScroll:SetAllPoints(pages.filter)
  filterScroll:SetContentHeight(620)
  local filterPage = filterScroll.child

  hintText = Widgets:Text(filterPage, "small", "", "muted")
  hintText:SetPoint("TOPLEFT", 0, -4)
  hintText:SetPoint("TOPRIGHT", 0, -4)
  hintText:SetJustifyH("LEFT")
  if hintText.SetWordWrap then hintText:SetWordWrap(true) end

  addCheck(filterPage, "enabled", "启用频道净化", 0, -52)

  levelTitle = Widgets:Text(filterPage, "body", "过滤档次", "text")
  levelTitle:SetPoint("TOPLEFT", 0, -84)
  local levels = WGA.ChatFilterLevels and WGA.ChatFilterLevels() or {
    { id = "light", label = "轻度" },
    { id = "normal", label = "标准" },
    { id = "strict", label = "严格" },
  }
  local x = 0
  for i = 1, #levels do
    local item = levels[i]
    local btn = Widgets:Button(filterPage, item.label, 72, 26)
    btn.levelId = item.id
    btn:SetPoint("TOPLEFT", x, -110)
    btn:SetScript("OnClick", function()
      if not masterOn then return end
      if WGA.SetChatFilterLevel then WGA.SetChatFilterLevel(item.id) end
      editLevel = item.id
      paintChecks()
      paintRules()
    end)
    dedupButtons[#dedupButtons + 1] = btn
    x = x + 80
  end

  dedupLabel = Widgets:Text(filterPage, "small", "", "muted")
  dedupLabel:SetPoint("TOPLEFT", 0, -146)
  dedupLabel:SetPoint("TOPRIGHT", 0, -146)
  dedupLabel:SetJustifyH("LEFT")
  if dedupLabel.SetWordWrap then dedupLabel:SetWordWrap(true) end

  addCheck(filterPage, "dedup", "隐藏短时间内的重复发言", 0, -186)
  addCheck(filterPage, "keywords_on", "按关键词隐藏", 0, -216)
  addCheck(filterPage, "mute_on", "隐藏已屏蔽玩家的频道发言", 0, -246)
  addCheck(filterPage, "say", "同时过滤「说」", 0, -276)
  addCheck(filterPage, "yell", "同时过滤「喊」", 0, -306)

  channelTitle = Widgets:Text(filterPage, "small", "监控频道", "muted")
  channelTitle:SetPoint("TOPLEFT", 0, -344)
  local names = WGA.ChatFilterChannels and WGA.ChatFilterChannels() or {}
  for i = 1, #names do
    local name = names[i]
    local row = Widgets:Check(filterPage, name)
    row:SetPoint("TOPLEFT", 0, -364 - (i - 1) * 28)
    row:SetOnClick(function(self)
      if not masterOn then
        paintChecks()
        return
      end
      if WGA.SetChatFilterChannel then
        WGA.SetChatFilterChannel(name, self:GetChecked() and true or false)
      end
      paintChecks()
      paintRules()
    end)
    channelChecks[name] = row
  end

  rulesHost = Widgets:ScrollArea(pages.rules, 400, 400)
  rulesHost:SetAllPoints(pages.rules)
  rulesHost:SetContentHeight(420)
  local rulesPage = rulesHost.child

  ruleHint = Widgets:Text(rulesPage, "small", "", "muted")
  ruleHint:SetPoint("TOPLEFT", 4, -4)
  ruleHint:SetPoint("TOPRIGHT", -4, -4)
  ruleHint:SetJustifyH("LEFT")
  if ruleHint.SetWordWrap then ruleHint:SetWordWrap(true) end

  local ruleLevels = WGA.ChatFilterLevels and WGA.ChatFilterLevels() or {
    { id = "light", label = "轻度" },
    { id = "normal", label = "标准" },
    { id = "strict", label = "严格" },
  }
  local rx = 4
  for i = 1, #ruleLevels do
    local item = ruleLevels[i]
    local btn = Widgets:Button(rulesPage, item.label, 72, 26)
    btn.levelId = item.id
    btn:SetPoint("TOPLEFT", rx, -40)
    btn:SetScript("OnClick", function()
      for _, box in pairs(ruleBoxes) do
        if box and box.ClearFocus then box:ClearFocus() end
      end
      applyRuleEdits()
      editLevel = item.id
      paintRules()
    end)
    ruleLevelButtons[#ruleLevelButtons + 1] = btn
    rx = rx + 80
  end

  local function addRuleCheck(key, label, y)
    local row = Widgets:Check(rulesPage, label)
    row:SetPoint("TOPLEFT", 4, y)
    row:SetOnClick(function()
      applyRuleEdits()
    end)
    ruleChecks[key] = row
  end
  addRuleCheck("compact", "去掉标点后再比较", -78)
  addRuleCheck("spam", "判定刷屏广告并严格屏蔽", -108)

  local function addRuleBox(key, label, y)
    local lab = Widgets:Text(rulesPage, "small", label, "text")
    lab:SetPoint("TOPLEFT", 4, y)
    local box = Widgets:Input(rulesPage, 72, 22)
    box:SetPoint("TOPLEFT", 280, y + 4)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    if box._paper then
      box._paper:SetFrameLevel((rulesPage:GetFrameLevel() or 1) + 8)
    end
    box:SetFrameLevel((rulesPage:GetFrameLevel() or 1) + 9)
    if box.HookScript then
      box:HookScript("OnMouseDown", function(self)
        self:SetFocus()
      end)
    end
    box:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      applyRuleEdits()
    end)
    box:SetScript("OnEditFocusLost", function(self)
      scheduleRuleSave(self)
    end)
    ruleBoxes[key] = box
  end
  addRuleBox("dedup_sec", "同一范围重复窗口（秒）", -142)
  addRuleBox("author_sec", "同一人重复窗口（秒，0 为关）", -174)
  addRuleBox("spam_same", "同一句广告重复次数（0 为关）", -206)
  addRuleBox("spam_window", "同一句广告判定窗口（秒，0 为关）", -238)
  addRuleBox("spam_burst", "连发条数（0 为关）", -270)
  addRuleBox("spam_burst_sec", "连发判定窗口（秒，0 为关）", -302)

  saveRuleBtn = Widgets:Button(rulesPage, "保存本档", 88, 26)
  saveRuleBtn:SetPoint("TOPLEFT", 4, -340)
  saveRuleBtn:SetScript("OnClick", function()
    for _, box in pairs(ruleBoxes) do
      if box and box.ClearFocus then box:ClearFocus() end
    end
    applyRuleEdits()
  end)
  resetRuleBtn = Widgets:Button(rulesPage, "恢复本档默认", 120, 26)
  resetRuleBtn:SetPoint("LEFT", saveRuleBtn, "RIGHT", 8, 0)
  resetRuleBtn:SetScript("OnClick", function()
    ruleSaveGen = ruleSaveGen + 1
    for _, box in pairs(ruleBoxes) do
      if box and box.ClearFocus then box:ClearFocus() end
    end
    if WGA.ResetChatFilterLevel then WGA.ResetChatFilterLevel(editLevel) end
    paintChecks()
    paintRules()
  end)

  rulesText = Widgets:Text(rulesPage, "small", "", "muted")
  rulesText:SetPoint("TOPLEFT", 4, -378)
  rulesText:SetPoint("TOPRIGHT", -4, -378)
  rulesText:SetJustifyH("LEFT")
  if rulesText.SetWordWrap then rulesText:SetWordWrap(true) end

  local kwPage = pages.keywords
  local kwHint = Widgets:Text(kwPage, "small", "输入要隐藏的词，回车添加。点选一个词后可删除。列表默认为空。", "muted")
  kwHint:SetPoint("TOPLEFT", 0, -4)
  kwHint:SetPoint("TOPRIGHT", 0, -4)
  kwHint:SetJustifyH("LEFT")
  if kwHint.SetWordWrap then kwHint:SetWordWrap(true) end
  keywordBox = Widgets:Input(kwPage, 240, 24)
  keywordBox:SetPoint("TOPLEFT", 0, -36)
  keywordBox:SetScript("OnEnterPressed", function(self)
    if WGA.AddChatFilterKeyword then WGA.AddChatFilterKeyword(self:GetText()) end
    self:SetText("")
    self:ClearFocus()
    selectedKeyword = nil
    WGA.RefreshChatFilterSettings()
  end)
  local addBtn = Widgets:Button(kwPage, "添加", 64, 26)
  addBtn:SetPoint("LEFT", keywordBox._paper or keywordBox, "RIGHT", 8, 0)
  addBtn:SetScript("OnClick", function()
    if keywordBox and WGA.AddChatFilterKeyword then
      WGA.AddChatFilterKeyword(keywordBox:GetText())
      keywordBox:SetText("")
    end
    selectedKeyword = nil
    WGA.RefreshChatFilterSettings()
  end)
  local delBtn = Widgets:Button(kwPage, "删除所选", 88, 26)
  delBtn:SetPoint("LEFT", addBtn, "RIGHT", 8, 0)
  delBtn:SetScript("OnClick", function()
    if selectedKeyword and WGA.RemoveChatFilterKeyword then
      WGA.RemoveChatFilterKeyword(selectedKeyword)
    end
    selectedKeyword = nil
    WGA.RefreshChatFilterSettings()
  end)
  local clearBtn = Widgets:Button(kwPage, "清空", 64, 26)
  clearBtn:SetPoint("LEFT", delBtn, "RIGHT", 8, 0)
  clearBtn:SetScript("OnClick", function()
    if WGA.ClearChatFilterKeywords then WGA.ClearChatFilterKeywords() end
    selectedKeyword = nil
    WGA.RefreshChatFilterSettings()
  end)
  keywordListHost = Widgets:ScrollArea(kwPage, 400, 240)
  keywordListHost:SetPoint("TOPLEFT", 0, -72)
  keywordListHost:SetPoint("BOTTOMRIGHT", 0, 0)
  keywordList = keywordListHost.child
  keywordEmpty = Widgets:Text(keywordList, "body", "还没有关键词", "muted")
  keywordEmpty:SetPoint("TOPLEFT", 0, -6)

  local mutePage = pages.mute
  local muteHint = Widgets:Text(mutePage, "small", "屏蔽后，此人在公共频道、说、喊里的发言会被隐藏。标准和严格档会把刷屏广告玩家自动加入名单，名字后面标着自动。也可以在玩家名字上右键切换。", "muted")
  muteHint:SetPoint("TOPLEFT", 0, -4)
  muteHint:SetPoint("TOPRIGHT", 0, -4)
  muteHint:SetJustifyH("LEFT")
  if muteHint.SetWordWrap then muteHint:SetWordWrap(true) end
  muteBox = Widgets:Input(mutePage, 240, 24)
  muteBox:SetPoint("TOPLEFT", 0, -36)
  muteBox:SetScript("OnEnterPressed", function(self)
    if WGA.AddChatFilterMute then WGA.AddChatFilterMute(self:GetText()) end
    self:SetText("")
    self:ClearFocus()
    WGA.RefreshChatFilterSettings()
  end)
  local muteAdd = Widgets:Button(mutePage, "屏蔽", 64, 26)
  muteAdd:SetPoint("LEFT", muteBox._paper or muteBox, "RIGHT", 8, 0)
  muteAdd:SetScript("OnClick", function()
    if muteBox and WGA.AddChatFilterMute then
      WGA.AddChatFilterMute(muteBox:GetText())
      muteBox:SetText("")
    end
    WGA.RefreshChatFilterSettings()
  end)
  clearAutoBtn = Widgets:Button(mutePage, "清除自动屏蔽", 120, 26)
  clearAutoBtn:SetPoint("TOPLEFT", 0, -68)
  clearAutoBtn:SetScript("OnClick", function()
    if WGA.ClearChatFilterAutoMute then WGA.ClearChatFilterAutoMute() end
    WGA.RefreshChatFilterSettings()
  end)
  muteListHost = Widgets:ScrollArea(mutePage, 400, 240)
  muteListHost:SetPoint("TOPLEFT", 0, -104)
  muteListHost:SetPoint("BOTTOMRIGHT", 0, 0)
  muteList = muteListHost.child
  muteEmpty = Widgets:Text(muteList, "body", "还没有屏蔽的玩家", "muted")
  muteEmpty:SetPoint("TOPLEFT", 0, -6)

  bar:OnChange(showTab)
  showTab("filter")
  local st = db()
  if st.level then editLevel = st.level end
  WGA.RefreshChatFilterSettings()
end
