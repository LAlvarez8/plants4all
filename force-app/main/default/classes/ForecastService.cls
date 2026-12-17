public with sharing class ForecastService {
  public class ForecastResponse {
    @AuraEnabled
    public Daily daily;
  }

  public class Daily {
    @AuraEnabled
    public List<Double> temperature_2m_max; // NOPMD - nombre requerido por la API externa
    @AuraEnabled
    public List<Double> temperature_2m_min; // NOPMD - nombre requerido por la API externa
    @AuraEnabled
    public List<Double> precipitation_probability_max; // NOPMD - nombre requerido por la API externa
    @AuraEnabled
    public List<Double> precipitation_sum; // NOPMD - nombre requerido por la API externa
  }

  public class ForecastException extends Exception {
  }

  /**
   * Pronóstico de hoy para una ubicación concreta.
   * Las coordenadas vienen de cada planta (Latitude__c / Longitude__c),
   * así la app funciona para usuarios en cualquier país.
   * timezone=auto hace que Open-Meteo resuelva la zona horaria
   * a partir de las coordenadas.
   */
  @AuraEnabled(cacheable=true)
  public static ForecastResponse getForecast(
    Decimal latitude,
    Decimal longitude
  ) {
    if (latitude == null || longitude == null) {
      throw new ForecastException(
        'La planta no tiene coordenadas (Latitude__c / Longitude__c) para consultar el clima.'
      );
    }
    if (latitude < -90 || latitude > 90) {
      throw new ForecastException('Latitud fuera de rango: ' + latitude);
    }
    if (longitude < -180 || longitude > 180) {
      throw new ForecastException('Longitud fuera de rango: ' + longitude);
    }

    String endpoint =
      'callout:OpenMeteo/v1/forecast?latitude=' +
      String.valueOf(latitude) +
      '&longitude=' +
      String.valueOf(longitude) +
      '&daily=temperature_2m_max,temperature_2m_min,' +
      'precipitation_probability_max,precipitation_sum' +
      '&timezone=auto&forecast_days=2';

    HttpRequest req = new HttpRequest();
    req.setEndpoint(endpoint);
    req.setMethod('GET');
    req.setTimeout(12000);

    Http http = new Http();
    HttpResponse res = http.send(req);

    if (res.getStatusCode() != 200) {
      throw new ForecastException(
        'OpenMeteo callout failed: ' +
          res.getStatusCode() +
          ' - ' +
          res.getStatus()
      );
    }

    String body = res.getBody();
    if (String.isBlank(body)) {
      throw new ForecastException('OpenMeteo response body is empty');
    }

    ForecastResponse forecast = (ForecastResponse) JSON.deserialize(
      body,
      ForecastResponse.class
    );
    if (forecast == null || forecast.daily == null) {
      throw new ForecastException('OpenMeteo response missing daily data');
    }

    return forecast;
  }

  /**
   * Compatibilidad con llamadores anteriores.
   * Antes este método usaba coordenadas fijas de Granada, España;
   * ahora exige ubicación explícita para no dar clima de otra región.
   * Usa getForecast(latitude, longitude) con las coordenadas de la planta.
   */
  @AuraEnabled(cacheable=true)
  public static ForecastResponse getTodayTemperature() {
    throw new ForecastException(
      'getTodayTemperature() ya no usa una ubicación fija. ' +
        'Usa getForecast(latitude, longitude) con las coordenadas de la planta.'
    );
  }

  /** Probabilidad máxima de lluvia de hoy (0-100), o null si no vino en la respuesta. */
  public static Decimal getRainProbabilityToday(ForecastResponse forecast) {
    return getRainProbability(forecast, 0);
  }

  /** Probabilidad máxima de lluvia de mañana (0-100), o null si no vino. */
  public static Decimal getRainProbabilityTomorrow(
    ForecastResponse forecast
  ) {
    return getRainProbability(forecast, 1);
  }

  private static Decimal getRainProbability(
    ForecastResponse forecast,
    Integer dayIndex
  ) {
    if (
      forecast == null ||
      forecast.daily == null ||
      forecast.daily.precipitation_probability_max == null ||
      forecast.daily.precipitation_probability_max.size() <= dayIndex ||
      forecast.daily.precipitation_probability_max[dayIndex] == null
    ) {
      return null;
    }
    return Decimal.valueOf(
      forecast.daily.precipitation_probability_max[dayIndex]
    );
  }

  /** True si la respuesta trae temperaturas de hoy utilizables. */
  public static Boolean hasTemperatureData(ForecastResponse forecast) {
    return forecast != null &&
      forecast.daily != null &&
      forecast.daily.temperature_2m_max != null &&
      forecast.daily.temperature_2m_min != null &&
      !forecast.daily.temperature_2m_max.isEmpty() &&
      !forecast.daily.temperature_2m_min.isEmpty() &&
      forecast.daily.temperature_2m_max[0] != null &&
      forecast.daily.temperature_2m_min[0] != null;
  }
}
