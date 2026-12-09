import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';

// Public release information only: never include environment variables,
// account IDs, authentication data or repository credentials in the manifest.
export async function createReleaseMetadata(projectRoot) {
  const release = JSON.parse(await readFile(join(projectRoot, 'release.json'), 'utf8'));
  if (!/^[a-z0-9.-]{1,80}$/.test(release.id) || !/^\d+\.\d+\.\d+$/.test(release.version)
      || !/^\d{4}-\d{2}-\d{2}$/.test(release.releasedOn) || !Array.isArray(release.changes)) {
    throw new Error('Invalid public release metadata.');
  }
  const hash = createHash('sha256');
  for (const path of ['release.json', 'index.html', 'admin.html', 'js/admin.js', 'css/admin.css', 'js/partners.js', 'locales/partners.mjs', 'js/app.js', 'js/case-battle.js', 'js/ads.js', 'js/mobile.js', 'js/i18n.js', 'locales/messages.mjs', 'locales/case-battle.mjs',
    'js/locales/uk.json', 'js/locales/en.json', 'js/locales/pl.json', 'js/locales/es.json', 'js/locales/de.json', 'css/style.css', 'css/tailwind.css',
    'js/accessibility.js', 'js/rocket-background.js', 'js/rocket.js', 'src/rocket-video.mjs', 'css/rocket.css', 'locales/rocket.mjs', 'assets/brand/telegram.svg',
    'assets/fonts/fontawesome/6.4.0/css/all.min.css', 'assets/fonts/google/manrope-v23-teko-v23.css',
    'content/public-guides.mjs', 'scripts/build-public-guides.mjs', 'css/public-guide.css', 'js/public-guide.js', 'robots.txt', 'sitemap.xml', 'ads.txt', 'privacy.html', 'account-delete.html', '_headers']) {
    hash.update(path).update('\0').update((await readFile(join(projectRoot, path), 'utf8')).replace(/\r\n/g, '\n'));
  }
  for (const path of [
    'assets/guides/cases.jpg', 'assets/guides/battles.jpg',
    'assets/rocket/orbit-scene.jpg', 'assets/rocket/orbit-atmosphere.png',
    'assets/rocket/orbit-surface.jpg', 'assets/rocket/orbit-planet.jpg', 'assets/rocket/ship.png',
    'assets/rocket/orbit-loop-720p60.mp4',
  ]) {
    hash.update(path).update('\0').update(await readFile(join(projectRoot, path)));
  }
  return { ...release, buildId: hash.digest('hex'), builtAt: new Date().toISOString() };
}
