(() => {
  const key='sa_exam_theme'
  const themes=['mono-dark','mono-light','blue-yellow','yellow-blue','pink-white','white-pink','green-white','white-green']
  let saved='mono-dark'
  try{saved=localStorage.getItem(key)||'dark'}catch{}
  const legacy={dark:'mono-dark',light:'mono-light'}
  const initial=legacy[saved]|| (themes.includes(saved)?saved:'mono-dark')
  document.documentElement.dataset.theme=initial
  window.setAppTheme=theme=>{
    const next=themes.includes(theme)?theme:'mono-dark'
    document.documentElement.dataset.theme=next
    try{localStorage.setItem(key,next)}catch{}
    window.dispatchEvent(new CustomEvent('sa-exam-theme-change',{detail:{theme:next}}))
    return next
  }
  if('serviceWorker'in navigator&&(location.protocol==='https:'||location.hostname==='localhost'||location.hostname==='127.0.0.1')){
    window.addEventListener('load',()=>navigator.serviceWorker.register('./sw.js').catch(()=>{}))
  }
})()
