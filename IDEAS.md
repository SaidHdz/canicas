# Ideas (lluvia de ideas, nada de esto está hecho)

Fecha: 10 dic 2026. Salió de una búsqueda sobre qué le gusta y qué odia la gente de los juegos de billar
(reseñas de 8 Ball Pool, foros de billar, juegos nuevos tipo Balatro con billar).

**Lo que odia la gente:** tramposos, sensación de casino (apostar fichas, mesas caras), rivales al azar y
perder por tiros de suerte. **Lo que le gusta:** partidas rápidas, física que se sienta bien, personalizar
y jugar con amigos. **Tendencia 2026:** billar con mejoras raras entre mesas (Pool of Madness, Ultrapool,
Rack and Slay). Nuestro juego ya es "billar con poderes absurdos": hay que presumirlo.

---

## Las que te gustaron

### CAUGHT IN 4K: repetición y clip de los tiros épicos (idea 4) — YA ESTÁ la repetición (falta compartir)

**Qué es:** cuando pasa algo épico o ridículo, sale un botón "CAUGHT IN 4K" al terminar el tiro. Lo pasa
otra vez en cámara lenta, con sello y, si se puede, lo guardas o lo compartes.

**Cómo detectar los tiros que valen la pena** (todo esto ya se puede medir en la partida):
- **Suerte (SLOP):** una bola entra después de 3 rebotes o más en la banda, o la mete otra bola que la
  tiradora ni tocó (cadena de 2 choques o más).
- **Épico:** 3 bolas o más en un solo tiro, combo largo, la bola entra casi parada en el labio del hoyo,
  o se metió gracias a un Tazo.
- **Desastre:** meter tu tiradora en el último tiro, no tocar nada, o que la bola salga escupida del hoyo.
- Cada tiro suma puntos según esto. Si pasa de un límite, aparece el botón. Así no sale en todos los
  tiros y se siente especial.

**Qué tan complicado es** (de más fácil a más difícil):
1. **Repetición dentro del juego: fácil o medio.** La partida en línea ya guarda las posiciones de todas
   las canicas varias veces por segundo para mandarlas al invitado. Se puede guardar lo mismo del último
   tiro (unos 5 segundos) y "volver a dibujarlo" en cámara lenta con otra cámara. No graba video, así que
   casi no gasta. **Esto solo ya vale la pena.**
2. **Compartir una foto del momento: medio.** Tomar la foto de la pantalla es fácil. Lo difícil es el
   botón de "compartir" de Android: Godot no lo trae y hace falta un plugin de Android (hay gratuitos)
   o escribir uno pequeño.
3. **Compartir el clip como gif o video: difícil.** Habría que tomar unas 60 fotos chicas durante la
   repetición (360x640, 15 por segundo) y armarlas en un gif. En el teléfono armar el gif tarda varios
   segundos (se haría en segundo plano con "guardando…"). Un video MP4 de verdad necesita un plugin de
   Android que use el codificador del teléfono. Recomendación: empezar por 1 y 2, y dejar el gif para
   después si la gente lo usa.
- Ponerle marca de agua "Super Cursed Pool" a la foto o el clip: así cada vez que lo suben es publicidad.

### Contador de AURA (idea 3)

- Cada tiro suma o resta aura: combos, CALLED IT y tiros épicos suben; meter tu tiradora, fallar todo o
  que te escupa el hoyo baja ("-500 AURA").
- Al final de la partida: "AURA FARMER" o "NEGATIVE AURA" con el total.
- Se puede guardar el aura total en el perfil (otro número para presumir, junto a los puntos).
- En inglés se queda "AURA"; en español también, todos lo dicen así.

### Racha maldita: 5 mesas seguidas tipo Balatro (idea 8)

- Juegas 5 mesas seguidas contra el bot. Entre mesa y mesa eliges 1 de 3 cosas: un Tazo, una mejora
  (por ejemplo "tus bolas rebotan más") o una maldición que te da premio extra si la aguantas.
