# CH9364 legacy capture reference

本目录是 2026-07-30 从以下目录原样复制的旧 GUIDE 采集程序运行依赖：

```text
/home/lzkj/lzkj_workspace/capture
```

保留它是为了追溯设备命令、GUI 默认参数和 112 字节文件头模板。不要直接在这些
文件上继续开发；新的流式采集诊断和后续联动代码位于 `+sigproc/+capture/`。

未复制历史 IQ、MAT 数据和无关的 Windows 工具。`capture.fig`、`capture.m`、
`setAd936xConfig.m`、`creatEngineFile.m` 与 `version.mat` 均保持原内容。
