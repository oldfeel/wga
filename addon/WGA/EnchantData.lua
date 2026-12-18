--[[ 附魔静态数据（自动生成，勿手改）
  来源：wago.tools DB2 导出 · build 1.60.1.71542（wowf = 《魔兽世界：无限》Forever 客户端）
  生成：2026-12-18 · 生成器：scripts/gen-enchant-data.mjs
  规模：146 条附魔 / 179 条附魔配方（技能线 333 = 附魔）· 26 条物品强化

  字段：
    byId[id].slots            可附部位（协议部位码）
    byId[id].recipes[slot].spell  附魔配方法术 ID：名称与图标运行时用 C_Spell.GetSpellInfo 取
    byId[id].recipes[slot].w      仅双手武器配方为 "2H"（该附魔只能作用于双手武器）
    byId[id].recipes[slot].mats   材料 { {物品ID, 数量}, ... }（按物品 ID 升序；nil = 无数据）
    byId[id].recipes[slot].skill  所需技能 { 值, 值 }（配方物品 RequiredSkillRank；缺失时回退平凡下限，上限 300）
    byId[id].stats            属性加成 { 代码 = 数值 }：STR/AGI/INT/STA/SPI/AP/SP/HEAL/CRIT/HIT/HASTE/DEF/DODGE/PARRY/BLOCK/ARMOR/RESIST
    bySlot[slot]              该部位可附的附魔 ID 数组（升序）
    items[id]                 物品强化（护甲片/马刺/瞄准镜等永久效果）：slots 部位、spell 使用法术、ench 附魔 ID、mats 材料、skill 所需技能、stats 属性
    items[id].manual           true = 生成器内手工补录（其余均由客户端配方数据推导）
    itemBySlot[slot]          该部位可用的物品强化 ID 数组（升序）
    bound_mats[id]            true = 材料绑定/不可交易（ItemSparse.Bonding ≠ 0，拍卖行必然无货）
]]

