import { mkdir, writeFile } from 'node:fs/promises';
import { join, dirname } from 'node:path';
import { guideLanguages, languageNames, guideIds, guidePath, guideText, guideNavigation as nav, publicGuides, calculatorCopy as calc } from '../content/public-guides.mjs';
const origin='https://potuzhnodrop.com';
const escape=value=>String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#39;');
export const publicGuideUrls=()=>guideLanguages.flatMap(lang=>guideIds.map(id=>origin+guidePath(id,lang)));

export function renderPublicGuide(id,lang='uk',token='public-guide-1'){
  if(!guideIds.includes(id)||!guideLanguages.includes(lang))throw new Error('Unknown public guide');
  const page=publicGuides[id],t=row=>escape(guideText(row,lang)),canonical=origin+guidePath(id,lang);
  const percent=value=>new Intl.NumberFormat(lang,{maximumFractionDigits:2}).format(value)+'%';
  const calculator=id==='odds'?`<section class="calculator card" id="example" aria-labelledby="calculator-title" data-calculator data-language="${lang}" data-error="${t(calc.error)}">
    <p class="eyebrow">${t(nav.odds)}</p><h2 id="calculator-title">${t(calc.title)}</h2>
    <div class="calculator-inputs"><label>${t(calc.input)}<input id="guideInput" disabled type="number" inputmode="decimal" min="0.01" max="10000000" step="0.01" value="45"></label><label>${t(calc.target)}<input id="guideTarget" disabled type="number" inputmode="decimal" min="0.01" max="10000000" step="0.01" value="67.50"></label><label>${t(calc.attempts)}<input id="guideAttempts" disabled type="number" inputmode="numeric" min="1" max="1000" step="1" value="3"></label></div>
    <p id="guideCalculatorError" role="status" hidden></p><dl class="calculator-results" aria-live="polite" aria-atomic="true"><div><dt>${t(calc.one)}</dt><dd id="guideChance">${percent(60)}</dd></div><div><dt>${t(calc.some)}</dt><dd id="guideSome">${percent(93.6)}</dd></div><div><dt>${t(calc.none)}</dt><dd id="guideNone">${percent(6.4)}</dd></div></dl><div class="chance-track" aria-hidden="true"><span id="guideChanceBar" style="width:60%"></span></div><p class="small">${t(calc.note)}</p>
  </section>`:'';
  const image=page.image?`<figure class="guide-figure"><img src="/assets/guides/${page.image}.jpg" width="1274" height="717" loading="lazy" decoding="async" alt="${t(page.caption)}"><figcaption>${t(page.caption)}</figcaption></figure>`:'';
  const schema={'@context':'https://schema.org','@type':'WebPage',name:guideText(page.title,lang),url:canonical,inLanguage:lang,dateModified:'2026-10-29',isPartOf:{'@type':'WebSite',name:'Потужно Дроп',url:origin+'/'}};
  return `<!doctype html>
<html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="theme-color" content="#080a0f"><meta name="google-adsense-account" content="ca-pub-5100179483730394"><title>${t(page.title)} · Potuzhno Drop</title><meta name="description" content="${t(page.intro)}"><link rel="canonical" href="${canonical}">
${guideLanguages.map(code=>`<link rel="alternate" hreflang="${code}" href="${origin+guidePath(id,code)}">`).join('\n')}<link rel="alternate" hreflang="x-default" href="${origin+guidePath(id)}"><link rel="icon" href="/assets/brand/potuzhno-mark.svg" type="image/svg+xml"><link rel="stylesheet" href="/css/public-guide.css?v=${escape(token)}"><script type="application/ld+json">${JSON.stringify(schema).replaceAll('<','\\u003c')}</script>${id==='odds'?`<script type="module" src="/js/public-guide.js?v=${escape(token)}"></script>`:''}</head>
<body><header class="guide-header"><a class="brand" href="${guidePath('about',lang)}"><img src="/assets/brand/potuzhno-mark.svg" width="42" height="42" alt=""><span>ПОТУЖНО DROP<small>Potuzhno Drop</small></span></a><a class="play" href="${origin}/#hub">${t(nav.play)} <span aria-hidden="true">↗</span></a></header>
<nav class="guide-nav" aria-label="Potuzhno Drop">${guideIds.map(key=>`<a href="${guidePath(key,lang)}" ${key===id?'aria-current="page"':''}>${t(nav[key])}</a>`).join('')}</nav>
<div class="language-nav"><span>${t(nav.language)}</span><nav aria-label="${t(nav.language)}">${guideLanguages.map((code,i)=>`<a href="${guidePath(id,code)}" lang="${code}" hreflang="${code}" ${code===lang?'aria-current="true"':''}>${escape(languageNames[i])}</a>`).join('')}</nav></div>
<main id="main"><section class="guide-hero"><p class="eyebrow">POTUZHNO DROP · ${t(nav[id])}</p><h1>${t(page.title)}</h1><p class="intro">${t(page.intro)}</p><p class="updated">${t(nav.updated)}</p></section><p class="virtual-note">${t(nav.note)}</p>
<nav class="contents" aria-label="${t(nav.contents)}"><strong>${t(nav.contents)}</strong>${page.sections.map(s=>`<a href="#${s.id}">${t(s.title)}</a>`).join('')}${id==='odds'?`<a href="#example">${t(calc.title)}</a>`:''}</nav>
${page.sections.map((s,i)=>`<section class="card" id="${s.id}"><h2>${t(s.title)}</h2>${s.paragraphs.map(p=>`<p>${t(p)}</p>`).join('')}</section>${id==='odds'&&i===1?calculator:''}`).join('\n')}${image}
<aside class="next-guides">${guideIds.filter(key=>key!==id).map(key=>`<a class="card" href="${guidePath(key,lang)}"><span>${t(nav[key])}</span><b aria-hidden="true">→</b></a>`).join('')}</aside>
</main><footer><p>${t(nav.note)}</p><nav><a href="/privacy">${t(nav.privacy)}</a><a href="mailto:iekssex3@gmail.com">${t(nav.contact)}</a><a href="https://t.me/potuzhnodropp" target="_blank" rel="noopener noreferrer">Telegram · @potuzhnodropp ↗</a><a href="${origin}/#hub">${t(nav.play)}</a></nav><small>© 2026 Потужно Дроп · Potuzhno Drop</small></footer></body></html>\n`;
}

export async function buildPublicGuides(outputDir,release){
  for(const lang of guideLanguages)for(const id of guideIds){
    const path=join(outputDir,`${guidePath(id,lang).slice(1)}.html`);
    await mkdir(dirname(path),{recursive:true});
    await writeFile(path,renderPublicGuide(id,lang,`${release.id}-${release.buildId.slice(0,12)}`),'utf8');
  }
}
