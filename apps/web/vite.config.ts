import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig, type Plugin } from 'vite';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoAssetsDir = path.resolve(__dirname, '../../assets');

const MIME_TYPES: Record<string, string> = {
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
  '.glb': 'model/gltf-binary',
  '.gltf': 'model/gltf+json',
};

function rootAssetsPlugin(): Plugin {
  return {
    name: 'crooks-bar-root-assets',
    configureServer(server) {
      server.middlewares.use('/assets', (req, res, next) => {
        const cleanPath = (req.url ?? '/').split('?')[0];
        const filePath = path.join(repoAssetsDir, cleanPath);
        if (filePath.startsWith(repoAssetsDir) && fs.existsSync(filePath) && fs.statSync(filePath).isFile()) {
          const ext = path.extname(filePath).toLowerCase();
          res.setHeader('Content-Type', MIME_TYPES[ext] ?? 'application/octet-stream');
          fs.createReadStream(filePath).pipe(res);
          return;
        }
        next();
      });
    },
    closeBundle() {
      const targetDir = path.resolve(__dirname, 'dist/assets');
      if (fs.existsSync(repoAssetsDir)) {
        fs.cpSync(repoAssetsDir, targetDir, {
          recursive: true,
          filter: (src) => !src.includes(`${path.sep}models-ref`),
        });
      }
    },
  };
}

export default defineConfig({
  plugins: [rootAssetsPlugin()],
  server: {
    port: 5173,
    host: true,
  },
});
