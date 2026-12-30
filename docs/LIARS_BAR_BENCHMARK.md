# 《奸商酒馆 · Crook's Bar》Liar's Bar UI 与 3D 动作演出基准设计书

> 本基准文档基于 `docs/references/liars-bar/` 中 30 张精选《骗子酒馆 · Liar's Bar》实机参考图（类别 A–E），结合本项目 `.agents/skills/crooks-bar-ui/SKILL.md` 视觉宪章与现有 Godot 4.3 Forward+ 代码架构（`godot/scripts/ui/*.gd`、`tavern_world.gd`、`props_3d.gd`、`sfx_synth.gd`、`main.gd`）制定，直接指导 `@ui-artisan`、`@action-artisan` 与 `@integrator-qa` 协同落地。

---

## 0. 参考截图 → 本项目模块映射总表

| 参考图编号 | Liar's Bar 核心视觉/演出亮点 | 对应 Crook's Bar 模块 | 责任分工 |
| :--- | :--- | :--- | :--- |
| `01`, `02`, `03`, `04` | 暗调聚光角色档案、`< 角色名 >` 尖角箭头切换、极简竖线分隔 | `ui/title_screen.gd` | `@ui-artisan` |
| `05`, `06`, `07` | 菱格暗纹底板、双线规则卡、醒目关键词强调与徽记装饰 | `ui/guide_overlay.gd` | `@ui-artisan` |
| `08`, `09`, `10`, `11`, `13`, `14` | 零方框裸字 HUD、顶角 1px 金色细线、黄铜六发弹巢、实体键帽、伏桌阵亡剪影 | `ui/match_hud.gd`, `ui/revolver_cylinder_control.gd`, `tavern_world.gd` | `@ui-artisan` + `@action-artisan` |
| `12`, `21`, `22` | 牌桌绿呢表面直接发光投影文字（`ACE'S TABLE` / `Kudo's TURN` / `POISONED!`）+ 指向当前座位的金色指针 | `tavern_world.gd` | `@action-artisan` |
| `15`, `16`, `17` | 第一人称左轮抬举/侧视拨巢/抵太阳穴、对手颤抖举枪抵头与恐惧偏头 | `tavern_world.gd` | `@action-artisan` |
| `18` | 实弹击发瞬间的多层枪口火光锥、照亮面部的高能点光源与高速飞溅火花 | `props_3d.gd` | `@action-artisan` |
| `19` | 中弹瞬间屏幕四周血红+白热锯齿放射冲击、画面 30° 倾倒坠桌、枪口青白烟雾缓慢飘过镜头 | `ui/tension_vignette.gd`, `tavern_world.gd`, `props_3d.gd` | `@ui-artisan` + `@action-artisan` |
| `20` | 无框高反差强视觉字标（`DRAW.` + 金色句点 + 锐利左轮剪影）瞬间抓睛 | `ui/cinema_banner.gd` | `@ui-artisan` |
| `24` | 德扑摊牌无边框透明横条对比（细金水平分隔线 + 渐变暗底，完整透出背后 3D 角色） | `ui/rent_overlay.gd` | `@ui-artisan` |
| `27`, `28`, `29`, `30` | 发光圆徽/段位飘带、醒目胜利字标（`YOU WIN`）、保留酒馆 3D 氛围纵深 | `ui/gameover_overlay.gd`, `tavern_world.gd` | `@ui-artisan` + `@action-artisan` |

---

## 1. UI 实施蓝图（供 `@ui-artisan` · 仅修改 `godot/scripts/ui/*.gd`）

