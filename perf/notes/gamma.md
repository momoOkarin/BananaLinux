# Gamma（GammaOS）是怎么做的，对 BananaDS 有什么用（2026-12-20）

起因：你问“游戏逻辑层和画面层解耦了吗”，又说“能从 gamma 那里看下怎么做的吗，没有源码的话反编译看下”。
两份带行号的详细报告在 `gamma-drastic.md`（DraStic）和 `gamma-gpu.md`（GPU 3D）；这里是要点和结论。

## 1. Gamma 是什么

Gamma = **GammaOS**（作者 TheGammaSqueeze），安卓定制固件，支持 RG DS / RG DS Plus。它带两个 DS 模拟器：

| | 内核 | 3D 画在哪 | 源码 |
|---|---|---|---|
| DraStic Nano | Exophase 的 DraStic r2.6.0.4a（闭源），系统直接拉起 | CPU 光栅化（3 个工作线程）；GammaOS 1.4.2 起加了 GPU 路径（1x/2x） | 内核闭源；**反编译资料是现成的**：`lualiliu/drastic`（Linux 版的 Ghidra 反编译，30 万行 C，GammaOS 作者 fork 了它）、GammaOS 作者自己的 `drastic-android-mod`（安卓版 .so 的完整反汇编和逆向笔记） |
| melonds-nano | melonDS | **GammaOS 自己写的 Vulkan 渲染器**，4x，“只对赶不上的帧降一档” | **没有公开**（作者 129 个公开仓库里没有；官网写 “Some parts are not open”） |

所以“反编译看”这一步别人已经做了大半：DraStic 读反编译源码就够了；GammaOS 的 GPU 渲染器拿不到，只能看它的
文档描述和一个最接近的公开实现。

材料在 `.ref/gamma/`（只读克隆，没有运行其中任何东西）。

## 2. DraStic 内核的做法（`gamma-drastic.md`，行号指 `source_ref.cpp`）

**线程**：模拟线程（两个 CPU、事件、DMA；第 192 行画 A 引擎整帧、上屏、等 3D、换多边形表；第 215 行节拍、跳帧
决定、启动 3D）；2D-B 线程（第 192 行被叫醒，画 B 引擎整帧）；3D 线程（第 215 行被叫醒）；3 个 3D 工作线程
（只有隐藏配置项打开时才用）。

**一帧的流程**：
- 第 263→0 行 `start_frame`：锁存 DISPCAPCNT、按跳帧决定设屏幕指针、清事件游标。
- 第 0–191 行：游戏对寄存器、调色板、OAM 的写入不立即生效，记成事件（每条 12 字节，带 VCOUNT 行号）；**显存是
  共享的，不记录**。平时什么都不画。
- 第 192 行 `update_frame`：A 引擎 0–191 行一次画完（**捕获顺手在这里做**），同时 B 引擎在另一个线程上画；等 B 引擎；
  清 DISPCAPCNT 的 bit 31；上屏；等 3D 线程空闲；换多边形表。
- 第 215 行：按目标速度睡觉 + 跳帧决定，然后 3D 在别的线程上光栅化（不线程化时就在模拟线程上画）。

**它快在捕获类游戏里的原因**：捕获是整帧批量渲染的副产品，在那一行本来就合成好了的地方顺手转成 15 位写进显存，
**从不强制逐行渲染，从不等 3D**。代价：游戏要到第 192 行之后才能读到捕获结果；跳帧的帧捕获会丢（除非
`safe_frameskip`）。

**模拟线程会阻塞的地方**：等 B 引擎线程；SDL 上屏；等 3D（仅线程化 3D 时）；第 215 行的节拍睡觉。

**不逐行精确的地方**：显存内容和 bank 映射对每一行都是帧末的；事件按行应用、在那一行画完之后；合成用的 3D 是上一帧
的多边形表（线程化 3D 时更早一帧）；跳帧的帧丢掉 3D；HBlank DMA 时序 4 不执行；两个游戏有专用补丁。

