# frozen_string_literal: true

require "json"
require "rails_helper"
require_relative "support/subprocess_watchdog"

RSpec.describe "RR-002 Native Callback Panic Containment & Ruby Interrupt Policy" do
  let(:test_hooks_so) { Rails.root.join("tmp/rr002_test_hooks/rust_core.so").to_s }

  def expect_ruby_fatal_subprocess(result, panic_message:, method_name:)
    expect(result.timed_out).to be(false)
    expect(result.termsig).to be_nil
    expect(result.exitstatus).to be > 0

    expect(result.stderr).to include("panicked at")
    expect(result.stderr).to include(panic_message)
    ruby_fatal_lines = result.stderr.lines.select { |line| line.include?("fatal") }
    expect(ruby_fatal_lines.join).to include(method_name)
  end

  before do
    expect(File.exist?(test_hooks_so)).to be(true), "Missing isolated build #{test_hooks_so}; run script/build_rr002_test_hooks.rb"
  end

  it "RR2-IT-020: distinguishes an interrupt delivered before native method entry" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      class PendingInterruptError < StandardError; end

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      raised_class = nil
      raised_message = nil
      ready = Queue.new
      proceed = Queue.new

      worker = Thread.new do
        begin
          Thread.handle_interrupt(PendingInterruptError => :never) do
            ready << true
            proceed.pop
          end

          RustCore::TestHooks.probe_without_gvl(gen, 2000)
        rescue PendingInterruptError => e
          raised_class = e.class.name
          raised_message = e.message
        end
      end

      ready.pop
      worker.raise(PendingInterruptError, "queued before GVL release")
      proceed << true
      worker.join(5) || raise("worker hung")

      puts JSON.generate(
        raised_class: raised_class,
        raised_message: raised_message,
        entered: RustCore::TestHooks.entered?(gen),
        callback_state_counts: RustCore::TestHooks.callback_state_counts,
        drop_count: RustCore::TestHooks.drop_count,
        recovery_sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ])
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["raised_class"]).to eq("PendingInterruptError")
    expect(data["raised_message"]).to eq("queued before GVL release")
    expect(data["entered"]).to be(false)
    expect(data["callback_state_counts"]).to eq([ 0, 0, 0, 0 ])
    expect(data["drop_count"]).to eq(0)
    expect(data["recovery_sum"]).to eq(30)
  end

  it "RR2-REG-009: repeatedly cleans initialized native state when a pending interrupt skips the callback" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      class PendingNativeInterruptError < StandardError; end

      RustCore::TestHooks.reset_counters
      repetitions = 24
      evidence = []
      failures = []

      repetitions.times do
        RustCore::TestHooks.reset_counters
        gen = RustCore::TestHooks.begin_probe
        raised_class = nil
        raised_message = nil
        ready = Queue.new
        proceed = Queue.new

        worker = Thread.new do
          Thread.handle_interrupt(PendingNativeInterruptError => :never) do
            ready << true
            proceed.pop
            begin
              Thread.handle_interrupt(PendingNativeInterruptError => :immediate) do
                RustCore::TestHooks.probe_without_gvl(gen, 2000)
              end
            rescue PendingNativeInterruptError => error
              raised_class = error.class.name
              raised_message = error.message
            end
          end
        end

        ready.pop
        worker.raise(PendingNativeInterruptError, "queued for protected native call")
        proceed << true
        worker.join(5) || raise("worker hung")

        callback_state_counts = RustCore::TestHooks.callback_state_counts
        dropped = RustCore::TestHooks.drop_count
        result = {
          generation: gen,
          raised_class: raised_class,
          raised_message: raised_message,
          entered: RustCore::TestHooks.entered?(gen),
          callback_state_counts: callback_state_counts,
          drop_count: dropped
        }
        expected = {
          raised_class: "PendingNativeInterruptError",
          raised_message: "queued for protected native call",
          entered: false,
          callback_state_counts: [ 1, 1, 1, 0 ],
          drop_count: 1
        }
        failures << result unless result.reject { |key, _| key == :generation } == expected
        evidence << result
      end

      recovery_sum = RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ])
      puts JSON.generate(
        repetitions: repetitions,
        evidence: evidence,
        failures: failures,
        recovery_sum: recovery_sum
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["repetitions"]).to eq(24)
    expect(data["evidence"].length).to eq(24)
    expect(data["failures"]).to eq([])
    expect(data["recovery_sum"]).to eq(30)
    expect(data["evidence"].map { |cycle| cycle["callback_state_counts"] }.uniq).to eq([ [ 1, 1, 1, 0 ] ])
    expect(data["evidence"].map { |cycle| cycle["drop_count"] }).to all(eq(1))
  end

  it "RR2-IT-021: delivers Thread#raise after native completion and GVL reacquisition with clean cleanup" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      class InFlightInterruptError < StandardError; end

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      raised_message = nil

      worker = Thread.new do
        begin
          RustCore::TestHooks.probe_without_gvl(gen, 2000)
        rescue InFlightInterruptError => e
          raised_message = e.message
        end
      end

      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
      Thread.pass until RustCore::TestHooks.entered?(gen) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      raise "worker never entered no-GVL interval" unless RustCore::TestHooks.entered?(gen)

      worker.raise(InFlightInterruptError, "raised during no-GVL")
      RustCore::TestHooks.acknowledge_progress(gen)
      worker.join(5) || raise("worker hung")

      puts JSON.generate(
        raised_message: raised_message,
        drop_count: RustCore::TestHooks.drop_count,
        recovery_sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ])
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["raised_message"]).to eq("raised during no-GVL")
    expect(data["drop_count"]).to eq(1)
    expect(data["recovery_sum"]).to eq(30)
  end

  it "RR2-IT-022: handles Thread#kill cleanly and honors Thread.handle_interrupt(:never) masking" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      class MaskedInterruptError < StandardError; end

      # Part 1: Thread#kill cleanup
      RustCore::TestHooks.reset_counters
      gen_kill = RustCore::TestHooks.begin_probe
      victim = Thread.new { RustCore::TestHooks.probe_without_gvl(gen_kill, 2000) }
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
      Thread.pass until RustCore::TestHooks.entered?(gen_kill) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      victim.kill
      RustCore::TestHooks.acknowledge_progress(gen_kill)
      victim.join(5) || raise("killed thread hung")
      kill_drop_count = RustCore::TestHooks.drop_count

      # Part 2: Masked interrupt during native execution
      RustCore::TestHooks.reset_counters
      gen_mask = RustCore::TestHooks.begin_probe
      masked_probe_result = nil
      delivered_after_unmask = false

      masked_thread = Thread.new do
        begin
          Thread.handle_interrupt(MaskedInterruptError => :never) do
            masked_probe_result = RustCore::TestHooks.probe_without_gvl(gen_mask, 2000)
          end
        rescue MaskedInterruptError
          delivered_after_unmask = true
        end
      end

      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
      Thread.pass until RustCore::TestHooks.entered?(gen_mask) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      masked_thread.raise(MaskedInterruptError, "masked during probe")
      RustCore::TestHooks.acknowledge_progress(gen_mask)
      masked_thread.join(5) || raise("masked thread hung")

      puts JSON.generate(
        kill_drop_count: kill_drop_count,
        masked_probe_result: masked_probe_result,
        delivered_after_unmask: delivered_after_unmask,
        mask_drop_count: RustCore::TestHooks.drop_count,
        recovery_sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ])
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["kill_drop_count"]).to eq(1)
    expect(data["masked_probe_result"]).to eq("ok")
    expect(data["delivered_after_unmask"]).to be(true)
    expect(data["mask_drop_count"]).to eq(1)
    expect(data["recovery_sum"]).to eq(30)
  end

  it "RR2-IT-023: contains ordinary native callback panic without crashing extern C and raises Ruby fatal in subprocess" do
    script = <<~RUBY
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      RustCore::TestHooks.trigger_callback_panic(gen, false)
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect_ruby_fatal_subprocess(
      res,
      panic_message: "rr002 isolated callback panic",
      method_name: "trigger_callback_panic"
    )
  end

  it "RR2-REG-001: preserves original Ruby interrupt when native callback simultaneously panics" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      class SimultaneousInterruptError < StandardError; end

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      rescued_error = nil

      worker = Thread.new do
        begin
          RustCore::TestHooks.trigger_panic_after_barrier(gen, 2000)
        rescue SimultaneousInterruptError => e
          rescued_error = e.message
        end
      end

      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
      Thread.pass until RustCore::TestHooks.entered?(gen) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      raise "worker never entered panic barrier" unless RustCore::TestHooks.entered?(gen)

      worker.raise(SimultaneousInterruptError, "mri interrupt wins arbitration")
      RustCore::TestHooks.acknowledge_progress(gen)
      worker.join(5) || raise("worker hung")

      puts JSON.generate(
        rescued_error: rescued_error,
        drop_count: RustCore::TestHooks.drop_count,
        recovery_sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ])
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.timed_out).to be(false)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["rescued_error"]).to eq("mri interrupt wins arbitration")
    expect(data["drop_count"]).to eq(1)
    expect(data["recovery_sum"]).to eq(30)
  end

  it "RR2-REG-002: prevents secondary unwind from escaping extern C when panic payload Drop panics" do
    script = <<~RUBY
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      RustCore::TestHooks.trigger_callback_panic(gen, true)
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect_ruby_fatal_subprocess(
      res,
      panic_message: "rr002 adversarial payload drop panic",
      method_name: "trigger_callback_panic"
    )
  end

  it "RR2-ST-009: completes repeated interrupt and recovery cycles cleanly under watchdog" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      class StressInterruptError < StandardError; end

      RustCore::TestHooks.reset_counters
      cycles = 12
      caught = 0

      cycles.times do
        gen = RustCore::TestHooks.begin_probe
        worker = Thread.new do
          begin
            RustCore::TestHooks.probe_without_gvl(gen, 2000)
          rescue StressInterruptError
            caught += 1
          end
        end

        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
        Thread.pass until RustCore::TestHooks.entered?(gen) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        worker.raise(StressInterruptError, "cycle")
        RustCore::TestHooks.acknowledge_progress(gen)
        worker.join(5) || raise("cycle hung")
      end

      puts JSON.generate(
        cycles: cycles,
        caught: caught,
        drop_count: RustCore::TestHooks.drop_count,
        recovery_sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ])
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 20)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["caught"]).to eq(12)
    expect(data["drop_count"]).to eq(12)
    expect(data["recovery_sum"]).to eq(30)
  end
end
