# Configuración de Firebase (notificaciones push)

Las notificaciones push usan **Firebase Cloud Messaging (FCM)**. Hacen falta tres piezas:
la app móvil, el backend y, para el APK de CI, los secrets de GitHub.

> Ningún archivo de credenciales se versiona (`google-services.json`, claves de service
> account y `.env` están en `.gitignore`).

## 1. Proyecto en Firebase

1. En la [consola de Firebase](https://console.firebase.google.com) crea o abre el proyecto.
2. Agrega una app **Android** con el paquete `com.alientoandino.app`.
3. Descarga `google-services.json` y colócalo en `apps/mobile/android/app/google-services.json`.

## 2. App móvil

`lib/firebase_options.dart` lee la configuración de `--dart-define`. Copia los valores de
`google-services.json`:

| Variable                       | Dónde está en `google-services.json`     |
| :----------------------------- | :--------------------------------------- |
| `FIREBASE_API_KEY`             | `client[0].api_key[0].current_key`       |
| `FIREBASE_APP_ID`              | `client[0].client_info.mobilesdk_app_id` |
| `FIREBASE_MESSAGING_SENDER_ID` | `project_info.project_number`            |
| `FIREBASE_PROJECT_ID`          | `project_info.project_id`                |
| `FIREBASE_STORAGE_BUCKET`      | `project_info.storage_bucket` (opcional) |

Ponlos en `apps/mobile/.env` (ver `.env.example`) y ejecuta:

```bash
cd apps/mobile
flutter run --dart-define-from-file=.env
```

Si faltan, la app arranca igual pero sin push, y el log dice qué variable falta.

## 3. Backend

El backend envía con `firebase-admin` (`app/services/fcm_service.py`).

1. En Firebase: _Configuración del proyecto → Cuentas de servicio → Generar nueva clave privada_.
2. Guarda el JSON como `apps/backend/firebase-credentials.json` (ignorado por git; con Docker
   Compose local se monta con `./apps/backend:/app`).
3. En `apps/backend/.env` (y en el `.env` raíz para Docker):

```env
GOOGLE_APPLICATION_CREDENTIALS=firebase-credentials.json
```

> **No definas `VERTEX_PROJECT_ID` solo para push.** El JSON de la cuenta de servicio ya
> trae el `project_id`, y si `VERTEX_PROJECT_ID` está definido el tutor deja de usar Ollama
> local y llama a Vertex AI (nube).

En producción (VM de GCP) puede omitirse el archivo: se usan las _Application Default
Credentials_ de la cuenta de servicio de la instancia. En AWS u otro proveedor, monta el JSON
como secreto y apunta `GOOGLE_APPLICATION_CREDENTIALS` a su ruta absoluta.

## 4. APK de CI (`build-apk.yml`)

Crea estos **secrets** en _GitHub → Settings → Secrets and variables → Actions_:

- `GOOGLE_SERVICES_JSON`: el contenido completo de `google-services.json`.
- `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`,
  `FIREBASE_PROJECT_ID` y, opcional, `FIREBASE_STORAGE_BUCKET`.

Sin `GOOGLE_SERVICES_JSON` el workflow falla de inmediato con un mensaje claro.

## 5. Probar

1. Abre la app, inicia sesión y acepta el permiso de notificaciones (Android 13+).
2. La app registra el token en `POST /api/notifications/register-token`.
3. Llama a `POST /api/notifications/test` con tu sesión: debe responder
   `Enviado a 1 dispositivo(s)` y llegar la notificación.

Errores frecuentes: `No tenés tokens registrados` (el dispositivo no registró token: revisa
Google Play Services y las variables `FIREBASE_*`) o `No se pudo enviar ... (revisar
configuración FCM)` (credenciales del backend ausentes o de otro proyecto).
