# Pulso

Pulso es un coach de energía, recuperación, sueño, estrés, gym y nutrición para Apple Watch, pensado para el SE 3 de 40 mm. Viene con una app compañera para iPhone.

- **Estado:** Fase 0, una app de prueba para validar la instalación gratis desde Windows.
- **Compilación:** GitHub Actions (macOS) genera `Pulso.ipa` en cada push a `main` y lo publica en Releases.
- **Instalación:** WatchBridge con un Apple ID gratis. Ver [docs/instalar.md](docs/instalar.md).

Tus datos de salud nunca salen de tu iPhone y tu reloj. Este repo solo tiene código.

## Estructura

| Carpeta | Qué hay |
|---|---|
| `project.yml` | Proyecto XcodeGen (el `.xcodeproj` se genera en CI) |
| `iOSApp/` | App de iPhone |
| `WatchApp/` | App del reloj |
| `WatchWidgets/` | Complicaciones |
| `Shared/` | Código compartido (HealthKit, info de firma) |
| `scripts/` | Compilar el .ipa y sacar capturas del simulador |
