# Super Cursed Pool (antes "Canicas") — memoria del proyecto

Nombre oficial del juego: **Super Cursed Pool** (en tienda: "Super Cursed Pool: Billiards"). El repo, la carpeta, el servidor y el paquete Android (`com.canicas.juego`) siguen con "canicas"; la moneda común del juego sigue llamándose CANICAS.

Estado al 13 de diciembre de 2026 (última versión publicada: **v0.9.18**, code 46, paquete `com.devdiavlo.supercursedpool`).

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
  - ENVASES: REFRESCO (botella normal, gratis), BOLSA ZIPLOC (500), BOTE DE PAPAS (700) y CALCETÍN (800 canicas). Tocarlo si ya lo tienes lo pone.
    Bolsa ziploc (`envase = "ziploc"`): `assets/models/bolsa_ziploc.obj` es el modelo del usuario angostado (x0.5, z0.55) y
    centrado; shader `bolsa_ziploc.gdshader` (pasada de atrás pinta la mitad lejana y la de adelante la cercana, por
    `front_sign`, si no el cierre de atrás quedaba encima de la etiqueta), contorno `bolsa_tinta` solo en la silueta,
    etiqueta `bolsa_etiqueta.png` (la arma `ziploc/etiqueta.py` del scratchpad). En partida va en 144x240 y se aguada al
    entrar/salir canicas (`_wobble_bag`). La IA saca calcetín/papas/bolsa 20% cada uno.
    Bote de papas (`BottleView.envase = "papas"`): modelos `assets/models/bote_papas*.obj` del usuario, etiqueta BotoanaZ
    con la cara del diablo de las bolsas (`assets/textures/bote_etiqueta.png`, la arma el script del scratchpad `bote/etiqueta2.py`),
    shader `bote_papas.gdshader` (la etiqueta siempre da el frente a la cámara; ventanita recortada de y -8.4 a -0.4),
    contorno propio `bote_tinta` (solo por fuera, si no tapa la ventanita), tapa que brinca al entrar/salir (`_pop_lid`),
    fondo falso con la boca arriba (la orilla de abajo tapaba las canicas por el ángulo de la cámara).
    Los de color de vidrio NO (el usuario no los quiere): `envase_valid()` los cambia por la botella normal.
    En partida: el tuyo; la IA saca calcetín 30%; en línea va en el perfil ("envase");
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

## Novedades 0.9.13 (todo al final de `BilliardMatch.gd`, sección "Novedades 0.9.13")
- **Rayo**: máximo `RAYO_MAX = 2` usos por partida y dura 1 turno (antes 2): ya no se puede encadenar.
- **Tazos nuevos**: Chanfle (curva arrastrando el dedo mientras rueda; en línea el invitado manda `curve` ya en coordenadas del mundo), Mira Chueca (la guía del rival miente 7–11°, el tiro sale derecho), Hoyo Tímido (el hoyo que más le sirve al rival mide la mitad en su turno), Pegamento (la 1ª canica rival que tocas se congela hasta que acabe el tiro del rival), Mesa Chueca (empuje hacia un lado 3 s), Tapete Nuevo (sin lodo/hielo/zonas en tu tiro; `Marble.mud_off`), Hoyos Locos (los hoyos se cambian de lugar en la banda cada tiro durante 4 tiros y luego regresan), Tormenta (3 corcholatas-bumper por 2 tiros).
- **Mesas nuevas**: `mesa_l` (le falta 1 esquina cualquiera, de tamaño variable; hoyo extra en la banda de enfrente), `mesa_t` (barra en una cabecera y tronco angosto, a veces de cabeza; anchos variables), `estrella` (6 picos a los lados y en diagonal, valles arriba/abajo donde salen las blancas), `ruleta` (disco RULETA_R=4 al centro; el acomodo va en anillo alrededor; arrastra en círculo los primeros 5 s del tiro y solo entonces gira; si al pararse todo queda una canica de jugador encima, `_ruleta_check` la gira antes de cerrar el tiro: verde 1/16 = una canica del tirador directo a su botella, roja 7/16 = +20 adrenalina, negra 8/16 = la escupe a otro lado; en línea decide el host y manda "ruleta" para el giro/letrero; `force_ruleta` para pruebas), `porteria` (la banda se abre en una portería de GOAL_HW×GOAL_D en cada cabecera con el modelo 3D `assets/models/porteria.glb` encima y 3 hoyos adentro; el modelo se genera con `blender -b -P assets/models/src/porteria_gen.py`). L/T usan `_cut_rect`. `doble_piso` está fuera de la rotación (no se entendía); su código sigue ahí.
- **Añadido modular (todas las mesas)**: las de `STRETCH_SHAPES` salen más angostas (×0.8–1) o más cortas (×0.86–1); en las de `BLOCK_SHAPES` hay `BLOCK_CHANCE`=35% de 2 o 4 paredes cuadradas adentro (`_place_mod_blocks`, simétricas al girar 180°, lejos de hoyos/acomodo/obstáculos; `_spawn_block` las pinta como pedazo de banda y les pone 4 lados para la guía). Todo con la semilla de la mesa (igual en línea). Pruebas: `force_blocks` o `-- --bloques`.
- **Volado**: Temblor (sacudida a media tirada en 3 tiros), Viento (empuje 4 s por tiro, 3 tiros de cada uno), Mosca (esa canica no entra hasta que una tiradora le pegue).
- **En línea**: `_is_authority()` (host) decide lo que sale al azar a media partida y lo manda: `pockets`, `glue`, `fly`/`fly_off`, `tremor`. Lo que se activa con Tazo corre en los dos con la semilla compartida.
- **Canica Mosca**: dálmata (`look 22` en `marble_flat.gdshader`), 500 canicas en tienda.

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

