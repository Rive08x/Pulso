# Cómo instalar Pulso en tu iPhone y Apple Watch (gratis, desde Windows)

Esto se hace **una sola vez**. Después, WatchBridge renueva la firma solo, siempre que prendas la compu un rato antes de que se cumplan los 7 días.

## Lo que necesitas

- Tu PC con Windows 11.
- Tu iPhone emparejado con tu Apple Watch, y el cable USB del iPhone.
- Un **Apple ID secundario** (recomendado). Es solo para firmar, para no meter tu cuenta principal en una herramienta de la comunidad.
  - Lo creas en https://account.apple.com → "Crear tu cuenta de Apple".

## 1. Prepara la compu

1. Instala **Apple Devices** desde la Microsoft Store. Trae el servicio que Windows necesita para hablar con el iPhone.
2. Descarga `watchbridge-windows.zip` de https://github.com/AdminZachary/WatchBridge/releases/latest.
3. Descomprímelo en una carpeta tuya, por ejemplo `Documentos\WatchBridge`.
   - Windows puede decir que es una app no reconocida. Dale "Más información" → "Ejecutar de todas formas".

## 2. Prepara el iPhone y el reloj

1. **iPhone:** Configuración → Privacidad y seguridad → **Modo de desarrollador** → activar → reiniciar → confirmar.
   - Si no aparece la opción, aparece después del primer intento de instalación.
2. **Reloj:** Configuración → Privacidad y seguridad → **Modo de desarrollador** → activar → reiniciar → confirmar.
   - Igual que en el iPhone, a veces aparece hasta después de que WatchBridge lo pide.

## 3. Descarga Pulso

Entra a la página de Releases del repo de Pulso y baja el `Pulso.ipa` más reciente.

## 4. Instala con WatchBridge

1. Conecta el iPhone por USB y abre `WatchBridge.exe`.
2. Selecciona tu iPhone. Si el iPhone pregunta "¿Confiar en esta computadora?", dale **Confiar**.
3. Sigue los pasos para preparar el reloj: acepta "Confiar" en el reloj y activa el Modo de desarrollador si te lo pide. Luego dale "Check again".
4. Inicia sesión con tu **Apple ID secundario**.
5. Elige `Pulso.ipa` y dale instalar. Primero se instala en el iPhone y luego en el reloj.
6. Activa la **renovación automática** de WatchBridge, con el ícono en la bandeja y "iniciar con Windows".

## 5. Primera vez en el iPhone

- Ajustes → General → **VPN y gestión de dispositivos** → toca tu Apple ID secundario → **Confiar**.

## 6. Prueba de la Fase 0 (dime qué ves)

- [ ] Pulso abre en el **iPhone**.
- [ ] En el iPhone, "Dar permiso a Salud" muestra la pantalla de permisos y luego tu FC, FC en reposo y HRV.
- [ ] Pulso abre en el **reloj**.
- [ ] En el reloj, "Permiso Salud" funciona y se ven tus números.
- [ ] En el reloj, "FC en vivo" muestra tu frecuencia cardiaca, cambiando cada segundo.
- [ ] La complicación **"Pulso · FC"** se puede agregar a una carátula: mantén presionada la carátula → Editar → Complicaciones.
- [ ] Abajo dice "La firma vence en X días".

Si algo falla, mándame captura del error de WatchBridge o de la pantalla.

## Cada semana

- No tienes que hacer nada si WatchBridge está en renovación automática y la compu se prende al menos una vez antes de que se cumplan los 7 días, con el iPhone en el mismo Wi-Fi.
- Si se te pasa, la app no abre, pero **no pierdes nada**. Conectas el iPhone, renuevas y listo.
