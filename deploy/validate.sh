#!/bin/bash
set -e

APP_DIR="/opt/techcake-app"
METADATA="$APP_DIR/deploy/image.env"

if [ ! -f "$METADATA" ]; then
    echo "ERROR: image.env not found"
    exit 1
fi

source "$METADATA"

if [ -z "$EXPECTED_SHA" ] || [ "$EXPECTED_SHA" = "PLACEHOLDER" ]; then
    echo "ERROR: EXPECTED_SHA is missing or invalid"
    exit 1
fi

echo "Expected deployed SHA: $EXPECTED_SHA"

for i in $(seq 1 30); do
    RESPONSE=$(curl -sS --fail http://127.0.0.1:8000/health || true)

    if [ -n "$RESPONSE" ]; then
        ACTUAL_SHA=$(echo "$RESPONSE" | python3 -c '
import json, sys
try:
    print(json.load(sys.stdin).get("version", ""))
except Exception:
    print("")
' 2>/dev/null || true)

        if [ "$ACTUAL_SHA" = "$EXPECTED_SHA" ]; then
            DB_VENDOR=$(docker exec techcake-app python -c '
import os
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "techcake_site.settings")
import django
django.setup()
from django.db import connection
connection.ensure_connection()
print(connection.vendor)
' 2>/dev/null || true)

            if [ "$DB_VENDOR" = "mysql" ]; then
                echo "Validation successful!"
                echo "Health response: $RESPONSE"
                echo "Verified SHA: $ACTUAL_SHA"
                echo "Verified database engine: $DB_VENDOR"
                exit 0
            fi

            echo "Waiting for MySQL connection; detected: ${DB_VENDOR:-unavailable}"
        fi
    fi

    echo "Waiting for health check, SHA and MySQL verification ($i/30)..."
    sleep 5
done

echo "ERROR: Health check, SHA verification or MySQL connection failed."
exit 1
