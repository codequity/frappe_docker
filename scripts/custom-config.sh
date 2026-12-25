#!/usr/bin/env bash
# Configure the shared Frappe bench settings for the PWD Compose stack.
set -Eeuo pipefail

cd "${BENCH_DIR:-/home/frappe/frappe-bench}"

: "${DB_HOST:=db}"
: "${DB_PORT:=3306}"
: "${REDIS_CACHE:=redis-cache:6379}"
: "${REDIS_QUEUE:=redis-queue:6379}"
: "${SOCKETIO_PORT:=9000}"

echo "Writing Frappe bench configuration..."
ls -1 apps > sites/apps.txt
bench set-config -g db_host "$DB_HOST"
bench set-config -gp db_port "$DB_PORT"
bench set-config -g redis_cache "redis://$REDIS_CACHE"
bench set-config -g redis_queue "redis://$REDIS_QUEUE"
bench set-config -g redis_socketio "redis://$REDIS_QUEUE"
bench set-config -gp socketio_port "$SOCKETIO_PORT"
bench set-config -g webserver_host backend
bench set-config -gp webserver_port 8000

echo "Frappe bench configuration completed."
