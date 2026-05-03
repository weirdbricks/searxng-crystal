require "log"

require "./result"
require "./config"
require "./cache_store"
require "./scheduler"
require "./engines/base"
require "./engines/duckduckgo"
require "./engines/qwant"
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
  engines << QwantEngine.new if config.engines.enabled.includes?("qwant")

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
