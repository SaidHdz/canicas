# Subir Super Cursed Pool a Google Play (prueba interna)

La **prueba interna** es la forma más rápida de que otros lo prueben: hasta 100 personas por correo, sin revisión larga y con link de descarga directo desde Play.

## 1. Crear la llave de subida (una sola vez, la haces tú)
En PowerShell, desde la carpeta del proyecto. Te va a pedir una contraseña: **guárdala bien**, sin ella no puedes subir actualizaciones.
```powershell
& "C:\Program Files\Java\jdk-17\bin\keytool.exe" -genkeypair -v -keystore "$env:USERPROFILE\supercursedpool-upload.keystore" -alias upload -keyalg RSA -keysize 2048 -validity 10000
```
- Guarda el archivo `.keystore` fuera del repo y haz un respaldo (USB, nube privada).
- En Godot: **Editor → Configuración del editor → Exportar → Android**:
  - Release Keystore: `C:\Users\User\supercursedpool-upload.keystore`
  - Release User: `upload`
  - Release Password: la que elegiste

## 2. Generar el AAB
```powershell
bash tools/play_aab.sh
```
Deja el archivo en `build/super_cursed_pool-v<versión>-<code>.aab`.

## 3. Crear la app en Play Console
1. **Crear app** → Nombre: `Super Cursed Pool: Billiards` · Idioma: Español (Latinoamérica) · Juego · Gratis.
2. **Ficha de Play Store principal**: copia los textos de `ficha.md` y sube lo de `graficos/`:
   - Ícono: `icono_512.png`
   - Gráfico destacado: `banner_1024x500.png`
   - Capturas de teléfono: `captura_01.png` a `captura_08.png`
3. **Contenido de la app** (menú izquierdo, abajo): política de privacidad, anuncios (No), acceso a la app (sin restricciones), clasificación de contenido, público objetivo (13+) y seguridad de los datos. Las respuestas están en `ficha.md`.
4. **Pruebas → Prueba interna → Crear versión**:
   - Acepta **Firma de apps de Google Play** (Google guarda la llave final; la tuya es solo para subir).
   - Sube el `.aab`, ponle notas de la versión y guarda.
5. **Pruebas → Prueba interna → Testers**: crea una lista con los correos de tus amigos y copia el **link para unirse**. Ellos abren el link, aceptan y lo instalan desde Play.

## 4. Antes de mandar la ficha a revisión
- [ ] Cambiar `CORREO_DE_CONTACTO` en `server/privacidad/index.html` por tu correo de contacto.
- [ ] Subir la política al servidor con `sh server/instalar.sh` y revisar que abra https://canicas.ravynstudio.mx/privacidad/
- [ ] Poner ese mismo link en Play Console → Contenido de la app → Política de privacidad.

## Ojo
- **El ID `com.devdiavlo.supercursedpool` ya no se puede cambiar** una vez subido.
- Las cuentas personales de Play creadas después de nov. 2023 necesitan una **prueba cerrada con al menos 12 testers durante 14 días** antes de poder publicar en producción. La prueba interna no tiene ese requisito.
- Cada AAB nuevo necesita un `version/code` mayor; `tools/play_aab.sh` lo sube solo.
- El APK de GitHub ahora también usa el ID nuevo: quien tenga instalada la versión vieja (`com.canicas.juego`) la va a ver como otra app.
