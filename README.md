# WBSR MATLAB prototype

当前代码只实现第一个可观察切片：增量读取已知的 112 字节
BVSP/USRP/CI16 文件，计算稀疏粗 STFT，并输出有界的宽带时频概览。

它尚未实现噪声模型、CFAR、候选跟踪、DDC、PFB 或制式识别，因此图中的谱线不能
被解释为已经确认的信号。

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
    'Config', cfg, ...
    'OutputPath', fullfile(pwd, 'artifacts', 'previews', ...
        '1_coarse_stft.png'));
```

设计基线见 [整体架构设计](docs/architecture/整体架构设计.md)。

第一部分的逐步实现顺序、阶段 Gate 和变更回归检查表见
[宽带潜在信号发现、确认与提取落地流程](docs/implementation/第一部分_宽带潜在信号发现确认与提取落地流程.md)。
