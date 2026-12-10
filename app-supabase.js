(() => {
  let client

  function getClient() {
    if (client) return client
    const config = window.SA_SUPABASE_CONFIG
    if (!config?.url || !config?.anonKey) {
      throw new Error('Supabase is not configured. Add your project URL and anon key to supabase-config.js.')
    }
    if (!window.supabase?.createClient) {
      throw new Error('Supabase could not be loaded. Check your internet connection and reload.')
    }
    client = window.supabase.createClient(config.url, config.anonKey)
    return client
  }

  window.SAExamSupabase = { getClient }
})()
