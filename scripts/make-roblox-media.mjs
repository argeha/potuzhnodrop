// Builds the Roblox store media in roblox/media:
//   icon.png (512×512) from the brand mark and case art, and
//   thumb-N.png (1920×1080) from raw game screenshots in roblox/media/raw
//   (shot-N.png) with a caption band.
import fs from 'node:fs';
import sharp from 'sharp';

const OUT = 'roblox/media';
fs.mkdirSync(OUT, { recursive: true });

const mark = fs.readFileSync('assets/brand/potuzhno-mark.svg', 'utf8');

async function icon() {
  const size = 512;
  const background = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}">
    <defs>
      <radialGradient id="g" cx="50%" cy="42%" r="70%">
        <stop offset="0" stop-color="#3a2a0a"/>
        <stop offset="0.45" stop-color="#121a28"/>
        <stop offset="1" stop-color="#070a10"/>
      </radialGradient>
      <radialGradient id="glow" cx="50%" cy="50%" r="50%">
        <stop offset="0" stop-color="#f6c64a" stop-opacity="0.55"/>
        <stop offset="1" stop-color="#f6c64a" stop-opacity="0"/>
      </radialGradient>
    </defs>
    <rect width="100%" height="100%" fill="url(#g)"/>
    <circle cx="256" cy="230" r="210" fill="url(#glow)"/>
    <rect x="10" y="10" width="${size - 20}" height="${size - 20}" rx="44" fill="none" stroke="#f6c64a" stroke-width="8"/>
  </svg>`);

  const caseArt = await sharp('assets/cases/dragon-lair-v3.png').resize(330, 330).png().toBuffer();
  const knife = await sharp('assets/cases/knife-club-v3.png').resize(170, 170).png().toBuffer();
  const logo = await sharp(Buffer.from(mark)).resize(110, 110).png().toBuffer();

  const title = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}">
    <rect x="22" y="378" width="468" height="112" rx="26" fill="#070a10" fill-opacity="0.82"/>
    <text x="256" y="438" text-anchor="middle" font-family="Impact, 'Arial Black', sans-serif" font-size="62"
      fill="#ffffff" letter-spacing="2">POTUZHNO</text>
    <text x="256" y="480" text-anchor="middle" font-family="Impact, 'Arial Black', sans-serif" font-size="40"
      fill="#f6c64a" letter-spacing="10">DROP</text>
  </svg>`);

  await sharp(background)
    .composite([
      { input: knife, left: 312, top: 210 },
      { input: caseArt, left: 91, top: 50 },
      { input: logo, left: 34, top: 34 },
      { input: title, left: 0, top: 0 },
    ])
    .png()
    .toFile(`${OUT}/icon.png`);
  console.log('icon.png');
}

async function thumbs() {
  const captions = JSON.parse(fs.existsSync(`${OUT}/raw/captions.json`) ? fs.readFileSync(`${OUT}/raw/captions.json`, 'utf8') : '[]');
  for (const [index, caption] of captions.entries()) {
    const raw = `${OUT}/raw/shot-${index + 1}.png`;
    if (!fs.existsSync(raw)) continue;
    // Drop Roblox's top bar and the window edge glow, then fill 1920×1080.
    const base = await sharp(raw).extract({ left: 300, top: 60, width: 1320, height: 1000 }).resize(1920, 1080, { fit: 'cover', position: 'top' }).png().toBuffer();
    const band = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080">
      <defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#070a10" stop-opacity="0"/>
        <stop offset="1" stop-color="#070a10" stop-opacity="0.95"/>
      </linearGradient></defs>
      <rect y="720" width="1920" height="360" fill="url(#f)"/>
      <text x="80" y="960" font-family="Impact, 'Arial Black', sans-serif" font-size="110" fill="#ffffff">${caption.title}</text>
      <text x="84" y="1030" font-family="'Segoe UI', Arial, sans-serif" font-weight="700" font-size="44" fill="#f6c64a">${caption.sub}</text>
    </svg>`);
    const logo = await sharp(Buffer.from(mark)).resize(120, 120).png().toBuffer();
    await sharp(base)
      .composite([{ input: band, left: 0, top: 0 }, { input: logo, left: 1760, top: 900 }])
      .png()
      .toFile(`${OUT}/thumb-${index + 1}.png`);
    console.log(`thumb-${index + 1}.png`);
  }
}

await icon();
await thumbs();
