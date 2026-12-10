# frozen_string_literal: true

module RR003
  # Each caller owns its observations. The controller opens the gate after
  # every caller is waiting and uses the last caller's actual completion time.
  def self.group(callers, requests, operation, values, expected)
    mutex = Mutex.new
    changed = ConditionVariable.new
    ready = 0
    released = false
    threads = Array.new(callers) do
      Thread.new do
        mutex.synchronize do
          ready += 1
          changed.broadcast
          changed.wait(mutex) until released
        end
        samples = Array.new(requests / callers) { measure(operation, values, expected) }
        [ samples, clock ]
      end
    end
    start = mutex.synchronize do
      changed.wait(mutex) until ready == callers
      now = clock
      released = true
      changed.broadcast
      now
    end
    results = threads.map(&:value)
    [ results.flat_map(&:first), results.map(&:last).max - start ]
  end

  def self.measure(operation, values, expected)
    start = clock
    result = operation.call(values)
    duration = clock - start
    raise "result differs from oracle" unless result == expected

    duration
  end
end
