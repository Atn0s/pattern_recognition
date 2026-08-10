# 离线制式信号输入库

此目录集中保存可直接用于识别、解调和验收的离线 I/Q 输入。外部工作区中的源文件仍保留在原位置；这里保存的是经过 SHA-256 核对的副本，可随本工程通过普通 Git 分发。

## 目录结构

```text
canonical/
  dmr/         DMR 单制式基准输入
  p25/         P25 Phase 1 单制式基准输入
  dpmr/        dPMR 单制式基准输入
  nxdn96/      NXDN96 单制式基准输入
  tetra-dmo/   TETRA DMO 单制式基准输入
  tetra-tmo/   TETRA TMO 单制式基准输入
fixtures/
  multimode/   多制式整链路验收输入
```

`canonical/` 保存单制式原始或基准输入；`fixtures/` 保存可重复使用的固定合成输入。`synthesized_6mode_2.5MHz.rawiq` 虽由程序合成，但它是包含 DMR、P25 Phase 1、dPMR、NXDN96、TETRA DMO 和 TETRA TMO 的稳定验收输入，不是某次解码运行产生的临时文件。

## 格式与元数据

- `.rawiq`：无文件头的 CI16 小端交织 I/Q，每个复样点依次存放一个 `int16 I` 和一个 `int16 Q`。同名 `.rawiq.json` 记录采样率、中心频率、复样点数和来源。
- `.wav`：PCM16 双通道 I/Q WAV；第一通道为 I，第二通道为 Q，并非普通立体声音频。
- `MANIFEST.tsv`：每个信号载荷的制式、角色、格式、采样参数、大小、SHA-256 和工作区来源。
- `SHA256SUMS`：所有信号载荷及 JSON sidecar 的完整性校验值。

窄带 RAWIQ 没有可靠的绝对 RF 坐标，因此 sidecar 中使用 `centerFrequencyHz: 0` 表示相对基带。六制式 fixture 的 sidecar 还记录各载波的归档来源、原工作区来源、频偏、截取范围及重采样参数。

## 收录边界

本库仅收录可确认制式、采样率和编码，且能直接作为处理链路输入的文件。以下内容不归档：

- DSD-FME、tetra-kit 等后端的输入切片和解码语音；
- 候选信道、DDC、探测包、频谱图、日志和其他运行产物；
- ZIP、MP3 或已收录载荷的重复副本；
- 仍在写入、制式不明或缺少格式依据的硬件采集；
- 当前六制式范围以外的 Wi-Fi、无人机和 LoRa 等信号。

## 完整性校验

在本目录执行：

```bash
sha256sum --check SHA256SUMS
```

RAWIQ 载荷大小必须为 4 字节的整数倍，且 `byte_size / 4` 必须等于 sidecar 和 `MANIFEST.tsv` 中的 `sample_count`。复制归档时，manifest 中的 `sha256` 与 `source_sha256` 必须相同。
