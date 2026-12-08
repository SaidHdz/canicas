# Arte de Tazos

## Personajes (centro del Tazo)

1. Dibuja el personaje en un **PNG de 1024×1024 con fondo transparente**.
2. Usa `_plantilla/plantilla_personaje.png` como guía (Godot no la importa):
   - **Círculo verde** = área segura. Lo que quede fuera se corta o queda debajo del aro de tinta.
   - **Rectángulo azul** = letrero con el nombre (opcional, va dibujado en el mismo PNG).
3. Guárdalo en `personajes/<id>.png`. El `<id>` es el del Tazo en `scripts/TazoDB.gd`
   (por ejemplo `bombocha.png`, `rayo.png`, `iman.png`).
4. Listo: `Tazo3D` lo carga solo. Si no hay PNG para ese Tazo, usa `personajes/mascota.png`
   (la mascota de BotoanaZ); si tampoco existe, dibuja un emblema provisional.

Para variantes del mismo Tazo (otro personaje), usa otro nombre de archivo y pásalo como
`character_id` en `Tazo3D.setup(tazo_id, material_id, character_id)`.

## Estilo

- Cel shading / cómic: contorno de tinta grueso, 2–3 tonos de color por zona, brillos duros.
- Colores saturados; las sombras tiran a morado frío, no a negro.
- El fondo del Tazo lo pone el material (rareza), no lo dibujes:

| Rareza | Material | Fondo / efecto |
|---|---|---|
| Básico | Plástico | Impresión plana a dos tonos + brillo plástico |
| Normal | Metal | Tapa de lata, trama de puntos, borde dorado, desgaste (tiñe al personaje) |
| Raro | Holográfico | Holograma tipo CD + destellos (tiñe las zonas claras del personaje) |
| Épico | Peluche | Afelpado sobre todo el arte (incluido el personaje) |
