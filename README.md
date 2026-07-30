# WBSR MATLAB prototype

仓库现在保留两条互不影响的入口。

精密时频链路：

```text
增量读取 BVSP/CH9364/RAWIQ -> 粗 STFT -> 一维 CFAR -> 逐帧 Region -> CandidateTracker
```

快速频率优先链路：

```text
整段Welch PSD -> 频率候选 -> Direct DDC -> 五制式协议验证 -> DSD-FME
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

该入口默认读取：

```text
/home/lzkj/lzkj_workspace/capture/ch9364Capture.dat
```

因此每次采集正常结束后，可以直接重新运行入口，不需要复制或重命名文件。不要在
采集程序仍在写入文件时启动分析，否则文件头声明的长度可能尚未与实际数据一致。

采集软件自动生成的二进制 `ch9364Capture.dat` 和 GUI 手动保存的十进制
`Ch9364_...dat` 都可以直接传给两个 pipeline 入口。文本文件必须保留原文件名，
因为采样率、中心频率、模拟带宽和样点数都由文件名恢复。两种 CH9364 输入
均按 2048 缩放；普通 BVSP CI16 仍按 32768 缩放。

无头 CI16 `.rawiq` 也可以直接传给两个入口，但必须同时保留同名
`.rawiq.json` 清单。清单声明 `ci16_le_interleaved_iq`、采样率、中心频率和
复数 sample 数；未声明模拟带宽时默认使用数字采样带宽。

它依次弹出整段平均PSD、一个详细候选的窄带时频图以及全部候选的识别结果表。
所有超过PSD门限并满足最小频率间隔的候选都会进入DDC和协议识别；功率排名
只用于显示顺序，不限制处理范围。

旧的调制家族门控、同步重复/帧周期评分和跨制式置信度分类器已经删除。DMR、
P25 Phase 1和NXDN96共用4.8 ksymbol/s固定10相位组，dPMR使用独立的
2.4 ksymbol/s定时恢复，TETRA DMO直接恢复pi/4-DQPSK差分相位。每种制式
都要通过自己的同步与最短协议校验。DMR、P25、dPMR和NXDN96确认后生成
48 kHz单声道int16鉴频流；四种制式统一交给DSD-FME。TETRA DMO确认后只
输出SCH/S参数，不生成DSD流。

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

当前快速链路的工作流程、代码位置、配置、输出、测试和已知问题见
[快速识别链路说明](docs/implementation/快速识别链路完整说明.md)；逐次实验、
CH9364 镜像诊断和后端对照记录见
[快速 PSD 与选择性信道化链路](docs/implementation/快速PSD与选择性信道化链路.md)。

预研阶段默认优先使用已安装的 MathWorks 官方工具箱。当前代码可替代位置、参考实现
和 Parallel Computing Toolbox 使用边界见
[MATLAB 工具箱使用与替代审计](docs/architecture/MATLAB工具箱使用与替代审计.md)。
