#!/usr/bin/env bash
part=$1
short() { echo LABSTART; grep -av "^[0-9:]* +[0-9]*\( ~[0-9]*\)\?\( -[0-9]*\)\?: [^\[]*$" /tmp/out.txt | head -c 60000; tail -3 /tmp/out.txt; }
case $part in
  new) flutter analyze > /tmp/out.txt 2>&1; echo LABSTART; grep -a ' • ' /tmp/out.txt | grep -v apps/z_mini
       flutter test -r expanded test/offline_commands/steady_test.dart > /tmp/out.txt 2>&1; short ;;
  money) flutter test -r expanded packages/moneyflow/test > /tmp/out.txt 2>&1; short ;;
  lock*) if [ $part = lock2 ]; then (for i in 1 2 3 4; do dd if=/dev/zero of=/tmp/dd$i bs=1M count=60000 conv=fsync 2>/dev/null & done; for i in 1 2 3 4 5 6; do yes > /dev/null & done; wait) & fi
       if [ $part = lock3 ]; then (sleep 20; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do yes > /dev/null & done; wait) & fi
       timeout 230 flutter test packages/moneyflow/test/zz_lock_test.dart -r expanded > /tmp/out.txt 2>&1
       echo LABSTART; grep -a "LOCK" /tmp/out.txt | head -60; tail -3 /tmp/out.txt; pkill yes; pkill dd ;;
  audit) flutter test test/zz_audit_test.dart -r expanded > /tmp/audit.txt 2>&1
       grep -a "AUDIT " /tmp/audit.txt | grep -ao 'AUDIT {.*}$'
       grep -av "AUDIT " /tmp/audit.txt | grep -a "Error\|error\|Exception\|\[E\]" | sort | uniq -c | sort -rn | head -40; tail -3 /tmp/audit.txt ;;
  old*) n=${part#old}
       files=$(find test -name '*_test.dart' ! -name 'zz_*' ! -name 'steady*' | sort | awk -v n=$n 'NR%3==n-1')
       flutter test -r expanded $files > /tmp/out.txt 2>&1; short ;;
esac
exit 0
