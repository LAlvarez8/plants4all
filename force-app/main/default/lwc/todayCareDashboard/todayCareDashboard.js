import { LightningElement } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getTodayCare from "@salesforce/apex/TodayCareController.getTodayCare";
import markWatered from "@salesforce/apex/TodayCareController.markWatered";
import markFertilized from "@salesforce/apex/TodayCareController.markFertilized";

/**
 * Dashboard "¿Qué hago hoy?" (Fase 2 UX).
 * Muestra solo lo que el usuario debe hacer hoy con sus plantas y
 * permite marcar "Ya regué" / "Ya fertilicé" de un toque.
 */
export default class TodayCareDashboard extends LightningElement {
  data;
  errorMessage = "";
  isLoading = true;
  busyPlantId;

  connectedCallback() {
    this.loadData();
  }

  async loadData() {
    this.isLoading = true;
    this.errorMessage = "";
    try {
      this.data = await getTodayCare();
    } catch (error) {
      this.errorMessage =
        error && error.body && error.body.message
          ? error.body.message
          : "No se pudo cargar tu día. Inténtalo de nuevo.";
    } finally {
      this.isLoading = false;
    }
  }

  get hasToWater() {
    return this.data && this.data.toWater.length > 0;
  }

  get hasSkippedDueToRain() {
    return this.data && this.data.skippedDueToRain.length > 0;
  }

  get hasToFertilize() {
    return this.data && this.data.toFertilize.length > 0;
  }

  get hasTemperatureAlerts() {
    return this.data && this.data.temperatureAlerts.length > 0;
  }

  async handleMarkWatered(event) {
    const plantId = event.target.dataset.plantId;
    this.busyPlantId = plantId;
    try {
      await markWatered({ plantId });
      this.toast("¡Listo!", "Riego registrado. Nos vemos en el próximo.");
      await this.loadData();
    } catch (error) {
      this.toastError(error, "No se pudo registrar el riego.");
    } finally {
      this.busyPlantId = null;
    }
  }

  async handleMarkFertilized(event) {
    const plantId = event.target.dataset.plantId;
    this.busyPlantId = plantId;
    try {
      await markFertilized({ plantId });
      this.toast("¡Listo!", "Fertilización registrada.");
      await this.loadData();
    } catch (error) {
      this.toastError(error, "No se pudo registrar la fertilización.");
    } finally {
      this.busyPlantId = null;
    }
  }

  toast(title, message) {
    this.dispatchEvent(
      new ShowToastEvent({ title, message, variant: "success" })
    );
  }

  toastError(error, fallback) {
    this.dispatchEvent(
      new ShowToastEvent({
        title: "Error",
        message:
          error && error.body && error.body.message
            ? error.body.message
            : fallback,
        variant: "error"
      })
    );
  }
}
