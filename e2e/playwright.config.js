import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: '.',
  timeout: 90_000,
  expect: { timeout: 20_000 },
  workers: 3,
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  reporter: process.env.CI ? [['list'], ['html', { open: 'never' }]] : 'list',
  use: {
    // Safari's engine: E2E_BROWSER=webkit npm test
    browserName: process.env.E2E_BROWSER ?? 'chromium',
    baseURL: 'http://127.0.0.1:8080',
    viewport: { width: 390, height: 844 },
    screenshot: 'only-on-failure',
    actionTimeout: 30_000,
  },
  webServer: { command: 'node serve.js', url: 'http://127.0.0.1:8080', reuseExistingServer: !process.env.CI },
});