## Balance (0.9.13)
- **Adrenalina por tiro**: `min(choques*2 + rebotes, ADR_BUMP_CAP=10) + metidas*ADR_POCKET(22) + ADR_MULTI(10) si metes 2+`. Antes era `min(choques*4+rebotes*2, 30) + metidas*12 (+15)`: con 51 tiros IA vs IA un tiro sin meter daba 15 y uno metiendo 22, y 8/51 llegaban al tope de 30 solo chocando. Ahora: sin meter ~6, metiendo una ~24, promedio ~12-13 por tiro.
- **Costos de cartas ajustados**: abducción 50→60, francotirador 30→35, barricada 35→40, tapete nuevo 30→20, hoyos locos 55→45, terremoto 55→45, chiras pelas 55→45, tormenta 40→35, bombocha 60→50, mesa chueca 45→40.

## Eventos de mundo (0.9.13)
- Mesa Chueca, Tapete Nuevo, Hoyos Locos y Tormenta YA NO son Tazos (`TazoDB.RETIRED`). Junto con diablito y tentáculos son
  **eventos de mundo**: NO salen en el volado, pasan de la nada a media partida (`WORLD_EVENTS`, al final de `BilliardMatch.gd`).
  Son RAROS (pedido del usuario): `WORLD_CHANCE` = 5 % POR PARTIDA, y esa partida tiene UNO solo, en un turno al azar entre
  `WORLD_TURN_MIN` 3 y `WORLD_TURN_MAX` 10 (`_world_at`, se tira en `_reset_events` con su propio RandomNumberGenerator).
  `_world_busy` y `_volado_event_ok` filtran (tapete solo con lodo/hielo/zonas, hoyos locos no en islas/portería). El diablito
  no se anuncia; los demás sacan letrero (`WORLD_NAMES`).
- METEORITOS: el usuario NO lo aprobó. Fuera de `WORLD_EVENTS`; el código sigue (se prueba con `--evento_mundo=meteoritos`).
- En línea: el host decide y manda `wev` (id + `salt`); `_ev_seed` usa semilla del volado + salt. Lo físico (diablito, meteoros,
  manotazos) lo sigue decidiendo el host y manda `diab`, `meteor`, `slap`. Pruebas: `-- --evento_mundo=id` (lo fuerza en el 2º turno).
- El volado se quedó con sus eventos de antes y `VOLADO_EVENT_CHANCE` = 0.20.
- Diablito: el diablero de la Central cruza a media jugada, se lleva canicas en las rejas y las avienta al otro lado. Meteoritos:
  3 piedras en un tiro con onda leve. Tentáculos: 3 tiros, manotean a la primera canica que va al hoyo.
- Modelos Blender en `assets/models/` (`diablero`, `meteoro`, `tentaculo` + generadores en `src/`).
- Festejos: confeti y humo se quitaron (no le gustaron al usuario). `nuclear` usa `nuclear_top.gdshader`: hongo visto DESDE
  ARRIBA como la cámara (onda con falda de polvo, sombrero que se enrolla, anillo de condensación). Si el cfg guarda un festejo
  que ya no existe, `GameConfig` lo regresa a "aleatorio".
## Shaders VFX de prueba (sin conectar al juego)
- `assets/shaders/vfx/`: `vfx_neon_burst` (golpe neón), `vfx_rayo_neon`, `vfx_bola_pixel` (proyectil), `vfx_portal_pixel` (salida),
  `vfx_explosion_pixel`, `vfx_formas_impacto` (cuadros/burbujas/rombos/triángulos). Comparten `vfx_common.gdshaderinc`.
  Todos con `progress` 0..1 + colores por uniform. GIFs de muestra en `vfx_gifs/` (tiene .gdignore).

## Golpe entre canicas nuevo (0.9.13)
- Ya no hay aro ni resplandor redondo en choques canica-canica: `_hit_dust(pos, power, a, b)` -> `ImpactFX.dust_hit`.
  Cuñas blancas con contorno que salen CONTRARIO a la canica golpeada (la que sale más rápido) + corona de polvo
  (estilo salpicadura de agua pero de tierra) que se deshace en bolitas. Shader `vfx/vfx_golpe_polvo_3d.gdshader`
  (billboard 3D con profundidad: las canicas quedan delante); lógica compartida en `vfx_golpe_polvo.gdshaderinc`.