> **全局铁律（必须严格遵守）**：
> - **锁定色板**：仅使用 `CrooksTheme` 宪章色（`INK_DEEP`, `WOOD_DARK`, `BRASS_DIM`, `BRASS_GOLD`, `BRASS_HOT`, `PARCHMENT`, `ASH_MUTED`, `FELT_SAFE`, `BLOOD_DANGER`, `BLOOD_DARK`），禁止纯 `#000000` 与通用蓝紫。
> - **双字体配对**：中文标题/说明使用 `CrooksTheme.zh_bold()` / `zh_regular()`（`NotoSerifSC`），金额/概率/英文/键帽/罗马数字使用 `CrooksTheme.display_num()`（`Cinzel`）。
> - **零违禁物**：零系统 Emoji、零 `○ ●` ASCII 伪控件、零大块黑框、零 `outline_size >= 5`、零运行时 JPG 抠图。
> - **Godot 4.3 兼容**：禁止 4.5+/4.7+ API（如 `offset_transform_*`、`focus_behavior_recursive`）；所有 `get_meta` 必须先用 `has_meta` 守卫；交互菜单/弹窗保持 `FOCUS_ALL` + `grab_focus()`；所有新 Tween 启动前先 kill 旧 Tween。
> - **三分辨率防裁切**：`1280x720`、`1600x900`、`1920x1080` 下底部左/中/右三区零重叠、文字零截断。

### 1.1 中弹血红径向冲击与烟雾着墨（`tension_vignette.gd`，对标图 `19`）
- **现状**：当前仅有平滑红色径向暗角（`intensity`）与纯色闪屏 `_flash_rect`。
- **升级目标**：
  1. 在 `TensionVignette` 的 `canvas_item` Shader 中新增 `death_burst`（`0.0..1.0`）、`smoke_alpha`（`0.0..1.0`）、`time_sec`（`float`）三个 uniform：
     - **血红+白热锯齿冲击边**：基于极角 `atan(uv.y, uv.x)` 叠加多频伪随机高频条纹，在屏幕边缘（`r > 0.56`）形成向内穿刺的锯齿放射纹理——最外缘闪现白热/灼橙边缘，内过渡为浓烈 `BLOOD_DANGER` / `BLOOD_DARK` 血溅质感，随 `death_burst` 快速爆发并在 `~1.8s` 内消退。
     - **镜头烟雾漂移**：当 `smoke_alpha > 0.01` 时，利用低频 sin/cos 分层噪波在屏幕中上部叠加柔和青灰半透明硝烟卷流并随 `time_sec` 缓慢上飘，持续 `~2.0s` 淡出。
  2. 保留原有 `1.2 Hz` 轮盘心跳脉动、`trigger_spike()` 与空枪暖金闪屏 `trigger_flash()`。
- **对外 API**：
  - 新增 `trigger_death_burst(duration: float = 2.1) -> void`（同时拉满 `_death_burst = 1.0`、`_smoke_alpha = 0.85`，并触发短暂灼白+血红闪光）。
  - 新增 `reset_effects() -> void`（返回标题/重开对局时立刻清零所有残余红边与烟雾）。

### 1.2 无框摊牌式房租结算浮层（`rent_overlay.gd`，对标图 `24`）
- **现状**：仅在底部显示单行“你已结清/筹码不足”文本，缺乏全场 4 人收租态势对比。
- **升级目标**（完全复刻图 `24` 的无框透明横条层次，绝不遮挡画面中上方的猫头鹰房东）：
  1. 在底部渐变暗幕之上、CTA 按钮之上，构建一个居中无框容器 `_rows_box`（宽度上限 `680px`，适配 `1280x720` 安全区），最多展示 **4 条横行**（仅存活参与收租的玩家）。
  2. 每条横行高度约 `38–40px`，**无外方框**：
     - 背景使用横向两端渐隐的极薄暗色条带（中间 `INK_DEEP` 透明度 `0.58`，左右边缘渐隐为 `0.0`），上下以 `1px` 两端渐隐的 `BRASS_GOLD` 细线（`GradientTexture2D`）分隔（精确还原图 `24` 摊牌线条质感）。
     - 三列对齐：
       - **左列（角色名，右对齐，`180px`）**：角色名称，人类玩家附加淡金标注 `（你）` 并使用 `BRASS_HOT`。
       - **中列（筹码/弹巢状态，`190px`，`Cinzel`）**：结清者显示 `余额 $X`（`PARCHMENT`）；欠租者显示 `清零 · 轮盘 X/6`（`BLOOD_DANGER`）。
       - **右列（裁决状态，`180px`，加粗）**：`结清 $600`（`FELT_SAFE`）或 `欠租 · 扣扳机`（`BLOOD_DANGER`）。
  3. 出场动画：各行按 `0.06s` 错峰从左轻滑 `12px` + 淡入；底部保留 9-Slice `button-brass.png` 主按钮与 `SPACE` 实体键帽。
