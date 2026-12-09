# frozen_string_literal: true

require "json"
require "rails_helper"
require_relative "support/subprocess_watchdog"

RSpec.describe "RR-002 GVL Concurrency Hooks & Isolation" do
  let(:test_hooks_so) { Rails.root.join("tmp/rr002_test_hooks/rust_core.so").to_s }
  let(:production_so) { Rails.root.join("lib/rust_core/rust_core.so").to_s }

  before do
    expect(File.exist?(test_hooks_so)).to be(true), "Missing isolated build #{test_hooks_so}; run script/build_rr002_test_hooks.rb"
    expect(File.exist?(production_so)).to be(true), "Missing production build #{production_so}; run rake compile"
  end

  it "RR2-IT-013 & RR2-REG-004: observer starts first and progresses deterministically while GVL is released" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      events = []
      event_lock = Mutex.new
      observer_ready = Queue.new
      start_producer = Queue.new

      observer = Thread.new do
        observer_ready << true
        start_producer.pop

        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 3.0
        until RustCore::TestHooks.entered?(gen)
          raise "observer timed out waiting for native entry" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          Thread.pass
        end

        event_lock.synchronize { events << "native_entered" }
        allocated = Array.new(250) { |i| "ruby-work-\#{i}-\#{i * i}" }
        raise "unexpected Ruby work failure" unless allocated.size == 250
        event_lock.synchronize { events << "ruby_work_done" }

        acked = RustCore::TestHooks.acknowledge_progress(gen)
        raise "expected fresh acknowledgement to succeed" unless acked
        event_lock.synchronize { events << "ruby_acknowledged" }
      end

      observer_ready.pop
      start_producer << true
      probe_result = RustCore::TestHooks.probe_without_gvl(gen, 3000)
      event_lock.synchronize { events << "native_observed_ack_and_returned" }
      observer.join(5) || raise("observer thread hung")

      puts JSON.generate(
        probe_result: probe_result,
        events: events,
        drop_count: RustCore::TestHooks.drop_count
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["probe_result"]).to eq("ok")
    expect(data["drop_count"]).to eq(1)
    expect(data["events"]).to eq(
      %w[
        native_entered
        ruby_work_done
        ruby_acknowledged
        native_observed_ack_and_returned
      ]
    )
  end

  it "RR2-IT-014: GVL-held negative control times out safely without in-interval observer acknowledgement" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      events = []
      observer_ready = Queue.new
      acked_inside_interval = nil

      observer = Thread.new do
        observer_ready << true
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
        until RustCore::TestHooks.entered?(gen)
          raise "observer timed out" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          Thread.pass
        end
        events << "observer_saw_entry_after_gvl_released"
        acked_inside_interval = RustCore::TestHooks.acknowledge_progress(gen)
        events << "observer_ran_after_probe_returned"
      end

      observer_ready.pop
      Thread.pass
      probe_result = RustCore::TestHooks.probe_with_gvl_held(gen, 250)
      events << "gvl_held_probe_returned"
      observer.join(5) || raise("observer did not run after GVL-held probe returned")

      puts JSON.generate(
        probe_result: probe_result,
        acked_inside_interval: acked_inside_interval,
        events: events,
        drop_count: RustCore::TestHooks.drop_count
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["probe_result"]).to eq("timed_out")
    expect(data["acked_inside_interval"]).to be(false)
    expect(data["drop_count"]).to eq(1)
    expect(data["events"].first).to eq("gvl_held_probe_returned")
    expect(data["events"]).to include("observer_ran_after_probe_returned")
  end

  it "RR2-IT-016..019: real production parallel_sum_of_squares snapshot survives post-snapshot mutation, allocation, GC.start, and GC.compact" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      RustCore::TestHooks.arm_production_barrier(gen, 3000)

      input = [ 1, 2, 3, 4 ]
      observer_done = false
      compact_supported = GC.respond_to?(:compact)

      observer = Thread.new do
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 3.0
        until RustCore::TestHooks.entered?(gen)
          raise "barrier entry timeout" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          Thread.pass
        end

        input.clear
        input.concat([ 999, 999, 999 ])
        scratch = Array.new(500) { |i| "gc-pressure-\#{i}" }
        scratch.clear
        GC.start
        GC.compact if compact_supported

        raise "barrier ack failed" unless RustCore::TestHooks.acknowledge_progress(gen)
        observer_done = true
      end

      sum = RustCore.parallel_sum_of_squares(input)
      observer.join(5) || raise("observer hung")

      puts JSON.generate(
        sum: sum,
        mutated_input: input,
        observer_done: observer_done,
        barrier_acknowledged: RustCore::TestHooks.last_barrier_acknowledged?,
        compact_supported: compact_supported
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["sum"]).to eq(30)
    expect(data["mutated_input"]).to eq([ 999, 999, 999 ])
    expect(data["observer_done"]).to be(true)
    expect(data["barrier_acknowledged"]).to be(true)
  end

  it "RR2-REG-005: enforces fresh generation IDs and rejects stale or premature acknowledgements" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen1 = RustCore::TestHooks.begin_probe
      premature_ack = RustCore::TestHooks.acknowledge_progress(gen1)

      t1 = Thread.new do
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
        Thread.pass until RustCore::TestHooks.entered?(gen1) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        RustCore::TestHooks.acknowledge_progress(gen1)
      end
      res1 = RustCore::TestHooks.probe_without_gvl(gen1, 2000)
      t1.join(5)

      gen2 = RustCore::TestHooks.begin_probe
      stale_ack_rejected = nil
      fresh_ack_accepted = nil
      t2 = Thread.new do
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
        Thread.pass until RustCore::TestHooks.entered?(gen2) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        stale_ack_rejected = !RustCore::TestHooks.acknowledge_progress(gen1)
        fresh_ack_accepted = RustCore::TestHooks.acknowledge_progress(gen2)
      end
      res2 = RustCore::TestHooks.probe_without_gvl(gen2, 2000)
      t2.join(5)

      puts JSON.generate(
        premature_ack: premature_ack,
        res1: res1,
        res2: res2,
        stale_ack_rejected: stale_ack_rejected,
        fresh_ack_accepted: fresh_ack_accepted
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["premature_ack"]).to be(false)
    expect(data["res1"]).to eq("ok")
    expect(data["res2"]).to eq("ok")
    expect(data["stale_ack_rejected"]).to be(true)
    expect(data["fresh_ack_accepted"]).to be(true)
  end

  it "RR2-REG-006: isolates ordinary production binary from instrumented rr002-test-hooks binary" do
    prod_script = <<~RUBY
      require "json"
      require #{production_so.inspect}

      puts JSON.generate(
        has_test_hooks: RustCore.const_defined?(:TestHooks),
        sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ]),
        loaded: $LOADED_FEATURES.grep(/rust_core\\.so$/)
      )
    RUBY

    hooks_script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      puts JSON.generate(
        has_test_hooks: RustCore.const_defined?(:TestHooks),
        sum: RustCore.parallel_sum_of_squares([ 1, 2, 3, 4 ]),
        loaded: $LOADED_FEATURES.grep(/rust_core\\.so$/)
      )
    RUBY

    prod_res = SubprocessWatchdog.run_ruby_subprocess(prod_script, timeout_seconds: 15)
    hooks_res = SubprocessWatchdog.run_ruby_subprocess(hooks_script, timeout_seconds: 15)

    expect(prod_res.success?).to be(true), "prod stderr: #{prod_res.stderr}"
    expect(hooks_res.success?).to be(true), "hooks stderr: #{hooks_res.stderr}"

    prod_data = JSON.parse(prod_res.stdout)
    hooks_data = JSON.parse(hooks_res.stdout)

    expect(prod_data["has_test_hooks"]).to be(false)
    expect(prod_data["sum"]).to eq(30)
    expect(prod_data["loaded"]).to eq([ production_so ])

    expect(hooks_data["has_test_hooks"]).to be(true)
    expect(hooks_data["sum"]).to eq(30)
    expect(hooks_data["loaded"]).to eq([ test_hooks_so ])
  end
end
