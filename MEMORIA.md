# Super Cursed Pool (antes "Canicas") — memoria del proyecto

Nombre oficial del juego: **Super Cursed Pool** (en tienda: "Super Cursed Pool: Billiards"). El repo, la carpeta, el servidor y el paquete Android (`com.canicas.juego`) siguen con "canicas"; la moneda común del juego sigue llamándose CANICAS.

Estado al 10 de diciembre de 2026 (última versión publicada: **v0.9.12**, code 40, paquete `com.devdiavlo.supercursedpool`).

## Qué es
Juego móvil vertical (720×1280) de **billar de canicas 1v1** en "mesas rancias", con estilo cel-shading (contornos de tinta, halftone).
- Motor: Godot 4.7.2, renderer GL Compatibility, física Jolt, GDScript.
- Repo: `SaidHdz/canicas` (privado). Los APK se publican en GitHub Releases.
- Autoloads: `GameConfig` (economía, guardado y ajustes) y `MusicPlayer` (música con bus "Music").

## Modos (escenas)
| Escena | Modo |
|---|---|
| `scenes/Billiard.tscn` | Billar 1v1 contra la IA (modo principal) |
| `scenes/Casual.tscn` | Casual |
| `scenes/Rush.tscn` | Rush |
| `scenes/Reto.tscn` | Reto diario |
| `scenes/Caos.tscn` | Caos (varios jugadores) |
| `scenes/menu/` | Menú: Tienda, Perfil, Ajustes, mazo y bolsas |

## Billar 1v1 (`scripts/billiard/BilliardMatch.gd`)
- **Reglas:**
  - meter una canica tuya da +1 punto y repites tiro;
  - meter una del rival le da el punto a él;
  - si metes tu tiradora, el rival tiene **bola en mano**.
  - Después de meter tus canicas viene la Canica Dorada.
- **Mesas:** formas al azar, entre ellas rect, óvalo, estadio, hexágono, hex_plano, muescas, cacahuate, cruz, octágono, etc.
  - Los hoyos van a 1.4 de la orilla y nunca quedan tapados por la banda.
- **Banda "fusión"** (`RailBuilder.gd`, shaders `rail_bricks*`):
  - una base continua con esquinas redondeadas y una fila de ladrillos que siguen la curva;
  - los ladrillos rebotan cuando les pega una canica (resorte en CPU y textura `brick_data` que se lee en el shader).
- **Física:** las bandas pierden energía (RAIL_KEEP 0.84) y hay estela larga (RibbonTrail).
- **Impacto entre canicas:** chispas lineales, flash breve y brillo leve (`ImpactFX.gd`, shader `impact_glow`), precalentado para que no dé tirón.
- **Rack inicial:** las canicas caen suave, con pitch que sube en cada una.
- **Botellas:**
  - cada jugador junta sus canicas metidas en una botella de vidrio parada a un costado (`BottleView.gd`);
  - el rival va a la izquierda y tú a la derecha, cada una con contador `x/max`.
- **Apuntar:** joystick virtual chico con el estilo de la UI (`AimStick.gd`).
  - La palanca es un botón de color según la fuerza (verde, amarillo, rojo).
  - Lleva arco de fuerza y flecha de tiro.
  - Si la regresas al centro, se cancela.
- **Bola en mano:** sale el aviso "¡BOLA EN MANO!" con un anillo que late y un dedito (`PlaceHint.gd`); arrastras y sueltas, en verde si cabe y en rojo si no.
- **Botón de frases:** dice **JAJA** y abre las frases rancias (emotes).
- **Pausa y fin de partida:** siempre quedan encima de todo.
- **Pantalla de fin:**
  - "FIN DE LA PARTIDA" chico y "¡GANASTE!" o "¡PERDISTE!" enorme;
  - marcador grande con nombres;
  - recompensas en filas (canicas, monedas, puntos y bolsa) con entrada escalonada.

