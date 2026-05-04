require "marionette"

# Holds a single shared headless Firefox session for all Marionette-based engines.
# Lazy-initialised on first use; engines serialize access via the internal mutex.
class BrowserSession
  @@session : Marionette::Session? = nil
  @@mutex = Mutex.new

  def self.with_session(& : Marionette::Session -> T) : T? forall T
    @@mutex.synchronize do
      session = @@session ||= start
      yield session
    end
  rescue ex
    Log.error { "BrowserSession error: #{ex.message}" }
    @@session = nil
    nil
  end

  def self.stop : Nil
    @@mutex.synchronize do
      @@session.try { |s| spawn { s.stop } }
      @@session = nil
    end
  rescue
  end

  private def self.start : Marionette::Session
    Log.info { "Starting headless Firefox session" }
    env = ENV.to_h.merge({"MOZ_HEADLESS" => "1"})
    Marionette::WebDriver.create_session(:firefox, env: env)
  end
end