- Debajo de power 0.12 no sale nada; abajo de 0.22 solo cuñas; en montón (saque) solo UNA corona por zona cada 220 ms.
- En línea el invitado lo hace en `_hit_fx` con `vis_vel()`. Otros usos de `spawn_impact_vfx` (Tazos, eventos) siguen con el aro.
- Grabador de partidas a GIF: scratchpad `rec.gd` (`--fixed-fps 30`, args `fest=`/`ev=`/`from=`/`len=`/`step=`/`full`).

- v2: todo se mide en radios de canica (`ball_r`, el cuadro mide `DUST_SPAN`=16 radios). `pierce`: media luna de choque y
  cuñas que salen POR EL OTRO LADO de la canica golpeada (el golpe la traspasa). La tierra es direccional: la corona es más alta
  y se corre hacia donde sale la golpeada, con borde en bolas (no picos), bocanadas que suben y tierra que sale hacia adelante.

## Canicas animadas, KABOOM, ovni gato y estelas (0.9.13)
- Golpe (v3, la que le gustó al usuario): la pared de tierra sale de la canica GOLPEADA y se levanta DETRÁS de ella (`kick`,
  como polvo al agarrar vuelo); adelante, por donde sale disparada, queda libre. `_hit_dust` decide cuál es la golpeada por la
  línea de centros (la que se aleja más), no por la más rápida (en el saque la que pega rebota). El usuario NO quiso la versión de
  bocanadas redondas: dejar la forma de pared.
- Skins animadas en `marble_flat.gdshader` (looks 23–28): JARABE, FRESAS CON CREMA, MANGO CON CHILE, LUMBRE (fuego que sube en
  coordenadas del mundo, colores base→secundario), PECERA (agua a nivel del mundo, peces vistos desde arriba), FUEGO FATUO.
  Usan el color del jugador para que se distingan los equipos. Precios en `SHOP_STYLES`.
- KABOOM de caricatura (`vfx/vfx_kaboom*.gdshader*`): chispazo → nube de bolas con rayitas y contorno ciruela → naranja → aro de
  humo; la nube son POCAS BOLAS GRANDES fundidas, sin contorno por dentro (`variant = 2`, la que eligió el usuario; no quiso gajos ni burbujas encimadas). La explosión del festejo al meter bola NO se toca. `ImpactFX.kaboom(pos, radio)`. `_bomb_boom()` = KABOOM +
  onda sin aro: lo usan el Tazo Bomba de Tiempo y la bola bomba (en red el "onda" lleva `k` para que el invitado vea el KABOOM).
  También el evento "Nadie rompe, lo hago yo". El tiro espera a que explote la Bomba de Tiempo (`moving` incluye `_bomb_timer`;
  antes, si todo se paraba antes de 2.5 s, no explotaba).
- Tazo Abducción usa el mismo modelo `ovni_gato.glb` (`_make_ufo`, escala 1.6, se mece).
- Festejo "ovni" activado: modelo 3D `assets/models/ovni_gato.glb` (gato alien verde estilo caricatura, materiales unlit con sombra pintada, sale de una escotilla; generador
  `src/ovni_gato_gen.py`, nodos `ovni_luces_a/b`, `ovni_rayo`, `ovni_haz` (escondido: el rayo lo dibuja el festejo), `ovni_gato`, `ovni_casco`, `ovni_contorno`; se mece, no gira) en un SubViewport
  transparente dentro de `Festejos`. Si no está el glb, cae al dibujo 2D viejo.
- Estelas de salida: `ShotTrail.gd` + `vfx/vfx_estela.gdshader` (tira plana detrás de la tiradora, 1.1 s). Efectos de disparo
  nuevos en `GameConfig.SHOT_FX`: cometa, plasma, chispa (color del jugador), nube. Salen en bolsas como los demás. A diferencia
  de los otros efectos de disparo, la estela también sale contra la IA (`_shot_trail_fx()`; en red: el mío o `_rival_fx`).

- Estelas (ShotTrail) = CINTA por el camino real de la canica (ImmediateMesh, `_path`, top_level): al rebotar dobla en la
  esquina, no gira toda de golpe (el usuario lo pidió). Cola máx. `MAX_LEN` 5.5 (`speed*0.28`). UV.x de lado a lado, UV.y 0 en la canica.