- La mesa 5 es una mesa jefe con su propia regla (aquí entran la Sartén y el Escritorio cuando estén los
  modelos).
- Si pierdes una mesa se acaba la racha. Premio según hasta dónde llegaste.
- Es el modo que sigue la tendencia de 2026 y da muchas horas sin hacer mesas nuevas: reusa todo.

### El rey de la mesa (idea 9)

- En línea, como en el bar: el que gana se queda en la mesa y los demás hacen fila para retarlo.
- Corona al que lleva más victorias seguidas, y su nombre en el Megáfono ("JOSESITO LLEVA 7 SEGUIDAS").
- Necesita salas de más de 2 personas (fila de espera y espectadores). Es lo más pesado de hacer de esta
  lista porque toca el servidor.
- Versión fácil para empezar: sala de amigos donde el que pierde le pasa el lugar al siguiente.

### Tazo ROBATIZAS (idea 10)

- Chiste de bar: robarse la tiza del otro. En el siguiente turno del rival, su línea de apuntar sale
  mucho más corta (o tiembla).
- Animación: una mano se lleva el cubito de tiza azul del borde de la mesa.
- Fácil: es parecido a MIRA CHUECA, que ya existe.

### Tomatazo (burla en línea) — YA ESTÁ

- Mientras el rival apunta, le avientas un tomate que se embarra en su pantalla y escurre despacio.
- Solo se ve, no afecta el tiro. Límite de 1 o 2 por partida para que no sea molesto.
- Variantes para la tienda: huevo, pastel, slime.

---

## Festejo del gatito scuba (video que mandaste) — YA ESTÁ

- **El video:** 10 segundos, 720x1280, fondo verde, el gatito bailando chiquito en la parte de arriba.
- **Cómo meterlo (fácil):**
  - Recortar solo el gatito, quitarle el verde en la computadora (no en el teléfono) y dejar 2 o 3
    segundos del baile en bucle.
  - Guardarlo como tira de imágenes con fondo transparente, no como video: pesa menos y no necesita el
    shader de croma.
  - En el juego: el gatito sale bailando parado junto al hoyo donde entró la canica (o arriba de la
    botella), 2 segundos, y se va.
- **Ojo con el audio:** la canción del video seguramente tiene dueño. Mejor sin audio o con un sonido que
  busques tú.
- **Ojo con el video:** el gatito es de alguien. Como meme circula mucho, pero si el juego crece se puede
  pedir que lo quiten. Opción segura: pedirle a tu amigo un gatito 3D propio bailando igual (además
  combina con el ovni gato).
- Nombre: "SCUBA CAT" en inglés, "GATITO SCUBA" en español.

---

---

## Segunda ronda (lo que elegiste)

**Regla de Tazos:** todos tienen que ser diferentes entre sí. Por eso no va CHONK (se parece a otros), y
de la lista nueva de Tazos no quedó ninguno.

### Mesa de microondas (evento)
- La mesa gira despacio como el plato del microondas, con el zumbido de fondo; al final suena "ding".

### Terremoto de bocina (evento)
- Cae una bocina en una orilla y suena una canción saturada (volumen bajo, la canción la buscas tú).
- Con cada golpe del bajo la mesa vibra y empuja las canicas un poquito.
- Variante: las canicas "bailan" un baile viral de TikTok: se pinta encima de cada canica un personaje
  hecho con PNG por cuadros (tira de imágenes), y la canica brinca al ritmo.

### Festejos
- **Cono de la vergüenza (YA ESTÁ):** el que pierde trae un cono en su canica en la revancha; si gana se lo quita.
- **Lentes de sol pixeleados (quizá):** le caen unos lentes de pixel a tu canica después de un tiro épico.

