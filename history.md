# 2026/11/28

地下城活动可勾选 Forever 寻求组队名单（单选/多选，`instances`）；分类文案「副本」改为「地下城」

活动分类：地下城 / 任务 / 战场 / 自定义（`category`）

活动创建/报名对齐 RaidHelper：`slots`（坦克/治疗/输出）+ 报名 `role`；满员自动替补；桌面创建表单与详情分栏

# 2026/11/27

桌面公会页改 RaidHelper 风格：活动列表/详情分栏报名（报名·替补·请假）与签到；角色名册暂移出

插件 0.1.33：战斗中可关闭配置窗；配置页增加「同步公会信息」（官阶/会员）

角色公开/隐私：设置页本机角色可设；同步云端；隐私默认禁上传；公会页我的角色可快捷切换

插件 0.1.32：公会名册改为手动 `/wga roster save`（常规快照只记人数，避免千人卡顿）；`/wga roster` 仅查看

插件 0.1.31：快照曾自动采名册（已改为手动）

公会中枢 MVP：`/guilds/ensure` + pending_join；会长申请认证；角色隐私/收藏；桌面顶栏→公会页、活动报名签到、设置分层

桌面多角色：插件 `WGADB.chars` + `chars_json`（0.1.30，`/wga alts`）；本机 SQLite；侧栏平铺/区服/公会分组

# 2026/11/26

无限服 `region_key` 对齐官方规则集：NORMAL / PVP / RP / RP_PVP / HARDCORE（+ UNKNOWN）；桌面/Web 可自选；插件 0.1.29

web / desktop 迁 React 19 + MUI 9.6；共享包 `@wga/ui`；Vite SPA 不做 SSR；tip 用 RichTooltip

插件要能看到其他号的装备/天赋/任务