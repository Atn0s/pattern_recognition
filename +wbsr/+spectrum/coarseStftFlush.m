function [state, report] = coarseStftFlush(state)
%COARSESTFTFLUSH Finish the stream without padding the final partial frame.

report = struct( ...
    'frameCount', state.frameCount, ...
    'discardedTailSamples', uint64(numel(state.bufferIq)));

state.bufferIq = complex(single(zeros(0, 1)));
end
