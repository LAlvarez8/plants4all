import { LightningElement, api, wire } from "lwc";
import { getLocationService } from "lightning/mobileCapabilities";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { refreshApex } from "@salesforce/apex";
import getPlantLocation from "@salesforce/apex/PlantLocationController.getPlantLocation";
import savePlantLocation from "@salesforce/apex/PlantLocationController.savePlantLocation";

/**
 * Ubicación automática de la planta (Fase 2 UX).
 * Un toque en "Usar mi ubicación" obtiene el GPS del dispositivo
 * (app móvil de Salesforce o navegador) y guarda latitud/longitud en
 * la planta, para que el clima y las alertas sean de su región.
 */
export default class PlantLocation extends LightningElement {
  @api recordId;

  latitude;
  longitude;
  isLoading = false;
  errorMessage = "";
  wiredLocation;

  @wire(getPlantLocation, { plantId: "$recordId" })
  wiredGetLocation(result) {
    this.wiredLocation = result;
    if (result.data) {
      this.latitude = result.data.latitude;
      this.longitude = result.data.longitude;
    }
  }

  get hasSavedLocation() {
    return this.latitude != null && this.longitude != null;
  }

  async handleUseMyLocation() {
    this.errorMessage = "";
    this.isLoading = true;
    try {
      const coords = await this.getDeviceCoordinates();
      const saved = await savePlantLocation({
        plantId: this.recordId,
        latitude: coords.latitude,
        longitude: coords.longitude
      });
      this.latitude = saved.latitude;
      this.longitude = saved.longitude;
      await refreshApex(this.wiredLocation);
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Ubicación guardada",
          message:
            "El clima y las alertas de esta planta ya usan su ubicación real.",
          variant: "success"
        })
      );
    } catch (error) {
      this.errorMessage = this.friendlyError(error);
    } finally {
      this.isLoading = false;
    }
  }

  async getDeviceCoordinates() {
    // 1) App móvil de Salesforce (GPS nativo).
    const locationService = getLocationService();
    if (locationService && locationService.isAvailable()) {
      const result = await locationService.getCurrentPosition();
      return {
        latitude: result.coords.latitude,
        longitude: result.coords.longitude
      };
    }
    // 2) Navegador (escritorio o móvil web).
    if (navigator && navigator.geolocation) {
      return new Promise((resolve, reject) => {
        navigator.geolocation.getCurrentPosition(
          (position) =>
            resolve({
              latitude: position.coords.latitude,
              longitude: position.coords.longitude
            }),
          (geoError) => reject(geoError),
          { timeout: 15000 }
        );
      });
    }
    throw new Error("NO_GEOLOCATION");
  }

  friendlyError(error) {
    // GeolocationPositionError.PERMISSION_DENIED = 1
    if (error && error.code === 1) {
      return "Permiso de ubicación denegado. Actívalo en los ajustes de tu teléfono o navegador y vuelve a intentarlo.";
    }
    if (error && error.code === 2) {
      return "No se pudo determinar tu ubicación. Revisa que el GPS esté activado e inténtalo de nuevo.";
    }
    if (error && error.code === 3) {
      return "La ubicación tardó demasiado. Inténtalo de nuevo en un lugar con mejor señal.";
    }
    if (error && error.message === "NO_GEOLOCATION") {
      return "Este dispositivo no ofrece ubicación. Prueba desde tu teléfono.";
    }
    if (error && error.body && error.body.message) {
      return error.body.message;
    }
    return "No se pudo guardar la ubicación. Inténtalo de nuevo.";
  }
}