### Mapas
- **Navidad (YA ESTÁ EN EL JUEGO: mesa `navidad`):** pino al centro de la mesa (estilo de la referencia:
  pisos de conos con facetas, verde limón y verde azulado), nieve en cada piso, foquitos que parpadean
  con brillo de semitono (como la luz del gif del ovni), estrella, regalos alrededor que estorban, suelo
  nevado con destellos y nieve cayendo. Falta: meterlo como mesa (choques del pino y de los regalos).
- **Estanque con patos (prueba en `wip/agua/`):** la mesa es un estanque: el tapete es agua (no cambia
  cómo ruedan), las bandas son de tierra con la orilla mojada y pastito, los hoyos son remolinos, y
  alrededor el pasto a cuadros del juego. Espuma de encaje junto a la tierra, las rocas y las canicas,
  olitas, crestas blancas y reflejos. Patos nadando que se pueden comer una canica: le pegas al pato para
  que la suelte, o la escupe solo después de un rato. Falta el modelo del pato.

---

## Racha maldita = boss run / modo historia (propuesta)

- **Qué es:** una ruta de jefes. Cada jefe es "el dueño" de una mesa rara y tiene una habilidad especial
  que usa contra ti. Le ganas y sigues al siguiente; si pierdes, reintentas ese jefe (no se pierde todo).
- **Capítulos:** cada capítulo = 2 mesas normales de calentamiento + 1 jefe. Mapa de capítulos como el de
  Carrera (ya existe), con un cartelito de texto antes de cada jefe (frase meme, sin caras: el jefe se
  representa con su mesa, su objeto y su nombre).
- **El jefe en la mesa:** barra de vida = canicas que le faltan. A media vida se "enoja" y su habilidad
  sale más seguido.
- **Jefes (ideas, cada uno con su habilidad):**
  1. **El Abuelo del Parque:** se le olvida dónde dejó los hoyos: cada 2 turnos mueve uno.
  2. **La Tía del Microondas:** la mesa gira; con el "ding" las canicas calientes rebotan más.
  3. **DJ Bocina:** con cada golpe del bajo todas las canicas brincan (terremoto de bocina).
  4. **Don Pato (estanque):** sus patos se comen tus canicas; pégales para que las escupan.
  5. **Santa Rancio (Navidad):** suelta regalos que estorban; uno es carbón y explota.
  6. **El Chueco:** inclina la mesa a su favor (mesa chueca, ya existe).
  7. **La Suegra:** copia el último Tazo que usaste.
  8. **Jefe final:** mezcla las habilidades de todos, una por turno.
- **Premios:** cada jefe da algo único (una foto de perfil, un festejo o un Tazo propio, sin repetir
  ninguno) además de MARBUX. Acabar la ruta da un premio grande.
- **Opinión:** me late más que la versión de cartas, porque cada mapa nuevo (Navidad, estanque,
  microondas, bocina) entra con sentido como jefe en vez de ser solo un fondo. Lo nuevo por hacer: el mapa
  de capítulos (se reusa Carrera), la barra de vida del jefe y las habilidades. Empezaría con el capítulo 1
  (3 jefes) para probar que sea divertido antes de hacer los 8.

## Tutorial chiquito (YA ESTÁ: primera partida)

- Solo la primera vez que alguien abre el juego: una mesa guiada contra el bot, de 3 pasos.
  1. "Arrastra hacia atrás para apuntar, suelta para tirar" con efecto de toque y estela (sin manita).
  2. "Mete canicas en los hoyos para llenar tu botella. Si se cae tu tiradora es FALTA."
  3. "Cuando se llena la ADRENALINA, toca un Tazo."
- Velo oscuro con un hueco de luz sobre lo que se explica. Se puede saltar con SALTAR.
  Al terminar, sigue una partida normal.
- Lo demás se enseña solo cuando aparece por primera vez (eso ya lo hace el panel de novedades de la mesa),
  y los consejos tontos de la pantalla de carga ayudan de paso.

## Después
- **Rey de la mesa** (en línea, el que gana se queda): se ve después de la Racha maldita.

