---
name: prod-mysql
description: Safely query a project's production MySQL/MariaDB via a `./mysql-prod.sh` wrapper that loads `.env.prod` and enforces read-only by default. Use when a `.env.prod` file is present in the project root, or when the user asks to look up/debug/verify data on a prod database. Defense in depth (grep keyword block + `SET SESSION TRANSACTION READ ONLY`); `--write` requires explicit per-query user authorization. Includes setup if wrapper/env don't exist yet.
---

# Production MySQL access

## Quick start

If `.env.prod` and `./mysql-prod.sh` already exist at project root:

    ./mysql-prod.sh "SELECT NOW(), VERSION()"

For project-specific server details (host, version, schema quirks), check project memory and CLAUDE.md before running ad-hoc queries.

## Setup (run once per project)

Skip if both `.env.prod` and `./mysql-prod.sh` are already present.

**1. `.env.prod`** — credentials, mode 600, gitignored:

```sh
cat > .env.prod <<'EOF'
PROD_DB_HOST=<host>
PROD_DB_PORT=3306
PROD_DB_USER=<user>
PROD_DB_PASS=<password>
PROD_DB_NAME=<dbname>
EOF
chmod 600 .env.prod
```

Add to `.gitignore`: `.env`, `.env.*`, `!.env.example`. Verify with `git check-ignore .env.prod`.

**2. Wrapper** — copy `scripts/mysql-prod.sh` from this skill to project root, `chmod +x`. It auto-discovers Homebrew mysql-client (`brew install mysql-client` if missing) and applies safety.

**3. Permission rule** — in `.claude/settings.local.json`:

```json
{
  "permissions": {
    "allow": ["Bash(./mysql-prod.sh:*)"],
    "deny":  ["Bash(./mysql-prod.sh --write:*)"]
  }
}
```

This lets you run read-only queries freely; `--write` always requires per-call user confirmation.

## Safety rules

**Run without asking:**
- Single-statement `SELECT`, `SHOW`, `DESCRIBE`, `EXPLAIN`, `USE`

**Ask per-query before:**
- `--write` (INSERT/UPDATE/DELETE/DDL)
- Interactive sessions (wrapper rejects unless `--write`)
- Queries that join 5+ tables or scan a large table without WHERE

When the user says "go check prod for X", default to `SELECT`, not a write.

## How the wrapper enforces safety

1. Sources `.env.prod` (mode 600, gitignored)
2. Prepends `brew --prefix mysql-client`/bin to PATH (keg-only formula)
3. **Default mode**: greps the query for `INSERT|UPDATE|DELETE|REPLACE|TRUNCATE|DROP|ALTER|CREATE|RENAME|GRANT|REVOKE|LOAD|HANDLER|CALL|LOCK|UNLOCK` → rejects (client-side)
4. **Default mode**: rejects interactive sessions (would bypass grep)
5. **Default mode**: `--init-command="SET SESSION TRANSACTION READ ONLY"` (server-side, MySQL 5.6+/MariaDB 10.0+)
6. `--write` drops all checks
7. `MYSQL_PWD` passed via env (not in `ps`)

## Classifier denials

Even with the project allow rule, the harness classifier may block:
- Reading tmux panes that contain prod data
- Queries it judges sensitive
- `--write` calls after the first one in a session

When blocked: stop, tell the user, offer (a) user runs it themselves, (b) widen permissions, (c) restructure to avoid the trigger. Don't retry the same action.

## Common pitfalls (from real sessions)

- **Unknown column errors on UPDATE**: column names often differ from naming intuition. Run `DESCRIBE <table>` first, or `SELECT *` to discover real columns before writing the UPDATE.
- **`varchar` foreign keys**: many cooperative banking schemas store `loan_id` etc. as `varchar`. Always quote in WHERE: `WHERE loan_id = '19835'`, not `= 19835`.
- **Multi-line SQL via wrapper**: write the SQL to `/tmp/x.sql` and pass via `"$(cat /tmp/x.sql)"`. Avoids escaping problems with heredocs through `tmux send-keys`.
- **macOS `cat -A` is unsupported**: just use `sed -n` + `Read` tool (preserves tabs via `cat -n` format).
- **`--write` in a transaction**: include `START TRANSACTION; ... COMMIT;` in the script. `mysql -e` auto-rolls back if you forget COMMIT — useful for dry-runs (end with `ROLLBACK;` instead).
- **Old MySQL/MariaDB**: `@@transaction_read_only` is MySQL 5.6+; MariaDB uses alias `@@tx_read_only`. The `SET SESSION TRANSACTION READ ONLY` init-command itself works on both 5.6+ / 10.0+.

## Common queries

    ./mysql-prod.sh "SELECT NOW(), USER(), DATABASE(), VERSION()"
    ./mysql-prod.sh "SHOW TABLES"
    ./mysql-prod.sh "DESCRIBE <table>"
    ./mysql-prod.sh "SELECT COUNT(*) FROM <table> WHERE <indexed_col> = '<val>'"

## Write workflow (when authorized)

1. Write SQL to `/tmp/<change>.sql` with `START TRANSACTION; SELECT before; UPDATE …; SELECT ROW_COUNT(); SELECT after; COMMIT;`
2. Add a safety filter to UPDATE (`WHERE … AND DATE(col) = '<expected>'`) so the row count is 0 if the world has changed
3. Show the user the script
4. User runs `./mysql-prod.sh --write "$(cat /tmp/<change>.sql)"` themselves (or you, after per-call auth)
5. Verify before/after diff; if wrong, the safety filter prevented the change

## Don't

- Echo `.env.prod` content into the transcript
- Paste full prod result sets — summarize if > 20 rows
- Use `mysql -h <host> ...` directly; always via the wrapper
- Commit `.env.prod` or anything matching `.env.*`
