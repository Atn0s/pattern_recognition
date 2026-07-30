# 快速 PSD、多制式识别与 DSD 链路

> 更新时间：2026-07-30
> 当前状态：五种制式均已接入；四种4FSK制式统一由DSD-FME解码
> 4.8 ksymbol/s共享支路已使用48 kHz鉴频波形的固定10相位搜索

## 当前流程

```text
输入文件
  -> 第一遍：整段Welch平均PSD和频率候选
  -> 第二遍：一次读取文件，对所有候选执行Direct DDC
  -> 每个候选的完整时长96 kS/s窄带IQ
  -> 细化载频、残余频偏和占用带宽
  -> 4.8 ksymbol/s固定相位组、2.4 ksymbol/s和TETRA差分相位视图
  -> DMR：搜索全部有效同步
       Voice：严格校验48 bit同步
       Data：同步校验 + Golay(20,8) Slot Type
     P25 Phase 1：48 bit Frame Sync
       -> 去除Status Dibit
       -> BCH(63,16,23) NID + parity + 合法DUID
     dPMR：FS1–FS4
       -> Hamming(12,8) + CRC7/CRC8保护块
     NXDN96：20 bit FSW
       -> LICH + 当前功能信道卷积码/CRC/tail
     TETRA DMO：38 bit DSB Sync Training
       -> P3/频率校正/tail + SCH/S RCPC/块码/字段
  -> 恰好一个协议验证器通过：CONFIRMED
     多个协议验证器通过：AMBIGUOUS
     没有验证器通过：UNKNOWN
  -> DMR/P25/dPMR/NXDN96：48 kHz单声道int16鉴频流
       -> DSD-FME
     TETRA DMO：输出制式和SCH/S参数后停止
```

这条入口不使用CFAR、Region、Tracker、NoiseModel、同步重复周期或跨制式
`confidence`。精密时频链路仍由`examples/preview_bvsp.m`独立打开。

## 运行入口

```matlab
run('examples/preview_psd_ddc.m');
```

该入口默认读取采集程序完成后生成的固定文件：

```text
/home/lzkj/lzkj_workspace/capture/ch9364Capture.dat
```

每次采集结束后直接重新运行即可。入口先从112字节文件头读取采样率、中心频率、
模拟带宽和样点数，再按Chunk顺序执行两遍处理；不要在采集仍写文件时启动分析。

入口也接受无头CI16 `.rawiq`，其采样率、中心频率和复数sample数从同名
`.rawiq.json`清单恢复；原始文件和清单必须一起保留。

五载波合成文件可直接作为入口输入：

```matlab
sourcePath = '/home/lzkj/lzkj_workspace/matlab_docs/signal_data/synthesized_5sync_2.5MHz.rawiq';
```

该清单的RF中心为0 Hz，因此结果中的载频是相对中心的频率偏移。dPMR已放在
+200 kHz，避开默认`dcGuardHalfWidthHz = 30e3`的零中频保护区；正常结果是
五路候选全部进入DDC和协议识别。

入口使用库默认的20 dB搜索门限，所有过门限并满足最小频率间隔的候选
都会进入DDC和五制式识别，不再使用只保留最强信号的60 dB临时覆盖。

## DMR 确认规则

- 搜索ETSI TS 102 361-1表9.2中的9种有效同步；保留序列不参与识别；
- 软相关门限0.85只建立候选，不直接确认；
- Voice Sync完整48 bit硬判决最多允许3 bit误码；
- Data Sync还必须通过Golay(20,8) Slot Type，快速分类最多接受2 bit纠正，
  并输出Colour Code和Data Type；
- Reverse Channel第一版只记录候选，不单独确认；
- 文件结束没有通过验证的同步时输出`UNKNOWN`；
- 不要求同步重复，不检查60 ms或360 ms周期。

## P25 Phase 1 确认规则

