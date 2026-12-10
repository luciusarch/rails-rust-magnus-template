# frozen_string_literal: true

require "json"
require_relative "pure_ruby"
require_relative "concurrency"
require_relative "native_ffi"

mode, path, count, expected, warmups, samples, callers, extension = ARGV
data = File.binread(path)
raise "fixture length mismatch" unless data.bytesize == Integer(count) * 8

values = data.unpack("q<*").freeze
expected, warmups, samples, callers = [ expected, warmups, samples, callers ].map { |value| Integer(value) }
operation = case mode
when "ruby_kernel" then RR003.method(:kernel)
when "ruby_api" then RR003.method(:api)
else RR003.native(mode, extension)
end
before = RR003.linux_threads
gc_before = GC.stat
group_wall = nil

if ENV["RR003_PROFILE_SECONDS"]
  require_relative "sample_stacks"
  deadline = RR003.clock + Integer(ENV.fetch("RR003_PROFILE_SECONDS")) * 1_000_000_000
  operations = 0
  stack_summary = nil
  RR003.sample_stacks(Thread.current, 0.01) do |summary|
    stack_summary = summary
    while RR003.clock < deadline
      RR003.measure(operation, values, expected)
      operations += 1
      Thread.pass if (operations % 128).zero?
    end
  end
  puts JSON.generate(result: expected.to_s, operations: operations, gc: { before: gc_before, after: GC.stat },
                     ruby_stacks: stack_summary)
  exit
elsif ENV["RR003_CONCURRENT"] == "1"
  warmup_samples = Array.new(warmups) { RR003.group(callers, callers, operation, values, expected).first }.flatten
  observations, group_wall = RR003.group(callers, samples, operation, values, expected)
else
  warmup_samples = Array.new(warmups) { RR003.measure(operation, values, expected) }
  observations = Array.new(samples) { RR003.measure(operation, values, expected) }
end

new_threads = RR003.linux_threads.reject { |id, _| before.key?(id) }.values.compact.sort
effective, method = case mode
when "gvl_held", "gvl_released"
  [ RustCore::BenchmarkHooks.threads, "rayon-api-and-linux-thread-delta" ]
when "ffi"
  [ new_threads.empty? ? nil : new_threads.size, "linux-thread-delta" ]
else
  [ 1, "serial" ]
end

puts JSON.generate(
  warmup_ns: warmup_samples, samples_ns: observations, group_wall_ns: group_wall,
  result: expected.to_s, effective_threads: effective, worker_verification: method,
  new_thread_names: new_threads, binary_sha256: extension && Digest::SHA256.file(extension).hexdigest,
  gc: { before: gc_before, after: GC.stat }
)