- Hongo nuclear del festejo: 8.5 hoyos de ancho y 2.6 s (antes 13 y 3.2: tapaba demasiado la mesa).
- Ovni gato (festejo y Tazo Abducción, MISMA vista): el Tazo usa `Festejos.ufo_rig(hud)` (ovni del festejo manejado desde
  fuera: `_ufo`, `_beam`, `_a`, `_dot`); la canica se esconde y viaja como bolita 2D, igual que en el festejo. El rayo es 3D DENTRO
  de la vista del gato (`ovni_rayo.gdshader` cono que se desvanece + `ovni_piso.gdshader` mancha de luz), así tiene su mismo ángulo;
  `_place_beam3d` lanza el rayo de cámara al punto `_a`. Recuadro alto (`UFO_BOX` 300x560, fov ajustado para no cambiar el tamaño)
  y el contenedor con mezcla premultiplicada (sin ella la luz se ve gris). El usuario no quiso aros ni chispitas en el rayo.
- Estela normal (RibbonTrail) se apaga si sale una estela de salida (`mute_time` / `mute_until_slow`): nunca las dos juntas.
- Tazo Rayo: al activarlo cae un RAYO sobre tu tiradora (`RayoFX.strike`, `vfx_rayo_cae.gdshader`: cinta curva blanca con brillo
  cian y orillas amarillo/azul, estilo la referencia del usuario). Cuando el rival pierde el turno (`_rayo_stun(q)`) le cae otro
  rayo y queda MAREADO: estrellitas de caricatura girando encima (`RayoFX.Dizzy`) hasta que le vuelve a tocar (`_stunned`, se
  limpia en `_begin_turn`). En red el host manda `stun`.
- Rayo v2: al activarlo cae el rayo a TU tiradora y queda con AURA ELÉCTRICA (`vfx_aura_electrica.gdshader` en
  `Marble._lightning_ring`, mientras `has_lightning`). Al golpear una canica rival le cae el rayo a ESA canica (`_rayo_hit_fx`,
  red: `rbolt`). El rival que pierde el turno solo queda con estrellitas (sin otro rayo). Rayo rápido: 0.32 s. Sin sonido
  (el usuario busca el sfx).
- Meter tu propia tiradora al hoyo: sin chispas (`_pocket_fx`), solo el letrero.
- Miniaturas de canicas (Thumb3D.marble): TODAS en vivo girando (`UPDATE_WHEN_PARENT_VISIBLE`, resolución según tamaño).
- Tarjeta de info de cada Tazo: video en ciclo del tazo en acción (`assets/tazo_clips/<id>.ogv`, Theora 240x360, grabado de una
  partida IA vs IA con `rec.gd ev=tazo_<id>`; `DeckScreen._tazo_clip`). Si no hay video, solo el dibujo.
- Tienda: CANICAS muestra solo 6 skins y cambian cada 3 días (`GameConfig.shop_rotation()`, guardado en economy
  `shop_rot_period/ids`; primero las que no tienes, NUEVAS primero). Sección FESTEJOS (`SHOP_FESTEJOS`: kaboom y faahhh GRATIS,
  nuclear 900 canicas, ovni 120 monedas; video en ciclo `assets/festejo_clips/<id>.ogv`, se pausan fuera de pantalla) y sección
  EFECTOS (`SHOP_FX`, miniatura `Thumb3D.fx`). ¡ZAS! (carga) y ¡PAM! (comic) QUITADOS por el usuario. Festejos MIEL/LODO (salpicón)
  se probaron y el usuario los CANCELÓ: no volver a meterlos sin que lo pida.
- Festejos: ya no vienen por defecto (`owned_festejos`). AL AZAR elige solo entre los tuyos; sin ninguno, no hay festejo. En línea el
  perfil manda `festejos`. Bolsas: skins/efectos/festejos con probabilidad baja (3% / 6% / 12% chica/mediana/familiar).
- Skins nuevas (dic 2026): OJOTES (look 29, nudo de listones azules con 8 ojos que miran y parpadean, iris del color del
  jugador) y PLANETA OJO (look 30, continentes que ruedan y pupila que siempre ve a la cámara). En tienda como NUEVAS.
- Estelas nuevas: LAVA (4), ESTRELLA FUGAZ (5), TÓXICO (6). Todas las estelas ahora tienen CABEZA que envuelve la canica
  (`vfx_estela_cabeza.gdshader`, `ShotTrail.make_head`, cuadro acostado encima de la canica sin prueba de profundidad).
- Mesa Chueca (evento): la mesa se inclina DE VERDAD 8° (gira el nodo Arena sobre la orilla de abajo, con rebote al
  chuecearse y regresa al acabar el tiro). Las canicas siguen la altura del tapete con `Arena.tilt_height` (estático
  `tilt_normal`/`tilt_pivot`, dentro de `sample_ground_height`); se limpia en `_exit_tree`. El empuje hacia abajo sigue
  siendo `TILT_ACCEL` (física 2D de siempre).
- Estelas de salida: la cola SOLO cubre el camino que la canica ya recorrió (nace en el punto de tiro y crece con la
  velocidad; ya no aparece completa de golpe). La cabeza entra en 0.12 s. Largo máx 9, dura hasta 2.6 s.
