function protocol = protocol()
%PROTOCOL 返回单个 TMO 同步突发快速识别所需的空口常量。

trainingSequences = sigproc.recognition.tetra_tmo.trainingSequences();

protocol.standard = 'TETRA_TMO';
protocol.modulation = 'PI_4_DQPSK';
protocol.channelAccess = 'TDMA';
protocol.symbolRateHz = 18e3;
protocol.bitsPerSymbol = 2;
protocol.bitRateHz = protocol.symbolRateHz * protocol.bitsPerSymbol;
protocol.frontendSamplesPerSymbol = 4;
protocol.frontendSampleRateHz = protocol.symbolRateHz * protocol.frontendSamplesPerSymbol;
protocol.slotSymbolCount = 255;
protocol.slotBitCount = 510;
protocol.nominalChannelBandwidthHz = 25e3;

% 以下位置均为一个 510 bit 同步突发内的 MATLAB 一基索引。38 bit
% 训练序列只建立候选，制式确认必须继续通过固定位置的 BSCH CRC。
protocol.bschStartBitIndex = 95;
protocol.bschAirBitCount = 120;
protocol.syncTrainingStartBitIndex = 215;
protocol.syncTrainingBits = trainingSequences.sync;

% BSCH 使用全零 extended colour code；初始状态中的两个固定 1 对应
% Osmocom/tetra-kit 的 0x00000003。该序列同时用于扰码和解扰。
protocol.bschScramblingBits = makeBschScramblingBits(protocol.bschAirBitCount);
protocol.crcPolynomial = uint16(hex2dec('1021'));
protocol.crcInitialValue = uint16(hex2dec('FFFF'));
protocol.crcExpectedResidual = uint16(hex2dec('1D0F'));
end

function sequence = makeBschScramblingBits(bitCount)
stateIndexOffset = 32;
state = false(bitCount + stateIndexOffset, 1);
state(-31 + stateIndexOffset) = true;
state(-30 + stateIndexOffset) = true;
taps = [1 2 4 5 7 8 10 11 12 16 22 23 26 32];

for bitIndex = 1:bitCount
    nextBit = false;
    for tap = taps
        nextBit = xor(nextBit, state(bitIndex - tap + stateIndexOffset));
    end
    state(bitIndex + stateIndexOffset) = nextBit;
end
sequence = state((1:bitCount) + stateIndexOffset);
end
