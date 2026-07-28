function frame = frameInfoFromLich(lichValue)
%FRAMEINFOFROMLICH 将7 bit LICH拆成RF、功能信道、选项和方向。

frame.lichValue = lichValue;
frame.rfChannelCode = bitand(bitshift(lichValue, -5), 3);
frame.functionalChannelCode = bitand(bitshift(lichValue, -3), 3);
frame.option = bitand(bitshift(lichValue, -1), 3);
frame.directionCode = bitand(lichValue, 1);

rfChannelNames = {'RCCH', 'RTCH', 'RDCH', 'RTCH_C_OR_TYPE_D'};
frame.rfChannelType = rfChannelNames{frame.rfChannelCode + 1};
if frame.directionCode == 0
    frame.direction = 'INBOUND';
else
    frame.direction = 'OUTBOUND';
end

frame.functionalChannel = 'RESERVED';
frame.validationBlock = '';
frame.trafficType = 'CONTROL';
frame.voicePresent = false;
frame.supported = true;

if frame.rfChannelCode == 0
    if frame.directionCode == 1 && frame.functionalChannelCode == 0
        frame.functionalChannel = 'CAC_OUTBOUND';
        frame.validationBlock = 'CAC_OUTBOUND';
    elseif frame.directionCode == 0 && frame.functionalChannelCode == 1
        frame.functionalChannel = 'CAC_LONG_INBOUND';
        frame.validationBlock = 'CAC_LONG_INBOUND';
    elseif frame.directionCode == 0 && frame.functionalChannelCode == 3
        frame.functionalChannel = 'CAC_SHORT_INBOUND';
        frame.validationBlock = 'CAC_SHORT_INBOUND';
    else
        frame.supported = false;
    end
    return;
end

if frame.functionalChannelCode == 0 || frame.functionalChannelCode == 2 || frame.functionalChannelCode == 3
    frame.functionalChannel = 'SACCH';
    frame.validationBlock = 'SACCH';
    frame.voicePresent = frame.functionalChannelCode ~= 3 && frame.option > 0;
    if frame.voicePresent
        frame.trafficType = 'VOICE';
    end
elseif frame.functionalChannelCode == 1 && frame.option == 0
    frame.functionalChannel = 'FACCH2';
    frame.validationBlock = 'FACCH2';
    frame.trafficType = 'DATA';
elseif frame.functionalChannelCode == 1 && frame.option == 3
    frame.functionalChannel = 'UDCH';
    frame.validationBlock = 'UDCH';
    frame.trafficType = 'DATA';
else
    frame.supported = false;
end
end
