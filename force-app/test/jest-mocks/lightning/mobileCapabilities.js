// Mock para lightning/mobileCapabilities
export function getLocationService() {
  return {
    isAvailable() {
      return false;
    },
    getCurrentPosition() {
      return Promise.resolve({
        coords: {
          latitude: 0,
          longitude: 0
        }
      });
    }
  };
}

export function getCamera() {
  return {
    isAvailable() {
      return false;
    },
    captureImage() {
      return Promise.resolve({});
    }
  };
}

export function getBarcodeScanner() {
  return {
    isAvailable() {
      return false;
    },
    scan() {
      return Promise.resolve({});
    }
  };
}
