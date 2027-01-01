#!/usr/bin/env bash
part=$1
T=~/flutter/packages/flutter_tools/lib/src
for i in 1 2 3 4 5 6; do yes > /dev/null & done
case $part in
 src) pkill yes; echo LABSTART; cat $T/test/flutter_tester_device.dart | sed -n '/command = /,/];/p'; grep -n "profiling\|dart-flags\|dartFlags" -r $T/commands/test.dart $T/test/*.dart $T/runner/flutter_command.dart | head -40; flutter test -h -v | grep -i -A3 "flags\|profil"; exit 0;;
 off) sed -i "s/'--enable-dart-profiling'/'--non-interactive'/" $T/test/flutter_tester_device.dart; rm -f ~/flutter/bin/cache/flutter_tools.snapshot ~/flutter/bin/cache/flutter_tools.stamp;;
esac
timeout 200 flutter test packages/moneyflow/test/zz_lock_test.dart -r expanded > /tmp/out.txt 2>&1
echo LABSTART; grep -a "LOCK n=" /tmp/out.txt | sort -u; tail -5 /tmp/out.txt | cut -c1-300; pkill yes; exit 0
