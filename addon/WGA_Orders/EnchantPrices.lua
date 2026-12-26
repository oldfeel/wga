--[[ 附魔材料价格：Auctionator 优先，降级客户端拍卖行扫价；缓存 30 分钟
     查询全程异步（事件 + 定时器），不会阻塞界面；副本/战斗/未开拍卖行会明确失败]]

WGA = WGA or {}

local PRICE_TTL = 30 * 60
local SCAN_TIMEOUT = 5

local scan = {
  active = false, queue = {}, index = 0, results = {},
  onProgress = nil, onDone = nil, waiting = false, failed = 0,
}
local scanFrame

local function now()
  if WGA.NowEpoch then return WGA.NowEpoch() end
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and tonumber(t) then return tonumber(t) end
  end
  return 0
end

local function clock()
  if type(debugprofilestop) == "function" then
    local ok, t = pcall(debugprofilestop)
    if ok and tonumber(t) then return tonumber(t) end
  end
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and tonumber(t) then return tonumber(t) end
  end
  return 0
end

local function priceStore()
  local db = WGA.EnchantGetDB and WGA.EnchantGetDB()
  if not db then return nil end
  if type(db.prices) ~= "table" then db.prices = {} end
  return db.prices
end

local function toPrice(v)
  if type(v) == "table" then
    v = v.price or v.buyout or v.unitPrice or v.minBuyout or v.value
  end
  v = tonumber(v)
  if v and v > 0 then return v end
  return nil
end

--- 把铜币格式化成 金/银/铜（省略 0 段）
function WGA.EnchantFormatMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then return "—" end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  if g > 0 then
    if s > 0 then return string.format("%d金%d银", g, s) end
    return string.format("%d金", g)
  end
  if s > 0 then
    if c > 0 then return string.format("%d银%d铜", s, c) end
    return string.format("%d银", s)
  end
  return string.format("%d铜", c)
end

