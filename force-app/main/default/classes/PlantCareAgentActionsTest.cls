@IsTest
private class PlantCareAgentActionsTest {
  private class ForecastMock implements HttpCalloutMock {
    private Decimal maxTemp;
    private Decimal minTemp;
    private Decimal rainProbability;

    public ForecastMock(Decimal maxTemp, Decimal minTemp, Decimal rain) {
      this.maxTemp = maxTemp;
      this.minTemp = minTemp;
      this.rainProbability = rain;
    }

    public HttpResponse respond(HttpRequest request) {
      HttpResponse response = new HttpResponse();
      response.setStatusCode(200);
      response.setBody(
        '{"daily":{"temperature_2m_max":[' +
          maxTemp +
          '],"temperature_2m_min":[' +
          minTemp +
          '],"precipitation_probability_max":[' +
          rainProbability +
          '],"precipitation_sum":[0]}}'
      );
      return response;
    }
  }

  private static Species__c createSpecies() {
    Species__c species = new Species__c(
      Name = 'Monstera de prueba',
      Ideal_Max_Temperature__c = 30,
      Ideal_Min_Temperature__c = 10,
      Location__c = 'Indoors',
      Locationes__c = 'Tropical (Amazonas, sureste asiático)',
      Whatering__c = 'Medium (2-3 veces por semana)',
      Fertilization__c = 'Medium (cada 2 semanas)',
      Light__c = 'Partial Shade',
      Pulverization__c = true,
      Care_Notes__c = 'Evitar sol directo al mediodía.'
    );
    insert species;
    return species;
  }

  private static Plant__c createPlant(
    Id speciesId,
    Boolean withCoordinates,
    Date nextWater
  ) {
    Plant__c plant = new Plant__c(
      Plant_Name__c = 'La Monstera',
      Species__c = speciesId,
      OwnerId = UserInfo.getUserId(),
      Last_Watered__c = Date.today().addDays(-3),
      Next_Water__c = nextWater,
      Latitude__c = withCoordinates ? 19.432608 : null,
      Longitude__c = withCoordinates ? -99.133209 : null
    );
    insert plant;
    return plant;
  }

  @IsTest
  static void needingWaterSkipsPlantWhenRainIsLikely() {
    Species__c species = createSpecies();
    createPlant(species.Id, true, Date.today());
    Test.setMock(HttpCalloutMock.class, new ForecastMock(25, 15, 80));

    Test.startTest();
    PlantsNeedingWaterAction.Request request = new PlantsNeedingWaterAction.Request();
    request.ownerId = UserInfo.getUserId();
    List<PlantsNeedingWaterAction.Result> results = PlantsNeedingWaterAction.getPlantsNeedingWater(
      new List<PlantsNeedingWaterAction.Request>{ request }
    );
    Test.stopTest();

    System.assertEquals(0, results[0].plantsNeedingWater);
    System.assertEquals(1, results[0].skippedDueToRain);
    System.assert(results[0].summary.contains('lluvia'));
  }

  @IsTest
  static void needingWaterIncludesPlantWhenRainIsUnlikely() {
    Species__c species = createSpecies();
    createPlant(species.Id, true, Date.today().addDays(-1));
    Test.setMock(HttpCalloutMock.class, new ForecastMock(25, 15, 10));

    Test.startTest();
    List<PlantsNeedingWaterAction.Result> results = PlantsNeedingWaterAction.getPlantsNeedingWater(
      new List<PlantsNeedingWaterAction.Request>{
        new PlantsNeedingWaterAction.Request()
      }
    );
    Test.stopTest();

    System.assertEquals(1, results[0].plantsNeedingWater);
    System.assertEquals(0, results[0].skippedDueToRain);
  }

  @IsTest
  static void needingWaterFlagsMissingCoordinates() {
    Species__c species = createSpecies();
    createPlant(species.Id, false, Date.today());

    Test.startTest();
    List<PlantsNeedingWaterAction.Result> results = PlantsNeedingWaterAction.getPlantsNeedingWater(
      new List<PlantsNeedingWaterAction.Request>{
        new PlantsNeedingWaterAction.Request()
      }
    );
    Test.stopTest();

    System.assertEquals(1, results[0].plantsNeedingWater);
    System.assertEquals(1, results[0].missingLocation);
    System.assert(results[0].summary.contains('coordenadas'));
  }

  @IsTest
  static void temperatureRiskDetectsHeat() {
    Species__c species = createSpecies();
    Plant__c plant = createPlant(species.Id, true, Date.today().addDays(2));
    Test.setMock(HttpCalloutMock.class, new ForecastMock(35, 20, 0));

    Test.startTest();
    PlantTemperatureRiskAction.Request request = new PlantTemperatureRiskAction.Request();
    request.plantId = plant.Id;
    List<PlantTemperatureRiskAction.Result> results = PlantTemperatureRiskAction.getTemperatureRisk(
      new List<PlantTemperatureRiskAction.Request>{ request }
    );
    Test.stopTest();

    System.assertEquals('Hot', results[0].riskLevel);
    System.assertEquals(35, results[0].maxTemperature);
  }

  @IsTest
  static void temperatureRiskAsksForCoordinates() {
    Species__c species = createSpecies();
    Plant__c plant = createPlant(species.Id, false, Date.today().addDays(2));

    Test.startTest();
    PlantTemperatureRiskAction.Request request = new PlantTemperatureRiskAction.Request();
    request.plantId = plant.Id;
    List<PlantTemperatureRiskAction.Result> results = PlantTemperatureRiskAction.getTemperatureRisk(
      new List<PlantTemperatureRiskAction.Request>{ request }
    );
    Test.stopTest();

    System.assertEquals('Unknown', results[0].riskLevel);
    System.assert(results[0].summary.contains('latitud'));
  }

  @IsTest
  static void careSuggestionsUseSpeciesDataAndWeather() {
    Species__c species = createSpecies();
    Plant__c plant = createPlant(species.Id, true, Date.today());
    Test.setMock(HttpCalloutMock.class, new ForecastMock(25, 15, 90));

    Test.startTest();
    SpeciesCareSuggestionsAction.Request request = new SpeciesCareSuggestionsAction.Request();
    request.plantId = plant.Id;
    List<SpeciesCareSuggestionsAction.Result> results = SpeciesCareSuggestionsAction.getCareSuggestions(
      new List<SpeciesCareSuggestionsAction.Request>{ request }
    );
    Test.stopTest();

    System.assert(results[0].summary.contains('Medium (2-3 veces por semana)'));
    System.assert(results[0].summary.contains('lluvia'));
  }

  @IsTest
  static void speciesTemperatureWarningUsesPlantLocation() {
    Species__c species = createSpecies();
    createPlant(species.Id, true, Date.today().addDays(2));
    Test.setMock(HttpCalloutMock.class, new ForecastMock(35, 20, 0));

    Test.startTest();
    List<String> messages = SpeciesTemperatureInvocableAction.getTemperatureWarning(
      new List<Id>{ species.Id }
    );
    Test.stopTest();

    System.assertEquals(1, messages.size());
    System.assert(messages[0].contains('calor'));
  }
}
