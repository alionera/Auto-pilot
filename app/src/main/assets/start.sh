#!/system/bin/sh
DIR="$(dirname "$0")"
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:/system/xbin:$PATH
export PREFIX=/data/data/com.termux/files/usr
export LD_LIBRARY_PATH=$PREFIX/lib
export HOME=/data/data/com.termux/files/home
export TMPDIR=/data/local/tmp
mkdir -p /data/local/tmp
cd "$DIR"
exec bash runner.sh
