function nid = decodeNid(receivedBits, maximumBitErrors)
%DECODENID BCH解码P25的64 bit Network Identifier。
%
% receivedBits按空口顺序包含63 bit BCH码字和1 bit附加parity。
% maximumBitErrors限制快速分类愿意接受的总纠错数，不改变BCH本身能力。

receivedBchBits = double(receivedBits(1:63).');
[decodedInformation, bchCorrectedBitCount] = bchdec(gf(receivedBchBits), 63, 16);
informationBits = decodedInformation.x(:) ~= 0;
nac = bitsToUnsigned(informationBits(1:12));
duid = bitsToUnsigned(informationBits(13:16));

% P25附加parity由DUID决定：LDU1(0101)和LDU2(1010)为1，其余为0。
expectedParityBit = duid == 5 || duid == 10;
parityBitErrorCount = double(receivedBits(64) ~= expectedParityBit);
if bchCorrectedBitCount < 0
    correctedBitCount = inf;
else
    correctedBitCount = bchCorrectedBitCount + parityBitErrorCount;
end

protocol = sigproc.recognition.p25.protocol();
duidIndex = find(protocol.legalDuidValues == duid, 1);
nid.valid = ~isempty(duidIndex) && correctedBitCount <= maximumBitErrors;
nid.bchDecodePassed = bchCorrectedBitCount >= 0;
nid.correctedBitCount = correctedBitCount;
nid.bchCorrectedBitCount = bchCorrectedBitCount;
nid.parityBitErrorCount = parityBitErrorCount;
nid.informationBits = informationBits;
nid.nac = nac;
nid.duid = duid;
if isempty(duidIndex)
    nid.duidName = 'RESERVED';
    nid.trafficType = '';
else
    nid.duidName = protocol.duidNames{duidIndex};
    nid.trafficType = protocol.trafficTypes{duidIndex};
end
end

function value = bitsToUnsigned(bits)
bitWeights = 2 .^ (numel(bits) - 1:-1:0).';
value = sum(double(bits(:)) .* bitWeights);
end
