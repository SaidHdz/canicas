#!/bin/sh
# Solo corre la primera vez que se crea la base. Las contraseñas llegan como variables de psql para
# que no queden escritas en ningún .sql
set -e
psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
	-v auth_pw="$AUTH_PASSWORD" -v panel_clave="$PANEL_CLAVE" \
	-f /docker-entrypoint-initdb.d/schema.psql
# y luego los cambios que vinieron después (server/migraciones)
for f in $(ls /docker-entrypoint-initdb.d/migraciones/*.psql 2>/dev/null | sort); do
	psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "$f"
done
