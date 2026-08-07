function block = decodeProtectedBlock(frameBits, frameInfo)
%DECODEPROTECTEDBLOCK 按LICH指示解码帧内第一个CRC保护功能信道。

block.valid = false;
block.channel = frameInfo.validationBlock;
block.ran = NaN;
block.errorCount = inf;
block.reason = 'unsupported_nxdn_functional_channel';

if strcmp(frameInfo.validationBlock, 'SACCH')
    decoded = sigproc.recognition.nxdn.decodeConvolutionalBlock(frameBits(17:76), 12, 5, [1 1 1 1 1 0 1 1 1 1 1 0]);
    informationBits = decoded.bits(1:26);
    receivedCrcValue = bitsToInteger(decoded.bits(27:32));
    crcPassed = receivedCrcValue == sigproc.recognition.nxdn.crc6(informationBits);
    tailPassed = ~any(decoded.bits(33:36));
    block.valid = crcPassed && tailPassed;
    block.ran = bitsToInteger(informationBits(3:8));
    block.structure = bitsToInteger(informationBits(1:2));
elseif strcmp(frameInfo.validationBlock, 'UDCH') || strcmp(frameInfo.validationBlock, 'FACCH2')
    decoded = sigproc.recognition.nxdn.decodeConvolutionalBlock(frameBits(17:364), 12, 29, [1 1 1 0 1 1 1 1 1 1 1 0 1 1]);
    informationBits = decoded.bits(1:184);
    receivedCrcValue = bitsToInteger(decoded.bits(185:199));
    crcPassed = receivedCrcValue == sigproc.recognition.nxdn.crc15(informationBits);
    tailPassed = ~any(decoded.bits(200:203));
    block.valid = crcPassed && tailPassed;
    block.ran = bitsToInteger(informationBits(3:8));
    block.structure = bitsToInteger(informationBits(1:2));
elseif strcmp(frameInfo.validationBlock, 'CAC_OUTBOUND')
    decoded = sigproc.recognition.nxdn.decodeConvolutionalBlock(frameBits(17:316), 12, 25, [1 1 1 0 1 1 1 1 1 1 1 0 1 1]);
    crcPassed = sigproc.recognition.nxdn.crc16Cac(decoded.bits(1:171)) == 0;
    tailPassed = ~any(decoded.bits(172:175));
    nullPassed = ~any(decoded.bits(153:155));
    block.valid = crcPassed && tailPassed && nullPassed;
    block.ran = bitsToInteger(decoded.bits(3:8));
    block.structure = bitsToInteger(decoded.bits(1:2));
elseif strcmp(frameInfo.validationBlock, 'CAC_LONG_INBOUND')
    decoded = sigproc.recognition.nxdn.decodeConvolutionalBlock(frameBits(17:268), 12, 21, [1 0 1 1 1 1 1 0 1 0 1 0 1 1 1 1 1 0 1 1 1 1 1 1 1 1]);
    crcPassed = sigproc.recognition.nxdn.crc16Cac(decoded.bits(1:152)) == 0;
    tailPassed = ~any(decoded.bits(153:156));
    block.valid = crcPassed && tailPassed;
    block.ran = bitsToInteger(decoded.bits(3:8));
    block.structure = bitsToInteger(decoded.bits(1:2));
elseif strcmp(frameInfo.validationBlock, 'CAC_SHORT_INBOUND')
    decoded = sigproc.recognition.nxdn.decodeConvolutionalBlock(frameBits(17:268), 12, 21, [1 1]);
    crcPassed = sigproc.recognition.nxdn.crc16Cac(decoded.bits(1:122)) == 0;
    tailPassed = ~any(decoded.bits(123:126));
    nullPassed = ~any(decoded.bits(105:106));
    block.valid = crcPassed && tailPassed && nullPassed;
    block.ran = bitsToInteger(decoded.bits(3:8));
    block.structure = bitsToInteger(decoded.bits(1:2));
else
    return;
end

block.errorCount = decoded.errorCount;
if block.valid
    block.reason = 'nxdn_protected_channel_crc_and_tail_verified';
else
    block.reason = 'nxdn_protected_channel_crc_or_tail_failed';
end
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
