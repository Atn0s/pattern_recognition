% 从公开 TMO IQ 生成 Osmocom/tetra-kit 可直接读取的 unpacked bitstream。

tetraTmoRoot = fileparts(fileparts(mfilename('fullpath')));
projectRoot = fileparts(tetraTmoRoot);
addpath(projectRoot);
addpath(tetraTmoRoot);

inputPath = fullfile(tetraTmoRoot, 'data', '12-04-29_423375kHz.wav');
outputPath = fullfile(tetraTmoRoot, 'artifacts', '12-04-29_423375kHz.bits');

channelizedSignal = tetraTmo.io.readStereoIqWav(inputPath, 423.375e6, 25e3);
receiverConfig = tetraTmo.defaultConfig();
hardDecision = tetraTmo.phy.recoverHardBits(channelizedSignal, receiverConfig);
writeReport = tetraTmo.io.writeOsmoBits(outputPath, hardDecision);

fprintf('TMO hard decision: %s, variant=%s, bits=%d, sync exact=%d\n', ...
    hardDecision.status, hardDecision.variant, hardDecision.bitCount, hardDecision.training.sync.exactMatchCount);
fprintf('Unpacked bitstream: %s (%d bytes)\n', writeReport.outputPath, writeReport.byteCount);
