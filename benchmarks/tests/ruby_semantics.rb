# frozen_string_literal: true

require_relative "../ruby/pure_ruby"
require_relative "../ruby/native_ffi"

mode, library = ARGV
operation = mode == "ruby_api" ? RR003.method(:api) : RR003.native(mode, library)

def verify_error(operation, values, expected_type, message = nil)
  operation.call(values)
  raise "accepted an invalid input"
rescue expected_type => error
  raise "incorrect public message" if message && error.message != message
end

[ [ 3_037_000_500 ], [ 2_147_483_648, 2_147_483_648 ] ].each do |values|
  verify_error(operation, values, RangeError, RR003::OVERFLOW)
end
[ true, nil, 1.0, "2" ].each do |value|
  verify_error(operation, [ 3_037_000_500, value ], TypeError)
end
verify_error(operation, [ 3_037_000_500, 2**63 ], RangeError, "integer element is outside signed 64-bit range")
verify_error(operation, "array", TypeError)

coercible = Object.new
def coercible.to_int
  raise "coerced"
end
def coercible.to_ary
  raise "coerced"
end
verify_error(operation, coercible, TypeError)
verify_error(operation, [ coercible ], TypeError)
values = [ -3, 0, 4 ].freeze
raise "wrong result or mutated input" unless operation.call(values) == 25 && values == [ -3, 0, 4 ]
