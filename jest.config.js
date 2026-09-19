const { jestConfig } = require("@salesforce/sfdx-lwc-jest/config");

module.exports = {
  ...jestConfig,
  moduleNameMapper: {
    ...jestConfig.moduleNameMapper,
    "^lightning/refresh$":
      "<rootDir>/force-app/test/jest-mocks/lightning/refresh.js",
    "^lightning/actions$":
      "<rootDir>/force-app/test/jest-mocks/lightning/actions.js",
    "^lightning/mobileCapabilities$":
      "<rootDir>/force-app/test/jest-mocks/lightning/mobileCapabilities.js"
  }
};