--- 带金币/银币/铜币图标的金额（FontString / Tooltip 通用）
--- 只显示非零单位；单位图标使用客户端 Interface\MoneyFrame 资源
function WGA.EnchantFormatMoneyIcon(copper, size)
  copper = math.floor(tonumber(copper) or 0)
  size = tonumber(size) or 14
  local function coin(value, unit)
    return string.format("%d|TInterface\\MoneyFrame\\UI-%sIcon:%d:%d:0:0|t", value, unit, size, size)
  end
  if copper <= 0 then return coin(0, "Copper") end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local out = {}
  if g > 0 then out[#out + 1] = coin(g, "Gold") end
  if s > 0 then out[#out + 1] = coin(s, "Silver") end
  if c > 0 or #out == 0 then out[#out + 1] = coin(c, "Copper") end
  return table.concat(out, " ")
end

function WGA.EnchantPriceSourceLabel(source)
  if source == "auctionator" then return "Auctionator 缓存价" end
  if source == "replicate" then return "拍卖行缓存价" end
  if source == "scan" then return "当前拍卖行扫价" end
  return "未知"
end

--- 缺价原因文案：绑定材料不可能上拍卖行，与「拍卖行没货」区分开
WGA.ENCHANT_NO_PRICE_TEXT = {
  bound = "材料绑定 · 不可交易",
  noquote = "材料无报价",
}

--- 材料是否绑定 / 不可交易（生成器按客户端 ItemSparse.Bonding 写入 EnchantData.bound_mats）
function WGA.EnchantMatBound(itemId)
  local data = WGA.ENCHANT_DATA
  local map = type(data) == "table" and data.bound_mats or nil
  return type(map) == "table" and map[tonumber(itemId) or 0] == true
end

--- 缺价原因：bound = 绑定/不可交易；noquote = 可交易但拍卖行没货
function WGA.EnchantNoPriceReason(itemId)
  if WGA.EnchantMatBound(itemId) then return "bound" end
  return "noquote"
end

-- ---------------------------------------------------------------- Auctionator
-- 实测版本：Auctionator 359（支持 Forever，toc Interface 16001）
-- 公开 API：Auctionator.API.v1.GetAuctionPriceByItemID(callerID, itemID)
--           Auctionator.API.v1.GetAuctionPriceByItemLink(callerID, itemLink)
--   第一个参数必须是插件的 callerID（字符串），返回铜币，找不到返回 nil。
-- 内部兜底：Auctionator.Database:GetPrice(dbKey)，dbKey = "物品ID" 或 "gr:物品ID:后缀"，
--   价格字段为条目里的 m（最近一次最低价，铜币）。
-- SavedVariables 兜底：AUCTIONATOR_PRICE_DATABASE[realm]["物品ID"].m。

local AUCTIONATOR_CALLER = "WGA"

local function auctionatorAPI()
  local A = _G.Auctionator
  if type(A) ~= "table" then return nil end
  local api = type(A.API) == "table" and A.API.v1 or nil
  if type(api) ~= "table" then return nil end
  return api
end

local function auctionatorCall(api, fnName, arg)
  local fn = type(api) == "table" and api[fnName] or nil
  if type(fn) ~= "function" then return nil end
  local ok, res = pcall(fn, AUCTIONATOR_CALLER, arg)
  if not ok then return nil end
  return toPrice(res)
end

--- Auctionator 使用的 realm 键：<服务器> <阵营>（Forever 走 Source_LegacyAH）
--- 优先用 Auctionator 自己的 State.CurrentRealm，再拼 GetRealmName + UnitFactionGroup
local function auctionatorRealmKeys()
  local keys, seen = {}, {}
  local function add(value)
    if type(value) == "string" and value ~= "" and not seen[value] then
      seen[value] = true
      keys[#keys + 1] = value
    end
  end
  local A = _G.Auctionator
  add(A and A.State and A.State.CurrentRealm)
  local ok, realm = pcall(GetRealmName)
  if ok and type(realm) == "string" then
    add(realm)
    local ok2, faction = pcall(UnitFactionGroup, "player")
    if ok2 and type(faction) == "string" then add(realm .. " " .. faction) end
  end
  return keys
end

--- Auctionator 有时会把 Database 延迟到 PLAYER_LOGIN 才建立；缺失时主动初始化一次
local function auctionatorEnsureDatabase()
  local A = _G.Auctionator
  if type(A) ~= "table" then return nil end
  if type(A.Database) == "table" then return A.Database end
  local vars = A.Variables
  if type(vars) == "table" and type(vars.InitializeDatabase) == "function" then
    pcall(vars.InitializeDatabase)
  end
  return type(A.Database) == "table" and A.Database or nil
end

--- 缓存已解码的 realm 价格表（serialized 分片只解一次）
local savedPriceCache = setmetatable({}, { __mode = "k" })

local function auctionatorLib()
  if type(LibStub) ~= "function" then return nil end
  local ok, lib = pcall(LibStub, "LibCBOR-1.0", true)
  if ok and type(lib) == "table" and type(lib.Deserialize) == "function" then return lib end
  return nil
end

local function decodeCborBlob(blob)
  if type(blob) ~= "string" or blob == "" then return nil end
  -- Forever 新版 Auctionator 用 C_EncodingUtil；旧版走 LibCBOR
  if C_EncodingUtil and C_EncodingUtil.DeserializeCBOR then
    local ok, data = pcall(C_EncodingUtil.DeserializeCBOR, blob)
    if ok and type(data) == "table" then return data end
  end
  local lib = auctionatorLib()
  if lib then
    local ok, data = pcall(lib.Deserialize, lib, blob)
    if ok and type(data) == "table" then return data end
  end
  return nil
end

local function decodeSavedRealm(realmTable)
  local cached = savedPriceCache[realmTable]
  if cached then return cached end
  local out = {}
  local any = false
  for _, part in ipairs(realmTable) do
    if type(part) == "string" then
      local data = decodeCborBlob(part)
      if type(data) == "table" then
        any = true
        for k, v in pairs(data) do out[k] = v end
      end
    elseif type(part) == "table" then
      any = true
      for k, v in pairs(part) do out[k] = v end
    end
  end
  if not any then return nil end
  savedPriceCache[realmTable] = out
  return out
end

--- Auctionator.Database:GetPrice("物品ID")；同时尝试直读 db 表
local function auctionatorDatabasePrice(itemId)
  local db = auctionatorEnsureDatabase()
  if type(db) ~= "table" then return nil end
  local key = tostring(itemId)
  local getter = db.GetPrice
  if type(getter) == "function" then
    local ok, res = pcall(getter, db, key)
    if ok then
      local price = toPrice(res)
      if price then return price end
    end
  end
  local raw = type(db.db) == "table" and db.db[key] or nil
  if type(raw) == "table" then
    local price = toPrice(raw.m) or toPrice(raw)
    if price then return price end
  end
  return nil
end

--- 直接读 AUCTIONATOR_PRICE_DATABASE（API 不可用时兜底）
local function auctionatorSavedPrice(itemId)
  local saved = _G.AUCTIONATOR_PRICE_DATABASE
  if type(saved) ~= "table" then return nil end
  local key = tostring(itemId)
  local candidates, seen = {}, {}
  local function add(db)
    if type(db) == "table" and not seen[db] then
      seen[db] = true
      candidates[#candidates + 1] = db
    end
  end
  for _, realmKey in ipairs(auctionatorRealmKeys()) do add(saved[realmKey]) end
  for _, value in pairs(saved) do
    if type(value) == "table" and type(value[key]) == "table" then add(value) end
  end
  for _, db in ipairs(candidates) do
    local entry = db[key]
    if type(entry) == "table" then
      local price = toPrice(entry.m) or toPrice(entry)
      if price then return price end
    elseif entry ~= nil then
      local price = toPrice(entry)
      if price then return price end
    end
    -- 未反序列化的 realm：用 Auctionator 自带的 LibCBOR 解出后查一次
    if db.serialized then
      local decoded = decodeSavedRealm(db)
      local item = decoded and decoded[key] or nil
      if type(item) == "table" then
        local price = toPrice(item.m) or toPrice(item)
        if price then return price end
      end
    end
  end
  return nil
end

local function auctionatorPrice(itemId)
  local id = tonumber(itemId)
  if not id then return nil end
  auctionatorEnsureDatabase()
  local api = auctionatorAPI()
  if api then
    local price = auctionatorCall(api, "GetAuctionPriceByItemID", id)
    if price then return price end
    price = auctionatorCall(api, "GetAuctionPriceByItemLink", "item:" .. tostring(id))
    if price then return price end
  end
  local price = auctionatorDatabasePrice(id)
  if price then return price end
  local ok, saved = pcall(auctionatorSavedPrice, id)
  if ok then return saved end
  return nil
end

local function auctionatorItemIdFromKey(key)
  if type(key) == "number" then return key end
  if type(key) ~= "string" then return nil end
  local id = tonumber(key)
  if id then return id end
  -- Forever / Classic：gr:物品ID:词缀；Retail 偶发 g:物品ID:装等
  id = tonumber(key:match("^gr?:(%d+)"))
  if id then return id end
  return tonumber(key:match("^(%d+)"))
end

local function auctionatorCollectFromTable(db, seen)
  if type(db) ~= "table" or type(seen) ~= "table" then return end
  if db.serialized then
    local decoded = decodeSavedRealm(db)
    if decoded then auctionatorCollectFromTable(decoded, seen) end
    return
  end
  for key, entry in pairs(db) do
    local id = auctionatorItemIdFromKey(key)
    if id then
      local price = nil
      if type(entry) == "table" then
        price = toPrice(entry.m) or toPrice(entry)
      else
        price = toPrice(entry)
      end
      if price and price > 0 then
        local prev = seen[id]
        if not prev or price < prev then seen[id] = price end
      end
    end
  end
end

--- Auctionator 扫描记录里带报价的物品：{ { id, price }, ... }
--- 价格为铜币最低买断；同一物品多词缀取更低价。未装 Auctionator / 未扫描返回空表。
function WGA.EnchantAuctionatorPricedItems()
  local seen = {}
  local live = auctionatorEnsureDatabase()
  if type(live) == "table" then
    if type(live.db) == "table" then
      auctionatorCollectFromTable(live.db, seen)
    else
      -- 少数版本把条目直接挂在 Database 上
      auctionatorCollectFromTable(live, seen)
    end
  end
  local saved = _G.AUCTIONATOR_PRICE_DATABASE
  if type(saved) == "table" then
    local visited = {}
    local function visit(db)
      if type(db) ~= "table" or visited[db] then return end
      visited[db] = true
      auctionatorCollectFromTable(db, seen)
    end
    for _, realmKey in ipairs(auctionatorRealmKeys()) do
      visit(saved[realmKey])
    end
    -- 本服键对不上 / 仅部分 realm 有货时，把其它 realm 也并进来
    for key, db in pairs(saved) do
      if key ~= "__dbversion" then visit(db) end
    end
  end
  local out = {}
  for id, price in pairs(seen) do
    out[#out + 1] = { id = id, price = price }
  end
  return out
end

--- 缓存是否仍在有效期内；时间源回退到 GetTime 时重启会归零，age<0 视为过期
local function priceFresh(entry)
  if type(entry) ~= "table" or not tonumber(entry.unit) then return false end
  local age = now() - (tonumber(entry.at) or 0)
  return age >= 0 and age < PRICE_TTL
end

--- @return number|nil unit, string source, number|nil at
function WGA.EnchantGetPrice(itemId, force)
  local id = tonumber(itemId)
  if not id then return nil, "unknown", nil end
  local store = priceStore()
  local entry = store and store[id] or nil
  if not force and priceFresh(entry) then
    return tonumber(entry.unit), tostring(entry.source or "unknown"), tonumber(entry.at)
  end
  local okCall, p = pcall(auctionatorPrice, id)
  if not okCall then p = nil end
  if p then
    if store then store[id] = { unit = p, source = "auctionator", at = now() } end
    return p, "auctionator", now()
  end
  -- 客户端拍卖行缓存（Auctionator 扫描后由客户端复制的数据）
  local replicated = type(WGA.EnchantReplicatePrice) == "function" and WGA.EnchantReplicatePrice(id) or nil
  if replicated then
    if store then store[id] = { unit = replicated, source = "replicate", at = now() } end
    return replicated, "replicate", now()
  end
  if type(WGA.EnchantStartReplicateScan) == "function" then
    pcall(WGA.EnchantStartReplicateScan)
  end
  if not force and priceFresh(entry) then
    return tonumber(entry.unit), tostring(entry.source or "unknown"), tonumber(entry.at)
  end
  return nil, "unknown", nil
end

--- 历史价的数据年龄（天）：Auctionator 记录该物品最后一次被扫描到的天数
--- 来源：Auctionator.API.v1.GetAuctionAgeByItemID → Database:GetPriceAge（超过 21 天返回 nil）
function WGA.EnchantPriceAge(itemId)
  local id = tonumber(itemId)
  if not id then return nil end
  local api = auctionatorAPI()
  if api and type(api.GetAuctionAgeByItemID) == "function" then
    local ok, days = pcall(api.GetAuctionAgeByItemID, AUCTIONATOR_CALLER, id)
    if ok and tonumber(days) then return tonumber(days) end
  end
  local db = auctionatorEnsureDatabase()
  if type(db) == "table" and type(db.GetPriceAge) == "function" then
    local ok, days = pcall(db.GetPriceAge, db, tostring(id))
    if ok and tonumber(days) then return tonumber(days) end
  end
  return nil
end

local function describe(v)
  if v == nil then return "nil" end
  local t = type(v)
  if t == "number" or t == "string" or t == "boolean" then return tostring(v) end
  if t == "table" then
    if v.m ~= nil then return "table(m=" .. tostring(v.m) .. ")" end
    return "table"
  end
  return t
end

local PRICE_LOG_MAX = 40

local function priceLogAppend(kind, lines, itemId)
  WGADB = WGADB or {}
  if type(WGADB.debug) ~= "table" then WGADB.debug = {} end
  local log = WGADB.debug.price_log
  if type(log) ~= "table" then
    log = {}
    WGADB.debug.price_log = log
  end
  log[#log + 1] = { at = now(), kind = kind, item = itemId, lines = lines }
  while #log > PRICE_LOG_MAX do table.remove(log, 1) end
end

--- /wga enchant price <物品ID>：逐层打印 Auctionator 取价路径，并写入存档
function WGA.EnchantPriceDebug(itemId)
  local id = tonumber(itemId)
  if not id then
    print("|cffff6666WGA|r 用法：/wga enchant price <物品ID> 或 /wga enchant price dump")
    return
  end
  local out = {}
  local function emit(text)
    out[#out + 1] = text
    print(text)
  end
  local A = _G.Auctionator
  emit(string.format("|cff33ff99WGA|r 价格调试：物品 %d", id))
  emit("  Auctionator 全局：" .. tostring(type(A))
    .. "，版本：" .. tostring(A and A.State and A.State.CurrentVersion))
  emit("  CurrentRealm：" .. tostring(A and A.State and A.State.CurrentRealm))
  local okRealm, realmName = pcall(GetRealmName)
  local okFaction, faction = pcall(UnitFactionGroup, "player")
  emit(string.format("  GetRealmName：%s，阵营：%s，候选 realm：%s",
    tostring(okRealm and realmName), tostring(okFaction and faction),
    table.concat(auctionatorRealmKeys(), " | ")))

  local api = auctionatorAPI()
  emit("  API.v1：" .. tostring(type(api)))
  if type(api) == "table" then
    local fn = api.GetAuctionPriceByItemID
    if type(fn) == "function" then
      local ok, res = pcall(fn, AUCTIONATOR_CALLER, id)
      emit(string.format("  [1] GetAuctionPriceByItemID：ok=%s，结果=%s%s",
        tostring(ok), describe(res), ok and "" or ("，错误=" .. tostring(res))))
    else
      emit("  [1] GetAuctionPriceByItemID：接口不存在")
    end
    local linkFn = api.GetAuctionPriceByItemLink
    if type(linkFn) == "function" then
      local ok, res = pcall(linkFn, AUCTIONATOR_CALLER, "item:" .. tostring(id))
      emit(string.format("  [2] GetAuctionPriceByItemLink：ok=%s，结果=%s%s",
        tostring(ok), describe(res), ok and "" or ("，错误=" .. tostring(res))))
    else
      emit("  [2] GetAuctionPriceByItemLink：接口不存在")
    end
  end

  local rawDb = type(A) == "table" and A.Database or nil
  emit("  Auctionator.Database（初始化前）：" .. tostring(type(rawDb)))
  local db = auctionatorEnsureDatabase()
  emit("  Auctionator.Database（初始化后）：" .. tostring(type(db))
    .. "，内部 db：" .. tostring(db and type(db.db))
    .. "，GetPrice：" .. tostring(db and type(db.GetPrice)))
  if type(db) == "table" then
    if type(db.GetPrice) == "function" then
      local ok, res = pcall(db.GetPrice, db, tostring(id))
      emit(string.format("  [3] Database:GetPrice(\"%d\")：ok=%s，结果=%s%s",
        id, tostring(ok), describe(res), ok and "" or ("，错误=" .. tostring(res))))
    end
    if type(db.db) == "table" then
      emit("  [4] Database.db[\"" .. id .. "\"]：" .. describe(db.db[tostring(id)]))
    end
  end

  local saved = _G.AUCTIONATOR_PRICE_DATABASE
  emit("  AUCTIONATOR_PRICE_DATABASE：" .. tostring(type(saved)))
  if type(saved) == "table" then
    for _, realmKey in ipairs(auctionatorRealmKeys()) do
      local entry = saved[realmKey]
      local itemEntry = type(entry) == "table" and entry[tostring(id)] or nil
      emit(string.format("  [5] Saved[\"%s\"]：%s，serialized=%s，[\"%d\"]：%s",
        realmKey, tostring(type(entry)), tostring(type(entry) == "table" and entry.serialized),
        id, describe(itemEntry)))
      if type(entry) == "table" and entry.serialized then
        local decoded = decodeSavedRealm(entry)
        local item = decoded and decoded[tostring(id)] or nil
        emit("      解码后：" .. describe(item) .. "，LibCBOR=" .. tostring(auctionatorLib() ~= nil))
      end
    end
  end

  local ah = _G.C_AuctionHouse
  emit("  C_AuctionHouse：" .. tostring(type(ah))
    .. "，GetNumReplicateItems：" .. tostring(ah and type(ah.GetNumReplicateItems))
    .. "，GetReplicateItemInfo：" .. tostring(ah and type(ah.GetReplicateItemInfo)))
  if type(ah) == "table" and type(ah.GetNumReplicateItems) == "function" then
    local okN, n = pcall(ah.GetNumReplicateItems)
    emit("  [5.1] 客户端复制数据条数：" .. tostring(okN and n or ("错误=" .. tostring(n))))
  end
  emit("  [5.2] 内存缓存价：" .. tostring(WGA.EnchantReplicatePrice(id)))

  local okFinal, unit, source = pcall(WGA.EnchantGetPrice, id, true)
  emit(string.format("  [6] WGA.EnchantGetPrice：ok=%s，结果=%s，来源=%s",
    tostring(okFinal), tostring(unit), tostring(source)))
  priceLogAppend("lookup", out, id)
  return unit, source
end

--- /wga enchant price dump：把当前价格缓存与各层状态写入存档
function WGA.EnchantPriceDump()
  local out = {}
  local function emit(text)
    out[#out + 1] = text
    print(text)
  end
  emit("|cff33ff99WGA|r 价格状态 dump")
  local A = _G.Auctionator
  emit("  Auctionator：" .. tostring(type(A))
    .. "，版本=" .. tostring(A and A.State and A.State.CurrentVersion)
    .. "，CurrentRealm=" .. tostring(A and A.State and A.State.CurrentRealm))
  local okRealm, realmName = pcall(GetRealmName)
  emit("  GetRealmName=" .. tostring(okRealm and realmName)
    .. "，候选 realm=" .. table.concat(auctionatorRealmKeys(), " | "))

  local ah = _G.C_AuctionHouse
  if type(ah) == "table" and type(ah.GetNumReplicateItems) == "function" then
    local okN, n = pcall(ah.GetNumReplicateItems)
    emit("  客户端复制数据条数=" .. tostring(okN and n or ("错误=" .. tostring(n))))
  else
    emit("  客户端复制数据接口：不可用")
  end
  local scanState = WGA.EnchantReplicateState and WGA.EnchantReplicateState() or nil
  emit("  后台扫描：active=" .. tostring(scanState and scanState.active)
    .. "，index=" .. tostring(scanState and scanState.index)
    .. "/" .. tostring(scanState and scanState.total))

  local store = priceStore() or {}
  local ids = {}
  for id in pairs(store) do ids[#ids + 1] = tonumber(id) or id end
  table.sort(ids, function(a, b) return tostring(a) < tostring(b) end)
  emit("  价格缓存条数=" .. #ids)
  local limit = math.min(#ids, 100)
  for i = 1, limit do
    local e = store[ids[i]] or {}
    emit(string.format("   [%s] unit=%s source=%s at=%s",
      tostring(ids[i]), tostring(e.unit), tostring(e.source), tostring(e.at)))
  end
  if #ids > limit then emit("   ……其余 " .. (#ids - limit) .. " 条省略") end
  priceLogAppend("dump", out)
  return out
end

--- Auctionator 购物清单：v1.CreateShoppingList(callerID, listName, searchStrings)
--- 参考 DungeonsForeverProf 的做法：条目用 ConvertToSearchString 生成搜索串
local function auctionatorShoppingApi()
  local A = _G.Auctionator
  if type(A) ~= "table" or A.EasyAuctionCompat ~= nil then return nil end
  local api = type(A.API) == "table" and A.API.v1 or nil
  if type(api) ~= "table" or type(api.CreateShoppingList) ~= "function" then return nil end
  return api
end

local function itemDisplayName(itemId)
  local id = tonumber(itemId)
  if not id then return nil end
  if C_Item and C_Item.GetItemNameByID then
    local ok, name = pcall(C_Item.GetItemNameByID, id)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  if type(GetItemInfo) == "function" then
    local ok, name = pcall(GetItemInfo, id)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  return nil
end

--- 打开 Auctionator「购物」tab，并按订单材料（含数量）发起搜索（临时清单，不写入用户保存的清单）
--- 参考本机 Auctionator Source/API/v1/MultiSearch.lua：
---   MultiSearchAdvanced 先点 AuctionatorTabs_Shopping，再建临时清单（tempShoppingList）并搜索
--- entries = { { id = 物品ID, count = 数量 }, ... }
function WGA.EnchantAuctionatorShopMaterials(entries)
  local api = auctionatorShoppingApi()
  if not api then return false, "nosupport" end
  local terms = {}
  for _, entry in ipairs(entries or {}) do
    local id = tonumber(entry.id or entry[1])
    local count = tonumber(entry.count or entry[2]) or 1
    local name = id and itemDisplayName(id) or nil
    if name and count > 0 then
      terms[#terms + 1] = { searchString = name, isExact = true, quantity = count }
    end
  end
  if #terms == 0 then return false, "empty" end

  if type(api.MultiSearchAdvanced) == "function" then
    local ok, err = pcall(api.MultiSearchAdvanced, AUCTIONATOR_CALLER, terms)
    if ok then return true, "search" end
    return false, "error", err
  end

  -- 旧版 Auctionator 没有临时清单 API：只切到购物页，绝不写入用户永久清单
  local tab = _G.AuctionatorTabs_Shopping
  if tab and type(tab.Click) == "function" then pcall(tab.Click, tab) end
  return false, "notemp"
end

function WGA.EnchantAuctionatorShoppingAvailable()
  return auctionatorShoppingApi() ~= nil
end

--- 把材料加入 Auctionator 购物清单（与 DungeonsForeverProf 相同接口）
function WGA.EnchantAddToAuctionatorShoppingList(listName, itemIds)
  local api = auctionatorShoppingApi()
  if not api then return false, "nosupport" end
  local strings = {}
  for _, itemId in ipairs(itemIds or {}) do
    local name = itemDisplayName(itemId)
    if name then
      local search
      if type(api.ConvertToSearchString) == "function" then
        local ok, s = pcall(api.ConvertToSearchString, AUCTIONATOR_CALLER, { searchString = name, isExact = true })
        if ok and type(s) == "string" and s ~= "" then search = s end
      end
      strings[#strings + 1] = search or ("\"" .. name .. "\"")
    end
  end
  if #strings == 0 then return false, "empty" end
  local ok = pcall(api.CreateShoppingList, AUCTIONATOR_CALLER, listName, strings)
  if not ok then return false, "error" end
  return true
end

-- ---------------------------------------------------------------- 客户端拍卖行缓存
-- 与 DungeonsForeverProf 相同：读 C_AuctionHouse.GetNumReplicateItems /
-- GetReplicateItemInfo，单位价 = buyout / count；分帧扫描，只放内存，不写存档。

local replicate = {
  active = false, index = 1, total = 0, best = {},
  lastTry = 0, timer = nil,
}
local priceReadyHandler

function WGA.EnchantPriceSetReadyHandler(fn)
  priceReadyHandler = fn
end

local function replicateFinish()
  replicate.active = false
  replicate.timer = nil
  if type(priceReadyHandler) == "function" then
    pcall(priceReadyHandler)
  end
end

local replicateStep

local function replicateSchedule()
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    replicate.timer = C_Timer.After(0, replicateStep)
    return true
  end
  return false
end

replicateStep = function()
  replicate.timer = nil
  local ah = _G.C_AuctionHouse
  local getInfo = type(ah) == "table" and ah.GetReplicateItemInfo or nil
  if not replicate.active or type(getInfo) ~= "function" then
    replicateFinish()
    return
  end
  local started = type(debugprofilestop) == "function" and debugprofilestop() or 0
  local processed = 0
  while replicate.index <= replicate.total do
    local idx = replicate.index
    local ok, _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(getInfo, idx)
    if ok then
      itemID = tonumber(itemID)
      if not itemID and type(ah.GetReplicateItemLink) == "function" then
        local okL, link = pcall(ah.GetReplicateItemLink, idx)
        if okL and type(link) == "string" then
          itemID = tonumber(link:match("item:(%d+)"))
        end
      end
      count = tonumber(count)
      buyout = tonumber(buyout)
      if itemID and itemID > 0 and count and count > 0 and buyout and buyout > 0 then
        local unit = buyout / count
        local best = replicate.best[itemID]
        if not best or unit < best then replicate.best[itemID] = unit end
      end
    end
    replicate.index = idx + 1
    processed = processed + 1
    if processed >= 400 then break end
    if started > 0 and (debugprofilestop() - started) > 6 then break end
  end
  if replicate.index > replicate.total then
    replicateFinish()
    return
  end
  replicateSchedule()
end

--- 启动客户端拍卖行缓存扫描；返回 false, 原因（nosupport/noahdata/recent）
function WGA.EnchantStartReplicateScan(force)
  if replicate.active then return true end
  local nowT = now()
  if not force and (nowT - replicate.lastTry) < 300 then return false, "recent" end
  replicate.lastTry = nowT
  local ah = _G.C_AuctionHouse
  local getNum = type(ah) == "table" and ah.GetNumReplicateItems or nil
  if type(getNum) ~= "function" then return false, "nosupport" end
  local ok, total = pcall(getNum)
  total = ok and tonumber(total) or 0
  if total <= 0 then return false, "noahdata" end
  replicate.active = true
  replicate.index = 1
  replicate.total = total
  replicate.best = {}
  if not replicateSchedule() then
    replicate.active = false
    return false, "nosupport"
  end
  return true
end

--- 已扫到的客户端拍卖行缓存价（内存，单位铜币）
function WGA.EnchantReplicatePrice(itemId)
  local id = tonumber(itemId)
  return id and replicate.best[id] or nil
end

--- 后台扫描状态（供 dump 使用）
function WGA.EnchantReplicateState()
  return { active = replicate.active, index = replicate.index, total = replicate.total }
end

-- ---------------------------------------------------------------- 客户端扫价

local scanOnListUpdate
local scanAdvance

local function scanPageBest()
  if type(GetNumAuctionItems) ~= "function" or type(GetAuctionItemInfo) ~= "function" then return nil end
  local best
  local num = 0
  local r = { pcall(GetNumAuctionItems, "list") }
  if r[1] then num = tonumber(r[2]) or 0 end
  local target = scan.currentName
  for i = 1, num do
    local info = { pcall(GetAuctionItemInfo, "list", i) }
    if info[1] and type(info[2]) == "string" then
      if string.lower(info[2]) == target then
        local count = tonumber(info[4]) or 1
        local buyout = tonumber(info[11]) or 0
        if buyout > 0 then
          local unit = math.ceil(buyout / math.max(1, count))
          if not best or unit < best then best = unit end
        end
      end
    end
  end
  return best
end

local function scanBlockReason()
  if type(QueryAuctionItems) ~= "function" or type(GetNumAuctionItems) ~= "function"
    or type(GetAuctionItemInfo) ~= "function" then
    return "nosupport"
  end
  if InCombatLockdown and InCombatLockdown() then return "combat" end
  if type(IsInInstance) == "function" then
    local ok, inside = pcall(IsInInstance)
    if ok and inside then return "instance" end
  end
  if type(CanSendAuctionQuery) == "function" then
    local ok, can = pcall(CanSendAuctionQuery)
    if ok and can == false then return "ah_closed" end
  end
  return nil
end

local function scanTick()
  if scan.active and scan.waiting and clock() > (scan.deadline or 0) then
    scan.waiting = false
    scan.failed = scan.failed + 1
    scanAdvance(0.05)
  end
end

local function ensureScanFrame()
  if scanFrame or type(CreateFrame) ~= "function" then return end
  scanFrame = CreateFrame("Frame")
  if scanFrame.RegisterEvent then
    pcall(scanFrame.RegisterEvent, scanFrame, "AUCTION_ITEM_LIST_UPDATE")
  end
  scanFrame:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_ITEM_LIST_UPDATE" then scanOnListUpdate() end
  end)
end

function WGA.EnchantIsPriceScanning()
  return scan.active == true
end

scanAdvance = function(delay)
  ensureScanFrame()
  if not scan.active then return end
  local function nextStep()
    if not scan.active then return end
    scan.index = scan.index + 1
    local id = scan.queue[scan.index]
    if not id then
      scan.active = false
      scan.waiting = false
      local cb = scan.onDone
      local results = scan.results
      local failed = scan.failed
      scan.onDone = nil
      scan.onProgress = nil
      if scanFrame and scanFrame.SetScript then scanFrame:SetScript("OnUpdate", nil) end
      if cb then pcall(cb, results, "done", failed) end
      return
    end
    local name = WGA.EnchantItemName and WGA.EnchantItemName(id) or nil
    if not name or name == "" then
      scan.failed = scan.failed + 1
      scanAdvance(0)
      return
    end
    if scan.onProgress then pcall(scan.onProgress, scan.index, #scan.queue, name) end
    scan.current = id
    scan.currentName = string.lower(name)
    scan.best = nil
    local ok = pcall(QueryAuctionItems, name, 0, 0, 0, false)
    if not ok then
      scan.failed = scan.failed + 1
      scanAdvance(0.05)
      return
    end
    scan.waiting = true
    scan.deadline = clock() + SCAN_TIMEOUT
  end
  if delay and delay > 0 and C_Timer and C_Timer.After then
    C_Timer.After(delay, nextStep)
  else
    nextStep()
  end
end

scanOnListUpdate = function()
  if not scan.active or not scan.waiting then return end
  scan.waiting = false
  local best = scanPageBest()
  if best and scan.current then
    local store = priceStore()
    if store then store[scan.current] = { unit = best, source = "scan", at = now() } end
    scan.results[scan.current] = best
  else
    scan.failed = scan.failed + 1
  end
  scanAdvance(0.2)
end

--- 刷新价格：先试 Auctionator，再按队列异步扫拍卖行
--- @return boolean started, string|nil reason
function WGA.EnchantRefreshPrices(itemIds, onProgress, onDone)
  if scan.active then return false, "busy" end
  local ids, seen = {}, {}
  for _, v in ipairs(itemIds or {}) do
    local id = tonumber(v)
    if id and not seen[id] then
      seen[id] = true
      ids[#ids + 1] = id
    end
  end
  if #ids == 0 then return false, "empty" end

  local results, missing = {}, {}
  for _, id in ipairs(ids) do
    local p = auctionatorPrice(id)
    if p then
      local store = priceStore()
      if store then store[id] = { unit = p, source = "auctionator", at = now() } end
      results[id] = p
    else
      missing[#missing + 1] = id
    end
  end
  if #missing == 0 then
    if onDone then pcall(onDone, results, "auctionator", 0) end
    return true
  end

  local reason = scanBlockReason()
  if reason then
    if onDone then pcall(onDone, results, reason, 0) end
    return false, reason
  end

  scan.active = true
  scan.queue = missing
  scan.index = 0
  scan.results = results
  scan.failed = 0
  scan.waiting = false
  scan.onProgress = onProgress
  scan.onDone = onDone
  ensureScanFrame()
  if scanFrame and scanFrame.SetScript then scanFrame:SetScript("OnUpdate", scanTick) end
  scanAdvance(0)
  return true
end

-- ---------------------------------------------------------------- 价格文本

--- 逐行材料价格：{ text, known }，合计（铜），未知种数，材料种数，订单数
function WGA.EnchantMaterialPriceLines()
  local list, orders = WGA.EnchantMaterialSummary()
  local lines = {}
  local total, unknown = 0, 0
  for _, row in ipairs(list) do
    local name = (WGA.EnchantItemName and WGA.EnchantItemName(row.id)) or ("物品 #" .. tostring(row.id))
    local unit, source = WGA.EnchantGetPrice(row.id)
    if unit then
      local sub = unit * row.count
      total = total + sub
      lines[#lines + 1] = {
        known = true,
        text = string.format("%s ×%d · 单价 %s · 小计 %s · %s",
          name, row.count, WGA.EnchantFormatMoney(unit), WGA.EnchantFormatMoney(sub),
          WGA.EnchantPriceSourceLabel(source)),
        display = string.format("%s ×%d · 单价 %s · 小计 %s · %s",
          name, row.count, WGA.EnchantFormatMoneyIcon(unit), WGA.EnchantFormatMoneyIcon(sub),
          WGA.EnchantPriceSourceLabel(source)),
      }
    else
      unknown = unknown + 1
      local reason = WGA.EnchantNoPriceReason(row.id)
      local reasonText = (WGA.ENCHANT_NO_PRICE_TEXT or {})[reason] or "材料无报价"
      lines[#lines + 1] = {
        known = false,
        reason = reason,
        text = string.format("%s ×%d · 单价未知（%s）", name, row.count, reasonText),
      }
    end
  end
  return lines, total, unknown, #list, orders
end
