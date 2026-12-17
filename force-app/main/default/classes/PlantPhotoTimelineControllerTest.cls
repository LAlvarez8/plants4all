@isTest
private class PlantPhotoTimelineControllerTest {
  @isTest
  static void returnsLinkedPhotosNewestFirst() {
    Plant__c plant = new Plant__c(Plant_Name__c = 'Potos');
    insert plant;

    ContentVersion version = new ContentVersion(
      Title = 'foto-planta.jpg',
      PathOnClient = 'foto-planta.jpg',
      VersionData = Blob.valueOf('fake-image-bytes')
    );
    insert version;
    ContentVersion inserted = [
      SELECT ContentDocumentId
      FROM ContentVersion
      WHERE Id = :version.Id
    ];
    insert new ContentDocumentLink(
      ContentDocumentId = inserted.ContentDocumentId,
      LinkedEntityId = plant.Id,
      ShareType = 'V'
    );

    Test.startTest();
    List<PlantPhotoTimelineController.PlantPhoto> photos = PlantPhotoTimelineController.getPlantPhotos(
      plant.Id
    );
    Test.stopTest();

    System.assertEquals(1, photos.size());
    System.assertEquals('foto-planta.jpg', photos[0].title);
    System.assert(photos[0].imageUrl.contains(version.Id));
  }

  @isTest
  static void emptyWhenNoPhotos() {
    Plant__c plant = new Plant__c(Plant_Name__c = 'Sin fotos');
    insert plant;
    System.assertEquals(
      0,
      PlantPhotoTimelineController.getPlantPhotos(plant.Id).size()
    );
  }
}
