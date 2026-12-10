#!/bin/sh
# Instala (o actualiza) el servidor de Canicas en el VPS. Desde la carpeta del proyecto (Git Bash):
#   sh server/instalar.sh
# La primera vez crea /docker/canicas/.env con contraseñas al azar y guarda la clave del panel en
# server/.clave_panel (no se sube a GitHub). Si la base ya existe, el esquema no se vuelve a correr.
set -e
KEY=~/.ssh/wiener_server
HOST=root@2.24.29.189
DIR=/docker/canicas

ssh -i $KEY $HOST "mkdir -p $DIR/init/migraciones $DIR/web/panel $DIR/web/privacidad $DIR/relay"
scp -i $KEY server/docker-compose.yml $HOST:$DIR/docker-compose.yml
scp -i $KEY server/init/00_init.sh server/init/schema.psql $HOST:$DIR/init/
scp -i $KEY server/migraciones/*.psql $HOST:$DIR/init/migraciones/
scp -i $KEY server/panel/index.html $HOST:$DIR/web/panel/index.html
scp -i $KEY server/privacidad/index.html $HOST:$DIR/web/privacidad/index.html
scp -i $KEY server/relay/Dockerfile server/relay/package.json server/relay/relay.js $HOST:$DIR/relay/

ssh -i $KEY $HOST "
set -e
cd $DIR
chmod +x init/00_init.sh
if [ ! -f .env ]; then
	umask 077
	{
		echo DB_PASSWORD=\$(openssl rand -hex 24)
		echo AUTH_PASSWORD=\$(openssl rand -hex 24)
		echo PANEL_CLAVE=\$(openssl rand -base64 18 | tr -d '/+=' | cut -c1-16)
		echo API_HOST=canicas.ravynstudio.mx
	} > .env
fi
docker compose up -d --build
# cambios al esquema: se aplican en orden cada vez (todas se pueden repetir)
for i in \$(seq 1 30); do docker exec canicas_db pg_isready -U canicas_admin -d canicas >/dev/null 2>&1 && break; sleep 2; done
for f in \$(ls init/migraciones/*.psql | sort); do
	docker exec canicas_db psql -U canicas_admin -d canicas -v ON_ERROR_STOP=1 -q -f /docker-entrypoint-initdb.d/migraciones/\$(basename \$f)
done
"
ssh -i $KEY $HOST "grep '^PANEL_CLAVE=' $DIR/.env | cut -d= -f2" > server/.clave_panel
echo "Listo: API en https://canicas.ravynstudio.mx  ·  panel en https://canicas.ravynstudio.mx/panel/  ·  privacidad en https://canicas.ravynstudio.mx/privacidad/  ·  salas en wss://canicas.ravynstudio.mx/sala"
echo "La clave del panel quedó en server/.clave_panel"
