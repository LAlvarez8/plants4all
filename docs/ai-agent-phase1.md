# Agente IA de plants4all — Fase 1

Base para el agente de Agentforce: acciones invocables que el agente
(y los Flows) pueden usar para avisar y responder sobre riego,
temperatura y cuidados.

## Clima por ubicación de cada planta

- `Plant__c.Latitude__c` y `Plant__c.Longitude__c` guardan dónde está
  cada planta. La app está pensada para usuarios en todos los países:
  ya no hay coordenadas fijas.
- `ForecastService.getForecast(latitude, longitude)` consulta
  Open-Meteo con esas coordenadas (`timezone=auto`) e incluye
  `precipitation_probability_max` y `precipitation_sum`.
- `ForecastService.getTodayTemperature()` quedó como compatibilidad y
  ahora lanza una excepción pidiendo usar `getForecast(...)`, para no
  dar el clima de otra región por error.
- Plantas sin coordenadas: las alertas de temperatura las omiten y
  las acciones devuelven un mensaje pidiendo registrar la ubicación.

## Acciones invocables nuevas

- `PlantsNeedingWaterAction` — plantas del dueño con riego vencido o
  para hoy. Omite las que tienen probabilidad de lluvia de 60% o más
  en su ubicación (constante `RAIN_PROBABILITY_THRESHOLD`). Con
  `sendNotifications = true` envía notificación en la app
  (tipo `Watering_Alert`).
- `PlantTemperatureRiskAction` — riesgo Hot/Cold/Both/None comparando
  el pronóstico de la ubicación de la planta contra el rango ideal
  de su especie.
- `SpeciesCareSuggestionsAction` — sugerencias de riego,
  fertilización, luz, pulverización y notas de la especie, más el
  dato de lluvia de hoy si la planta tiene coordenadas.

## Pendiente (fases siguientes)

- Crear el agente en Agent Builder y conectarle estas acciones.
- Alertas por correo y WhatsApp además de la notificación en la app.
- Asignar coordenadas a las plantas existentes.