- 搜索48 bit Frame Sync `5575F5FF77FF`；
- 软相关门限0.85只建立候选，完整同步硬判决最多允许3 bit误码；
- 读取同步后的33个空口symbol，并去除第12个Status Dibit；
- 使用MathWorks `bchdec`恢复BCH(63,16,23)保护的12 bit NAC和4 bit DUID；
- BCH与附加parity合计最多接受5 bit纠错；
- DUID必须属于HDU、TDU、LDU1、TSBK、LDU2、PDU或TDULC；
- 不要求多个P25 data unit重复出现。

## 其他三种制式确认规则

- dPMR：FS1/FS4验证120 bit MI/HI，FS2验证72 bit CCH，FS3验证重复END；
- NXDN96：FSW与LICH只建立候选，必须再通过LICH指定功能信道的FEC、CRC和tail；
- TETRA DMO：DSB固定字段及SCH/S全部通过才确认，不生成DSD输入流。

## 当前输出

- `frequencySearch`：平均PSD、搜索底、门限和频率候选；
- `channelizedSignals(k)`：完整时间范围的`complex single`窄带IQ；
- `identifications(k)`：载频、带宽、制式、同步类型、误码和协议参数；
- `dsdStreams(k)`：确认后的48 kHz单声道`int16`鉴频流；dPMR同时携带鉴频极性；
- `decoderResults(k)`：FME输入WAV、语音WAV、日志和非零音频状态；
- `decoderReport`：FME启动数、成功语音数、失败数和DSD适配耗时；
- `report`：PSD、DDC和识别阶段的处理报告。

`refinedEstimatedBandwidthHz`采用99%占用功率定义。窄带Welch PSD先估计并
扣除局部噪声底，只保留达到检测门限的净信号功率，再由Signal Processing
Toolbox的`obw`积分得到频率边界。旧实现取所有门限频点中最左到最右的跨度，
会被搜索窗边缘的孤立噪声点拉宽。

对中心频率431 MHz的1秒CH9364历史采集结果为：

```text
载频：437.235513 MHz
残余频偏：195.6 Hz
99%实测占用带宽：7.253 kHz
DMR标称信道间隔：12.5 kHz
```

实测占用带宽描述当前波形实际承载99%功率的频率范围；12.5 kHz描述信道规划，
二者不是同一个物理量。

窄带参数估计的Welch重叠比例由
`cfg.recognition.channelEstimate.frameOverlapRatio`控制，默认已从50%改为20%。
同一份1秒DMR窄带IQ的对照如下：

| 重叠比例 | Welch Frame数 | 残余频偏 | 99%占用带宽 |
|---|---:|---:|---:|
| 50% | 45 | 195.6 Hz | 7.253 kHz |
| 20% | 29 | 179.8 Hz | 7.294 kHz |
| 10% | 25 | 158.2 Hz | 7.276 kHz |

该重叠比例对照使用dPMR仍在0 Hz的旧版五载波文件。每条6.48秒候选分别
产生303、189和168个Frame。20%下
DMR、P25 Phase 1、NXDN96和TETRA DMO仍全部确认，四路带宽相对50%的变化
均小于0.1 kHz；10%只再减少21个Frame，但NXDN质心波动扩大，因此没有选用。
整段宽带候选搜索由`cfg.frequencySearch.frameOverlapRatio`独立控制，也已
从50%改为20%。当前0.8秒、61.44 MS/s实录的第一遍Welch Frame由11999降至
7499，两个候选的粗中心和22.5 kHz粗带宽不变；PSD阶段耗时由2.616秒降至
1.649秒。旧版6.48秒五载波合成文件的Frame由3954降至2471，四个候选保持不变，
粗中心最大变化约14 Hz。

两轮Welch的当前配置如下。第二次“文件遍历”本身只执行多候选DDC；窄带
Welch是在第二遍提取完成后，对每条候选IQ单独执行。

| 项目 | 第一轮：整段宽带候选搜索 | 第二轮：候选窄带参数估计 |
|---|---|---|
| 输入 | 原始文件采样率的宽带IQ | DDC输出的约96 kS/s候选IQ |
| NFFT | 8192 | 通常4096，短信号取不大于长度的2次幂 |
| 窗 | periodic Hann | periodic Hann |
| 重叠比例 | 20% | 20% |
| Hop | 6554 samples | 4096点时为3277 samples |
| 频率顺序 | twosided后`fftshift` | centered |
| PSD标度 | `spectrogram(..., 'psd')` | `spectrogram(..., 'psd')` |
| 汇总 | 所有完整Frame线性功率平均 | 所有完整Frame线性功率平均 |
| 后续判据 | 有效带中值底噪+20 dB、25 kHz峰间隔 | 20%分位底噪、+3 dB频点、99% `obw` |

