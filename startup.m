function startup
%STARTUP 将 WBSR 工程根目录加入 MATLAB 搜索路径。
projectRoot = fileparts(mfilename('fullpath'));
addpath(projectRoot);
end
