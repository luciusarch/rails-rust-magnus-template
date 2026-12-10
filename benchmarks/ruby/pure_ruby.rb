# frozen_string_literal: true

module RR003
  MAX = (1 << 63) - 1
  OVERFLOW = "sum of squares exceeds the signed 64-bit integer range"

  def self.kernel(values)
    total = 0
    values.each do |value|
      square = value * value
      raise RangeError, OVERFLOW if square > MAX

      total += square
      raise RangeError, OVERFLOW if total > MAX
    end
    total
  end

  def self.api(values)
    raise TypeError, "expected an Array of Integers" unless Array === values

    values.each do |value|
      raise TypeError, "expected all Array elements to be Integers" unless Integer === value
      raise RangeError, "integer element is outside signed 64-bit range" unless (-MAX - 1..MAX).cover?(value)
    end
    kernel(values)
  end

  def self.clock
    Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
  end
end