第一轮在61.44 MS/s输入下的frequency bin间隔为7.5 kHz；第二轮在
96 kS/s、4096点条件下约为23.44 Hz。两轮都不补零生成末尾Frame，
未组成完整Frame的新样点会计入报告中的discarded tail。

DMR确认结果示例：

```text
status = confirmed
standard = DMR
trafficType = VOICE
syncType = MS_VOICE
syncBitErrors = 0
validationType = strict_48_bit_voice_sync
```

五种制式都未通过协议验证时：

```text
status = unknown
standard = UNKNOWN
reason = no_protocol_validation
```

## 真实数据回归

60 dB门限下，`1.bvsp`至`5.bvsp`全部得到：

```text
DMR / MS_VOICE / DSD stream ready
```

同步相关为0.9644至0.9952，硬同步误码为0至3。此前0.5 s
`capture/ch9364Capture.dat`也得到`MS_VOICE`，3 bit误码。

`3.bvsp`用于建立初期Neo对照基线的端到端结果：

```text
载频：432.234110 MHz
旧版最外侧门限频点跨度：约24.5 kHz
DSD输入：48 kHz单声道int16，48,000 samples
DSD-Neo：exit code 0
语音输出：8 kHz，8,640 samples
```

本次验证输出目录：

```text
artifacts/dsd/run_20260728_153006_499/
```

同一阶段的0.5 s CH9364实录也通过DSD-Neo，输出目录：

```text
artifacts/dsd/run_20260728_153322_290/
```

## CH9364中心频率重调实测

### 实验目的与采集条件

2026-07-29重新采集0.8秒CH9364数据，用于区分以下三类现象：

1. 437.235 MHz Hytera BP510 U主载波；
2. 此前位于412.293 MHz、曾被称为“三次谐波”的信号；
3. 此前位于422.125 MHz并出现有效DMR数据PDU证据的信号。

本次文件仍为固定入口：

```text
/home/lzkj/lzkj_workspace/capture/ch9364Capture.dat
```

文件头和截图给出的采集条件为：

```text
采集时长：             0.8 s
复数sample数：         49,152,000
采样率：               61.44 MS/s
接收中心频率：         433 MHz
模拟接收带宽：         52 MHz
截图中的rx1_gc_mode：  1
截图中的rx1_rf_gain：  45
```

CH9364 DAT文件头没有保存增益。`creatEngineFile.m`只写入采样率、模拟带宽
和中心频率，`wbsr.io.captureInfo`因此把`capture.gainDb`置为`NaN`。截图中的
45只能记录为本次GUI配置值；模式1为快速AGC时，它不能解释为0.8秒内保持不变的
实际接收增益。此前采集的准确增益无法从已保存DAT文件恢复。

### PSD与候选结果

整段Welch平均PSD使用18 dB搜索门限，得到：

```text
搜索噪声底： -114.222559 dBFS/Hz
绝对门限：    -96.222559 dBFS/Hz
Welch frame： 11,999
候选数：      2
协议确认数：  1
```

各关注频率的结果如下：

| 频率 | 高于搜索底 | 相对主载波 | 搜索/协议结果 |
|---|---:|---:|---|
| 437.235477 MHz | 63.301 dB | 0 dBc | `DMR / MS_VOICE / CONFIRMED` |
| 420.293620 MHz | 26.009 dB | -37.292 dBc | 进入频率候选，协议结果为`UNKNOWN` |
| 428.764523 MHz | 14.970 dB | -48.330 dBc | 共轭镜像，未达到18 dB门限 |
| 422.125000 MHz | 0.119 dB | — | 已落回噪声底，本次未形成信号 |
| 433.000000 MHz | 28.558 dB | -34.743 dBc | 直流/本振泄漏，由30 kHz零中频保护区排除 |

