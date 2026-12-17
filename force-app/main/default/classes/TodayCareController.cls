/**
 * Dashboard "¿Qué hago hoy?" (Fase 2 UX).
 * Responde en una sola llamada qué debe hacer hoy el usuario con sus
 * plantas: regar (respetando lluvia probable en la ubicación de cada
 * planta), fertilizar, alertas de temperatura y aviso de lluvia de
 * mañana. También expone las acciones de un toque "Ya regué" y
 * "Ya fertilicé", que recalculan la próxima fecha con FrequencyService.
 */
public with sharing class TodayCareController {
  /** Probabilidad de lluvia (%) a partir de la cual no se pide regar. */
  public static final Decimal RAIN_PROBABILITY_THRESHOLD = 60;

  public class PlantTask {
    @AuraEnabled
    public Id plantId { get; set; }
    @AuraEnabled
    public String plantName { get; set; }
    @AuraEnabled
    public String speciesName { get; set; }
    @AuraEnabled
    public Date dueDate { get; set; }
    @AuraEnabled
    public String note { get; set; }
    @AuraEnabled
    public Decimal rainProbability { get; set; }
  }

  public class TodayCareData {
    @AuraEnabled
    public List<PlantTask> toWater { get; set; }
    @AuraEnabled
    public List<PlantTask> skippedDueToRain { get; set; }
    @AuraEnabled
    public List<PlantTask> toFertilize { get; set; }
    @AuraEnabled
    public List<PlantTask> temperatureAlerts { get; set; }
    @AuraEnabled
    public String rainTomorrowMessage { get; set; }
    @AuraEnabled
    public Boolean allDone { get; set; }

    public TodayCareData() {
      toWater = new List<PlantTask>();
      skippedDueToRain = new List<PlantTask>();
      toFertilize = new List<PlantTask>();
      temperatureAlerts = new List<PlantTask>();
      allDone = false;
    }
  }

  @AuraEnabled
  public static TodayCareData getTodayCare() {
    if (!Schema.sObjectType.Plant__c.isAccessible()) {
      throw new AuraHandledException(
        'No tienes permisos para leer registros de Plant__c'
      );
    }
    Date today = Date.today();
    List<Plant__c> plants = [
      SELECT
        Id,
        Name,
        Plant_Name__c,
        Next_Water__c,
        Next_Fertilization__c,
        Latitude__c,
        Longitude__c,
        Species__r.Name,
        Species__r.Ideal_Min_Temperature__c,
        Species__r.Ideal_Max_Temperature__c
      FROM Plant__c
      WHERE OwnerId = :UserInfo.getUserId()
      ORDER BY Next_Water__c ASC NULLS LAST
    ];

    // Un callout por ubicación (coordenadas redondeadas a 2 decimales,
    // ~1 km), igual que WeatherAlertService en la Fase 1.
    Map<String, ForecastService.ForecastResponse> forecastByLocation = new Map<String, ForecastService.ForecastResponse>();
    for (Plant__c plant : plants) {
      String key = locationKey(plant);
      if (key == null || forecastByLocation.containsKey(key)) {
        continue;
      }
      try {
        forecastByLocation.put(
          key,
          ForecastService.getForecast(plant.Latitude__c, plant.Longitude__c)
        );
      } catch (Exception e) {
        // Sin clima no bloqueamos el dashboard: la planta se muestra
        // con una nota de que no se pudo revisar la lluvia.
        forecastByLocation.put(key, null);
      }
    }

    TodayCareData data = new TodayCareData();
    Decimal maxRainTomorrow;

    for (Plant__c plant : plants) {
      ForecastService.ForecastResponse forecast = forecastByLocation.get(
        locationKey(plant)
      );
      Decimal rainToday = ForecastService.getRainProbabilityToday(forecast);
      Decimal rainTomorrow = ForecastService.getRainProbabilityTomorrow(
        forecast
      );
      if (
        rainTomorrow != null &&
        (maxRainTomorrow == null || rainTomorrow > maxRainTomorrow)
      ) {
        maxRainTomorrow = rainTomorrow;
      }

      if (plant.Next_Water__c != null && plant.Next_Water__c <= today) {
        PlantTask task = buildTask(plant, plant.Next_Water__c);
        task.rainProbability = rainToday;
        if (rainToday != null && rainToday >= RAIN_PROBABILITY_THRESHOLD) {
          task.note =
            'Hoy hay ' +
            rainToday.setScale(0) +
            '% de probabilidad de lluvia en su ubicación: mejor espera.';
          data.skippedDueToRain.add(task);
        } else {
          if (plant.Latitude__c == null || plant.Longitude__c == null) {
            task.note = 'Sin ubicación registrada: no se pudo revisar si va a llover.';
          } else if (forecast == null) {
            task.note = 'No se pudo consultar el clima de su ubicación.';
          }
          data.toWater.add(task);
        }
      }

      if (
        plant.Next_Fertilization__c != null &&
        plant.Next_Fertilization__c <= today
      ) {
        data.toFertilize.add(buildTask(plant, plant.Next_Fertilization__c));
      }

      PlantTask tempAlert = buildTemperatureAlert(plant, forecast);
      if (tempAlert != null) {
        data.temperatureAlerts.add(tempAlert);
      }
    }

    if (
      maxRainTomorrow != null &&
      maxRainTomorrow >= RAIN_PROBABILITY_THRESHOLD
    ) {
      data.rainTomorrowMessage =
        'Mañana hay ' +
        maxRainTomorrow.setScale(0) +
        '% de probabilidad de lluvia: si puedes, deja el riego para que lo haga el cielo.';
    }

    data.allDone =
      data.toWater.isEmpty() &&
      data.toFertilize.isEmpty() &&
      data.temperatureAlerts.isEmpty();
    return data;
  }

  /** "Ya regué": marca hoy y recalcula el próximo riego según la especie. */
  @AuraEnabled
  public static Date markWatered(Id plantId) {
    Plant__c plant = getPlantForUpdate(plantId);
    Date today = Date.today();
    plant.Last_Watered__c = today;
    plant.Next_Water__c = today.addDays(
      FrequencyService.getWateringDays(plant.Species__r)
    );
    update plant;
    return plant.Next_Water__c;
  }

  /** "Ya fertilicé": marca hoy y recalcula la próxima fertilización. */
  @AuraEnabled
  public static Date markFertilized(Id plantId) {
    Plant__c plant = getPlantForUpdate(plantId);
    Date today = Date.today();
    plant.Last_Fertilization__c = today;
    plant.Next_Fertilization__c = today.addDays(
      FrequencyService.getFertilizationDays(plant.Species__r)
    );
    update plant;
    return plant.Next_Fertilization__c;
  }

  private static Plant__c getPlantForUpdate(Id plantId) {
    if (!Schema.sObjectType.Plant__c.isUpdateable()) {
      throw new AuraHandledException(
        'No tienes permisos para editar registros de Plant__c'
      );
    }
    List<Plant__c> plants = [
      SELECT
        Id,
        Last_Watered__c,
        Next_Water__c,
        Last_Fertilization__c,
        Next_Fertilization__c,
        Species__r.Whatering__c,
        Species__r.Fertilization__c
      FROM Plant__c
      WHERE Id = :plantId
      LIMIT 1
    ];
    if (plants.isEmpty()) {
      throw new AuraHandledException('No se encontró la planta.');
    }
    return plants[0];
  }

  private static PlantTask buildTask(Plant__c plant, Date dueDate) {
    PlantTask task = new PlantTask();
    task.plantId = plant.Id;
    task.plantName = String.isNotBlank(plant.Plant_Name__c)
      ? plant.Plant_Name__c
      : plant.Name;
    task.speciesName = plant.Species__r != null
      ? plant.Species__r.Name
      : null;
    task.dueDate = dueDate;
    return task;
  }

  private static PlantTask buildTemperatureAlert(
    Plant__c plant,
    ForecastService.ForecastResponse forecast
  ) {
    if (
      plant.Species__r == null ||
      !ForecastService.hasTemperatureData(forecast)
    ) {
      return null;
    }
    Decimal minToday = Decimal.valueOf(
      forecast.daily.temperature_2m_min[0]
    );
    Decimal maxToday = Decimal.valueOf(
      forecast.daily.temperature_2m_max[0]
    );
    Decimal idealMin = plant.Species__r.Ideal_Min_Temperature__c;
    Decimal idealMax = plant.Species__r.Ideal_Max_Temperature__c;

    String note;
    if (idealMin != null && minToday < idealMin) {
      note =
        'Frío hoy: mínima de ' +
        minToday.setScale(0) +
        '°C, por debajo de su ideal de ' +
        idealMin.setScale(0) +
        '°C. Considera meterla o protegerla.';
    } else if (idealMax != null && maxToday > idealMax) {
      note =
        'Calor hoy: máxima de ' +
        maxToday.setScale(0) +
        '°C, por encima de su ideal de ' +
        idealMax.setScale(0) +
        '°C. Considera sombra y revisar la humedad.';
    }
    if (note == null) {
      return null;
    }
    PlantTask task = buildTask(plant, Date.today());
    task.note = note;
    return task;
  }

  private static String locationKey(Plant__c plant) {
    if (plant.Latitude__c == null || plant.Longitude__c == null) {
      return null;
    }
    return String.valueOf(plant.Latitude__c.setScale(2)) +
      ',' +
      String.valueOf(plant.Longitude__c.setScale(2));
  }
}
