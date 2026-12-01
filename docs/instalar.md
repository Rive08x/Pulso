# Cómo instalar Pulso en tu iPhone y Apple Watch (gratis, desde Windows)

Esto se hace **una sola vez**. Después, el instalador renueva la firma solo, siempre que prendas la compu un rato antes de que se cumplan los 7 días.

El instalador es nuestra propia copia de WatchBridge, compilada desde código revisado en [Rive08x/PulsoInstalador](https://github.com/Rive08x/PulsoInstalador). Tu contraseña de Apple solo va a Apple.

## Lo que necesitas

- Tu PC con Windows 11.
- Tu iPhone emparejado con tu Apple Watch, y el cable USB del iPhone.
- Tu Apple ID (o uno secundario, si prefieres no usar el principal).

## 1. Prepara la compu

1. Instala **Apple Devices** desde la Microsoft Store. Trae el servicio que Windows necesita para hablar con el iPhone.
2. Baja `WatchBridge.exe` del Release más reciente de [PulsoInstalador](https://github.com/Rive08x/PulsoInstalador/releases) (ya está en `Documentos\PulsoInstalador`).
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
4. Inicia sesión con tu **Apple ID**.
5. Elige `Pulso.ipa` y dale instalar. Primero se instala en el iPhone y luego en el reloj.
6. Activa la **renovación automática** de WatchBridge, con el ícono en la bandeja y "iniciar con Windows".

## 5. Primera vez en el iPhone

- Ajustes → General → **VPN y gestión de dispositivos** → toca tu Apple ID → **Confiar**.

## 6. Primera prueba (dime qué ves)

- [ ] Pulso abre en el **iPhone**: das permiso a Salud, llenas tu perfil y ves la pestaña Hoy.
- [ ] Pulso abre en el **reloj**: das permiso y ves Energía, Recuperación y Sueño (después de dormir una noche con el reloj).
- [ ] **Comida:** dictas «tres huevos y dos tortillas» y se guarda; aparece en Salud → Nutrición.
- [ ] **Gym:** Empezar, giras la corona para el peso, doble toque = serie hecha, vibra al acabar el descanso.
- [ ] La complicación **Pulso** se puede agregar a una carátula: mantén presionada la carátula → Editar → Complicaciones.
- [ ] En Perfil dice "La firma vence en X días".

Si algo falla, mándame captura del error o de la pantalla.

## Cada semana

- No tienes que hacer nada si el instalador está en renovación automática y la compu se prende al menos una vez antes de que se cumplan los 7 días, con el iPhone en el mismo Wi-Fi.
- Si se te pasa, la app no abre, pero **no pierdes nada**. Conectas el iPhone, renuevas y listo.
