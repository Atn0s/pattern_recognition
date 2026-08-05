function result = emptyDecoderResult()
%EMPTYDECODERRESULT 创建一条尚未交给外部 DSD 后端的结果记录。

% 保留旧函数名供直接 DSD 调用；字段由统一 decoder 结果契约定义。
result = wbsr.decoder.emptyResult();
end