本次ADC样点不存在持续数字削顶。98,304,000个I/Q实数分量中只有3个达到
12-bit满量程，占约0.000003%。这只能排除明显的数字硬削顶，不能排除ADC之前
的射频或模拟基带压缩。

### 412.293 MHz信号的定性

本次中心频率由431 MHz改为433 MHz，主载波仍为约437.2355 MHz。负三阶
基带镜像的预测关系为：

```text
主载波偏移 = 437.235477 - 433
           = +4.235477 MHz

负三阶预测位置 = 433 - 3 × 4.235477
               = 420.293570 MHz

实际检测位置   = 420.293620 MHz
预测误差       ≈ 50 Hz
```

此前中心频率为431 MHz时，该信号位于412.293487 MHz。中心频率增加2 MHz后，
该信号增加约8 MHz，符合：

```text
f_image = Fc - 3 × (f_signal - Fc)
        = 4 × Fc - 3 × f_signal
```

因此该信号应统一称为“以接收中心频率为参考的负三阶非线性镜像”，而不是
BP510的射频三次谐波。真正的437.235 MHz射频三次谐波应位于约1.312 GHz，
不会位于当前420 MHz附近。

主载波与负三阶镜像的1 ms包络相关系数为0.9754，两者的突发起止高度同步，
进一步支持它们来自同一输入信号和接收链路非线性的判断。镜像相对主载波由
上次的-42.640 dBc变为本次的-37.292 dBc，恶化约5.35 dB。虽然中心频率和
AGC状态变化使两次数据不能直接用于严格的三阶截点计算，但当前模拟工作点仍
需要降低输入电平验证。

### 为什么镜像出现MS_DATA同步但不能确认

437.235477 MHz主载波通过了DMR语音验证。DSD-FME输出的有效证据包括：

```text
DMR MS/DM
Color Code = 05
Slot = 1
TGT = 1
SRC = 1
Group Call
存在非零语音WAV
```

420.293620 MHz镜像在以下时刻出现3次`MS_DATA`同步候选：

```text
0.025833 s
0.385833 s
0.745833 s
```

三次同步候选的硬同步误码均为0，但后续Slot Type分别存在3、4、3 bit错误，
Colour Code不一致，Data Type均被解为保留值15。强制送入DSD-FME后只得到
`CACH/Burst FEC ERR`和`_UNK`，没有形成有效PDU或语音。

负三阶非线性会改变原始4FSK信号的相位和频偏关系，使被破坏的语音突发仍可能
与另一类DMR同步字高度相关。同步字命中只负责建立协议候选，不能代替后续受
保护字段、FEC和CRC验证。本次快速识别链路按预期将该镜像保留为`UNKNOWN`，
没有把它误报为有效DMR数据信号。

### 422.125 MHz信号的判断边界

此前431 MHz中心频率采集中，约422.125 MHz候选高于噪声底约18.29 dB，并
出现过两个通过CRC的DMR CSBK。本次0.8秒采集中，该频率只高于噪声底
0.119 dB，附近也没有窄带谱峰。

这说明422.125 MHz不是随BP510主载波移动的负三阶镜像。后续0.5秒采集中，
该频率重新出现16次`BS_DATA`同步，DSD-FME连续解出Colour Code 7、
Capacity Plus Channel Status、Site 1和Rest LSN 1。因此它已经可以归类为
环境中的独立DMR基站/中继台控制信号，不是BP510镜像或同步字误报。

### 增益和后续复现实验

瀑布图中与DMR时隙大致同步的全带宽竖条，与强突发输入下的快速AGC增益抽动
或突发边沿宽带瞬态相符。下一轮定量比较应保持以下条件不变：

```text
中心频率：     433 MHz
采样率：       61.44 MS/s
模拟带宽：     52 MHz
采集时长：     0.8 s
PSD搜索门限：  18 dB
```

