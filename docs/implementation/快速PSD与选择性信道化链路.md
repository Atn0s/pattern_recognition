# 快速 PSD、多制式识别与 DSD 链路

> 更新时间：2026-07-28
> 当前状态：五种制式均已接入；四种4FSK制式可输出DSD输入，TETRA只确认类型

## 当前流程

```text
输入文件
  -> 第一遍：整段Welch平均PSD和频率候选
  -> 第二遍：一次读取文件，对所有候选执行Direct DDC
  -> 每个候选的完整时长96 kS/s窄带IQ
  -> 细化载频、残余频偏和占用带宽
  -> 4.8 ksymbol/s、2.4 ksymbol/s和TETRA差分相位三条轻量视图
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
  -> DMR/P25/dPMR/NXDN96：48 kHz单声道int16鉴频流 -> DSD-Neo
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

入口使用库默认的20 dB搜索门限，所有过门限并满足最小频率间隔的候选
都会进入DDC和五制式识别，不再使用只保留最强信号的60 dB临时覆盖。

## DMR 确认规则

- 搜索ETSI TS 102 361-1表9.2中的9种有效同步；保留序列不参与识别；
- 软相关门限0.85只建立候选，不直接确认；
- Voice Sync完整48 bit硬判决最多允许3 bit误码；
- Data Sync还必须通过Golay(20,8) Slot Type，并输出Colour Code和Data Type；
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
- `dsdStreams(k)`：确认后的48 kHz单声道`int16`鉴频流；
- `neoResults(k)`：DSD-Neo状态及输入WAV、语音WAV和日志路径；
- `report`：PSD、DDC、识别和DSD适配耗时。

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

同步相关为0.9644至0.9952，硬同步误码为0至3。当前0.5 s
`capture/ch9364Capture.dat`也得到`MS_VOICE`，3 bit误码。

`3.bvsp`端到端结果：

```text
载频：432.234110 MHz
占用带宽：约24.5 kHz
DSD输入：48 kHz单声道int16，48,000 samples
DSD-Neo：exit code 0
语音输出：8 kHz，8,640 samples
```

本次验证输出目录：

```text
artifacts/dsd/run_20260728_153006_499/
```

当前0.5 s CH9364实录也通过DSD-Neo，输出目录：

```text
artifacts/dsd/run_20260728_153322_290/
```

## RAWIQ五载波回归

输入`matlab_docs/signal_data/synthesized_5sync_2.5MHz.rawiq`为2.5 MS/s、
6.48秒的无头CI16合成文件。同名JSON给出五路制式和相对频偏；本次保持默认
30 kHz零中频保护，因此位于0 Hz的dPMR不进入候选，留待后续单独处理。

默认20 dB搜索门限得到4个候选并全部确认：

```text
-800.022 kHz  DMR         Data Sync + Slot Type，DSD ready
-399.642 kHz  P25_PHASE1  Frame Sync + NID，DSD ready
+400.147 kHz  NXDN96      protected channel CRC + tail，DSD ready
+800.265 kHz  TETRA_DMO   DSB + SCH/S，不生成DSD输入
```

完整PSD、四路Direct DDC和五制式验证耗时21.258秒。该结果验证RAWIQ输入
到协议确认的闭环，不把零中频dPMR或DSD-Neo外部解码计入本次Gate。

## P25 合成回归

已知NID向量`NAC=0x293, DUID=0x7`编码为：

```text
2937F88514ABAECC
```

合成C4FM信号可以恢复`NAC=0x293, DUID=LDU1`并生成48 kHz DSD输入。
分类门限接受5 bit NID错误，6 bit错误拒绝；保留DUID也会拒绝。

另外使用理想48 kHz鉴频流构造完整TDU，DSD-Neo能够连续输出：

```text
Sync: +P25p1
NAC/CC: 293
TDU
```

这项测试确认了Frame Sync之后的NID空口位序、Status Dibit位置、附加
parity以及PCM电平映射。单元测试使用的矩形频偏跳变IQ只用于识别器边界
回归，不作为符合发射成形规范的P25波形或DSD-Neo解调性能样本。

## 下一步

使用真实dPMR、NXDN96和TETRA DMO采集文件标定接收机门限；协议常量、FEC和
CRC不随样本调整。
