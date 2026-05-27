#!/usr/bin/env bash
set -euo pipefail

if ! command -v mysql >/dev/null 2>&1 && command -v brew >/dev/null 2>&1; then
  MYSQL_PREFIX="$(brew --prefix mysql-client 2>/dev/null || true)"
  [[ -n "$MYSQL_PREFIX" && -d "$MYSQL_PREFIX/bin" ]] && PATH="$MYSQL_PREFIX/bin:$PATH"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$SCRIPT_DIR/.env.prod"

[[ -f "$ENV_FILE" ]] || { echo "Error: $ENV_FILE not found" >&2; exit 1; }

set -a
source "$ENV_FILE"
set +a

WRITE_MODE=0
if [[ "${1:-}" == "--write" ]]; then
  WRITE_MODE=1
  shift
  echo "WARNING: --write mode active — writes WILL hit prod (${PROD_DB_NAME} @ ${PROD_DB_HOST})" >&2
fi

if [[ $WRITE_MODE -eq 0 ]]; then
  if [[ $# -eq 0 || "${1:0:1}" == "-" ]]; then
    echo "Error: read-only mode requires a query argument (interactive would bypass keyword check)." >&2
    echo "  Usage: ./mysql-prod.sh \"SELECT ...\"" >&2
    echo "  For interactive or write access: ./mysql-prod.sh --write [...]" >&2
    exit 2
  fi
  WRITE_KEYWORDS='(^|[^a-zA-Z_])(INSERT|UPDATE|DELETE|REPLACE|TRUNCATE|DROP|ALTER|CREATE|RENAME|GRANT|REVOKE|LOAD|HANDLER|CALL|LOCK|UNLOCK)([^a-zA-Z_]|$)'
  if echo "$*" | grep -iqE "$WRITE_KEYWORDS"; then
    echo "Error: query contains a write keyword. Re-run with --write if intentional." >&2
    exit 2
  fi
fi

export MYSQL_PWD="$PROD_DB_PASS"
ARGS=( -h "$PROD_DB_HOST" -P "$PROD_DB_PORT" -u "$PROD_DB_USER" "$PROD_DB_NAME" )

if [[ $WRITE_MODE -eq 0 ]]; then
  ARGS+=( --init-command="SET SESSION TRANSACTION READ ONLY" )
fi

if [[ $# -gt 0 && "${1:0:1}" != "-" ]]; then
  exec mysql "${ARGS[@]}" -e "$*"
else
  exec mysql "${ARGS[@]}" "$@"
fi
