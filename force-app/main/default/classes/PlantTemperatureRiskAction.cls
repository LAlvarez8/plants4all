/**
 * Acción invocable para Flow / Agentforce:
 * riesgo de temperatura de una planta según el clima de su ubicación
 * registrada y el rango ideal de su especie.
 */
public with sharing class PlantTemperatureRiskAction {
  public class Request {
    @InvocableVariable(label='Plant Id' required=true)
    public Id plantId;
  }

  public class Result {
    @InvocableVariable(label='Summary')
    public String summary;

    @InvocableVariable(
      label='Risk Level'
      description='Hot, Cold, Both, None o Unknown'
    )
    public String riskLevel;

    @InvocableVariable(label='Max Temperature Today')
    public Decimal maxTemperature;

    @InvocableVariable(label='Min Temperature Today')
    public Decimal minTemperature;

    @InvocableVariable(label='Rain Probability Today')
    public Decimal rainProbability;
  }

  @InvocableMethod(
    label='Riesgo de temperatura de la planta'
    description='Compara el pronóstico de hoy en la ubicación de la planta contra el rango ideal de su especie'
  )
  public static List<Result> getTemperatureRisk(List<Request> requests) {
    List<Result> results = new List<Result>();
    if (requests == null) {
      return results;
    }
    for (Request request : requests) {
      results.add(processRequest(request));
    }
    return results;
  }

  private static Result processRequest(Request request) {
    Result result = new Result();
    result.riskLevel = 'Unknown';

    if (request == null || request.plantId == null) {
      result.summary = 'Falta el Id de la planta.';
      return result;
    }

    List<Plant__c> plants = [
      SELECT
        Id,
        Name,
        Plant_Name__c,
        Latitude__c,
        Longitude__c,
        Species__r.Name,
        Species__r.Ideal_Min_Temperature__c,
        Species__r.Ideal_Max_Temperature__c
      FROM Plant__c
      WHERE Id = :request.plantId
      LIMIT 1
    ];
    if (plants.isEmpty()) {
      result.summary = 'No se encontró la planta.';
      return result;
    }
    Plant__c plant = plants[0];
    String plantLabel = String.isNotBlank(plant.Plant_Name__c)
      ? plant.Plant_Name__c
      : plant.Name;

    if (plant.Latitude__c == null || plant.Longitude__c == null) {
      result.summary =
        'Registra la latitud y longitud de ' +
        plantLabel +
        ' para consultar el clima de su región.';
      return result;
    }

    ForecastService.ForecastResponse forecast;
    try {
      forecast = ForecastService.getForecast(
        plant.Latitude__c,
        plant.Longitude__c
      );
    } catch (Exception e) {
      result.summary =
        'No se pudo obtener el clima de la ubicación de ' +
        plantLabel +
        ': ' +
        e.getMessage();
      return result;
    }

    if (!ForecastService.hasTemperatureData(forecast)) {
      result.summary = 'No se pudo obtener la temperatura de hoy.';
      return result;
    }

    result.maxTemperature = Decimal.valueOf(
      forecast.daily.temperature_2m_max[0]
    );
    result.minTemperature = Decimal.valueOf(
      forecast.daily.temperature_2m_min[0]
    );
    result.rainProbability = ForecastService.getRainProbabilityToday(forecast);

    Decimal idealMax = plant.Species__r != null
      ? plant.Species__r.Ideal_Max_Temperature__c
      : null;
    Decimal idealMin = plant.Species__r != null
      ? plant.Species__r.Ideal_Min_Temperature__c
      : null;

    Boolean isHot = idealMax != null && result.maxTemperature > idealMax;
    Boolean isCold = idealMin != null && result.minTemperature < idealMin;

    if (isHot && isCold) {
      result.riskLevel = 'Both';
      result.summary =
        '⚠️ ' +
        plantLabel +
        ': hoy habrá de ' +
        result.minTemperature.setScale(0) +
        '° a ' +
        result.maxTemperature.setScale(0) +
        '° en su ubicación, fuera de su rango ideal (' +
        idealMin +
        '° a ' +
        idealMax +
        '°). Protégela del frío y del calor.';
    } else if (isHot) {
      result.riskLevel = 'Hot';
      result.summary =
        '⚠️ ' +
        plantLabel +
        ': hoy se esperan ' +
        result.maxTemperature.setScale(0) +
        '° en su ubicación y su máximo ideal es ' +
        idealMax +
        '°. Muévela a la sombra y revisa su riego.';
    } else if (isCold) {
      result.riskLevel = 'Cold';
      result.summary =
        '⚠️ ' +
        plantLabel +
        ': hoy se esperan ' +
        result.minTemperature.setScale(0) +
        '° en su ubicación y su mínimo ideal es ' +
        idealMin +
        '°. Protégela del frío.';
    } else {
      result.riskLevel = 'None';
      result.summary =
        '🌤️ ' +
        plantLabel +
        ': hoy habrá de ' +
        result.minTemperature.setScale(0) +
        '° a ' +
        result.maxTemperature.setScale(0) +
        '° en su ubicación, dentro de su rango ideal.';
    }
    return result;
  }
}