只把增益控制改为手动模式0，并从约30 dB固定增益开始；必要时增加10至20 dB
外部衰减。应分别保存“BP510开启”和“BP510关闭”数据，并在记录中手工写明
固定增益，因为现有DAT文件不能保存该参数。比较时重点观察主载波功率、
420.2936 MHz负三阶镜像相对功率、428.7645 MHz共轭镜像、433 MHz直流泄漏
以及全带宽竖条是否同步下降。

本次诊断产物：

```text
artifacts/previews/ch9364_fc433_0p8s_diagnostics.png
artifacts/previews/ch9364_fc433_0p8s_metrics.csv
artifacts/previews/ch9364_fc433_0p8s_threshold18.mat
artifacts/previews/ch9364_fc433_0p8s_threshold18_dsd.mat
artifacts/dsd/run_20260729_111410_415/
artifacts/dsd/run_20260729_111446_830/
```

### 0.5秒实录的定时问题与固定相位组修正

后续0.5秒文件头为431 MHz中心频率、61.44 MS/s和56 MHz模拟带宽。默认20 dB
门限正确找到功率最强的439.235589 MHz主载波，但原Zero-Crossing判决导向
定时器只在0.141667秒建立一个`MS_VOICE`候选：

```text
软相关：       0.863189
硬同步误码：   9 bit
允许上限：     3 bit
协议结果：     UNKNOWN
```

该录制包含60 ms周期的移动台突发，而Voice Sync所在A burst每360 ms才出现
一次；下一次同步约在0.501667秒，刚好超出文件。因此错误定时的唯一同步没有
第二次确认机会。PSD和DDC均已成功，漏检发生在4.8 ksymbol/s符号定时恢复。

Gardner非数据辅助定时器曾作为中间修正：它把这份实录恢复为0 bit，但在
17:13:30采集的下一份0.5秒数据上输出2409个symbol，两个`MS_VOICE`候选仍有
7 bit和6 bit错误；Zero-Crossing在后一份数据上反而能够通过。两种单环方案
对录制起始相位的结论相反。后一份主载波的残余频偏只有约-30.4 Hz，因此根因
不是载频偏移，而是自由运行定时环在约30 ms TDMA空档噪声中改变了symbol计数。

当前`fsk4800SymbolViews`不再运行自由定时环。鉴频固定为48 kHz，即
4.8 ksymbol/s下每symbol恰好10 sample；代码穷举0至9这10个0-based整数
sample相位。DMR、P25和NXDN分别在每个相位上完成同步和协议校验，同一制式
有多个相位通过时，依次按同步误码、受保护字段误码、软相关、时间和相位择优。
所选相位写入`protocolParameters.timingPhaseDiscriminatorSamples`。

4.8 ksymbol/s路径直接使用Hz鉴频值，并在同步位置拟合本地频偏阶梯，
`1944 Hz`或诊断中使用过的`3000 Hz`都不再是定时参数；相应配置字段已删除。
dPMR的2.4 ksymbol/s支路仍保持Zero-Crossing，本阶段没有改变其行为。

固定相位组的三份实录结果如下：

| 实录与候选 | 当前结果 | 协议证据 |
|---|---|---|
| 最新0.5秒，439.235426 MHz | `DMR / MS_VOICE / CONFIRMED` | 相位1，相关0.996365，0 bit |
| 最新0.5秒，434.45–434.55 MHz四个杂散 | `UNKNOWN` | 10个相位均无协议验证 |
| 上一份0.5秒，439.235589 MHz | `DMR / MS_VOICE / CONFIRMED` | 相位1，相关0.995400，0 bit |
| 上一份0.5秒，422.125267 MHz | `DMR / BS_DATA / CONFIRMED` | 相位0，相关0.977485，同步0 bit，Slot Type纠正2 bit，`CC7 / CSBK` |
| 上一份0.5秒，406.293350 MHz | `UNKNOWN` | 主载波负三阶镜像，协议验证未通过 |
| 0.8秒，437.235498 MHz | `DMR / MS_VOICE / CONFIRMED` | 相位8，相关0.996793，0 bit |
| 0.8秒，420.293552 MHz | `UNKNOWN` | 负三阶镜像只在纠错极限形成一次Slot Type |

