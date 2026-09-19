import { LightningElement } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { RefreshEvent } from "lightning/refresh";

import SPECIES_OBJECT from "@salesforce/schema/Species__c";
import NAME_FIELD from "@salesforce/schema/Species__c.Name";
import DESCRIPTION_FIELD from "@salesforce/schema/Species__c.Description__c";
import LOCATION_FIELD from "@salesforce/schema/Species__c.Location__c";

export default class SpeciesCreator extends LightningElement {
  speciesObject = SPECIES_OBJECT;
  nameField = NAME_FIELD;
  descriptionField = DESCRIPTION_FIELD;
  locationField = LOCATION_FIELD;

  handleSuccess() {
    // Lanzamos el evento de refresco
    this.dispatchEvent(new RefreshEvent());

    // Mostramos el mensaje de éxito
    this.dispatchEvent(
      new ShowToastEvent({
        title: "Especie creada",
        message: "La especie se guardó correctamente.",
        variant: "success"
      })
    );
  }

  handleError(event) {
    // Mostramos error si algo falla
    this.dispatchEvent(
      new ShowToastEvent({
        title: "Error",
        message: event.detail.message || "No se pudo crear la especie.",
        variant: "error"
      })
    );
  }
}
