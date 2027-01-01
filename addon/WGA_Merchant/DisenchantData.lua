--[[ 经典分解期望产出。数量是平均期望，用来估拍卖价。覆盖不到的装等返回空。 ]]

WGA = WGA or {}

-- 材料：尘、精华、碎片、水晶
local STRANGE_DUST, LESSER_MAGIC, GREATER_MAGIC = 10938, 10939, 10940
local SOUL_DUST, VISION_DUST, DREAM_DUST, ILLUSION_DUST = 11083, 11137, 11176, 16204
local LESSER_ASTRAL, GREATER_ASTRAL = 10998, 11082
local LESSER_MYSTIC, GREATER_MYSTIC = 11134, 11135
local LESSER_NETHER, GREATER_NETHER = 11174, 11175
local LESSER_ETERNAL, GREATER_ETERNAL = 16202, 16203
local SMALL_GLIMMER, LARGE_GLIMMER = 10978, 11084
local SMALL_GLOW, LARGE_GLOW = 11138, 11139
local SMALL_RADIANT, LARGE_RADIANT = 11177, 11178
local SMALL_BRILLIANT, LARGE_BRILLIANT = 14343, 14344
local NEXUS = 20725

local function mix(aId, aQty, bId, bQty)
  local out = { { aId, aQty } }
  if bId then out[#out + 1] = { bId, bQty } end
  return out
end

-- 绿色：装等上限 -> 期望材料
local GREEN = {
  { 15, mix(STRANGE_DUST, 1.5) },
  { 20, mix(STRANGE_DUST, 1.875, LESSER_MAGIC, 0.375) },
  { 25, mix(SOUL_DUST, 2.25) },
  { 30, mix(SOUL_DUST, 1.875, GREATER_MAGIC, 0.375) },
  { 35, mix(VISION_DUST, 2.25) },
  { 40, mix(VISION_DUST, 1.875, LESSER_ASTRAL, 0.375) },
  { 45, mix(DREAM_DUST, 2.25) },
  { 50, mix(DREAM_DUST, 1.875, LESSER_MYSTIC, 0.375) },
  { 55, mix(ILLUSION_DUST, 2.25) },
  { 60, mix(ILLUSION_DUST, 1.875, LESSER_NETHER, 0.375) },
}

-- 蓝色
local BLUE = {
  { 15, mix(LESSER_MAGIC, 1.5) },
  { 20, mix(GREATER_MAGIC, 1.5) },
  { 25, mix(LESSER_ASTRAL, 1.5) },
  { 30, mix(GREATER_ASTRAL, 1.125, SMALL_GLIMMER, 0.3) },
  { 35, mix(LESSER_MYSTIC, 1.5) },
  { 40, mix(GREATER_MYSTIC, 1.125, SMALL_GLOW, 0.3) },
  { 45, mix(LESSER_NETHER, 1.5) },
  { 50, mix(GREATER_NETHER, 1.125, SMALL_RADIANT, 0.3) },
  { 55, mix(LESSER_ETERNAL, 1.5) },
  { 60, mix(GREATER_ETERNAL, 1.125, SMALL_BRILLIANT, 0.3) },
}

-- 紫色
local EPIC = {
  { 25, mix(SMALL_GLIMMER, 1) },
  { 30, mix(LARGE_GLIMMER, 1) },
  { 35, mix(SMALL_GLOW, 1) },
  { 40, mix(LARGE_GLOW, 1) },
  { 45, mix(SMALL_RADIANT, 1) },
  { 50, mix(LARGE_RADIANT, 1) },
  { 55, mix(SMALL_BRILLIANT, 1) },
  { 60, mix(LARGE_BRILLIANT, 1, NEXUS, 0.15) },
}

local function pick(rows, ilvl)
  for i = 1, #rows do
    if ilvl <= rows[i][1] then return rows[i][2] end
  end
  return nil
end

--- quality 2/3/4，ilvl 物品等级。返回 { {itemId, qty}, ... } 或 nil
function WGA.DisenchantYield(quality, ilvl)
  quality = tonumber(quality)
  ilvl = tonumber(ilvl)
  if not quality or not ilvl or ilvl <= 0 then return nil end
  if quality == 2 then return pick(GREEN, ilvl) end
  if quality == 3 then return pick(BLUE, ilvl) end
  if quality == 4 then return pick(EPIC, ilvl) end
  return nil
end
