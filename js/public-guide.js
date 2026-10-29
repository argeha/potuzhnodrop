// Educational only: no account, gameplay API, storage, advertising or randomness.
export function calculateGuideOdds(input,target,attempts){
  if(![input,target,attempts].every(Number.isFinite)||input<=0||target<=input||target>10000000
    ||!Number.isInteger(attempts)||attempts<1||attempts>1000)return null;
  const chance=Math.min(80,Math.max(.5,input/target*90))/100;
  const allFail=Math.pow(1-chance,attempts);
  return {chance,allFail,atLeastOne:1-allFail};
}
export function formatGuideProbability(value,language='uk'){
  const format=n=>new Intl.NumberFormat(language,{maximumFractionDigits:2}).format(n)+'%';
  // Finite repeated attempts never become a guarantee, even when floating
  // point arithmetic or display rounding would otherwise show 100% or 0%.
  if(value>=.99995)return '>'+format(99.99);
  if(value<.00005)return '<'+format(.01);
  return format(value*100);
}
if(typeof document!=='undefined'){
  const root=document.querySelector('[data-calculator]');
  if(root){
    const input=document.getElementById('guideInput'),target=document.getElementById('guideTarget'),attempts=document.getElementById('guideAttempts');
    const outputs=['guideChance','guideSome','guideNone'].map(id=>document.getElementById(id));
    const error=document.getElementById('guideCalculatorError'),bar=document.getElementById('guideChanceBar');
    const update=()=>{
      const result=calculateGuideOdds(Number(input.value),Number(target.value),Number(attempts.value));
      error.hidden=Boolean(result);error.textContent=result?'':root.dataset.error;
      [input,target,attempts].forEach(field=>field.setAttribute('aria-invalid',String(!result)));
      outputs.forEach((node,i)=>{node.textContent=result?formatGuideProbability([result.chance,result.atLeastOne,result.allFail][i],root.dataset.language):'—';});
      bar.style.width=result?`${result.chance*100}%`:'0%';
    };
    [input,target,attempts].forEach(field=>{field.disabled=false;field.addEventListener('input',update);});update();
  }
}