- **向后兼容 API**：
  - `show_rent(night: int, rent_amount: int, human_paid: bool, has_defaulters: bool, animate := true, outcomes: Array = []) -> void`
  - `outcomes` 每项字典格式：`{"name": String, "is_human": bool, "paid": bool, "amount": int, "chips_left": int, "odds": String}`。当 `outcomes` 为空时，自动回退显示单行 `_status_lbl`，确保旧测试零破坏。

### 1.3 高反差决斗字标冲击模式（`cinema_banner.gd`，对标图 `20`, `29`）
- **现状**：仅有一种暗墨底水平条幅 `show_banner(...)`。
- **升级目标**：
  1. 保留经典条幅 `show_banner(text, accent, hold_dur)` 用于常规开盒结算与流拍播报。
  2. 新增**无框高反差冲击模式** `_impact_layer`（居中偏上 `y ≈ 26%`，绝不加方框）：
     - 超大号粗体主字标（`52px` `NotoSerifSC` 粗体 + 末字或标点高亮金/红），下方配一行紧凑副标（`18px` `PARCHMENT` 或 `Cinzel`）与极细对称黄铜准星/左轮剪影装饰线（通过轻量自定义 `Control._draw()` 绘制，零 Emoji、零外部图依赖）。
     - 动效：主字标以 `scale 1.38 -> 1.0`（`0.16s`, `TRANS_EXPO`, `EASE_OUT`）强力砸入，同时背景闪过一条极柔和的水平聚光暗带，停留 `1.2s–1.6s` 后快速收束淡出。
- **对外 API**：
  - 新增 `show_impact(headline: String, subline: String = "", accent: Color = CrooksTheme.BLOOD_DANGER, hold_dur: float = 1.45) -> void`（调用时会先安全清除正在播放的普通条幅，反之亦然）。
  - 适用高光节点：`实弹击发！`、`空枪逃生`、`借刀杀人！`、`定时炸弹！`、`房东收租`。

### 1.4 牌桌 HUD 细节打磨（`match_hud.gd` & `revolver_cylinder_control.gd`，对标图 `08`, `09`, `10`, `14`）
- **保留现有优势**：继续维持中心 60% 绝对净空、无方框四角柔光暗角、实绘塔罗牌与右下裸字键帽。
- **定向精修**：
  1. **左上标题细线（对标图 `08`/`09` `ACE'S TABLE`）**：在 `_night_lbl` 下方加入一条 `200px × 1px` 由左向右渐隐的 `BRASS_GOLD` 水平细线，右侧紧跟极简阶段小标签（如 `坐庄定价` / `买家抉择` / `轮盘时刻` / `借刀锁定`，`13px` `BRASS_GOLD`/`BLOOD_DANGER`），让玩家一眼读懂回合阶段。
  2. **去 ASCII 化定价指示箭头**：将 `_chev_left` / `_chev_right` 的原始 `<` `>` 字符替换为自绘锐利黄铜三角尖角控件（或 `Control._draw()` 实心/描边双层尖角，呼应图 `03`/`04` 选角尖角），并在可调价/切目标时做极其克制的水平呼吸微动（`±2px`）。
  3. **高危弹巢心跳感（`revolver_cylinder_control.gd`）**：当 `remaining <= 2` 时，弹巢外圈增加柔和血红发光环呼吸脉动；新增 `set_danger_pulse(active: bool)` 或在 `shots_fired` 变更时自动驱动，同时暴露 `pulse_spin()` 供轮盘转巢同步触发。
  4. **三分辨率防挤压检查**：底部中央 `_center_stack` 宽度限制在 `≤ 420px`，底部左侧 `≤ 390px`，底部右侧 `≤ 290px`，确保在 `1280x720` 下三区水平间距 `≥ 30px` 零重叠。

