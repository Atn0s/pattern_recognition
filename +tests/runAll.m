function results = runAll()
%RUNALL 运行当前已经实现部分的全部回归测试。

results = struct();
results.coarseStftSmoke = tests.runCoarseStftSmoke();
results.noiseModelSmoke = tests.runNoiseModelSmoke();
results.coarseCfarSmoke = tests.runCoarseCfarSmoke();
results.previewSmoke = tests.runPreviewSmoke();
fprintf('WBSR tests passed: official STFT, NoiseModel, CFAR, and Chunk invariance\n');
end
