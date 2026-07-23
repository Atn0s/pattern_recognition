function results = runAll()
%RUNALL Run the tests available in the current implementation slice.

results = struct();
results.noiseModelSmoke = tests.runNoiseModelSmoke();
results.previewSmoke = tests.runPreviewSmoke();
fprintf('WBSR tests passed: NoiseModel and preview smoke\n');
end