### 1.5 标题页角色档案升级（`title_screen.gd`，对标图 `01`, `03`, `04`）
- **升级目标**：
  1. **尖角切换箭头（对标图 `03`/`04` `< CUPCAKE >`）**：在底部角色名两侧加入可点击的黄铜三角尖角按钮（`prev_btn` / `next_btn`，保持 `FOCUS_ALL`），点击或按 `A / D` 时触发弹性缩放与角色切换。
  2. **四维老千性格条（Dossier Trait Strip）**：直接读取 `GameCore.CHARACTERS[cid]["ai"]` 的 4 项数据（`greed` 贪婪、`bluff` 演技、`risk` 胆识、`chaos` 疯劲），在名牌下方以 4 条紧凑的 `4px` 高黄铜刻度微条（无方框、带平滑 Tween 宽度过渡）呈现每位角色的赌徒画像。
  3. **极细竖线构图分割（对标图 `03`/`04`）**：在左侧菜单幕布与右侧 3D 酒馆舞台之间加入一条极克制的垂直渐隐 `1px` `BRASS_DIM` 细线（`alpha 0.28`），强化电影海报级版式。

### 1.6 结算徽章与图鉴卡精修（`gameover_overlay.gd` & `guide_overlay.gd`，对标图 `05`, `06`, `07`, `27`, `28`, `29`）
- **`gameover_overlay.gd`（对标图 `27`, `28`, `29`）**：
  - 将顶部 `logo-crest-badge.png` 放大至 `86×86`，背后衬一层柔和的径向发光光晕（胜局 `BRASS_GOLD` 暖金呼吸光，败局 `BLOOD_DARK` 暗红微光）。
  - 徽章正下方新增**称号/段位绸带标签**（根据战绩动态评定：`酒馆之王 · VII` / `毒舌老千 · V` / `命硬赌徒 · III` / `伏桌亡魂 · I`，罗马数字使用 `Cinzel`），再衔接超大主标题（`唯一幸存者` / `牌局终结`）与 4 项 `Cinzel` 数据栏，整体装入 9-Slice `panel-ledger.png` 且总高度严格控制 `≤ 540px`（`1280x720` 下上下留白充裕）。
- **`guide_overlay.gd`（对标图 `05`, `06`, `07`）**：
  - 保留 9-Slice `panel-ledger.png` 主底板与 `button-brass.png` 底部按钮。
  - 升级 6 张规则卡片：左侧增加极细 `2px` 强调色竖脊（类似 `05`/`06` 牌背条纹气质），顶部标题行与说明之间加入淡金细线，说明文案采用 `RichTextLabel`（`bbcode_enabled = true`, `fit_content = true`, `scroll_active = false`）将核心机制词（如 **+$900/$1,200**、**强制扣扳机**、**互换筹码**、**私密看穿**、**暗换炸弹**）以 `BRASS_HOT`/`BLOOD_DANGER`/`FELT_SAFE` 高亮呈现；卡片总面板高度控制在 `≤ 560px` 以完全适配 `1280x720`。

---

## 2. 3D 动作、桌面投影、VFX 与音效蓝图（供 `@action-artisan` · 仅修改 `tavern_world.gd`, `props_3d.gd`, `sfx_synth.gd`）

> **空间与坐标红线**：
> - **绝对保留 `SEATS` 零穿模坐标**（`TABLE_Y := 0.90` 及 4 个座位的 `pos` / `box` / `chips` / `glass` 坐标不得随意破坏）。
> - 第一人称持枪模型与枪口坐标必须保持在相机视锥内（`camera.near = 0.05`，枪口与镜头距离 `z <= -0.12`），禁止近裁面穿模。
> - 全程兼容 Godot 4.3 Forward+ API，所有新建节点在 `setup_players` 或重置时妥善复用/清理，禁止内存泄漏。

