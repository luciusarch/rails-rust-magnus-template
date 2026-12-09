use rayon::prelude::*;

use crate::error::ComputeError;

/// Formats the health check greeting for the given caller name.
pub fn format_health_check(name: &str) -> String {
    format!("RustCore aktif! Merhaba, {name}.")
}

/// Computes the sum of squares over `numbers` in parallel using checked i64 arithmetic.
///
/// Multiplication and accumulation overflows return `ComputeError` rather than wrapping
/// or panicking across debug and release builds.
pub fn parallel_sum_of_squares(numbers: &[i64]) -> Result<i64, ComputeError> {
    numbers
        .par_iter()
        .try_fold(
            || 0_i64,
            |acc, &n| {
                let sq = n
                    .checked_mul(n)
                    .ok_or(ComputeError::MultiplicationOverflow { value: n })?;
                acc.checked_add(sq)
                    .ok_or(ComputeError::AccumulationOverflow { acc, term: sq })
            },
        )
        .try_reduce(
            || 0_i64,
            |left, right| {
                left.checked_add(right)
                    .ok_or(ComputeError::AccumulationOverflow {
                        acc: left,
                        term: right,
                    })
            },
        )
}
