#!/usr/bin/env bash
# Wait for shared services and create the default PWD site when it is absent.
set -Eeuo pipefail

cd "${BENCH_DIR:-/home/frappe/frappe-bench}"

wait-for-it -t 120 db:3306
wait-for-it -t 120 redis-cache:6379
wait-for-it -t 120 redis-queue:6379

start=$(date +%s)
until [[ -n "$(grep -hs '^' sites/common_site_config.json | jq -r '.db_host // empty')" ]] &&
      [[ -n "$(grep -hs '^' sites/common_site_config.json | jq -r '.redis_cache // empty')" ]] &&
      [[ -n "$(grep -hs '^' sites/common_site_config.json | jq -r '.redis_queue // empty')" ]]; do
  echo "Waiting for sites/common_site_config.json to be created"
  sleep 5
  if (( $(date +%s) - start > 120 )); then
    echo "Could not find sites/common_site_config.json with required keys"
    exit 1
  fi
done

echo "sites/common_site_config.json found"
if [[ -d sites/frontend ]]; then
  echo "Site frontend already exists, skipping creation"
else
  bench new-site --mariadb-user-host-login-scope='%' \
    --admin-password=admin \
    --db-root-username=root \
    --db-root-password=admin \
    --install-app erpnext \
    --set-default frontend
fi
