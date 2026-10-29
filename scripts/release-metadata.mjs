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
    'js/accessibility.js', 'assets/brand/telegram.svg', 'content/public-guides.mjs', 'scripts/build-public-guides.mjs', 'css/public-guide.css', 'js/public-guide.js', 'robots.txt', 'sitemap.xml', 'ads.txt', 'privacy.html', 'account-delete.html', '_headers']) {
    hash.update(path).update('\0').update((await readFile(join(projectRoot, path), 'utf8')).replace(/\r\n/g, '\n'));
  }
  for (const path of ['assets/guides/cases.jpg', 'assets/guides/battles.jpg']) {
    hash.update(path).update('\0').update(await readFile(join(projectRoot, path)));
  }
  return { ...release, buildId: hash.digest('hex'), builtAt: new Date().toISOString() };
}
