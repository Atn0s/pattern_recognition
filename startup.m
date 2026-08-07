function startup
%STARTUP 将信号识别工程根目录加入 MATLAB 搜索路径。
projectRoot = fileparts(mfilename('fullpath'));
addpath(projectRoot);
end
