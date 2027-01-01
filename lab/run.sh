#!/usr/bin/env bash
flutter test test/zz_audit_test.dart -r expanded > /tmp/audit.txt 2>&1
code=$?
grep -a "AUDIT " /tmp/audit.txt | grep -ao 'AUDIT {.*}$'
echo "=== errors"
grep -av "AUDIT " /tmp/audit.txt | grep -a "Error\|error\|Exception\|\[E\]" | sort | uniq -c | sort -rn | head -60
tail -5 /tmp/audit.txt
exit 0
