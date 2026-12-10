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

/// Checked sequential reference shared by tests and the benchmark binary.
#[cfg(any(test, feature = "rr003-bench"))]
pub fn serial_sum_of_squares(numbers: &[i64]) -> Result<i64, ComputeError> {
    let mut acc = 0_i64;
    for &n in numbers {
        let sq = n
            .checked_mul(n)
            .ok_or(ComputeError::MultiplicationOverflow { value: n })?;
        acc = acc
            .checked_add(sq)
            .ok_or(ComputeError::AccumulationOverflow { acc, term: sq })?;
    }
    Ok(acc)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn seeded_dataset(seed: u64, len: usize) -> Vec<i64> {
        let mut state = seed;
        let mut values = Vec::with_capacity(len);
        values.extend_from_slice(&[-1_000_000_000, -42, 0, 42, 1_000_000_000]);

        while values.len() < len {
            state = state.wrapping_add(0x9E37_79B9_7F4A_7C15);
            let mut z = state;
            z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
            z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
            z ^= z >> 31;

            let centered = ((z % 100_001) as i64) - 50_000;
            values.push(centered);
        }

        values
    }

    #[test]
    fn formats_expected_greeting() {
        assert_eq!(
            format_health_check("Abdullah"),
            "RustCore aktif! Merhaba, Abdullah."
        );
    }

    #[test]
    fn ut_001_computes_basic_positive_slice() {
        assert_eq!(parallel_sum_of_squares(&[1, 2, 3, 4]), Ok(30));
    }

    #[test]
    fn ut_002_empty_slice_returns_zero() {
        assert_eq!(parallel_sum_of_squares(&[]), Ok(0));
    }

    #[test]
    fn ut_003_all_zeros_returns_zero() {
        assert_eq!(parallel_sum_of_squares(&[0, 0, 0]), Ok(0));
    }

    #[test]
    fn ut_004_negative_integers_return_positive_sum_of_squares() {
        assert_eq!(parallel_sum_of_squares(&[-1, -2, -3]), Ok(14));
    }

    #[test]
    fn ut_005_mixed_negative_and_positive_integers() {
        assert_eq!(parallel_sum_of_squares(&[-3, 4]), Ok(25));
    }

    #[test]
    fn ut_006_maximum_valid_single_square_input() {
        assert_eq!(
            parallel_sum_of_squares(&[3_037_000_499]),
            Ok(9_223_372_030_926_249_001)
        );
    }

    #[test]
    fn ut_007_minimum_overflowing_single_square_input() {
        assert_eq!(
            parallel_sum_of_squares(&[3_037_000_500]),
            Err(ComputeError::MultiplicationOverflow {
                value: 3_037_000_500,
            })
        );
    }

    #[test]
    fn ut_008_i64_max_multiplication_overflow() {
        assert_eq!(
            parallel_sum_of_squares(&[i64::MAX]),
            Err(ComputeError::MultiplicationOverflow { value: i64::MAX })
        );
    }

    #[test]
    fn ut_009_i64_min_multiplication_overflow() {
        assert_eq!(
            parallel_sum_of_squares(&[i64::MIN]),
            Err(ComputeError::MultiplicationOverflow { value: i64::MIN })
        );
    }

    #[test]
    fn ut_010_accumulation_overflow_detected() {
        let result = parallel_sum_of_squares(&[2_147_483_648, 2_147_483_648]);
        assert!(matches!(
            result,
            Err(ComputeError::AccumulationOverflow { .. })
        ));
    }

    #[test]
    fn ut_011_one_through_one_thousand() {
        let numbers: Vec<i64> = (1..=1000).collect();
        assert_eq!(parallel_sum_of_squares(&numbers), Ok(333_833_500));
    }

    #[test]
    fn ut_012_fixed_seed_dataset_matches_serial_reference() {
        let dataset = seeded_dataset(0x5252_3030_315F_5345, 4_096);
        let expected =
            serial_sum_of_squares(&dataset).expect("fixed-seed dataset must not overflow");
        let actual = parallel_sum_of_squares(&dataset);
        assert_eq!(actual, Ok(expected));
    }

    #[test]
    fn ut_013_repeated_identical_computation_is_deterministic() {
        let dataset = seeded_dataset(0x5252_3030_315F_4445, 4_096);
        let baseline = parallel_sum_of_squares(&dataset);
        assert!(baseline.is_ok());

        for _ in 0..32 {
            assert_eq!(parallel_sum_of_squares(&dataset), baseline);
        }
    }

    #[test]
    fn ut_014_panic_boundary_policy_and_rayon_unwind_recovery() {
        const {
            assert!(
                cfg!(panic = "unwind"),
                "Magnus FFI panic boundary requires panic = \"unwind\""
            );
        }

        let caught = std::panic::catch_unwind(|| {
            [1_i64, 2, 3, 4].par_iter().for_each(|&n| {
                assert!(n != 3, "ut-014 isolated rayon worker panic");
            });
        });

        let payload = caught.expect_err("isolated Rayon worker panic must unwind and be caught");
        let message = payload
            .downcast_ref::<String>()
            .map(String::as_str)
            .or_else(|| payload.downcast_ref::<&'static str>().copied())
            .unwrap_or("");
        assert!(message.contains("ut-014 isolated rayon worker panic"));

        assert_eq!(parallel_sum_of_squares(&[1, 2, 3, 4]), Ok(30));
    }

    #[test]
    fn deterministic_public_overflow_message_across_thread_counts() {
        let mut multi_mul = vec![1_i64; 4_096];
        multi_mul[17] = 3_037_000_500;
        multi_mul[1_024] = i64::MAX;
        multi_mul[2_500] = i64::MIN;
        multi_mul[3_900] = -3_037_000_500;

        let mut mixed_overflow = vec![2_147_483_648_i64; 4_096];
        mixed_overflow[333] = 3_037_000_500;
        mixed_overflow[2_777] = i64::MIN;

        let multi_acc = vec![2_147_483_648_i64; 4_096];

        for threads in [1_usize, 2, 4, 8] {
            let pool = rayon::ThreadPoolBuilder::new()
                .num_threads(threads)
                .build()
                .expect("failed to construct Rayon test thread pool");

            for _ in 0..16 {
                for slice in [&multi_mul, &mixed_overflow, &multi_acc] {
                    let err = pool
                        .install(|| parallel_sum_of_squares(slice))
                        .expect_err("overflowing dataset must fail");
                    assert_eq!(err.public_message(), crate::error::OVERFLOW_PUBLIC_MESSAGE);
                }
            }
        }
    }
}
