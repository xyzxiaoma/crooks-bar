# 奸商酒馆 · Crook's Bar

![奸商酒馆 · Crook's Bar](./assets/branding/logo-bilingual-sign.jpg)

> 荒诞复古酒馆风 4 人 3D 心理博弈派对游戏（Web 3D + 联机，预留桌面端 Electron 打包能力）。

## 游戏简介

四个穿西装的怪诞动物佬围坐在昏暗复古酒馆的圆桌旁，轮流当**黑心掌柜**推销神秘黑匣子——里面可能是救命的巨额金币，也可能是让人当场吃枪子的定时炸弹。

- **上手门槛**：30 秒懂规则，不开麦也能靠定价和点按钮把全桌玩得团团转。
- **技术栈**：Three.js + TypeScript + Vite（前端 3D） + Node.js WebSocket（轻量房间联机）。
- **详细设计**：见 [docs/GAME_DESIGN.md](./docs/GAME_DESIGN.md)。

## 路线图

- [x] 项目初始化与核心玩法设计文档
- [x] MVP 1.0：复古 3D 酒馆舞台 + 4 位动物头西装佬 + 完整单人 AI 局
- [ ] MVP 1.1：WebSocket 4 位房号联机（支持 2~4 人开黑 + AI 补位）
- [ ] 扩展包：更多拍品、老千道具卡、每夜全局变异规则
- [ ] 桌面端封装：Electron 打包（macOS / Windows）
