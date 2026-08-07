function message = decodeMessageBlock(receivedBits)
%DECODEMESSAGEBLOCK 解码FS1/FS4后120 bit MI或HI保护块。
%
% 快速分类只要求验证72 bit信息、CRC8和十个Hamming码字，不在这里
% 继续解释不同Message Type对应的完整上层字段。

message = sigproc.recognition.dpmr.decodeInterleavedBlock(receivedBits, 72, 8);
message.messageType = bitsToInteger(message.informationBits(1:5));
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
