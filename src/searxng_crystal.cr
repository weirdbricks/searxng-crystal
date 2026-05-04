require "log"

require "./result"
require "./config"
require "./cache_store"
require "./scheduler"
require "./engines/base"
require "./engines/duckduckgo"
require "./engines/bing"
require "./engines/startpage"
require "./engines/brave"
require "./engines/mojeek"
require "./engines/yahoo"
require "./browser_session"
require "./engines/bing_marionette"
require "./server"

Log.setup_from_env

def main
  config = Config.load("config.toml")

  cache = CacheStore.new(
    config.cache.enabled,
    config.cache.ttl_seconds,
    config.cache.max_entries
  )

  engines = [] of Engine
  engines << DuckDuckGoEngine.new if config.engines.enabled.includes?("duckduckgo")
  engines << BingEngine.new if config.engines.enabled.includes?("bing")
  engines << StartpageEngine.new if config.engines.enabled.includes?("startpage")
  engines << BraveEngine.new if config.engines.enabled.includes?("brave")
  engines << MojeekEngine.new if config.engines.enabled.includes?("mojeek")
  engines << YahooEngine.new if config.engines.enabled.includes?("yahoo")
  engines << BingMarionetteEngine.new if config.engines.enabled.includes?("bing_marionette")

  if engines.empty?
    Log.error { "No engines configured" }
    exit 1
  end

  Log.info { "Enabled engines: #{engines.map(&.name).join(", ")}" }
  Log.info { "Cache: #{config.cache.enabled ? "enabled (#{config.cache.ttl_seconds}s TTL, max #{config.cache.max_entries} entries)" : "disabled"}" }

  at_exit { BrowserSession.stop }

  server = SearchServer.new(config.server, cache, engines)
  server.start
end

main