## Tazos (`scripts/TazoDB.gd`, `scripts/Tazo3D.gd`)
- Hay 27 Tazos. Se pagan con **adrenalina** dentro de la partida; el costo base va ×1.15 (`COST_MULT`).
- Se puede usar 1 por turno.
- Algunos Tazos:
  - BOMBOCHA, RAYO, FRENO, IMÁN, FANTASMA, ONDA, DIVIDIDO, BARRICADA, PÚAS;
  - TERREMOTO, TRUEQUE, PORTALITO, HOYO TRAICIONERO, PINBALL, HIDRA, BOMBA DE TIEMPO;
  - CAMBIAZO, PINTURA, ABDUCCIÓN, RELEVO, DADOS, PETARDO, HOYO PORTÁTIL;
  - BOMBA DE HUMO, CHIRAS PELAS, FRANCOTIRADOR y **BOTELLAZO**.
- **BOTELLAZO:** le da un zape a la botella rival y una de sus canicas regresa a la mesa. Cuesta 80 base y se usa 1 vez por partida.
- **Al activarlo:** el Tazo 3D sale encima de su canica, viendo directo a la cámara (redondo desde arriba), con su sonido metálico.
- **Rarezas por material:** Plástico, Metal, Holográfico y Peluche.
- **Arte:** el de cada personaje va en `assets/tazos/personajes/<id>.png`.

## Festejos al meter canica (`scripts/billiard/Festejos.gd`)
- Salen **siempre** que metes una canica propia.
- Se eligen en **Perfil → TU FESTEJO**: AL AZAR, EXPLOSIÓN, FAAAHHH o NINGUNO. El rival usa uno al azar.
- **Explosión:**
  - bola de fuego realista (shader `explosion_fire.gdshader`) de 1.6× el hoyo, en el hoyo donde cae;
  - su sonido es `assets/festejos/explosion.wav`, recortado del video de pantalla verde.
- **FAAAHHH:** el letrero nace chiquito en el hoyo y crece hasta atravesar la pantalla, con sonido `assets/festejos/faahhh.wav`.
- **OVNI:** el código existe pero está apagado ("guardado por ahora").

## Meta / menú
- **Economía:**
  - monedas: canicas (común) y monedas (**premium**, cuestan trabajo: 1 por victoria, 3 en el regalo diario, poquitas en bolsas/retos);
  - mejorar Tazos cuesta canicas (40·nivel²), no monedas;
  - bolsas de botana (sobres de Tazos);
  - regalo diario;
  - puntos de arena.
- **Tienda:**
  - regalo del día y bolsas;
  - secciones con listón de color; cada producto es una carta y al tocarla sale una ventanita para confirmar (bolsas muestran probabilidad por rareza);
  - skins de canica (`marble_flat.gdshader`, rediseñadas dic 2026; **CUADROS no se toca**, es la favorita del usuario): muestra 3 y **VER TODAS**;
  - ENVASES (skins de botella): **PRÓXIMAMENTE**. El código existe (`GameConfig.ENVASES`), pero en partida todas las botellas son la normal;
  - monedas con dinero real: pendiente.
- **Perfil:** nombre, foto (avatares que se desbloquean), 4 frases equipadas y festejo.
- **Ajustes:** volumen de música (0 = sin música) y créditos.

## Servidor y Megáfono (`server/`, `scripts/net/Api.gd`, `scripts/menu/MegafonoPanel.gd`)
- **Servidor:** Postgres + PostgREST propios (igual que Wiener Crossing) en el VPS de Hostinger, carpeta `/docker/canicas`, dominio `canicas.ravynstudio.mx` (DNS en Netlify, registro A → 2.24.29.189).
  - Se instala o actualiza con `sh server/instalar.sh` (llave `~/.ssh/wiener_server`). Las contraseñas viven solo en `/docker/canicas/.env`; la clave del panel se copia a `server/.clave_panel` (ignorado por git).
  - Esquema `canicas` (tablas cerradas) y `api` (solo funciones). Si cambias `server/init/schema.psql` con la base ya creada, hay que aplicar el cambio a mano con `docker exec -i canicas_db psql -U canicas_admin -d canicas`.
