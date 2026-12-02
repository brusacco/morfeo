#!/bin/zsh

set -e

host="${1:-https://www.morfeo.com.py}"
token="${MOOPIO_EDITORIAL_API_TOKEN:-}"

if [[ -z "$token" ]]; then
  echo "MOOPIO_EDITORIAL_API_TOKEN is required" >&2
  exit 2
fi

failed=0
for path in \
  '/api/v1/facebook_entries?from=2026-12-02&to=2026-12-02&per_page=1' \
  '/api/v1/x_entries?from=2026-12-02&to=2026-12-02&per_page=1' \
  '/api/v1/facebook_pages' \
  '/api/v1/x_profiles' \
  '/api/v1/tags?page=1&per_page=25'
do
  result=$(curl --fail --silent --show-error --max-time 2 \
    -H "Authorization: Bearer $token" \
    -o /dev/null \
    -w '%{http_code} %{time_total}' \
    "$host$path") || failed=1

  echo "$path $result"
  http_code="${result%% *}"
  latency="${result##* }"
  if [[ "$http_code" != '200' ]] || ! awk -v n="$latency" 'BEGIN { exit !(n <= 2) }'; then
    failed=1
  fi
done

exit "$failed"
