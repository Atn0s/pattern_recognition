function result = runTetraKitInputStreamSeamSmoke()
%RUNTETRAKITINPUTSTREAMSEAMSMOKE 验证统一构造器与tetra-kit适配器完全等价。

channelizedSignal.candidateRank = 3;
channelizedSignal.sourceSampleStart = uint64(120);
channelizedSignal.sourceSampleEnd = uint64(9120);

identification.status = 'confirmed';
identification.standard = 'TETRA_TMO';
identification.estimatedCarrierRfFrequencyHz = 423.375e6;

hardDecision.internalFormat = 'logical_column_one_bit_per_element';
hardDecision.externalFormat = 'uint8_one_bit_per_byte';
hardDecision.bitRateHz = 36e3;
hardDecision.bits = logical(repmat([0; 1; 1; 0], 32, 1));
hardDecision.bitCount = uint64(numel(hardDecision.bits));
hardDecision.frequencyOffsetHz = -218.75;

adapterStream = sigproc.decoder.tetraKit.makeInputStream( ...
    channelizedSignal, identification, hardDecision);
publicStream = sigproc.decoder.makeInputStream( ...
    channelizedSignal, identification, hardDecision);
assert(isequaln(adapterStream, publicStream));
assert(adapterStream.ready);
assert(strcmp(adapterStream.backendHint, 'tetra-kit'));
assert(strcmp(adapterStream.standard, 'TETRA_TMO'));
assert(isequal(adapterStream.bits, hardDecision.bits));
assert(adapterStream.bitCount == hardDecision.bitCount);

unconfirmedIdentification = identification;
unconfirmedIdentification.status = 'unknown';
unconfirmedIdentification.standard = 'UNKNOWN';
unconfirmedIdentification.reason = 'no_protocol_validation';
unconfirmedIdentification.residualFrequencyOffsetHz = 0;
unconfirmedStream = sigproc.decoder.makeInputStream( ...
    channelizedSignal, unconfirmedIdentification, struct());
assert(~unconfirmedStream.ready);
assert(strcmp(unconfirmedStream.reason, 'no_protocol_validation'));

result.passed = true;
result.bitCount = adapterStream.bitCount;
result.backendHint = adapterStream.backendHint;
end
