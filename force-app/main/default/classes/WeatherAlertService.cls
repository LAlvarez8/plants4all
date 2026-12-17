public with sharing class WeatherAlertService {
  private static final String NOTIFICATION_TYPE_DEVELOPER_NAME = 'Temperature_Alert';

  @TestVisible
  private static Boolean skipNotifications = false;

  // ─── MÉTODO PRINCIPAL (clima por ubicación de cada planta) ────────────────
  // Cada planta guarda su latitud/longitud; se agrupan por ubicación
  // (redondeada a 2 decimales) para hacer un solo callout por zona.
  // Las plantas sin coordenadas se omiten: sin ubicación no hay clima
  // de su región y avisar con el clima de otro lugar sería un error.
  public static Integer checkWeather() {
    List<Plant__c> plants = getPlantsQuery();
    if (plants.isEmpty()) {
      return 0;
    }

    Map<String, List<Plant__c>> plantsByLocation = new Map<String, List<Plant__c>>();
    for (Plant__c plant : plants) {
      if (plant.Latitude__c == null || plant.Longitude__c == null) {
        System.debug(
          '⚠️ Planta sin coordenadas, se omite alerta de temperatura: ' +
            plant.Id
        );
        continue;
      }
      String key =
        String.valueOf(plant.Latitude__c.setScale(2)) +
        ',' +
        String.valueOf(plant.Longitude__c.setScale(2));
      if (!plantsByLocation.containsKey(key)) {
        plantsByLocation.put(key, new List<Plant__c>());
      }
      plantsByLocation.get(key).add(plant);
    }

    // 1. PRIMERO obtener el clima de cada ubicación (sin Savepoint)
    Map<String, ForecastService.ForecastResponse> forecastByLocation = new Map<String, ForecastService.ForecastResponse>();
    for (String key : plantsByLocation.keySet()) {
      Plant__c sample = plantsByLocation.get(key)[0];
      try {
        ForecastService.ForecastResponse forecast = ForecastService.getForecast(
          sample.Latitude__c,
          sample.Longitude__c
        );
        if (ForecastService.hasTemperatureData(forecast)) {
          forecastByLocation.put(key, forecast);
        }
      } catch (Exception e) {
        System.debug(
          '❌ Error al obtener el clima para ' + key + ': ' + e.getMessage()
        );
      }
    }

    // 2. AHORA crear el Savepoint (ya pasaron los callouts)
    Savepoint sp = Database.setSavepoint();
    try {
      Integer alertsSent = 0;
      for (String key : forecastByLocation.keySet()) {
        ForecastService.ForecastResponse forecast = forecastByLocation.get(
          key
        );
        Decimal maxTemp = Decimal.valueOf(
          forecast.daily.temperature_2m_max[0]
        );
        Decimal minTemp = Decimal.valueOf(
          forecast.daily.temperature_2m_min[0]
        );
        for (Plant__c plant : plantsByLocation.get(key)) {
          alertsSent += processPlant(plant, maxTemp, minTemp);
        }
      }
      return alertsSent;
    } catch (Exception e) {
      Database.rollback(sp);
      System.debug('❌ Error al procesar plantas: ' + e.getMessage());
      return 0;
    }
  }
  // ─── CONSULTA de plantas con especie y ubicación ───────────────────────────
  private static List<Plant__c> getPlantsQuery() {
    // Validar permisos de acceso a Plant__c y a campos relacionados
    if (!Schema.sObjectType.Plant__c.isAccessible()) {
      return new List<Plant__c>();
    }
    if (
      !Schema.sObjectType.Plant__c.fields.Id.isAccessible() ||
      !Schema.sObjectType.Plant__c.fields.Name.isAccessible() ||
      !Schema.sObjectType.Plant__c.fields.OwnerId.isAccessible() ||
      !Schema.sObjectType.Species__c.fields.Name.isAccessible() ||
      !Schema.sObjectType.Species__c.fields.Ideal_Max_Temperature__c.isAccessible() ||
      !Schema.sObjectType.Species__c.fields.Ideal_Min_Temperature__c.isAccessible()
    ) {
      return new List<Plant__c>();
    }

    // La query trae las plantas con especie; el filtro por temperatura
    // se hace en processPlant con el clima de la ubicación de cada planta.
    return [
      SELECT
        Id,
        Name,
        OwnerId,
        Latitude__c,
        Longitude__c,
        Species__r.Name,
        Species__r.Ideal_Max_Temperature__c,
        Species__r.Ideal_Min_Temperature__c
      FROM Plant__c
      WHERE Species__c != NULL
    ];
  }

  // ─── PROCESAR UNA PLANTA INDIVIDUAL ──────────────────────────────────────────
  private static Integer processPlant(
    Plant__c plant,
    Decimal maxTemp,
    Decimal minTemp
  ) {
    Integer alertsSent = 0;
    Boolean isHot = false;
    Boolean isCold = false;

    if (
      plant.Species__r.Ideal_Max_Temperature__c != null &&
      plant.Species__r.Ideal_Max_Temperature__c < maxTemp
    ) {
      isHot = true;
      sendNotification(
        plant,
        'Hace demasiado calor para tu planta',
        'Hoy se esperan ' +
          maxTemp +
          ' grados. Tu ' +
          plant.Species__r.Name +
          ' soporta maximo ' +
          plant.Species__r.Ideal_Max_Temperature__c +
          '.'
      );
      alertsSent++;
    }

    if (
      plant.Species__r.Ideal_Min_Temperature__c != null &&
      plant.Species__r.Ideal_Min_Temperature__c > minTemp
    ) {
      isCold = true;
      sendNotification(
        plant,
        'Hace demasiado frio para tu planta',
        'Hoy se esperan ' +
          minTemp +
          ' grados. Tu ' +
          plant.Species__r.Name +
          ' necesita al menos ' +
          plant.Species__r.Ideal_Min_Temperature__c +
          '.'
      );
      alertsSent++;
    }

    if (!skipNotifications && (isHot || isCold)) {
      String alertType = isHot && isCold ? 'Both' : (isHot ? 'Hot' : 'Cold');
      publishPlatformEvent(plant.Id, alertType);
    }

    return alertsSent;
  }

  // ─── ENVIAR NOTIFICACIÓN ──────────────────────────────────────────────────────
  private static void sendNotification(
    Plant__c plant,
    String title,
    String body
  ) {
    if (skipNotifications) {
      return;
    }

    Id notificationTypeId = getNotificationTypeId();
    if (notificationTypeId == null) {
      return;
    }

    Messaging.CustomNotification notification = new Messaging.CustomNotification();
    notification.setTitle(title);
    notification.setBody(body);
    notification.setNotificationTypeId(notificationTypeId);
    notification.setTargetId(plant.Id);
    notification.send(new Set<String>{ String.valueOf(plant.OwnerId) });
  }

  // ─── OBTENER ID DEL TIPO DE NOTIFICACIÓN ────────────────────────────────────
  private static Id getNotificationTypeId() {
    if (!Schema.sObjectType.CustomNotificationType.isAccessible()) {
      return null;
    }
    if (!CustomNotificationType.Id.getDescribe().isAccessible()) {
      return null;
    }

    List<CustomNotificationType> types = [
      SELECT Id
      FROM CustomNotificationType
      WHERE DeveloperName = :NOTIFICATION_TYPE_DEVELOPER_NAME
      LIMIT 1
    ];
    if (types.isEmpty()) {
      return null;
    }
    return types[0].Id;
  }

  // ─── PUBLICAR PLATFORM EVENT ──────────────────────────────────────────────────
  private static void publishPlatformEvent(Id plantId, String alertType) {
    if (skipNotifications) {
      return;
    }

    if (!Schema.sObjectType.Plant_With_Problems__e.isCreateable()) {
      System.debug(
        '⚠️ El usuario no tiene permisos para publicar Platform Events'
      );
      return;
    }

    Plant_With_Problems__e event = new Plant_With_Problems__e(
      Plant_Id__c = plantId,
      Alert_Type__c = alertType
    );

    List<Database.SaveResult> results = EventBus.publish(
      new List<Plant_With_Problems__e>{ event }
    );

    for (Database.SaveResult sr : results) {
      if (sr.isSuccess()) {
        System.debug(
          '✅ PLATFORM EVENT PUBLICADO con ID: ' +
            sr.getId() +
            ' para planta: ' +
            plantId
        );
      } else {
        System.debug('❌ Error al publicar evento: ' + sr.getErrors());
      }
    }
  }
}