- Bandas de flechas (ZONE_BELT): el dibujo apuntaba al revés ("<") del empuje; corregido en `floor_zone.gdshader` (">" hacia
  +x local = dirección del empuje). La Mesa Chueca ya NO pone banda.
- Estelas: el camino guarda un punto FIJO cada STEP (antes el punto 0 se arrastraba con la canica y la cola quedaba recta
  cuando iba lenta). La cola dobla en rebotes y curvas igual que el camino real.
- En línea (v0.9.13): las canicas del invitado ya no traen `axis_lock_linear_y` (no simulan; con el candado su altura se
  quedaba en 0 y la Mesa Chueca las tapaba). Su altura = `Arena.tilt_height(xz)` absoluta, en cada foto y en cada paso de
  la inclinación (`_on_tilt_moved`). La piñata guarda su tamaño en `_size_mult` = 1.55 (antes el invitado la regresaba a 1
  al refrescar la canica) y en el host ahora va apoyada en el tapete (y = 1.55 R).

## Idiomas (inglés con memes) — `locale/`
- Español es el texto del código (msgid). Inglés en `locale/en.po`, que se ARMA con `python tools/merge_po.py`
  juntando `locale/parts/*.po` (avisa choques: un mismo texto no puede tener dos traducciones).
- Cómo agregar otro idioma y reglas de `tr()`: `locale/LEEME.md`. Términos fijos y tono: `locale/GLOSARIO.md`
  (CANICAS moneda = MARBUX, TAZO = CAP, ADRENALINA = HYPE, JAJA = LMAO…).
- Label/Button/Label3D se traducen solos si el texto COMPLETO es un msgid; lo armado con `%`, `+`, `.to_upper()` o
  `draw_string` va con `tr("…%d…") % x`. Fallback "es" + `es.po` vacío a propósito.
- Ajustes: botones ESPAÑOL / ENGLISH (`GameConfig.language`, "auto" = idioma del teléfono, si no hay → inglés).
- En línea: los avisos armados viajan como plantilla (`_flash_fmt` → "tpl"/"args") y cada teléfono los arma en
  su idioma. Lo que manda el servidor (ideas del Megáfono) y los nombres de jugador no se traducen.
- Pendiente: "LISTO" = READY en todos lados (botón de guardar nombre también); "MINION" sin traducir (es IP ajena).

## Efectos en pool (sin crear/borrar nodos por tiro)
- ShotTrail (se esconde y se reusa: `_busy`/`_retire`), KABOOM de ImpactFX (`_booms`), ovni del festejo (vista 3D
  guardada en el nodo "UfoPool" del HUD), aro "carga" y globo ¡PAM! de ShotFX (nodos FxCargaRing / FxComicBurst).
- JuiceManager e ImpactFX burst/polvo ya eran pools. Shader del KABOOM en EffectWarmup.

## Transición entre partidas y modos apagados (sin publicar)
- Autoload `Transition` (`scripts/Transition.gd`, shader `assets/shaders/transition_squares.gdshader`): los
  cuadros del fondo del menú tapan la pantalla en diagonal (abajo-derecha → arriba-izquierda), sale un
  "CONSEJO DE PRO" tonto (mínimo 1.5 s, traducido en `locale/parts/transicion.po`) y se destapa igual.
  `Transition.go_to(escena)` / `Transition.cover_then(callable)` (OTRA PARTIDA). Se usa en jugar, volver al
  menú, Carrera y en línea.
- Billar: al empezar la ronda la mesa cae desde arriba (`_drop_table`, espera a `Transition.revealed`),
  rebota con polvo y temblor, y luego aparecen las tiradoras y se reparten las canicas como antes.
- Inicio: BILLAR 1V1, CARRERA y RACHA MALDITA (`GameConfig.MODES_ON`, desde 0.9.18). Caos, Contrarreloj y Reto diario siguen en el
  código pero no se ven. Ojo: la foto "EL ASUSTADO" se gana en Contrarreloj y ahora no se puede conseguir.
- Hoyos bordeados: `pocket_disc.gdshader` dibuja aro con tinta por dentro y por fuera. Donde la banda tapa
  un hoyo, Arena pone copias encima (`_build_pocket_caps`, `SKIN_CAPS`: una a la altura del cojín y otra
  de los ladrillos) que solo se pintan fuera del tapete (polígono `felt_poly` en el shader).
- Foto "EL ASUSTADO" (miles): ya no es de Contrarreloj; sale en bolsas de botana (`owned_avatars`,
  tipo "bolsa" en AVATAR_UNLOCKS; 8/15/30% según la bolsa).
- Bolsas: cada toque llegaba doble (toque + clic emulado) y se brincaba una carta de cada dos;
  BagOpener ignora el segundo toque en menos de 150 ms.
- Pruebas de mapas en `wip/` (fuera del APK): `wip/navidad` (pino, luces, nieve; `MapaNevado.gd` usa la Arena real)
  y `wip/agua` (estanque turquesa). Ideas y propuestas en `IDEAS.md`.
