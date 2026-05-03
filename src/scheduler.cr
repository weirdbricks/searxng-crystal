class RoundRobinScheduler
  @engines : Array(String)
  @index : Atomic(Int32)
  @lock : Mutex

  def initialize(engines : Array(String))
    @engines = engines
    @index = Atomic(Int32).new(0)
    @lock = Mutex.new
  end

  def next_engine : String
    @lock.synchronize do
      current = @index.get
      next_idx = (current + 1) % @engines.size
      @index.set(next_idx)
      @engines[current]
    end
  end

  def current_engine : String
    @engines[@index.get % @engines.size]
  end
end
