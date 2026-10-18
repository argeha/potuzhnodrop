import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const res = 'android/app/src/main/res/';
const manifest = read('android/app/src/main/AndroidManifest.xml');
assert.match(manifest, /android:icon="@mipmap\/ic_launcher"/);
assert.match(manifest, /android:roundIcon="@mipmap\/ic_launcher_round"/);
assert.match(read(`${res}values/styles.xml`), /windowSplashScreenAnimatedIcon">@mipmap\/ic_launcher</);
const brandPath = read('assets/brand/potuzhno-mark.svg').match(/<path\b[^>]*\bd="([^"]+)"/)[1];
for (const version of [26, 33]) {
  for (const name of ['ic_launcher', 'ic_launcher_round']) {
    const icon = read(`${res}mipmap-anydpi-v${version}/${name}.xml`);
    assert.match(icon, /<adaptive-icon/);
    assert.match(icon, /@drawable\/potuzhno_icon_background/);
    assert.match(icon, /@drawable\/potuzhno_icon_foreground/);
    if (version === 33) assert.match(icon, /<monochrome android:drawable="@drawable\/potuzhno_icon_monochrome"/);
  }
}
for (const layer of ['foreground', 'monochrome']) {
  const vector = read(`${res}drawable/potuzhno_icon_${layer}.xml`);
  assert.ok(vector.includes(`android:pathData="${brandPath}"`), 'Preserve the original P silhouette');
  assert.match(vector, /android:viewportWidth="108" android:viewportHeight="108"/);
  assert.match(vector, /android:scaleX="1\.1" android:scaleY="1\.1"/);
  assert.match(vector, /android:translateX="16\.05" android:translateY="18\.8"/);
  assert.match(vector, /android:fillType="evenOdd"/);
  assert.doesNotMatch(vector, /strokeColor|<clip-path/, 'No pre-applied mask or tiny perimeter rings');
}
// Original mark bounds x=10..59, y=7..57, transformed into the 66dp safe zone.
for (const value of [16.05 + 10 * 1.1, 18.8 + 7 * 1.1, 16.05 + 59 * 1.1, 18.8 + 57 * 1.1]) {
  assert.ok(value >= 21 && value <= 87, 'Keep the P away from OEM mask edges');
}
function png(path, width, height, colorType = 6) {
  const bytes = readFileSync(new URL(`../${path}`, import.meta.url));
  assert.equal(bytes.subarray(0, 8).toString('hex'), '89504e470d0a1a0a', path);
  assert.equal(bytes.readUInt32BE(16), width, path);
  assert.equal(bytes.readUInt32BE(20), height, path);
  assert.equal(bytes[24], 8, '8-bit channels');
  assert.equal(bytes[25], colorType, path);
  return bytes;
}
for (const [density, size] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) {
  for (const name of ['ic_launcher', 'ic_launcher_round']) png(`${res}mipmap-${density}/${name}.png`, size, size);
  const fg = Math.round(size * 108 / 48);
  png(`${res}mipmap-${density}/ic_launcher_foreground.png`, fg, fg);
}
assert.ok(png('mobile/google-play/uk-UA/app-icon-512-v2.png', 512, 512).length <= 1024 * 1024);
png('mobile/google-play/uk-UA/feature-graphic-1024x500-v3.png', 1024, 500, 2);
console.log('Android branding passed: legacy/adaptive/themed icons, original P, safe zone and Play image dimensions.');
