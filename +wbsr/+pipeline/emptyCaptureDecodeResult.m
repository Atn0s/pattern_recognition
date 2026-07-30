function result = emptyCaptureDecodeResult()
%EMPTYCAPTUREDECODERESULT 创建一个尚未处理的采集包解码结果。

result.packageIndex = 0;
result.capturePath = '';
result.status = 'pending';
result.candidateCount = 0;
result.confirmedCandidateCount = 0;
result.identifiedStandards = cell(0, 1);
result.decoderStartedCount = 0;
result.decodedAudioCount = 0;
result.decoderFailedCount = 0;
result.decoderSkippedCount = 0;
result.decoderRunDirectory = '';
result.reportPath = '';
result.elapsedSec = 0;
result.errorIdentifier = '';
result.errorMessage = '';
end
