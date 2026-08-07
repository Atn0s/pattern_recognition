function cch = decodeCch(receivedBits)
%DECODECCH 解码FS2后72 bit控制信道块，并检查Hamming码和CRC7。

protectedBlock = sigproc.recognition.dpmr.decodeInterleavedBlock(receivedBits, 41, 7);
informationBits = protectedBlock.informationBits;

cch = protectedBlock;
cch.frameNumber = bitsToInteger(informationBits(1:2));
cch.idHalf = bitsToInteger(informationBits(3:14));
cch.communicationMode = bitsToInteger(informationBits(15:17));
cch.version = bitsToInteger(informationBits(18:19));
cch.communicationFormat = bitsToInteger(informationBits(20:21));
cch.emergencyPriority = informationBits(22);
cch.slowData = bitsToInteger(informationBits(24:41));
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
