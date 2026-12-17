import { LightningElement, api, wire } from "lwc";
import getPlantPhotos from "@salesforce/apex/PlantPhotoTimelineController.getPlantPhotos";

/**
 * Línea de tiempo de fotos de la planta (Fase 2 UX: historial).
 * Muestra las fotos guardadas de la más reciente a la más antigua
 * para ver cómo ha crecido.
 */
export default class PhotoTimeline extends LightningElement {
  @api recordId;

  photos;
  errorMessage = "";

  @wire(getPlantPhotos, { plantId: "$recordId" })
  wiredPhotos({ data, error }) {
    if (data) {
      this.photos = data.map((photo) => ({
        ...photo,
        formattedDate: new Date(photo.createdDate).toLocaleDateString(
          undefined,
          { year: "numeric", month: "long", day: "numeric" }
        )
      }));
      this.errorMessage = "";
    } else if (error) {
      this.errorMessage = "No se pudieron cargar las fotos de esta planta.";
    }
  }

  get hasPhotos() {
    return this.photos && this.photos.length > 0;
  }

  get isEmpty() {
    return this.photos && this.photos.length === 0;
  }
}
