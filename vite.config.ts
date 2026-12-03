import { defineConfig } from 'vite'; import react from '@vitejs/plugin-react'; import tailwindcss from '@tailwindcss/vite';
export default defineConfig({
  plugins: [react(), tailwindcss()],
  base: process.env.GITHUB_PAGES === 'true' ? `/${process.env.REPO_NAME ?? ''}/` : '/',
  build: { rollupOptions: { output: { manualChunks(id) {
    if (id.includes('/node_modules/@supabase/')) return 'supabase';
    if (id.includes('/node_modules/react') || id.includes('/node_modules/scheduler/')) return 'react-vendor';
    if (id.includes('/node_modules/lucide-react/')) return 'icons';
    if (id.includes('/node_modules/qrcode')) return 'qr';
  } } } }
});