420.293552 MHz镜像的三次`MS_DATA`同步仍真实存在。在最后一次突发的部分相位
上，Golay能够用恰好3 bit把Slot Type纠成`CC1 / RATE_ONE_DATA`；前两次仍为
保留Data Type。真实422.125267 MHz基站的16次`CC7 / CSBK`在最佳相位稳定为
0至2 bit。由于10相位把试探次数扩大，Golay解码器仍保留3 bit纠错能力，但
快速分类新增`maximumSlotTypeBitErrors = 2`，不在纠错能力边界确认制式。

最新原始文件端到端回归使用默认20 dB门限，搜索底为-114.008903 dBFS/Hz，
5个候选中只确认主载波。总耗时18.3428秒，其中PSD 1.6678秒、DDC
12.4832秒、五候选识别0.7708秒。0.5秒单候选的相位组约占194 KiB；
相对Gardner参考路径，4.8 ksymbol/s支路增加约6.7至9.7 ms/候选。
随后DSD-FME只启动主载波，输出3360个8 kHz非零语音sample，即0.42秒；
四个`UNKNOWN`杂散全部在后端启动前跳过。

合成回归覆盖96 kS/s输入的20个起点，对应48 kHz鉴频网格的整数和半sample
位置，并补充标称频偏75%、95%和125%三种比例。全部10个相位都实际成为过
最优相位，所有用例均以0 bit通过，最低软相关为0.9997。全量
`tests.runAll()`和相关MATLAB`checkcode`均通过。

当前回归产物：

```text
artifacts/previews/ch9364_fc431_0p5s_fixed_phase_bank.mat
artifacts/previews/ch9364_fc431_0p5s_fixed_phase_bank_dsd.mat
artifacts/dsd/run_20260729_180147_749/
```

此前Gardner产物继续保留为中间诊断对照，不代表当前生产定时路径。

## DSD-FME单后端适配

`wbsr.dsd.decode`先为每个确认候选写一份48 kHz、单声道、16-bit鉴频WAV，
再统一交给DSD-FME。正式链路不再保留按制式选择Neo/FME的配置，也不再依赖
DSD-Neo AppImage；AppImage文件只作为已有交叉验证样本保留。

各制式使用已经过同输入对照的固定参数：

```text
DMR         -> -fs -mg -l
P25_PHASE1  -> -f1
dPMR正常极性 -> -fm
dPMR反向极性 -> -fm -xd
NXDN96      -> -fn
```

DMR输入已经在MATLAB中完成9.5 kHz信道低通，`-l`避免FME再次滤波；
`-mg`使用与DMR波形相符的GFSK优化。缺少这两个参数时，完整DMR源只能输出
7.56秒语音；加入后恢复到19.08秒。

运行目录只保留FME输出：

```text
run_xxx/
  input/candidate_xx_input.wav
  decoded/fme/
  logs/fme/
```

当前DSD-FME构建在`-o null`下不会为`-w`执行语音合成，因此适配器使用
`-o -`激活合成，将stdout实时PCM丢弃，并把stderr单独保存为日志。成功状态
不仅要求WAV存在和长度非零，还会分批扫描文件，拒绝全零静音输出。

MATLAB进程的`LD_LIBRARY_PATH`优先指向自带的旧版`libstdc++`，直接启动系统
DSD-FME会缺少`GLIBCXX_3.4.29`。适配器只对FME子进程执行
`env -u LD_LIBRARY_PATH`，使它恢复使用系统运行库，不改变MATLAB本身。

同一48 kHz鉴频WAV的交叉验证结果如下。Neo列使用v2.4.0和v3.0.0 nightly；
两版在DMR和P25上的结果相同。

