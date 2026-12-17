@IsTest
private class ForecastServiceTest {
  private class SuccessfulForecastMock implements HttpCalloutMock {
    public HttpResponse respond(HttpRequest request) {
      System.assert(
        request.getEndpoint().contains('latitude=19.432608'),
        'El endpoint debería llevar la latitud de la planta'
      );
      System.assert(
        request.getEndpoint().contains('precipitation_probability_max'),
        'El endpoint debería pedir probabilidad de precipitación'
      );
      System.assert(
        request.getEndpoint().contains('timezone=auto'),
        'La zona horaria debería resolverse desde las coordenadas'
      );
      HttpResponse response = new HttpResponse();
      response.setStatusCode(200);
      response.setBody(
        '{"daily":{"temperature_2m_max":[32],"temperature_2m_min":[8],' +
          '"precipitation_probability_max":[80],"precipitation_sum":[5.2]}}'
      );
      return response;
    }
  }

  private class FailedForecastMock implements HttpCalloutMock {
    public HttpResponse respond(HttpRequest request) {
      HttpResponse response = new HttpResponse();
      response.setStatusCode(500);
      response.setBody('{"error":true}');
      return response;
    }
  }

  @IsTest
  static void getForecastDeserializesForecastWithRain() {
    Test.setMock(HttpCalloutMock.class, new SuccessfulForecastMock());

    Test.startTest();
    ForecastService.ForecastResponse forecast = ForecastService.getForecast(
      19.432608,
      -99.133209
    );
    Test.stopTest();

    System.assertEquals(
      32,
      forecast.daily.temperature_2m_max[0],
      'La temperatura máxima debería ser 32°C'
    );
    System.assertEquals(
      8,
      forecast.daily.temperature_2m_min[0],
      'La temperatura mínima debería ser 8°C'
    );
    System.assertEquals(
      80,
      ForecastService.getRainProbabilityToday(forecast),
      'La probabilidad de lluvia debería ser 80%'
    );
    System.assert(
      ForecastService.hasTemperatureData(forecast),
      'Debería detectar datos de temperatura'
    );
  }

  @IsTest
  static void getForecastThrowsWhenCalloutFails() {
    Test.setMock(HttpCalloutMock.class, new FailedForecastMock());

    Test.startTest();
    try {
      ForecastService.getForecast(19.432608, -99.133209);
      System.assert(false, 'Debería haber lanzado ForecastException');
    } catch (ForecastService.ForecastException ex) {
      System.assert(
        ex.getMessage().contains('OpenMeteo callout failed'),
        'El mensaje de la excepción debería indicar fallo en el callout'
      );
    }
    Test.stopTest();
  }

  @IsTest
  static void getForecastThrowsWithoutCoordinates() {
    Test.startTest();
    try {
      ForecastService.getForecast(null, null);
      System.assert(false, 'Debería haber lanzado ForecastException');
    } catch (ForecastService.ForecastException ex) {
      System.assert(
        ex.getMessage().contains('coordenadas'),
        'El mensaje debería pedir las coordenadas de la planta'
      );
    }
    Test.stopTest();
  }

  @IsTest
  static void getTodayTemperatureNoLongerUsesFixedLocation() {
    Test.startTest();
    try {
      ForecastService.getTodayTemperature();
      System.assert(false, 'Debería haber lanzado ForecastException');
    } catch (ForecastService.ForecastException ex) {
      System.assert(
        ex.getMessage().contains('getForecast'),
        'El mensaje debería indicar el método nuevo con coordenadas'
      );
    }
    Test.stopTest();
  }
}
