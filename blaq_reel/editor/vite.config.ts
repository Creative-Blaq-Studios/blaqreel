import { fileURLToPath, URL } from 'node:url';
import react from '@vitejs/plugin-react';
import tailwind from '@tailwindcss/vite';
import { defineConfig } from 'vitest/config';

// The studio the dev server talks to: `dart run blaq_reel studio` in an app.
const studio = process.env.BLAQ_REEL_STUDIO ?? 'http://localhost:4455';

// Everything the studio serves besides the editor itself.
const studioPaths = ['/api', '/live', '/media', '/catalogue', '/out', '/stills', '/thumbs', '/files', '/old'];

export default defineConfig({
  plugins: [react(), tailwind()],
  resolve: { alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) } },
  // Built into the package, where the studio finds it (`package:blaq_reel/editor/`).
  build: { outDir: '../lib/editor', emptyOutDir: true, assetsDir: 'assets', chunkSizeWarningLimit: 1500 },
  server: {
    port: 5173,
    proxy: Object.fromEntries(studioPaths.map((p) => [p, { target: studio, changeOrigin: true }])),
  },
  test: { environment: 'jsdom', include: ['src/**/*.test.ts', 'src/**/*.test.tsx'] },
});
