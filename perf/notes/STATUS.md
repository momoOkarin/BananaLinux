# 现状记录（2026-12-20 04:10，整理工程时写）

这份是“现在东西都在哪、做到哪、还差什么”的清单。细节数据在 `SUMMARY.md`（中文总结）和 BananaDS 的 `docs/PERF.md` 里。

## 1. 交付物

| | |
|---|---|
| **更新包（最新）** | `E:\bananaos\output\zjz-cn-0.8.0.6\banana-rgds-plus-0.8.0.6.update.tar`，214,190,080 字节，sha256 `ebf5f82cd3c8043de755094761ba6b4b904597ac6caee9ab932d246b88c02703`；同目录 `SHA256SUMS-rgds-plus.txt`、`PGO-build-notes.txt`、`bananads.syms`（未剥离符号）、`zjz-cn-0.8.0.6-source.patch` |
| 包里的二进制 | `final`：未剥离 `6aa203c88b2aef0802e9cfa517ebd17a82784ac2d30214573fbf5f5d4094c16d`，剥离后 `83c044e88acf4ced39fee571db29db21af0aed9fda1b5f5b3821a6efc6b924d1`（`perf/push/final` 还留着一份） |
| 它的源 | Buildroot 补丁 0018–0037 = `.ref/bds-perf` 分支 `rel`（2878753）。melonDS 不变 |
| 已验证 | qemu：宝可梦白与参考哈希一致；两个捕获游戏开关 `render.cap_native` 的内存/显存/声音/截图逐字节相同；不上屏帧、读档相同。真机：宝可梦白快进 45 秒声音采样（5,898,240 字节）和 34 个 3D 校验和窗口与 0.8.0.4 一致；六个游戏从开机起的声音采样与 0.8.0.4 一致；`render.cap_verify` 131,072 行 0 差异 |
| 已知问题 | (1) 塞尔达幻影沙漏的画面在清楚和模糊之间交替（§3.1）；(2) 计数器只显示一个数时没有 “FPS” 字样（§3.2） |
| 旧包 | `zjz-cn-0.8.0.5`（二进制 `fps3`，补丁 0018–0032）、`zjz-cn-0.8.0.4`、0.8.0.1–0.8.0.3（更早的轮次）。都在 `E:\bananaos\output\`，没有删 |

## 2. 代码在哪里

| 位置 | 分支/提交 | 内容 |
|---|---|---|
| `.ref/bds-perf`（BananaDS，SuperDrastic 的 worktree） | `rel` = 2878753 | 0.8.0.6 第一版的源：0.8.0.5 的 16 个提交 + 4 个（`1e4cf2a` 捕获行原生绘制、`bc07287` 快进时不帮忙画 3D、`a95f9f9` 计数器去卡片、`2878753` PERF.md） |
| 同上 | `capture` = 035b6bc | `rel` 之上 3 个**还没验证、没进包**的提交：`ecc4deb` 计数器两个数永远在 + 数字固定格宽（主机测试通过，真机画面在抓帧里见过 “43 FPS  emu 43”）；`7523ef0` 测试设施（`kms.frame_dump_at/_seq/_every`、`render.cap_log`）；`035b6bc` PERF.md 更正 |
| 同上 | 其它分支（都没合并） | `exp-micro`、`perf-lin-full`（微优化，实测无收益）；`perf-2dcache`、`perf-core-b`（26c6a70 是整理时存的 WIP：`core.rtc_lazy`，不精确）、`perf-cpushader`（1ad043b WIP：`kms.color_cpu` 没写完，774 行）、`perf-gengis2`、`perf-jit-b`、`perf-lin`、`perf-lin-old`、`ffdraw`、`ffdraw-old`、`perf` |
| `.ref/melonDS-perf` | `base` = a8a01274 | BananaDS 的 75 个 melonDS 补丁之后的树（本地有一处未提交的 `src/GPU_Soft.h` friend 声明，增量构建用） |
| `.ref/melonDS` | `perf-core`（fade749b WIP）、`perf-jit`（6864ef46 WIP） | 整理时把 worktree 里未提交的改动存成提交；worktree 已移除，分支还在 |
| `.ref/melonDS-work` | `work/left-20261220` = 313d97f0 | 早期的一个独立克隆（补丁以未提交改动的形式留着）；已存成提交，目录保留（30 MB） |
| `.ref/bds-work`、`.ref/bds-fresh` | 分支 `work`、`verify` | 0.8.0.4 那一轮的独立克隆，有自己的历史；没动 |
| `E:\bananaos`（固件仓） | `ff-sound` = b545ddf8 | 补丁 0018–0037（重新生成，只有编号从 /33 变成 /37）+ `docs/EMULATORS.md`。**本地提交，未推送**（之前的 fbd10d6b 已推送） |
| `.ref/BananaLinux-zjz` | `ff-sound-cn` | 补丁 0018–0037 和 EMULATORS.md 已放进去，暂存未提交（出包脚本用它生成 source.patch） |
| GitHub `qianjinqiu/BananaLinux` | `ff-sound` fbd10d6b、`perf/ff-round` 5fc9ca83 | 都是 12-19 的状态；12-20 的全部**未推送**（见 §6） |

## 3. 没解决的问题

### 3.1 塞尔达幻影沙漏：画面一会儿清楚一会儿模糊（你 12-20 的反馈）

**已确认的事实**（`perf/seqcap.sh` 抓上屏帧 + `seqmetric.py`；记录在 `checks/zelda-demo-frames-20261220.txt`，图片在 `checks/zelda-frames/`）：
- 演示的海鸥场景（开机 26 秒起）里，上屏的帧有两种：3D 按 4x 画的（海鸥、旗子边缘平滑），和**整幅 4×4 方块**的——那是游戏把自己捕获下来的拷贝显示出来（256 像素铺满 1024）。真机上两种都是原生分辨率，看不出差别；4x 下就露出来。
- 22–25 秒：连续 60 帧全是清楚的。26–46 秒：每 8 个刷新取一帧，60 帧里 19 帧是方块的，成段出现（每段 0.3–1.3 秒），其余清楚。
- 0.8.0.5 里这种帧强制每帧上屏，游戏以 38.8 帧/秒跑。如果游戏是逐帧交替的，那时两种帧各占一半（约 19 Hz 的交替；这是按假设推的，没有在 0.8.0.5 上实测）。0.8.0.6 里常速自动跳帧（这段场景 57 帧模拟、31 帧上屏），所以会“一段时间偏一种”。

**还没确认的**：游戏是逐帧交替两种画面（那么跳帧隔一帧丢一帧就会让某一种连着出现），还是它自己按较慢的节奏切换。`render.cap_log=on`（每帧一行：DISPCNT、3D 层开/关、捕获状态、这一帧画没画）已经在 `capture` 分支里，**还没跑过**（上次那条命令被中断，脚本当时也还没把 `EXTRA` 传进去；现在 `seqcap.sh` 已修好）。

**可选的处理，都要你拿主意**（各有代价）：
1. 捕获类游戏常速下不跳帧（每帧都上屏）：交替变成均匀的约 25 Hz 混合，最重场景的速度从 57 掉向 50 左右。
2. 游戏显示捕获拷贝时，用我们留着的 4x 原图代替（画面不再是游戏写的那份像素；模拟本身不变）：画面始终清楚，但要写、要验证，个别游戏可能出错。
3. 这个游戏的 3D 分辨率设成 2x（已有每游戏分辨率设置）：差别变小。
4. 不处理（游戏本身的行为）。

### 3.2 计数器的标签

已改（`capture` 分支 `ecc4deb`）：两个数、两个标签永远在——`30 FPS  emu 60`、`60 FPS  emu 60`、`73 FPS  emu 147  >> 3x`；每个数字占固定的格宽，后面的字不会随数字宽窄抖动。主机测试通过；真机上在抓帧的画面里见过。**还差**：专门的真机截图确认 → 合入 `rel` → 重新生成补丁 → 重新出包。

### 3.3 已经做过决定、不用再碰的

- `render.gengis_wake=3`：两次结果互相矛盾，保持 1。`render.gengis_help=0` 在常速下慢 8–20%，常速保持帮忙；快进下不帮忙（已做成默认 `render.gengis_ff_help=0`）。
- GPU 画 3D：实测 Mali-G52 在 4x 下贴着上限、读回一帧要 130 ms、固件没有 Vulkan，建议不做（`gamma.md`）。
- 模拟线程的微优化：叠加快不到 1%，不发布。`jit.budget` 崩溃；`core.rtc_lazy` 不精确；`kms.color_cpu` 没写完。
- 捕获推迟（把塞尔达最重场景的常速从 49–55 修到 60）：约一天的工作，快进收益小，没有做。

## 4. 文档索引

| 文件 | 内容 |
|---|---|
| `SUMMARY.md` | 这一轮的中文总结（§3.7 是 12-20 的捕获类游戏和计数器） |
| `STATUS.md` | 本文件 |
| `capture.md` | 捕获类游戏的分析（方案 A/B/C）和做了什么 |
| `gamma.md` | GammaOS / DraStic / GPU 3D 的调研结论（细节在 `gamma-drastic.md`、`gamma-gpu.md`，参考资料 `gamma-ref/`） |
| `perf-section.md` → BananaDS `docs/PERF.md` “Fast-forward at 4x” 一节；`capture-section.md` → “Games that capture the display” 一节 | 由 `perf/perf-doc.py` 写入 |
| `impl-*.md`、`BRIEF.md`、`ff-pipeline.md`、`gengis.md`、`2d-shader.md`、`jit.md`、`core.md` | 更早的分析和实现报告 |
| `checks/` | 检查记录（塞尔达演示逐帧的分析和图片在这里） |

## 5. 工具索引（`perf/`）

- 构建：`build.sh`（交叉编译）、`build-push.sh`（调试构建，直接进 `push/`）、`integ-check.sh`（宝可梦白参考哈希）、`final-build.sh`（构建 + 全部 qemu 检查）。
- qemu 检查：`qemu-cap-all.sh`、`-more.sh`、`-pics.sh`、`-check.sh`。
- 真机：`dev.sh` + `kit/dev-run.sh`（一次运行）、`queue7b.sh`（六游戏回归）、`queue12.sh`（计数器画面）、`queue15.sh`（捕获类游戏）、`queue16*.sh`、`queue17.sh` + `ftsum.py`（按模拟帧号对齐的比较）、`seqcap.sh` + `seqmetric.py`（逐帧抓上屏画面）、`validate.sh`（声音 + 校验和）、`final-device.sh`（最终版的全部真机检查）。
- GPU：`gpubench.c`、`gpubench-build.sh`、`gpubench-run.sh`。
- 出包：`package-0806.sh`、`package-run.sh`/`package-run6.sh`、`notes-0806.txt`；补丁：`mk-bds-patches.sh`、`install-patches.sh`；文档：`perf-doc.py`；GitHub：`gh-api.py`、`mk-perf-branch.sh`、`gh-askpass.bat`。
- 整理：`tidy-20261220.sh`（E 盘）、`wsl-tidy.sh`（WSL）、`kit-tidy.sh`（掌机）。

**真机测试前必须做的两件事**（ kit 瘦身后）：
1. 测试 ROM 要重新推：`scp ../roms/regress/<game>.nds root@192.168.5.12:/data/bananads/prof/roms/`（`queue7b.sh`、`queue15.sh` 会自己推；`seqcap.sh` 现在也会）。
2. 跑宝可梦白之前恢复 kit 里的存档副本：`ssh … 'cat > "/data/bananads/prof/saves/P Pokemon Gen5 白(RPG).sav"' < .ref/roms/saves/white.sav`（`final-device.sh` 里有这一步；单独跑 `validate.sh` 时别忘）。用别的游戏顶着白的路径跑时，必须传那个游戏自己的空存档/状态目录（`queue15.sh`、`queue16*.sh`、`seqcap.sh` 都传了）。

## 6. 待办

1. **推送**（需要 GitHub token——之前那个不在我的上下文里，环境变量里也没有）。一条命令：
   `GH_USER=qianjinqiu GH_TOKEN=<token> bash .ref/perf/push-all.sh`（`GIT_ASKPASS=…`、代理、force-with-lease 都在脚本里）。它推三样：
   - `E:\bananaos` 的 `ff-sound`：1 个提交（b545ddf8，补丁 0018–0037 + EMULATORS.md）；
   - `perf/ff-round`：`mk-perf-branch.sh` 重建（README 已补这一轮的工具），再 force-with-lease 推（旧 sha 5fc9ca83）；
   - `.ref/bds-perf` 的 `capture` 分支没有远端可推（SuperDrastic 没有 fork），代码靠 Buildroot 补丁带走；要推的话先建
     `https://github.com/qianjinqiu/SuperDrastic`。
   那个 token 在聊天里贴过，建议用完就撤销重建。
