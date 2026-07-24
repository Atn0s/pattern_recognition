# WBSR MATLAB prototype

当前代码实现了四个可观察步骤：

```text
增量读取 BVSP -> 粗 STFT -> NoiseModel -> 一维 CFAR
```

MATLAB Figure 会同时显示原始功率、估计噪声底、高出噪声底的功率，以及高出 CFAR
门限的功率。NoiseModel 跟踪长期背景，官方 `phased.CFARDetector` 生成当前 Frame 的
局部频率门限。

当前粗频谱使用 Signal Processing Toolbox 的周期 Hann 窗和 `spectrogram`。默认
50% Frame 重叠，Chunk 只负责分批读取，不再为了实时性跳过中间样点。

当前 CFAR 只输出频率单元级检测，尚未实现 Region、候选跟踪、DDC、PFB 或制式识别，
因此第四张图中大于 0 dB 的位置还不能被解释为已经确认的信号。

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

默认只弹出 Figure，不保存图片。需要保存时再显式传入：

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
