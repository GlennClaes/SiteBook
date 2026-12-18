#!/usr/bin/env bash
# Draait één keer, bij de allereerste start van PostgreSQL (lege database).
# Maakt twee gebruikers aan:
#   werfboek_migrator  eigenaar van de database: maakt en wijzigt tabellen (alleen de migrate-container)
#   werfboek_app       de applicatie: alleen lezen/schrijven van rijen, GEEN BYPASSRLS
# zodat row-level security altijd geldt voor de app.
set -Eeuo pipefail

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname werfboek \
  -v migrator_pw="$DB_MIGRATOR_PASSWORD" -v app_pw="$DB_APP_PASSWORD" <<'SQL'
CREATE ROLE werfboek_migrator LOGIN PASSWORD :'migrator_pw' NOSUPERUSER NOCREATEDB NOCREATEROLE;
CREATE ROLE werfboek_app      LOGIN PASSWORD :'app_pw'      NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS;

ALTER DATABASE werfboek OWNER TO werfboek_migrator;
ALTER SCHEMA public OWNER TO werfboek_migrator;
REVOKE ALL ON DATABASE werfboek FROM PUBLIC;
GRANT CONNECT ON DATABASE werfboek TO werfboek_app;
GRANT USAGE ON SCHEMA public TO werfboek_app;

-- Alles wat de migrator later aanmaakt, mag de app gebruiken (rijen, geen structuur)
ALTER DEFAULT PRIVILEGES FOR ROLE werfboek_migrator IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO werfboek_app;
ALTER DEFAULT PRIVILEGES FOR ROLE werfboek_migrator IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO werfboek_app;

-- Hangfire beheert zijn eigen tabellen in een apart schema
CREATE SCHEMA hangfire AUTHORIZATION werfboek_app;
SQL

echo "Werfboek-databasegebruikers aangemaakt."
