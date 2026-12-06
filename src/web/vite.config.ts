import { defineConfig } from 'vitest/config';
import react from '@vitejs/plugin-react';

const nodeProcess = (
  globalThis as unknown as {
    process?: { env?: Record<string, string | undefined> };
  }
).process;
const backendTarget =
  nodeProcess?.env?.GRADTRACK_DEV_API_PROXY ?? 'http://127.0.0.1:8000';

const proxyEntry = {
  target: backendTarget,
  changeOrigin: false,
};

export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      '/health': proxyEntry,
      '/auth': proxyEntry,
      '/teams': proxyEntry,
      '/supervisor': proxyEntry,
      '/notifications': proxyEntry,
      '/focus-sessions': proxyEntry,
    },
  },
  test: {
    environment: 'jsdom',
    setupFiles: ['./src/test/setup.ts'],
    globals: true,
    css: true,
    coverage: {
      provider: 'v8',
      reporter: ['text', 'lcov'],
      thresholds: {
        lines: 70,
        statements: 70,
        functions: 70,
        branches: 60,
      },
    },
  },
});
