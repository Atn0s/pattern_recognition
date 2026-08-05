#!/bin/sh

work_directory=$1
recorder_executable=$2
udp_port=$3
protocol_log_name=$4

cd "$work_directory" || exit 1
exec env -u LD_LIBRARY_PATH TERM=xterm "$recorder_executable" \
    -r "$udp_port" -o "$protocol_log_name"
