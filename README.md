# WBSR MATLAB prototype

仓库现在保留两条互不影响的入口。

精密时频链路：

```text
增量读取 BVSP/CH9364 -> 粗 STFT -> 一维 CFAR -> 逐帧 Region -> CandidateTracker
```

快速频率优先链路：

```text
整段 Welch PSD -> 频率候选 -> Direct DDC -> 轻量制式识别 -> DSD 输入流
```

MATLAB 会弹出两个窗口：主窗口显示原始功率、CFAR 门限余量和逐帧 Region；
Tracker 时间线窗口让每条已确认 Track 独占一行，避免全带宽 RF 纵轴压缩轨迹。
NoiseModel 目前不参与 CFAR 或 Region 判决，已从预览主流程旁路；模块和独立回归
测试仍保留，等后续确实需要长期背景或 SNR 估计时再接回。

当前粗频谱使用 Signal Processing Toolbox 的周期 Hann 窗和 `spectrogram`。默认
20% Frame 重叠，Chunk 只负责分批读取，不跳过中间样点。

当前 Region 使用官方 `imclose` 填补同一 Frame 频率方向上的单 bin 缺口，再用
`bwconncomp` 合并连续 frequency bin。Tracker 使用官方
`assignDetectionsToTracks` 关联相邻 Frame，并允许已确认轨迹跨越 TDMA 空档。
合格 Track 仍是粗候选，镜像去重、局部确认、DDC、PFB 和制式识别尚未实现。

在 MATLAB 中运行：

```matlab
cd('/home/lzkj/lzkj_workspace/pattern_recognition');
startup;
run('examples/preview_bvsp.m');
```

快速链路使用独立入口，不会改变上述预览：

```matlab
run('examples/preview_psd_ddc.m');
```

采集软件自动生成的二进制 `ch9364Capture.dat` 也可以直接传给两个 pipeline
入口。Reader 会对每个 16-bit 容器的低 12 bit 做符号扩展并按 2048 缩放；
普通 BVSP CI16 仍按 32768 缩放。采集 GUI 手动保存的十进制文本 `.dat`
不属于该输入格式。

它依次弹出整段平均 PSD、一个详细候选的窄带时频图以及“全部候选×全部制式”
证据矩阵。所有超过 PSD 门限并满足最小频率间隔的候选都会进入 DDC 和识别；
功率排名只用于显示顺序，不再限制处理范围。
当前轻量探针支持 DMR、P25 Phase 1、dPMR、NXDN96 和 TETRA DMO，只恢复确认
制式所需的调制、同步字和帧周期证据，不解 PDU。

确认后的四种 4FSK 制式输出 48 kHz 单声道 int16 鉴频流。快速入口会自动写入
`artifacts/dsd/`，按制式启动仓库根目录的 DSD-Neo AppImage，并保存输入 WAV、
解码语音和控制台日志。TETRA DMO 输出 72 kS/s complex single IQ，明确标记为
不能直接进入该 PCM 适配器。

精密链路也可以直接调用：

```matlab
cfg = wbsr.defaultConfig();
[overview, report] = wbsr.pipeline.previewFile( ...
    '/home/lzkj/lzkj_workspace/DMR_signal/1.bvsp', ...
    cfg);
```

默认只弹出窗口，不保存图片。需要保存主窗口时再显式传入：

```matlab
[overview, report] = wbsr.pipeline.previewFile( ...
    '/home/lzkj/lzkj_workspace/DMR_signal/1.bvsp', ...
    cfg, ...
    fullfile(pwd, 'artifacts', 'previews', ...
        '1_coarse_stft.png'));
```

设计基线见 [整体架构设计](docs/architecture/整体架构设计.md)。

第一部分的逐步实现顺序、阶段 Gate 和变更回归检查表见
[宽带潜在信号发现、确认与提取落地流程](docs/implementation/第一部分_宽带潜在信号发现确认与提取落地流程.md)。

当前快速链路的实际入口、输出和实测结果见
[快速 PSD 与选择性信道化链路](docs/implementation/快速PSD与选择性信道化链路.md)。

预研阶段默认优先使用已安装的 MathWorks 官方工具箱。当前代码可替代位置、参考实现
和 Parallel Computing Toolbox 使用边界见
[MATLAB 工具箱使用与替代审计](docs/architecture/MATLAB工具箱使用与替代审计.md)。
