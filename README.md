# ECOEMS 2027 · Base de despliegue v0.3

Sitio estático preparado para publicar el prototipo en Vercel usando el subdominio gratuito `*.vercel.app`.

## Incluye

- `index.html`: prototipo navegable con banco local de demostración y flujo de revisión conceptual.
- `manifest.webmanifest`, `sw.js`, `icon.svg`: instalación PWA y caché básica del shell de la aplicación.
- `vercel.json`: encabezados de seguridad básicos y configuración de URLs.
- `database/001_initial_schema.sql`: esquema inicial de Supabase elaborado en la etapa anterior.
- `.env.example`: variables previstas para una futura conexión de Supabase. Esta versión no las utiliza todavía.

## Publicar en Vercel

1. Descomprime el ZIP.
2. Crea un repositorio privado en GitHub y sube el contenido de esta carpeta a la raíz del repositorio.
3. Entra a https://vercel.com y selecciona **Add New → Project**.
4. Importa el repositorio de GitHub.
5. Framework Preset: **Other**.
6. Build Command: dejar vacío.
7. Output Directory: `.` (raíz del proyecto).
8. Install Command: dejar vacío.
9. Pulsa **Deploy**. Vercel asignará un subdominio `*.vercel.app`.

También puedes usar Vercel CLI desde la carpeta del proyecto con `npx vercel` y seguir las instrucciones.

## Probar localmente

Abre `index.html` directamente o ejecuta un servidor estático, por ejemplo `npx serve .`.

## Instalar como aplicación

Después de desplegar mediante HTTPS, abre la URL desde el navegador del teléfono y utiliza la opción **Añadir a pantalla de inicio** o **Instalar aplicación** si está disponible.

## Estado y límites importantes

- Esta versión es un prototipo estático. Los perfiles, roles y aprobaciones siguen siendo simulados localmente.
- Los datos se guardan en el almacenamiento local del navegador; no se comparten entre usuarios ni dispositivos.
- No existe todavía autenticación real, sincronización, panel docente seguro ni conexión con Supabase.
- El service worker almacena el shell de la aplicación para facilitar su apertura sin conexión; no sincroniza datos.
- No cargues información personal real ni publiques el sitio como plataforma académica definitiva.
- El esquema SQL debe revisarse y probarse con RLS antes de utilizarlo en producción. La guía disponible es ECOEMS 2025 y no sustituye el temario oficial 2027.

## Próxima etapa

Conectar Supabase Auth y la base de datos, probar RLS con cuentas separadas de estudiante, profesor, coordinador y administrador, y solo entonces habilitar el registro público.
