# frozen_string_literal: true

require "json"
require "rails_helper"
require_relative "support/subprocess_watchdog"

RSpec.describe "RR-002 Production Concurrency & Bounded Stress Suite" do
  let(:production_so) { Rails.root.join("lib/rust_core/rust_core.so").to_s }

  before do
    expect(File.exist?(production_so)).to be(true), "Missing production build #{production_so}; run rake compile"
  end

  [ 2, 4, 8, 16 ].each_with_index do |caller_count, idx|
    scenario_id = format("RR2-ST-%03d", idx + 1)

    it "#{scenario_id}: executes #{caller_count} concurrent Ruby callers without deadlock or corruption" do
      script = <<~RUBY
        require "json"
        require #{production_so.inspect}

        raise "TestHooks leaked into production" if RustCore.const_defined?(:TestHooks)

        callers = #{caller_count}
        iterations = 10
        dataset = (1..1_000).to_a.freeze
        expected = 333_833_500

        threads = Array.new(callers) do
          Thread.new do
            iterations.times do
              actual = RustCore.parallel_sum_of_squares(dataset)
              raise "mismatch: \#{actual}" unless actual == expected
            end
            iterations
          end
        end

        total_ops = threads.sum(&:value)
        puts JSON.generate(callers: callers, total_ops: total_ops)
      RUBY

      res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 20)
      expect(res.success?).to be(true), "stderr: #{res.stderr}"

      data = JSON.parse(res.stdout)
      expect(data["callers"]).to eq(caller_count)
      expect(data["total_ops"]).to eq(caller_count * 10)
    end
  end

  it "RR2-ST-005: executes accurately in isolated subprocess with RAYON_NUM_THREADS=1" do
    script = <<~RUBY
      require "json"
      require #{production_so.inspect}

      dataset = (1..2_000).to_a.freeze
      expected = dataset.sum { |n| n * n }
      actual = RustCore.parallel_sum_of_squares(dataset)
      raise "mismatch" unless actual == expected

      puts JSON.generate(actual: actual, expected: expected, rayon_threads: ENV["RAYON_NUM_THREADS"])
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(
      script,
      env: { "RAYON_NUM_THREADS" => "1" },
      timeout_seconds: 15
    )
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["actual"]).to eq(data["expected"])
    expect(data["rayon_threads"]).to eq("1")
  end

  it "RR2-ST-006: executes accurately in separate subprocesses with RAYON_NUM_THREADS=2, 4, 8" do
    [ 2, 4, 8 ].each do |worker_count|
      script = <<~RUBY
        require "json"
        require #{production_so.inspect}

        dataset = (-1_000..1_000).to_a.freeze
        expected = dataset.sum { |n| n * n }
        threads = Array.new(4) do
          Thread.new do
            5.times do
              actual = RustCore.parallel_sum_of_squares(dataset)
              raise "mismatch" unless actual == expected
            end
          end
        end
        threads.each(&:join)
        puts JSON.generate(rayon_threads: ENV["RAYON_NUM_THREADS"], expected: expected)
      RUBY

      res = SubprocessWatchdog.run_ruby_subprocess(
        script,
        env: { "RAYON_NUM_THREADS" => worker_count.to_s },
        timeout_seconds: 15
      )
      expect(res.success?).to be(true), "RAYON_NUM_THREADS=#{worker_count} stderr: #{res.stderr}"
    end
  end

  it "RR2-ST-007: isolates valid, TypeError, and deterministic RangeError outcomes across concurrent Ruby threads" do
    script = <<~RUBY
      require "json"
      require #{production_so.inspect}

      valid_dataset = (1..500).to_a.freeze
      valid_expected = valid_dataset.sum { |n| n * n }
      overflow_msg = "sum of squares exceeds the signed 64-bit integer range"

      counts = { valid: 0, type_error: 0, range_error: 0 }
      lock = Mutex.new

      threads = Array.new(8) do |tid|
        Thread.new do
          20.times do |iter|
            case (tid + iter) % 3
            when 0
              val = RustCore.parallel_sum_of_squares(valid_dataset)
              raise "unexpected sum \#{val}" unless val == valid_expected
              lock.synchronize { counts[:valid] += 1 }
            when 1
              begin
                RustCore.parallel_sum_of_squares([ 1, 2.5 ])
                raise "expected TypeError"
              rescue TypeError
                lock.synchronize { counts[:type_error] += 1 }
              end
            else
              begin
                RustCore.parallel_sum_of_squares([ 3_037_000_500, 2_147_483_648, 2_147_483_648 ])
                raise "expected RangeError"
              rescue RangeError => e
                raise "unexpected message: \#{e.message}" unless e.message == overflow_msg
                lock.synchronize { counts[:range_error] += 1 }
              end
            end
          end
        end
      end

      threads.each(&:join)
      puts JSON.generate(counts)
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 20)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["valid"] + data["type_error"] + data["range_error"]).to eq(160)
    expect(data["valid"]).to be > 0
    expect(data["type_error"]).to be > 0
    expect(data["range_error"]).to be > 0
  end

  it "RR2-ST-008: completes concurrent GC.start, GC.compact, allocations, and 8 native callers safely" do
    script = <<~RUBY
      require "json"
      require #{production_so.inspect}

      dataset = (1..2_000).to_a.freeze
      expected = dataset.sum { |n| n * n }
      compact_supported = GC.respond_to?(:compact)
      stop_gc = false

      gc_thread = Thread.new do
        cycles = 0
        until stop_gc
          junk = Array.new(200) { |i| "junk-\#{cycles}-\#{i}" }
          junk.clear
          GC.start
          GC.compact if compact_supported && (cycles % 3).zero?
          cycles += 1
        end
        cycles
      end

      workers = Array.new(8) do
        Thread.new do
          15.times do
            actual = RustCore.parallel_sum_of_squares(dataset)
            raise "mismatch" unless actual == expected
          end
          15
        end
      end

      ops = workers.sum(&:value)
      stop_gc = true
      gc_cycles = gc_thread.value

      puts JSON.generate(ops: ops, gc_cycles: gc_cycles, compact_supported: compact_supported)
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 25)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["ops"]).to eq(120)
    expect(data["gc_cycles"]).to be >= 1
  end

  it "RR2-ST-010: executes bounded deterministic high-concurrency soak under OS watchdog" do
    script = <<~RUBY
      require "json"
      require #{production_so.inspect}

      seed = 0x5252_3030_325F_534F
      rng = Random.new(seed)
      dataset = Array.new(4_096) { rng.rand(-50_000..50_000) }.freeze
      expected = dataset.sum { |n| n * n }
      overflow_msg = "sum of squares exceeds the signed 64-bit integer range"

      callers = 8
      iterations = 25
      completed = 0
      lock = Mutex.new

      threads = Array.new(callers) do |tid|
        Thread.new do
          iterations.times do |i|
            if ((tid + i) % 10).zero?
              begin
                RustCore.parallel_sum_of_squares([ 3_037_000_500, 1, 2 ])
                raise "expected RangeError"
              rescue RangeError => e
                raise "unexpected overflow message: \#{e.message}" unless e.message == overflow_msg
              end
            else
              actual = RustCore.parallel_sum_of_squares(dataset)
              raise "soak mismatch" unless actual == expected
            end
            GC.start if (i % 12).zero? && tid.zero?
            lock.synchronize { completed += 1 }
          end
        end
      end

      threads.each(&:join)
      puts JSON.generate(
        seed: seed,
        dataset_size: dataset.size,
        callers: callers,
        iterations: iterations,
        completed_ops: completed
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 30)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["completed_ops"]).to eq(200)
  end
end
