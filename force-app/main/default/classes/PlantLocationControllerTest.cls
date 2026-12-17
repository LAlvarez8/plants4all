@isTest
private class PlantLocationControllerTest {
  @isTest
  static void saveAndReadLocation() {
    Plant__c plant = new Plant__c(Plant_Name__c = 'Ficus');
    insert plant;

    Test.startTest();
    PlantLocationController.PlantLocation saved = PlantLocationController.savePlantLocation(
      plant.Id,
      19.4326,
      -99.1332
    );
    PlantLocationController.PlantLocation read = PlantLocationController.getPlantLocation(
      plant.Id
    );
    Test.stopTest();

    System.assertEquals(19.4326, saved.latitude);
    System.assertEquals(-99.1332, read.longitude);
  }

  @isTest
  static void rejectsOutOfRangeCoordinates() {
    Plant__c plant = new Plant__c(Plant_Name__c = 'Ficus');
    insert plant;
    Boolean thrown = false;
    try {
      PlantLocationController.savePlantLocation(plant.Id, 999, 0);
    } catch (AuraHandledException e) {
      thrown = true;
    }
    System.assert(thrown, 'Latitud 999 debe rechazarse');
  }
}