- Shaders con `light()` propio: Godot multiplica DIFFUSE_LIGHT por ALBEDO al final y LIGHT_COLOR trae PI;
  en `light()` va solo el factor de sombra (`mix(sombra/color, 1, lit) * LIGHT_COLOR / PI`).

## Ideas de mesas (pendientes; los modelos 3D los hace un amigo del usuario)
- **Sartén:** YA ESTÁ (0.9.18, ver "Novedades 0.9.18"). De esta lista falta: verduras, cuchara y sartén que brinca.
  - Un hoyo que cambia de lugar cada 2 tiros, con aviso antes de moverse.
  - Huevos estrellados: zonas esponjosas que rebotan blandito y frenan, como slime; 1 o 2 a la vez.
  - Pedazos de verdura sueltos que estorban.
  - Eventos raros: pasa una cuchara que barre una franja (como el golpe del tentáculo) y a veces se saltea la sartén y todo sale volando y cae en otro lado (con anuncio, como el diablito).
  - La otra sesión hizo modelos de sartén, mano, cuchara y flama, y se borraron porque no convencieron.
- **Escritorio:**
  - Latas de bebida energética con diseño propio (que no parezcan Monster ni otra marca) tapan 2 hoyos al inicio.
  - Hay que pegarles de 2 a 3 veces (según la fuerza) para liberar el hoyo; se abollan con cada golpe y salpican al romperse.
  - Extras: lápices como bandas, goma que rebota, clips o engrapadora como obstáculo.
  - Recomendado hacerla primero (decisión clara: liberar hoyo o tirar a meter).
- En línea las dos funcionan como los eventos: el host decide cuándo pasa cada cosa y el invitado lo ve igual.
- Skin OJOTES (look 29): listones y fondo en el color principal del jugador, listón claro mezclado con el secundario, iris
  en el secundario (antes el fondo era azul fijo).
- Festejo NUCLEAR más chico: hongo 5.6 hoyos (antes 8.5), 1.8 s (antes 2.6) y destello solo alrededor del hoyo (antes
  toda la pantalla). Clip de la tienda regrabado.
- Polvo por fuerza: la corona de polvo del choque escala 0.5x a 1.5x según la fuerza (`ImpactFX.dust_hit`), y las
  bolitas de polvo de la salida también crecen con la fuerza (`JuiceManager.spawn_dust_puff`).
- Tirones: `EffectWarmup` ahora también precalienta los shaders de estelas (y cabeza), festejos (fuego, nuclear,
  rayo y luz del ovni), el rayo, y carga en otro hilo los modelos ovni_gato, diablero y tentáculo (se quedan en caché en
  `_keep`). Medido en PC: la primera vez de cada uno bajó de 3-8 ms a 0.1-0.6 ms (en el teléfono el ahorro es mayor).
- Mesa NAVIDAD (`navidad` en SHAPES): pino en medio (`Pino.gd`, choca como tapón de radio 2.5), 4 regalos que
  estorban (bloques de mod con modelo de `NavidadDeco.gift`), foquitos en la banda y nieve cayendo. Usa el material
  de objetos del juego (`toon_object` + borde negro) y el tapete normal en azul nieve. Novedad "navidad" en NewsPanel.
- Tutorial (`scripts/billiard/Tutorial.gd` + `_tuto_*` en BilliardMatch): solo en la primera partida contra la IA de
  alguien sin partidas (`GameConfig.seen` "tutorial"; pruebas: `-- --tutorial`). Partida fija: mesa rect, rombo 3 y 3
  con colores en orden fijo, rompes tú, sin eventos/zonas/reloj. Pasos: CÓMO TIRAR (deja pasar el dedo), LA BOTELLA
  (pausa + ¡VA!), LOS TAZOS (+100 de adrenalina, toca un Tazo), LA DORADA (pausa). SALTAR lo quita. La IA apunta de
  verdad pero falla 5-22° (más entre menos canicas le quedan), así el jugador gana sin que se note.
- Festejo GATITO SCUBA (`scuba`, 700 canicas): tira de 36 cuadros `assets/festejos/scuba_cat.png` (138x200 c/u, 8
  columnas, 15 fps) recortada del video de pantalla verde con borde de tinta; sale bailando parado en el hoyo 2.2 s.
  Clip de tienda `assets/festejo_clips/scuba.ogv`.
- Festejo GATO APLAUSOS (`aplauso`, 600 canicas): `assets/festejos/aplauso_cat.png` (58 cuadros de 245x260, 8 columnas):
  aplaude dos veces (0-1.55 s del video) y luego saluda con la pata a la cámara (5.1-6.4 s; se brinca donde se lame
  la pata). Sonido `aplauso.wav` (los aplausos). Todo a x1.3 (26 fps), sale UNA vez, ~2.2 s. Cuadro con renglón de pies
  fijo (CLAP_FEET) porque la pata del saludo baja más que los pies. Borde crema + tinta (gato negro en mesas oscuras).
