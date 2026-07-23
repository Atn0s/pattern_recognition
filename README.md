# WBSR MATLAB prototype

当前代码实现了前三个可观察步骤：

```text
增量读取 BVSP -> 粗 STFT -> NoiseModel
```

MATLAB Figure 会同时显示原始功率、估计噪声底和高出噪声底的功率。NoiseModel
先用频域移动中值排除窄峰，再用“慢速上升、快速下降”的时间跟踪更新背景噪声。

它尚未实现 CFAR、候选跟踪、DDC、PFB 或制式识别，因此图中的高亮区域还不能被
解释为已经确认的信号。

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
