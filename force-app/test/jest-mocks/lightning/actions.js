// Mock para lightning/actions
export class CloseActionScreenEvent extends CustomEvent {
  constructor() {
    super("closeactionscreen", { bubbles: true, composed: true });
  }
}

export class LightningAlert extends CustomEvent {
  constructor() {
    super("lightningalert", { bubbles: true, composed: true });
  }
}

export class LightningConfirm extends CustomEvent {
  constructor() {
    super("lightningconfirm", { bubbles: true, composed: true });
  }
}

export class LightningPrompt extends CustomEvent {
  constructor() {
    super("lightningprompt", { bubbles: true, composed: true });
  }
}
