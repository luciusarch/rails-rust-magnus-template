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
