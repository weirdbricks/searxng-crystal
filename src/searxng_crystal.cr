require "log"

require "./result"
require "./config"
require "./cache_store"
require "./scheduler"
require "./engines/base"
require "./engines/duckduckgo"
require "./engines/bing"
require "./engines/qwant"
require "./engines/google"
require "./engines/startpage"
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
  engines << QwantEngine.new if config.engines.enabled.includes?("qwant")
  engines << GoogleEngine.new if config.engines.enabled.includes?("google")
  engines << StartpageEngine.new if config.engines.enabled.includes?("startpage")

  if engines.empty?
    Log.error { "No engines configured" }
    exit 1
  end

  Log.info { "Enabled engines: #{engines.map(&.name).join(", ")}" }
  Log.info { "Cache: #{config.cache.enabled ? "enabled (#{config.cache.ttl_seconds}s TTL, max #{config.cache.max_entries} entries)" : "disabled"}" }

  server = SearchServer.new(config.server, cache, engines)
  server.start
end

main
