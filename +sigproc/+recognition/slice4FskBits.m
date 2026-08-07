function bits = slice4FskBits(normalizedLevels)
%SLICE4FSKBITS 将归一化四电平软符号切片为空口dibit。
%
% normalizedLevels每行对应一个4FSK symbol，标称电平为-3、-1、+1、
% +3。输出bits按时间顺序每两个元素组成一个dibit。

allowedLevels = [-3, -1, 1, 3];
levelDistance = abs(normalizedLevels(:) - allowedLevels);
[~, nearestLevelIndex] = min(levelDistance, [], 2);
hardLevels = allowedLevels(nearestLevelIndex).';

bits = false(2 * numel(hardLevels), 1);
for symbolIndex = 1:numel(hardLevels)
    if hardLevels(symbolIndex) == 3
        dibit = [false; true];
    elseif hardLevels(symbolIndex) == 1
        dibit = [false; false];
    elseif hardLevels(symbolIndex) == -1
        dibit = [true; false];
    else
        dibit = [true; true];
    end
    bits(2 * symbolIndex - 1:2 * symbolIndex) = dibit;
end
end
