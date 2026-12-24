#!/usr/bin/env bash
# Configure a Frappe/ERPNext site and install apps declared in apps.json.
set -Eeuo pipefail

BENCH_DIR="${BENCH_DIR:-/home/frappe/frappe-bench}"
SITE_NAME="${SITE_NAME:-frontend}"
APPS_FILE="${APPS_FILE:-/opt/codequity/apps.json}"
DB_ROOT_USERNAME="${DB_ROOT_USERNAME:-root}"
DB_ROOT_PASSWORD="${DB_ROOT_PASSWORD:-admin}"
ADMIN_PASSWORD="${ADMIN_PASSWORD:-admin}"

cd "$BENCH_DIR"

for command in bench jq wait-for-it; do
  command -v "$command" >/dev/null 2>&1 || { echo "Required command not found: $command" >&2; exit 1; }
done
[[ -s "$APPS_FILE" ]] || { echo "Apps manifest not found or empty: $APPS_FILE" >&2; exit 1; }
jq -e 'type == "array" and all(.[]; (.url | type == "string") and (.branch | type == "string"))' "$APPS_FILE" >/dev/null || {
  echo "Invalid apps manifest. Each entry must contain string url and branch fields." >&2; exit 1;
}

echo "Waiting for database and Redis..."
wait-for-it -t "${SERVICE_WAIT_TIMEOUT:-180}" "${DB_HOST:-db}:${DB_PORT:-3306}"
wait-for-it -t "${SERVICE_WAIT_TIMEOUT:-180}" "${REDIS_CACHE_HOST:-redis-cache}:6379"
wait-for-it -t "${SERVICE_WAIT_TIMEOUT:-180}" "${REDIS_QUEUE_HOST:-redis-queue}:6379"

echo "Configuring Frappe..."
bench set-config -g db_host "${DB_HOST:-db}"
bench set-config -gp db_port "${DB_PORT:-3306}"
bench set-config -g redis_cache "redis://${REDIS_CACHE_HOST:-redis-cache}:6379"
bench set-config -g redis_queue "redis://${REDIS_QUEUE_HOST:-redis-queue}:6379"
bench set-config -g redis_socketio "redis://${REDIS_QUEUE_HOST:-redis-queue}:6379"
bench set-config -gp socketio_port "${SOCKETIO_PORT:-9000}"
bench set-config -g webserver_host backend
bench set-config -gp webserver_port 8000

echo "Fetching application sources (existing app directories are retained)..."
while IFS=$'\t' read -r app_name app_url app_branch; do
  [[ -n "$app_name" && -n "$app_url" && -n "$app_branch" ]] || continue
  if [[ ! -d "apps/$app_name" ]]; then
    echo "Fetching $app_name from $app_url ($app_branch)"
    bench get-app --branch "$app_branch" "$app_url"
    [[ -d "apps/$app_name" ]] || { echo "Fetched repository did not create apps/$app_name. Set name to the repository/app directory name." >&2; exit 1; }
  else
    echo "App $app_name already exists; skipping fetch"
  fi
done < <(jq -r '.[] | [(.name // (.url | split("/")[-1] | sub("\\.git$"; ""))), .url, .branch] | @tsv' "$APPS_FILE")
ls -1 apps > sites/apps.txt

if [[ ! -d "sites/$SITE_NAME" ]]; then
  echo "Creating site $SITE_NAME..."
  bench new-site "$SITE_NAME" \
    --mariadb-user-host-login-scope='%' \
    --admin-password="$ADMIN_PASSWORD" \
    --db-root-username="$DB_ROOT_USERNAME" \
    --db-root-password="$DB_ROOT_PASSWORD" \
    --install-app erpnext \
    --set-default
else
  echo "Site $SITE_NAME already exists; skipping creation"
fi

echo "Installing apps not yet installed on $SITE_NAME..."
while IFS=$'\t' read -r app_name app_url app_branch; do
  [[ -n "$app_name" ]] || continue
  if ! bench --site "$SITE_NAME" list-apps | grep -Fxq "$app_name"; then
    echo "Installing $app_name..."
    bench --site "$SITE_NAME" install-app "$app_name"
  else
    echo "$app_name is already installed; skipping"
  fi
done < <(jq -r '.[] | [(.name // (.url | split("/")[-1] | sub("\\.git$"; ""))), .url, .branch] | @tsv' "$APPS_FILE")

echo "Running site migration..."
bench --site "$SITE_NAME" migrate
echo "ERPNext configuration completed successfully for $SITE_NAME."
