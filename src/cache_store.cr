require "cache"
require "digest/sha256"

class CacheStore
  @store : Cache::Store(String)?
  @enabled : Bool
  @max_entries : Int32
  @entry_count : Atomic(Int32)

  def initialize(enabled : Bool, ttl_seconds : Int32, max_entries : Int32)
    @enabled = enabled
    @max_entries = max_entries
    @entry_count = Atomic(Int32).new(0)

    if enabled
      @store = Cache::MemoryStore(String).new(expires_in: ttl_seconds.seconds)
    end
  end

  def fetch(key : String, &block : -> String) : String
    unless @enabled
      return yield
    end

    store = @store.not_nil!

    if cached = store.read(key)
      return cached
    end

    result = yield

    if @entry_count.get >= @max_entries
      store.clear
      @entry_count.set(0)
    end

    store.write(key, result)
    @entry_count.add(1)

    result
  end

  def clear : Nil
    @store.try(&.clear)
    @entry_count.set(0)
  end

  private def cache_key(query : String, lang : String = "en", safesearch : Int32 = 1, pageno : Int32 = 1) : String
    key_str = "#{query}|#{lang}|#{safesearch}|#{pageno}"
    Digest::SHA256.hexdigest(key_str)
  end

  def self.make_key(query : String, lang : String = "en", safesearch : Int32 = 1, pageno : Int32 = 1) : String
    key_str = "#{query}|#{lang}|#{safesearch}|#{pageno}"
    Digest::SHA256.hexdigest(key_str)
  end
end