- Envase CALCETÍN (`BottleView.envase = "calcetin"` antes de agregarlo; retrato de tienda `assets/ui/envases/`):
  modelo del usuario (`Downloads/Calcetin.obj`) con su forma original, aplanado a 0.32 (acostado) y suavizado x2 →
  `assets/models/calcetin.obj` (OJO: tiene pared de adentro, es hueco). Paredes de física `calcetin_muros.tres`
  (silueta encogida 0.8 + piso y techo: una sola capa de canicas). Tela: `calcetin.gdshader` + `calcetin_pelusa`
  (cascarón con pelitos) + `calcetin_tinta` (contorno con grosor ruidoso); puño, talón y punta color crema.
  BULTOS: las canicas que ya están adentro se pintan con la misma tela/pelusa/tinta (`lump`) y sobresalen; el
  calcetín les dibuja sombra corrida. Afuera (entrando/saliendo) se ven como canica normal. Al usuario NO le gustó
  estirarlo para llenar el hueco: va chico con su forma original. Deformar la malla con shader no funcionó en GLES3.
- Cono de la vergüenza (`Cono.gd`): el que pierde lo trae en su tiradora en la revancha (también en línea, cada
  teléfono lo decide con su `_finish`); si gana, sale volando ("¡ADIÓS CONO!"). Sigue a la canica sin rodar y va muy
  ladeado para que desde arriba se vea triángulo.
- Tomatazo (`Tomatazo.gd`): botón rojo arriba del menú de JAJA, 2 por partida; la IA avienta 1 a veces cuando haces
  falta. Tomate 3D (SubViewport, se arma desde el inicio con `prewarm` y se reusa) que vuela girando de tarjeta a
  tarjeta; al pegar revienta: pedazos, semillas, gotas que se quedan pegadas, tallito y embarrado con shader
  `tomate_splat` (manchas con mínimo suave, escurridos, brillo). En línea manda {"t": "tomate"}. Al usuario NO le
  gustó el círculo blanco con rayos ni el anillo blanco del golpe (quitados).
- CAUGHT IN 4K (`Replay4K.gd` + `_k4_*`): cada tiro guarda la posición de cada canica por cuadro de física; si fue
  épico (3+ propias, 2 con 5+ choques), suerte (7+ rebotes) o desastre (tiradora adentro sin tocar nada) sale el botón
  rojo 5 s. La repetición pausa, esconde las canicas y el HUD y dibuja copias en cámara lenta (x0.45) con barras, REC
  y marca SUPER CURSED POOL. En línea no se pausa: el botón sale al final con el mejor tiro.
- 4K en línea: el host decide qué tiro fue épico y manda {"t": "k4"}; el invitado arma el clip con lo que él grabó
  (graba en su `_physics_process` mientras está en MOVING). Al final los dos tienen el botón.
- Hoyo Portátil (cambiado): el humano toca la mesa donde lo quiere (`_hole_picking`, "AHÍ NO CABE" si no se puede);
  la IA lo pone en medio; en línea manda {"t": "hoyo", x, z}. Tomatazo: 20 s de espera entre uno y otro, ícono =
  el tomate 3D retratado una vez (`Tomatazo.icon_tex`).
- Tironcitos del invitado en línea (ya pasaban en 0.9.15). Arreglado: el reloj de reproducción del invitado usa
  tiempo REAL (antes usaba el del juego y el hit-stop se congelaba doble) y el host manda fotos cada <=24 ms aunque
  esté en hit-stop. Quedan: congelones de hit-stop que vienen del host (a propósito, 0 por falta de datos) y
  frenaditos leves (x0.8-0.9) cuando la red llega tarde.

## Novedades 0.9.18 (13 dic 2026)
- **RACHA MALDITA** (`scenes/Racha.tscn`, `scripts/racha/RachaMatch.gd`, extiende BilliardMatch): 2 mesas contra la IA y
  luego el jefe PELONCHAS (OC blanco y pelón del usuario; su cara SÍ se dibuja). Perder una mesa regresa a la 1
  (`GameConfig.racha_stage`, `racha_wins`). Premios: 25+15·mesa canicas; al jefe 150 canicas, 5 monedas y bolsa familiar
  la primera vez.
  - Jefe: arena redonda "jefe" (4 hoyos), su tiradora es grande (BOSS_SIZE 1.9, masa 9) con `PelonchasHead`
    (`scripts/racha/PelonchasHead.gd`, cara recortada de la referencia del usuario: `assets/racha/pelonchas_cara.png`,
    shader `pelonchas.gdshader` con ojos de X al pegarle y enojo). 150 de vida, 3 fases de 5 bolas (10 de daño cada una).
  - Barra de vida `scripts/ui/BossBar.gd`: copia de la BarraSalud del juego de ajedrez del usuario
    (`Documents/ajedrez/scripts/BarraSalud.gd`) con sus mismas reglas de juice (pedazo que espera 0.4 s, temblor, flash,
    golpe en Y con resorte, "-N").
  - Si no metes nada viene la fase de ESQUIVAR (estilo Undertale): mueves tu canica arrastrando y el jefe ataca
    (embestida con línea roja de aviso, minis en abanico, lluvia con círculos de aviso, anillo con hueco). 3 vidas.
  - La mesa del jefe es teal fija (en fieltro rojo no se veía la línea roja de aviso).
