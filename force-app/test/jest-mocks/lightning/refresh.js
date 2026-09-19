// Mock para lightning/refresh
export class RefreshEvent extends CustomEvent {
  constructor() {
    super("refresh", { bubbles: true, composed: true });
  }
}
