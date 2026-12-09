# frozen_string_literal: true

require "json"
require "rails_helper"
require_relative "support/subprocess_watchdog"

RSpec.describe "RR-002 GVL Concurrency Hooks & Isolation" do
  let(:test_hooks_so) { Rails.root.join("tmp/rr002_test_hooks/rust_core.so").to_s }
  let(:production_so) { Rails.root.join("lib/rust_core/rust_core.so").to_s }

  def event_sequence(trace)
    trace.split(",").to_h do |event|
      sequence, name = event.split(":", 2)
      [ name, sequence.to_i ]
    end
  end

  before do
    expect(File.exist?(test_hooks_so)).to be(true), "Missing isolated build #{test_hooks_so}; run script/build_rr002_test_hooks.rb"
    expect(File.exist?(production_so)).to be(true), "Missing production build #{production_so}; run rake compile"
  end

  it "RR2-IT-013 & RR2-REG-004: observer Ruby work and native acknowledgement are ordered inside the synchronization protocol" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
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

        allocated = Array.new(250) { |i| "ruby-work-\#{i}-\#{i * i}" }
        raise "unexpected Ruby work failure" unless allocated.size == 250
        raise "observer work event rejected" unless RustCore::TestHooks.record_observer_ruby_work_completed(gen)

        acked = RustCore::TestHooks.acknowledge_progress(gen)
        raise "expected fresh acknowledgement to succeed" unless acked
      end

      observer_ready.pop
      start_producer << true
      probe_result = RustCore::TestHooks.probe_without_gvl(gen, 3000)
      observer.join(5) || raise("observer thread hung")

      puts JSON.generate(
        probe_result: probe_result,
        event_trace: RustCore::TestHooks.event_trace(gen),
        drop_count: RustCore::TestHooks.drop_count
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["probe_result"]).to eq("ok")
    expect(data["drop_count"]).to eq(1)
    trace = event_sequence(data["event_trace"])
    expect(trace.keys).to eq(
      %w[
        native_interval_entered
        observer_ruby_work_completed
        acknowledgement_accepted
        native_acknowledgement_observed
        native_interval_completed
      ]
    )
    expect(trace.values).to eq(trace.values.sort)
  end

  it "RR2-IT-014: GVL-held negative control records timeout before rejecting the observer acknowledgement" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      gen = RustCore::TestHooks.begin_probe
      observer_ready = Queue.new
      acked_inside_interval = nil

      observer = Thread.new do
        observer_ready << true
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
        until RustCore::TestHooks.entered?(gen)
          raise "observer timed out" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          Thread.pass
        end
        acked_inside_interval = RustCore::TestHooks.acknowledge_progress(gen)
      end

      observer_ready.pop
      probe_result = RustCore::TestHooks.probe_with_gvl_held(gen, 250)
      observer.join(5) || raise("observer did not run after GVL-held probe returned")

      puts JSON.generate(
        probe_result: probe_result,
        acked_inside_interval: acked_inside_interval,
        event_trace: RustCore::TestHooks.event_trace(gen),
        drop_count: RustCore::TestHooks.drop_count
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["probe_result"]).to eq("timed_out")
    expect(data["acked_inside_interval"]).to be(false)
    expect(data["drop_count"]).to eq(1)
    trace = event_sequence(data["event_trace"])
    expect(trace.keys).to eq(
      %w[
        native_interval_entered
        native_interval_timed_out
        acknowledgement_rejected
      ]
    )
    expect(trace.fetch("native_interval_timed_out")).to be < trace.fetch("acknowledgement_rejected")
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

        raise "observer work event rejected" unless RustCore::TestHooks.record_observer_ruby_work_completed(gen)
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
        compact_supported: compact_supported,
        event_trace: RustCore::TestHooks.event_trace(gen)
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 15)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["sum"]).to eq(30)
    expect(data["mutated_input"]).to eq([ 999, 999, 999 ])
    expect(data["observer_done"]).to be(true)
    expect(data["barrier_acknowledged"]).to be(true)
    trace = event_sequence(data["event_trace"])
    expect(trace.fetch("observer_ruby_work_completed")).to be < trace.fetch("acknowledgement_accepted")
    expect(trace.fetch("acknowledgement_accepted")).to be < trace.fetch("native_acknowledgement_observed")
    expect(trace.fetch("native_acknowledgement_observed")).to be < trace.fetch("native_interval_completed")
  end

  it "RR2-REG-007: publishes fresh probe generations coherently across 128 observer/producer interleavings" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      repetitions = 128
      successes = 0
      post_completion_rejections = 0
      failures = []

      repetitions.times do |index|
        gen = RustCore::TestHooks.begin_probe
        ready = Queue.new
        observer = Thread.new do
          ready << true
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
          until RustCore::TestHooks.entered?(gen)
            if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
              failures << { generation: gen, failure: "entry_timeout" }
              break
            end
            Thread.pass
          end
          next unless RustCore::TestHooks.entered?(gen)

          accepted = RustCore::TestHooks.acknowledge_progress(gen)
          accepted ? successes += 1 : failures << { generation: gen, failure: "ack_rejected" }
        end

        ready.pop
        Thread.pass if index.even?
        result = RustCore::TestHooks.probe_without_gvl(gen, 100)
        observer.join(3) || raise("observer hung for generation \#{gen}")
        failures << { generation: gen, failure: "probe_\#{result}" } unless result == "ok"
        if RustCore::TestHooks.acknowledge_progress(gen)
          failures << { generation: gen, failure: "post_completion_ack_accepted" }
        else
          post_completion_rejections += 1
        end
      end

      puts JSON.generate(
        repetitions: repetitions,
        successes: successes,
        post_completion_rejections: post_completion_rejections,
        failures: failures,
        drop_count: RustCore::TestHooks.drop_count
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 25)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["repetitions"]).to eq(128)
    expect(data["successes"]).to eq(128)
    expect(data["post_completion_rejections"]).to eq(128)
    expect(data["failures"]).to eq([])
    expect(data["drop_count"]).to eq(128)
  end

  it "RR2-REG-008: orders positive acknowledgements and negative-control timeout independent of Ruby scheduling" do
    script = <<~RUBY
      require "json"
      require #{test_hooks_so.inspect}

      RustCore::TestHooks.reset_counters
      repetitions = 24
      positive_traces = []
      negative_traces = []
      failures = []

      repetitions.times do |index|
        gen = RustCore::TestHooks.begin_probe
        ready = Queue.new
        observer = Thread.new do
          ready << true
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
          until RustCore::TestHooks.entered?(gen)
            raise "positive entry timeout" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
            Thread.pass
          end
          work = Array.new(80) { |i| "work-\#{index}-\#{i}" }
          raise "observer work missing" unless work.length == 80
          raise "observer event rejected" unless RustCore::TestHooks.record_observer_ruby_work_completed(gen)
          raise "positive acknowledgement rejected" unless RustCore::TestHooks.acknowledge_progress(gen)
        end
        ready.pop
        Thread.pass if index.odd?
        positive_result = RustCore::TestHooks.probe_without_gvl(gen, 1000)
        observer.join(3) || raise("positive observer hung")
        positive_traces << RustCore::TestHooks.event_trace(gen)
        failures << { generation: gen, failure: "positive_\#{positive_result}" } unless positive_result == "ok"

        gen = RustCore::TestHooks.begin_probe
        ready = Queue.new
        ack_result = nil
        observer = Thread.new do
          ready << true
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2.0
          until RustCore::TestHooks.entered?(gen)
            raise "negative entry timeout" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
            Thread.pass
          end
          ack_result = RustCore::TestHooks.acknowledge_progress(gen)
        end
        ready.pop
        negative_result = RustCore::TestHooks.probe_with_gvl_held(gen, 10)
        observer.join(3) || raise("negative observer hung")
        negative_traces << RustCore::TestHooks.event_trace(gen)
        failures << { generation: gen, failure: "negative_result_\#{negative_result}" } unless negative_result == "timed_out"
        failures << { generation: gen, failure: "negative_ack_accepted" } unless ack_result == false
      end

      puts JSON.generate(
        repetitions_per_control: repetitions,
        positive_trace: positive_traces.first,
        negative_trace: negative_traces.first,
        positive_traces: positive_traces,
        negative_traces: negative_traces,
        failures: failures,
        drop_count: RustCore::TestHooks.drop_count
      )
    RUBY

    res = SubprocessWatchdog.run_ruby_subprocess(script, timeout_seconds: 25)
    expect(res.success?).to be(true), "stderr: #{res.stderr}"

    data = JSON.parse(res.stdout)
    expect(data["repetitions_per_control"]).to eq(24)
    expect(data["failures"]).to eq([])
    expect(data["positive_traces"].length).to eq(24)
    expect(data["negative_traces"].length).to eq(24)
    expect(data["drop_count"]).to eq(48)
    data["positive_traces"].each do |event_trace|
      positive = event_sequence(event_trace)
      expect(positive.keys).to eq(
        %w[
          native_interval_entered
          observer_ruby_work_completed
          acknowledgement_accepted
          native_acknowledgement_observed
          native_interval_completed
        ]
      )
      expect(positive.fetch("observer_ruby_work_completed")).to be < positive.fetch("acknowledgement_accepted")
      expect(positive.fetch("acknowledgement_accepted")).to be < positive.fetch("native_acknowledgement_observed")
      expect(positive.fetch("native_acknowledgement_observed")).to be < positive.fetch("native_interval_completed")
    end
    data["negative_traces"].each do |event_trace|
      negative = event_sequence(event_trace)
      expect(negative.keys).to eq(
        %w[native_interval_entered native_interval_timed_out acknowledgement_rejected]
      )
      expect(negative.fetch("native_interval_timed_out")).to be < negative.fetch("acknowledgement_rejected")
    end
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