**对我之前判断的一处更正**：我以为“某个配置位为 1 才逐行画”，那个位其实是 A 引擎 DISPCNT 的 bit 17（显示模式 2/3：
直接显示 VRAM 或主内存里的画面）——游戏自己提供像素，所以必须逐行画。按游戏码强制逐行画的只有一个游戏
（Florist Shop）。

## 3. GammaOS 自己加的：3D 画到 GPU 上（`gamma-gpu.md` §B2）

GammaOS 文档的原话（`wiki.gammaos.net`）：
- melonds-nano：“its own Vulkan renderer”，“3D resolution up to 8x”，“holds 60 frames per second at four times the DS
  resolution, stepping down only for the frames that would otherwise miss, and straight back up”。1.5.1 加了
  “Close Polygon Seams”（3D 地图瓷砖之间的缝——GPU 高分辨率渲染的经典瑕疵）和 “Accuracy: Accurate or Fast”。
- DraStic-nano 的 GPU 3D：“The 3D layer is shown one frame late (two on the heaviest frames) to keep a steady frame
  rate.”；分辨率只有 1x/2x；“If the GPU renderer cannot keep up with a scene, DraStic Nano drops back to the CPU
  renderer for the rest of session”。1.4.3：“The GPU path now walks each polygon's spans exactly the way DraStic does”。
  也就是说：**像素只有 4x 四分之一的 GPU 渲染器，仍然要一帧的余量，还要 CPU 兜底。**
- 更新日志里是一长串逐游戏的修正（Mario Kart DS、Pokemon White 2、GTA、Mario and Luigi、Hotel Dusk 的捕获越界……）。

最接近的公开实现：**WatermelonDS**（SapphireRhodonite，GPL-3.0）的 Vulkan 渲染器（`GPU3D_Vulkan.cpp`，1.6 万行）：
片元着色器用 DS 自己的位宽做整数颜色运算，深度用 `gl_FragDepth`，描边/雾/阴影走单独的 pass，三个在飞的渲染上下文；
它**能给 CPU 合成器供行**（`GetLine`：一个计算着色器从放大后的颜色贴图里取每个 DS 像素中心的采样，打包成 256×192）。
提交记录同样是一串逐游戏修补。

## 4. 这台机器上的 GPU 实测（`perf/gpubench.c`、`gpubench-run.sh`）

RG DS Plus：Mali-G52 2EE，Mesa 25.0.7 Panfrost，GLES 3.1（**固件里没有 Vulkan**），GPU 时钟 200–800 MHz。
基准：1024×768 的 FBO（颜色 + 属性两个渲染目标），片元着色器做一个 DS 像素的活（手写的纹理回绕模式、雾表和
卡通表两次查表、顶点色调制、alpha 测试、再约 80 条依赖的运算），每档 120 帧的均值：

| GPU 时钟 | 铺满 1 遍 | 2 遍 | 4 遍 | 768 个 32×32 小四边形（1 遍） | 4 遍 |
|---|---|---|---|---|---|
| 200 MHz（空闲时的 powersave） | 27.8 ms | 52.0 ms | — | — | — |
| 400 MHz | 14.4 | 26.6 | 51.3 | 15.5 | 56.1 |
| 600 MHz（BananaDS 开着色器时的下限） | 8.3 | 15.0 | 28.7 | 9.0 | 31.4 |
| 800 MHz（最高） | 7.3 | 13.1 | 25.0 | 7.9 | 27.3 |

**GPU → CPU 读回**（一帧 3.1 MB，PBO + fence）：`glReadPixels` 下单本身约 25 ms（同步的去压缩拷贝），再把数据读进
CPU 要 **105 ms**（映射是不带缓存的，标量读每 4 字节一次访存）。合计约 130–190 ms 一帧。DeSmuME 的源码里也写着，
GLES 上故意用同步 `glReadPixels`，因为很多 ARM 设备的异步读回性能很差。