- **Jugadores:** cada teléfono se registra solo (`api.registrar`) y guarda uid + token en `user://red.cfg`. Ese uid es la base para nombres únicos, amigos y multijugador.
- **Megáfono** (botón a la izquierda en Inicio, con "!" si hay tablero sin votar):
  - una idea por semana (festejo, sonido, skin o evento; 120 letras; nombre para créditos);
  - las ideas llegan al panel `https://canicas.ravynstudio.mx/panel/`, donde se publican al tablero de la semana o se descartan;
  - un voto por semana en el tablero; votar da 50 canicas + 1 moneda (`Api.VOTE_*`).
- **Cambios al esquema:** van en `server/migraciones/NN_*.psql` (se pueden repetir). `instalar.sh` las aplica en orden en cada actualización y `00_init.sh` en una base nueva.
- **Nombre único:** el nombre del perfil se registra en el servidor (`api.nombre`, sin importar mayúsculas). El perfil dice si quedó registrado o si ya lo tiene otro. `Api.sync_name()` al abrir el menú y al cambiarlo.
- **Regalos:** en el panel, pestaña 🎁 Regalos: buscas al jugador por nombre y le mandas monedas/canicas con un mensaje. El juego los cobra al abrir el menú (`Api.check_gifts()`), sale "¡TE LLEGÓ UN REGALO!" y recuerda los ids cobrados (`GameConfig.gifts_claimed`) para no cobrar dos veces.

## Anuncios (`scripts/ads/`, autoload `Ads`) — APAGADOS hasta pegar los IDs
- Para activarlos: pasos al inicio de `scripts/ads/AdIds.gd` (IDs de AdMob, `[admob]` en project.godot, activar plugins AdMob y GodotGooglePlayBilling, producto `sin_anuncios` en Play Console, exportar con el preset "Google Play").
- Intersticial cada 4-5 partidas, solo al volver al menú u OTRA PARTIDA vs IA; nunca antes de una revancha en línea; las primeras 3 del día limpias; primera semana: uno por sesión.
- Recompensados: x2 canicas al terminar, -30 min a la bolsa (3 por bolsa), +1 moneda en la tienda (2 al día). Ver uno por gusto "mueve" el intersticial.
- Sin anuncios (compra): quita el intersticial y los premios salen sin ver nada. Se ofrece una vez al día a quien ya vio 3 intersticiales.
- En PC: `-- --anuncios` simula los anuncios con una pantalla de prueba.

## Teléfono: regresar y rendimiento
- `BackNav` (autoload): el botón/gesto de regresar ya no cierra el juego (`quit_on_go_back=false`). Cierra la ventana de arriba (grupo `menu_modal`; meta `on_back` o `_close()`), en partida abre/cierra la pausa, en Tienda/Mazo regresa a Inicio y en Inicio manda el juego al fondo. Esc hace lo mismo en PC.
- 60 FPS fijos (`run/max_fps=60`) para no gastar batería en teléfonos de 90/120 Hz.
- `EffectWarmup`: al empezar la partida dibuja todos los efectos una vez en una pantallita escondida, para que el teléfono compile sus shaders antes del primer choque (antes daba tirón).

