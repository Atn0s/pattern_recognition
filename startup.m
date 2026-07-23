function startup
%STARTUP Add the WBSR project root to the MATLAB path.
projectRoot = fileparts(mfilename('fullpath'));
addpath(projectRoot);
end
