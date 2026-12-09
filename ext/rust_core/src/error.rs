use std::error::Error;
use std::fmt;

/// Typed errors produced by pure Rust computation routines.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ComputeError {
    /// Squaring an input integer overflowed signed 64-bit bounds.
    MultiplicationOverflow { value: i64 },
    /// Summing squared terms overflowed signed 64-bit bounds.
    AccumulationOverflow { acc: i64, term: i64 },
}

impl fmt::Display for ComputeError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::MultiplicationOverflow { value } => {
                write!(f, "integer square overflow for input value {value}")
            }
            Self::AccumulationOverflow { acc, term } => {
                write!(
                    f,
                    "integer accumulation overflow adding {term} to partial sum {acc}"
                )
            }
        }
    }
}

impl Error for ComputeError {}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn formats_multiplication_overflow_message() {
        let err = ComputeError::MultiplicationOverflow {
            value: 3_037_000_500,
        };
        assert_eq!(
            err.to_string(),
            "integer square overflow for input value 3037000500"
        );
    }

    #[test]
    fn formats_accumulation_overflow_message() {
        let err = ComputeError::AccumulationOverflow {
            acc: i64::MAX - 1,
            term: 10,
        };
        assert_eq!(
            err.to_string(),
            format!(
                "integer accumulation overflow adding 10 to partial sum {}",
                i64::MAX - 1
            )
        );
    }
}
