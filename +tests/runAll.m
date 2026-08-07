function results = runAll()
%RUNALL 运行当前正式识别链路的全部日常回归测试。

results = struct();
results.decodeFileWorkflowSmoke = tests.runDecodeFileWorkflowSmoke();
results.packageSpectrumVizSmoke = tests.runPackageSpectrumVizSmoke();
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
results.tetraTmoRecognitionSmoke = tests.runTetraTmoRecognitionSmoke();
results.tetraTmoRealIqSmoke = tests.runTetraTmoRealIqSmoke();
results.multiCandidateRecognitionSmoke = tests.runMultiCandidateRecognitionSmoke();
results.dsdInputWavSmoke = tests.runDsdInputWavSmoke();
results.dsdBackendSmoke = tests.runDsdBackendSmoke();
results.decoderBackendRoutingSmoke = tests.runDecoderBackendRoutingSmoke();
results.tetraKitInputStreamSeamSmoke = tests.runTetraKitInputStreamSeamSmoke();
results.tetraKitRealDecodeSmoke = tests.runTetraKitRealDecodeSmoke();
fprintf(['Signal processing tests passed: input, PSD/DDC, six-mode recognition, ' ...
    'decoder streams, DSD-FME, and tetra-kit adapters\n']);
end
