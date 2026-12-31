# Guía de Configuración Paso a Paso (Costo \$0)

Esta guía te lleva desde cero hasta tener **PhotoGallery** funcionando en tu **iPhone 15 Pro**, conectado a tu **Nikon D7100** (o Canon/Sony), subiendo a tus 2 TB de **Google Drive**, generando tu **página personalizada con tu logo** al escanear el QR, e imprimiendo por AirPrint en tu **Canon SELPHY CP1500**.

---

## Paso 1: Crear tu credencial gratuita de Google Drive (5 minutos, \$0)

1. Entra a [Google Cloud Console](https://console.cloud.google.com/) con tu cuenta de Google AI Pro.
2. Arriba a la izquierda, crea un proyecto nuevo llamado **`PhotoGallery`**.
3. En el menú lateral ve a **APIs y servicios → Biblioteca**, busca **`Google Drive API`** y haz clic en **Habilitar**.
4. Ve a **APIs y servicios → Pantalla de consentimiento de OAuth**:
   - Tipo de usuario: **Externo** → Crear.
   - Nombre de la app: `PhotoGallery`, correo de soporte y de desarrollador: tu correo de Google.
   - En **Permisos (Scopes)** agrega `.../auth/drive.file`, `email`, `profile`.
   - En **Usuarios de prueba (Test users)** agrega **tu propio correo de Google** (esto te permite usar la app gratis sin pasar por verificación pública de Google).
5. Ve a **APIs y servicios → Credenciales → + Crear credenciales → ID de cliente de OAuth**:
   - Tipo de aplicación: **iOS**.
   - **ID del paquete (Bundle ID)**: escribe uno único para ti, por ejemplo: `com.tunombre.PhotoGallery` (recuerda exactamente este texto para el Paso 3).
   - Haz clic en **Crear**.
6. Copia el **ID de cliente** que te da Google, algo así:
   ```text
   123456789012-abcdefg123456.apps.googleusercontent.com
   ```
   Y anota su versión **invertida** (para iOS):
   ```text
   com.googleusercontent.apps.123456789012-abcdefg123456
   ```

---

## Paso 2: Publicar tu página web personalizada del QR gratis en GitHub Pages (\$0)

La carpeta `web/` ya contiene tu plantilla lista con diseño adaptable (modo claro/oscuro), tu logo, vista previa de la foto y botón **"Descargar foto"**.

1. **Pon tu propio logo:**
   - Reemplaza `web/assets/logo.svg` por tu logo (si usas PNG, guárdalo como `web/assets/logo.png` y cambia `assets/logo.svg` por `assets/logo.png` en `web/index.html`).
2. **Súbela gratis a GitHub Pages:**
   - Crea una cuenta gratis en [GitHub](https://github.com) (si no tienes) y crea un repositorio **público** llamado `galeria`.
   - Sube los archivos que están dentro de la carpeta `web/` (`index.html`, `styles.css`, `app.js` y `assets/`).
   - En el repositorio entra a **Settings → Pages → Build and deployment**:
     - Source: **Deploy from a branch**
     - Branch: **`main`** / **`(root)`** → **Save**.
   - En 1 minuto GitHub te dará tu URL gratis, por ejemplo:
     ```text
     https://tuusuario.github.io/galeria/
     ```
   - ¡Ábrela en tu celular para ver tu logo! Esa URL la pegarás en los **Ajustes** de la app.

---

## Paso 3: Instalar la app en tu iPhone 15 Pro desde la Mac (Gratis con Xcode)

Como este proyecto ya está en tu **OneDrive**, solo ábrelo en la Mac (o copia la carpeta `PhotoGallery` en un USB / GitHub).

1. En la Mac, instala **Xcode** gratis desde la App Store y ábrelo.
2. Abre el archivo **`PhotoGallery.xcodeproj`**.
3. **Configura tu Bundle ID y tu Apple ID gratuito:**
   - En el panel izquierdo haz clic en el icono azul **`PhotoGallery`** → pestaña **Signing & Capabilities**.
   - En **Team**, selecciona tu **Apple ID personal (Personal Team)** (no necesitas cuenta pagada de \$99).
   - En **Bundle Identifier**, pon exactamente el mismo que pusiste en Google Cloud (`com.tunombre.PhotoGallery`).
4. **Configura el URL Scheme de Google OAuth:**
   - Abre el archivo `PhotoGallery/Info.plist`.
   - Busca `com.googleusercontent.apps.REEMPLAZA_CON_TU_CLIENT_ID` y cámbialo por tu **ID de cliente invertido** del Paso 1.
5. **Instala en tu iPhone 15 Pro:**
   - Conecta tu iPhone 15 Pro a la Mac con cable USB-C.
   - En el iPhone activa **Ajustes → Privacidad y seguridad → Modo de desarrollador** (si Xcode te lo pide).
   - Arriba en Xcode selecciona tu **iPhone 15 Pro** y presiona **Play (▶)**.
   - La primera vez, en el iPhone ve a **Ajustes → General → VPN y gestión de dispositivos** y toca **Confiar** en tu Apple ID.
   - *Nota de Apple ID gratuito:* Cada 7 días solo reconectas el iPhone a la Mac y das Play (▶) 10 segundos antes de tu evento para renovar el certificado (tus eventos y marcos no se borran).

---

## Paso 4: Configurar la app en tu iPhone

1. Abre **PhotoGallery** → pestaña **Ajustes**:
   - Pega tu **iOS Client ID** (`...apps.googleusercontent.com`) y toca **Iniciar sesión con Google Drive**.
   - Pega la URL de tu plantilla web (`https://tuusuario.github.io/galeria/`).
2. Ve a la pestaña **Eventos**:
   - Crea tu evento (ej. `Boda Sofía y Carlos`).
   - Toca **Subir PNG (Archivos)** y selecciona tu marco diseñado con fondo transparente (recomendado: **1800×1200 px** para horizontal 3:2 o **1200×1800 px** para vertical, igual al papel 4×6 de la Canon SELPHY).
3. **Prueba rápida sin cámara primero:**
   - Ve a **En Vivo** → toca **Probar con foto** y elige cualquier foto de tu iPhone.
   - Verás cómo le coloca el marco, sube la original a `PhotoGallery Eventos/<Evento>/Originales`, sube la foto con marco a `Con Marco`, y te muestra el **QR** + botón de **Imprimir**. Escanea el QR con otro celular para ver tu página con tu logo.

---

## Paso 5: Conectar tu Nikon D7100 y tu Canon SELPHY CP1500

### Nikon D7100 (y Canon / Sony) por USB-C
1. Configura tu Nikon D7100 para disparar en **JPEG Fine** (o **RAW + JPEG Fine**; la app ignora el `.NEF` automáticamente para transferir el JPG en ~1 segundo).
2. Abre la app **PhotoGallery** en la pestaña **En Vivo**.
3. Conecta tu cable USB-C a la Nikon D7100 y enciende la cámara.
4. Espera 2–3 segundos a que el indicador superior cambie a verde: **`Nikon D7100 • Conectada y lista`**.
5. Toma una foto.
   - *Nota importante para la primera prueba con la D7100:* Si al conectar el cable el obturador físico de la D7100 se bloquea o no dispara el evento automático, revisa el panel **Diagnóstico USB** en **Ajustes** y prueba el botón **"Disparar"** o **"Traer última"** dentro de la app. Avísame qué aparece en el diagnóstico y ajustamos el comportamiento exacto para tu D7100.

### Canon SELPHY CP1500 (AirPrint + Datos Móviles al mismo tiempo)
Para subir a Google Drive (Internet) e imprimir por AirPrint (Wi-Fi local) al mismo tiempo sin depender del Wi-Fi del salón:
1. En tu iPhone 15 Pro enciende **Punto de acceso personal (Hotspot)** (en Ajustes → Punto de acceso personal → activa "Maximizar compatibilidad").
2. En tu **Canon SELPHY CP1500**, ve a **Ajustes Wi-Fi → Conectar vía router** y conéctala al Wi-Fi del Hotspot de tu iPhone.
3. En la app **PhotoGallery → Ajustes → Elegir Selphy**, selecciona tu **Canon SELPHY CP1500** una sola vez.
4. ¡Listo! Ahora tus fotos suben por 4G/5G a Google Drive y el botón **Imprimir** debajo de cada QR manda directo a tu Selphy CP1500 con un toque.