## 5. 对 BananaDS 的含义

**结论：GammaOS 的“解耦”是两件事，一件我们已经有了，另一件代价很大。**

1. **模拟线程不做画面工作**（DraStic：延迟 2D；我们：2D 线程 + Gengis 线程 + 快进不画不上屏的帧）。这一件我们本来
   就有，而且我们保持逐行精确。差别只在捕获：DraStic 的捕获不绑在行的时刻，我们绑着。
2. **3D 上 GPU**。在这台机器上：
   - 4x 下一帧 DS 像素级着色器要 7–13 ms（800 MHz），重画面 2 遍覆盖就吃满一帧，**和输出着色器放不下同一个 16.7 ms**；
     GammaOS 自己也要动态降分辨率、晚一帧显示、CPU 兜底。
   - 读回太慢，CPU 的 2D 合成器用不了 GPU 的 3D；要把 2D 合成和上屏也搬到 GPU（GammaOS 的 “direct-to-display”
     就是这么做的），捕获类游戏还要每帧读回原生分辨率的那 256×192。
   - 固件的 Mesa 没有 Vulkan：要么升 Mesa 开 PanVK，要么走 GLES 3.1（melonDS 的 GL 渲染器就在树里，
     `ENABLE_OGLRENDERER` 被关掉；`docs/PLAN.md` 当初不做它的理由正是“2D 合成器上 GPU 是难点”）。
   - 画面会和现在不同：多边形之间的缝、描边只有 1 个输出像素宽、没有抗锯齿、3D 晚一帧；捕获到的像素和软件渲染器
     不同（游戏读回去的内容变了，逐字节精确的承诺就没有了）。
   - 工作量：以周计。收益：省下约 2 个核的 CPU（快进时不撞温度墙、常速更凉快）；但 4x 重画面在 GPU 上也是贴着上限的。

   我的建议：**不做**。BananaDS 的定位是精确；这台机器的 GPU 太小，读回太慢，做出来是“另一套有瑕疵的画面”。
   如果以后要凉快一点，更划算的是常速下限制上屏帧率（少画）或把 3x 作为可选。

**从 DraStic 的设计里能借、又保持精确的三件事**：

- **（已做）快进时模拟线程不帮忙画 3D**（`render.gengis_ff_help=0`，默认）。实验里发现：快进时模拟线程等 Gengis 的
  bin 不如干等——它自己去画反而让整机更慢（塞尔达 53–64 → 68–70，初猎 121–123 → 135–137 模拟帧/秒；宝可梦白不受
  影响，143）。常速下帮忙值 14–18%，所以常速保持原样。
- **（可做，约一天）捕获推迟**：捕获行在每一行只画 3D 层下面的 2D 部分，等 3D 的那一行到了再合成、写显存；只在
  游戏真的要读那块显存时（CPU、DMA、2D 当背景/纹理、3D 当贴图、存档）才同步补到那一行——这正是 DraStic
  “DMA 碰显存就先画到当前行”的一般形式。字节不变。收益：塞尔达最重场景常速 49–55 → 60；快进收益小。
- **（需对硬件验证）“捕获读上一帧已完成的 3D，从不需要等”**：DraStic 就是这么做的。这会让捕获到的 3D 晚一帧，
  和我们现在的不一样，真机上到底是哪一帧我没有证据，所以只能算候选。

## 6. 没做的

- 没有在本机跑 DraStic 做对比实测：它的存档和配置在 `/data/drastic`（你 11 月起在用），要跑得把整个目录绑定覆盖
  掉，风险不值这点数据。
- melonds-nano 的二进制没有拿来反编译：要下载整包 GammaOS 镜像，且它的 Vulkan 渲染器在我们没有 Vulkan 的固件上
  跑不起来；公开信息已经足够判断方向。
