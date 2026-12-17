/**
 * Línea de tiempo de fotos de una planta (Fase 2 UX: historial).
 * Las fotos ya se guardan como ContentDocument vinculados a la planta
 * (ver PlantPhotoController), así que aquí solo se consultan ordenadas
 * por fecha para mostrar cómo ha crecido la planta.
 */
public with sharing class PlantPhotoTimelineController {
  public class PlantPhoto {
    @AuraEnabled
    public Id contentVersionId { get; set; }
    @AuraEnabled
    public String title { get; set; }
    @AuraEnabled
    public Datetime createdDate { get; set; }
    @AuraEnabled
    public String imageUrl { get; set; }
  }

  @AuraEnabled(cacheable=true)
  public static List<PlantPhoto> getPlantPhotos(Id plantId) {
    List<PlantPhoto> photos = new List<PlantPhoto>();
    if (
      !Schema.sObjectType.ContentDocumentLink.isAccessible() ||
      !Schema.sObjectType.ContentVersion.isAccessible()
    ) {
      return photos;
    }

    Set<Id> documentIds = new Set<Id>();
    for (ContentDocumentLink link : [
      SELECT ContentDocumentId
      FROM ContentDocumentLink
      WHERE LinkedEntityId = :plantId
    ]) {
      documentIds.add(link.ContentDocumentId);
    }
    if (documentIds.isEmpty()) {
      return photos;
    }

    for (ContentVersion version : [
      SELECT Id, Title, CreatedDate, FileType
      FROM ContentVersion
      WHERE ContentDocumentId IN :documentIds AND IsLatest = TRUE
      ORDER BY CreatedDate DESC
      LIMIT 50
    ]) {
      // Solo imágenes: el historial es visual.
      if (
        version.FileType == null ||
        !new Set<String>{
            'PNG',
            'JPG',
            'JPEG',
            'GIF',
            'BMP',
            'WEBP'
          }
          .contains(version.FileType.toUpperCase())
      ) {
        continue;
      }
      PlantPhoto photo = new PlantPhoto();
      photo.contentVersionId = version.Id;
      photo.title = version.Title;
      photo.createdDate = version.CreatedDate;
      photo.imageUrl =
        '/sfc/servlet.shepherd/version/download/' + version.Id;
      photos.add(photo);
    }
    return photos;
  }
}
