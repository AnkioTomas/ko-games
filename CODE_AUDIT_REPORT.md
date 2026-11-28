# `games.koplugin` 代码审计报告

审计基线：`7bef361`，`2026-11-28`。范围为 `games.koplugin/` 的 73 个非 l10n 源文件，约 12361 行；检查了宿主关屏/启动、存档与纪录、首次引导、自动更新 TTL、实时定时器、接龙三件套、入口 `pcall` 与大厅状态。以下是有证据的发现，不声称逐行形式化验证。本次仅生成报告，未修改业务代码。

跑过：`luajit spec/run.lua` → **150 tests passed**。stub host 的 `closeScreen` 只清 `H.view`，**不复现**生产路径里 `w.on_close = nil` 的行为；关屏泄漏、intro nextTick、flush 失败均无对应用例。

## 需求理解

找出重复实现、单行转发、无效防御代码和可能破坏现有行为的 bug，并给出最小、兼容的修正顺序。

## 核心判断

**值得做。** 最严重的真实问题不是风格，而是 **关屏与会话生命周期脱钩**：`closeScreen` / `hostFor` 关掉 UI 却不 `stop` 定时器游戏，旧局继续 tick / render / persist。

## 关键问题

* **数据结构：** 游戏存活靠 `view.on_close → ctx.on_closed → game.stop`；`closeScreen` 切断这条链却假装关干净了。`help_seen` 与「开始=reset」是两份互相打架的引导状态。
* **复杂度：** 七份近逐字的 `halt`/`arm`，三份接龙牌面工具已轻微分叉（`UNDO_CAP`、scale）。
* **最大风险：** 从首页/菜单切游戏或开大厅时，旧实时局在后台写脏存档、盖住新界面。

## 详细发现

### 一、重复实现，优先处理

