function fileSourceClose(source)
%FILESOURCECLOSE 关闭 FileSource 持有的文件句柄。

if source.fileId >= 0
    fclose(source.fileId);
end
end
