--[[ 角色页装备提升：地下城 / 拍卖行 ]]

WGA = WGA or {}

local Theme = WGA.Theme
local Widgets = WGA.Widgets
local panel
local mode = "dungeon"

local function qualityColor(q)
  if q == 4 then return "|cffa335ee" end
  return "|cff0070dd"
end

local function paint()
  if not panel then return end
  for _, line in ipairs(panel.lines or {}) do line:Hide() end
  panel.lines = panel.lines or {}
  local rows = {}
  if mode == "ah" then
    panel.hint:SetText("只列出当前能穿、有提升的装绑蓝紫装备。价格来自 Auctionator；没有报价写「无报价」。只给自己看。")
    for _, item in ipairs(WGA.UpgradeAHList and WGA.UpgradeAHList() or {}) do
      rows[#rows + 1] = {
        title = (item.link or item.name or "?"),
        sub = string.format("%s · 提升 %.0f · %s", tostring(item.slot or ""), tonumber(item.gain) or 0, tostring(item.price or "无报价")),
      }
    end
    if #rows == 0 then
      panel.empty:SetText("当前没有可列出的拍卖行提升。物品信息还在读取时，稍后再打开一次。")
    end
  else
    panel.hint:SetText("按地下城分组，可提升件数多的在前。客户端没有掉落百分比，所以不按概率排序。只显示蓝色和紫色。")
    for _, group in ipairs(WGA.UpgradeDungeonList and WGA.UpgradeDungeonList() or {}) do
      rows[#rows + 1] = { title = string.format("%s（%d）", tostring(group.name), group.count or 0), sub = "地下城", header = true }
      for _, item in ipairs(group.items or {}) do
        rows[#rows + 1] = {
          title = item.link or item.name or "?",
          sub = string.format("%s · 提升 %.0f", tostring(item.slot or ""), tonumber(item.gain) or 0),
        }
      end
    end
    if #rows == 0 then
      panel.empty:SetText("冒险指南里暂时没有可列出的地下城提升。若物品尚未载入，稍后再打开一次。")
    end
  end
  if #rows == 0 then panel.empty:Show() else panel.empty:Hide() end
  local listW = (panel.list.child and panel.list.child:GetWidth()) or 520
  for i, row in ipairs(rows) do
    local line = panel.lines[i]
    if not line then
      line = Widgets:Row(panel.list.child, listW, 36)
      panel.lines[i] = line
    end
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -((i - 1) * 40))
    line:SetWidth(listW)
    line.title:SetText(tostring(row.title or ""))
    line.sub:SetText(tostring(row.sub or ""))
    line:Show()
  end
  panel.list:SetContentHeight(math.max(40, #rows * 40))
  if panel.dungeonBtn then panel.dungeonBtn:SetSelected(mode == "dungeon") end
  if panel.ahBtn then panel.ahBtn:SetSelected(mode == "ah") end
end

function WGA.ShowUpgradePanel()
  local host = WGA.GetCharsDetailHost and WGA.GetCharsDetailHost()
  if not host then
    print("|cffff6666WGA|r 请先打开自己的角色页")
    return
  end
  if not panel then
    local p = Widgets:Panel(host)
    p:SetAllPoints(host)
    p:SetFrameLevel((host:GetFrameLevel() or 1) + 12)
    local back = Widgets:Button(p, "返回装备", 84, 22)
    back:SetPoint("TOPLEFT", 8, -8)
    back:SetScript("OnClick", function() WGA.HideUpgradePanel() end)
    p.dungeonBtn = Widgets:Button(p, "地下城", 72, 22)
    p.dungeonBtn:SetPoint("LEFT", back, "RIGHT", 8, 0)
    p.dungeonBtn:SetScript("OnClick", function()
      mode = "dungeon"
      paint()
    end)
    p.ahBtn = Widgets:Button(p, "拍卖行", 72, 22)
    p.ahBtn:SetPoint("LEFT", p.dungeonBtn, "RIGHT", 6, 0)
    p.ahBtn:SetScript("OnClick", function()
      mode = "ah"
      paint()
    end)
    p.hint = Widgets:Text(p, "small", "", "muted")
    p.hint:SetPoint("TOPLEFT", 8, -36)
    p.hint:SetPoint("TOPRIGHT", -8, -36)
    p.hint:SetJustifyH("LEFT")
    if p.hint.SetWordWrap then p.hint:SetWordWrap(true) end
    p.list = Widgets:ScrollArea(p, 520, 320)
    p.list:SetPoint("TOPLEFT", 8, -72)
    p.list:SetPoint("BOTTOMRIGHT", -8, 8)
    p.empty = Widgets:Text(p.list, "small", "", "muted")
    p.empty:SetPoint("TOPLEFT", 8, -8)
    p.empty:SetPoint("RIGHT", p.list, "RIGHT", -8, 0)
    p.empty:SetJustifyH("LEFT")
    if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end
    p.lines = {}
    panel = p
  end
  panel:Show()
  paint()
end

function WGA.HideUpgradePanel()
  if panel then panel:Hide() end
end

function WGA.RefreshUpgradePanel()
  if panel and panel:IsShown() then paint() end
end