## Jugar en red local (`scripts/net/Lan.gd`, `scripts/menu/LanLobby.gd`)
- Botón **VS AMIGO** en Inicio (solo con BILLAR 1V1). El modo de un solo teléfono ahora se llama "MISMO CEL".
- El host abre la sala (ENet, puerto 47801) y la anuncia cada segundo por UDP (puerto 47800). El invitado la ve en "SALAS CERCA", o entra con el código de la sala (la IP del host en 7 letras, p. ej. `52CJ-T24`).
- Al entrar se mandan el perfil: nombre, foto, skin, colores, mazo y niveles. Lo que llega se valida (`Lan.clean_profile`). `Lan.PROTO` debe coincidir en los dos.
- Partida en red: `scenes/NetBilliard.tscn` + `scripts/billiard/NetBilliardMatch.gd` (hereda del billar).
  - El host simula todo y manda: la mesa al empezar (semilla, forma, canicas), fotos de posiciones a 30 por segundo y momentos con su hora (tiro, hoyo, choques, avisos, turno, dorada, fin).
  - El invitado no simula (`Marble.net_mirror`): dibuja 110 ms atrás, interpolando entre fotos. Manda su tiro, su bola en mano y lo que apunta o arrastra; el host lo valida.
  - En los dos teléfonos el lugar 0 es "yo". El invitado voltea los lugares (1 - p) y gira la cámara 180°. Cada canica tiene un número igual en los dos (meta `nid`).
  - Amistosa: solo da canicas (sin monedas, puntos de arena ni bolsa). Revancha cuando los dos la piden; si uno sale, el otro ve "TU AMIGO SALIÓ".
  - Tazos en red: quien lo usa lo activa en su teléfono con una semilla de azar y manda {id, semilla, siguiente nid}; el otro lo corre igual. Lo de media tirada (onda, pintura, trueque, freno, dados) lo manda el host. Los dados del invitado son copias que siguen a los del host.
  - En cada turno el host manda la lista completa de canicas (dueño, lugar, Adrenalina, Tazo usado) y el invitado corrige diferencias. El festejo lo decide el host, con el que eligió quien metió.
  - El perfil trae "mods" (lo que suben los Tazos por nivel) y "festejo". `Lan.PROTO` = 2.
  - Volado: el host decide en la mesa inicial (`vev` evento, `vsd` semilla); cuando su moneda sale manda `coin` con la semilla y el invitado la tira igual. Cambio de papeles se hace con el orden de lugares del host (`shooters.reverse()` en el invitado). Explota se resuelve como el Terremoto: el host manda un turno `cont` (sigue el mismo turno, sin `_begin_turn`).
  - Mesas con trucos: todas las formas. Zonas, hoyo que se cierra y bumpers salen iguales por la semilla de la mesa; la manecilla va en los snapshots (`ck`) y en el turno (`clk`), las hornillas en el turno (`brn`); piedras (`brk`, por `bid`), canicas en llamas (`burn`) y mesa resbalosa (`slip_off`) como momentos.
  - Canicas especiales: van en la mesa inicial (5º campo = tipo). Golpes (`sph`), bomba (`bomb`, su onda no se manda doble) y piñata (`pinata`, con `nn`). En amistosa la piñata da +3 canicas solo a quien tiró y nunca monedas.
  - Pruebas: `-- --volado_evento=ciclo` (uno distinto cada partida) y `-- --especiales` (las cuatro especiales en la mesa).
  - Conexión (paso 5, PROTO 3): latido `hb`/`hbr` cada 0.25 s (mide la ida y vuelta). Si no se oye al otro 1.2 s, o avisó `away` (app en segundo plano) o `left` (salió al menú), sale "ESPERANDO A X" / "X SALIÓ DE LA APP" / "RECONECTANDO..." con cuenta de 60 s; el reloj de tiro se detiene y nadie tira. El reloj del amigo lleva un extra de 0.6 s + ida y vuelta, y el turno trae `sk` (el reloj que debe ver).
  - ENet aguanta 15-45 s sin oírse. Si se cae, el host guarda el lugar (`friend.peer = 0`) y el invitado reintenta (un intento a la vez); el host lo reconoce por su ficha (`tok`) y manda `turn` "cont"/"place" o el final.
  - Volver a la mesa: el invitado que sale con SALIR (o al que el sistema le cierra la app; se guarda `user://volver_partida.cfg` al irse a segundo plano) ve en el menú el modal ReturnPrompt "SALISTE DE LA PARTIDA · X AÚN TE ESPERA" con NO / ENTRAR (55 s). ENTRAR abre la mesa y pide `need`: el host manda la mesa como está (`setup` con `re`) y el turno. El host no puede volver: si sale, se acaba.
  - Frases: el botón JAJA funciona en red (`emote`, máximo una cada 1.5 s del amigo).
- Para probar: dos copias del juego en la misma PC se encuentran por 127.0.0.1.

