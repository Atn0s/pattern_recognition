function results = runAll()
%RUNALL 运行当前已经实现部分的全部回归测试。

results = struct();
results.coarseStftSmoke = tests.runCoarseStftSmoke();
results.noiseModelSmoke = tests.runNoiseModelSmoke();
results.coarseCfarSmoke = tests.runCoarseCfarSmoke();
results.coarseRegionSmoke = tests.runCoarseRegionSmoke();
results.coarseTrackerSmoke = tests.runCoarseTrackerSmoke();
results.previewSmoke = tests.runPreviewSmoke();
results.ch9364CaptureSourceSmoke = tests.runCh9364CaptureSourceSmoke();
results.rawIqSourceSmoke = tests.runRawIqSourceSmoke();
results.wholeFilePsdSmoke = tests.runWholeFilePsdSmoke();
results.directDdcSmoke = tests.runDirectDdcSmoke();
results.psdDdcPreviewSmoke = tests.runPsdDdcPreviewSmoke();
results.recognitionBoundarySmoke = tests.runRecognitionBoundarySmoke();
results.dmrRecognitionSmoke = tests.runDmrRecognitionSmoke();
results.p25RecognitionSmoke = tests.runP25RecognitionSmoke();
results.dpmrRecognitionSmoke = tests.runDpmrRecognitionSmoke();
results.nxdnRecognitionSmoke = tests.runNxdnRecognitionSmoke();
results.tetraRecognitionSmoke = tests.runTetraRecognitionSmoke();
results.multiCandidateRecognitionSmoke = tests.runMultiCandidateRecognitionSmoke();
results.dsdInputWavSmoke = tests.runDsdInputWavSmoke();
results.dsdBackendSmoke = tests.runDsdBackendSmoke();
fprintf('WBSR tests passed: discovery, PSD/DDC, five-standard recognition, and DSD-FME adapter\n');
end