- **Mesa LA SARTÉN** (shape "sarten", sección "Mesa Sartén" al final de BilliardMatch): sin bandas (la pared es la
  sartén, `sarten.obj` low poly + `sarten_pintado`/`sarten_fondo`), 2 hoyos 1.25x que cada 2 turnos brincan a otro
  lado (aros amarillos avisan un turno antes), rampa en la orilla (1.6) que regresa la canica y 1-2 huevos que la
  frenan. 3-5 canicas por jugador. En línea todavía NO sale (`NET_SKIP_SHAPES`). `_skin_table()` / `_skin_table_undo()`
  esconden bandas y cambian el fieltro para mesas así.
- Terremoto: si se cae una tiradora regresa a su lugar (antes se quedaba fuera).
- **DIARIO** (`scripts/menu/DailyPanel.gd`): racha de 7 días (el 7 trae bolsa) y 3 misiones del día; las 3 dan bolsa.
- **AURA**: victorias de billar seguidas sin perder (`GameConfig.aura`, `aura_best`).
- **Oferta del día** (`OfferPopup.gd`, dinero real): máximo 1 al día, nunca a jugadores con menos de 3 partidas.
- Rivales bot con nombre y foto (`new_bot_rival`, solo en el teléfono, no van al servidor). Carrera: anuncio de +2 TIROS
  solo cuando te falta poquito.
- Skins con relieve 3D (`scripts/MarbleDeco.gd`): CACTUS, ERIZO DE MAR y OJOTES (8 ojos 3D con `deco_eye.gdshader`;
  `eyes_3d` esconde los ojos pintados). La skin DIABLO está en pausa (no le gustó al usuario).
- **Pase de temporada**: solo VISTA PREVIA hecha y guardada (`scripts/menu/SeasonPassPanel.gd`, "TEMPORADA 1 · LA
  RANCIA", 12 niveles GRATIS / PASE MALDITO, último premio skin exclusiva "?"). Escondido: `HomeScreen.SHOW_PASS = false`.
  No guarda puntos ni cobra.
- Descartado por el usuario (no volver a hacer): mesa "Perro salchicha" (jugar en el lomo del perro de Wiener Crossing).

## Después de 0.9.18 (sin publicar todavía)
- Jefe: control nuevo = joystick flotante (`_DodgeOverlay` en RachaMatch): tocas donde sea, sale aro + perilla y la
  canica va hacia donde jalas (dirección pasada a la mesa con la cámara). Antes de los ataques hay preparación (2.2 s la
  primera vez, 1 s después) con un joystick fantasma que se mueve solo y "ARRASTRA EN CUALQUIER LUGAR" (SIN mano: el
  usuario rechazó la mano de tutorial). Aro "TÚ" sobre tu canica, barra "¡AGUANTA!" y la barra de abajo (Tazos,
  JAJA, tu tarjeta) se esconde mientras esquivas. Al recibir golpe hay empujón (`_knock`).
- Jefe: ya no ataca tras cada fallo. "ATACA EN" + bolitas (`_AttackMeter`): `SHOTS_BEFORE_ATTACK = [3, 2, 2]` tiros
  fallados por fase; meter canica no gasta tiro; en el último se pone rojo y sale "¡ÚLTIMO TIRO! LUEGO ATACA".
- Arreglo: en la racha la IA no tiraba si antes jugaste MISMO CEL (RachaMatch ponía `game_mode` sin
  `_sync_control_types`); ahora usa `set_game_mode`.
- Arreglo: nunca sale "LA IA" de nombre: `ai_rival_name()` inventa un rival bot si no hay. Tarjetas del HUD crecen
  con nombres largos (`CornerPlayerCard.extra_max`, letra mínima 19): la del rival a la derecha y la tuya a la
  izquierda (la barra de Tazos se recorre; el JAJA sigue a la tarjeta por `resized`).
- Arreglo: mesa ESTRELLA: el rayo para las casas de las tiradoras pasaba justo por la esquina de la muesca y daba 80;
  las tiradoras salían fuera de la mesa y nadie podía meter (estaba así en las versiones publicadas).
  `_reach_along()` tira 3 rayos y se queda con el más corto.
- Pruebas: `tent/shape_run.gd` + `all_shapes.sh` (las 24 mesas IA vs IA sin ventana, ~8 s c/u). Sin ventana salen
  errores "material is null"/"mesh m is null" del renderizador falso: no son del juego.
