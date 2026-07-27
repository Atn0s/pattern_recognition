function definitions = protocolDefinitions()
%PROTOCOLDEFINITIONS 返回当前轻量物理层识别支持的制式参数。
%
% syncTemplates 中的每个 cell 都是按标称 4FSK 电平表示的同步字。阈值和
% 周期条件只用于制式确认，不参与 PDU、CRC 或 FEC 解码。

dmrTemplates = {hexTo4FskLevels('755FD7DF75F7'), hexTo4FskLevels('7F7D5DD57DFD'), ...
    hexTo4FskLevels('DFF57D75DF5D'), hexTo4FskLevels('D5D7F77FD757')};
p25Templates = {hexTo4FskLevels('5575F5FF77FF')};
dpmrTemplates = {dibitsTo4FskLevels('111333331133131131111313'), dibitsTo4FskLevels('113333131331'), ...
    dibitsTo4FskLevels('133131333311'), dibitsTo4FskLevels('333111113311313313333131')};
nxdnTemplates = {[-3; 1; -3; 3; -3; -3; 3; 3; -1; 3]};

definitions = repmat(emptyDefinition(), 5, 1);

% syncThreshold 是 0..1 的归一化相关门限；minimumPeakDistanceSamples
% 和 periodToleranceSamples 都使用 48 kS/s 鉴频波形的样点坐标。
% minimum* 字段共同构成 confirmed 门槛，数值来自五份现有基带样本。
dmr = makeFskDefinition('DMR', '4FSK', '2-slot TDMA', 4800, 12.5e3, 1944, 9.5e3);
dmr.syncTemplates = dmrTemplates;
dmr.syncThreshold = 0.55;
dmr.minimumPeakDistanceSamples = 800;
dmr.framePeriodSec = 60e-3;
dmr.periodToleranceSamples = 30;
dmr.minimumSyncCount = 6;
dmr.minimumMaximumScore = 0.65;
dmr.minimumPeriodicPairCount = 2;
dmr.minimumPeriodicityRatio = 0.08;
definitions(1) = dmr;

p25 = makeFskDefinition('P25_PHASE1', 'C4FM/4FSK', 'FDMA', 4800, 12.5e3, 1944, 9.5e3);
p25.syncTemplates = p25Templates;
p25.syncThreshold = 0.62;
p25.minimumPeakDistanceSamples = 1200;
p25.framePeriodSec = 180e-3;
p25.periodToleranceSamples = 60;
p25.minimumSyncCount = 2;
p25.minimumMaximumScore = 0.80;
p25.minimumPeriodicPairCount = 1;
p25.minimumPeriodicityRatio = 0.10;
definitions(2) = p25;

dpmr = makeFskDefinition('dPMR', '4FSK', 'FDMA', 2400, 6.25e3, 1050, 3.5e3);
dpmr.syncTemplates = dpmrTemplates;
dpmr.syncThreshold = 0.82;
dpmr.minimumPeakDistanceSamples = 1200;
dpmr.framePeriodSec = 160e-3;
dpmr.periodToleranceSamples = 60;
dpmr.minimumSyncCount = 3;
dpmr.minimumMaximumScore = 0.84;
dpmr.minimumPeriodicPairCount = 2;
dpmr.minimumPeriodicityRatio = 0.10;
definitions(3) = dpmr;

nxdn = makeFskDefinition('NXDN96', '4FSK', 'FDMA', 4800, 12.5e3, 2400, 6.5e3);
nxdn.syncTemplates = nxdnTemplates;
nxdn.syncThreshold = 0.70;
nxdn.minimumPeakDistanceSamples = 900;
nxdn.framePeriodSec = 40e-3;
nxdn.periodToleranceSamples = 30;
nxdn.minimumSyncCount = 6;
nxdn.minimumMaximumScore = 0.75;
nxdn.minimumPeriodicPairCount = 5;
nxdn.minimumPeriodicityRatio = 0.20;
definitions(4) = nxdn;

% TETRA 不使用 4FSK 同步相关。它在独立探针中以 18 ksym/s
% pi/4-DQPSK 定时质量、DMO 同步训练序列和 510 bit 周期确认。
tetra = emptyDefinition();
tetra.standard = 'TETRA_DMO';
tetra.modulation = 'pi/4-DQPSK';
tetra.channelAccess = '4-slot TDMA';
tetra.symbolRateHz = 18e3;
tetra.decoderSampleRateHz = 72e3;
tetra.samplesPerSymbol = 4;
tetra.nominalChannelBandwidthHz = 25e3;
tetra.nominalDeviationHz = NaN;
tetra.framePeriodSec = 510 / (2 * tetra.symbolRateHz);
definitions(5) = tetra;
end

function definition = makeFskDefinition(standard, modulation, channelAccess, symbolRateHz, nominalChannelBandwidthHz, nominalDeviationHz, frontendCutoffHz)
definition = emptyDefinition();
definition.standard = standard;
definition.modulation = modulation;
definition.channelAccess = channelAccess;
definition.symbolRateHz = symbolRateHz;
definition.decoderSampleRateHz = 48e3;
definition.samplesPerSymbol = definition.decoderSampleRateHz / symbolRateHz;
definition.nominalChannelBandwidthHz = nominalChannelBandwidthHz;
definition.nominalDeviationHz = nominalDeviationHz;
definition.frontendCutoffHz = frontendCutoffHz;
end

function definition = emptyDefinition()
definition.standard = '';
definition.modulation = '';
definition.channelAccess = '';
definition.symbolRateHz = NaN;
definition.decoderSampleRateHz = NaN;
definition.samplesPerSymbol = NaN;
definition.nominalChannelBandwidthHz = NaN;
definition.nominalDeviationHz = NaN;
definition.frontendCutoffHz = NaN;
definition.syncTemplates = {};
definition.syncThreshold = NaN;
definition.minimumPeakDistanceSamples = NaN;
definition.framePeriodSec = NaN;
definition.periodToleranceSamples = NaN;
definition.minimumSyncCount = NaN;
definition.minimumMaximumScore = NaN;
definition.minimumPeriodicPairCount = NaN;
definition.minimumPeriodicityRatio = NaN;
end

function levels = hexTo4FskLevels(hexText)
bits = reshape(dec2bin(hex2dec(hexText.'), 4).', 1, []);
dibits = reshape(bits, 2, []).';
levels = zeros(size(dibits, 1), 1);
for dibitIndex = 1:size(dibits, 1)
    pair = dibits(dibitIndex, :);
    if isequal(pair, '01')
        levels(dibitIndex) = 3;
    elseif isequal(pair, '00')
        levels(dibitIndex) = 1;
    elseif isequal(pair, '10')
        levels(dibitIndex) = -1;
    else
        levels(dibitIndex) = -3;
    end
end
end

function levels = dibitsTo4FskLevels(dibitText)
dibitValues = double(dibitText(:) - '0');
levelTable = [1; 3; -1; -3];
levels = levelTable(dibitValues + 1);
end