### 2.1 牌桌绿呢桌面发光投影系统（`tavern_world.gd`，对标图 `12`, `21`, `22`）
- **参考观察**：Liar's Bar 极少弹 2D 弹窗，而是直接把当前局势投影在桌面中央（如 `ACE'S TABLE`、`Kudo's TURN`、`Ceril The POISONED!`），并用一枚贴桌的金色三角箭头/光弧指向当前行动座位。
- **实现方案**：
  1. 在 `_build_tavern_room()` 中建立 `table_proj_root := Node3D.new()`，置于 `Vector3(0.0, TABLE_Y + 0.005, 0.02)`：
     - `proj_title_lbl: Label3D`：`rotation.x = -PI * 0.5`，使用 `UiAssets.get_game_font()`，`pixel_size = 0.0022`，`font_size = 38`，`shaded = false`，`outline_size = 8`，`outline_modulate = Color(0.03, 0.02, 0.01, 0.65)`，默认柔和暖金半透明发光感（`modulate.a ≈ 0.80`）。
     - `proj_sub_lbl: Label3D`：紧随其下偏移 `z = +0.16`，`font_size = 24`，`pixel_size = 0.0018`，用于展示金额 `$450` / 提示副标题。
     - `proj_pointer: MeshInstance3D`：贴在 `y = 0.002` 的扁平低矮金属/发光指示箭（半径 `0.58m` 处的一枚精致小三角箭簇，`StandardMaterial3D` `shading_mode = UNSHADED`, `transparency = ALPHA`, 暖金/猩红），通过 `lerp_angle` 平滑旋转指向当前行动玩家的座位角度！
  2. **过渡动效**：文字或颜色变化时用平滑 alpha/scale 呼吸淡入（`0.22s`），避免生硬闪烁；标题界面（`is_title_mode`）隐藏。
  3. **对外 API + 自动同步**：
     - 暴露 `set_table_projection(title: String, sub: String = "", col: Color = Color(0.988, 0.886, 0.608), seat_idx: int = -1) -> void`（`seat_idx < 0` 时隐藏指向箭头）。
     - 在 `sync_from_core(core, draft_use_swap)` 内根据 `core.phase` 自动写入合理默认投影：
       - `MERCHANT_PEEK_AND_PRICE`：`"%s 坐庄"` / `"秘窥定价中…"`（暖金，指向掌柜座位）
       - `BUYER_DECISION`：`"%s 抉择"` / `"报价 $%d"`（暖金，指向买家座位）
       - `BOX_REVEAL`：按揭晓物品显示 `"纯金筹码"` / `"定时炸弹！"` / `"借刀杀人！"` / `"劫富济贫"`（对应金/红/绿）
       - `SNIPE_TARGET`：`"借刀杀人"` / `"锁定目标"`（血红，指向高亮目标座位）
       - `ROULETTE`：`"命运轮盘"` / `"%s 举枪"`（血红，指向开枪座位）
       - `RENT_COLLECTION`：`"房东收租"` / `"第 %d 夜 · $%d"`（暖金，指向猫头鹰方向 `PI`）

### 2.2 爆发式枪口火光 + 飞溅火花 + 滞留枪烟（`props_3d.gd`，对标图 `18`, `19`）
- **现状**：`RevolverNode` 的枪口特效只是一个静态缩放的黄色小球 `muzzle_flash` + 点光源。
- **升级目标**（精准复刻图 `18` 的灼热火光与火花飞溅、图 `19` 的袅袅青灰枪烟）：
  1. **多层立体火光（`muzzle_group` 挂载于枪口 `(0, 0.045, 0.30)`）**：
     - 炽白核心球（`r = 0.045`，高自发光 `Color(1.0, 0.96, 0.82)`, `energy = 12.0`）。
     - 沿枪管 `+Z` 喷射的圆锥火舌（`CylinderMesh` `top_radius = 0.005, bottom_radius = 0.075, height = 0.24`, `rotation.x = PI * 0.5`, 加法混合 `BLEND_ADD` 暖橙金）+ 十字交叉星芒薄片（每发随机绕 Z 旋转角度，瞬间绽放 `0.09s` 后极速衰减）。
     - 强化 `muzzle_light`：爆发能量 `15.0`、`omni_range = 5.2`、暖橙白光，在 `0.18s` 内指数衰减，瞬间照亮开枪者与邻座角色面部。
  2. **高速飞溅火花（`GPUParticles3D`，`spark_particles`）**：
     - `one_shot = true`, `explosiveness = 0.94`, `amount = 16`, `lifetime = 0.38`。
     - `direction = Vector3(0, 0.15, 1)`, `spread = 36.0`, `initial_velocity_min = 2.6`, `initial_velocity_max = 5.4`, `gravity = Vector3(0, -6.5, 0)`。
     - 明亮橘金自发光细小火花片（`QuadMesh` `0.014 × 0.032`, `BILLBOARD_PARTICLES` 或 `BILLBOARD_ENABLED`, `SHADING_MODE_UNSHADED`, `BLEND_ADD`）。
  3. **滞留枪口硝烟（`GPUParticles3D`，`smoke_particles`）**：
     - `one_shot = true`, `explosiveness = 0.45`, `amount = 14`, `lifetime = 1.85`。
     - 柔和青灰半透明圆形烟雾贴图（`ProceduralTextures.make_soft_circle_texture(Color(0.76, 0.80, 0.86, 0.26))`），慢速向前飘散并向上盘旋升腾（`gravity = Vector3(0.03, 0.28, 0.0)`），持续 `~1.8s` 清晰可见！
  4. **机械细节强化**：
     - 击发（`trigger_click` / `trigger_bang`）加入清晰的扳机回弹微抖与更立体的枪口上跳回弹曲线；拨巢 `spin()` 加入逐格棘轮阻尼感（转速跌破阈值时自然落入最近弹槽角度）。

