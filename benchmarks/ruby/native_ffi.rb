# frozen_string_literal: true

require "digest"

module RR003
  def self.native(mode, path)
    realpath = File.realpath(path)
    require realpath
    loaded = $LOADED_FEATURES.grep(%r{/rust_core\.(so|bundle)\z}).map { |item| File.realpath(item) }
    raise "unexpected loaded extension" unless loaded == [ realpath ]
    raise "RR-002 hooks in benchmark process" if RustCore.const_defined?(:TestHooks, false)
    raise "unexpected production API" unless RustCore.singleton_methods(false).sort == %i[health_check parallel_sum_of_squares]

    controlled = %w[gvl_held gvl_released].include?(mode)
    raise "wrong extension flavor" unless RustCore.const_defined?(:BenchmarkHooks, false) == controlled

    if controlled
      RustCore::BenchmarkHooks.method(mode.delete_prefix("gvl_"))
    else
      RustCore.method(:parallel_sum_of_squares)
    end
  end

  def self.linux_threads
    Dir.glob("/proc/self/task/*/comm").to_h do |path|
      [ File.basename(File.dirname(path)), File.read(path).strip ]
    rescue Errno::ENOENT
      [ File.basename(File.dirname(path)), nil ]
    end
  end
end
