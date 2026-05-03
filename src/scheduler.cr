class RoundRobinScheduler
  @engines : Array(String)
  @index : Int32
  @lock : Mutex

  def initialize(engines : Array(String))
    @engines = engines
    @index = 0
    @lock = Mutex.new
  end

  def next_engine : String
    @lock.synchronize do
      current = @index
      @index = (current + 1) % @engines.size
      @engines[current]
    end
  end

  def current_engine : String
    @lock.synchronize { @engines[@index] }
  end
end