| 制式与输入 | DSD-FME | DSD-Neo | 结论 |
|---|---|---|---|
| DMR，6.48秒五载波合成输入 | 13个VC，4.68秒语音，64个audio error | 13个VC，4.68秒语音，91个audio error | FME较好 |
| DMR，27.63秒完整源 | 53个VC，19.08秒语音，663个audio error | 53个VC，19.08秒语音，1018个audio error | FME较好 |
| P25 Phase 1，19.56秒完整源 | 41个LDU1，14.40秒语音，504个audio error、77个header error | 41个LDU1，11.52秒语音，1474个audio error、294个header error | FME明显较好 |
| dPMR，5秒重复片段 | 15个FS2，2.32秒语音，164个audio error | 15个FS2，2.40秒语音，161个audio error | 基本相当 |
| NXDN96，28.52秒完整源 | 20.68秒语音，RAN 40、Src 1203、TG 0 | 0.44秒语音，错误RAN 48 | FME明显较好 |

dPMR同步搜索使用相关幅度同时发现两种鉴频极性，再用拟合得到的带符号频偏
恢复同步和受保护块。`protocolParameters.polarityInverted`把判定传到DSD流；
PCM保留原方向，FME适配器只在反向极性时增加`-xd`，避免重复翻转。

30.5秒参考源`dpmr_1_48000.rawiq`无需手工共轭即可确认`FS1 / inverted`，
估计频偏阶梯345.36 Hz、最外层频偏1036.08 Hz。正式FME链路使用
`-fm -xd`并得到28.72秒非静音语音：

```text
artifacts/dsd/run_20260729_104510_411/
```

仓库内Neo v1.0.0还有一个独立问题：`-fm`实际进入M17模式并产生0秒语音，
新版Neo虽已修复，但没有在其他三种制式上超过FME。Neo已经从正式执行链路
和配置中移除，只保留历史对照结果。

全部对照输入、语音和日志保存在：

```text
artifacts/dsd/backend_comparison_20260729/
```

## RAWIQ五载波回归

输入`matlab_docs/signal_data/synthesized_5sync_2.5MHz.rawiq`为2.5 MS/s、
6.48秒的无头CI16合成文件。同名JSON给出五路制式和相对频偏。2026-07-30
重新生成的数据把dPMR从0 Hz移到+200 kHz，因此保持默认30 kHz零中频保护时，
五路信号都能进入候选。

默认20 dB搜索门限得到5个候选并全部确认：

```text
+200.066 kHz  dPMR        FS1/FS2/FS3/FS4 + protected block，DSD ready
-800.003 kHz  DMR         Data Sync + Slot Type，DSD ready
-399.646 kHz  P25_PHASE1  Frame Sync + NID，DSD ready
+400.144 kHz  NXDN96      protected channel CRC + tail，DSD ready
+800.297 kHz  TETRA_DMO   DSB + SCH/S，不生成DSD输入
```

完整PSD、五路Direct DDC和五制式验证耗时17.684秒，其中PSD为1.059秒、
DDC为8.756秒、协议识别为4.066秒。dPMR细化载频为+200.060 kHz，残余频偏
-6.2 Hz，99%占用带宽4.296 kHz。

同一次完整工程入口回归中，四路4FSK候选均由DSD-FME生成非零语音，
TETRA按设计在协议确认后停止：

```text
dPMR        decoded
DMR         decoded
P25_PHASE1  decoded
NXDN96      decoded
TETRA_DMO   按设计在协议确认后停止
```

本次运行目录：

```text
artifacts/dsd/run_20260730_093615_673/
```

## P25 合成回归

已知NID向量`NAC=0x293, DUID=0x7`编码为：

```text
2937F88514ABAECC
```

合成C4FM信号可以恢复`NAC=0x293, DUID=LDU1`并生成48 kHz DSD输入。
分类门限接受5 bit NID错误，6 bit错误拒绝；保留DUID也会拒绝。

另外使用理想48 kHz鉴频流构造完整TDU，初期Neo对照能够连续输出：

```text
Sync: +P25p1
NAC/CC: 293
TDU
```

这项测试确认了Frame Sync之后的NID空口位序、Status Dibit位置、附加
parity以及PCM电平映射。单元测试使用的矩形频偏跳变IQ只用于识别器边界
回归，不作为符合发射成形规范的P25波形或外部后端性能样本。

## 下一步

使用真实dPMR、NXDN96和TETRA DMO采集文件标定接收机门限；协议常量、FEC和
CRC不随样本调整。
