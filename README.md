# Pulso

Pulso es un coach de energía, recuperación, sueño, estrés, gym y nutrición para Apple Watch, pensado para el SE 3 de 40 mm. Viene con una app compañera para iPhone.

- **Estado:** versión 0.1, falta probarla en el reloj real.
- **Compilación:** GitHub Actions (macOS) corre las pruebas del motor, genera `Pulso.ipa` y saca capturas del simulador en cada push a `main`.
- **Instalación:** con el instalador propio ([Rive08x/PulsoInstalador](https://github.com/Rive08x/PulsoInstalador)) y un Apple ID gratis. Ver [docs/instalar.md](docs/instalar.md).

Tus datos de salud nunca salen de tu iPhone y tu reloj. Este repo solo tiene código.

## Qué hace

| En el reloj | Cómo |
|---|---|
| Energía 0–100 | Simulación cada 15 min: el sueño y el reposo recargan, la actividad y el estrés gastan |
| Recuperación | VFC, FC en reposo, sueño, respiración y temperatura contra tus 60 días |
| Sueño | Puntaje, fases, deuda de 7 días y hora sugerida para dormir |
| Estrés | Solo en ratos quieto; botón de medición de 60 s |
| Gym | Peso sugerido (progresión doble), corona para peso y reps, doble toque = serie hecha, descanso con vibración, comparación con la sesión pasada, cambio de ejercicio con un toque, calentamiento y discos por lado |
| Comida | Lo de siempre en 1 toque (según la hora), dictado («dos tacos de pastor y una coca»), combos, búsqueda en 209 alimentos |
| Complicaciones | Energía, recuperación y lo que te falta comer |

En el iPhone: resumen del día, búsqueda, dictado y código de barras (Open Food Facts), editor de rutinas, pegar rutinas en texto, series por músculo a la semana, historial con 1RM estimado, conexión opcional con Hevy (Hevy Pro).

## Estructura

| Carpeta | Qué hay |
|---|---|
| `Packages/PulsoCore/` | Motor en Swift puro: algoritmos, base de alimentos, parser, gym, Hevy. Con pruebas |
| `Shared/` | HealthKit, cálculo del día y colores (reloj, iPhone y complicaciones) |
| `SharedApp/` | Estado guardado y sincronización reloj ↔ iPhone |
| `WatchApp/` | App del reloj |
| `WatchWidgets/` | Complicaciones |
| `iOSApp/` | App de iPhone |
| `mockup/` | Maqueta interactiva en HTML |
| `scripts/` | Compilar el .ipa y sacar capturas del simulador |
