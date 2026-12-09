import { copyFile, cp, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import { existsSync } from 'node:fs'
import { basename, dirname, join, resolve } from 'node:path'
import { createReleaseMetadata } from './release-metadata.mjs'
import { buildPublicGuides } from './build-public-guides.mjs'
import './build-locales.mjs'

const projectRoot = resolve(process.cwd())
const outputDir = resolve(projectRoot, 'dist')

// Guard the generated folder before clearing it. Source files are never targets.
if (dirname(outputDir) !== projectRoot || basename(outputDir) !== 'dist') {
  throw new Error('Refusing to clear an unexpected asset output directory.')
}

// OneDrive and a just-stopped local Worker can briefly hold the dist/ root on
// Windows. Removing its children instead of the root itself prevents an EBUSY
// failure, while every generated file below is still refreshed from source.
async function resetOutputDirectory() {
  await mkdir(outputDir, { recursive: true })
  const entries = await readdir(outputDir, { withFileTypes: true })
  await Promise.all(entries.map(async entry => {
    const target = join(outputDir, entry.name)
    try {
      await rm(target, {
        recursive: entry.isDirectory(),
        force: true,
        maxRetries: 12,
        retryDelay: 300
      })
    } catch (error) {
      // A locked stale generated file is harmless: the matching copy operation
      // below overwrites it. Fail only for unexpected errors.
      if (!['EBUSY', 'ENOTEMPTY', 'EPERM'].includes(error?.code)) throw error
      console.warn(`Kept locked generated entry "${entry.name}"; refreshing matching assets in place.`)
    }
  }))
}

// Large PNG masters stay in the source tree (Roblox uploads and future edits
// use them), but the site and the Android bundle load only the WebP copy.
const skipPngWithWebp = { recursive: true, filter: source => !(source.toLowerCase().endsWith('.png') && existsSync(source.replace(/\.png$/i, '.webp'))) }

await resetOutputDirectory()
await mkdir(join(outputDir, 'css'), { recursive: true })
await mkdir(join(outputDir, 'js'), { recursive: true })
await mkdir(join(outputDir, 'assets'), { recursive: true })

await Promise.all([
  copyFile(join(projectRoot, 'index.html'), join(outputDir, 'index.html')),
  copyFile(join(projectRoot, 'admin.html'), join(outputDir, 'admin.html')),
  copyFile(join(projectRoot, 'privacy.html'), join(outputDir, 'privacy.html')),
  copyFile(join(projectRoot, 'account-delete.html'), join(outputDir, 'account-delete.html')),
  copyFile(join(projectRoot, '_headers'), join(outputDir, '_headers')),
  copyFile(join(projectRoot, 'robots.txt'), join(outputDir, 'robots.txt')),
  copyFile(join(projectRoot, 'sitemap.xml'), join(outputDir, 'sitemap.xml')),
  copyFile(join(projectRoot, 'ads.txt'), join(outputDir, 'ads.txt')),
  copyFile(join(projectRoot, 'favicon.ico'), join(outputDir, 'favicon.ico')),
  copyFile(join(projectRoot, '404.html'), join(outputDir, '404.html')),
  copyFile(join(projectRoot, 'site.webmanifest'), join(outputDir, 'site.webmanifest')),
  writeFile(join(outputDir, 'css', 'style.css'), `${await readFile(join(projectRoot, 'css', 'style.css'), 'utf8')}\n${await readFile(join(projectRoot, 'css', 'rocket.css'), 'utf8')}`, 'utf8'),
  cp(join(projectRoot, 'assets', 'rocket'), join(outputDir, 'assets', 'rocket'), { recursive: true }),
  copyFile(join(projectRoot, 'css', 'public-guide.css'), join(outputDir, 'css', 'public-guide.css')),
  copyFile(join(projectRoot, 'js', 'public-guide.js'), join(outputDir, 'js', 'public-guide.js')),
  copyFile(join(projectRoot, 'css', 'admin.css'), join(outputDir, 'css', 'admin.css')),
  copyFile(join(projectRoot, 'css', 'tailwind.css'), join(outputDir, 'css', 'tailwind.css')),
  copyFile(join(projectRoot, 'js', 'ads.js'), join(outputDir, 'js', 'ads.js')),
  copyFile(join(projectRoot, 'js', 'admin.js'), join(outputDir, 'js', 'admin.js')),
  copyFile(join(projectRoot, 'js', 'mobile.js'), join(outputDir, 'js', 'mobile.js')),
  copyFile(join(projectRoot, 'js', 'i18n.js'), join(outputDir, 'js', 'i18n.js')),
  cp(join(projectRoot, 'js', 'locales'), join(outputDir, 'js', 'locales'), { recursive: true }),
  cp(join(projectRoot, 'assets', 'audio'), join(outputDir, 'assets', 'audio'), { recursive: true }),
  cp(join(projectRoot, 'assets', 'arena'), join(outputDir, 'assets', 'arena'), skipPngWithWebp),
  cp(join(projectRoot, 'assets', 'brand'), join(outputDir, 'assets', 'brand'), { recursive: true }),
  cp(join(projectRoot, 'assets', 'fonts'), join(outputDir, 'assets', 'fonts'), { recursive: true }),
  cp(join(projectRoot, 'assets', 'guides'), join(outputDir, 'assets', 'guides'), { recursive: true }),
  cp(join(projectRoot, 'assets', 'cases'), join(outputDir, 'assets', 'cases'), skipPngWithWebp),
  cp(join(projectRoot, 'assets', 'cosmetics'), join(outputDir, 'assets', 'cosmetics'), skipPngWithWebp),
  cp(join(projectRoot, 'assets', 'events'), join(outputDir, 'assets', 'events'), skipPngWithWebp),
  cp(join(projectRoot, 'assets', 'partners'), join(outputDir, 'assets', 'partners'), { recursive: true }),
])
// Keep one public gameplay bundle/cache token for web and Capacitor. The
// isolated Case Battle controller executes before the app's DOM-ready boot.
const appScripts = ['app.js', 'case-battle.js', 'partners.js', 'accessibility.js', 'rocket-background.js', 'rocket.js']
await writeFile(join(outputDir, 'js', 'app.js'), (await Promise.all(appScripts.map(file => readFile(join(projectRoot, 'js', file), 'utf8')))).join('\n'), 'utf8')

const DEFAULT_MOBILE_API_ORIGIN = 'https://potuzhnodrop.argeha3.workers.dev'
const mobileApiOrigin = String(process.env.POTUZHNO_MOBILE_API_ORIGIN || DEFAULT_MOBILE_API_ORIGIN).trim().replace(/\/$/, '')
if (mobileApiOrigin && !/^https:\/\/[a-z0-9.-]+(?::\d+)?$/i.test(mobileApiOrigin)) {
  throw new Error('POTUZHNO_MOBILE_API_ORIGIN must be one HTTPS origin without a path.')
}
const mobileBuild = mobileApiOrigin ? 'android-release' : 'web'
const mobileConfig = `/* Generated by scripts/build-assets.mjs. Do not edit dist directly. */\nwindow.POTUZHNO_MOBILE_CONFIG = Object.freeze({ apiOrigin: ${JSON.stringify(mobileApiOrigin)}, appScheme: 'potuzhnodrop', build: ${JSON.stringify(mobileBuild)} });\n`
await writeFile(join(outputDir, 'js', 'mobile-config.js'), mobileConfig, 'utf8')

const release = await createReleaseMetadata(projectRoot)
await buildPublicGuides(outputDir, release)
const sourceIndex = await readFile(join(projectRoot, 'index.html'), 'utf8')
const releaseToken = `?v=${release.id}"`
if (sourceIndex.split(releaseToken).length - 1 !== 6) {
  throw new Error('The six public UI assets must use the release.json cache token.')
}
// A normal reload must fetch the actual new JS/CSS even when a future edit
// forgets to bump the human-readable release ID. The HTML itself revalidates.
await writeFile(join(outputDir, 'index.html'), sourceIndex.replaceAll(releaseToken, `?v=${release.id}-${release.buildId.slice(0, 12)}"`), 'utf8')
await writeFile(join(outputDir, 'release.json'), JSON.stringify(release), 'utf8')
await writeFile(join(outputDir, 'js', 'release.js'), `/* Public metadata for this bundled UI, not the remote API version. */\nwindow.POTUZHNO_RELEASE = Object.freeze(${JSON.stringify(release).replaceAll('<', '\\u003c')});\n`, 'utf8')

console.log('Built public assets in dist/.')
