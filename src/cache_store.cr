require "cache"
require "digest/sha256"

class CacheStore
  @store : Cache::Store(String)?
  @enabled : Bool
  @ttl : Time::Span
  @max_entries : Int32
  # Tracks write times so we can count only live (non-expired) entries
  @write_times : Hash(String, Time)
  @lock : Mutex

  def initialize(enabled : Bool, ttl_seconds : Int32, max_entries : Int32)
    @enabled = enabled
    @ttl = ttl_seconds.seconds
    @max_entries = max_entries
    @write_times = {} of String => Time
    @lock = Mutex.new

    if enabled
      @store = Cache::MemoryStore(String).new(expires_in: @ttl)
    end
  end

  def fetch(key : String, &block : -> String) : String
    unless @enabled
      Log.debug { "Cache DISABLED" }
      return yield
    end

    store = @store.not_nil!

    if cached = store.read(key)
      Log.debug { "Cache HIT: #{key[0..15]}..." }
      return cached
    end

    Log.debug { "Cache MISS: #{key[0..15]}..." }
    result = yield

    @lock.synchronize do
      prune_expired
      if @write_times.size >= @max_entries
        # Evict the oldest single entry rather than nuking everything
        oldest_key = @write_times.min_by { |_, t| t }[0]
        store.delete(oldest_key)
        @write_times.delete(oldest_key)
        Log.debug { "Cache evicted oldest entry (size=#{@max_entries})" }
      end
      store.write(key, result)
      @write_times[key] = Time.utc
    end

    result
  end

  def clear : Nil
    @lock.synchronize do
      @store.try(&.clear)
      @write_times.clear
    end
  end

  def self.make_key(query : String, count : Int32) : String
    Digest::SHA256.hexdigest("#{query}|#{count}")
  end

  private def prune_expired : Nil
    cutoff = Time.utc - @ttl
    @write_times.reject! { |_, t| t < cutoff }
  end
end