### 2.3 富有戏谑与恐惧感的角色动作与三拍 AI 轮盘演出（`tavern_world.gd`，对标图 `14`, `15`, `17`, `27`）
- **三拍 AI 轮盘演出**（新增 `set_ai_roulette_stage(pid: String, stage: String)`，兼容原有 `trigger_ai_shot`）：
  1. `"raise_mid"`（第 1 拍）：右手持左轮抬至胸前侧位（`arm_raise` 目标 `0.52`），身体微挺、低头紧盯手中旋转的弹巢。
  2. `"aim_temple"`（第 2 拍，对标图 `17`）：2-Bone IK 完整举枪抵住太阳穴（`arm_raise = 1.0`），手腕颤抖振幅加大至 `0.0068`，头部明显向反侧恐惧偏斜、双肩微缩。
  3. `"fire"`（第 3 拍，由 `trigger_ai_shot(pid, live)` 驱动）：
     - **实弹**：先触发 `0.11s` 剧烈头部后仰受击反冲（`shot_snap`），再自然顺势前扑伏倒在红木桌沿上（对标图 `14`/`15`，头侧枕桌沿、手臂垂落，**绝不穿模桌板**）。
     - **空枪**：剧烈缩头一哆嗦（`shot_flinch = 1.0`），随后长舒一口气缓缓垂臂复位，颈肩放松摇晃。
- **4 种全新情绪演出（扩展 `set_mood(player_id, mood, dur)`）**：
  - `"consider"`（买家审视/犹豫）：缓慢前倾（`spine_x = 0.11`）、歪头审视黑盒与掌柜（`head_roll = 0.13`）、微幅左右打量。
  - `"slam"`（拍桌开价）：强化现有拍桌动作，增加肩部下压蓄力 + 拍桌瞬间上半身跟随前冲与桌沿回弹。
  - `"smug"`（坑人得逞 / 买到纯金 / 获胜，对标图 `27`）：得意后仰（`spine_x = -0.08`）+ 节奏感十足的嚣张点头与轻微侧摇。
  - `"flinch_nearby"`（邻座被爆头惊吓）：实弹响起时，桌上**其余所有存活 AI** 同时瞬间后仰缩肩、头部惊恐转离枪声方向再缓缓回神！提供便捷方法 `trigger_nearby_flinch(shooter_pid: String) -> void`。

