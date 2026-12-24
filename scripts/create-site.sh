#!/usr/bin/env bash
# Wait for shared services, create the default PWD site, and install bundled apps.
set -Eeuo pipefail

cd "${BENCH_DIR:-/home/frappe/frappe-bench}"

SITE_NAME="${SITE_NAME:-frontend}"
ADMIN_PASSWORD="${ADMIN_PASSWORD:-admin}"
DB_ROOT_PASSWORD="${DB_ROOT_PASSWORD:-admin}"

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
if [[ ! -d "sites/$SITE_NAME" ]]; then
  bench new-site "$SITE_NAME" --mariadb-user-host-login-scope='%' \
    --admin-password="$ADMIN_PASSWORD" \
    --db-root-username=root \
    --db-root-password="$DB_ROOT_PASSWORD" \
    --install-app erpnext \
    --set-default
else
  echo "Site $SITE_NAME already exists, skipping creation"
fi

# Install bundled applications in dependency order. ERPNext is installed at site
# creation; India Compliance precedes DemoGen for Indian demo functionality.
install_app_if_missing() {
  local app="$1"
  if bench --site "$SITE_NAME" list-apps | grep -Fxq "$app"; then
    echo "$app is already installed on $SITE_NAME"
  else
    echo "Installing $app on $SITE_NAME..."
    bench --site "$SITE_NAME" install-app "$app"
  fi
}

install_app_if_missing solvronix_desk
install_app_if_missing india_compliance
install_app_if_missing erpnext_demo_gen

echo "All bundled applications are installed on $SITE_NAME."
