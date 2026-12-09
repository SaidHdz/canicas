# Canicas — memoria del proyecto

Estado al 9 de diciembre de 2026 (última versión publicada: **v0.9.6**, code 34).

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