2. 塞尔达交替画面：跑一次 `BIN=<调试构建> GAME=zeldaph AT=27000 N=80 EVERY=3 EXTRA="render.cap_log=on" bash seqcap.sh`，看逐帧日志；然后按 §3.1 的选项定方案。
3. 计数器：真机截图 → `capture` 合入 `rel` → `mk-bds-patches.sh` + `install-patches.sh` → `E:\bananaos` 提交。
4. 重新出包（0.8.0.6 第二版或 0.8.0.7）：`final-build.sh` → `final-device.sh` → `package-run6.sh`（版本号要改）。

## 7. 这次整理做了什么

- 未提交的改动全部存成提交：`capture` 分支 2 个（之后又 1 个文档更正）；`perf-core-b`、`perf-cpushader`、melonDS 的 `perf-core`、`perf-jit` 各一个 WIP 提交；`melonDS-work` 存到 `work/left-20261220`。
- worktree：移除了 8 个干净的（SuperDrastic：`bds-2dcache`、`bds-ffdraw`、`bds-gengis2`、`bds-jit`、`bds-core`、`bds-cpushader`；melonDS：`melonDS-core`、`melonDS-jit`），分支都在。现在 SuperDrastic 只剩 `bds-perf`，melonDS 只剩 `melonDS-perf`。
- 瘦身（删掉的都是可以重新生成的）：

