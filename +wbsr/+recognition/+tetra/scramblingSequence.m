function sequence = scramblingSequence(bitCount)
%SCRAMBLINGSEQUENCE 生成DMO同步突发使用的全零30 bit colour code扰码。
%
% SCH/S位于DSB中，协议规定用全零colour code。state索引覆盖
% k=-31到bitCount，直接保留规范递推式的坐标含义。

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
