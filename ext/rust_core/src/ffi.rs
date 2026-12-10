use magnus::{Error, Integer, RArray, RString, Ruby, Value};

use crate::compute;
use crate::gvl;

/// Validates a Ruby String input and formats the native health-check greeting.
pub fn health_check(ruby: &Ruby, input: Value) -> Result<String, Error> {
    let rstring = RString::from_value(input)
        .ok_or_else(|| Error::new(ruby.exception_type_error(), "expected a String"))?;
    let name = rstring.to_string()?;
    Ok(compute::format_health_check(&name))
}

/// Validates a Ruby Array of signed 64-bit Integers under the GVL, copies them into an
/// owned Rust `Vec<i64>`, and releases the Ruby GVL for parallel computation.
///
/// Uses strict `RArray::from_value` and `Integer::from_value` checks so implicit Ruby
/// coercion methods (`#to_ary`, `#to_int`, including `Float#to_int`) are never invoked.
pub fn parallel_sum_of_squares(ruby: &Ruby, input: Value) -> Result<i64, Error> {
    gvl::run_parallel_sum_of_squares(ruby, snapshot(ruby, input)?)
}

fn snapshot(ruby: &Ruby, input: Value) -> Result<Vec<i64>, Error> {
    let array = RArray::from_value(input)
        .ok_or_else(|| Error::new(ruby.exception_type_error(), "expected an Array of Integers"))?;

    let mut numbers = Vec::with_capacity(array.len());
    for element in array {
        let integer = Integer::from_value(element).ok_or_else(|| {
            Error::new(
                ruby.exception_type_error(),
                "expected all Array elements to be Integers",
            )
        })?;

        let value = integer.to_i64().map_err(|_| {
            Error::new(
                ruby.exception_range_error(),
                "integer element is outside signed 64-bit range",
            )
        })?;

        numbers.push(value);
    }

    Ok(numbers)
}

#[cfg(feature = "rr003-bench")]
pub fn benchmark_held(ruby: &Ruby, input: Value) -> Result<i64, Error> {
    let numbers = snapshot(ruby, input)?;
    compute::parallel_sum_of_squares(&numbers).map_err(|error| gvl::arithmetic_error(ruby, error))
}

#[cfg(feature = "rr003-bench")]
pub fn benchmark_threads() -> usize {
    rayon::current_num_threads()
}
