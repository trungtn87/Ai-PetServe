#!/usr/bin/env bash
part=$1
short() { echo LABSTART; grep -av "^[0-9:]* +[0-9]*\( ~[0-9]*\)\?\( -[0-9]*\)\?: [^\[]*$" /tmp/out.txt | head -c 60000; tail -3 /tmp/out.txt; }
case $part in
  new) flutter analyze > /tmp/out.txt 2>&1; echo LABSTART; grep -a ' • ' /tmp/out.txt | grep -v apps/z_mini
       flutter test -r expanded test/offline_commands/steady_test.dart > /tmp/out.txt 2>&1; short ;;
  money) cd packages/moneyflow && flutter pub get >/dev/null && flutter test -r expanded > /tmp/out.txt 2>&1; short ;;
  audit) flutter test test/zz_audit_test.dart -r expanded > /tmp/audit.txt 2>&1
       grep -a "AUDIT " /tmp/audit.txt | grep -ao 'AUDIT {.*}$'
       grep -av "AUDIT " /tmp/audit.txt | grep -a "Error\|error\|Exception\|\[E\]" | sort | uniq -c | sort -rn | head -40; tail -3 /tmp/audit.txt ;;
  old*) n=${part#old}
       files=$(find test -name '*_test.dart' ! -name 'zz_audit*' ! -name 'steady*' | sort | awk -v n=$n 'NR%3==n-1')
       flutter test -r expanded $files > /tmp/out.txt 2>&1; short ;;
esac
exit 0
