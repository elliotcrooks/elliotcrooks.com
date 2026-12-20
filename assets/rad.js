/* Scan viewer: blind first, then "Show findings" reveals numbered marks. Labels come from data attributes so French pages can reuse it. */
(function(){
  document.querySelectorAll('.scan').forEach(function(f){
    var b=f.querySelector('.scan-tog'); if(!b) return;
    var on=b.dataset.on||'Hide findings', off=b.dataset.off||'Show findings';
    b.textContent=off; b.setAttribute('aria-pressed','false');
    b.addEventListener('click',function(){
      var s=f.classList.toggle('shown');
      b.setAttribute('aria-pressed',String(s)); b.textContent=s?on:off;
    });
  });
})();