### 2.4 第一人称 4 阶段举枪 + 中弹镜头倾倒与硝烟（`tavern_world.gd`，对标图 `15`, `16`, `19`）
- **在现有 4 阶段（`ready` → `cock` → `temple` → `fire_click` / `fire_bang`）基础上精细打磨**：
  1. **弧线抬举轨迹**：在 `cock → temple` 切换时加入平滑抛物线微拱（Y 轴中段 `+0.032m`），让手臂与左轮呈现真实的弧线举枪质感，严守 `z <= -0.12` 零近裁面穿模。
  2. **呼吸与 1.2 Hz 心跳同步微晃**：`ready` 与 `temple` 阶段叠加与轮盘心跳同频（`1.2 Hz`）的轻微紧张脉动晃动。
  3. **中弹镜头倾倒坠桌（对标图 `19`）**：
     - `fire_bang` 阶段：相机高度平滑跌落 `-0.30m`（逼近桌面高度），镜头滚动角倾倒至 `-0.52 rad`（约 `-30°` 电影荷兰角），俯仰微微上挑（仰望天花板与幸存对手的戏谑神情）。
     - 在相机前方挂一枚轻量镜头硝烟粒子 `fp_death_smoke: GPUParticles3D`（位置 `Vector3(0.06, -0.06, -0.45)`，青灰半透明烟雾缓慢上飘 `2.0s`），与 `TensionVignette.trigger_death_burst()` 叠加后完整重现图 `19` 的震撼瞬间！
     - 退出 `fire_bang` 或重开对局/返回标题时，自动复位相机高度偏移与 `fp_death_smoke`。

### 2.5 黑匣子厚重推盒弧线 & 3D 桌牌发动弹跃（`props_3d.gd` & `tavern_world.gd`）
- **`MysteryBoxNode.slide_to(pos, yaw)`**：记录起止位置与滑行进度，推动瞬间加入厚重的微抬弧线（`+0.024m * sin(u * PI)`）、轻微偏航惯性摆动及落位时的微压回弹，告别平直滑冰感。
- **`TableCardNode` + `TavernWorld.trigger_card_flick(card_type: String)`**：人类发动【偷窥镜】或【掉包计】时，对应的 3D 桌面塔罗牌瞬间向上弹跳翻转微拱 + 黄铜/猩红边框高能闪光，给予实体桌面手感反馈。

### 2.6 音效细节扩充（`sfx_synth.gd`）
- 保留全部既有 17 个音效 Key，新增/优化以下声效：
  - **强化 `"bang"`**：增加更逼真的金属耳鸣余韵（高频微弱 `3100 Hz` 衰减耳鸣）与更厚实的酒馆木质厅堂低频混响尾音。
  - **新增 `"box_slide"`**：厚重木箱摩擦绿呢桌面的低中频沙沙拖拽声（区别于普通轻量 `slide`）。
  - **新增 `"card_flick"`**：清脆硬卡纸弹指甩牌声（用于千术牌发动）。
  - **新增 `"tension_drone"`**：低沉铜管+亚低频压迫嗡鸣（`0.85s`，用于【借刀杀人】红光锁敌与【房东收租】猫头鹰转头瞬间）。
  - **新增 `"relief"`**：空枪劫后余生的轻柔松气共鸣音。
  - **新增 `"victory"`**：酒馆暖金爵士铜管凯旋和弦（终局胜利）。

---

## 3. 跨模块接口契约（供 `@integrator-qa` 接入 `main.gd` 与验收）

为确保 `@ui-artisan`、`@action-artisan` 与 `@integrator-qa` 并行开发零冲突，锁定以下新增公开方法签名（均保持向后兼容）：

### 3.1 `@ui-artisan` 新增/扩展接口
| 类名 | 方法签名 | 说明 |
| :--- | :--- | :--- |
| `TensionVignette` | `trigger_death_burst(duration: float = 2.1) -> void` | 实弹命中人类时触发图 `19` 血红锯齿冲击 + 烟雾 |
| `TensionVignette` | `reset_effects() -> void` | 切回标题/重开时清空所有红边与烟雾 |
| `RentOverlay` | `show_rent(night: int, rent_amount: int, human_paid: bool, has_defaulters: bool, animate := true, outcomes: Array = []) -> void` | 传入 4 人摊牌数组渲染无框横条；空数组自动回退 |
| `CinemaBanner` | `show_impact(headline: String, subline: String = "", accent: Color = CrooksTheme.BLOOD_DANGER, hold_dur: float = 1.45) -> void` | 触发图 `20` 风格无框高反差冲击字标 |
| `RevolverCylinderControl` | `pulse_spin() -> void` | 同步轮盘转巢旋转动画 |