## Jugar por internet (fase 2: relay con código de sala)
- **CREAR SALA** (botón verde en VS AMIGO) es en línea. La sala en la Wi-Fi quedó como "SIN INTERNET: SALA EN LA WI-FI". ENTRAR CON CÓDIGO acepta 5 letras (en línea) o 7 (Wi-Fi). Hay botón COPIAR CÓDIGO.
- **Relay:** `server/relay/relay.js` (Node + `ws`), contenedor `canicas_relay`, publicado por Traefik en `wss://canicas.ravynstudio.mx/sala` (si lo abres en el navegador dice "canicas relay ok · salas N").
  - Se sube con `sh server/instalar.sh` (hace `docker compose up -d --build`).
  - No sabe nada del juego. Los mensajes de texto (JSON) son de control: create, join, rejoin, free, leave, ping. Los binarios se pasan tal cual al otro de la sala.
  - Si alguien se cae, guarda su lugar 90 s. Límites por IP (8 conexiones, 12 salas/min, 30 entradas/min, 200 mensajes/s). Una sala dura máximo 4 h; hay 3000 salas como máximo.
- **Cliente:** en `Lan.gd`, `Mode.ONLINE` con `WebSocketPeer`. Es el mismo saludo de la Wi-Fi (hello/welcome/rej/go), pero viaja en diccionarios `var_to_bytes` con `_k`. Los mensajes de la partida van como `{"_k":"m"}`. `Lan.PROTO` = 4.
  - Si la conexión se cae (o el relay no contesta 11 s a los pings), los dos reintentan con `rejoin` y su ficha. El modal "AÚN TE ESPERA" guarda modo y código.
  - En línea el invitado dibuja 200 ms atrás (`Lan.render_delay()`), y el aviso de espera sale tras 2.2 s sin oír al otro (`Lan.stale_ms()`).
  - Si el amigo se va con el resultado en pantalla, el resultado se queda y el botón de revancha dice "X SE FUE".
- **EN LÍNEA (buscar rival, fase 3):** botón verde junto a VS IA y VS AMIGO (solo en BILLAR 1V1). Abre `SearchPanel` (radar, tiempo, cuántos buscan, CANCELAR; a los 25 s ofrece "MEJOR VS IA").
  - `Lan.search_online()` manda `{op:'queue'}` al relay. El relay junta a cualquier par de la misma versión en orden de llegada (sin nivel por ahora: hay pocos jugadores; `pointsWindow` en relay.js está listo para emparejar por nivel después).
  - Al que esperó más le llega `room` (host) y al otro `joined`; luego es igual que una sala con código. El host arranca solo a los 1.8 s (`Lan._quick_start`) para que se vea la tarjeta "¡RIVAL ENCONTRADO!". `Lan.quick` = partida contra desconocido.
  - Recompensa: igual que amistosa (solo canicas), con la fila "EN LÍNEA · PRONTO CONTARÁ PARA TU ARENA". Para que cuente en arena falta el anti-trampas (el host simula todo).
  - Si el rival se va antes de empezar, vuelve a la fila solo.
- **Para probar en la PC contra un relay local:**
  ```
  cd server/relay && npm install && node relay.js
  ```
  Luego abre el juego con `-- --relay=ws://127.0.0.1:8080`. Sin ese argumento usa el servidor real.