1. **[P2] 七个实时游戏各拷一份 `halt`/`arm`（及 pause 族），停表条件已分叉。** [`snake/main.lua`](games.koplugin/kogames/games/snake/main.lua#L74) / [`dino`](games.koplugin/kogames/games/dino/main.lua#L174) / [`flappy`](games.koplugin/kogames/games/flappy/main.lua#L85) / [`breakout`](games.koplugin/kogames/games/breakout/main.lua#L147) / [`tetris`](games.koplugin/kogames/games/tetris/main.lua#L159) / [`mario`](games.koplugin/kogames/games/mario/main.lua#L168) / [`goldminer`](games.koplugin/kogames/games/goldminer/main.lua#L239) 正文同为 `token+1` + `unschedule`；goldminer 额外看 `s.cleared`，间隔来源各异。再修关屏泄漏时七处都要碰。
最小方案：薄模块 `kogames/ticker.lua` 返回 `{ halt, arm, pause, resume, stop }`，各游戏只传间隔与 `shouldRun`。不要 TickManager。

2. **[P2] 接龙三件套 `rank`/`suit`/`red`/`copy`/`push`/`cardCell` 近逐字，且已分叉。** [`klondike`](games.koplugin/kogames/games/klondike/main.lua#L9) / [`freecell`](games.koplugin/kogames/games/freecell/main.lua#L9) `UNDO_CAP=200`；[`spider`](games.koplugin/kogames/games/spider/main.lua#L9) 为 `100`；`cardCell` scale 0.4 vs 0.42；freecell 的 `red` 无 `math.abs`。
最小方案：`kogames/solcards.lua` 导出共用函数；三局 `require`。不要 SolitaireService。

3. **[P2] 接龙通关壳 `finish`/`done` 三份同构。** klondike / freecell / spider：记 best → notify → 清选中 → persist → render；spider 纪录键已带 `suits`。
最小方案：若已有 `solcards`，顺带一个本地闭包工厂传不同 key；别上 Manager。

4. **[P2] `package.path` 引导三处拷贝。** [`main.lua`](games.koplugin/main.lua#L7) / [`moon_source.lua`](games.koplugin/moon_source.lua#L6) / [`_meta.lua`](games.koplugin/_meta.lua#L1)；[`update.lua`](games.koplugin/kogames/update.lua#L23) 另用正则取插件根。
最小方案：极小 `kogames/bootstrap.lua` 只做 path 注入 + `pluginDir()`。

5. **[P3] 月读扩展 ID `"ext.kogames"` 两处常量。** [`moon_source.lua`](games.koplugin/moon_source.lua#L12) 与 [`update.lua`](games.koplugin/kogames/update.lua#L13)。未分叉，改名必须两边齐动。
最小方案：单常量模块或挂在 `version` 旁；两处 `require`。

**故意共享（好复用，不算重复）：** `cardrules.lua` + `trick.lua`（斗地主/跑得快）；`host/moon` 继承 `koreader`；`storage` + `ctx` 统一存档。接龙牌编码与 `cardrules` 是两套契约，禁止硬合并。棋类 AI（gomoku/connect4、chess/xiangqi）未到三次同构，先别抽。

### 二、单行包装与空层

6. **[P3] 死代码：`Lobby:close` 与只写不读的 `Lobby.current`。** [`lobby.lua`](games.koplugin/kogames/lobby.lua#L17) 赋值、[`#L63`](games.koplugin/kogames/lobby.lua#L63) 清理、[`#L71`](games.koplugin/kogames/lobby.lua#L71) `close`。全仓库无 `Lobby:close` / 读取 `Lobby.current` 的调用方。
最小方案：删 `close`、删 `Lobby.current` 赋值与 `on_close` 清理。调用点结论：**零调用 → 可删**。

7. **[P3] 死代码：`storage._reset`。** [`storage.lua`](games.koplugin/kogames/storage.lua#L33)。零调用，像未写完的测试钩子。
最小方案：删；若马上补测再保留。

8. **[P3] 可内联：`Update.version`。** [`update.lua`](games.koplugin/kogames/update.lua#L25) 仅 `return require("kogames.version")`。调用方：`moon_source` + 本文件。
最小方案：调用处直接 `require("kogames.version")`。非必须。

9. **[P3] 可内联：`Host:_store`。** [`koreader.lua`](games.koplugin/kogames/host/koreader.lua#L41) 仅转发 `storage.open()`，仅本文件四次使用。
最小方案：内联；保留也无新抽象层。

**KEEP（不是垃圾）：** `Ctx:notify` / `load` / `save`（游戏门面，大量调用）；`GameScreen.open`（避开 `InputContainer:new` 冲突）；`launcher.M.open`（`hostFor` 有关屏副作用）；`host/moon` 覆写 `notify`；`Interface.check`。

### 三、无效防御及吞错

10. **[P1] 入口 `pcall` 吞掉启动失败，用户点击无反应。** [`main.lua`](games.koplugin/main.lua#L41) `go` 里 `pcall(fn)`；[`moon_source.lua`](games.koplugin/moon_source.lua#L39) `pcall(L.play, …)`、[`#L111`](games.koplugin/moon_source.lua#L111) `pcall(openLobby)`。契约是插件内部路径，失败应暴露。
最小方案：去掉 `pcall`，或失败后 `notify`/`InfoMessage` 再传播。保留菜单 `close_callback`。

11. **[P1] `pcall(buildShelf)` 失败后静默空标签页。** [`main.lua`](games.koplugin/main.lua#L66)。shelf/图标异常时 TouchMenu 仍显示空白占位。
最小方案：去掉外层 `pcall`；若怕拖垮菜单，至少显示一行错误文本。

12. **[P2] `pcall(M.pinned)` 把宿主错误变成空列表。** [`launcher.lua`](games.koplugin/kogames/launcher.lua#L36)。失败时首页变成「未置顶热门补齐」，像功能正常。
最小方案：直接 `local out = M.pinned(kind)`；`getSetting` 已有默认 `{}`。

13. **[P2] 外层 `pcall(autoCheck)` 多余。** [`moon_source.lua`](games.koplugin/moon_source.lua#L32)。模块加载错误与「今日已查过」不可区分。网络失败静默可留在 `autoCheck` 内。
最小方案：删外层 `pcall`。

14. **[P3] `Registry.all` 对内部 `require` 做 pcall 且无日志。** [`registry.lua`](games.koplugin/kogames/registry.lua#L22)。注释写明坏游戏隐藏——策略 KEEP；至少 `print`/`logger` 失败原因，别当成功。

**KEEP（必要防御）：** `update` 的 json/网络/校验；`storage.mkdirp` 的 util/lfs 回落；moon Toast→InfoMessage；`ui/screen` Theme/`loadIcon`；`main` `registerIcon`；`l10n` gettext；损坏存档的 `saved and saved.state`。

### 四、可能存在的 bug，按影响排序

15. **[P1，代码路径明确] `closeScreen` 丢弃 `on_close`，定时器游戏退出后仍在跑。** [`koreader.lua`](games.koplugin/kogames/host/koreader.lua#L25) 先 `w.on_close = nil` 再 `UIManager:close`；[`launcher.lua`](games.koplugin/kogames/launcher.lua#L8) `hostFor` 对所有 host 调 `closeScreen`。`Registry.launch` 把 `game.stop` 挂在 [`ctx.on_closed`](games.koplugin/kogames/registry.lua#L43)；`Ctx:exit` 会调，`closeScreen` 不会。
触发：首页/菜单 `L.play` 开一局实时游戏后，再 `L.open` 或再 `L.play` 另一局。
用户可见：旧局继续 tick/render 盖住大厅；继续 `persist` 写脏存档；可能后台弹「新纪录」。
最小方案：`closeScreen` 先取出并调用 `on_close`，再清空、再关屏；或 `hostFor` 关屏前显式 stop。
要补的测试：clockHost：`play(snake)` → `open(lobby)` / `play(tetris)` 后 pending==0 且 snake 不再 render。影响：snake/dino/flappy/breakout/tetris/mario/goldminer。

16. **[P1，代码路径明确] 首次引导 `nextTick(showSettings/showHelp)` 在返回后仍触发。** [`screen.lua`](games.koplugin/kogames/ui/screen.lua#L570)；intro 里 [`on_pause`→`render_game`](games.koplugin/kogames/ui/screen.lua#L754) 可再次 `showScreen`。
触发：首次进入带 settings/help 的游戏，在 nextTick 前按返回。
用户可见：已回大厅后游戏/设置弹窗又弹回来。
最小方案：回调前检查 `host.widget == self`（或 generation）；关屏取消 pending intro。
要补的测试：无 `help_seen` → start → 立即 exit → 推进 nextTick → 仍是大厅。

17. **[P1，代码路径明确] 首次引导「开始」无条件 `st.reset()`，可毁掉已恢复存档。** [`screen.lua`](games.koplugin/kogames/ui/screen.lua#L800)；[`ctx.lua`](games.koplugin/kogames/ctx.lua#L42) 在有 settings 时把首次变成 `settings_now`。现有用例 [`help.lua`](spec/cases/help.lua#L13) 明确断言「reset on start」，覆盖的是无存档首次路径；**未覆盖**「有 `state_*`、无 `help_seen_*`」（升级/设置丢失）路径。
触发：`start()` 已 load 中盘存档 → 首次 intro → 用户点「开始」。
用户可见：进度被 `newGame` 清掉并 persist。
最小方案：intro「开始」仅关弹窗并 resume；开新局单独按钮；或仅在无存档时绑 `reset`。修时须改/补 `help.lua` 契约，避免假绿。

18. **[P2，代码路径明确] `help_seen` 在展示/确认前就写成 true。** [`ctx.lua`](games.koplugin/kogames/ctx.lua#L34)。外点关闭、BUG-16 竞态、进程早杀 → 玩法说明永久跳过。
最小方案：仅在用户点「开始」/关闭帮助后写。

19. **[P2，代码路径明确] `Update.autoCheck` 进程旗抢在 TTL/网络之前。** [`update.lua`](games.koplugin/kogames/update.lua#L342)：`autoChecked=true` 在间隔与 `isConnected` 判断之前；离线返回后同进程不再重试，与「每天最多一次」文案不符。
最小方案：仅在已发起检查或成功写入 `last_checked_at` 后设旗；离线/错误允许稍后重试。

20. **[P2，代码路径明确] `flush` 失败仍当成功（UI 与磁盘脱钩）。** [`koreader.lua`](games.koplugin/kogames/host/koreader.lua#L45) 忽略 `flush` 返回值；[`Ctx:record`](games.koplugin/kogames/ctx.lua#L72) 在 `save` 后固定 `return true`。未在本机注入 IO 故障复现。
触发：磁盘满/只读时任意 save/record/setSetting。
用户可见：Toast「新纪录」后重启丢失；`help_seen` 也可能以为写上了。
最小方案：检查 `flush`；失败则 `record` 返回 false；调用方勿在失败时 notify。

21. **[P3，代码路径明确] `showScreen` 替换旧 widget 时不走 `GameScreen:onClose`。** [`koreader.lua`](games.koplugin/kogames/host/koreader.lua#L13) `UIManager:close(old)` 不调旧屏 `on_close`；大厅进游戏后 [`Lobby.current`](games.koplugin/kogames/lobby.lua#L17) 残留。当前仓库几乎无人读 `Lobby.current`；与 #15 同类契约问题，从大厅返回路径因 `Ctx:exit` 先 `stop` 而幸免。
最小方案：修 #15/#6 时一并理清「替换是否应调旧 on_close」。

## Linus 式方案

1. 先修 P1：`closeScreen` 必须触发会话结束（`on_close`/`stop`）；intro nextTick 绑定仍在前台的 widget；「开始」≠ 无条件 `newGame`（有存档时）。
2. 用测试钉住：launcher 切换停表、intro 竞态、有存档首次引导、flush 失败、离线 autoCheck 重试。再消除已确认的逐字重复（ticker → solcards → bootstrap）。
3. 删除确认无调用的 `Lobby:close` / `_reset`；入口吞错 `pcall` 改为失败可见。不要为去重引入 Service/Manager/Factory。
4. `help_seen` / `autoChecked` / `flush` 与真实成功对齐。

## 代码检查

**语法：** ✅ `luajit spec/run.lua` 150 通过；未跑 KOReader/月读真机路径。

**逻辑：** ⚠️ 关屏≠停会话；intro 成功与存档保全脱钩；自动更新进程旗与 TTL 脱钩；`flush` 错误路径未闭环。

**兼容性：** ✅ 本次未改代码。修复时必须保持：`host` 方法表、`view` 契约、`state_<id>` / `setting_*` 键、月读 `ext.kogames`、游戏 `new(ctx)`/`start`/`stop` 模块路径、现有 150 个用例的对外行为（改 intro「开始」语义须同步改 `help.lua`）。

验证记录：`luajit spec/run.lua` → 150 passed。复现手段：#15–#19、#10–#13 为代码路径审计；#20 待 stub `flush→false`；#17 升级/无 `help_seen`+有存档路径待补测。spec host **未**模拟生产 `closeScreen` 清 `on_close`。

## 过度设计

**🟢 极简**

框架层（host/ctx/registry/screen）直接、清晰；局部重复（七份 ticker、三份接龙工具）越界，但尚未堆 Service/Manager。问题是契约断裂，不是过度抽象。

## 冗余

* **无意义函数：** `Lobby:close`；`storage._reset`；可内联的 `Update.version`、`Host:_store`
* **无意义类：** 未发现
* **无意义抽象：** 未发现（无空 Service/Manager 层）
* **无意义判空：** 未发现系统性契约内二次判空
* **无意义转换：** 未发现（UI `tostring` 属画布需要）
* **无意义异常处理：** 入口/shelf/`picks`/`autoCheck` 外层吞错 `pcall`（见 #10–#13）
* **可删除代码：** 约几十行死转发 + 七/三份重复中可收敛的正文；修 P1 主要是改错误短路，不是加层

## 致命问题

**关屏路径与会话生命周期脱钩。** `closeScreen`/`hostFor` 以为关了 UI 就结束了游戏；定时器游戏证明那是假的。再叠加首次引导 nextTick 与「开始=重置」，用户侧就是：退不干净、存档被吞。

## 最终结论

**需要修改**

修正顺序：P1 关屏 stop（#15）→ intro nextTick 取消（#16）→ 「开始」与存档保全（#17，同步测约）→ 入口吞错可见（#10–#12）→ `help_seen`/`autoChecked`/`flush`（#18–#20）→ 有限去重 ticker/solcards/bootstrap（#1–#4）。单行包装只删无调用且非兼容入口的（#6–#7）。
