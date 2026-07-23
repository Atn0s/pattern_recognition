function [source, chunk, done] = fileSourceRead(source)
%FILESOURCEREAD Read the next sequential complex-single IqChunk.

if source.nextSample >= source.totalSamples
    chunk = [];
    done = true;
    return;
end

requested = min(uint64(source.chunkSamples), ...
    source.totalSamples - source.nextSample);
interleaved = fread(source.fid, double(2 * requested), '*int16');
if numel(interleaved) ~= double(2 * requested)
    error('wbsr:io:fileSourceRead:ShortRead', ...
        'The IQ file ended before the expected sample position.');
end

scale = single(source.iqScale);
i = single(interleaved(1:2:end)) ./ scale;
q = single(interleaved(2:2:end)) ./ scale;
startSample = source.nextSample;
endSample = startSample + requested;

chunk = struct( ...
    'iq', complex(i, q), ...
    'sampleRateHz', source.sampleRateHz, ...
    'centerFrequencyHz', source.centerFrequencyHz, ...
    'sourceSampleStart', startSample, ...
    'sourceSampleEnd', endSample, ...
    'sequenceNumber', source.nextSequenceNumber, ...
    'discontinuity', false, ...
    'droppedSourceSamples', uint64(0));

source.nextSample = endSample;
source.nextSequenceNumber = source.nextSequenceNumber + uint64(1);
done = endSample >= source.totalSamples;
end
