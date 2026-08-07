function protocol = protocol()
%PROTOCOL 返回TETRA DMO同步突发快速确认所需的空口常量。

protocol.standard = 'TETRA_DMO';
protocol.modulation = 'PI_4_DQPSK';
protocol.channelAccess = 'TDMA';
protocol.symbolRateHz = 18e3;
protocol.bitRateHz = 36e3;
protocol.slotSymbolCount = 255;
protocol.slotBitCount = 510;
protocol.nominalChannelBandwidthHz = 25e3;
protocol.frontendSampleRateHz = 72e3;

% 以下位置均为一个510 bit DMO时隙内的一基索引。同步训练序列确定
% 时隙原点，P3、频率校正序列和SCH/S共同排除偶然模板碰撞。
protocol.preambleStartBit = 35;
protocol.preambleBits = logical([0 0 0 1 0 1 0 0 0 1 1 1]).';
protocol.frequencyStartBit = 49;
protocol.frequencyBits = logical([ones(1, 8), zeros(1, 64), ones(1, 8)]).';
protocol.schSStartBit = 129;
protocol.schSEndBit = 248;
protocol.syncTrainingStartBit = 249;
protocol.syncTrainingBits = logical([1 1 0 0 0 0 0 1 1 0 0 1 1 1 0 0 1 1 1 0 1 0 0 1 1 1 0 0 0 0 0 1 1 0 0 1 1 1]).';
protocol.tailStartBit = 503;
protocol.tailBits = false(2, 1);
end