### 3.2 `@action-artisan` 新增/扩展接口
| 类名 | 方法签名 | 说明 |
| :--- | :--- | :--- |
| `TavernWorld` | `set_table_projection(title: String, sub: String = "", col: Color = Color(0.988, 0.886, 0.608), seat_idx: int = -1) -> void` | 更新绿呢桌面发光投影与指向箭头（`sync_from_core` 亦自带默认更新） |
| `TavernWorld` | `set_ai_roulette_stage(pid: String, stage: String) -> void` | AI 轮盘分拍姿态：`"raise_mid"` / `"aim_temple"` |
| `TavernWorld` | `trigger_nearby_flinch(shooter_pid: String) -> void` | 枪响时触发桌上其余所有存活 AI 惊吓后仰 |
| `TavernWorld` | `trigger_card_flick(card_type: String) -> void` | 人类发动 `PEEK`/`SWAP` 时触发 3D 桌牌弹跃闪光 |
| `TavernWorld` | `set_mood(player_id: String, mood: String, dur := 2.2) -> void` | 扩展支持 `"consider"`、`"smug"`、`"flinch_nearby"`（兼容原有 `"idle"`, `"peek"`, `"slam"`, `"roulette"`, `"dead"`） |
| `SfxSynth` | `play(key: String, vol_offset_db: float = 0.0)` | 新增可用 key：`"box_slide"`, `"card_flick"`, `"tension_drone"`, `"relief"`, `"victory"` |

### 3.3 `main.gd` 推荐接线清单（供 `@integrator-qa`）
1. **房租结算**：在 `_sync_phase_overlays()` 中组装 `outcomes` 数组（遍历 `core.rent_outcomes`，附带 `name`, `is_human`, `paid`, `amount`, `chips_left`, `odds`），传入 `rent_overlay.show_rent(...)`，并在进入 `RENT_COLLECTION` 时播放 `sfx.play("tension_drone", -2.0)`。
2. **中弹死亡与空枪冲击**：
   - 人类中弹（`_finish_human_pull` `live == true`）：调用 `tension_vignette.trigger_death_burst()` + `cinema_banner.show_impact("实弹击发！", "你倒在了牌桌上", CrooksTheme.BLOOD_DANGER, 1.8)` + `world.trigger_nearby_flinch("p0")`。
   - 人类空枪（`live == false`）：调用 `sfx.play("relief", -3.0)` + `cinema_banner.show_impact("空 枪 ！", "捡回一条命", CrooksTheme.FELT_SAFE, 1.35)`。
   - AI 轮盘（`_execute_ai_step`）：第 1 拍调 `world.set_ai_roulette_stage(pid, "raise_mid")`，第 2 拍（转巢拉击锤）调 `world.set_ai_roulette_stage(pid, "aim_temple")`，实弹击发时调 `world.trigger_nearby_flinch(shooter_id)` + `cinema_banner.show_impact("实弹！", "%s 倒下" % name, CrooksTheme.BLOOD_DANGER, 1.5)`；空枪时调 `sfx.play("relief", -4.0)` + `world.set_mood(shooter_id, "smug", 1.5)`。
3. **情绪与桌面反馈**：
   - AI 思考买盒时给当前买家设 `world.set_mood(buyer_id, "consider", 1.8)`；买到炸弹坑人成功时给掌柜设 `world.set_mood(merchant_id, "smug", 2.2)`。
   - 推盒换手用 `sfx.play("box_slide")`；发动千术牌调 `world.trigger_card_flick("PEEK"/"SWAP")` + `sfx.play("card_flick")`；进入 `SNIPE_TARGET` 调 `sfx.play("tension_drone", -2.0)` + `cinema_banner.show_impact("借刀杀人！", "选择一名对手立刻开枪", CrooksTheme.BLOOD_DANGER, 1.4)`。
   - 胜局进入 `GAME_OVER` 时播放 `sfx.play("victory", -2.0)`；返回标题或重开时调 `tension_vignette.reset_effects()`。
4. **QA 回归重点**：在 InstaBox 临时云机上跑通 `test_game_core.gd`、`test_ui_layout.gd`（覆盖 `1280x720`、`1600x900`、`1920x1080` 与 `RentOverlay` 4 人摊牌、`CinemaBanner.show_impact`、`TensionVignette.trigger_death_burst`）以及 `Main.tscn` 零报错编译检查，并检查零 Emoji / 零 ASCII 伪控件。
