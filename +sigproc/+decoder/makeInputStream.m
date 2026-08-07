function stream = makeInputStream(channelizedSignal, identification, tetraTmoHardDecision)
%MAKEINPUTSTREAM 将确认结果转换为对应外部后端的统一内存数据流。
%
% 四种 4FSK 制式形成鉴频 PCM sample；TETRA TMO 形成 logical hard
% bit。tetraTmoHardDecision 是识别阶段的独立第二输出，不重复恢复 symbol。

if ~strcmp(identification.status, 'confirmed') || ~strcmp(identification.standard, 'TETRA_TMO')
    stream = sigproc.decoder.dsd.makeInputStream(channelizedSignal, identification);
    return;
end

stream = sigproc.decoder.tetraKit.makeInputStream( ...
    channelizedSignal, identification, tetraTmoHardDecision);
end
