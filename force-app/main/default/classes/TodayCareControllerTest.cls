@isTest
private class TodayCareControllerTest {
  private class ForecastMock implements HttpCalloutMock {
    private Decimal rainToday;
    private Decimal rainTomorrow;
    private Decimal maxTemp;
    private Decimal minTemp;

    ForecastMock(
      Decimal rainToday,
      Decimal rainTomorrow,
      Decimal maxTemp,
      Decimal minTemp
    ) {
      this.rainToday = rainToday;
      this.rainTomorrow = rainTomorrow;
      this.maxTemp = maxTemp;
      this.minTemp = minTemp;
    }

    public HttpResponse respond(HttpRequest req) {
      HttpResponse res = new HttpResponse();
      res.setStatusCode(200);
      res.setHeader('Content-Type', 'application/json');
      res.setBody(
        '{"daily":{' +
          '"temperature_2m_max":[' +
          maxTemp +
          ',' +
          maxTemp +
          '],' +
          '"temperature_2m_min":[' +
          minTemp +
          ',' +
          minTemp +
          '],' +
          '"precipitation_probability_max":[' +
          rainToday +
          ',' +
          rainTomorrow +
          '],' +
          '"precipitation_sum":[0,0]}}'
      );
      return res;
    }
  }

  private static Plant__c createPlant(Boolean withLocation) {
    Species__c species = new Species__c(
      Name = 'Monstera',
      Whatering__c = 'Medium (2-3 veces por semana)',
      Fertilization__c = 'Medium (cada 2 semanas)',
      Ideal_Min_Temperature__c = 15,
      Ideal_Max_Temperature__c = 30
    );
    insert species;
    Plant__c plant = new Plant__c(
      Plant_Name__c = 'La Monstera',
      Species__c = species.Id,
      Next_Water__c = Date.today(),
      Next_Fertilization__c = Date.today(),
      Latitude__c = withLocation ? 19.4326 : null,
      Longitude__c = withLocation ? -99.1332 : null
    );
    insert plant;
    return plant;
  }

  @isTest
  static void wateringDueWhenNoRain() {
    createPlant(true);
    Test.setMock(
      HttpCalloutMock.class,
      new ForecastMock(10, 20, 25, 18)
    );
    Test.startTest();
    TodayCareController.TodayCareData data = TodayCareController.getTodayCare();
    Test.stopTest();
    System.assertEquals(1, data.toWater.size(), 'Debe pedir riego hoy');
    System.assertEquals(0, data.skippedDueToRain.size());
    System.assertEquals(1, data.toFertilize.size());
    System.assertEquals(false, data.allDone);
    System.assertEquals(null, data.rainTomorrowMessage);
  }

  @isTest
  static void wateringSkippedWhenRainLikely() {
    createPlant(true);
    Test.setMock(
      HttpCalloutMock.class,
      new ForecastMock(80, 90, 25, 18)
    );
    Test.startTest();
    TodayCareController.TodayCareData data = TodayCareController.getTodayCare();
    Test.stopTest();
    System.assertEquals(0, data.toWater.size());
    System.assertEquals(1, data.skippedDueToRain.size());
    System.assertNotEquals(
      null,
      data.rainTomorrowMessage,
      'Debe avisar la lluvia de mañana'
    );
  }

  @isTest
  static void temperatureAlertWhenTooHot() {
    createPlant(true);
    Test.setMock(
      HttpCalloutMock.class,
      new ForecastMock(0, 0, 38, 20)
    );
    Test.startTest();
    TodayCareController.TodayCareData data = TodayCareController.getTodayCare();
    Test.stopTest();
    System.assertEquals(1, data.temperatureAlerts.size());
  }

  @isTest
  static void plantWithoutLocationStillListed() {
    createPlant(false);
    Test.startTest();
    TodayCareController.TodayCareData data = TodayCareController.getTodayCare();
    Test.stopTest();
    System.assertEquals(1, data.toWater.size());
    System.assertNotEquals(null, data.toWater[0].note);
  }

  @isTest
  static void markWateredRecalculatesNextWater() {
    Plant__c plant = createPlant(true);
    Test.startTest();
    Date nextWater = TodayCareController.markWatered(plant.Id);
    Test.stopTest();
    // Medium (2-3 veces por semana) = cada 3 días según FrequencyService.
    System.assertEquals(Date.today().addDays(3), nextWater);
    Plant__c updated = [
      SELECT Last_Watered__c, Next_Water__c
      FROM Plant__c
      WHERE Id = :plant.Id
    ];
    System.assertEquals(Date.today(), updated.Last_Watered__c);
    System.assertEquals(nextWater, updated.Next_Water__c);
  }

  @isTest
  static void markFertilizedRecalculatesNextFertilization() {
    Plant__c plant = createPlant(true);
    Test.startTest();
    Date nextFert = TodayCareController.markFertilized(plant.Id);
    Test.stopTest();
    // Medium (cada 2 semanas) = 14 días según FrequencyService.
    System.assertEquals(Date.today().addDays(14), nextFert);
  }
}
