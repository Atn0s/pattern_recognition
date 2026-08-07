function result = decodeWavWithFme(result, inputWavPath, inputSampleRateHz, decodedDirectory, logDirectory, fmeConfig)
%DECODEWAVWITHFME 使用 DSD-FME 解码一条已经写好的鉴频 WAV。
%
% inputWavPath是48 kHz单声道16-bit鉴频音频，不在外部进程边界重复
% 转换样点。DSD-FME的stdout承载实时语音，stderr承载文本日志。

decoderOptions = decoderOptionsForStandard(result.standard, result.polarityInverted);
fileStem = sprintf('candidate_%02d_%.0fHz_%s', result.candidateRank, result.centerRfFrequencyHz, result.standard);
result.backend = 'fme';
result.reason = '';
result.inputWavPath = inputWavPath;
result.decodedWavPath = fullfile(decodedDirectory, [fileStem '_voice.wav']);
result.logPath = fullfile(logDirectory, [fileStem '.log']);
result.decoderLogPath = result.logPath;
result.command = makeCommand(fmeConfig, decoderOptions, inputWavPath, inputSampleRateHz, result.decodedWavPath, result.logPath);

result.started = true;
result.exitCode = system(result.command);

if result.exitCode ~= 0
    result.status = 'failed';
    result.reason = 'dsd_fme_returned_nonzero_exit_code';
elseif ~isfile(result.decodedWavPath)
    result.status = 'completed_without_voice';
    result.reason = 'dsd_fme_found_no_decoded_voice_audio';
else
    decodedAudio = sigproc.decoder.dsd.inspectDecodedWav(result.decodedWavPath);
    result.decodedSampleRateHz = decodedAudio.sampleRateHz;
    result.decodedSampleCount = decodedAudio.sampleCount;
    result.decodedAudioNonzero = decodedAudio.hasNonzeroSamples;
    result.decodedAudioReady = decodedAudio.sampleCount > 0 && decodedAudio.hasNonzeroSamples;
    result.decodedWavPaths = {result.decodedWavPath};
    if result.decodedAudioReady
        result.decodedAudioFileCount = 1;
        result.status = 'decoded';
    else
        result.status = 'completed_without_voice';
        result.reason = 'dsd_fme_produced_silent_audio';
    end
end
end

function decoderOptions = decoderOptionsForStandard(standard, polarityInverted)
if strcmp(standard, 'DMR')
    % 输入WAV已经完成信道低通；关闭FME的第二次输入滤波，并使用DMR
    % 对应的GFSK优化，可避免重复滤波造成同步丢失。
    decoderOptions = '-fs -mg -l';
elseif strcmp(standard, 'P25_PHASE1')
    decoderOptions = '-f1';
elseif strcmp(standard, 'dPMR')
    decoderOptions = '-fm';
    if polarityInverted
        decoderOptions = [decoderOptions ' -xd'];
    end
elseif strcmp(standard, 'NXDN96')
    decoderOptions = '-fn';
else
    decoderOptions = '';
end
end

function command = makeCommand(fmeConfig, decoderOptions, inputWavPath, inputSampleRateHz, decodedWavPath, logPath)
executablePath = quotePath(fmeConfig.executablePath);
inputWavPath = quotePath(inputWavPath);
decodedWavPath = quotePath(decodedWavPath);
logPath = quotePath(logPath);

% 当前DSD-FME在-o null下不会执行供-w使用的语音合成。使用stdout输出
% 激活合成后丢弃实时PCM，只保留-w写出的语音和stderr文本日志。MATLAB
% 注入的旧版libstdc++与系统DSD-FME不兼容，因此只为该子进程移除
% LD_LIBRARY_PATH，使动态链接器恢复使用系统运行库。
command = sprintf('env -u LD_LIBRARY_PATH %s %s -i %s -s %.0f -o - -w %s > /dev/null 2> %s', ...
    executablePath, decoderOptions, inputWavPath, inputSampleRateHz, decodedWavPath, logPath);
end

function quotedPath = quotePath(path)
quotedPath = ['"' char(path) '"'];
end
