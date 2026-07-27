# WBSR MATLAB prototype

当前主流程实现了五个可观察步骤：

```text
增量读取 BVSP -> 粗 STFT -> 一维 CFAR -> 逐帧 Region -> CandidateTracker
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

或直接调用：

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

预研阶段默认优先使用已安装的 MathWorks 官方工具箱。当前代码可替代位置、参考实现
和 Parallel Computing Toolbox 使用边界见
[MATLAB 工具箱使用与替代审计](docs/architecture/MATLAB工具箱使用与替代审计.md)。
