function source = fileSourceClose(source)
%FILESOURCECLOSE Close a sequential IQ file source.

if ~source.closed && source.fid >= 0
    fclose(source.fid);
end
source.fid = -1;
source.closed = true;
end
