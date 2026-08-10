# 项目文档

本文档索引区分当前说明、研究资料和历史记录。当前接口与行为以代码和测试为准；历史文档中的旧路径和旧测试数量仅代表当时状态。

## 推荐阅读

### 首次使用

1. [根目录 README](../README.md)：快速运行、公共入口和依赖
2. [项目总结](总结文档.md)：当前能力、成果与边界
3. [快速识别链路](implementation/快速识别链路完整说明.md)：单文件识别与解码
4. [连续采集与解码](implementation/连续采集与解码联动.md)：CH9364 分包任务

### 维护代码

1. [整体架构设计](architecture/整体架构设计.md)
2. [五种制式六种空口模式快速识别方案](architecture/五种制式六种空口模式快速识别方案.md)
3. [MATLAB 工具箱使用与替代审计](architecture/MATLAB工具箱使用与替代审计.md)
4. [MATLAB 原型代码规范](development/代码规范.md)

## 当前说明

| 文档 | 用途 |
|---|---|
| [项目总结](总结文档.md) | 项目状态、处理链路、验证基线和已知边界 |
| [整体架构设计](architecture/整体架构设计.md) | 分层、依赖方向、数据契约和资源边界 |
| [快速识别链路](implementation/快速识别链路完整说明.md) | `workflows.decodeFile` 的输入、配置、输出和后端 |
| [连续采集与解码](implementation/连续采集与解码联动.md) | `workflows.captureDecodeSequence` 的进程模型和产物 |
| [快速识别方案](architecture/五种制式六种空口模式快速识别方案.md) | 各空口模式的同步、FEC/CRC 和最短确认条件 |
| [工具箱审计](architecture/MATLAB工具箱使用与替代审计.md) | MATLAB 产品依赖及自研边界 |
| [代码规范](development/代码规范.md) | 命名、单位、坐标、注释和提交检查 |

当前项目覆盖五种制式、六种空口模式：DMR、P25 Phase 1、dPMR、NXDN96，以及 TETRA DMO 和 TETRA TMO。公共 API 只有：

```matlab
workflows.decodeFile(...)
workflows.captureDecodeSequence(...)
```

`workflows.internal.*` 不作为用户入口。

## 验收与研究资料

| 状态 | 文档 | 说明 |
|---|---|---|
| 历史验收 | [快速 PSD 与选择性信道化链路](implementation/快速PSD与选择性信道化链路.md) | 2026-07 五载波、20 dB 门限和当时 14 项回归基线 |
| 研究快照 | [代码与算法细节审计](research/2026-08-07-代码与算法细节审计.md) | 2026-08-07 的审计发现和建议 |
| 外部后端研究 | [DSD-FME 音频输出机制](research/DSD-FME音频输出机制.md) | 上游音频机制及本项目 adapter 契约 |
| 法规研究 | [对讲机频段范围](research/对讲机频段范围.md) | 多地区频段资料，不作为软件配置或监管建议 |

## 历史架构记录

以下文件保留 2026-08 的重构背景和执行过程。正文中的 `+wbsr`、旧 identifier 和兼容入口不是当前 API：

- [架构重构设计](superpowers/specs/2026-08-06-architecture-refactor-design.md)
- [架构重构实施计划](superpowers/plans/2026-08-06-architecture-refactor-implementation.md)
- [架构重构基线](superpowers/baselines/2026-08-07-architecture-refactor-baseline.md)

## 验证入口

日常回归由 `tests.runAll()` 编排 21 项：

```matlab
startup;
results = tests.runAll();
```

六模式复合输入、真实后端和 CH9364 硬件测试属于显式或环境相关验收，不计入上述 21 项。缺少本机 Golden Reference、外部程序或硬件时，应记录为跳过或未运行，不应写成通过。
