/**
 * Acción invocable para Flow / Agentforce:
 * sugerencias de cuidado de una planta a partir de los datos de su
 * especie (riego, fertilización, luz, pulverización, notas) y,
 * si la planta tiene coordenadas, del clima de hoy en su ubicación.
 */
public with sharing class SpeciesCareSuggestionsAction {
  public class Request {
    @InvocableVariable(
      label='Plant Id'
      description='Planta sobre la que se piden sugerencias. Tiene prioridad sobre Species Id.'
    )
    public Id plantId;

    @InvocableVariable(label='Species Id')
    public Id speciesId;
  }

  public class Result {
    @InvocableVariable(label='Summary')
    public String summary;
  }

  @InvocableMethod(
    label='Sugerencias de cuidado de la planta'
    description='Devuelve sugerencias de riego, fertilización, luz y clima según la especie y la ubicación de la planta'
  )
  public static List<Result> getCareSuggestions(List<Request> requests) {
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
    if (request == null || (request.plantId == null && request.speciesId == null)) {
      result.summary = 'Falta el Id de la planta o de la especie.';
      return result;
    }

    Plant__c plant;
    Species__c species;

    if (request.plantId != null) {
      List<Plant__c> plants = [
        SELECT
          Id,
          Name,
          Plant_Name__c,
          Last_Watered__c,
          Next_Water__c,
          Last_Fertilization__c,
          Next_Fertilization__c,
          Latitude__c,
          Longitude__c,
          Species__c,
          Species__r.Name,
          Species__r.Whatering__c,
          Species__r.Fertilization__c,
          Species__r.Light__c,
          Species__r.Pulverization__c,
          Species__r.Care_Notes__c,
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
      plant = plants[0];
      species = plant.Species__r;
    } else {
      List<Species__c> speciesList = [
        SELECT
          Id,
          Name,
          Whatering__c,
          Fertilization__c,
          Light__c,
          Pulverization__c,
          Care_Notes__c,
          Ideal_Min_Temperature__c,
          Ideal_Max_Temperature__c
        FROM Species__c
        WHERE Id = :request.speciesId
        LIMIT 1
      ];
      if (speciesList.isEmpty()) {
        result.summary = 'No se encontró la especie.';
        return result;
      }
      species = speciesList[0];
    }

    if (species == null) {
      result.summary = 'La planta no tiene especie registrada.';
      return result;
    }

    List<String> lines = new List<String>();
    String title = plant != null &&
      String.isNotBlank(plant.Plant_Name__c)
      ? plant.Plant_Name__c + ' (' + species.Name + ')'
      : species.Name;
    lines.add('🌿 Cuidados para ' + title + ':');

    if (String.isNotBlank(species.Whatering__c)) {
      lines.add('💧 Riego recomendado: ' + species.Whatering__c + '.');
    }
    if (plant != null && plant.Next_Water__c != null) {
      lines.add(
        plant.Next_Water__c <= Date.today()
          ? '💧 Su próximo riego es hoy o ya venció (' +
            String.valueOf(plant.Next_Water__c) +
            ').'
          : '💧 Su próximo riego es el ' +
            String.valueOf(plant.Next_Water__c) +
            '.'
      );
    }
    if (String.isNotBlank(species.Fertilization__c)) {
      lines.add(
        '🌱 Fertilización recomendada: ' + species.Fertilization__c + '.'
      );
    }
    if (plant != null && plant.Next_Fertilization__c != null) {
      lines.add(
        '🌱 Próxima fertilización: ' +
          String.valueOf(plant.Next_Fertilization__c) +
          '.'
      );
    }
    if (String.isNotBlank(species.Light__c)) {
      lines.add('☀️ Luz: ' + species.Light__c + '.');
    }
    if (species.Pulverization__c == true) {
      lines.add('💦 Agradece pulverización de agua en las hojas.');
    }
    if (
      species.Ideal_Min_Temperature__c != null ||
      species.Ideal_Max_Temperature__c != null
    ) {
      lines.add(
        '🌡️ Temperatura ideal: de ' +
          species.Ideal_Min_Temperature__c +
          '° a ' +
          species.Ideal_Max_Temperature__c +
          '°.'
      );
    }
    if (String.isNotBlank(species.Care_Notes__c)) {
      lines.add('📝 Notas de cuidado: ' + species.Care_Notes__c);
    }

    if (
      plant != null && plant.Latitude__c != null && plant.Longitude__c != null
    ) {
      try {
        ForecastService.ForecastResponse forecast = ForecastService.getForecast(
          plant.Latitude__c,
          plant.Longitude__c
        );
        Decimal rainProbability = ForecastService.getRainProbabilityToday(
          forecast
        );
        if (rainProbability != null) {
          lines.add(
            rainProbability >= PlantsNeedingWaterAction.RAIN_PROBABILITY_THRESHOLD
              ? '🌧️ Hoy hay ' +
                rainProbability.setScale(0) +
                '% de probabilidad de lluvia en su ubicación: puedes esperar para regar.'
              : '🌤️ Probabilidad de lluvia hoy en su ubicación: ' +
                rainProbability.setScale(0) +
                '%.'
          );
        }
      } catch (Exception e) {
        System.debug(
          '⚠️ No se pudo obtener el clima para sugerencias: ' +
            e.getMessage()
        );
      }
    } else if (plant != null) {
      lines.add(
        '📍 Registra su latitud y longitud para sugerencias según el clima de su región.'
      );
    }

    result.summary = String.join(lines, '\n');
    return result;
  }
}
