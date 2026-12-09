# frozen_string_literal: true

require "json"
require "rails_helper"
require_relative "support/subprocess_watchdog"

RSpec.describe "RR-002 Native Callback Panic Containment & Ruby Interrupt Policy" do
  let(:test_hooks_so) { Rails.root.join("tmp/rr002_test_hooks/rust_core.so").to_s }

  before do
    expect(File.exist?(test_hooks_so)).to be(true), "Missing isolated build #{test_hooks_so}; run script/build_rr002_test_hooks.rb"
  end

  it "RR2-IT-020: skips callback safely when deliverable pending interrupt exists before entry" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      class PendingInterruptError < StandardError; end

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      raised_class = nil
      ready = Queue.new
      proceed = Queue.new

      worker = Thread.new do
        Thread.handle_interrupt(PendingInterruptError => :never) do
          ready << true
          proceed.pop
          begin
            Thread.handle_interrupt(PendingInterruptError => :immediate) do
              RustCore::TestHooks.probe_without_gvl(gen, 2000)
            end
          rescue PendingInterruptError => e
            raised_class = e.class.name
          end
        end
      end

      ready.pop
      worker.raise(PendingInterruptError, "queued before GVL release")
      proceed << true
      worker.join(5) || raise("worker hung")

      puts JSON.generate(
        raised_class: raised_class,
        entered: RustCore::TestHooks.entered?(gen),
        drop_count: RustCore::TestHooks.drop_count,
        recovery_sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ])
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["raised_class"]).to eq("PendingInterruptError")
    expect(data["entered"]).to be(false)
    expect(data["drop_count"]).to eq(1)
    expect(data["recovery_sum"]).to eq(30)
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
    expect(res.timed_out).to be(false)
    expect(res.termsig).to be_nil
    expect(res.exitstatus).not_to eq(0)
    expect(res.stderr).to include("rr002 isolated callback panic")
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
    expect(res.timed_out).to be(false)
    expect(res.termsig).to be_nil
    expect(res.exitstatus).not_to eq(0)
    expect(res.stderr).to include("fatal")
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
