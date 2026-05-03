abstract class Engine
  @suspend_until : Time? = nil
  @lock : Mutex = Mutex.new

  abstract def name : String
  abstract def search(query : String, count : Int32) : Array(SearchResult)?

  def suspended? : Bool
    @lock.synchronize do
      if suspend_time = @suspend_until
        if Time.utc < suspend_time
          return true
        else
          @suspend_until = nil
        end
      end
      false
    end
  end

  def suspend(duration : Time::Span = 1.hour) : Nil
    @lock.synchronize do
      @suspend_until = Time.utc + duration
    end
  end

  def resume : Nil
    @lock.synchronize do
      @suspend_until = nil
    end
  end
end
