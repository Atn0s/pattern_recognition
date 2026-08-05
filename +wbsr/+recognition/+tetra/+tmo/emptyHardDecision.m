function hardDecision = emptyHardDecision()
%EMPTYHARDDECISION 创建尚未执行 TMO 符号恢复的 hard-bit 结果。

hardDecision.status = 'not_processed';
hardDecision.bits = false(0, 1);
hardDecision.bitStart = uint64(0);
hardDecision.bitEnd = uint64(0);
hardDecision.bitCount = uint64(0);
hardDecision.decisionSymbolStart = uint64(0);
hardDecision.decisionSymbolEnd = uint64(0);
hardDecision.decisionSymbolCount = uint64(0);
hardDecision.sourceSampleStart = uint64(0);
hardDecision.sourceSampleEnd = uint64(0);
hardDecision.inputSampleRateHz = 0;
hardDecision.frontendSampleRateHz = 0;
hardDecision.symbolRateHz = 0;
hardDecision.bitRateHz = 0;
hardDecision.frequencyOffsetHz = NaN;
hardDecision.variant = '';
hardDecision.phaseOffsetRad = NaN;
hardDecision.meanDecisionDistanceRad = NaN;
hardDecision.training = struct();
hardDecision.variantReports = repmat(struct(), 0, 1);
hardDecision.internalFormat = 'logical_column_one_bit_per_element';
hardDecision.externalFormat = 'uint8_one_bit_per_byte';
end