## En línea: el invitado ve la grabación del host (`NetBilliardMatch`)
- El invitado NO calcula física: reproduce las fotos del host (posiciones exactas, con todo y hitstop, Tazos y choques). Se probó que cada teléfono simule su tiro y no sirvió: la física de Godot no da lo mismo en dos teléfonos y las correcciones se veían como volantazos (y el hitstop lo empeoraba).
- Reloj de reproducción (`_play_clock`): va `_render_delay` atrás del host; si se queda sin fotos a media tirada baja hasta 0.55x en vez de congelarse, y luego se pone al día (hasta 1.2x). Apuntando no frena (no llegan fotos).
- Efecto de disparo (`ShotFX`, cosmético; se equipa en la pantalla de la canica, debajo de los colores): tapa lo que tarda el tiro en ir y venir. El invitado toma vuelo hasta que llega el eco del host; el host toma vuelo 0.16 s fijos y le avisa (`windup`) para que el otro lo vea. RESORTERA viene con todos; CARGA y ¡PAM! salen en bolsas (`GameConfig.SHOT_FX`). Sin internet (contra la IA) todavía no se usa.
- La mira del rival se ve (misma guía que la tuya), deslizándose hacia lo último que llegó (`_tick_remote_aim`).
- En cada turno el host manda lo que dura más de un tiro de cada tiradora (Rayo, Bombocha, Fantasma: `fl`) para que los dos teléfonos dejen usar los mismos Tazos.
- El Tazo del amigo nunca se rechaza en este teléfono por la Adrenalina (ya lo validó el suyo).
- Prueba con dos ventanas por el servidor real (`lag_net.gd`): todos los Tazos se ven igual en los dos teléfonos.

## Tazos quitados y rarezas mínimas (0.9.12)
- Quitados: Pinball (el Tazo; el mapa pinball sigue), Trueque, Dividido, Pintura y Petardo. Viven en `TazoDB.RETIRED` solo por nombre y color; al cargar se sacan de la colección y en el mazo solo se cambia ese hueco (`GameConfig._fix_deck`). Hidra entró a los iniciales en lugar de Dividido.
- `TazoDB.MIN_MATERIAL`: Dados y Abducción nunca salen por debajo de Holográfico; a quien ya los tenía se le sube la rareza al cargar (conserva nivel y repetidos).

## Mapas en 1v1 (contra la IA y en línea)
- Los 17 mapas salen con la misma probabilidad y no se repite ninguno de los últimos 8 (`_fresh_shape`).

## Escupida (rebote en el labio del hoyo)
- Mide fuerza y precisión: más rápido que `POCKET_FAST` (17), la canica entra solo si su línea pasa cerca del centro del hoyo (`_spit_margin`: 0.45 del hoyo a 17, 0.2 a 40 o más). Si no, le da la vuelta al labio y sigue casi por donde iba, desviada 14-38° hacia afuera, al 70 % de velocidad (antes rebotaba como espejo y parecía al azar).
- A toda velocidad se revisa el tramo completo del paso (avanza casi un hoyo por paso).

## Música (créditos obligatorios)
- Menú: "December Festivity", de Alex McCulloch.
- Partida: "Busy Day At The Market". Crédito: *"This project contains music created by David McKee (ViRiX) soundcloud.com/virix"*.

## Cómo probar
- Compilar una escena:
  ```
  godot.cmd --headless --path . res://scenes/Billiard.tscn --quit-after 30
  ```
  Revisa la salida buscando SCRIPT ERROR, Parse Error o SHADER ERROR.
- Compilar **todos** los scripts (encuentra errores en pantallas que cargan tarde, como la Tienda): usa un script SceneTree que haga `load()` de cada `.gd` y revise `can_instantiate()`.
- Para pruebas con capturas:
  - usa scripts en `_tmp_test/` (y bórralos al terminar);
  - pon la lógica en `_initialize()` y no en `_init()`;
  - agrega un temporizador de seguridad que llame `quit()`;
  - cierra el aviso "¡NOVEDAD!" presionando su botón "¡VA!";
  - respalda `user://economy.cfg` antes y restáuralo después.
- Las partidas con bots las prueba el usuario.

## Publicar (solo cuando el usuario lo pida)
1. `rm -rf _tmp_test`
2. Commit con el trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`
3. `VERSION=x.y.z bash tools/release.sh "notas"`. Si `gh release create` da error 502, reintenta.

## Pendientes / ideas
- Envases (skins de botella) con modelos propios.
- Festejo OVNI con mejor arte.
- Más festejos meme.
- Pagos con dinero real.
- Canicas reactivas: skins que cambian según si vas en racha o no.
- Explosión con imagen propia (opcional): se puede poner `assets/festejos/explosion.png`.
