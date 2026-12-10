# frozen_string_literal: true

module RR003
  def self.sample_stacks(target, interval)
    summary = { interval_seconds: interval, attempted: 0, usable: 0, frames: Hash.new(0),
                limitations: [ "GVL-biased Ruby frames only. Native stacks are unavailable." ] }
    sampler = Thread.new do
      loop do
        sleep interval
        break if Thread.current[:finished]

        summary[:attempted] += 1
        frames = target.backtrace_locations
        next if frames.nil? || frames.empty?

        summary[:usable] += 1
        summary[:frames][frames.map(&:base_label).join(";")] += 1
      end
    end
    yield summary
  ensure
    if sampler
      sampler[:finished] = true
      sampler.join
    end
  end
end
