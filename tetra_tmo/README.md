# TETRA TMO 独立实验链路

本目录暂时独立于 `+sigproc` 主线，用于验证 TETRA TMO 的完整离线解码链路。当前已经完成
从单个 25 kHz TMO 信道的复数 IQ 恢复硬判决 bit、以首个 SB 的 BSCH CRC16 快速确认
TMO，并导出 Osmocom `tetra-rx` 和 tetra-kit `decoder -i` 默认使用的 unpacked
bitstream。该 bitstream 已进一步通过 tetra-kit 完成 BSCH、TCH/S 和未加密语音输出
的端到端验证。

上述识别、hard-bit 算法和离线 tetra-kit 进程适配器现已迁入 `+sigproc` 主线；本目录
继续作为可复现实验和 Golden Reference 保留。完整 Lower MAC、业务信道译码和
TETRA ACELP 仍由外部 tetra-kit 完成，主线负责严格路由、进程生命周期和 WAV 汇总。

## 数据契约

硬判决入口直接使用主线 `channelizedSignal` 的关键字段：

| 字段 | 含义 |
|---|---|
| `iq` | `N×1 complex single`，每个元素是一个复数 IQ sample |
| `sampleRateHz` | 复数 IQ sample rate，单位 Hz |
| `centerRfFrequencyHz` | 当前窄带信号的 RF 中心频率，单位 Hz |
| `channelBandwidthHz` | DDC 输出通带宽度，单位 Hz |
| `sourceSampleStart/End` | 原始 source 的零基半开 sample 范围 |

内部输出 `hardDecision.bits` 是 `M×1 logical`，按空口时间顺序每两个 bit 对应一个
π/4-DQPSK symbol。外部文件由 `tetraTmo.io.writeOsmoBits` 转为 `M` 个字节，每个
字节只能是数值 `0` 或 `1`；它不是 ASCII 字符，也不是 8 bit 打包格式。

`tetraTmo.recognition.recognize` 接收同一个 `channelizedSignal`，返回与主线一致的
`status / standard / validationPassed / syncType / validationType /
protocolParameters` 等字段。当前确认规则固定为：一个完整同步突发的 38 bit 训练序列
建立候选，且其中 BSCH 的 CRC16 residual 等于 `0x1D0F`；首个通过候选立即返回。

## 运行

```matlab
startup;
addpath(fullfile(pwd, 'tetra_tmo'));
results = tetraTmo.tests.runAll();
```

真实样本放在 `data/12-04-29_423375kHz.wav`。样本和生成的 `artifacts/*.bits` 都被
Git 忽略，来源与哈希见 [data/README.md](data/README.md)。

也可以直接运行：

```matlab
run('tetra_tmo/examples/export_tmo_hard_bits.m');
```

## 外部解码验证

使用 tetra-kit `7306a08c2dc753de636aaea8187e6ac5a3a99d02` 的 `decoder` 和
`recorder` 重放 `artifacts/12-04-29_423375kHz.bits` 后，已确认：

- 解出 423.375 MHz 小区的 BSCH，MCC/MNC 为 250/78；
- 仓库内快速识别器在真实录音的第一个已处理 SB 候选即通过 CRC，恢复 Color Code 14、
  MCC 250、MNC 78；
- 收到 132 个 `UPLANE/TCH_S` JSON，记录的加密模式均为 0；
- 生成 `artifacts/tetra_kit/12-04-29_423375kHz_usage22.wav`，格式为 8 kHz、
  16-bit、单声道 PCM，时长 2.88 Sec。

当前本机持久可执行文件位于：

- `tetra_tmo/external/tetra-kit/decoder/decoder`；
- `tetra_tmo/external/tetra-kit/recorder/recorder`。

该构建使用项目内的 RapidJSON 1.1.0 头文件。如需重新编译，在 tetra-kit 根目录中
执行：

```sh
cd tetra_tmo/external/tetra-kit
CPLUS_INCLUDE_PATH="$PWD/../rapidjson-1.1.0/include" ./build.sh
```

`data/` 下的 IQ、`artifacts/` 下的 bitstream 和 WAV 都是本地测试数据，不纳入 Git。
完整验证记录见 [docs/实现进度.md](docs/实现进度.md)。

## 当前边界

- 已验证算法和离线后端现已迁入 `+sigproc`；本目录继续保留为独立 Golden Reference。
- 输入必须已经选择并基本居中到一个 TETRA 25 kHz 信道；宽带载波搜索和 DDC 继续沿用主线。
- 当前实现是离线 Golden Reference，使用 `resample`、RRC 和
  `comm.SymbolSynchronizer`；后续确认算法参数后再拆分成增量 `init/feed/flush`。
- 自动映射选择依赖 TMO 下行同步训练序列，因此输出目标是 TMO 基站下行。
- `hardDecision.verified` 仍只表示硬 bit 中稳定出现 TMO 训练序列；TMO 制式确认应读取
  BSCH CRC 结果，语音是否输出仍由外部 decoder/recorder 独立判定。
