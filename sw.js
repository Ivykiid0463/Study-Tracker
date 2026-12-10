const CACHE_NAME='sa-exam-tracker-v3'
const APP_FILES=[
  './home.html',
  './subjects.html',
  './data/subjects.js',
  './login.html',
  './forgot-password.html',
  './signup.html',
  './profile.html',
  './leaderboard.html',
  './practice.html',
  './community.html',
  './educator.html',
  './past-papers.html',
  './study-tools.html',
  './varsity-applications.html',
  './app-theme.css',
  './app-theme.js',
  './app-supabase.js',
  './supabase-config.js'
]
self.addEventListener('install',event=>{
  event.waitUntil((async()=>{
    const cache=await caches.open(CACHE_NAME)
    await Promise.all(APP_FILES.map(async file=>{
      try{
        const response=await fetch(file,{cache:'reload'})
        if(response.ok)await cache.put(file,response)
      }catch{}
    }))
    await self.skipWaiting()
  })())
})
self.addEventListener('activate',event=>{
  event.waitUntil((async()=>{
    const names=await caches.keys()
    await Promise.all(names.filter(name=>name.startsWith('sa-exam-tracker-')&&name!==CACHE_NAME).map(name=>caches.delete(name)))
    await self.clients.claim()
  })())
})
self.addEventListener('fetch',event=>{
  const request=event.request
  if(request.method!=='GET'||new URL(request.url).origin!==self.location.origin||/\.pdf$/i.test(new URL(request.url).pathname))return
  event.respondWith((async()=>{
    const cached=await caches.match(request,{ignoreSearch:true})
    if(cached)return cached
    try{
      const response=await fetch(request)
      if(response.ok){const cache=await caches.open(CACHE_NAME);cache.put(request,response.clone())}
      return response
    }catch(error){
      if(request.mode==='navigate')return caches.match('./home.html')
      throw error
    }
  })())
})
