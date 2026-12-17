/**
 * Acción invocable para Flow / Agentforce:
 * plantas del dueño que necesitan riego hoy, considerando la
 * probabilidad de lluvia en la ubicación registrada de cada planta.
 * Si la probabilidad de lluvia es alta, la planta se omite de la
 * alerta porque la lluvia la riega.
 */
public with sharing class PlantsNeedingWaterAction {
  /** Umbral de probabilidad de lluvia (%) para omitir la alerta de riego. */
  public static final Decimal RAIN_PROBABILITY_THRESHOLD = 60;

  private static final String NOTIFICATION_TYPE_DEVELOPER_NAME = 'Watering_Alert';

  public class Request {
    @InvocableVariable(
      label='Owner Id'
      description='Dueño de las plantas. Si va vacío se usa el usuario actual.'
    )
    public Id ownerId;

    @InvocableVariable(
      label='Send Notifications'
      description='Si es true, envía notificación en la app al dueño por cada planta que necesita riego.'
    )
    public Boolean sendNotifications;
  }

  public class Result {
    @InvocableVariable(label='Summary')
    public String summary;

    @InvocableVariable(label='Plants Needing Water')
    public Integer plantsNeedingWater;

    @InvocableVariable(label='Skipped Due To Rain')
    public Integer skippedDueToRain;

    @InvocableVariable(label='Missing Location')
    public Integer missingLocation;
  }

  @InvocableMethod(
    label='Plantas que necesitan riego hoy'
    description='Lista las plantas con riego vencido o para hoy, omitiendo las que tienen alta probabilidad de lluvia en su ubicación'
  )
  public static List<Result> getPlantsNeedingWater(List<Request> requests) {
    List<Result> results = new List<Result>();
    if (requests == null || requests.isEmpty()) {
      requests = new List<Request>{ new Request() };
    }
    for (Request request : requests) {
      results.add(processRequest(request));
    }
    return results;
  }

  private static Result processRequest(Request request) {
    Result result = new Result();
    result.plantsNeedingWater = 0;
    result.skippedDueToRain = 0;
    result.missingLocation = 0;

    Id ownerId = request != null && request.ownerId != null
      ? request.ownerId
      : UserInfo.getUserId();
    Boolean sendNotifications =
      request != null && request.sendNotifications == true;

    List<Plant__c> duePlants = [
      SELECT
        Id,
        Name,
        Plant_Name__c,
        OwnerId,
        Last_Watered__c,
        Next_Water__c,
        Latitude__c,
        Longitude__c,
        Species__r.Name
      FROM Plant__c
      WHERE OwnerId = :ownerId AND Next_Water__c <= TODAY
      ORDER BY Next_Water__c ASC
    ];

    if (duePlants.isEmpty()) {
      result.summary = '🌱 Ninguna planta necesita riego hoy.';
      return result;
    }

    // Un solo callout por ubicación (redondeada a 2 decimales).
    Map<String, ForecastService.ForecastResponse> forecastByLocation = new Map<String, ForecastService.ForecastResponse>();
    for (Plant__c plant : duePlants) {
      if (plant.Latitude__c == null || plant.Longitude__c == null) {
        continue;
      }
      String key = locationKey(plant);
      if (forecastByLocation.containsKey(key)) {
        continue;
      }
      try {
        forecastByLocation.put(
          key,
          ForecastService.getForecast(plant.Latitude__c, plant.Longitude__c)
        );
      } catch (Exception e) {
        System.debug(
          '❌ Error al obtener el clima para ' + key + ': ' + e.getMessage()
        );
        forecastByLocation.put(key, null);
      }
    }

    List<String> lines = new List<String>();
    for (Plant__c plant : duePlants) {
      String plantLabel = String.isNotBlank(plant.Plant_Name__c)
        ? plant.Plant_Name__c
        : plant.Name;
      String speciesName = plant.Species__r != null
        ? plant.Species__r.Name
        : 'sin especie';

      if (plant.Latitude__c == null || plant.Longitude__c == null) {
        result.missingLocation++;
        result.plantsNeedingWater++;
        lines.add(
          '💧 ' +
            plantLabel +
            ' (' +
            speciesName +
            '): toca riego. Sin coordenadas registradas, no se pudo revisar si va a llover.'
        );
        if (sendNotifications) {
          sendWateringNotification(plant, plantLabel);
        }
        continue;
      }

      Decimal rainProbability = ForecastService.getRainProbabilityToday(
        forecastByLocation.get(locationKey(plant))
      );

      if (
        rainProbability != null &&
        rainProbability >= RAIN_PROBABILITY_THRESHOLD
      ) {
        result.skippedDueToRain++;
        lines.add(
          '🌧️ ' +
            plantLabel +
            ' (' +
            speciesName +
            '): probabilidad de lluvia de ' +
            rainProbability.setScale(0) +
            '% hoy en su ubicación, se omite el riego.'
        );
        continue;
      }

      result.plantsNeedingWater++;
      String rainText = rainProbability == null
        ? 'sin dato de lluvia'
        : 'probabilidad de lluvia ' + rainProbability.setScale(0) + '%';
      lines.add(
        '💧 ' +
          plantLabel +
          ' (' +
          speciesName +
          '): toca riego hoy (' +
          rainText +
          ').'
      );
      if (sendNotifications) {
        sendWateringNotification(plant, plantLabel);
      }
    }

    result.summary = String.join(lines, '\n');
    return result;
  }

  private static String locationKey(Plant__c plant) {
    return String.valueOf(plant.Latitude__c.setScale(2)) +
      ',' +
      String.valueOf(plant.Longitude__c.setScale(2));
  }

  private static void sendWateringNotification(
    Plant__c plant,
    String plantLabel
  ) {
    try {
      List<CustomNotificationType> types = [
        SELECT Id
        FROM CustomNotificationType
        WHERE DeveloperName = :NOTIFICATION_TYPE_DEVELOPER_NAME
        LIMIT 1
      ];
      if (types.isEmpty()) {
        return;
      }
      Messaging.CustomNotification notification = new Messaging.CustomNotification();
      notification.setTitle('Tu planta necesita riego');
      notification.setBody(
        'Hoy toca regar tu planta ' + plantLabel + '.'
      );
      notification.setNotificationTypeId(types[0].Id);
      notification.setTargetId(plant.Id);
      notification.send(new Set<String>{ String.valueOf(plant.OwnerId) });
    } catch (Exception e) {
      System.debug(
        '⚠️ No se pudo enviar la notificación de riego: ' + e.getMessage()
      );
    }
  }
}
