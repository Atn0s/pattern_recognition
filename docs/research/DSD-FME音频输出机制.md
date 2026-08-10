# DSD-FME 语音输出机制

> **研究日期快照（2026-08-07）**
>
> 本文是对 DSD-FME 上游音频输出机制的研究记录，不是当前项目 API。上游版本相关行为与断言均为**待验证**，使用前应绑定具体 DSD-FME commit/version 复核。当前项目用法与架构请以 [`README.md`](../../README.md) 和 [`docs/architecture/整体架构设计.md`](../architecture/整体架构设计.md) 为准。

## 当前项目 adapter 契约

当前项目并不直接依赖本文所述 PulseAudio 播放链路，而是通过严格路由的 DSD-FME adapter 处理四种已确认的 4FSK 制式：

- [`sigproc.decoder.makeInputStream`](../../+sigproc/+decoder/makeInputStream.m) 将非 TETRA TMO 结果交给 DSD 输入 adapter；
- [`sigproc.decoder.dsd.makeInputStream`](../../+sigproc/+decoder/+dsd/makeInputStream.m) 仅为 `DMR`、`P25_PHASE1`、`dPMR`、`NXDN96` 构造 48 kHz、单声道、`int16` 鉴频 PCM；TETRA DMO 只分类，不生成 DSD 输入；
- [`sigproc.decoder.decode`](../../+sigproc/+decoder/decode.m) 按 `ready + backendHint + standard` 严格路由，后端失败时不跨制式回退；
- [`sigproc.decoder.dsd.decode`](../../+sigproc/+decoder/+dsd/decode.m) 写入输入 WAV 后调用 [`decodeWavWithFme`](../../+sigproc/+decoder/+dsd/decodeWavWithFme.m)，并通过 [`inspectDecodedWav`](../../+sigproc/+decoder/+dsd/inspectDecodedWav.m) 检查产物。

因此，本文关于上游 stdout、UDP、OSS、PulseAudio、WAV 选项、缓冲、块大小和退出行为的描述，除非已针对项目实际使用的 DSD-FME 二进制版本复核，否则均应视为待验证的研究断言，而不是 adapter 保证。

## 一、整体流程：从信号到音频

```
输入源（WAV / 声卡 / TCP / RTL-SDR）
        │
        ▼
  鉴频（将 FM 调制信号转换为数字比特）
        │
        ▼
  协议解码（DMR / P25 / NXDN / D-STAR 等）
  包含：帧同步、FEC 纠错、可选解密
        │
        ▼
  语音合成（mbelib / Codec2）
  输出：8 kHz、单声道、float 格式的 PCM
        │
        ▼
  processAudio()：增益调整 → 限幅 → 转换为 16-bit 整数
        │
        ├──→ PulseAudio 播放（实时音频）
        ├──→ WAV 文件写入（磁盘存储）
        ├──→ UDP 网络发送
        └──→ stdout / OSS 输出
```

DSD-FME 采用**实时流式处理模型**：每解码出约 20 ms 的语音 PCM 即立刻写出，而非等待通话结束后一次性输出。

---

## 二、PCM 数据的生成

### 2.1 输入源

DSD-FME 支持多种输入源，其共同点为最终向解码器提供"鉴频后的基带数据"：

| 输入方式 | 数据格式 | 特征 |
|----------|----------|------|
| WAV 文件 | 48 kHz、单声道、16-bit 鉴频基带 | 不按原始时间轴限速，读取速率受限于 CPU 和 I/O |
| 声卡（PulseAudio） | 48 kHz、单声道、S16NE 鉴频流 | 实时流，由声卡时钟决定数据到达节奏 |
| TCP / 标准输入 | 48 kHz、单声道、S16LE 裸数据 | 实时流，阻塞读取 |
| RTL-SDR | 复数 IQ 信号 | 独立线程负责采集和鉴频，结果放入队列 |

### 2.2 语音合成：mbelib 输出

协议解码完成后，AMBE/IMBE 压缩比特流被送入 **mbelib**（或 Codec2）进行语音合成。mbelib 每次输出的数据块规格如下：

