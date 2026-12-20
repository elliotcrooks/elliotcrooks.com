/* Light / dark theme. Dark is the default; the choice is kept in localStorage.
   Case pages stay dark for now (their figures are drawn for a dark ground). */
(function(){
  var d=document.documentElement, k='ec_theme';
  var locked=/^\/cases\/\d/.test(location.pathname);
  var t=null; try{t=localStorage.getItem(k)}catch(e){}
  if(!locked && t==='light') d.setAttribute('data-theme','light');
  if(locked) return;
  function label(){return d.getAttribute('data-theme')==='light'?'Dark mode':'Light mode'}
  function make(cls){
    var b=document.createElement('button'); b.type='button'; b.className='theme-tog '+cls;
    b.textContent=label();
    b.setAttribute('aria-label','Switch to '+label().toLowerCase());
    b.addEventListener('click',function(){
      var light=d.getAttribute('data-theme')!=='light';
      if(light) d.setAttribute('data-theme','light'); else d.removeAttribute('data-theme');
      try{localStorage.setItem(k,light?'light':'dark')}catch(e){}
      document.querySelectorAll('.theme-tog').forEach(function(x){x.textContent=label();x.setAttribute('aria-label','Switch to '+label().toLowerCase())});
    });
    return b;
  }
  document.addEventListener('DOMContentLoaded',function(){
    var ul=document.querySelector('.nlinks');
    if(ul){var li=document.createElement('li'); li.appendChild(make('in-nav')); ul.appendChild(li);}
    var dr=document.querySelector('.drawer');
    if(dr){dr.insertBefore(make('in-drawer'), dr.querySelector('.drawer-foot'));}
  });
})();
