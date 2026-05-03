require "toml"

class Config
  property server : ServerConfig
  property cache : CacheConfig
  property engines : EnginesConfig

  def self.load(path : String = "config.toml") : Config
    unless File.exists?(path)
      raise "Config file not found: #{path}"
    end

    toml = TOML.parse(File.read(path))
    config = new
    config.parse(toml)
    config
  end

  private def initialize
    @server = ServerConfig.new
    @cache = CacheConfig.new
    @engines = EnginesConfig.new
  end

  def parse(toml : TOML::Table) : Nil
    if server_config = toml["server"]?.try(&.as_h?)
      @server = ServerConfig.from_toml(server_config)
    end

    if cache_config = toml["cache"]?.try(&.as_h?)
      @cache = CacheConfig.from_toml(cache_config)
    end

    if engines_config = toml["engines"]?.try(&.as_h?)
      @engines = EnginesConfig.from_toml(engines_config)
    end
  end
end

class ServerConfig
  property host : String = "0.0.0.0"
  property port : Int32 = 8080

  def self.from_toml(table : Hash(String, TOML::Any)) : self
    config = new
    config.host = table["host"]?.try(&.as_s) || "0.0.0.0"
    config.port = table["port"]?.try(&.as_i.to_i32) || 8080
    config
  end
end

class CacheConfig
  property enabled : Bool = true
  property ttl_seconds : Int32 = 300
  property max_entries : Int32 = 500

  def self.from_toml(table : Hash(String, TOML::Any)) : self
    config = new
    config.enabled = table["enabled"]?.try(&.as_bool) || true
    config.ttl_seconds = table["ttl_seconds"]?.try(&.as_i.to_i32) || 300
    config.max_entries = table["max_entries"]?.try(&.as_i.to_i32) || 500
    config
  end
end

class EnginesConfig
  property enabled : Array(String) = %w[duckduckgo bing google qwant startpage]

  def self.from_toml(table : Hash(String, TOML::Any)) : self
    config = new
    if engines = table["enabled"]?.try(&.as_a?)
      config.enabled = engines.map(&.as_s)
    end
    config
  end
end