| | 之前 | 之后 | 删了什么 |
|---|---|---|---|
| `E:\bananaos\.ref` | 3.4 GB | 1.3 GB | 抓帧的原始帧（约 0.9 GB，留下缩略图、分析数据、4 张图）；中间构建的声音采样和原始画面；`push/` 里 37 个被取代的二进制（留 `baseline`/0.8.0.4、`fps3`/0.8.0.5、`final`/0.8.0.6）；一次性脚本；GammaOS 的两个克隆（文档存到 `notes/perf/gamma-ref/`）；上游发行包压缩档（204 MB）；4 个不再用的测试 ROM 副本 |
| WSL `~/ffwork` | 3.8 GB | 451 MB | 解压的 rootfs、出包的中间产物和校验解压、qemu 的图片转储、各旧分支的构建目录、早期的构建目录（留 `base/`、`ui/`、`bds-a64-verify/`、`perf/base-pgo`、PGO 配置） |
| 掌机 `/data/bananads/prof` | 553 MB | 87 MB | 6 个测试 ROM、测试二进制、运行输出、各游戏的临时存档目录、`/dev/shm` 里的帧。留 `dev-run.sh`、`golden/`、`keyin/`、`logs/`、`walk.txt`。你的真实存档和即时存档没碰（时间戳还是 12-19 05:33） |

  `.ref` 里剩下的大头：`roms/` 624 MB（你的宝可梦白 ROM 副本 256 MB——qemu 检查要用；六个回归测试 ROM 291 MB——`pick-roms.py` 能从 `E:\Download\NDS` 重新解出来；你的存档和状态副本 59 MB）、`BananaLinux-zjz` 118 MB、`wsl` 94 MB（早期轮次的头文件和构建）、`bootlin` 88 MB（工具链安装包）。
  没删、你可以自己定的：`E:\bananaos\output\` 里 0.8.0.1–0.8.0.4 的旧更新包（每个约 214 MB）。

## 8. 这一轮里的事故（续 `SUMMARY.md` §9）

7. `queue15.sh` 的第一次运行把宝可梦白当成了测试游戏（按 ROM 路径加载了白的恢复状态）：已修，规则见 §5。
8. PERF.md 里 150 秒快进的温度描述写错过（写成“只碰了一次温度墙”），核对时间线后更正（`capture` 分支 `035b6bc`）：实际是第 54 秒起到 70.6 °C，冷却状态持续开了 43 秒，其中 15 秒降到 1416 MHz。
9. 一次 `seqcap.sh` 被中断后掌机上的运行照常跑完并自己收尾，没有残留挂载。
