# 架构重构阶段 0 基线

> **历史基线文档｜状态：阶段 0 记录、已归档**
>
> 日期：2026-08-07
>
> 本文仅记录当时工作区、环境和测试结果，不是当前 API、当前测试状态或可复现环境承诺。历史正文中出现的 `+wbsr`、`wbsr.*` 与 `wbsr:*` 是已删除的旧路径/旧 identifier，不可作为当前调用接口。
>
> 当前入口与架构请参阅 [`README.md`](../../../README.md) 和 [`docs/architecture/整体架构设计.md`](../../architecture/整体架构设计.md)。
>
> 当时 MATLAB：`/home/lzkj/matlab/bin/matlab`
>
> 当时仓库：`/home/lzkj/lzkj_workspace/pattern_recognition`

## 工作区保护

开始实施前已有且不属于本轮代码重构的工作区内容：

- 删除：`docs/项目总结.md`
- 未跟踪：`.claude/`、`docs/research/`、`docs/superpowers/`、`docs/总结文档.md`

实施过程中不得覆盖、恢复或清理这些已有内容。

## 日常回归

`tests.runAll()` 全部返回 `passed = true`：

- CH9364 capture source
- RAWIQ source
- whole-file PSD
- Direct DDC
- PSD/DDC preview
- recognition boundary
- DMR、P25 Phase 1、dPMR、NXDN96、TETRA DMO、TETRA TMO
- TETRA TMO real IQ：`status = confirmed`
- multi-candidate recognition
- DSD input WAV
- DSD backend
- decoder backend routing
- tetra-kit real decode：`status = decoded`

当前环境中的 real IQ 和 tetra-kit Golden Reference 实际可用，不允许迁移后退化为 skipped。

## 显式集成门禁

以下均通过：

- `tests.runCaptureHeaderSmoke()`
- `tests.runSequentialCaptureSmoke()`：3 packages
- `tests.runCaptureDecodeSequenceSmoke()`：2 packages、2 decoded audio
- `tests.runSixModeCompositeRecognitionSmoke()`：6 candidates；TMO bit count 233278；MCC 250；MNC 78
- `tetraTmo.tests.runAll()`：synthetic hard decision 与 real TMO hard decision 均通过

## 差分规则

新增 `tests.normalizeForComparison` 与自检：

- 只删除调用方明确列出的非确定性字段；
- 只替换调用方明确列出的临时根路径；
- status、reason、文件名、相对目录和业务数值仍参与精确比较；
- 差分使用 `isequaln`，不做模糊字段忽略。