WGA = WGA or {}
WGA.ENCHANT_DATA = {
  build = "1.60.1.71542",
  generated = "2026-12-18",
  schema = 1,
  skill_line = 333,
  byId = {
    [24] = {
      slots = { "CHEST" }, stats = { INT = 2 },
      recipes = {
        CHEST = { spell = 7443, mats = { { 10938, 1 } }, skill = { 20, 20 } },
      },
    },
    [41] = {
      slots = { "CHEST", "WRIST" }, stats = { STA = 2 },
      recipes = {
        CHEST = { spell = 7420, mats = { { 10940, 1 } }, skill = { 70, 70 } },
        WRIST = { spell = 7418, mats = { { 247786, 1 } }, skill = { 20, 20 } },
      },
    },
    [44] = {
      slots = { "CHEST" },
      recipes = {
        CHEST = { spell = 7426, mats = { { 10938, 1 } }, skill = { 90, 90 } },
      },
    },
    [63] = {
      slots = { "CHEST" },
      recipes = {
        CHEST = { spell = 13538, mats = { { 10940, 1 }, { 10998, 1 }, { 11084, 1 } }, skill = { 165, 165 } },
      },
    },
    [65] = {
      slots = { "BACK" }, stats = { RESIST = 2 },
      recipes = {
        BACK = { spell = 7454, mats = { { 10938, 1 }, { 10940, 1 } }, skill = { 95, 95 } },
      },
    },
    [66] = {
      slots = { "WRIST", "FEET", "OFFHAND" }, stats = { STA = 3 },
      recipes = {
        WRIST = { spell = 7457, mats = { { 10940, 2 } }, skill = { 100, 100 } },
        FEET = { spell = 7863, mats = { { 10940, 4 } }, skill = { 125, 125 } },
        OFFHAND = { spell = 13378, mats = { { 10940, 1 }, { 10998, 1 } }, skill = { 130, 130 } },
      },
    },
    [241] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 13503, mats = { { 11083, 1 }, { 11084, 1 } }, skill = { 165, 165 } },
        OFFHAND = { spell = 13503, mats = { { 11083, 1 }, { 11084, 1 } }, skill = { 165, 165 } },
      },
    },
    [242] = {
      slots = { "CHEST" }, stats = { STA = 3 },
      recipes = {
        CHEST = { spell = 7748, mats = { { 10938, 1 }, { 10940, 1 } }, skill = { 105, 105 } },
      },
    },
    [243] = {
      slots = { "WRIST" }, stats = { SPI = 3 },
      recipes = {
        WRIST = { spell = 7766, mats = { { 10938, 1 } }, skill = { 60, 60 } },
      },
    },
    [246] = {
      slots = { "CHEST", "WRIST" }, stats = { INT = 3 },
      recipes = {
        CHEST = { spell = 7776, mats = { { 10938, 2 } }, skill = { 80, 80 } },
        WRIST = { spell = 1248458, mats = { { 10938, 1 } }, skill = { 70, 70 } },
      },
    },
    [247] = {
      slots = { "BACK", "WRIST", "FEET" }, stats = { AGI = 3 },
      recipes = {
        BACK = { spell = 13419, mats = { { 10998, 1 } }, skill = { 110, 110 } },
        WRIST = { spell = 7779, mats = { { 10938, 2 }, { 10940, 1 } }, skill = { 115, 115 } },
        FEET = { spell = 7867, mats = { { 10940, 3 }, { 10998, 1 } }, skill = { 125, 125 } },
      },
    },
    [248] = {
      slots = { "WRIST" }, stats = { STR = 3 },
      recipes = {
        WRIST = { spell = 7782, mats = { { 10940, 3 } }, skill = { 80, 80 } },
      },
    },
    [249] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 7786, mats = { { 10939, 1 }, { 10940, 2 } }, skill = { 90, 90 } },
        OFFHAND = { spell = 7786, mats = { { 10939, 1 }, { 10940, 2 } }, skill = { 90, 90 } },
      },
    },
    [250] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 7788, mats = { { 10938, 1 }, { 10940, 1 }, { 10978, 1 } }, skill = { 120, 120 } },
        OFFHAND = { spell = 7788, mats = { { 10938, 1 }, { 10940, 1 }, { 10978, 1 } }, skill = { 120, 120 } },
      },
    },
    [254] = {
      slots = { "CHEST", "WRIST", "FEET" }, stats = { STA = 4 },
      recipes = {
        CHEST = { spell = 7857, mats = { { 10940, 2 }, { 10998, 1 } }, skill = { 145, 145 } },
        WRIST = { spell = 13501, mats = { { 11083, 1 } }, skill = { 155, 155 } },
        FEET = { spell = 13644, mats = { { 11083, 2 } }, skill = { 190, 190 } },
      },
    },
    [255] = {
      slots = { "OFFHAND" }, stats = { SPI = 3 },
      recipes = {
        OFFHAND = { spell = 13485, mats = { { 10940, 2 }, { 10998, 1 } }, skill = { 155, 155 } },
      },
    },
    [256] = {
      slots = { "BACK" }, stats = { RESIST = 10 },
      recipes = {
        BACK = { spell = 7861, mats = { { 6371, 1 }, { 10998, 1 } }, skill = { 150, 150 } },
      },
    },
    [723] = {
      slots = { "MAINHAND" }, stats = { INT = 5 },
      recipes = {
        MAINHAND = { spell = 7793, w = "2H", mats = { { 10938, 4 } }, skill = { 100, 100 } },
      },
    },
    [744] = {
      slots = { "BACK" }, stats = { ARMOR = 20 },
      recipes = {
        BACK = { spell = 13421, mats = { { 10940, 3 }, { 10978, 1 } }, skill = { 140, 140 } },
      },
    },
    [783] = {
      slots = { "BACK" }, stats = { ARMOR = 10 },
      recipes = {
        BACK = { spell = 7771, mats = { { 10940, 2 } }, skill = { 90, 90 } },
      },
    },
    [803] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 13898, mats = { { 7078, 1 }, { 11177, 2 } }, skill = { 265, 265 } },
        OFFHAND = { spell = 13898, mats = { { 7078, 1 }, { 11177, 2 } }, skill = { 265, 265 } },
      },
    },
    [804] = {
      slots = { "BACK" }, stats = { RESIST = 10 },
      recipes = {
        BACK = { spell = 13522, mats = { { 6048, 1 }, { 10998, 1 } }, skill = { 135, 135 } },
      },
    },
    [805] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 13943, mats = { { 11175, 1 }, { 11178, 1 } }, skill = { 265, 265 } },
        OFFHAND = { spell = 13943, mats = { { 11175, 1 }, { 11178, 1 } }, skill = { 265, 265 } },
      },
    },
    [823] = {
      slots = { "WRIST" }, stats = { STR = 4 },
      recipes = {
        WRIST = { spell = 13536, mats = { { 11083, 1 } }, skill = { 140, 140 } },
      },
    },
    [843] = {
      slots = { "CHEST" }, stats = { INT = 4 },
      recipes = {
        CHEST = { spell = 13607, mats = { { 11082, 1 } }, skill = { 170, 170 } },
      },
    },
    [844] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 13612, mats = { { 2772, 1 }, { 11083, 1 } }, skill = { 145, 145 } },
      },
    },
    [845] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 13617, mats = { { 3356, 1 }, { 11083, 1 } }, skill = { 145, 145 } },
      },
    },
    [846] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 13620, mats = { { 6370, 1 }, { 11083, 1 } }, skill = { 145, 145 } },
      },
    },
    [847] = {
      slots = { "CHEST" }, stats = { STR = 1, AGI = 1, INT = 1, STA = 1, SPI = 1 },
      recipes = {
        CHEST = { spell = 13626, mats = { { 10998, 1 }, { 11083, 1 }, { 11084, 1 } }, skill = { 175, 175 } },
      },
    },
    [848] = {
      slots = { "BACK", "OFFHAND" }, stats = { ARMOR = 30 },
      recipes = {
        BACK = { spell = 13635, mats = { { 11083, 1 }, { 11138, 1 } }, skill = { 175, 175 } },
        OFFHAND = { spell = 13464, mats = { { 10940, 1 }, { 10978, 1 } }, skill = { 115, 115 } },
      },
    },
    [849] = {
      slots = { "BACK" }, stats = { AGI = 3 },
      recipes = {
        BACK = { spell = 13882, mats = { { 11174, 1 } }, skill = { 225, 225 } },
      },
    },
    [850] = {
      slots = { "CHEST" }, stats = { STA = 6 },
      recipes = {
        CHEST = { spell = 13640, mats = { { 11083, 2 } }, skill = { 180, 180 } },
      },
    },
    [851] = {
      slots = { "WRIST", "FEET", "MAINHAND", "OFFHAND" }, stats = { SPI = 5 },
      recipes = {
        WRIST = { spell = 13642, mats = { { 11134, 1 } }, skill = { 185, 185 } },
        FEET = { spell = 20024, mats = { { 16202, 1 }, { 16203, 2 } }, skill = { 275, 275 } },
        MAINHAND = { spell = 13380, w = "2H", mats = { { 10940, 3 }, { 10998, 1 } }, skill = { 110, 110 } },
        OFFHAND = { spell = 13659, mats = { { 11134, 1 }, { 11137, 1 } }, skill = { 200, 200 } },
      },
    },
    [852] = {
      slots = { "WRIST", "FEET", "OFFHAND" }, stats = { STA = 5 },
      recipes = {
        WRIST = { spell = 13648, mats = { { 11083, 3 } }, skill = { 190, 190 } },
        FEET = { spell = 13836, mats = { { 11137, 2 } }, skill = { 235, 235 } },
        OFFHAND = { spell = 13631, mats = { { 11134, 1 } }, skill = { 175, 175 } },
      },
    },
    [853] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 13653, mats = { { 5637, 1 }, { 11138, 1 } }, skill = { 175, 175 } },
        OFFHAND = { spell = 13653, mats = { { 5637, 1 }, { 11138, 1 } }, skill = { 175, 175 } },
      },
    },
    [854] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 13655, mats = { { 7067, 1 }, { 11138, 1 } }, skill = { 175, 175 } },
        OFFHAND = { spell = 13655, mats = { { 7067, 1 }, { 11138, 1 } }, skill = { 175, 175 } },
      },
    },
    [856] = {
      slots = { "NECK", "WRIST" }, stats = { STR = 5 },
      recipes = {
        NECK = { spell = 1249019, mats = { { 11175, 4 }, { 11176, 10 }, { 11178, 2 }, { 249410, 4 }, { 249425, 4 } }, skill = { 210, 210 } },
        WRIST = { spell = 13661, mats = { { 11137, 1 } }, skill = { 200, 200 } },
      },
    },
    [857] = {
      slots = { "CHEST" }, stats = { INT = 6 },
      recipes = {
        CHEST = { spell = 13663, mats = { { 11134, 1 } }, skill = { 205, 205 } },
      },
    },
    [863] = {
      slots = { "OFFHAND" }, stats = { BLOCK = 2 },
      recipes = {
        OFFHAND = { spell = 13689, mats = { { 11135, 1 }, { 11137, 1 }, { 11139, 1 } }, skill = { 195, 195 } },
      },
    },
    [865] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 13698, mats = { { 7392, 1 }, { 11137, 1 } }, skill = { 200, 200 } },
      },
    },
    [866] = {
      slots = { "CHEST" }, stats = { STR = 2, AGI = 2, INT = 2, STA = 2, SPI = 2 },
      recipes = {
        CHEST = { spell = 13700, mats = { { 11135, 1 }, { 11137, 1 }, { 11139, 1 } }, skill = { 220, 220 } },
      },
    },
    [884] = {
      slots = { "BACK" }, stats = { ARMOR = 60 },
      recipes = {
        BACK = { spell = 13746, mats = { { 11137, 1 } }, skill = { 225, 225 } },
      },
    },
    [903] = {
      slots = { "BACK" }, stats = { RESIST = 3 },
      recipes = {
        BACK = { spell = 13794, mats = { { 11174, 1 } }, skill = { 225, 225 } },
      },
    },
    [904] = {
      slots = { "NECK", "WRIST", "FEET" }, stats = { AGI = 5 },
      recipes = {
        NECK = { spell = 1249059, mats = { { 11175, 2 }, { 11176, 6 }, { 11178, 2 }, { 249410, 4 }, { 249430, 2 } }, skill = { 210, 210 } },
        WRIST = { spell = 1248497, mats = { { 11137, 1 } }, skill = { 190, 190 } },
        FEET = { spell = 13935, mats = { { 11175, 1 } }, skill = { 255, 255 } },
      },
    },
    [905] = {
      slots = { "WRIST" }, stats = { INT = 5 },
      recipes = {
        WRIST = { spell = 13822, mats = { { 11174, 1 } }, skill = { 230, 230 } },
      },
    },
    [906] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 13841, mats = { { 6037, 1 }, { 11137, 2 } }, skill = { 215, 215 } },
      },
    },
    [907] = {
      slots = { "WRIST", "OFFHAND" }, stats = { SPI = 7 },
      recipes = {
        WRIST = { spell = 13846, mats = { { 11137, 1 }, { 11174, 1 } }, skill = { 220, 220 } },
        OFFHAND = { spell = 13905, mats = { { 11174, 2 }, { 11176, 1 } }, skill = { 250, 250 } },
      },
    },
    [908] = {
      slots = { "CHEST" }, stats = { STA = 8 },
      recipes = {
        CHEST = { spell = 13858, mats = { { 11137, 3 } }, skill = { 240, 240 } },
      },
    },
    [909] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 13868, mats = { { 8838, 1 }, { 11137, 2 } }, skill = { 225, 225 } },
      },
    },
    [910] = {
      slots = { "BACK" },
      recipes = {
        BACK = { spell = 25083, mats = { { 13468, 2 }, { 14344, 8 }, { 20725, 3 } }, skill = { 300, 300 } },
      },
    },
    [911] = {
      slots = { "FEET" },
      recipes = {
        FEET = { spell = 13890, mats = { { 7909, 1 }, { 11174, 1 }, { 11177, 1 } }, skill = { 245, 245 } },
      },
    },
    [912] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 13915, mats = { { 9224, 1 }, { 11176, 1 }, { 11177, 1 } }, skill = { 230, 230 } },
        OFFHAND = { spell = 13915, mats = { { 9224, 1 }, { 11176, 1 }, { 11177, 1 } }, skill = { 230, 230 } },
      },
    },
    [913] = {
      slots = { "CHEST" }, stats = { INT = 8 },
      recipes = {
        CHEST = { spell = 13917, mats = { { 11175, 1 } }, skill = { 250, 250 } },
      },
    },
    [923] = {
      slots = { "WRIST" }, stats = { DEF = 7 },
      recipes = {
        WRIST = { spell = 13931, mats = { { 11174, 2 }, { 11176, 1 } }, skill = { 235, 235 } },
      },
    },
    [924] = {
      slots = { "WRIST" }, stats = { DEF = 3 },
      recipes = {
        WRIST = { spell = 7428, mats = { { 10938, 1 } }, skill = { 80, 80 } },
      },
    },
    [925] = {
      slots = { "NECK", "WRIST" }, stats = { DEF = 5 },
      recipes = {
        NECK = { spell = 1249060, mats = { { 11175, 8 }, { 11176, 2 }, { 11178, 2 }, { 249409, 2 }, { 249430, 2 } }, skill = { 210, 210 } },
        WRIST = { spell = 13646, mats = { { 11083, 1 }, { 11134, 1 } }, skill = { 170, 170 } },
      },
    },
    [926] = {
      slots = { "OFFHAND" }, stats = { RESIST = 8 },
      recipes = {
        OFFHAND = { spell = 13933, mats = { { 3829, 1 }, { 11178, 1 } }, skill = { 235, 235 } },
      },
    },
    [927] = {
      slots = { "WRIST", "HANDS" }, stats = { STR = 7 },
      recipes = {
        WRIST = { spell = 13939, mats = { { 11174, 2 }, { 11176, 1 } }, skill = { 260, 260 } },
        HANDS = { spell = 13887, mats = { { 11137, 2 }, { 11174, 1 } }, skill = { 245, 245 } },
      },
    },
    [928] = {
      slots = { "CHEST" }, stats = { STR = 3, AGI = 3, INT = 3, STA = 3, SPI = 3 },
      recipes = {
        CHEST = { spell = 13941, mats = { { 11175, 1 }, { 11176, 1 }, { 11178, 1 } }, skill = { 265, 265 } },
      },
    },
    [929] = {
      slots = { "WRIST", "FEET", "OFFHAND" }, stats = { STA = 7 },
      recipes = {
        WRIST = { spell = 13945, mats = { { 11176, 3 } }, skill = { 245, 245 } },
        FEET = { spell = 20020, mats = { { 11176, 6 } }, skill = { 260, 260 } },
        OFFHAND = { spell = 13817, mats = { { 11137, 2 } }, skill = { 210, 210 } },
      },
    },
    [930] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 13947, mats = { { 11176, 2 }, { 11178, 1 } }, skill = { 250, 250 } },
      },
    },
    [931] = {
      slots = { "HANDS" }, stats = { HASTE = 1 },
      recipes = {
        HANDS = { spell = 13948, mats = { { 8153, 1 }, { 11178, 1 } }, skill = { 270, 270 } },
      },
    },
    [943] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 13693, mats = { { 11135, 1 }, { 11139, 1 } }, skill = { 215, 215 } },
        OFFHAND = { spell = 13693, mats = { { 11135, 1 }, { 11139, 1 } }, skill = { 215, 215 } },
      },
    },
    [963] = {
      slots = { "MAINHAND" },
      recipes = {
        MAINHAND = { spell = 13937, w = "2H", mats = { { 11176, 1 }, { 11178, 1 } }, skill = { 260, 260 } },
      },
    },
    [1883] = {
      slots = { "WRIST" }, stats = { INT = 7 },
      recipes = {
        WRIST = { spell = 20008, mats = { { 16202, 2 } }, skill = { 255, 255 } },
      },
    },
    [1884] = {
      slots = { "WRIST" }, stats = { SPI = 9 },
      recipes = {
        WRIST = { spell = 20009, mats = { { 11176, 7 }, { 16202, 2 } }, skill = { 270, 270 } },
      },
    },
    [1885] = {
      slots = { "WRIST" }, stats = { STR = 9 },
      recipes = {
        WRIST = { spell = 20010, mats = { { 16203, 6 }, { 16204, 6 } }, skill = { 295, 295 } },
      },
    },
    [1886] = {
      slots = { "WRIST", "OFFHAND" }, stats = { STA = 9 },
      recipes = {
        WRIST = { spell = 20011, mats = { { 16204, 15 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 20017, mats = { { 11176, 6 } }, skill = { 265, 265 } },
      },
    },
    [1887] = {
      slots = { "WRIST", "HANDS", "FEET" }, stats = { AGI = 7 },
      recipes = {
        WRIST = { spell = 1248500, mats = { { 11174, 1 }, { 11176, 3 } }, skill = { 240, 240 } },
        HANDS = { spell = 13815, mats = { { 11137, 1 } }, skill = { 230, 230 } },
        FEET = { spell = 20023, mats = { { 16203, 8 } }, skill = { 295, 295 } },
      },
    },
    [1888] = {
      slots = { "BACK" }, stats = { RESIST = 5 },
      recipes = {
        BACK = { spell = 20014, mats = { { 7075, 1 }, { 7077, 1 }, { 7079, 1 }, { 7081, 1 }, { 7972, 1 }, { 16202, 1 } }, skill = { 265, 265 } },
      },
    },
    [1889] = {
      slots = { "BACK" }, stats = { ARMOR = 70 },
      recipes = {
        BACK = { spell = 20015, mats = { { 16204, 8 } }, skill = { 285, 285 } },
      },
    },
    [1890] = {
      slots = { "OFFHAND" }, stats = { SPI = 9 },
      recipes = {
        OFFHAND = { spell = 20016, mats = { { 16203, 2 }, { 16204, 4 } }, skill = { 280, 280 } },
      },
    },
    [1891] = {
      slots = { "CHEST" }, stats = { STR = 4, AGI = 4, INT = 4, STA = 4, SPI = 4 },
      recipes = {
        CHEST = { spell = 20025, mats = { { 14344, 4 }, { 16203, 10 }, { 16204, 15 } }, skill = { 300, 300 } },
      },
    },
    [1892] = {
      slots = { "CHEST" }, stats = { STA = 10 },
      recipes = {
        CHEST = { spell = 20026, mats = { { 14343, 1 }, { 16204, 6 } }, skill = { 275, 275 } },
      },
    },
    [1893] = {
      slots = { "CHEST" }, stats = { INT = 10 },
      recipes = {
        CHEST = { spell = 20028, mats = { { 14343, 1 }, { 16203, 3 } }, skill = { 290, 290 } },
      },
    },
    [1894] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 20029, mats = { { 7080, 1 }, { 7082, 1 }, { 13467, 1 }, { 14343, 4 } }, skill = { 285, 285 } },
        OFFHAND = { spell = 20029, mats = { { 7080, 1 }, { 7082, 1 }, { 13467, 1 }, { 14343, 4 } }, skill = { 285, 285 } },
      },
    },
    [1896] = {
      slots = { "MAINHAND" },
      recipes = {
        MAINHAND = { spell = 20030, w = "2H", mats = { { 14344, 4 }, { 16204, 10 } }, skill = { 295, 295 } },
      },
    },
    [1897] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 20031, mats = { { 14344, 2 }, { 16203, 10 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 20031, mats = { { 14344, 2 }, { 16203, 10 } }, skill = { 300, 300 } },
      },
    },
    [1898] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 20032, mats = { { 12803, 6 }, { 12808, 6 }, { 14344, 6 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 20032, mats = { { 12803, 6 }, { 12808, 6 }, { 14344, 6 } }, skill = { 300, 300 } },
      },
    },
    [1899] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 20033, mats = { { 12808, 4 }, { 14344, 4 } }, skill = { 295, 295 } },
        OFFHAND = { spell = 20033, mats = { { 12808, 4 }, { 14344, 4 } }, skill = { 295, 295 } },
      },
    },
    [1900] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 20034, mats = { { 12811, 2 }, { 14344, 4 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 20034, mats = { { 12811, 2 }, { 14344, 4 } }, skill = { 300, 300 } },
      },
    },
    [1901] = {
      slots = { "WRIST" }, stats = { INT = 9 },
      recipes = {
        WRIST = { spell = 1248661, mats = { { 16203, 10 } }, skill = { 300, 300 } },
      },
    },
    [1903] = {
      slots = { "MAINHAND" }, stats = { SPI = 9 },
      recipes = {
        MAINHAND = { spell = 20035, w = "2H", mats = { { 14344, 2 }, { 16203, 12 } }, skill = { 300, 300 } },
      },
    },
    [1904] = {
      slots = { "MAINHAND" }, stats = { INT = 9 },
      recipes = {
        MAINHAND = { spell = 20036, w = "2H", mats = { { 14344, 2 }, { 16203, 12 } }, skill = { 300, 300 } },
      },
    },
    [2443] = {
      slots = { "MAINHAND", "OFFHAND" }, stats = { SP = 15 },
      recipes = {
        MAINHAND = { spell = 21931, mats = { { 3819, 1 }, { 11135, 1 }, { 11137, 1 }, { 11139, 1 } }, skill = { 190, 190 } },
        OFFHAND = { spell = 21931, mats = { { 3819, 1 }, { 11135, 1 }, { 11137, 1 }, { 11139, 1 } }, skill = { 190, 190 } },
      },
    },
    [2463] = {
      slots = { "BACK" }, stats = { RESIST = 12 },
      recipes = {
        BACK = { spell = 13657, mats = { { 7068, 1 }, { 11134, 1 } }, skill = { 195, 195 } },
      },
    },
    [2504] = {
      slots = { "MAINHAND", "OFFHAND" }, stats = { SP = 30, HEAL = 30 },
      recipes = {
        MAINHAND = { spell = 22749, mats = { { 7078, 4 }, { 7080, 4 }, { 7082, 4 }, { 13926, 2 }, { 14344, 4 }, { 16203, 12 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 22749, mats = { { 7078, 4 }, { 7080, 4 }, { 7082, 4 }, { 13926, 2 }, { 14344, 4 }, { 16203, 12 } }, skill = { 300, 300 } },
      },
    },
    [2505] = {
      slots = { "MAINHAND", "OFFHAND" }, stats = { SP = 19, HEAL = 55 },
      recipes = {
        MAINHAND = { spell = 22750, mats = { { 7080, 6 }, { 12803, 6 }, { 12811, 1 }, { 14344, 4 }, { 16203, 8 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 22750, mats = { { 7080, 6 }, { 12803, 6 }, { 12811, 1 }, { 14344, 4 }, { 16203, 8 } }, skill = { 300, 300 } },
      },
    },
    [2563] = {
      slots = { "HANDS", "MAINHAND", "OFFHAND" }, stats = { STR = 15 },
      recipes = {
        HANDS = { spell = 1248640, mats = { { 7076, 2 }, { 16203, 8 }, { 20725, 4 } }, skill = { 300, 300 } },
        MAINHAND = { spell = 23799, mats = { { 7076, 2 }, { 14344, 6 }, { 16203, 6 }, { 16204, 4 } }, skill = { 290, 290 } },
        OFFHAND = { spell = 23799, mats = { { 7076, 2 }, { 14344, 6 }, { 16203, 6 }, { 16204, 4 } }, skill = { 290, 290 } },
      },
    },
    [2564] = {
      slots = { "HANDS", "MAINHAND", "OFFHAND" }, stats = { AGI = 15 },
      recipes = {
        HANDS = { spell = 25080, mats = { { 7082, 4 }, { 14344, 8 }, { 20725, 3 } }, skill = { 300, 300 } },
        MAINHAND = { spell = 23800, mats = { { 7082, 2 }, { 14344, 6 }, { 16203, 6 }, { 16204, 4 } }, skill = { 290, 290 } },
        OFFHAND = { spell = 23800, mats = { { 7082, 2 }, { 14344, 6 }, { 16203, 6 }, { 16204, 4 } }, skill = { 290, 290 } },
      },
    },
    [2565] = {
      slots = { "WRIST" },
      recipes = {
        WRIST = { spell = 23801, mats = { { 7080, 2 }, { 16203, 4 }, { 16204, 16 } }, skill = { 290, 290 } },
      },
    },
    [2566] = {
      slots = { "WRIST" }, stats = { SP = 8, HEAL = 24 },
      recipes = {
        WRIST = { spell = 23802, mats = { { 12803, 6 }, { 14344, 2 }, { 16203, 4 }, { 16204, 20 } }, skill = { 300, 300 } },
      },
    },
    [2567] = {
      slots = { "MAINHAND", "OFFHAND" }, stats = { SPI = 22 },
      recipes = {
        MAINHAND = { spell = 23803, mats = { { 14344, 10 }, { 16203, 8 }, { 16204, 15 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 23803, mats = { { 14344, 10 }, { 16203, 8 }, { 16204, 15 } }, skill = { 300, 300 } },
      },
    },
    [2568] = {
      slots = { "MAINHAND", "OFFHAND" }, stats = { INT = 22 },
      recipes = {
        MAINHAND = { spell = 23804, mats = { { 14344, 15 }, { 16203, 12 }, { 16204, 20 } }, skill = { 300, 300 } },
        OFFHAND = { spell = 23804, mats = { { 14344, 15 }, { 16203, 12 }, { 16204, 20 } }, skill = { 300, 300 } },
      },
    },
    [2613] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 25072, mats = { { 14344, 6 }, { 18512, 8 }, { 20725, 4 } }, skill = { 300, 300 } },
      },
    },
    [2614] = {
      slots = { "HANDS" }, stats = { SP = 20 },
      recipes = {
        HANDS = { spell = 25073, mats = { { 12808, 6 }, { 14344, 10 }, { 20725, 3 } }, skill = { 300, 300 } },
      },
    },
    [2615] = {
      slots = { "HANDS" }, stats = { SP = 20 },
      recipes = {
        HANDS = { spell = 25074, mats = { { 7080, 4 }, { 14344, 10 }, { 20725, 3 } }, skill = { 300, 300 } },
      },
    },
    [2616] = {
      slots = { "HANDS" }, stats = { SP = 20 },
      recipes = {
        HANDS = { spell = 25078, mats = { { 7078, 4 }, { 14344, 10 }, { 20725, 2 } }, skill = { 300, 300 } },
      },
    },
    [2617] = {
      slots = { "HANDS" }, stats = { SP = 12, HEAL = 35 },
      recipes = {
        HANDS = { spell = 25079, mats = { { 12811, 1 }, { 14344, 8 }, { 20725, 3 } }, skill = { 300, 300 } },
      },
    },
    [2618] = {
      slots = { "MAINHAND" }, stats = { AGI = 9 },
      recipes = {
        MAINHAND = { spell = 1248510, w = "2H", mats = { { 11137, 2 }, { 11139, 1 }, { 11174, 1 } }, skill = { 210, 210 } },
      },
    },
    [2619] = {
      slots = { "BACK" }, stats = { RESIST = 15 },
      recipes = {
        BACK = { spell = 25081, mats = { { 7078, 4 }, { 14344, 8 }, { 20725, 3 } }, skill = { 300, 300 } },
      },
    },
    [2620] = {
      slots = { "BACK" }, stats = { RESIST = 15 },
      recipes = {
        BACK = { spell = 25082, mats = { { 12803, 4 }, { 14344, 8 }, { 20725, 2 } }, skill = { 300, 300 } },
      },
    },
    [2621] = {
      slots = { "BACK" },
      recipes = {
        BACK = { spell = 25084, mats = { { 11754, 2 }, { 14344, 6 }, { 20725, 4 } }, skill = { 300, 300 } },
      },
    },
    [2622] = {
      slots = { "BACK" }, stats = { DODGE = 1 },
      recipes = {
        BACK = { spell = 25086, mats = { { 12809, 8 }, { 14344, 8 }, { 20725, 3 } }, skill = { 300, 300 } },
      },
    },
    [2646] = {
      slots = { "MAINHAND" }, stats = { AGI = 25 },
      recipes = {
        MAINHAND = { spell = 27837, w = "2H", mats = { { 7082, 4 }, { 14344, 10 }, { 16203, 6 }, { 16204, 14 } }, skill = { 290, 290 } },
      },
    },
    [7210] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 435481, mats = { { 5637, 2 }, { 11174, 4 }, { 11177, 2 } }, skill = { 225, 225 } },
        OFFHAND = { spell = 435481, mats = { { 5637, 2 }, { 11174, 4 }, { 11177, 2 } }, skill = { 225, 225 } },
      },
    },
    [7223] = {
      slots = { "CHEST" },
      recipes = {
        CHEST = { spell = 435903, mats = { { 11176, 2 }, { 11177, 1 } }, skill = { 225, 225 } },
      },
    },
    [7603] = {
      slots = { "OFFHAND" }, stats = { SP = 30, HEAL = 55 },
      recipes = {
        OFFHAND = { spell = 463871, mats = { { 7076, 1 }, { 7078, 4 }, { 7080, 4 }, { 12811, 1 }, { 14344, 4 }, { 16203, 12 } }, skill = { 300, 300 } },
      },
    },
    [7646] = {
      slots = { "HANDS" }, stats = { SP = 20 },
      recipes = {
        HANDS = { spell = 1213622, mats = { { 12735, 1 }, { 13180, 2 }, { 14344, 5 }, { 20725, 2 } }, skill = { 300, 300 } },
      },
    },
    [7647] = {
      slots = { "HANDS" }, stats = { SP = 20 },
      recipes = {
        HANDS = { spell = 1213626, mats = { { 12753, 1 }, { 14344, 5 }, { 20725, 2 } }, skill = { 300, 300 } },
      },
    },
    [7655] = {
      slots = { "WRIST" }, stats = { SP = 12 },
      recipes = {
        WRIST = { spell = 1217189, mats = { { 7078, 2 }, { 7080, 2 }, { 7082, 2 }, { 14344, 2 }, { 16203, 4 }, { 16204, 20 } }, skill = { 300, 300 } },
      },
    },
    [7656] = {
      slots = { "WRIST" }, stats = { AGI = 9 },
      recipes = {
        WRIST = { spell = 1217203, mats = { { 7082, 2 }, { 16203, 2 }, { 16204, 10 }, { 20725, 2 } }, skill = { 300, 300 } },
      },
    },
    [7659] = {
      slots = { "OFFHAND" }, stats = { INT = 9 },
      recipes = {
        OFFHAND = { spell = 1219577, mats = { { 7082, 2 }, { 16204, 18 }, { 20725, 2 } }, skill = { 300, 300 } },
      },
    },
    [7660] = {
      slots = { "OFFHAND" }, stats = { SPI = 12 },
      recipes = {
        OFFHAND = { spell = 1219578, mats = { { 7080, 2 }, { 16204, 18 }, { 20725, 2 } }, skill = { 300, 300 } },
      },
    },
    [7661] = {
      slots = { "OFFHAND" }, stats = { INT = 6, SPI = 5 },
      recipes = {
        OFFHAND = { spell = 1219579, mats = { { 7080, 1 }, { 7082, 1 }, { 14344, 6 }, { 16204, 18 } }, skill = { 300, 300 } },
      },
    },
    [7662] = {
      slots = { "MAINHAND" }, stats = { SP = 65 },
      recipes = {
        MAINHAND = { spell = 1219580, w = "2H", mats = { { 8831, 6 }, { 12938, 1 }, { 16204, 24 }, { 20725, 3 } }, skill = { 300, 300 } },
      },
    },
    [7663] = {
      slots = { "OFFHAND" }, stats = { STA = 12 },
      recipes = {
        OFFHAND = { spell = 1219581, mats = { { 7076, 2 }, { 14344, 6 }, { 16204, 18 } }, skill = { 300, 300 } },
      },
    },
    [7664] = {
      slots = { "OFFHAND" }, stats = { CRIT = 2 },
      recipes = {
        OFFHAND = { spell = 1220623, mats = { { 12938, 1 }, { 14344, 5 }, { 16204, 15 } }, skill = { 300, 300 } },
      },
    },
    [7665] = {
      slots = { "WRIST" }, stats = { SP = 16 },
      recipes = {
        WRIST = { spell = 1220624, mats = { { 8831, 2 }, { 12808, 12 }, { 16203, 3 }, { 16204, 9 } }, skill = { 300, 300 } },
      },
    },
    [7667] = {
      slots = { "BACK" }, stats = { AGI = 5 },
      recipes = {
        BACK = { spell = 1219587, mats = { { 7078, 1 }, { 16203, 3 }, { 16204, 9 } }, skill = { 300, 300 } },
      },
    },
    [7940] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 1231128, mats = { { 12811, 2 }, { 12938, 1 }, { 14344, 5 }, { 20725, 2 } }, skill = { 280, 280 } },
        OFFHAND = { spell = 1231128, mats = { { 12811, 2 }, { 12938, 1 }, { 14344, 5 }, { 20725, 2 } }, skill = { 280, 280 } },
      },
    },
    [7941] = {
      slots = { "MAINHAND" },
      recipes = {
        MAINHAND = { spell = 1231139, w = "2H", mats = { { 12811, 4 }, { 12938, 1 }, { 14344, 10 }, { 20725, 4 } }, skill = { 280, 280 } },
      },
    },
    [7942] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 1231164, mats = { { 12811, 3 }, { 12938, 1 }, { 14344, 6 }, { 20725, 2 } }, skill = { 280, 280 } },
        OFFHAND = { spell = 1231164, mats = { { 12811, 3 }, { 12938, 1 }, { 14344, 6 }, { 20725, 2 } }, skill = { 280, 280 } },
      },
    },
    [7943] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 1232172, mats = { { 12811, 6 }, { 12938, 1 }, { 14344, 10 }, { 20725, 4 } }, skill = { 280, 280 } },
        OFFHAND = { spell = 1232172, mats = { { 12811, 6 }, { 12938, 1 }, { 14344, 10 }, { 20725, 4 } }, skill = { 280, 280 } },
      },
    },
    [8203] = {
      slots = { "WRIST", "FEET" }, stats = { SPI = 4 },
      recipes = {
        WRIST = { spell = 7859, mats = { { 10998, 1 } }, skill = { 120, 120 } },
        FEET = { spell = 13687, mats = { { 11134, 2 } }, skill = { 190, 190 } },
      },
    },
    [8204] = {
      slots = { "WRIST", "FEET" }, stats = { AGI = 4 },
      recipes = {
        WRIST = { spell = 1248460, mats = { { 11134, 1 } }, skill = { 140, 140 } },
        FEET = { spell = 13637, mats = { { 11083, 1 } }, skill = { 180, 180 } },
      },
    },
    [8205] = {
      slots = { "MAINHAND" },
      recipes = {
        MAINHAND = { spell = 13695, w = "2H", mats = { { 11137, 2 }, { 11139, 1 } }, skill = { 220, 220 } },
      },
    },
    [8206] = {
      slots = { "HANDS" }, stats = { AGI = 10 },
      recipes = {
        HANDS = { spell = 20012, mats = { { 16202, 2 }, { 16204, 2 } }, skill = { 270, 270 } },
      },
    },
    [8207] = {
      slots = { "HANDS" }, stats = { STR = 10 },
      recipes = {
        HANDS = { spell = 20013, mats = { { 16203, 4 }, { 16204, 4 } }, skill = { 295, 295 } },
      },
    },
    [8208] = {
      slots = { "WRIST" }, stats = { HEAL = 8 },
      recipes = {
        WRIST = { spell = 1248459, mats = { { 10938, 2 } }, skill = { 90, 90 } },
      },
    },
    [8209] = {
      slots = { "WRIST" }, stats = { HEAL = 16 },
      recipes = {
        WRIST = { spell = 1248498, mats = { { 11134, 2 } }, skill = { 205, 205 } },
      },
    },
    [8210] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 1248528, mats = { { 11176, 2 }, { 15407, 1 } }, skill = { 250, 250 } },
      },
    },
    [8211] = {
      slots = { "MAINHAND" }, stats = { SP = 55 },
      recipes = {
        MAINHAND = { spell = 1248607, w = "2H", mats = { { 7076, 4 }, { 12808, 4 }, { 16203, 6 }, { 20725, 2 }, { 248819, 2 }, { 248820, 2 } }, skill = { 300, 300 } },
      },
    },
    [8212] = {
      slots = { "MAINHAND" }, stats = { HEAL = 100 },
      recipes = {
        MAINHAND = { spell = 1248636, w = "2H", mats = { { 16203, 6 }, { 20725, 4 }, { 248819, 4 }, { 248820, 4 }, { 249274, 4 }, { 249726, 4 } }, skill = { 300, 300 } },
      },
    },
    [8213] = {
      slots = { "HANDS" }, stats = { SP = 20 },
      recipes = {
        HANDS = { spell = 1248645, mats = { { 14344, 5 }, { 20725, 2 }, { 248822, 4 } }, skill = { 300, 300 } },
      },
    },
    [8214] = {
      slots = { "WRIST" }, stats = { DEF = 9 },
      recipes = {
        WRIST = { spell = 1248665, mats = { { 14344, 3 } }, skill = { 300, 300 } },
      },
    },
    [8215] = {
      slots = { "MAINHAND" }, stats = { STR = 25 },
      recipes = {
        MAINHAND = { spell = 1248668, w = "2H", mats = { { 12363, 4 }, { 14344, 8 }, { 16203, 10 }, { 16204, 8 } }, skill = { 290, 290 } },
      },
    },
    [8216] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 1248757, mats = { { 10940, 10 }, { 11082, 4 }, { 11084, 4 }, { 249391, 4 }, { 249399, 4 } }, skill = { 140, 140 } },
        OFFHAND = { spell = 1248757, mats = { { 10940, 10 }, { 11082, 4 }, { 11084, 4 }, { 249391, 4 }, { 249399, 4 } }, skill = { 140, 140 } },
      },
    },
    [8217] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 1248805, mats = { { 11082, 2 }, { 11083, 8 }, { 11084, 6 }, { 249409, 2 }, { 249410, 4 } }, skill = { 140, 140 } },
        OFFHAND = { spell = 1248805, mats = { { 11082, 2 }, { 11083, 8 }, { 11084, 6 }, { 249409, 2 }, { 249410, 4 } }, skill = { 140, 140 } },
      },
    },
    [8218] = {
      slots = { "NECK" }, stats = { SP = 6 },
      recipes = {
        NECK = { spell = 1249057, mats = { { 11175, 5 }, { 11176, 8 }, { 11178, 2 }, { 249409, 2 }, { 249430, 2 } }, skill = { 210, 210 } },
      },
    },
    [8219] = {
      slots = { "NECK" }, stats = { HEAL = 11 },
      recipes = {
        NECK = { spell = 1249058, mats = { { 11175, 3 }, { 11176, 4 }, { 11178, 2 }, { 249391, 4 }, { 249424, 4 } }, skill = { 210, 210 } },
      },
    },
    [8220] = {
      slots = { "CHEST" },
      recipes = {
        CHEST = { spell = 1249071, mats = { { 11175, 4 }, { 11176, 10 }, { 11178, 2 } }, skill = { 220, 220 } },
      },
    },
    [8695] = {
      slots = { "HANDS" },
      recipes = {
        HANDS = { spell = 1294054, mats = { { 14343, 2 }, { 16202, 4 }, { 16204, 12 }, { 248822, 1 } }, skill = { 295, 295 } },
      },
    },
    [8721] = {
      slots = { "MAINHAND", "OFFHAND" },
      recipes = {
        MAINHAND = { spell = 1248760, mats = { { 2775, 4 }, { 11082, 6 }, { 11083, 6 }, { 11084, 4 }, { 249391, 4 } }, skill = { 140, 140 } },
        OFFHAND = { spell = 1248760, mats = { { 2775, 4 }, { 11082, 6 }, { 11083, 6 }, { 11084, 4 }, { 249391, 4 } }, skill = { 140, 140 } },
      },
    },
    [8734] = {
      slots = { "WRIST" }, stats = { INT = 3 },
      recipes = {
        WRIST = { spell = 13622, mats = { { 11082, 1 } }, skill = { 175, 175 } },
      },
    },
    [8737] = {
      slots = { "FEET" },
      recipes = {
        FEET = { spell = 1328948, mats = { { 11175, 2 }, { 11176, 8 }, { 11178, 2 }, { 12361, 1 } }, skill = { 280, 280 } },
      },
    },
  },
  items = {
    [2304] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 2831, ench = 15, mats = { { 2318, 1 } }, skill = { 30, 30 }, stats = { STA = 1, ARMOR = 8 } },
    [2313] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 2832, ench = 8481, mats = { { 2319, 4 }, { 2320, 1 } }, skill = { 90, 90 }, stats = { STA = 2, ARMOR = 16 } },
    [4265] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 2833, ench = 8484, mats = { { 2321, 1 }, { 4234, 5 } }, skill = { 145, 145 }, stats = { STA = 3, ARMOR = 24 } },
    [4405] = { slots = { "RELIC" }, spell = 3974, ench = 30, mats = { { 774, 1 }, { 4359, 1 }, { 4361, 1 } }, skill = { 90, 90 } },
    [4406] = { slots = { "RELIC" }, spell = 3975, ench = 32, mats = { { 1206, 1 }, { 4371, 1 } }, skill = { 135, 135 } },
    [4407] = { slots = { "RELIC" }, spell = 3976, ench = 33, mats = { { 1529, 1 }, { 3864, 1 }, { 4371, 1 } }, skill = { 200, 200 } },
    [6041] = { slots = { "MAINHAND", "OFFHAND" }, spell = 7220, ench = 37, mats = { { 3486, 2 }, { 3859, 8 }, { 4234, 4 } }, skill = { 190, 190 } },
    [6042] = { slots = { "OFFHAND" }, spell = 7216, ench = 43, mats = { { 3478, 4 }, { 3575, 6 } }, skill = { 150, 150 } },
    [6043] = { slots = { "MAINHAND" }, spell = 7218, ench = 34, mats = { { 1705, 1 }, { 3478, 2 }, { 3575, 4 } }, skill = { 165, 165 } },
    [7967] = { slots = { "OFFHAND" }, spell = 9781, ench = 463, mats = { { 3860, 4 }, { 6037, 2 }, { 7966, 4 } }, skill = { 215, 215 } },
    [7969] = { slots = { "FEET" }, spell = 9783, ench = 464, mats = { { 3860, 4 }, { 7966, 3 } }, skill = { 215, 215 } },
    [8173] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 10344, ench = 8487, mats = { { 4291, 1 }, { 4304, 5 } }, skill = { 195, 195 }, stats = { STA = 4, ARMOR = 32 } },
    [10546] = { slots = { "RELIC" }, spell = 12459, ench = 663, mats = { { 4304, 2 }, { 7909, 2 }, { 10559, 1 } }, skill = { 230, 230 } },
    [10548] = { slots = { "RELIC" }, spell = 12460, ench = 664, mats = { { 6037, 2 }, { 7910, 1 }, { 10559, 1 } }, skill = { 260, 260 } },
    [12645] = { slots = { "OFFHAND" }, spell = 16623, ench = 1704, mats = { { 7076, 2 }, { 12359, 4 }, { 12644, 4 } }, skill = { 250, 250 } },
    [15564] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 19057, ench = 8490, mats = { { 8170, 5 } }, skill = { 225, 225 }, stats = { STA = 5, ARMOR = 40 } },
    [252436] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254742, ench = 8482, mats = { { 2313, 1 }, { 2455, 2 }, { 10940, 2 } }, skill = { 95, 95 }, stats = { SP = 2, ARMOR = 16 } },
    [252437] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254740, ench = 8483, mats = { { 2313, 1 }, { 2454, 2 }, { 10940, 2 } }, skill = { 95, 95 }, stats = { AP = 4, ARMOR = 16 } },
    [252452] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254750, ench = 8485, mats = { { 3385, 2 }, { 4265, 1 }, { 11083, 2 } }, skill = { 155, 155 }, stats = { SP = 4, ARMOR = 24 } },
    [252453] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254748, ench = 8486, mats = { { 4265, 1 }, { 6662, 2 }, { 11083, 2 } }, skill = { 155, 155 }, stats = { AP = 6, ARMOR = 24 } },
    [252462] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254767, ench = 8489, mats = { { 3827, 2 }, { 8173, 1 }, { 11137, 2 } }, skill = { 205, 205 }, stats = { SP = 5, ARMOR = 32 } },
    [252463] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254768, ench = 8488, mats = { { 3391, 2 }, { 8173, 1 }, { 11137, 2 } }, skill = { 205, 205 }, stats = { AP = 8, ARMOR = 32 } },
    [252487] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254770, ench = 8492, mats = { { 11176, 2 }, { 13444, 2 }, { 15564, 1 }, { 248824, 1 }, { 249429, 1 } }, skill = { 235, 235 }, stats = { SP = 6, ARMOR = 40 } },
    [252488] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1254772, ench = 8491, mats = { { 9206, 2 }, { 11176, 2 }, { 15564, 1 }, { 248824, 1 }, { 249429, 1 } }, skill = { 235, 235 }, stats = { AP = 10, ARMOR = 40 } },
    [279258] = { slots = { "CHEST", "HANDS", "LEGS", "FEET" }, spell = 1306907, ench = 8719, mats = { { 14341, 3 }, { 248825, 22 } }, skill = { 300, 300 }, stats = { STA = 10, DEF = 4 } },
    [279272] = { slots = { "RELIC" }, spell = 1307050, ench = 8720, mats = { { 251290, 1 }, { 251291, 12 } }, skill = { 300, 300 } },
  },
  bySlot = {
    NECK = { 856, 904, 925, 8218, 8219 },
    BACK = { 65, 247, 256, 744, 783, 804, 848, 849, 884, 903, 910, 1888, 1889, 2463, 2619, 2620, 2621, 2622, 7667 },
    CHEST = { 24, 41, 44, 63, 242, 246, 254, 843, 847, 850, 857, 866, 908, 913, 928, 1891, 1892, 1893, 7223, 8220 },
    WRIST = { 41, 66, 243, 246, 247, 248, 254, 823, 851, 852, 856, 904, 905, 907, 923, 924, 925, 927, 929, 1883, 1884, 1885, 1886, 1887, 1901, 2565, 2566, 7655, 7656, 7665, 8203, 8204, 8208, 8209, 8214, 8734 },
    HANDS = { 844, 845, 846, 865, 906, 909, 927, 930, 931, 1887, 2563, 2564, 2613, 2614, 2615, 2616, 2617, 7646, 7647, 8206, 8207, 8210, 8213, 8695 },
    FEET = { 66, 247, 254, 851, 852, 904, 911, 929, 1887, 8203, 8204, 8737 },
    MAINHAND = { 241, 249, 250, 723, 803, 805, 851, 853, 854, 912, 943, 963, 1894, 1896, 1897, 1898, 1899, 1900, 1903, 1904, 2443, 2504, 2505, 2563, 2564, 2567, 2568, 2618, 2646, 7210, 7662, 7940, 7941, 7942, 7943, 8205, 8211, 8212, 8215, 8216, 8217, 8721 },
    OFFHAND = { 66, 241, 249, 250, 255, 803, 805, 848, 851, 852, 853, 854, 863, 907, 912, 926, 929, 943, 1886, 1890, 1894, 1897, 1898, 1899, 1900, 2443, 2504, 2505, 2563, 2564, 2567, 2568, 7210, 7603, 7659, 7660, 7661, 7663, 7664, 7940, 7942, 7943, 8216, 8217, 8721 },
  },
  itemBySlot = {
    CHEST = { 2304, 2313, 4265, 8173, 15564, 252436, 252437, 252452, 252453, 252462, 252463, 252487, 252488, 279258 },
    HANDS = { 2304, 2313, 4265, 8173, 15564, 252436, 252437, 252452, 252453, 252462, 252463, 252487, 252488, 279258 },
    LEGS = { 2304, 2313, 4265, 8173, 15564, 252436, 252437, 252452, 252453, 252462, 252463, 252487, 252488, 279258 },
    FEET = { 2304, 2313, 4265, 7969, 8173, 15564, 252436, 252437, 252452, 252453, 252462, 252463, 252487, 252488, 279258 },
    MAINHAND = { 6041, 6043 },
    OFFHAND = { 6041, 6042, 7967, 12645 },
    RELIC = { 4405, 4406, 4407, 10546, 10548, 279272 },
  },
  bound_mats = {
    [12735] = true,
    [12753] = true,
    [12938] = true,
    [13180] = true,
  },
}
