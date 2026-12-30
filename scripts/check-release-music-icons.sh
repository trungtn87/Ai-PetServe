#!/usr/bin/env bash
# Thẻ nhạc lấy hình nút theo tên lúc chạy, nên bước thu gọn tài nguyên của bản
# release không thấy ai dùng và bỏ mất. Từ Android 13, thiếu hình nút Dừng là
# trình phát nền báo lỗi trước khi hiện thẻ (mã AS2). Kiểm tra trên APK release.
set -euo pipefail
apk=$1
aapt2=$(ls -d "$ANDROID_HOME"/build-tools/*/aapt2 | sort -V | tail -1)
table=$(mktemp)
trap 'rm -f "$table"' EXIT
"$aapt2" dump resources "$apk" > "$table"
missing=0
for name in stop pause play_arrow skip_next skip_previous fast_forward fast_rewind; do
  if grep -qE "resource 0x[0-9a-f]+ drawable/audio_service_$name\b" "$table"; then
    echo "Có hình drawable/audio_service_$name"
  else
    echo "::error::APK release thiếu hình drawable/audio_service_$name của thẻ nhạc"
    missing=1
  fi
done
exit "$missing"
