function descrambledDibits = descrambleDibits(receivedDibits)
%DESCRAMBLEDIBITS 对FSW之后的NXDN dibit执行对称PN9解扰。

descrambledDibits = uint8(receivedDibits(:));
invertMostSignificantBit = sigproc.recognition.nxdn.pn9Sequence(numel(descrambledDibits));
descrambledDibits(invertMostSignificantBit) = bitxor(descrambledDibits(invertMostSignificantBit), uint8(2));
end
