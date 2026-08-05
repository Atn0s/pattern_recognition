function results = runAll()
%RUNALL 运行 TMO 硬判决、单-SB快速识别和真实 IQ 回归。

results.syntheticHardDecision = tetraTmo.tests.runSyntheticHardDecisionSmoke();
results.realTmoHardDecision = tetraTmo.tests.runRealTmoHardDecisionSmoke();
fprintf('TETRA TMO passed: hard decisions, one-SB BSCH CRC recognition and bitstream export\n');
end
