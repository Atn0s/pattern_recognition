function results = runAll()
%RUNALL Run the tests available in the current implementation slice.

results = struct();
results.previewSmoke = tests.runPreviewSmoke();
fprintf('WBSR tests passed: preview smoke\n');
end
