# plants4all — Roadmap de mejoras UX (aprobado por Leo, 2026-12-17)

Leo aprobó implementar las 8 mejoras desde el punto de vista del usuario.
Este documento dice qué fase cubre cada una, de qué depende y en qué orden
se recomienda construirlas. Decisiones base de Leo: alertas por todos los
medios (app, correo, WhatsApp), agente proactivo + conversacional, clima
por ubicación de cada planta, usuarios en todos los países.

## Las 8 mejoras y su fase

| # | Mejora | Fase | Estado |
|---|--------|------|--------|
| 1 | Registro en 30 segundos: foto → IA identifica especie → sugiere cuidados | 3 | Pendiente |
| 2 | Ubicación automática con GPS, sin teclear coordenadas | 2 | ✅ En PR Fase 2 |
| 3 | Dashboard "¿Qué hago hoy?" | 2 | ✅ En PR Fase 2 |
| 4 | Botón "Ya regué" de un toque | 2 | ✅ En PR Fase 2 (en dashboard; desde la notificación queda para Fase 4) |
| 5 | Historial de fotos / línea de tiempo de crecimiento | 2 (base) | ✅ En PR Fase 2 |
| 6 | Diagnóstico por foto (hoja enferma → causa y qué hacer) | 3 | Pendiente |
| 7 | Modo vacaciones | 4 | Pendiente |
| 8 | Comunidad ligera (plantas de tu ciudad/clima) | 4 | Pendiente |

La Fase 1 (PR #1) es la base: campos de latitud/longitud por planta,
ForecastService por coordenadas con probabilidad de lluvia y las acciones
invocables del agente (riego, riesgo de temperatura, sugerencias).

## Fase 2 — UX diaria (este PR)

- **Ubicación automática**: el LWC `plantLocation` ahora tiene botón
  "Usar mi ubicación" (GPS de la app móvil o del navegador) y guarda las
  coordenadas en la planta vía `PlantLocationController`.
- **Dashboard "¿Qué hago hoy?"**: LWC `todayCareDashboard` +
  `TodayCareController.getTodayCare()`: riego de hoy (se omite si la
  probabilidad de lluvia en la ubicación de la planta es ≥60%),
  fertilización de hoy, alertas de temperatura y aviso de lluvia de
  mañana. Estado vacío amable cuando no hay nada que hacer.
- **"Ya regué" / "Ya fertilicé" de un toque** en el dashboard:
  `markWatered` / `markFertilized` actualizan la fecha y recalculan la
  próxima con `FrequencyService`.
- **Historial de fotos (base)**: LWC `photoTimeline` +
  `PlantPhotoTimelineController`. Las fotos ya se guardaban como
  ContentDocument vinculados a la planta, así que solo se consultan y se
  muestran por fecha. La comparación automática "se ve más amarilla que
  el mes pasado" depende de la Fase 3 (visión).
- `ForecastService` ahora pide 2 días de pronóstico para poder avisar la
  lluvia de mañana (`getRainProbabilityTomorrow`).

## Fase 3 — Visión por IA: identificación y diagnóstico (mejoras 1 y 6)

- **Registro en 30 segundos**: foto → identificación de especie →
  prellenar riego/luz/temperatura desde el catálogo `Species__c` (o crear
  la especie si no existe) → el usuario solo confirma.
- **Diagnóstico por foto**: foto de hoja enferma → causa probable
  (exceso de riego, plaga, falta de luz) y pasos a seguir, integrado al
  agente conversacional.
- **Dependencias**:
  - API de visión externa (p. ej. un modelo multimodal) con clave propia:
    Leo debe crear la cuenta/clave y guardarla en la org como Named
    Credential / External Credential, nunca en código.
  - Remote Site / Named Credential configurado en la org de Leo y
    permisos de callout para el usuario.
  - Costo por llamada: definir límites (p. ej. N diagnósticos gratis al
    mes) antes de abrirlo a usuarios de todos los países.
  - Privacidad: las fotos salen de Salesforce hacia el proveedor de
    visión; hay que decirlo en la UI y pedir consentimiento.
  - Alternativa Salesforce: Einstein/Agentforce con capacidades de
    imagen según la licencia de la org; evaluar antes de contratar API
    externa.

## Fase 4 — Vacaciones, comunidad y canales (mejoras 7, 8 y alertas)

- **Modo vacaciones**: rango de fechas → la app sugiere riego profundo
  antes de salir, pausa o reprograma alertas y puede avisar a un amigo
  designado. Dependencias: campos de ausencia en el usuario/planta,
  lógica en el scheduler de alertas y en el dashboard.
- **Comunidad ligera**: ver plantas de otros usuarios de tu ciudad y qué
  especies sobreviven en tu clima. Dependencias: modelo de datos de
  visibilidad (opt-in por planta), reglas de compartición (sharing),
  moderación de fotos/comentarios y cumplimiento de privacidad por país.
  Empezar solo lectura y opt-in.
- **Alertas por todos los medios** (decisión de Leo):
  - App: ya existe (notificaciones de temperatura y riego, Fase 1).
  - Correo: ya existe el reporte diario; falta correo inmediato de
    alerta con botón "Ya regué" (link firmado).
  - WhatsApp: requiere canal configurado (WhatsApp Business API /
    Messaging de Salesforce o proveedor externo), número verificado,
    plantillas aprobadas por Meta y opt-in del usuario. Es también la
    base del negocio de agentes WhatsApp de Leo.
  - "Ya regué" desde la notificación: en app móvil requiere acción
    personalizada; por WhatsApp/correo se resuelve con respuesta o link.

## Orden recomendado

1. **Fase 2** (este PR): sin ubicación automática y sin "qué hago hoy",
   la Fase 1 no se siente. Mergear después del PR #1.
2. **Fase 3**: identificación por foto es el momento "wow" y el
   diagnóstico es el diferenciador; ambos comparten la misma
   infraestructura de visión.
3. **Fase 4**: vacaciones y comunidad retienen usuarios; WhatsApp abre
   el canal que Leo quiere para su negocio.

## Notas técnicas

- Nada de coordenadas fijas: todo el clima sale de la ubicación de cada
  planta (usuarios en todos los países).
- Umbral de lluvia para omitir riego: 60% (constante
  `RAIN_PROBABILITY_THRESHOLD`, ajustable).
- Los tests Apex de cada fase se ejecutan al desplegar en la org; no se
  corren en el repo.
