/**
 * Guarda la ubicación GPS de una planta (Fase 2 UX: ubicación automática).
 * El LWC plantLocation obtiene las coordenadas del dispositivo y este
 * controller las persiste en Plant__c.Latitude__c / Longitude__c,
 * que son las que usa ForecastService para el clima por planta.
 */
public with sharing class PlantLocationController {
  public class PlantLocation {
    @AuraEnabled
    public Decimal latitude { get; set; }
    @AuraEnabled
    public Decimal longitude { get; set; }
  }

  @AuraEnabled(cacheable=true)
  public static PlantLocation getPlantLocation(Id plantId) {
    if (!Schema.sObjectType.Plant__c.isAccessible()) {
      throw new AuraHandledException(
        'No tienes permisos para leer registros de Plant__c'
      );
    }
    List<Plant__c> plants = [
      SELECT Id, Latitude__c, Longitude__c
      FROM Plant__c
      WHERE Id = :plantId
      LIMIT 1
    ];
    PlantLocation result = new PlantLocation();
    if (!plants.isEmpty()) {
      result.latitude = plants[0].Latitude__c;
      result.longitude = plants[0].Longitude__c;
    }
    return result;
  }

  @AuraEnabled
  public static PlantLocation savePlantLocation(
    Id plantId,
    Decimal latitude,
    Decimal longitude
  ) {
    if (plantId == null) {
      throw new AuraHandledException('Falta la planta a ubicar.');
    }
    if (latitude == null || latitude < -90 || latitude > 90) {
      throw new AuraHandledException('Latitud fuera de rango: ' + latitude);
    }
    if (longitude == null || longitude < -180 || longitude > 180) {
      throw new AuraHandledException('Longitud fuera de rango: ' + longitude);
    }
    if (!Schema.sObjectType.Plant__c.isUpdateable()) {
      throw new AuraHandledException(
        'No tienes permisos para editar registros de Plant__c'
      );
    }
    if (
      !Schema.sObjectType.Plant__c.fields.Latitude__c.isUpdateable() ||
      !Schema.sObjectType.Plant__c.fields.Longitude__c.isUpdateable()
    ) {
      throw new AuraHandledException(
        'No tienes permisos para editar la ubicación de la planta'
      );
    }

    Plant__c plant = new Plant__c(
      Id = plantId,
      Latitude__c = latitude,
      Longitude__c = longitude
    );
    update plant;

    PlantLocation result = new PlantLocation();
    result.latitude = latitude;
    result.longitude = longitude;
    return result;
  }
}
