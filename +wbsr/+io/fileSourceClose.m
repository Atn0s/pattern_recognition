function fileSourceClose(source)
%FILESOURCECLOSE Close a sequential IQ file source.

if source.fid >= 0
    fclose(source.fid);
end
end
