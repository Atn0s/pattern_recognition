function [source, chunk, done] = fileSourceRead(source)
%FILESOURCEREAD Read the next sequential complex-single IqChunk.

if source.closed
    error('wbsr:io:fileSourceRead:Closed', ...
        'Cannot read a closed file source.');
end
if source.nextSample >= source.totalSamples
    chunk = [];
    done = true;
    return;
end

requested = min(uint64(source.chunkSamples), ...
    source.totalSamples - source.nextSample);
interleaved = fread(source.fid, double(2 * requested), '*int16');
if mod(numel(interleaved), 2) ~= 0
    error('wbsr:io:fileSourceRead:PartialIqPair', ...
        'Input ended in the middle of an I/Q pair.');
end
actual = uint64(numel(interleaved) / 2);
if actual ~= requested
    error('wbsr:io:fileSourceRead:ShortRead', ...
        'Expected %u IQ samples but read %u.', requested, actual);
end

scale = single(source.iqScale);
i = single(interleaved(1:2:end)) ./ scale;
q = single(interleaved(2:2:end)) ./ scale;
startSample = source.nextSample;
endSample = startSample + actual;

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
