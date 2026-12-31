#!/usr/bin/env bash
# Tải sẵn bộ Android giả mà các bài thử JVM cần. Robolectric tự tải lúc chạy thử
# nhưng không thử lại, nên một lần Maven từ chối (429) làm hỏng cả bản dựng.
# Tệp đã có và đúng mã thì không tải lại. Robolectric kiểm tra mã một lần nữa khi đọc.
#
# Mỗi dòng ứng với một số trong @Config(sdk = [...]), theo Robolectric 4.16.1:
# 28, 33 và 34. Thêm số mới hoặc đổi bản Robolectric thì sửa danh sách này.
set -euo pipefail

versions=(
  9-robolectric-4913185-2-i7
  13-robolectric-9030017-i7
  14-robolectric-10818077-i7
)
path=org/robolectric/android-all-instrumented
remote="https://repo1.maven.org/maven2/$path"
local_dir="${ROBOLECTRIC_REPO:-$HOME/.m2/repository}/$path"

fetch() {
  curl --fail --silent --show-error --location --retry 8 --retry-all-errors \
    --retry-max-time 300 --max-time 180 --output "$2" "$1"
}

for version in "${versions[@]}"; do
  mkdir -p "$local_dir/$version"
  for extension in pom jar; do
    name="android-all-instrumented-$version.$extension"
    file="$local_dir/$version/$name"
    if [[ -f $file && -f $file.sha512 ]] &&
      printf '%s  %s\n' "$(cat "$file.sha512")" "$file" | sha512sum --check --status; then
      continue
    fi
    partial=$(mktemp -d "$local_dir/$version/tai.XXXXXXXX")
    trap 'rm -rf "$partial"' EXIT
    fetch "$remote/$version/$name.sha512" "$partial/sum"
    fetch "$remote/$version/$name" "$partial/file"
    printf '%s  %s\n' "$(cat "$partial/sum")" "$partial/file" | sha512sum --check --status
    mv "$partial/file" "$file"
    mv "$partial/sum" "$file.sha512"
    rm -rf "$partial"
    trap - EXIT
    echo "Đã tải $name"
  done
done
