#!/usr/bin/env bash
set -euo pipefail
PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -U "$DB_USER" -d payments -f migrations/latest.sql
