public with sharing class SpeciesTemperatureInvocableAction {
  @InvocableMethod(
    label='Species Temperature Warning'
    description='Consulta la temperatura de la ubicación de una planta de la especie y devuelve un mensaje'
  )
  public static List<String> getTemperatureWarning(List<Id> speciesIds) {
    List<String> messages = new List<String>();

    if (speciesIds == null || speciesIds.isEmpty()) {
      return messages;
    }

    Id speciesId = speciesIds[0];

    try {
      Species__c species = [
        SELECT Id, Name, Ideal_Min_Temperature__c, Ideal_Max_Temperature__c
        FROM Species__c
        WHERE Id = :speciesId
        WITH SECURITY_ENFORCED
      ];

      // La especie por sí sola no tiene ubicación: se usa la de una
      // planta registrada de esa especie que tenga coordenadas.
      List<Plant__c> plants = [
        SELECT Id, Latitude__c, Longitude__c
        FROM Plant__c
        WHERE
          Species__c = :speciesId
          AND Latitude__c != NULL
          AND Longitude__c != NULL
        LIMIT 1
      ];
      if (plants.isEmpty()) {
        messages.add(
          'Registra la latitud y longitud de tu planta para consultar el clima de su región.'
        );
        return messages;
      }

      ForecastService.ForecastResponse forecast = ForecastService.getForecast(
        plants[0].Latitude__c,
        plants[0].Longitude__c
      );

      if (!ForecastService.hasTemperatureData(forecast)) {
        messages.add('No se pudo obtener la temperatura actual.');
        return messages;
      }

      Integer maxTemp = forecast.daily.temperature_2m_max[0].intValue();
      Integer minTemp = forecast.daily.temperature_2m_min[0].intValue();

      String message;
      if (
        species.Ideal_Min_Temperature__c != null &&
        minTemp < species.Ideal_Min_Temperature__c
      ) {
        message = '⚠️ Cuidado: hace más frío del que tu especie tolera.';
      } else if (
        species.Ideal_Max_Temperature__c != null &&
        maxTemp > species.Ideal_Max_Temperature__c
      ) {
        message = '⚠️ Cuidado: hace más calor del que tu especie tolera.';
      } else {
        message = '🌤️ Temperatura óptima para tu nueva especie.';
      }

      messages.add(message);
    } catch (System.QueryException e) {
      messages.add('No tienes permiso para acceder a la especie.');
    } catch (Exception e) {
      messages.add(
        'No se pudo obtener la temperatura actual: ' + e.getMessage()
      );
    }

    return messages;
  }
}
