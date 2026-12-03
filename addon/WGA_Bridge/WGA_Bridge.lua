--[[
  仅占位：桌面端写入 WGABridgeDB（activity_*_json）。
  WGA 主插件在加载时读取；本插件不在游戏内改表，避免 Reload 冲掉 ack。
]]
WGABridgeDB = WGABridgeDB or {}