| 属性 | 值 |
|------|----|
| 数据类型 | float |
| 每块样本数 | 160 |
| 采样率 | 8000 Hz |
| 声道数 | 1（单声道） |
| 时长 | 20 ms |

该 20 ms 的块大小由数字对讲机协议（DMR、P25 等）的语音帧划分决定，而非 DSD-FME 自行选择。

随后，`processAudio()` 函数对上述 160 个 float 样本执行三项操作：
1. **增益调整**——控制音量大小
2. **限幅**——防止数值超出 16-bit 整数范围（-32768 ~ 32767）
3. **类型转换**——从 float 转换为 signed 16-bit 整数

### 2.3 协议分组与声道组织

不同协议的数据组织方式存在差异，但最终均转换为 PCM 样本：

| 协议 | 单次写出前累计数据量 | 说明 |
|------|------------------------|------|
| FDMA / P25 Phase 1 | 160 个单声道样本（20 ms） | 最简情形 |
| DMR | 320 个立体声样本 × 3 组（60 ms） | 两个时隙分别置于左右声道 |
| P25 Phase 2 | 320 个立体声样本 × 最多 18 组（最多 360 ms） | 多路语音交织 |

TDMA 具有两个时隙时，时隙 1 置于左声道、时隙 2 置于右声道；仅有一个有效时隙时，则复制到两个声道。加密且无密钥的语音将被静音或跳过。

---

## 三、PulseAudio 输出

PulseAudio 是 Linux 桌面环境的默认音频服务，也是 DSD-FME 最常用的实时音频输出方式。

### 3.1 openPulseOutput()——创建播放流

`openPulseOutput()` 是 DSD-FME 源码中负责创建 PulseAudio 播放流的函数。其核心调用等价于：

```c
pa_simple_new(
    NULL,                    // server 地址，NULL 表示使用本机默认 server
    "DSD-FME",               // 客户端名称（可在 pavucontrol 中查看）
    PA_STREAM_PLAYBACK,      // 流的类型：播放流
    selectedDeviceOrNull,    // 用户指定的设备，NULL 表示使用默认声卡
    outputName,              // 流的描述名称
    &sampleSpec,             // 采样格式：采样率、声道数、数据格式
    NULL,                    // 声道映射，使用默认值
    NULL,                    // buffer 属性，使用默认值
    &error);                 // 错误信息
```

所创建的播放流使用以下音频格式：

| 模式 | 采样格式 | 采样率 | 声道数 |
|------|----------|--------|--------|
| 整数模式 | `PA_SAMPLE_S16NE` | 8000 Hz | 1 或 2 |
| 浮点模式 | `PA_SAMPLE_FLOAT32NE` | 8000 Hz | 1 或 2 |
| 模拟监听辅助流 | `PA_SAMPLE_S16NE` | 48000 Hz | 1 |

**`PA_SAMPLE_S16NE` 格式说明**：
- **S16**：Signed 16-bit integer（有符号 16 位整数，每样本占 2 字节）
- **NE**：Native Endian（本机字节序，x86 架构上即为小端序）

**`pa_simple_new()` 的来源与作用**：该函数是 **PulseAudio 官方库**（`libpulse-simple`）提供的 API。PulseAudio 提供两套 API：
- **Simple API**（`libpulse-simple`）：同步阻塞接口，简单易用，DSD-FME 采用此方案
- **Asynchronous API**（`libpulse`）：异步非阻塞接口，功能更丰富但复杂度更高

### 3.2 播放流完整链路

```
DSD-FME 解码出语音 PCM
        │
        ▼
  pa_simple playback stream → sink-input → 物理声卡 → 扬声器
```

### 3.3 写入、缓冲与阻塞

解码线程通过 `pa_simple_write()` 将 PCM 数据写入 PulseAudio server。单次写入的数据量如下：

| 格式 | 20 ms 数据量 |
|------|---------------|
| 8 kHz 单声道 S16 | 320 Bytes |
| 8 kHz 立体声 S16 | 640 Bytes |
| 8 kHz 单声道 F32 | 640 Bytes |
| 8 kHz 立体声 F32 | 1280 Bytes |

