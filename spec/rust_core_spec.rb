require "rails_helper"

RSpec.describe RustCore do
  it "IT-001: loads the native RustCore module and singleton methods" do
    expect(defined?(::RustCore)).to eq("constant")
    expect(described_class).to be_a(Module)
    expect(described_class).to respond_to(:health_check)
    expect(described_class).to respond_to(:parallel_sum_of_squares)
    expect(described_class.method(:health_check).arity).to eq(1)
    expect(described_class.method(:parallel_sum_of_squares).arity).to eq(1)
  end

  it "IT-002: responds to health_check with the expected greeting" do
    expect(described_class.health_check("Abdullah")).to eq("RustCore aktif! Merhaba, Abdullah.")
    expect(described_class.health_check("Rails")).to eq("RustCore aktif! Merhaba, Rails.")
  end

  it "IT-003: computes parallel sum of squares for [ 1, 2, 3, 4 ]" do
    expect(described_class.parallel_sum_of_squares([ 1, 2, 3, 4 ])).to eq(30)
  end

  it "IT-004: returns 0 for an empty array" do
    expect(described_class.parallel_sum_of_squares([])).to eq(0)
  end

  it "IT-005: computes correct result for negative integers" do
    expect(described_class.parallel_sum_of_squares([ -1, -2, -3 ])).to eq(14)
  end

  it "IT-006: computes correct result for mixed positive and negative integers" do
    expect(described_class.parallel_sum_of_squares([ -3, 4, -5, 0 ])).to eq(50)
  end

  it "IT-007: rejects String instead of Array with TypeError" do
    expect { described_class.parallel_sum_of_squares("123") }.to raise_error(TypeError)
  end

  it "IT-008: rejects nil instead of Array with TypeError" do
    expect { described_class.parallel_sum_of_squares(nil) }.to raise_error(TypeError)
  end

  it "IT-009: rejects Integer instead of Array with TypeError" do
    expect { described_class.parallel_sum_of_squares(123) }.to raise_error(TypeError)
  end

  it "IT-010: rejects String element inside Array with TypeError" do
    expect { described_class.parallel_sum_of_squares([ 1, "2" ]) }.to raise_error(TypeError)
  end

  it "IT-011: rejects Float element inside Array with TypeError without truncation" do
    expect { described_class.parallel_sum_of_squares([ 1, 2.5 ]) }.to raise_error(TypeError)
  end

  it "IT-012: rejects nil element inside Array with TypeError" do
    expect { described_class.parallel_sum_of_squares([ nil ]) }.to raise_error(TypeError)
  end

  it "IT-013: rejects Boolean true and false elements with TypeError" do
    expect { described_class.parallel_sum_of_squares([ true ]) }.to raise_error(TypeError)
    expect { described_class.parallel_sum_of_squares([ false ]) }.to raise_error(TypeError)
  end

  it "IT-014: rejects nested Array element with TypeError" do
    expect { described_class.parallel_sum_of_squares([ [ 1, 2 ] ]) }.to raise_error(TypeError)
  end

  it "IT-015: rejects Symbol element with TypeError" do
    expect { described_class.parallel_sum_of_squares([ :symbol ]) }.to raise_error(TypeError)
  end

  it "IT-016: rejects integer above i64::MAX with RangeError" do
    expect { described_class.parallel_sum_of_squares([ 2**63 ]) }.to raise_error(RangeError)
  end

  it "IT-017: rejects integer below i64::MIN with RangeError" do
    expect { described_class.parallel_sum_of_squares([ -(2**63) - 1 ]) }.to raise_error(RangeError)
  end

  it "IT-018: computes exact result for maximum valid single-square input" do
    expect(described_class.parallel_sum_of_squares([ 3_037_000_499 ])).to eq(9_223_372_030_926_249_001)
  end

  it "IT-019: rejects multiplication overflow with RangeError" do
    expect { described_class.parallel_sum_of_squares([ 3_037_000_500 ]) }
      .to raise_error(RangeError, "sum of squares exceeds the signed 64-bit integer range")
  end

  it "IT-020: rejects accumulation overflow with RangeError" do
    expect { described_class.parallel_sum_of_squares([ 2_147_483_648, 2_147_483_648 ]) }
      .to raise_error(RangeError, "sum of squares exceeds the signed 64-bit integer range")
  end

  it "IT-021: computes exact result for frozen Array" do
    frozen_input = [ 1, 2, 3, 4 ].freeze
    expect(described_class.parallel_sum_of_squares(frozen_input)).to eq(30)
  end

  it "IT-022: leaves the caller input Array unmutated" do
    input = [ 5, -6, 7 ]
    original_id = input.object_id

    result = described_class.parallel_sum_of_squares(input)

    expect(result).to eq(110)
    expect(input).to eq([ 5, -6, 7 ])
    expect(input.object_id).to eq(original_id)
    expect(input).not_to be_frozen
  end

  it "IT-023: succeeds on valid calls immediately after TypeError and RangeError failures" do
    expect { described_class.parallel_sum_of_squares([ 1, 2.5 ]) }.to raise_error(TypeError)
    expect { described_class.parallel_sum_of_squares([ 3_037_000_500 ]) }.to raise_error(RangeError)
    expect(described_class.parallel_sum_of_squares([ 1, 2, 3, 4 ])).to eq(30)
  end

  it "IT-024: produces identical results across repeated valid calls" do
    dataset = (1..1000).to_a.freeze
    results = Array.new(20) { described_class.parallel_sum_of_squares(dataset) }
    expect(results).to all(eq(333_833_500))
  end

  it "IT-025: boots Rails and loads the native extension via initializer" do
    expect(Rails.application).to be_initialized
    expect(Rails.root.join("config/initializers/rust_core.rb")).to exist
    expect($LOADED_FEATURES.any? { |path| path.end_with?("/lib/rust_core/rust_core.so") }).to be(true)
  end

  it "IT-026: rejects custom object implementing #to_ary without invoking coercion" do
    coercible = Class.new do
      attr_reader :to_ary_calls

      def initialize
        @to_ary_calls = 0
      end

      def to_ary
        @to_ary_calls += 1
        [ 1, 2, 3 ]
      end
    end.new

    expect { described_class.parallel_sum_of_squares(coercible) }.to raise_error(TypeError)
    expect(coercible.to_ary_calls).to eq(0)
    expect(described_class.parallel_sum_of_squares([ 1, 2, 3, 4 ])).to eq(30)
  end

  it "IT-027: rejects custom object implementing #to_int without invoking coercion" do
    coercible = Class.new do
      attr_reader :to_int_calls

      def initialize
        @to_int_calls = 0
      end

      def to_int
        @to_int_calls += 1
        42
      end
    end.new

    expect { described_class.parallel_sum_of_squares([ 1, coercible ]) }.to raise_error(TypeError)
    expect(coercible.to_int_calls).to eq(0)
    expect(described_class.parallel_sum_of_squares([ 1, 2, 3, 4 ])).to eq(30)
  end

  it "IT-028: rejects custom object implementing both #to_ary and #to_int without invoking either" do
    coercible = Class.new do
      attr_reader :to_ary_calls, :to_int_calls

      def initialize
        @to_ary_calls = 0
        @to_int_calls = 0
      end

      def to_ary
        @to_ary_calls += 1
        [ 1, 2, 3 ]
      end

      def to_int
        @to_int_calls += 1
        7
      end
    end.new

    expect { described_class.parallel_sum_of_squares(coercible) }.to raise_error(TypeError)
    expect { described_class.parallel_sum_of_squares([ coercible ]) }.to raise_error(TypeError)
    expect(coercible.to_ary_calls).to eq(0)
    expect(coercible.to_int_calls).to eq(0)
    expect(described_class.parallel_sum_of_squares([ 1, 2, 3, 4 ])).to eq(30)
  end

  it "raises a deterministic RangeError message across repeated parallel multi-overflow inputs" do
    dataset = Array.new(4_096, 1)
    dataset[25] = 3_037_000_500
    dataset[512] = 2**63 - 1
    dataset[1_024] = -(2**63)
    dataset[2_048] = -3_037_000_500
    dataset[3_000] = 2_147_483_648
    dataset[3_001] = 2_147_483_648
    dataset.freeze

    25.times do
      expect { described_class.parallel_sum_of_squares(dataset) }
        .to raise_error(RangeError, "sum of squares exceeds the signed 64-bit integer range")
    end

    expect(described_class.parallel_sum_of_squares([ 1, 2, 3, 4 ])).to eq(30)
  end

  it "RR2-IT-015: excludes TestHooks from ordinary production build and executes concurrently with Ruby threads" do
    expect(described_class.const_defined?(:TestHooks)).to be(false)
    expect($LOADED_FEATURES.any? { |path| path.end_with?("/lib/rust_core/rust_core.so") }).to be(true)
    expect($LOADED_FEATURES.any? { |path| path.include?("rr002_test_hooks") }).to be(false)

    payload = Array.new(250_000, 3).freeze
    allocations = []
    observer = Thread.new do
      50.times do |i|
        allocations << "alloc-#{i}-#{i * i}"
        GC.start if (i % 25).zero?
      end
      allocations.size
    end

    worker_results = Array.new(4) do
      Thread.new { described_class.parallel_sum_of_squares(payload) }
    end.map(&:value)

    expect(observer.value).to eq(50)
    expect(worker_results).to all(eq(2_250_000))
  end

  it "RR2-REG-003: preserves nested Ruby rescue/ensure and $! exception state across protected native calls" do
    outer_error_class = Class.new(StandardError)
    ensure_ran = false
    rescued_message = nil
    inner_sum = nil
    inner_overflow_caught = false

    begin
      begin
        raise outer_error_class, "outer failure state"
      rescue outer_error_class => e
        rescued_message = e.message
        expect($!).to eq(e)

        inner_sum = described_class.parallel_sum_of_squares([ 2, 3, 4 ])

        begin
          described_class.parallel_sum_of_squares([ 3_037_000_500 ])
        rescue RangeError => range_err
          inner_overflow_caught = range_err.message == "sum of squares exceeds the signed 64-bit integer range"
        end

        expect($!).to eq(e)
        raise
      ensure
        ensure_ran = true
        expect(described_class.parallel_sum_of_squares([ 1, 2, 3, 4 ])).to eq(30)
      end
    rescue outer_error_class => final_err
      expect(final_err.message).to eq("outer failure state")
    end

    expect(rescued_message).to eq("outer failure state")
    expect(inner_sum).to eq(29)
    expect(inner_overflow_caught).to be(true)
    expect(ensure_ran).to be(true)
  end
end
