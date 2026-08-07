function sequence = pn9Sequence(dibitCount)
%PN9SEQUENCE 生成每个NXDN帧从固定状态重新开始的PN9序列。
%
% sequence为dibitCount×1 logical；true表示该空口dibit的MSB需要
% 翻转。相同操作同时完成发送端加扰和接收端解扰。

protocol = sigproc.recognition.nxdn.protocol();
registerValue = protocol.pn9Seed;
sequence = false(dibitCount, 1);
for dibitIndex = 1:dibitCount
    sequence(dibitIndex) = bitget(registerValue, 1) ~= 0;
    feedbackBit = xor(bitget(registerValue, 5) ~= 0, bitget(registerValue, 1) ~= 0);
    registerValue = bitshift(registerValue, -1);
    if feedbackBit
        registerValue = bitor(registerValue, bitshift(uint16(1), 8));
    end
end
end