`pa_simple_write()` 为**阻塞调用**：
- PulseAudio server buffer 有剩余空间时，写入立即返回
- PulseAudio server buffer 写满时，函数阻塞等待，解码线程随之暂停

该阻塞机制形成**天然限速**：解码线程的生产速率不可能超过声卡的消费速率。


---

## 四、在线播放与离线播放

### 4.1 在线播放（实时监测）

```
实时信号源 → 解码 → 20~360 ms PCM → pa_simple_write() → 声卡播放
```

- 数据到达的节奏由信号源（声卡/TCP/RTL-SDR）的时钟决定
- 解码与播放在同一线程中执行，播放阻塞将导致解码暂停
- 无语音的静默区间按真实时间流逝，停顿和间隔得以保留

### 4.2 离线播放（文件回放）

```
WAV 文件 → 以最大速率读取 → 以最大速率解码 → 写入 PulseAudio buffer
```

- 无真实时钟限速，读取和解码速率仅受 CPU 和 I/O 制约
- 无语音的 RF 区间不产生 PCM，程序快速跳过，**原始通话的停顿和间隔不会保留**
- 若选择 PulseAudio 输出，连续语音段因 buffer 写满而受到间接限速，播放速度接近实时
- 若选择 null 或 WAV-only 输出，解码速度可远快于实时

简言之，离线播放 WAV 文件时，输出的是被压缩过的、去除静默间隙的版本，而非原始通话时间轴的完整重建。

---

## 五、其他输出方式

除 PulseAudio 外，DSD-FME 支持以下输出方式，通过 `audio_out_type` 参数选择：

| 编号 | 输出方式 | 说明 |
|------|----------|------|
| 0 | PulseAudio | 最常用，实时播放 |
| 1 | stdout | 输出裸 PCM 字节流，可通过管道传递给其他程序 |
| 2 | OSS | 传统 Linux 音频接口，通常为 8 kHz S16 |
| 5 | OSS 48 kHz | 每个 8 kHz 样本重复 6 次后输出 |
| 8 | UDP | 通过 `sendto()` 发送裸 PCM 数据报，并非 RTP，不含时间戳或序列号 |
| 9 | null | 关闭播放（仅解码，不输出音频） |

### Web 前端流式播放

stdout 模式（`-o 1`）输出的裸 PCM 可通过 WebSocket 推送至浏览器，配合 Web Audio API 实现流式播放。整体链路为：DSD-FME stdout → 后端透传 → WebSocket 二进制帧 → 浏览器 Web Audio API → 扬声器。后端只需将 DSD-FME 的 stdout 数据作为 WebSocket 二进制帧转发即可，无需转码。前端收到 PCM 数据后，将 int16 样本转换为 float 并送入 `AudioContext` 进行播放。

WAV 文件写入可与设备播放同时进行：

| 选项 | 输出的 WAV 格式 |
|------|-----------------|
| `-w <file>` | 8 kHz、16-bit、双声道，持续写入同一文件 |
| `-P` | 8 kHz、16-bit、单声道，每次通话生成独立文件 |
| `-6 <file>` | 48 kHz、16-bit、单声道，保存原始鉴频数据 |

---

## 六、总结

```
          ┌─────────────────────────────────────┐
          │           DSD-FME 解码器            │
          │  鉴频 → 协议解码 → 语音合成 → PCM   │
          └─────────────────────────────────────┘
                                │
                                ▼
                      ┌──────────────────────┐
                      │  openPulseOutput()   │
                      │  调用 pa_simple_new() │
                      │  创建播放流           │
                      └──────────────────────┘
                                │
                                ▼
                           物理扬声器
```

核心要点：

1. DSD-FME 的音频输出为**实时流式管道**，约每 20 ms 写入一次数据
2. PulseAudio Simple API 为**同步阻塞**接口，buffer 满时自动对解码线程施加反压
3. 离线播放不保留原始时间轴的静默间隙
4. 退出时缺少 `pa_simple_drain()` 调用，可能导致尾部音频截断