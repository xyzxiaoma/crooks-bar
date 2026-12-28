# 奸商酒馆 · Crook's Bar

![奸商酒馆 · Crook's Bar](./assets/branding/logo-bilingual-sign.jpg)

> 荒诞复古酒馆风 4 人 3D 心理博弈派对游戏（Web 3D + 联机，预留桌面端 Electron 打包能力）。

## 游戏简介

四个穿西装的怪诞动物佬围坐在昏暗复古酒馆的圆桌旁，轮流当**黑心掌柜**推销神秘黑匣子——里面可能是救命的巨额金币，也可能是让人当场吃枪子的定时炸弹。

- **上手门槛**：30 秒懂规则，第一人称鼠标环顾酒馆圆桌，直接点击 3D 黑匣子、桌上老千牌与左轮手枪即可博弈。
- **技术栈**：**Godot 4.3（Forward+ Vulkan / Metal 原生 3D 客户端）**，复用 Hunyuan3D-2 雕刻级 `.glb` 动物角色模型；`apps/web` 与 `packages/game-core` 保留作为前期 Web 原型归档。
- **运行方式**：下载免费 [Godot 4.3+](https://godotengine.org/download) 后导入 `godot/project.godot` 直接运行（`F5`）。
- **详细设计**：见 [docs/GAME_DESIGN.md](./docs/GAME_DESIGN.md)。

## 路线图

- [x] 项目初始化与核心玩法设计文档
- [x] 5 位角色雕刻级 3D `.glb` 模型与全套品牌视觉资产
- [x] **Godot 4 原生 3D 版本（第一人称鼠标环顾 + 3D 空间铭牌/桌牌直点交互 + 零穿模道具 + 经济平衡修复）**
- [ ] 多人联机（Godot Multiplayer / WebSocket 4 位房号开黑）
- [ ] 原生 macOS / Windows / Steam 发行打包
